// Regression tests for fix/dismissal-lifecycle (docs/validation/DISMISSAL_LIFECYCLE.md).
// A small AlarmKit simulator models the reported OS behaviours: pulses hidden behind another
// alarm (not listed, cancel/stop ignored until they surface), late publication, cancel errors.
// `endMorning` / `reconcile` / `runGuard` replay what AlarmEngine does with the pure decisions.
import XCTest
@testable import WakeLockCore

/// Simulated AlarmKit for one app.
final class FakeAlarmKit {
    struct Entry { var fire: Date; var surfacedAlerting = false }
    var entries: [UUID: Entry] = [:]
    /// Exists in the daemon but not listed and deaf to stop/cancel (REPORTED: hidden behind
    /// another presented alarm) until `surface`.
    var hidden: Set<UUID> = []
    /// cancel(id) throws this many more times before it works.
    var cancelFailures: [UUID: Int] = [:]
    /// Listed, but ignores stop and cancel (a daemon refusing / an IPC failure) until removed.
    var deaf: Set<UUID> = []
    var stopCalls: [UUID] = []
    var cancelCalls: [UUID] = []

    func add(_ id: UUID, _ fire: Date) { entries[id] = Entry(fire: fire) }

    func list(now: Date) -> [SystemAlarm] {
        entries.filter { !hidden.contains($0.key) }.map {
            SystemAlarm(id: $0.key, fireDate: $0.value.fire, isAlerting: $0.value.surfacedAlerting || $0.value.fire <= now)
        }.sorted { ($0.fireDate ?? .distantPast) < ($1.fireDate ?? .distantPast) }
    }

    func stop(_ id: UUID) {
        stopCalls.append(id)
        guard !hidden.contains(id), !deaf.contains(id) else { return }
        entries[id] = nil                 // one-shot: stop deletes it (AlarmKit docs)
    }

    @discardableResult
    func cancel(_ id: UUID) -> Bool {
        cancelCalls.append(id)
        if hidden.contains(id) || deaf.contains(id) { return false }
        if let n = cancelFailures[id], n > 0 { cancelFailures[id] = n - 1; return false }
        guard entries[id] != nil else { return false }   // already gone: error, harmless
        entries[id] = nil
        return true
    }

    /// A hidden pulse is presented (alerting) after the front alert goes.
    func surface(_ id: UUID) { hidden.remove(id); entries[id]?.surfacedAlerting = true }
    var ids: Set<UUID> { Set(entries.keys) }
}

final class DismissalLifecycleTests: XCTestCase {
    // 06:30:00 on some morning.
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)
    let schedule = UUID()

    func morning(_ start: Date, minutes: Int = 15, interval: Int = 5) -> Occurrence {
        Occurrence(start: start, end: start.addingTimeInterval(TimeInterval(minutes * 60 - interval)),
                   intervalSeconds: interval, scheduleIDs: [schedule])
    }

    /// Arms `occ` fully in the kit and the ledger.
    func arm(_ occ: Occurrence, _ kit: FakeAlarmKit, _ ledger: inout Ledger) {
        var armed = ArmedOccurrence(key: occ.key, start: occ.start, end: occ.end, deskLock: occ.deskLock,
                                    scheduleIDs: occ.scheduleIDs, profile: occ.profile)
        for d in occ.fireDates { let id = UUID(); armed.alarms[id] = d; kit.add(id, d) }
        ledger.occurrences[occ.key] = armed
    }

    /// AlarmEngine.endActive for I'M UP: plan, persist FIRST, stop/cancel, verify with backoff.
    @discardableResult
    func endMorning(_ kit: FakeAlarmKit, _ ledger: inout Ledger, now: Date, persisted: inout [Ledger]) -> (DismissalPlan, Int) {
        let system = kit.list(now: now)
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900,
                                     matching: { !$0.deskLock }, includeUntracked: true, untrackedScope: [schedule])
        let d = DismissalPlan.make(end: end, ledger: ledger, system: system, now: now, reason: "imup")
        ledger = d.ledgerAfter
        persisted.append(ledger)                    // saveLedger() before any cancel
        d.stop.forEach(kit.stop)
        d.cancel.forEach { kit.cancel($0) }
        var left = DismissalVerify.remaining(of: d.cancel, in: kit.list(now: now))
        var attempts = 1
        for _ in DismissalVerify.retryDelays where !left.isEmpty {
            for a in left { kit.stop(a.id); kit.cancel(a.id) }
            attempts += 1
            left = DismissalVerify.remaining(of: d.cancel, in: kit.list(now: now))
        }
        return (d, attempts)
    }

    /// AlarmEngine.reconcileOnce (pure part + application).
    @discardableResult
    func reconcile(_ kit: FakeAlarmKit, _ ledger: inout Ledger, desired: [Occurrence], now: Date) -> ReconcilePlan {
        let p = Reconciler.plan(desired: desired, ledger: ledger, system: kit.list(now: now), now: now, budget: 720)
        p.stop.forEach(kit.stop)
        p.cancel.forEach { kit.cancel($0) }
        ledger.drop(p.dropKeys)                     // as AlarmEngine: departed IDs kept in `retired`
        ledger.forget(p.forget)
        for k in Array(ledger.occurrences.keys) {
            let kept = (ledger.occurrences[k]?.alarms ?? [:]).filter { !p.cancel.contains($0.key) }
            ledger.occurrences[k]?.alarms = kept
        }
        for req in p.toSchedule {
            var armed = ledger.occurrences[req.occurrence.key]
                ?? ArmedOccurrence(key: req.occurrence.key, start: req.occurrence.start, end: req.occurrence.end,
                                   scheduleIDs: req.occurrence.scheduleIDs, profile: req.occurrence.profile)
            for d in req.missing { let id = UUID(); armed.alarms[id] = d; kit.add(id, d) }
            ledger.occurrences[req.occurrence.key] = armed
        }
        return p
    }

    /// AlarmEngine.guardDismissed.
    @discardableResult
    func runGuard(_ kit: FakeAlarmKit, _ ledger: Ledger, now: Date) -> [PostDismissalHit] {
        let hits = PostDismissalGuard.hits(ledger: ledger, system: kit.list(now: now), now: now)
        for h in hits { if h.isAlerting { kit.stop(h.id) }; kit.cancel(h.id) }
        return hits
    }

    func sessionIDs(_ ledger: Ledger, _ occ: Occurrence) -> Set<UUID> { Set(ledger.occurrences[occ.key]?.everyID.keys ?? [:].keys) }

    // MARK: - 1. Dismissal then immediate reconcile

    func testDismissalThenImmediateReconcileLeavesNothingAndDoesNotRearm() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0), tomorrow = morning(t0.addingTimeInterval(86_400))
        arm(today, kit, &ledger); arm(tomorrow, kit, &ledger)
        let ids = sessionIDs(ledger, today)
        let now = t0.addingTimeInterval(65)
        endMorning(kit, &ledger, now: now, persisted: &saved)
        XCTAssertTrue(kit.ids.isDisjoint(with: ids))
        let p = reconcile(kit, &ledger, desired: [today, tomorrow], now: now.addingTimeInterval(0.1))
        XCTAssertTrue(p.toSchedule.isEmpty, "the ended morning is never topped up")
        XCTAssertEqual(p.skippedDismissed, [today.key])
        XCTAssertTrue(kit.ids.isDisjoint(with: ids))
        XCTAssertNotNil(ledger.tombstones[today.key])
        XCTAssertEqual(Set(ledger.tombstones[today.key]!.ids.keys), ids, "tombstone holds every pulse of the session")
    }

    func testTombstoneIsPersistedBeforeAnyCancel() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0); arm(today, kit, &ledger)
        let (d, _) = endMorning(kit, &ledger, now: t0.addingTimeInterval(30), persisted: &saved)
        XCTAssertEqual(saved.count, 1)
        XCTAssertNotNil(saved[0].tombstones[today.key], "first write already carries the tombstone")
        XCTAssertTrue(saved[0].isDismissed(today))
        XCTAssertEqual(Set(saved[0].tombstones[today.key]!.ids.keys), d.cancel)
    }

    /// Killed right after the persist, before a single cancel: relaunch finishes the job.
    func testKilledMidDismissalRelaunchFinishesTheJobWithoutRearming() throws {
        let kit = FakeAlarmKit(); var ledger = Ledger()
        let today = morning(t0); arm(today, kit, &ledger)
        let now = t0.addingTimeInterval(40)
        let system = kit.list(now: now)
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900)
        let d = DismissalPlan.make(end: end, ledger: ledger, system: system, now: now, reason: "imup")
        let disk = try JSONEncoder().encode(d.ledgerAfter)        // persisted, then the process dies
        var relaunched = try JSONDecoder().decode(Ledger.self, from: disk)
        let p = reconcile(kit, &relaunched, desired: [today], now: now.addingTimeInterval(20))
        XCTAssertTrue(p.toSchedule.isEmpty)
        XCTAssertEqual(p.tombstoned.count, today.count)
        XCTAssertFalse(p.stop.isEmpty, "ringing pulses of the ended morning are stopped too")
        XCTAssertTrue(kit.ids.isEmpty)
    }

    // MARK: - 2. Reconcile racing dismissal

    func testReconcileRacingDismissalCannotResurrectTheMorning() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0)
        // Partly armed: the second half is missing, so a reconcile wants to top it up.
        arm(today, kit, &ledger)
        let secondHalf = ledger.occurrences[today.key]!.alarms.filter { $0.value > t0.addingTimeInterval(400) }
        for (id, _) in secondHalf { kit.entries[id] = nil }
        let now = t0.addingTimeInterval(60)
        // Reconcile computes its plan from the ledger BEFORE I'M UP ...
        let stale = Reconciler.plan(desired: [today], ledger: ledger, system: kit.list(now: now), now: now, budget: 720)
        XCTAssertFalse(stale.toSchedule.isEmpty)
        // ... I'M UP runs while the arming pass awaits AlarmKit ...
        endMorning(kit, &ledger, now: now, persisted: &saved)
        // ... and the pass resumes: AlarmEngine.apply schedules one, sees isDismissed, aborts.
        let req = stale.toSchedule[0]
        let lateID = UUID(); kit.add(lateID, req.missing[0])
        XCTAssertTrue(ledger.isDismissed(req.occurrence), "apply's abort check sees the dismissal")
        kit.cancelFailures[lateID] = 1                                   // and its cancel fails
        kit.cancel(lateID)
        ledger.tombstoneLateArmed(req.occurrence, ids: [lateID: req.missing[0]], now: now)
        XCTAssertNotNil(ledger.tombstone(for: lateID))
        // The follow-up reconcile cancels the survivor even though it is imminent.
        let p = reconcile(kit, &ledger, desired: [today], now: req.missing[0].addingTimeInterval(-20))
        XCTAssertTrue(p.cancel.contains(lateID))
        XCTAssertTrue(p.toSchedule.isEmpty)
        XCTAssertTrue(kit.ids.isEmpty)
    }

    // MARK: - 3/4. Late or hidden pulses (Clock alarm presented first)

    /// The 7 Dec replay. Clock alarm presented 06:30:00–06:30:30: WakeLock pulses due meanwhile
    /// sit hidden. Opening the app reconciles (they are not listed, so they are "forgotten").
    /// I'M UP at 06:31:30. Three hidden pulses surface ~1 min later.
    func testSevenDecemberReplay_hiddenPulsesSurfacingAfterImUpAreStoppedByTheGuard() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0), tomorrow = morning(t0.addingTimeInterval(86_400))
        arm(today, kit, &ledger); arm(tomorrow, kit, &ledger)
        let todays = ledger.occurrences[today.key]!.alarms.sorted { $0.value < $1.value }.map(\.key)
        let hiddenThree = Array(todays[4..<7])            // due 06:30:20, :25, :30
        hiddenThree.forEach { kit.hidden.insert($0) }
        // 06:31:10, app opened: foreground reconcile forgets what AlarmKit doesn't list.
        reconcile(kit, &ledger, desired: [today, tomorrow], now: t0.addingTimeInterval(70))
        XCTAssertEqual(Set(ledger.occurrences[today.key]!.departed.keys), Set(hiddenThree), "not listed: forgotten but remembered")
        // 06:31:30 I'M UP.
        let (d, _) = endMorning(kit, &ledger, now: t0.addingTimeInterval(90), persisted: &saved)
        XCTAssertTrue(Set(hiddenThree).isSubset(of: d.cancel), "departed IDs are cancelled too")
        XCTAssertTrue(Set(hiddenThree).isSubset(of: d.stop), "already-due pulses get stop() as well")
        XCTAssertEqual(kit.ids.intersection(Set(todays)), Set(hiddenThree), "the OS ignored stop/cancel while hidden")
        // 06:32:30 they surface, one at a time.
        var hits: [PostDismissalHit] = []
        for (i, id) in hiddenThree.enumerated() {
            kit.surface(id)
            hits += runGuard(kit, ledger, now: t0.addingTimeInterval(150 + Double(i)))
        }
        XCTAssertEqual(hits.map(\.id), hiddenThree)
        XCTAssertTrue(hits.allSatisfy { $0.isAlerting && $0.secondsSinceDismissal >= 60 && ($0.lateness ?? 0) > 100 })
        XCTAssertTrue(kit.ids.isDisjoint(with: Set(todays)), "every pulse of the morning is gone")
        XCTAssertEqual(kit.ids, Set(ledger.occurrences[tomorrow.key]!.alarms.keys), "tomorrow untouched")
        XCTAssertTrue(Reconciler.health(of: tomorrow, ledger: ledger, system: kit.list(now: t0.addingTimeInterval(200)),
                                        now: t0.addingTimeInterval(200)).isComplete)
    }

    /// The same replay with the pre-fix rules: no tombstone, so a surfacing pulse is an untracked
    /// orphan, and reconcile protects it (ringing / imminent). This is the code-level gap.
    func testPreFixRulesLeaveASurfacingPulseRinging() {
        let survivor = SystemAlarm(id: UUID(), fireDate: t0.addingTimeInterval(25), isAlerting: true)
        let imminent = SystemAlarm(id: UUID(), fireDate: t0.addingTimeInterval(130), isAlerting: false)
        var legacy = Ledger()
        legacy.dismiss(key: morning(t0).key, start: t0, end: morning(t0).end, scheduleIDs: [schedule])
        let now = t0.addingTimeInterval(100)
        let old = Reconciler.plan(desired: [morning(t0)], ledger: legacy, system: [survivor, imminent], now: now, budget: 720)
        XCTAssertTrue(old.cancel.isEmpty, "pre-fix: an untracked ringing/imminent alarm is never touched")
        var fixed = legacy
        fixed.tombstones[morning(t0).key] = SessionTombstone(key: morning(t0).key, start: t0, end: morning(t0).end,
                                                            ids: [survivor.id: survivor.fireDate!, imminent.id: imminent.fireDate!],
                                                            dismissedAt: t0.addingTimeInterval(90), reason: "imup")
        let new = Reconciler.plan(desired: [morning(t0)], ledger: fixed, system: [survivor, imminent], now: now, budget: 720)
        XCTAssertEqual(new.cancel, [survivor.id, imminent.id])
        XCTAssertEqual(new.stop, [survivor.id])
    }

    /// A pulse whose fire date passed while another alarm was presented, not reported alerting
    /// (published late): I'M UP stops it as well as cancelling it, and its lateness is flagged.
    func testPulseLateBecauseNativeAlarmWasRingingIsStoppedAndFlagged() {
        var ledger = Ledger(); let kit = FakeAlarmKit()
        let today = morning(t0); arm(today, kit, &ledger)
        let now = t0.addingTimeInterval(31)
        // AlarmKit still reports the overdue pulses as scheduled (not alerting).
        let system = kit.list(now: now).map { SystemAlarm(id: $0.id, fireDate: $0.fireDate, isAlerting: false) }
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900)
        let overdue = Set(system.filter { $0.fireDate! <= now.addingTimeInterval(5) }.map(\.id))
        XCTAssertTrue(end.stop.isEmpty)
        XCTAssertEqual(end.stopDue, overdue)
        XCTAssertTrue(end.stopDue.isDisjoint(with: end.stop))
        let text = AlertTiming.describe(fireDate: t0, observedAt: t0.addingTimeInterval(31), clock: { _ in "06:30:00" })
        XCTAssertTrue(text.contains("+31 s late") && text.contains("another alarm"))
        XCTAssertEqual(AlertTiming.describe(fireDate: t0, observedAt: t0.addingTimeInterval(1), clock: { _ in "x" }), " (due x, on time)")
        XCTAssertEqual(AlertTiming.describe(fireDate: nil, observedAt: t0, clock: { _ in "x" }), "")
    }

    // MARK: - 5. Cancel failure then retry

    func testCancelFailureIsRetriedWithBackoffUntilConfirmed() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0); arm(today, kit, &ledger)
        let ids = ledger.occurrences[today.key]!.alarms.filter { $0.value > t0.addingTimeInterval(100) }.map(\.key)
        kit.cancelFailures[ids[10]] = 2; kit.cancelFailures[ids[20]] = 1
        let (d, attempts) = endMorning(kit, &ledger, now: t0.addingTimeInterval(10), persisted: &saved)
        XCTAssertEqual(attempts, 2, "one retry (stop + cancel again) removed them")
        XCTAssertTrue(DismissalVerify.remaining(of: d.cancel, in: kit.list(now: t0)).isEmpty)
        XCTAssertLessThanOrEqual(attempts, DismissalVerify.retryDelays.count + 1)
        XCTAssertEqual(DismissalVerify.summary(requested: 10, cancelErrors: 2, left: 1, attempts: 3),
                       "requested 10, confirmed gone 9, still present 1, cancel errors 2 (expected for already-fired pulses), attempts 3")
    }

    func testCancelThatKeepsFailingIsFinishedByTheNextReconcileAndTheGuard() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0); arm(today, kit, &ledger)
        let stuck = ledger.occurrences[today.key]!.alarms.first { $0.value == t0.addingTimeInterval(120) }!.key
        kit.deaf.insert(stuck)
        let (_, attempts) = endMorning(kit, &ledger, now: t0.addingTimeInterval(60), persisted: &saved)
        XCTAssertEqual(attempts, DismissalVerify.retryDelays.count + 1, "every retry used, then reported")
        XCTAssertEqual(kit.ids, [stuck])
        kit.deaf.remove(stuck)
        let p = reconcile(kit, &ledger, desired: [today], now: t0.addingTimeInterval(100))   // imminent: 20 s
        XCTAssertEqual(p.tombstoned, [stuck])
        XCTAssertTrue(kit.ids.isEmpty)
    }

    // MARK: - 6. Stale ledger IDs

    func testStaleLedgerIDsAndUntrackedPulsesInTheWindow() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0); arm(today, kit, &ledger)
        let stale = UUID(); ledger.occurrences[today.key]!.alarms[stale] = t0.addingTimeInterval(300) // not in AlarmKit
        let untracked = UUID(); kit.add(untracked, t0.addingTimeInterval(200))                       // not in ledger
        let later = UUID(); kit.add(later, t0.addingTimeInterval(4 * 3600))                          // outside window
        let (d, _) = endMorning(kit, &ledger, now: t0.addingTimeInterval(20), persisted: &saved)
        XCTAssertTrue(d.cancel.contains(untracked))
        XCTAssertTrue(d.cancel.contains(stale), "cancelling a stale ID is harmless")
        XCTAssertFalse(d.cancel.contains(later))
        XCTAssertEqual(kit.ids, [later])
        XCTAssertNotNil(ledger.tombstone(for: untracked))
    }

    // MARK: - 7. Duplicate chains / overlapping occurrences

    func testReKeyedDuplicateChainEndsTogetherAndOtherCommitmentKeepsRinging() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let a = morning(t0)
        let b = morning(t0.addingTimeInterval(1), minutes: 20)          // same schedule, re-keyed copy
        arm(a, kit, &ledger); arm(b, kit, &ledger)
        let workSchedule = UUID()
        let work = Occurrence(start: t0, end: t0.addingTimeInterval(600), intervalSeconds: 5, scheduleIDs: [workSchedule],
                              profile: SequenceProfile(kind: .work, deskLock: true))
        arm(work, kit, &ledger)
        let workIDs = Set(ledger.occurrences[work.key]!.alarms.keys)
        let (d, _) = endMorning(kit, &ledger, now: t0.addingTimeInterval(45), persisted: &saved)
        XCTAssertTrue(d.cancel.isDisjoint(with: workIDs))
        XCTAssertEqual(kit.ids, workIDs, "both copies of the wake chain gone, the Desk Lock session untouched")
        XCTAssertNil(ledger.occurrences[b.key])
        XCTAssertTrue(ledger.tombstonedIDs.isDisjoint(with: workIDs))
        let p = reconcile(kit, &ledger, desired: [a, b, work], now: t0.addingTimeInterval(46))
        XCTAssertTrue(p.toSchedule.allSatisfy { $0.occurrence.key == work.key })
    }

    // MARK: - 8. Two mornings ahead: tomorrow untouched

    func testTomorrowAndTheDayAfterAreUntouchedByDismissalReconcileAndGuard() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0), d1 = morning(t0.addingTimeInterval(86_400)), d2 = morning(t0.addingTimeInterval(2 * 86_400))
        arm(today, kit, &ledger); arm(d1, kit, &ledger); arm(d2, kit, &ledger)
        let future = Set(ledger.occurrences[d1.key]!.alarms.keys).union(ledger.occurrences[d2.key]!.alarms.keys)
        endMorning(kit, &ledger, now: t0.addingTimeInterval(120), persisted: &saved)
        for off in DismissalVerify.sweepOffsets { runGuard(kit, ledger, now: t0.addingTimeInterval(120 + off)) }
        let p = reconcile(kit, &ledger, desired: [today, d1, d2], now: t0.addingTimeInterval(500))
        XCTAssertTrue(p.isNoOp)
        XCTAssertEqual(kit.ids, future)
        XCTAssertFalse(ledger.isDismissed(d1)); XCTAssertFalse(ledger.isDismissed(d2))
        XCTAssertTrue(ledger.tombstonedIDs.isDisjoint(with: future))
    }

    // MARK: - 9. System Stop on one pulse does NOT end the session (unchanged)

    func testSystemStopOnOnePulseEndsOnlyThatPulse() {
        let kit = FakeAlarmKit(); var ledger = Ledger()
        let today = morning(t0); arm(today, kit, &ledger)
        let first = ledger.occurrences[today.key]!.alarms.first { $0.value == t0 }!.key
        kit.stop(first)                                                  // Watch / lock-screen Stop
        XCTAssertNil(ledger.tombstone(for: first), "the stop intent finds no dismissed session")
        let p = reconcile(kit, &ledger, desired: [today], now: t0.addingTimeInterval(2))
        XCTAssertTrue(p.cancel.isEmpty && p.stop.isEmpty && p.toSchedule.isEmpty, "not re-created, nothing else touched")
        XCTAssertEqual(kit.ids.count, today.count - 1, "the rest of the morning keeps coming")
        XCTAssertTrue(runGuard(kit, ledger, now: t0.addingTimeInterval(3)).isEmpty)
        XCTAssertFalse(ledger.isDismissed(today))
        XCTAssertNotNil(ledger.occurrences[today.key]!.departed[first], "remembered as departed, never re-armed")
    }

    // MARK: - 10. Dismissal across a spacing change

    func testDismissalAcrossASpacingChangeCoversPulsesPastTheNewWindow() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let old = morning(t0, minutes: 30, interval: 5)       // armed at 5 s × 30 min
        arm(old, kit, &ledger)
        let new = morning(t0, minutes: 15, interval: 8)       // settings changed mid-morning
        reconcile(kit, &ledger, desired: [new], now: t0.addingTimeInterval(30))
        let late = ledger.occurrences[old.key]!.alarms.filter { $0.value > new.end }.map(\.key)
        XCTAssertFalse(late.isEmpty, "running sequence kept; some pulses fall after the new window's end")
        endMorning(kit, &ledger, now: t0.addingTimeInterval(40), persisted: &saved)
        XCTAssertTrue(kit.ids.isEmpty)
        XCTAssertTrue(Set(late).isSubset(of: ledger.tombstonedIDs))
        let p = reconcile(kit, &ledger, desired: [new], now: t0.addingTimeInterval(41))
        XCTAssertTrue(p.toSchedule.isEmpty, "neither spacing re-arms the ended morning")
        XCTAssertTrue(ledger.isDismissed(new))
    }

    // MARK: - 11. App relaunch after dismissal

    func testRelaunchAfterDismissalDoesNotRearmAndKeepsTheTombstone() throws {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0), tomorrow = morning(t0.addingTimeInterval(86_400))
        arm(today, kit, &ledger); arm(tomorrow, kit, &ledger)
        endMorning(kit, &ledger, now: t0.addingTimeInterval(70), persisted: &saved)
        var relaunched = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))   // force quit + relaunch
        XCTAssertEqual(relaunched, ledger)
        let p = reconcile(kit, &relaunched, desired: [today, tomorrow], now: t0.addingTimeInterval(200))
        XCTAssertTrue(p.isNoOp)
        XCTAssertEqual(relaunched.tombstones[today.key]?.ids.count, today.count)
        relaunched.pruneDismissed(now: today.end.addingTimeInterval(86_401))
        XCTAssertTrue(relaunched.tombstones.isEmpty, "pruned a day after the session")
    }

    // MARK: - Compatibility and no-ops

    func testOldLedgerAndOccurrenceJSONDecodeWithoutTombstonesOrDeparted() throws {
        let json = #"{"occurrences":{"k":{"key":"k","start":0,"end":10,"alarms":[]}},"dismissed":{}}"#.data(using: .utf8)!
        let l = try JSONDecoder().decode(Ledger.self, from: json)
        XCTAssertTrue(l.tombstones.isEmpty)
        XCTAssertTrue(l.occurrences["k"]!.departed.isEmpty)
    }

    func testStrayPressRecordsNoTombstone() {
        let d = DismissalPlan.make(end: EndPlan(), ledger: Ledger(), system: [], now: t0, reason: "imup")
        XCTAssertNil(d.tombstone)
        XCTAssertEqual(d.ledgerAfter, Ledger())
    }

    func testEmergencyKeepsTombstonesAndTombstonesDepartedIDs() {
        var occ = ArmedOccurrence(key: "k", start: t0, end: t0.addingTimeInterval(100), scheduleIDs: [schedule])
        let live = UUID(), gone = UUID()
        occ.alarms[live] = t0.addingTimeInterval(50); occ.departed[gone] = t0
        var l = Ledger(); l.occurrences["k"] = occ
        l = DismissalPlan.tombstoning([occ], in: l, now: t0, reason: "emergency")
        XCTAssertEqual(Set(l.tombstones["k"]!.ids.keys), [live, gone])
        let after = EmergencyDisarmRules.ledgerAfterDisarm(l)
        XCTAssertTrue(after.occurrences.isEmpty)
        XCTAssertEqual(after.tombstones, l.tombstones)
    }

    /// Tombstones act on pulse IDs only: they never change which mornings are re-armed (e.g. an
    /// emergency before a morning starts, then Resume, re-arms it with new IDs exactly as before).
    func testTombstoneAloneNeverBlocksRearming() {
        let kit = FakeAlarmKit(); var l = Ledger()
        let today = morning(t0.addingTimeInterval(600)); arm(today, kit, &l)
        let old = l.occurrences[today.key]!
        l = DismissalPlan.tombstoning([old], in: l, now: t0, reason: "emergency")
        l = EmergencyDisarmRules.ledgerAfterDisarm(l)
        old.alarms.keys.forEach { kit.cancel($0) }
        XCTAssertFalse(l.isDismissed(today))
        let p = reconcile(kit, &l, desired: [today], now: t0.addingTimeInterval(60))
        XCTAssertEqual(p.toSchedule.first?.missing.count, today.count, "re-armed in full with new IDs")
        XCTAssertTrue(PostDismissalGuard.hits(ledger: l, system: kit.list(now: t0), now: t0).isEmpty)
    }

    func testUntrackedAlertInADismissedWindowIsOnlyReportedByDefault() {
        var l = Ledger()
        l.tombstones["k"] = SessionTombstone(key: "k", start: t0, end: t0.addingTimeInterval(900), ids: [UUID(): t0],
                                             dismissedAt: t0.addingTimeInterval(60), reason: "imup")
        let stray = SystemAlarm(id: UUID(), fireDate: t0.addingTimeInterval(100), isAlerting: true)
        XCTAssertEqual(PostDismissalGuard.untrackedInWindow(ledger: l, system: [stray], now: t0.addingTimeInterval(120)), [stray.id])
        XCTAssertTrue(PostDismissalGuard.hits(ledger: l, system: [stray], now: t0.addingTimeInterval(120)).isEmpty,
                      "the guard never acts on an ID it can't attribute")
        XCTAssertFalse(DismissalLifecycleFlags.guardUntrackedInWindow)
        XCTAssertTrue(DismissalLifecycleFlags.postDismissalGuard)
    }

    func testPulseNumbersAndSweepWindow() {
        let ids = (0..<5).map { _ in UUID() }
        var map: [UUID: Date] = [:]
        for (i, id) in ids.enumerated() { map[id] = t0.addingTimeInterval(Double(i * 5)) }
        let t = SessionTombstone(key: "k", start: t0, end: t0.addingTimeInterval(20), ids: map, dismissedAt: t0, reason: "imup")
        XCTAssertEqual(t.pulseNumber(of: ids[3]), 4)
        XCTAssertTrue(PostDismissalGuard.sweepActive(t, now: t0.addingTimeInterval(300)))
        XCTAssertFalse(PostDismissalGuard.sweepActive(t, now: t0.addingTimeInterval(400)))
    }
}
