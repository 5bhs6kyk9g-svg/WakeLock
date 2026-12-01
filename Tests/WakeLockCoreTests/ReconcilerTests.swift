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
}
