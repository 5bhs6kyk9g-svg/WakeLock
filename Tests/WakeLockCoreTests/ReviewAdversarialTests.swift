// Review of the dismissal lifecycle (docs/validation/DISMISSAL_LIFECYCLE.md, "Review fixes").
// The reviewer's adversarial tests A–E, adapted to assert the FIXED behaviour (C and D are kept
// as regression guards, E documents m5/m7, left as is), plus tests for M2, m1–m4, m6 and the
// "I'M UP, then the app is suspended within 1–2 s" field report.
import XCTest
@testable import WakeLockCore

extension DismissalLifecycleTests {
    // MARK: - m1. Hidden pulses surfacing after the session ended

    // A. Hidden pulses forgotten into `departed`; the session passes end+30 s; the first one
    // surfaces and the user presses I'M UP. FIXED: the surfaced departed ID targets its session,
    // so every hidden sibling is in the tombstone and the guard stops them when they surface.
    func testR_A_lateSurfacingAfterSessionEndAttributesDepartedSiblings() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0), tomorrow = morning(t0.addingTimeInterval(86_400))
        arm(today, kit, &ledger); arm(tomorrow, kit, &ledger)
        let todays = ledger.occurrences[today.key]!.alarms.sorted { $0.value < $1.value }.map(\.key)
        let lastThree = Array(todays.suffix(3))                 // hidden behind a Clock alarm
        lastThree.forEach { kit.hidden.insert($0) }
        for id in todays.dropLast(3) { kit.stop(id) }
        reconcile(kit, &ledger, desired: [today, tomorrow], now: today.end)
        XCTAssertEqual(Set(ledger.occurrences[today.key]?.departed.keys ?? [:].keys).intersection(lastThree), Set(lastThree))
        kit.surface(lastThree[0])
        let now = today.end.addingTimeInterval(65)
        let (d, _) = endMorning(kit, &ledger, now: now, persisted: &saved)
        XCTAssertEqual(d.tombstone?.key, today.key, "attributed to its own session, not 'untracked-…'")
        XCTAssertTrue(d.cancel.contains(lastThree[0]))
        XCTAssertTrue(Set(lastThree).isSubset(of: d.cancel), "hidden siblings are recent: cancelled too")
        XCTAssertNotNil(ledger.tombstone(for: lastThree[2]))
        XCTAssertFalse(ledger.isDismissed(tomorrow))
        kit.surface(lastThree[1])
        XCTAssertEqual(runGuard(kit, ledger, now: now.addingTimeInterval(30)).map(\.id), [lastThree[1]])
        kit.surface(lastThree[2])
        let p = reconcile(kit, &ledger, desired: [today, tomorrow], now: now.addingTimeInterval(31))
        XCTAssertTrue(p.cancel.contains(lastThree[2]) && p.stop.contains(lastThree[2]), "reconcile step 0 also stops it")
        XCTAssertTrue(kit.ids.isDisjoint(with: Set(todays)))
        XCTAssertEqual(kit.ids, Set(ledger.occurrences[tomorrow.key]!.alarms.keys), "tomorrow untouched")
    }

    // A2. Same, but reconcile already DROPPED the finished session: its departed IDs were kept in
    // `Ledger.retired`, so the surfacing pulse is still attributed.
    func testM1_droppedSessionDepartedIDsAreKeptAndAttributed() throws {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0), tomorrow = morning(t0.addingTimeInterval(86_400))
        arm(today, kit, &ledger); arm(tomorrow, kit, &ledger)
        let todays = ledger.occurrences[today.key]!.alarms.sorted { $0.value < $1.value }.map(\.key)
        let lastThree = Array(todays.suffix(3))
        lastThree.forEach { kit.hidden.insert($0) }
        for id in todays.dropLast(3) { kit.stop(id) }
        reconcile(kit, &ledger, desired: [today, tomorrow], now: today.end)
        let p = reconcile(kit, &ledger, desired: [today, tomorrow], now: today.end.addingTimeInterval(40))
        XCTAssertTrue(p.dropKeys.contains(today.key))
        XCTAssertNil(ledger.occurrences[today.key])
        XCTAssertTrue(Set(lastThree).isSubset(of: Set(ledger.retired[today.key]?.departed.keys ?? [:].keys)))
        XCTAssertTrue(ledger.retired[today.key]?.alarms.isEmpty ?? false, "never counted as present")
        // Round trip, and a v1.2 ledger (no `retired`) still decodes.
        XCTAssertEqual(try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger)), ledger)
        kit.surface(lastThree[0])
        let now = today.end.addingTimeInterval(70)
        let (d, _) = endMorning(kit, &ledger, now: now, persisted: &saved)
        XCTAssertEqual(d.tombstone?.key, today.key)
        XCTAssertEqual(Set(d.tombstone!.ids.keys).intersection(lastThree), Set(lastThree))
        XCTAssertNil(ledger.retired[today.key], "attributed: moved into the tombstone")
        XCTAssertFalse(ledger.isDismissed(tomorrow))
        kit.surface(lastThree[1]); kit.surface(lastThree[2])
        XCTAssertEqual(Set(runGuard(kit, ledger, now: now.addingTimeInterval(20)).map(\.id)), Set(lastThree.dropFirst()))
        XCTAssertEqual(kit.ids, Set(ledger.occurrences[tomorrow.key]!.alarms.keys))
        // Pruned a day after the session, like tombstones.
        var l = Ledger(); l.retired["k"] = ArmedOccurrence(key: "k", start: t0, end: t0)
        l.pruneDismissed(now: t0.addingTimeInterval(86_401))
        XCTAssertTrue(l.retired.isEmpty)
    }

    /// Without a surfaced pulse, nothing in `retired` is ever targeted (a stray press stays a no-op).
    func testM1_retiredSessionIsNotTargetedUnlessOneOfItsPulsesRings() {
        var l = Ledger()
        var r = ArmedOccurrence(key: "k", start: t0, end: t0.addingTimeInterval(900), scheduleIDs: [schedule])
        let hidden = UUID(); r.departed[hidden] = t0.addingTimeInterval(800); l.retired["k"] = r
        let now = t0.addingTimeInterval(1000)
        XCTAssertTrue(Reconciler.endPlan(ledger: l, system: [], now: now, earlyWindow: 3600, span: 900).isNoOp)
        let other = SystemAlarm(id: UUID(), fireDate: now, isAlerting: true)
        XCTAssertNil(Reconciler.endTarget(ledger: l, system: [other], now: now, earlyWindow: 3600))
        let surfaced = SystemAlarm(id: hidden, fireDate: r.departed[hidden], isAlerting: true)
        XCTAssertEqual(Reconciler.endTarget(ledger: l, system: [surfaced], now: now, earlyWindow: 3600)?.key, "k")
        XCTAssertNil(Reconciler.endTarget(ledger: l, system: [surfaced], now: now, earlyWindow: 3600, matching: { $0.deskLock }),
                     "commitments stay independent")
    }

    // MARK: - M2. Bounded calls at a late I'M UP

    /// A 30-minute morning stopped pulse by pulse, I'M UP at minute 29. FIXED: only pulses due in
    /// the last 10 minutes (and the listed ones) get calls; every pulse is still tombstoned.
    func testR_B_lateImUpCallsAreBounded() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0, minutes: 30); arm(today, kit, &ledger)
        var now = t0
        while now < t0.addingTimeInterval(29 * 60) {
            now = now.addingTimeInterval(60)
            for a in kit.list(now: now) where a.isAlerting { kit.stop(a.id) }
            reconcile(kit, &ledger, desired: [today], now: now)
        }
        kit.stopCalls = []; kit.cancelCalls = []
        let (d, attempts) = endMorning(kit, &ledger, now: now, persisted: &saved)
        let window = Int(DismissalScope.recentWindow / 5) + 2                       // 121 departed + 1 due within 5 s
        XCTAssertLessThanOrEqual(d.stop.count, window, "was 350")
        XCTAssertLessThanOrEqual(d.cancel.count, window + 12, "was 360")
        XCTAssertEqual(kit.stopCalls.count, d.stop.count)
        XCTAssertEqual(kit.cancelCalls.count, d.cancel.count)
        XCTAssertEqual(attempts, 1)
        XCTAssertEqual(d.tombstone?.ids.count, today.count, "every pulse still tombstoned")
        XCTAssertTrue(kit.ids.isEmpty)
    }

    /// Pulses WakeLock saw ring and stop get no call at all: only the listed ones are cancelled.
    func testM2_pulsesSeenStoppedGetNoCalls() {
        let kit = FakeAlarmKit(); var ledger = Ledger()
        let today = morning(t0, minutes: 30); arm(today, kit, &ledger)
        let now = t0.addingTimeInterval(29 * 60)
        let fired = Set(kit.list(now: now).filter(\.isAlerting).map(\.id))
        fired.forEach(kit.stop)
        reconcile(kit, &ledger, desired: [today], now: now)
        let system = kit.list(now: now)
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900,
                                     recentlyStopped: fired)
        XCTAssertTrue(end.stop.isEmpty)
        XCTAssertTrue(end.stopDue.isSubset(of: Set(system.map(\.id))), "only the listed pulse due within 5 s")
        XCTAssertEqual(end.cancel, Set(system.map(\.id)))
        XCTAssertEqual(end.tombstoneOnly, fired)
        let d = DismissalPlan.make(end: end, ledger: ledger, system: system, now: now, reason: "imup")
        XCTAssertEqual(d.tombstone?.ids.count, today.count)
        XCTAssertEqual(Set(d.cancelOrder), d.cancel)
        XCTAssertNil(d.ledgerAfter.occurrences[today.key])
    }

    /// A pulse due long ago but still LISTED (deaf/late) is always cancelled: the window only
    /// bounds unlisted ones.
    func testM2_listedPulsesAreAlwaysCancelledWhateverTheirAge() {
        let kit = FakeAlarmKit(); var ledger = Ledger()
        let today = morning(t0, minutes: 30); arm(today, kit, &ledger)
        let now = t0.addingTimeInterval(25 * 60)
        let system = kit.list(now: now).map { SystemAlarm(id: $0.id, fireDate: $0.fireDate, isAlerting: false) }
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900)
        XCTAssertEqual(end.cancel.count, today.count)
        XCTAssertTrue(end.tombstoneOnly.isEmpty)
    }

    // MARK: - Field report: I'M UP, then the app is suspended within 1–2 s

    /// I'M UP, then suspended right after the first synchronous pass (no retries, no sweeps).
    /// Every pulse AlarmKit lists is cancelled in that pass; only OS-hidden ones can survive,
    /// and they are tombstoned, so foreground / relaunch reconcile (step 0) or the guard ends them.
    func testImUpThenSuspendedAfterFirstPassOnlyHiddenPulsesSurvive() throws {
        let kit = FakeAlarmKit(); var ledger = Ledger()
        let today = morning(t0), tomorrow = morning(t0.addingTimeInterval(86_400))
        arm(today, kit, &ledger); arm(tomorrow, kit, &ledger)
        let todays = ledger.occurrences[today.key]!.alarms.sorted { $0.value < $1.value }.map(\.key)
        let hidden = Set(todays[4..<7]); hidden.forEach { kit.hidden.insert($0) }
        reconcile(kit, &ledger, desired: [today, tomorrow], now: t0.addingTimeInterval(70))
        let now = t0.addingTimeInterval(90)
        // AlarmEngine.endActive's synchronous part: persist, stop, cancel (ordered), stopDue.
        let system = kit.list(now: now)
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900,
                                     matching: { !$0.deskLock }, untrackedScope: [schedule])
        let d = DismissalPlan.make(end: end, ledger: ledger, system: system, now: now, reason: "imup")
        let disk = try JSONEncoder().encode(d.ledgerAfter)                 // saveLedger() first
        end.stop.forEach(kit.stop)
        d.cancelOrder.forEach { kit.cancel($0) }
        end.stopDue.forEach(kit.stop)
        // ---- suspended here ----
        XCTAssertEqual(kit.ids.intersection(Set(todays)), hidden, "every non-hidden pulse cancelled in the first pass")
        XCTAssertTrue(hidden.isSubset(of: d.cancel))
        // Later the hidden ones surface while suspended; foreground / relaunch reconcile ends them.
        hidden.forEach(kit.surface)
        var relaunched = try JSONDecoder().decode(Ledger.self, from: disk)
        let p = reconcile(kit, &relaunched, desired: [today, tomorrow], now: now.addingTimeInterval(120))
        XCTAssertEqual(p.tombstoned, hidden)
        XCTAssertTrue(p.toSchedule.isEmpty)
        XCTAssertEqual(kit.ids, Set(relaunched.occurrences[tomorrow.key]!.alarms.keys))
    }

    /// The cancel pass goes earliest-first, so if iOS suspends mid-pass the imminent pulses are gone.
    func testCancelOrderIsListedThenEarliestFirst() {
        let kit = FakeAlarmKit(); var ledger = Ledger()
        let today = morning(t0); arm(today, kit, &ledger)
        let now = t0.addingTimeInterval(30)
        let system = kit.list(now: now)
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900)
        let d = DismissalPlan.make(end: end, ledger: ledger, system: system, now: now, reason: "imup")
        let fire = ledger.occurrences[today.key]!.alarms
        let dates = d.cancelOrder.compactMap { fire[$0] }
        XCTAssertEqual(dates, dates.sorted())
        XCTAssertEqual(d.cancelOrder.count, d.cancel.count)
    }

    /// The v1.2 ordering (cancel first, save after, no background task) interrupted by suspension
    /// mid-pass: nothing was persisted, so when the app comes back the reconcile still sees a
    /// running, un-dismissed morning: the survivors keep ringing and cancelled ones are even
    /// re-armed. With "persist first" the same interruption is finished by reconcile step 0.
    func testV12OrderingInterruptedBySuspensionLeavesPulsesArmed() {
        let suspendAfter = 20
        // v1.2: the end plan's cancels, interrupted; the ledger save never ran.
        do {
            let kit = FakeAlarmKit(); var ledger = Ledger()
            let today = morning(t0); arm(today, kit, &ledger)
            let now = t0.addingTimeInterval(30)
            let end = Reconciler.endPlan(ledger: ledger, system: kit.list(now: now), now: now, earlyWindow: 3600, span: 900)
            end.stop.forEach(kit.stop)
            for id in end.cancel.prefix(suspendAfter) { kit.cancel(id) }
            // ---- suspended; the save after the cancels never happened ----
            let back = now.addingTimeInterval(60)
            let p = reconcile(kit, &ledger, desired: [today], now: back)
            XCTAssertFalse(ledger.isDismissed(today))
            XCTAssertFalse(kit.list(now: back).filter { $0.fireDate! > back }.isEmpty, "v1.2: pulses keep coming")
            XCTAssertFalse(p.toSchedule.isEmpty, "v1.2: cancelled pulses are even topped up again")
        }
        // This branch: persist first, same interruption.
        do {
            let kit = FakeAlarmKit(); var ledger = Ledger()
            let today = morning(t0); arm(today, kit, &ledger)
            let now = t0.addingTimeInterval(30)
            let system = kit.list(now: now)
            let end = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900)
            let d = DismissalPlan.make(end: end, ledger: ledger, system: system, now: now, reason: "imup")
            ledger = d.ledgerAfter
            end.stop.forEach(kit.stop)
            for id in d.cancelOrder.prefix(suspendAfter) { kit.cancel(id) }
            let back = now.addingTimeInterval(60)
            let p = reconcile(kit, &ledger, desired: [today], now: back)
            XCTAssertTrue(ledger.isDismissed(today))
            XCTAssertTrue(p.toSchedule.isEmpty)
            XCTAssertTrue(kit.ids.isEmpty, "reconcile step 0 finishes the job")
        }
    }

    // MARK: - m2. Re-entrancy / repeat press

    func testM2_pressWhileAnEndIsInProgressIsARepeat() {
        XCTAssertTrue(Reconciler.isRepeatPress(lastEnded: nil, now: t0, anyRinging: true, inProgress: true))
        XCTAssertTrue(Reconciler.isRepeatPress(lastEnded: t0, now: t0.addingTimeInterval(3), anyRinging: false))
        XCTAssertFalse(Reconciler.isRepeatPress(lastEnded: t0, now: t0.addingTimeInterval(3), anyRinging: true))
        // A pulse of the dismissed session ringing does not make the press a new one.
        var l = Ledger()
        let dead = UUID(), live = UUID()
        l.tombstones["k"] = SessionTombstone(key: "k", start: t0, end: t0, ids: [dead: t0], dismissedAt: t0, reason: "imup")
        XCTAssertFalse(PostDismissalGuard.anyLiveRinging(ledger: l, system: [SystemAlarm(id: dead, fireDate: t0, isAlerting: true)]))
        XCTAssertTrue(PostDismissalGuard.anyLiveRinging(ledger: l, system: [SystemAlarm(id: live, fireDate: t0, isAlerting: true)]))
    }

    /// A second press during the first one's retries must not end a backup within the hour.
    func testM2_secondPressDuringRetriesDoesNotEndTheBackup() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0)
        let backup = Occurrence(start: t0.addingTimeInterval(1800), end: t0.addingTimeInterval(2700), intervalSeconds: 5,
                                scheduleIDs: [UUID()])
        arm(today, kit, &ledger); arm(backup, kit, &ledger)
        let now = t0.addingTimeInterval(60)
        endMorning(kit, &ledger, now: now, persisted: &saved)
        // The engine sets lastImUp (provisional) and endInProgress before any await.
        let system = kit.list(now: now.addingTimeInterval(2))
        XCTAssertTrue(Reconciler.isRepeatPress(lastEnded: now, now: now.addingTimeInterval(2),
                                               anyRinging: PostDismissalGuard.anyLiveRinging(ledger: ledger, system: system),
                                               inProgress: true))
        XCTAssertEqual(Reconciler.endTarget(ledger: ledger, system: system, now: now.addingTimeInterval(2), earlyWindow: 3600)?.key,
                       backup.key, "what a non-repeat press would have ended")
    }

    // MARK: - m3. Emergency: bounded departed calls

    func testM3_emergencyDepartedCallsAreBoundedAndStopDueOnes() {
        let now = t0.addingTimeInterval(1500)
        var occ = ArmedOccurrence(key: "k", start: t0, end: t0.addingTimeInterval(1795), scheduleIDs: [schedule])
        var old: [UUID] = [], recent: [UUID] = []
        for i in 0..<200 { let id = UUID(); occ.departed[id] = t0.addingTimeInterval(Double(i * 4)); old.append(id) }   // < 800 s
        for i in 0..<10 { let id = UUID(); occ.departed[id] = now.addingTimeInterval(Double(-i * 5)); recent.append(id) }
        let future = UUID(); occ.departed[future] = now.addingTimeInterval(60)        // vanished before firing
        let listed = UUID(); occ.departed[listed] = now.addingTimeInterval(-5)         // listed again (surfaced)
        let seen = recent[3]
        let r = DismissalPlan.departedCalls([occ], listed: [listed], now: now, recentlyStopped: [seen])
        XCTAssertEqual(r.cancel, Set(recent).subtracting([seen]).union([future]))
        XCTAssertEqual(r.stop, Set(recent).subtracting([seen]))
        XCTAssertTrue(r.cancel.isDisjoint(with: old))
        // Tombstoning still covers every ID (old ones included).
        let l = DismissalPlan.tombstoning([occ], in: Ledger(), now: now, reason: "emergency")
        XCTAssertEqual(l.tombstones["k"]?.ids.count, occ.departed.count)
    }

    // MARK: - m4 / m6 / M1 helpers

    func testM4_restartingSweepsForTheSameKeySupersedesTheEarlierLoop() {
        var t = SweepTokens()
        let a = t.begin("k")
        let b = t.begin("k")
        XCTAssertFalse(t.isCurrent("k", a), "the earlier loop stops and can't end the new task")
        XCTAssertTrue(t.isCurrent("k", b))
        let c = t.begin("other")
        t.finish("k", a)                       // a stale finish changes nothing
        XCTAssertTrue(t.isCurrent("k", b))
        t.finish("k", b)
        XCTAssertFalse(t.isCurrent("k", b))
        XCTAssertTrue(t.isCurrent("other", c))
    }

    func testM6_guardLinesAreWrittenOncePerKey() {
        var once = LogOnce()
        XCTAssertTrue(once.first("x-a"))
        XCTAssertFalse(once.first("x-a"))
        XCTAssertTrue(once.first("x-p"))
    }

    /// M1: sweeps restarted by the Stop intent (later than 5 min after the dismissal) still run.
    func testM1_sweepRestartedByStopIntentRunsFromItsOwnStart() {
        let t = SessionTombstone(key: "k", start: t0, end: t0, ids: [:], dismissedAt: t0, reason: "imup")
        let restart = t0.addingTimeInterval(600)
        XCTAssertFalse(PostDismissalGuard.sweepActive(t, now: restart.addingTimeInterval(10)))
        XCTAssertTrue(PostDismissalGuard.sweepActive(t, now: restart.addingTimeInterval(10), since: restart))
        XCTAssertFalse(PostDismissalGuard.sweepActive(t, now: restart.addingTimeInterval(400), since: restart))
    }

    // MARK: - Regression guards kept from the review

    // C. Emergency .allFuture then Resume re-arms the started morning with fresh IDs under the
    // same key: the old tombstone must not touch the new pulses (guard, reconcile, stop intent).
    func testR_C_rearmAfterEmergencyResumeUntouched() {
        let kit = FakeAlarmKit(); var ledger = Ledger()
        let today = morning(t0); arm(today, kit, &ledger)
        let now = t0.addingTimeInterval(30)
        let started = EmergencyDisarmRules.overridden(in: ledger, alerting: [], now: now, earlyWindow: 3600)
        ledger = DismissalPlan.tombstoning(started, in: ledger, now: now, reason: "emergency")
        for a in kit.list(now: now) { kit.stop(a.id); kit.cancel(a.id) }
        ledger = EmergencyDisarmRules.ledgerAfterDisarm(ledger)
        XCTAssertNotNil(ledger.tombstones[today.key])
        reconcile(kit, &ledger, desired: [today], now: now.addingTimeInterval(5))
        let fresh = Set(ledger.occurrences[today.key]?.alarms.keys ?? [:].keys)
        XCTAssertFalse(fresh.isEmpty)
        XCTAssertTrue(runGuard(kit, ledger, now: now.addingTimeInterval(200)).isEmpty)
        let p2 = reconcile(kit, &ledger, desired: [today], now: now.addingTimeInterval(201))
        XCTAssertTrue(p2.tombstoned.isEmpty)
        XCTAssertTrue(fresh.isDisjoint(with: ledger.tombstonedIDs))
        var saved: [Ledger] = []
        endMorning(kit, &ledger, now: now.addingTimeInterval(210), persisted: &saved)
        XCTAssertTrue(kit.ids.isEmpty)
    }

    // D. A full v1.2-shaped ledger round trip (non-empty alarms dict, dismissed windows), with
    // none of the new fields (`tombstones`, `departed`, `retired`).
    func testR_D_v12LedgerDecodes() throws {
        var l = Ledger()
        let occ = morning(t0); var armed = ArmedOccurrence(key: occ.key, start: occ.start, end: occ.end, scheduleIDs: [schedule])
        armed.alarms[UUID()] = t0; armed.departed[UUID()] = t0
        l.occurrences[occ.key] = armed
        l.dismiss(key: "x", start: t0, end: t0, scheduleIDs: [schedule])
        l.tombstones["x"] = SessionTombstone(key: "x", start: t0, end: t0, ids: [UUID(): t0], dismissedAt: t0, reason: "imup")
        l.retired["r"] = ArmedOccurrence(key: "r", start: t0, end: t0)
        let enc = JSONEncoder()
        var obj = try JSONSerialization.jsonObject(with: enc.encode(l)) as! [String: Any]
        obj["tombstones"] = nil
        obj["retired"] = nil
        var occs = obj["occurrences"] as! [String: Any]; var o = occs[occ.key] as! [String: Any]; o["departed"] = nil; occs[occ.key] = o; obj["occurrences"] = occs
        let old = try JSONDecoder().decode(Ledger.self, from: JSONSerialization.data(withJSONObject: obj))
        XCTAssertEqual(old.occurrences[occ.key]?.alarms.count, 1)
        XCTAssertTrue(old.tombstones.isEmpty)
        XCTAssertTrue(old.retired.isEmpty)
        let rt = try JSONDecoder().decode(Ledger.self, from: enc.encode(l))
        XCTAssertEqual(rt, l)
    }

    // E. (m5/m7, code left as is.) An untracked alarm inside the ended window is cancelled and
    // tombstoned, as I'M UP already cancelled such orphans before the dismissal-lifecycle work.
    // Its own (not yet saved) session is not recorded as dismissed.
    func testR_E_untrackedPulsesInTheWindowAreTombstonedAsBefore() {
        let kit = FakeAlarmKit(); var ledger = Ledger(); var saved: [Ledger] = []
        let today = morning(t0); arm(today, kit, &ledger)
        let other = Occurrence(start: t0.addingTimeInterval(600), end: t0.addingTimeInterval(1500), intervalSeconds: 5,
                               scheduleIDs: [UUID()])
        var inflight: [UUID] = []
        for d in other.fireDates.prefix(15) { let id = UUID(); kit.add(id, d); inflight.append(id) }   // not in ledger yet
        endMorning(kit, &ledger, now: t0.addingTimeInterval(60), persisted: &saved)
        XCTAssertTrue(inflight.allSatisfy { ledger.tombstone(for: $0) != nil })
        XCTAssertFalse(ledger.isDismissed(other))
    }
}
