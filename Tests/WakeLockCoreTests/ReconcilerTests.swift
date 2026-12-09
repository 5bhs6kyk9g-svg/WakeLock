import XCTest
@testable import WakeLockCore

final class ReconcilerTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func occ(_ startOffset: TimeInterval, count: Int = 4, interval: Int = 5) -> Occurrence {
        let start = now.addingTimeInterval(startOffset)
        return Occurrence(start: start, end: start.addingTimeInterval(TimeInterval((count - 1) * interval)),
                          intervalSeconds: interval, scheduleIDs: [])
    }

    /// Simulates AlarmKit: applies a plan, returning the new ledger and system state.
    func apply(_ plan: ReconcilePlan, ledger: Ledger, system: [SystemAlarm]) -> (Ledger, [SystemAlarm]) {
        var ledger = ledger
        var system = system.filter { !plan.cancel.contains($0.id) }
        for key in plan.dropKeys { ledger.occurrences[key] = nil }
        for k in ledger.occurrences.keys {
            ledger.occurrences[k]!.alarms = ledger.occurrences[k]!.alarms.filter { !plan.forget.contains($0.key) && !plan.cancel.contains($0.key) }
        }
        for req in plan.toSchedule {
            var armed = ledger.occurrences[req.occurrence.key]
                ?? ArmedOccurrence(key: req.occurrence.key, start: req.occurrence.start, end: req.occurrence.end)
            for d in req.missing {
                let id = UUID()
                armed.alarms[id] = d
                system.append(SystemAlarm(id: id, fireDate: d, isAlerting: false))
            }
            ledger.occurrences[req.occurrence.key] = armed
        }
        return (ledger, system)
    }

    func testFreshArmSchedulesEverythingThenIsIdempotent() {
        let desired = [occ(3600), occ(90_000)]
        let p1 = Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: now, budget: 100)
        XCTAssertEqual(p1.toSchedule.map(\.missing.count), [4, 4])
        let (ledger, system) = apply(p1, ledger: Ledger(), system: [])
        XCTAssertEqual(system.count, 8)

        let p2 = Reconciler.plan(desired: desired, ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertTrue(p2.isNoOp, "second reconcile must not create duplicates")
        for o in desired {
            XCTAssertTrue(Reconciler.health(of: o, ledger: ledger, system: system, now: now).isComplete)
        }
    }

    func testMissingAlarmsAreToppedUp() {
        let desired = [occ(3600)]
        let (ledger, system) = apply(Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: now, budget: 100),
                                     ledger: Ledger(), system: [])
        let damaged = Array(system.dropFirst(2)) // two alarms vanished
        let h = Reconciler.health(of: desired[0], ledger: ledger, system: damaged, now: now)
        XCTAssertEqual(h.present, 2)
        XCTAssertFalse(h.isComplete)
        let p = Reconciler.plan(desired: desired, ledger: ledger, system: damaged, now: now, budget: 100)
        XCTAssertEqual(p.toSchedule.first?.missing.count, 2)
        XCTAssertEqual(p.forget.count, 2)
        let (l2, s2) = apply(p, ledger: ledger, system: damaged)
        XCTAssertTrue(Reconciler.health(of: desired[0], ledger: l2, system: s2, now: now).isComplete)
        XCTAssertEqual(s2.count, 4)
    }

    func testFutureOrphansAreCancelledButRingingOrphansAreNot() {
        let future = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(7200), isAlerting: false)
        let ringing = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(-10), isAlerting: true)
        let imminent = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(20), isAlerting: false)
        let p = Reconciler.plan(desired: [], ledger: Ledger(), system: [future, imminent], now: now, budget: 100)
        XCTAssertEqual(p.cancel, [future.id], "future orphan cancelled, imminent one kept")
        let q = Reconciler.plan(desired: [], ledger: Ledger(), system: [future, ringing, imminent], now: now, budget: 100)
        XCTAssertTrue(q.cancel.isEmpty, "nothing is cleaned up while an alarm rings")
    }

    func testUnwantedFutureOccurrenceIsCancelled() {
        let o = occ(3600)
        let (ledger, system) = apply(Reconciler.plan(desired: [o], ledger: Ledger(), system: [], now: now, budget: 100),
                                     ledger: Ledger(), system: [])
        let p = Reconciler.plan(desired: [], ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertEqual(p.cancel.count, 4)
        XCTAssertEqual(p.dropKeys, [o.key])
    }

    func testRunningOccurrenceIsNeverTouched() {
        let o = occ(30) // starts within the lead window
        var ledger = Ledger()
        var armed = ArmedOccurrence(key: o.key, start: o.start, end: o.end)
        var system: [SystemAlarm] = []
        for d in o.fireDates { let id = UUID(); armed.alarms[id] = d; system.append(.init(id: id, fireDate: d, isAlerting: false)) }
        ledger.occurrences[o.key] = armed
        // Even if the user deletes the schedule, a sequence about to ring stays.
        let p = Reconciler.plan(desired: [], ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertTrue(p.cancel.isEmpty)
        XCTAssertTrue(p.dropKeys.isEmpty)
    }

    func testRunningPartialOccurrenceIsToppedUpWithFutureDatesOnly() {
        let o = occ(-12, count: 10)          // started 12 s ago: fire dates -12, -7, -2, +3, +8, ...
        let p = Reconciler.plan(desired: [o], ledger: Ledger(), system: [], now: now, budget: 100)
        XCTAssertTrue(p.cancel.isEmpty)
        let missing = p.toSchedule.first?.missing ?? []
        XCTAssertFalse(missing.isEmpty)
        XCTAssertTrue(missing.allSatisfy { $0 > now.addingTimeInterval(5) }, "never re-create alarms that already rang")
        XCTAssertEqual(missing.count, 6)    // +8 … +33
    }

    func testOrphansAreLeftAloneWhileAnythingRings() {
        let ringing = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(-5), isAlerting: true)
        let laterOrphan = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(600), isAlerting: false)
        let p = Reconciler.plan(desired: [], ledger: Ledger(), system: [ringing, laterOrphan], now: now, budget: 100)
        XCTAssertTrue(p.cancel.isEmpty)
    }

    func testDismissalSurvivesKeyChange() {
        let original = occ(1800, count: 360)
        var ledger = Ledger()
        ledger.dismiss(key: original.key, start: original.start, end: original.end)
        // Same morning, but the user shortened the duration: new key, same window.
        let shorter = occ(1800, count: 240)
        XCTAssertNotEqual(original.key, shorter.key)
        let p = Reconciler.plan(desired: [shorter], ledger: ledger, system: [], now: now, budget: 1000)
        XCTAssertTrue(p.toSchedule.isEmpty)
        // A separate, later morning is unaffected.
        let later = occ(1800 + 3600, count: 10)
        XCTAssertEqual(Reconciler.plan(desired: [later], ledger: ledger, system: [], now: now, budget: 1000).toSchedule.count, 1)
    }

    /// Builds a ledger + AlarmKit state holding `o`'s alarms that are still in the future.
    func armedLedger(_ o: Occurrence) -> (Ledger, [SystemAlarm]) {
        var ledger = Ledger()
        var armed = ArmedOccurrence(key: o.key, start: o.start, end: o.end)
        var system: [SystemAlarm] = []
        for d in o.fireDates where d > now {
            let id = UUID(); armed.alarms[id] = d; system.append(.init(id: id, fireDate: d, isAlerting: false))
        }
        ledger.occurrences[o.key] = armed
        return (ledger, system)
    }

    func testKeyChangeMidSequenceDoesNotDuplicateRunningAlarms() {
        let original = occ(-12, count: 10)   // running: fire dates -12 ... +33
        let (ledger, system) = armedLedger(original)
        // Duration changed mid-sequence: same morning, new key.
        let longer = occ(-12, count: 20)     // -12 ... +83
        XCTAssertNotEqual(original.key, longer.key)
        let p = Reconciler.plan(desired: [longer], ledger: ledger, system: system, now: now, budget: 1000)
        XCTAssertTrue(p.cancel.isEmpty, "the running sequence is kept")
        let missing = p.toSchedule.first?.missing ?? []
        XCTAssertEqual(missing.count, 10, "only the extra fire dates, never a second copy of the running ones")
        XCTAssertTrue(missing.allSatisfy { $0 > original.end })
        let (_, s2) = apply(p, ledger: ledger, system: system)
        XCTAssertEqual(Set(s2.compactMap(\.fireDate)).count, s2.count, "no two alarms share a fire date")
    }

    func testImUpAfterKeyChangeMidSequenceLeavesNothingArmed() {
        let original = occ(-12, count: 10)
        let (l0, s0) = armedLedger(original)
        let longer = occ(-12, count: 20)
        let r = apply(Reconciler.plan(desired: [longer], ledger: l0, system: s0, now: now, budget: 1000), ledger: l0, system: s0)
        var ledger = r.0
        var system = r.1

        // I'M UP ends the original sequence (the one ringing), as the engine does.
        ledger.dismiss(key: original.key, start: original.start, end: original.end)
        let ended = Set(ledger.occurrences[original.key]?.alarms.keys.map { $0 } ?? [])
        ledger.occurrences[original.key] = nil
        system.removeAll { ended.contains($0.id) }
        XCTAssertFalse(system.isEmpty, "the extended copy of the morning is still in AlarmKit")

        // The reconcile after I'M UP must remove the rest of that morning, even though it is running.
        let q = Reconciler.plan(desired: [longer], ledger: ledger, system: system, now: now, budget: 1000)
        XCTAssertTrue(q.toSchedule.isEmpty)
        XCTAssertEqual(q.cancel, Set(system.map(\.id)))
        XCTAssertEqual(q.dropKeys, [longer.key])
    }

    func testRunningOccurrenceOverlappingDismissedWindowIsCancelledEvenIfRinging() {
        let o = occ(-12, count: 10)
        var (ledger, system) = armedLedger(o)
        system[0].isAlerting = true
        ledger.dismissedWindows.append(DismissedWindow(start: o.start, end: o.end))
        let p = Reconciler.plan(desired: [o], ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertEqual(p.cancel, Set(system.map(\.id)))
        XCTAssertTrue(p.toSchedule.isEmpty)
    }

    func testOldLedgerJSONWithoutWindowsDecodes() throws {
        let json = #"{"occurrences":{},"dismissed":{}}"#.data(using: .utf8)!
        XCTAssertEqual(try JSONDecoder().decode(Ledger.self, from: json), Ledger())
    }

    func testDismissedOccurrenceIsNeverRearmed() {
        let o = occ(1800)
        var ledger = Ledger()
        ledger.dismissed[o.key] = o.end
        let p = Reconciler.plan(desired: [o], ledger: ledger, system: [], now: now, budget: 100)
        XCTAssertTrue(p.toSchedule.isEmpty)
        XCTAssertTrue(p.chosen.isEmpty)
    }

    func testBudgetLimitsHorizonButAlwaysArmsNextMorning() {
        let desired = [occ(3600, count: 10), occ(90_000, count: 10), occ(180_000, count: 10)]
        let p = Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: now, budget: 20)
        XCTAssertEqual(p.chosen.map(\.key), [desired[0].key, desired[1].key])
        XCTAssertEqual(p.beyondBudget.map(\.key), [desired[2].key])

        let tiny = Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: now, budget: 1)
        XCTAssertEqual(tiny.chosen.map(\.key), [desired[0].key], "next morning is armed even over budget")
    }

    func testShrinkingBudgetCancelsFurthestOccurrence() {
        let desired = [occ(3600), occ(90_000)]
        let (ledger, system) = apply(Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: now, budget: 100),
                                     ledger: Ledger(), system: [])
        let p = Reconciler.plan(desired: desired, ledger: ledger, system: system, now: now, budget: 4)
        XCTAssertEqual(p.dropKeys, [desired[1].key])
        XCTAssertEqual(p.cancel.count, 4)
    }

    func testTimeZoneChangeReplacesFutureOccurrences() {
        let before = [occ(3600)]
        let (ledger, system) = apply(Reconciler.plan(desired: before, ledger: Ledger(), system: [], now: now, budget: 100),
                                     ledger: Ledger(), system: [])
        let after = [occ(3600 + 7200)] // same local time, new zone → different absolute start
        let p = Reconciler.plan(desired: after, ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertEqual(p.cancel.count, 4)
        XCTAssertEqual(p.toSchedule.first?.occurrence.key, after[0].key)
        let (_, s2) = apply(p, ledger: ledger, system: system)
        XCTAssertEqual(s2.count, 4, "old alarms removed, new ones added, no duplicates")
    }

    func testFinishedOccurrenceIsDropped() {
        let o = occ(-3600)
        var ledger = Ledger()
        ledger.occurrences[o.key] = ArmedOccurrence(key: o.key, start: o.start, end: o.end)
        let p = Reconciler.plan(desired: [], ledger: ledger, system: [], now: now, budget: 100)
        XCTAssertEqual(p.dropKeys, [o.key])
    }

    func testPruneDismissed() {
        var l = Ledger()
        l.dismissed["old"] = now.addingTimeInterval(-200_000)
        l.dismissed["new"] = now.addingTimeInterval(-100)
        l.pruneDismissed(now: now)
        XCTAssertEqual(Array(l.dismissed.keys), ["new"])
    }

    func testLedgerRoundTripsThroughJSON() throws {
        let o = occ(3600)
        let (ledger, system) = apply(Reconciler.plan(desired: [o], ledger: Ledger(), system: [], now: now, budget: 100),
                                     ledger: Ledger(), system: [])
        let decoded = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(decoded, ledger)
        XCTAssertTrue(Reconciler.plan(desired: [o], ledger: decoded, system: system, now: now, budget: 100).isNoOp)
    }

    // MARK: MVP failure scenarios

    func testImUpEndsOnlyThatMorningAndKeepsTheNext() {
        let today = occ(3600), tomorrow = occ(90_000)
        var (ledger, system) = apply(Reconciler.plan(desired: [today, tomorrow], ledger: Ledger(), system: [], now: now, budget: 100),
                                     ledger: Ledger(), system: [])
        // Morning rings; user presses I'M UP mid-sequence (simulated as the engine does it).
        let ringingNow = today.start.addingTimeInterval(6)
        let todayIDs = Set(ledger.occurrences[today.key]!.alarms.keys)
        system = system.filter { !todayIDs.contains($0.id) }
        ledger.dismiss(key: today.key, start: today.start, end: today.end)
        ledger.occurrences[today.key] = nil
        let p = Reconciler.plan(desired: [today, tomorrow], ledger: ledger, system: system, now: ringingNow, budget: 100)
        XCTAssertFalse(p.toSchedule.contains { $0.occurrence.key == today.key }, "ended morning must not be re-armed")
        XCTAssertTrue(p.cancel.isEmpty, "tomorrow must not be touched")
        XCTAssertTrue(Reconciler.health(of: tomorrow, ledger: ledger, system: system, now: ringingNow).isComplete)
    }

    func testPartialSchedulingIsToppedUpOnNextReconcile() {
        let o = occ(3600, count: 10)
        // Only 4 of 10 made it into AlarmKit (e.g. limit or error).
        var armed = ArmedOccurrence(key: o.key, start: o.start, end: o.end)
        var system: [SystemAlarm] = []
        for d in o.fireDates.prefix(4) { let id = UUID(); armed.alarms[id] = d; system.append(SystemAlarm(id: id, fireDate: d, isAlerting: false)) }
        var ledger = Ledger(); ledger.occurrences[o.key] = armed
        XCTAssertFalse(Reconciler.health(of: o, ledger: ledger, system: system, now: now).isComplete)
        let p = Reconciler.plan(desired: [o], ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertEqual(p.toSchedule.first?.missing.count, 6)
        let (l2, s2) = apply(p, ledger: ledger, system: system)
        XCTAssertTrue(Reconciler.health(of: o, ledger: l2, system: s2, now: now).isComplete)
    }

    func testTwoMorningsOf180FitThe360BudgetAndAThirdDoesNot() {
        let desired = [occ(3600, count: 180), occ(90_000, count: 180), occ(176_400, count: 180)]
        let p = Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: now, budget: 360)
        XCTAssertEqual(p.chosen.count, 2)
        XCTAssertEqual(p.toSchedule.reduce(0) { $0 + $1.missing.count }, 360)
    }

    // MARK: RC reliability audit helpers

    /// Adds every fire date of `o` (past ones too) to the ledger and AlarmKit state.
    /// `ringing` marks the alarm at that index as alerting.
    func arm(_ o: Occurrence, ledger: inout Ledger, system: inout [SystemAlarm],
             isTest: Bool = false, ringing: Int? = nil) {
        var armed = ArmedOccurrence(key: o.key, start: o.start, end: o.end, isTest: isTest)
        for (i, d) in o.fireDates.enumerated() {
            let id = UUID()
            armed.alarms[id] = d
            system.append(SystemAlarm(id: id, fireDate: d, isAlerting: i == ringing))
        }
        ledger.occurrences[o.key] = armed
    }

    // MARK: RC reliability audit: I'M UP target and end plan

    func testEndTargetPrefersRingingOverEarlierRunning() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let running = occ(-100, count: 40)  // started first, not ringing at this instant
        let ringing = occ(-20, count: 40)   // started later, ringing now
        arm(running, ledger: &ledger, system: &system)
        arm(ringing, ledger: &ledger, system: &system, ringing: 4)
        let t = Reconciler.endTarget(ledger: ledger, system: system, now: now, earlyWindow: 3600)
        XCTAssertEqual(t?.key, ringing.key)
    }

    func testEndTargetEarlyWindowBoundary() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let o = occ(3540) // starts in 59 min
        arm(o, ledger: &ledger, system: &system)
        XCTAssertEqual(Reconciler.endTarget(ledger: ledger, system: system, now: now, earlyWindow: 3600)?.key, o.key)
        let tooEarly = now.addingTimeInterval(-120) // 61 min before
        XCTAssertNil(Reconciler.endTarget(ledger: ledger, system: system, now: tooEarly, earlyWindow: 3600))
    }

    func testEndTargetIgnoresTrackedOccurrenceWithNoAlarmsLeftInAlarmKit() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let o = occ(600)
        arm(o, ledger: &ledger, system: &system)
        XCTAssertNil(Reconciler.endTarget(ledger: ledger, system: [], now: now, earlyWindow: 3600),
                     "nothing in AlarmKit: there is nothing for I'M UP to end")
    }

    func testEndPlanEndsTheMorningAndRecordsItsWindow() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let today = occ(-12, count: 20), tomorrow = occ(90_000)
        arm(today, ledger: &ledger, system: &system, ringing: 2)
        arm(tomorrow, ledger: &ledger, system: &system)
        let e = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 1800)
        XCTAssertEqual(e.target?.key, today.key)
        XCTAssertEqual(e.cancel, Set(ledger.occurrences[today.key]!.alarms.keys))
        XCTAssertEqual(e.stop.count, 1)
        XCTAssertEqual(e.dismissKey, today.key)
        XCTAssertEqual(e.dismissWindow, DismissedWindow(start: today.start, end: today.end))
        XCTAssertTrue(e.cancel.isDisjoint(with: Set(ledger.occurrences[tomorrow.key]!.alarms.keys)), "tomorrow untouched")
    }

    func testEndPlanForQuickTestRecordsNoDismissal() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let test = occ(15, count: 12)
        arm(test, ledger: &ledger, system: &system, isTest: true)
        let e = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 1800)
        XCTAssertEqual(e.target?.key, test.key)
        XCTAssertEqual(e.cancel.count, 12)
        XCTAssertNil(e.dismissWindow, "a Quick test must not suppress a real morning that overlaps it")
        XCTAssertNil(e.dismissKey)
        // A real morning overlapping the test window is still armed afterwards.
        var after = ledger
        after.occurrences[test.key] = nil
        let real = occ(30, count: 10)
        XCTAssertFalse(Reconciler.plan(desired: [real], ledger: after, system: [], now: now, budget: 100).toSchedule.isEmpty)
    }

    func testEndPlanWithNothingToEndIsANoOp() {
        // E.g. the second of two rapid taps: the first already removed this morning.
        let later = occ(7200) // 2 h away: outside the early window
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(later, ledger: &ledger, system: &system)
        let e = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 1800)
        XCTAssertTrue(e.isNoOp)
        XCTAssertNil(e.dismissWindow, "a stray press must not record a window that hides a later morning")
        XCTAssertTrue(e.cancel.isEmpty)
    }

    func testEndPlanForUntrackedRingingCoversItsWindowOnly() {
        let ringing = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(-2), isAlerting: true)
        let soon = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(60), isAlerting: false)
        let farLater = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(3600), isAlerting: false)
        let e = Reconciler.endPlan(ledger: Ledger(), system: [ringing, soon, farLater], now: now, earlyWindow: 3600, span: 1800)
        XCTAssertNil(e.target)
        XCTAssertEqual(e.stop, [ringing.id])
        XCTAssertEqual(e.cancel, [ringing.id, soon.id])
        XCTAssertNil(e.dismissKey)
        XCTAssertEqual(e.dismissWindow, DismissedWindow(start: ringing.fireDate!, end: now.addingTimeInterval(1800)))
    }

    func testRapidSecondTapIsIgnoredSoASeparateBackupSurvives() {
        // 06:30 is ended; a separate backup starts 40 min later (inside the 1 h early window).
        var ledger = Ledger(), system: [SystemAlarm] = []
        let morning = occ(-60, count: 20)
        let backup = occ(2400, count: 20)
        arm(morning, ledger: &ledger, system: &system)
        arm(backup, ledger: &ledger, system: &system)
        // First press: ends the running morning, as the engine applies it.
        let first = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 1800)
        XCTAssertEqual(first.target?.key, morning.key)
        ledger.occurrences[morning.key] = nil
        ledger.dismiss(key: morning.key, start: morning.start, end: morning.end)
        system.removeAll { first.cancel.contains($0.id) }
        // Without the repeat guard, a second press would pick the backup.
        let tap2 = now.addingTimeInterval(1)
        XCTAssertEqual(Reconciler.endTarget(ledger: ledger, system: system, now: tap2, earlyWindow: 3600)?.key, backup.key)
        XCTAssertTrue(Reconciler.isRepeatPress(lastEnded: now, now: tap2, anyRinging: false))
    }

    func testRepeatPressGuardNeverBlocksARingingAlarm() {
        XCTAssertFalse(Reconciler.isRepeatPress(lastEnded: now, now: now.addingTimeInterval(2), anyRinging: true))
        XCTAssertFalse(Reconciler.isRepeatPress(lastEnded: now, now: now.addingTimeInterval(11), anyRinging: false))
        XCTAssertFalse(Reconciler.isRepeatPress(lastEnded: nil, now: now, anyRinging: false))
        XCTAssertFalse(Reconciler.isRepeatPress(lastEnded: now, now: now.addingTimeInterval(-5), anyRinging: false),
                       "clock moved back: not a repeat")
    }

    func testArmingPassRacingImUpCannotResurrectTheMorning() {
        // A plan computed before I'M UP still lists the morning; once its window is dismissed,
        // the next plan (and the engine's in-flight abort check) treat it as ended.
        let o = occ(-12, count: 20)
        let before = Reconciler.plan(desired: [o], ledger: Ledger(), system: [], now: now, budget: 100)
        XCTAssertFalse(before.toSchedule.isEmpty)
        var ledger = Ledger()
        ledger.dismiss(key: o.key, start: o.start, end: o.end)
        XCTAssertTrue(ledger.isDismissed(o), "the engine checks this after every awaited schedule call")
        let after = Reconciler.plan(desired: [o], ledger: ledger, system: [], now: now, budget: 100)
        XCTAssertTrue(after.toSchedule.isEmpty)
        XCTAssertTrue(after.chosen.isEmpty)
    }

    // MARK: RC reliability audit: coverage and permission

    func testCoverageReportsArmedThroughAndFirstGap() {
        let d1 = occ(3600), d2 = occ(90_000), d3 = occ(176_400)
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(d1, ledger: &ledger, system: &system)
        arm(d2, ledger: &ledger, system: &system)
        let c = Reconciler.coverage(desired: [d1, d2, d3], ledger: ledger, system: system, now: now)
        XCTAssertEqual(c.armedCount, 2)
        XCTAssertEqual(c.armedThrough, d2.start)
        XCTAssertEqual(c.firstGap?.key, d3.key)
    }

    func testCoverageStopsAtAPartialMorning() {
        let d1 = occ(3600, count: 10), d2 = occ(90_000)
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(d1, ledger: &ledger, system: &system)
        arm(d2, ledger: &ledger, system: &system)
        let missingOne = ledger.occurrences[d1.key]!.alarms.keys.first!
        system.removeAll { $0.id == missingOne }
        let c = Reconciler.coverage(desired: [d1, d2], ledger: ledger, system: system, now: now)
        XCTAssertEqual(c.armedCount, 0)
        XCTAssertNil(c.armedThrough)
        XCTAssertEqual(c.firstGap?.key, d1.key, "a partial next morning is the gap, even if a later one is complete")
    }

    func testCoverageSkipsDismissedMornings() {
        let d1 = occ(1800), d2 = occ(90_000)
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(d2, ledger: &ledger, system: &system)
        ledger.dismiss(key: d1.key, start: d1.start, end: d1.end)
        let c = Reconciler.coverage(desired: [d1, d2], ledger: ledger, system: system, now: now)
        XCTAssertEqual(c.armedCount, 1)
        XCTAssertNil(c.firstGap)
    }

    func testPermissionRevokedMeansNothingCountsAsArmed() {
        // The engine passes `system: []` to health/coverage unless Alarms permission is granted.
        let d1 = occ(3600)
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(d1, ledger: &ledger, system: &system)
        XCTAssertTrue(Reconciler.health(of: d1, ledger: ledger, system: system, now: now).isComplete)
        let revoked = Reconciler.health(of: d1, ledger: ledger, system: [], now: now)
        XCTAssertFalse(revoked.isComplete)
        XCTAssertTrue(revoked.isMissing)
        XCTAssertEqual(Reconciler.coverage(desired: [d1], ledger: ledger, system: [], now: now).firstGap?.key, d1.key)
    }

    func testHealthCountsOnlyAlarmsStillToFire() {
        let o = occ(-12, count: 10) // -12, -7, -2, +3 … +33
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(o, ledger: &ledger, system: &system)
        let h = Reconciler.health(of: o, ledger: ledger, system: system, now: now)
        XCTAssertEqual(h.expected, 7)
        XCTAssertEqual(h.present, 7)
        XCTAssertTrue(h.isComplete)
        let finished = Reconciler.health(of: o, ledger: ledger, system: system, now: now.addingTimeInterval(60))
        XCTAssertFalse(finished.isComplete, "a finished morning is never reported as armed")
        XCTAssertFalse(finished.isMissing)
    }

    // MARK: RC reliability audit: duplicates, fired alarms, partial failure, budget

    func testFiredAlarmsAreForgottenNotRecreated() {
        let o = occ(-12, count: 10)
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(o, ledger: &ledger, system: &system)
        system.removeAll { ($0.fireDate ?? now) <= now } // -12, -7, -2 fired and were stopped
        let p = Reconciler.plan(desired: [o], ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertEqual(p.forget.count, 3)
        XCTAssertTrue(p.toSchedule.isEmpty, "alarms that already rang never come back")
        XCTAssertTrue(p.cancel.isEmpty)
    }

    func testDuplicateEntriesInAlarmKitListDoNotCauseRescheduling() {
        let o = occ(3600)
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(o, ledger: &ledger, system: &system)
        let p = Reconciler.plan(desired: [o], ledger: ledger, system: system + [system[0]], now: now, budget: 100)
        XCTAssertTrue(p.isNoOp)
    }

    func testNextMorningOverALearnedLimitIsStillToppedUp() {
        // iOS refused at 4 alarms (learned capacity 4). The next morning is partial (4/10) and
        // is still chosen and topped up; the later one waits.
        let d1 = occ(3600, count: 10), d2 = occ(90_000, count: 10)
        var armed = ArmedOccurrence(key: d1.key, start: d1.start, end: d1.end)
        var system: [SystemAlarm] = []
        for d in d1.fireDates.prefix(4) { let id = UUID(); armed.alarms[id] = d; system.append(SystemAlarm(id: id, fireDate: d, isAlerting: false)) }
        var ledger = Ledger(); ledger.occurrences[d1.key] = armed
        let p = Reconciler.plan(desired: [d1, d2], ledger: ledger, system: system, now: now, budget: 4)
        XCTAssertEqual(p.chosen.map(\.key), [d1.key])
        XCTAssertEqual(p.beyondBudget.map(\.key), [d2.key])
        XCTAssertEqual(p.toSchedule.first?.missing.count, 6)
        XCTAssertTrue(p.cancel.isEmpty, "the partial next morning is never rolled back")
    }

    func testMergedBackToBackMorningUsesTheWholeBudget() {
        let d1 = occ(3600, count: 720), d2 = occ(90_000, count: 720)
        let p = Reconciler.plan(desired: [d1, d2], ledger: Ledger(), system: [], now: now, budget: 720)
        XCTAssertEqual(p.chosen.map(\.key), [d1.key])
        XCTAssertEqual(p.beyondBudget.map(\.key), [d2.key])
    }

    func testRunningMorningDoesNotCountAgainstTheBudget() {
        let running = occ(-60, count: 360), d1 = occ(90_000, count: 360), d2 = occ(176_400, count: 360)
        let p = Reconciler.plan(desired: [running, d1, d2], ledger: Ledger(), system: [], now: now, budget: 720)
        XCTAssertEqual(p.chosen.map(\.key), [running.key, d1.key, d2.key])
    }

    func testPausedPlanCancelsFutureButKeepsTheRunningMorning() {
        // Emergency disarm / pause = desired []. A running morning not ended with I'M UP is left
        // to finish (the engine's disarm cancels it explicitly); future mornings are cancelled.
        let running = occ(-12, count: 20), tomorrow = occ(90_000)
        var ledger = Ledger(), system: [SystemAlarm] = []
        arm(running, ledger: &ledger, system: &system)
        arm(tomorrow, ledger: &ledger, system: &system)
        let p = Reconciler.plan(desired: [], ledger: ledger, system: system, now: now, budget: 100)
        XCTAssertEqual(p.dropKeys, [tomorrow.key])
        XCTAssertEqual(p.cancel, Set(ledger.occurrences[tomorrow.key]!.alarms.keys))
    }

    // MARK: RC reliability audit: persistence and dismissal windows

    func testLedgerWithDismissalsRoundTripsThroughJSON() throws {
        var ledger = Ledger()
        var system: [SystemAlarm] = []
        arm(occ(3600), ledger: &ledger, system: &system)
        arm(occ(60, count: 12), ledger: &ledger, system: &system, isTest: true)
        let gone = occ(-600)
        ledger.dismiss(key: gone.key, start: gone.start, end: gone.end)
        ledger.dismissedWindows.append(DismissedWindow(start: now, end: now.addingTimeInterval(1800)))
        let decoded = try JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(ledger))
        XCTAssertEqual(decoded, ledger)
        XCTAssertEqual(decoded.dismissedWindows.count, 2)
        XCTAssertTrue(decoded.occurrences.values.contains { $0.isTest })
    }

    func testArmedOccurrenceJSONWithoutOptionalFieldsStillDecodes() throws {
        // A record missing `isTest` / `alarms` must not make the whole ledger unreadable
        // (that would turn every armed alarm into an orphan).
        let json = #"{"occurrences":{"k":{"key":"k","start":0,"end":10}},"dismissed":{}}"#.data(using: .utf8)!
        let ledger = try JSONDecoder().decode(Ledger.self, from: json)
        XCTAssertEqual(ledger.occurrences["k"]?.isTest, false)
        XCTAssertEqual(ledger.occurrences["k"]?.alarms.isEmpty, true)
    }

    func testPruneDismissedAlsoPrunesWindows() {
        var l = Ledger()
        l.dismissedWindows = [
            DismissedWindow(start: now.addingTimeInterval(-200_000), end: now.addingTimeInterval(-190_000)),
            DismissedWindow(start: now.addingTimeInterval(-1000), end: now.addingTimeInterval(-100)),
        ]
        l.pruneDismissed(now: now)
        XCTAssertEqual(l.dismissedWindows.count, 1)
        XCTAssertEqual(l.dismissedWindows.first?.end, now.addingTimeInterval(-100))
    }

    func testDismissedWindowTouchingEdgesCountsAsOverlap() {
        var l = Ledger()
        l.dismissedWindows = [DismissedWindow(start: now, end: now.addingTimeInterval(100))]
        XCTAssertTrue(l.isDismissed(key: "x", start: now.addingTimeInterval(100), end: now.addingTimeInterval(200)))
        XCTAssertTrue(l.isDismissed(key: "y", start: now.addingTimeInterval(-50), end: now))
        XCTAssertFalse(l.isDismissed(key: "z", start: now.addingTimeInterval(101), end: now.addingTimeInterval(200)))
    }

    // MARK: Overlapping schedules (merged) + I'M UP

    func testMergedOverlappingMorningEndsWithOneImUpAndKeepsFutureMornings() {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        let evening = c.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 21))!
        let a = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 6, minute: 40, days: Weekday.everyDay)   // overlaps a's 15 min
        let desired = Planner.occurrences(for: [a, b], settings: SequenceSettings(), now: evening, calendar: c, days: 3)
        XCTAssertGreaterThanOrEqual(desired.count, 2)
        // The merged 6:30–6:55 morning is 300 alarms at 5 s, so two mornings need the full pending budget.
        let first = desired[0], second = desired[1]
        XCTAssertEqual(Set(first.scheduleIDs), [a.id, b.id], "overlapping schedules form one morning")

        var (ledger, system) = apply(Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: evening, budget: AlarmLimits.maxPendingAlarms),
                                     ledger: Ledger(), system: [])
        XCTAssertTrue(Reconciler.health(of: second, ledger: ledger, system: system, now: evening).isComplete)

        // Morning rings; one I'M UP ends the whole merged morning (as the engine does it).
        let ringing = first.start.addingTimeInterval(65)
        let firstIDs = Set(ledger.occurrences[first.key]!.alarms.keys)
        system = system.filter { !firstIDs.contains($0.id) }
        ledger.dismiss(key: first.key, start: first.start, end: first.end)
        ledger.occurrences[first.key] = nil

        let p = Reconciler.plan(desired: desired, ledger: ledger, system: system, now: ringing, budget: AlarmLimits.maxPendingAlarms)
        XCTAssertFalse(p.toSchedule.contains { $0.occurrence.key == first.key }, "ended morning is not re-armed")
        XCTAssertTrue(p.cancel.isEmpty, "future mornings are not cancelled")
        XCTAssertTrue(Reconciler.health(of: second, ledger: ledger, system: system, now: ringing).isComplete)
    }

    // MARK: Regression-review fixes

    func testUntrackedMorningThatStartedLongAgoIsNotStartedLate() {
        let o = occ(-900, count: 360)   // e.g. a 23:50 schedule created at 00:05
        let p = Reconciler.plan(desired: [o], ledger: Ledger(), system: [], now: now, budget: 1000)
        XCTAssertTrue(p.toSchedule.isEmpty, "never start ringing in the middle of a morning nobody armed")
    }

    func testEndPlanAlsoCancelsAReKeyedCopyOfTheSameMorning() {
        let original = occ(-12, count: 10)
        var (ledger, system) = armedLedger(original)
        let longer = occ(-12, count: 20)
        let r = apply(Reconciler.plan(desired: [longer], ledger: ledger, system: system, now: now, budget: 1000),
                      ledger: ledger, system: system)
        ledger = r.0; system = r.1
        let tomorrow = occ(86_400, count: 4)
        let t = apply(Reconciler.plan(desired: [longer, tomorrow], ledger: ledger, system: system, now: now, budget: 1000),
                      ledger: ledger, system: system)
        ledger = t.0; system = t.1
        let e = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 1800)
        let extendedIDs = Set(ledger.occurrences[longer.key]?.alarms.keys.map { $0 } ?? [])
        XCTAssertFalse(extendedIDs.isEmpty)
        XCTAssertTrue(extendedIDs.isSubset(of: e.cancel), "the re-keyed copy ends with the same I'M UP")
        let tomorrowIDs = Set(ledger.occurrences[tomorrow.key]?.alarms.keys.map { $0 } ?? [])
        XCTAssertTrue(e.cancel.isDisjoint(with: tomorrowIDs), "tomorrow is untouched")
    }
}
