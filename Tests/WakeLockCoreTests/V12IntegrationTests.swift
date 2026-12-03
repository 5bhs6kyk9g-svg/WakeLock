import XCTest
@testable import WakeLockCore

/// v1.2 on the release candidate: the alarm budget model (longer durations, per-sequence and
/// total pending caps) and the commitment-scoped end/reconcile rules added while merging
/// feature/commitments onto design/signature. See docs/V1_2_INTEGRATION.md.
final class V12IntegrationTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    func occ(_ startOffset: TimeInterval, count: Int, interval: Int = 5, ids: [UUID] = [],
             profile: SequenceProfile = .wake) -> Occurrence {
        let start = now.addingTimeInterval(startOffset)
        return Occurrence(start: start, end: start.addingTimeInterval(TimeInterval((count - 1) * interval)),
                          intervalSeconds: interval, scheduleIDs: ids, profile: profile)
    }

    /// Arms every fire date of `o`; `ringing` marks that index as alerting.
    @discardableResult
    func arm(_ o: Occurrence, ledger: inout Ledger, system: inout [SystemAlarm], ringing: Int? = nil) -> ArmedOccurrence {
        var a = ArmedOccurrence(key: o.key, start: o.start, end: o.end, deskLock: o.deskLock,
                                scheduleIDs: o.scheduleIDs, profile: o.profile)
        for (i, d) in o.fireDates.enumerated() {
            let id = UUID()
            a.alarms[id] = d
            system.append(SystemAlarm(id: id, fireDate: d, isAlerting: i == ringing))
        }
        ledger.occurrences[o.key] = a
        return a
    }

    // MARK: Durations and the per-sequence cap

    func testDurationOptionsIncludeSubstantiallyLongerSequences() {
        XCTAssertEqual(SequenceSettings().durationMinutes, 15, "default stays 15 min")
        XCTAssertEqual(SequenceSettings.durationOptions, [5, 10, 15, 20, 30, 45, 60, 90])
    }

    func testEffectiveIntervalWidensOnlyWhenTheCapWouldBeExceeded() {
        func eff(_ i: Int, _ d: Int, cap: Int = AlarmLimits.maxAlarmsPerSequence) -> (Int, Int) {
            let s = SequenceSettings(intervalSeconds: i, durationMinutes: d)
            return (s.effectiveIntervalSeconds(perSequenceCap: cap), s.alarmCount(perSequenceCap: cap))
        }
        XCTAssertTrue(eff(5, 5) == (5, 60))
        XCTAssertTrue(eff(5, 15) == (5, 180))
        XCTAssertTrue(eff(5, 60) == (5, 720), "60 min at 5 s is exactly the 720 cap")
        XCTAssertTrue(eff(5, 90) == (8, 675), "90 min at 5 s would be 1,080: widened to 8 s")
        XCTAssertTrue(eff(10, 90) == (10, 540), "10 s already fits")
        XCTAssertTrue(eff(60, 90) == (60, 90))
        // A lower cap (e.g. after the device test) widens earlier.
        XCTAssertTrue(eff(5, 60, cap: 360) == (10, 360))
        XCTAssertTrue(eff(5, 30, cap: 360) == (5, 360))
        XCTAssertTrue(eff(5, 45, cap: 360) == (8, 337))
        XCTAssertFalse(SequenceSettings(intervalSeconds: 5, durationMinutes: 60).isIntervalWidened)
        XCTAssertTrue(SequenceSettings(intervalSeconds: 5, durationMinutes: 90).isIntervalWidened)
    }

    func testEveryOptionCombinationStaysWithinBothCapsAndCoversItsDuration() {
        for interval in SequenceSettings.intervalOptions {
            for duration in SequenceSettings.durationOptions {
                for ahead in SequenceSettings.armAheadOptions {
                    let s = SequenceSettings(intervalSeconds: interval, durationMinutes: duration, armAhead: ahead)
                    let eff = s.effectiveIntervalSeconds
                    XCTAssertGreaterThanOrEqual(eff, interval, "never denser than chosen")
                    XCTAssertLessThanOrEqual(s.alarmCount, AlarmLimits.maxAlarmsPerSequence)
                    XCTAssertLessThanOrEqual(s.horizonBudget, AlarmLimits.maxPendingAlarms)
                    XCTAssertLessThanOrEqual(s.alarmCount * s.effectiveArmAhead, AlarmLimits.maxPendingAlarms)
                    XCTAssertGreaterThanOrEqual(s.effectiveArmAhead, 1)
                    XCTAssertLessThanOrEqual(s.effectiveArmAhead, ahead)
                    // The sequence really lasts (about) the chosen duration: within one spacing.
                    XCTAssertGreaterThan(s.alarmCount * eff, duration * 60 - eff, "\(interval) s × \(duration) min")
                    XCTAssertLessThanOrEqual((s.alarmCount - 1) * eff, duration * 60)
                }
            }
        }
    }

    // MARK: Total pending cap and arm-ahead

    func testArmAheadIsReducedAutomaticallyForLongSequences() {
        func ahead(_ d: Int, _ a: Int, cap: Int = AlarmLimits.maxPendingAlarms) -> Int {
            SequenceSettings(intervalSeconds: 5, durationMinutes: d, armAhead: a).effectiveArmAhead(pendingCap: cap)
        }
        XCTAssertEqual(ahead(15, 3), 3, "3 × 180 = 540")
        XCTAssertEqual(ahead(20, 3), 3, "3 × 240 = 720")
        XCTAssertEqual(ahead(30, 3), 2, "2 × 360 = 720")
        XCTAssertEqual(ahead(45, 2), 1, "540: only one fits in 720")
        XCTAssertEqual(ahead(60, 3), 1)
        XCTAssertEqual(ahead(90, 3), 1)
        XCTAssertEqual(ahead(60, 2, cap: 1440), 2, "a higher device-verified cap restores 2 mornings")
        XCTAssertEqual(SequenceSettings().horizonBudget, 360, "default unchanged: 2 × 180")
    }

    func testBudgetCoversNextMorningsWithinTheHorizon() {
        let s = SequenceSettings()                         // 5 s × 15 min, 2 mornings
        let a = occ(10 * 3600, count: 180), b = occ(34 * 3600, count: 180), c = occ(58 * 3600, count: 180)
        let budget = AlarmBudget.compute(desired: [a, b, c], settings: s, now: now)
        XCTAssertEqual(budget.reserved, 0)
        XCTAssertEqual(budget.budget, 360, "two mornings inside the 48 h horizon")
        let plan = Reconciler.plan(desired: [a, b, c], ledger: Ledger(), system: [], now: now, budget: budget.budget,
                                   forceFirstFuture: budget.reserved == 0)
        XCTAssertEqual(plan.chosen.map(\.key), [a.key, b.key])
        XCTAssertEqual(plan.beyondBudget.map(\.key), [c.key])
    }

    func testIndependentWorkStartCountsAgainstTheSameBudget() {
        let s = SequenceSettings()
        let wake = occ(10 * 3600, count: 180, ids: [UUID()])
        let work = occ(11 * 3600, count: 180, ids: [UUID()], profile: SequenceProfile(kind: .work, deskLock: true))
        let tomorrow = occ(34 * 3600, count: 180, ids: wake.scheduleIDs)
        let b = AlarmBudget.compute(desired: [wake, work, tomorrow], settings: s, now: now)
        XCTAssertEqual(b.budget, 540)
        let plan = Reconciler.plan(desired: [wake, work, tomorrow], ledger: Ledger(), system: [], now: now, budget: b.budget)
        XCTAssertEqual(plan.chosen.count, 3)
    }

    func testSixtyMinuteMorningArmsTheNextMorningFullyAndOnlyThat() {
        let s = SequenceSettings(intervalSeconds: 5, durationMinutes: 60, armAhead: 2)
        let a = occ(10 * 3600, count: 720), b = occ(34 * 3600, count: 720)
        let budget = AlarmBudget.compute(desired: [a, b], settings: s, now: now)
        XCTAssertEqual(budget.budget, 720)
        let plan = Reconciler.plan(desired: [a, b], ledger: Ledger(), system: [], now: now, budget: budget.budget)
        XCTAssertEqual(plan.chosen.map(\.key), [a.key])
        XCTAssertEqual(plan.toSchedule.first?.missing.count, 720, "the next morning is armed in full")
    }

    func testRunningSequenceReservesItsRemainingAlarms() {
        let s = SequenceSettings(intervalSeconds: 5, durationMinutes: 60, armAhead: 2)
        let running = occ(-600, count: 720)               // started 10 min ago
        let tomorrow = occ(23 * 3600, count: 720)
        let b = AlarmBudget.compute(desired: [running, tomorrow], settings: s, now: now)
        XCTAssertEqual(b.reserved, 599, "fire dates still ahead of now")
        XCTAssertEqual(b.budget, 121)
        // Engine rule: while a running sequence holds the cap, the next one waits (no 1,440 peak).
        let strict = Reconciler.plan(desired: [running, tomorrow], ledger: Ledger(), system: [], now: now,
                                     budget: b.budget, forceFirstFuture: b.reserved == 0)
        XCTAssertEqual(strict.chosen.map(\.key), [running.key])
        XCTAssertEqual(strict.beyondBudget.map(\.key), [tomorrow.key])
        // The release candidate's default behaviour is unchanged: the next morning is forced.
        let rc = Reconciler.plan(desired: [running, tomorrow], ledger: Ledger(), system: [], now: now, budget: 0)
        XCTAssertEqual(rc.chosen.map(\.key), [running.key, tomorrow.key])
    }

    func testThirtyMinuteRunningMorningStillLeavesRoomForTomorrow() {
        let s = SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 2)
        let running = occ(-300, count: 360)
        let tomorrow = occ(23 * 3600, count: 360)
        let b = AlarmBudget.compute(desired: [running, tomorrow], settings: s, now: now)
        XCTAssertEqual(b.reserved, 299)
        XCTAssertEqual(b.budget, 360)
        let plan = Reconciler.plan(desired: [running, tomorrow], ledger: Ledger(), system: [], now: now,
                                   budget: b.budget, forceFirstFuture: b.reserved == 0)
        XCTAssertEqual(plan.chosen.map(\.key), [running.key, tomorrow.key])
    }

    func testLearnedLimitLowersTheCap() {
        let s = SequenceSettings()
        let a = occ(10 * 3600, count: 180), b = occ(34 * 3600, count: 180)
        let budget = AlarmBudget.compute(desired: [a, b], settings: s, now: now, learnedCapacity: 300)
        XCTAssertEqual(budget.cap, 300)
        XCTAssertEqual(budget.budget, 300)
        let plan = Reconciler.plan(desired: [a, b], ledger: Ledger(), system: [], now: now, budget: budget.budget)
        XCTAssertEqual(plan.chosen.map(\.key), [a.key])
    }

    // MARK: Planner and escalation at widened spacing

    func testPlannerUsesTheEffectiveSpacing() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Australia/Melbourne")!
        let evening = cal.date(from: DateComponents(year: 2026, month: 12, day: 2, hour: 21))!
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let settings = SequenceSettings(intervalSeconds: 5, durationMinutes: 90, armAhead: 2)
        let o = Planner.occurrences(for: [s], settings: settings, now: evening, calendar: cal, days: 2)[0]
        XCTAssertEqual(o.count, 675)
        XCTAssertEqual(o.fireDates[1].timeIntervalSince(o.fireDates[0]), 8)
        XCTAssertEqual(o.end.timeIntervalSince(o.start), 674 * 8)
        XCTAssertTrue(o.key.contains("-8s-x675"), "the key records the real shape")
    }

    func testEscalationDelayHoldsAtWidenedSpacing() {
        let p = SequenceProfile(kind: .wake, mode: .escalate, escalateAfterMinutes: 10)
        let o = occ(3600, count: 675, interval: 8, profile: p)
        let first = try! XCTUnwrap(o.firstAudibleIndex)
        XCTAssertEqual(o.fireDates[first - 1].timeIntervalSince(o.start), 600)
        XCTAssertFalse(o.isAudible(index: first - 1))
    }

    // MARK: Ending one commitment never ends another

    func testImUpEndsOnlyTheWakeUpWhileAWorkSessionRingsToo() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let w = UUID(), d = UUID()
        let wake = occ(-20, count: 40, ids: [w])
        let desk = occ(-10, count: 40, ids: [d], profile: SequenceProfile(kind: .work, deskLock: true))
        arm(wake, ledger: &ledger, system: &system, ringing: 4)
        arm(desk, ledger: &ledger, system: &system, ringing: 2)
        let e = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900,
                                   matching: { !$0.deskLock })
        XCTAssertEqual(e.target?.key, wake.key)
        XCTAssertEqual(e.cancel, Set(ledger.occurrences[wake.key]!.alarms.keys))
        XCTAssertEqual(e.stop.count, 1, "only the wake-up's ringing alarm is stopped")
        XCTAssertTrue(e.stop.isSubset(of: e.cancel))
        XCTAssertEqual(e.dismissWindow?.scheduleIDs, [w], "the window is scoped to the wake-up")
        var after = ledger
        after.dismiss(key: wake.key, start: wake.start, end: wake.end, scheduleIDs: [w])
        XCTAssertFalse(after.isDismissed(desk), "the work session is not suppressed")
    }

    func testMacProofEndsOnlyTheDeskSessionAndNeverUntrackedAlarms() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let desk = occ(-10, count: 40, ids: [UUID()], profile: SequenceProfile(kind: .work, deskLock: true))
        arm(desk, ledger: &ledger, system: &system, ringing: 2)
        let orphan = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(-1), isAlerting: true)
        system.append(orphan)
        let e = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900,
                                   matching: { $0.deskLock }, includeUntracked: false)
        XCTAssertEqual(e.target?.key, desk.key)
        XCTAssertFalse(e.cancel.contains(orphan.id))
        XCTAssertFalse(e.stop.contains(orphan.id))
    }

    func testReKeyedCopyEndsButAnOverlappingOtherCommitmentDoesNot() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let w = UUID()
        let original = occ(-12, count: 10, ids: [w])
        let copy = occ(-12, count: 20, ids: [w])                    // re-keyed (duration changed)
        let other = occ(-5, count: 20, ids: [UUID()], profile: SequenceProfile(kind: .work))
        arm(original, ledger: &ledger, system: &system, ringing: 2)
        arm(copy, ledger: &ledger, system: &system)
        arm(other, ledger: &ledger, system: &system)
        let e = Reconciler.endPlan(ledger: ledger, system: system, now: now, earlyWindow: 3600, span: 900,
                                   matching: { !$0.deskLock })
        let otherIDs = Set(ledger.occurrences[other.key]!.alarms.keys)
        let copyIDs = Set(ledger.occurrences[copy.key]!.alarms.keys)
        XCTAssertTrue(copyIDs.isSubset(of: e.cancel), "same commitment: ends with it")
        XCTAssertTrue(e.cancel.isDisjoint(with: otherIDs), "another commitment keeps ringing")
    }

    func testUntrackedRingingWindowIsScopedOrNotRecorded() {
        let ringing = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(-2), isAlerting: true)
        let none = Reconciler.endPlan(ledger: Ledger(), system: [ringing], now: now, earlyWindow: 3600, span: 900,
                                      untrackedScope: [])
        XCTAssertEqual(none.cancel, [ringing.id])
        XCTAssertNil(none.dismissWindow, "nothing planned overlaps: nothing to suppress")
        let w = UUID()
        let scoped = Reconciler.endPlan(ledger: Ledger(), system: [ringing], now: now, earlyWindow: 3600, span: 900,
                                        untrackedScope: [w])
        XCTAssertEqual(scoped.dismissWindow?.scheduleIDs, [w])
    }

    func testScopedWindowStillEndsALegacyRecordWithoutScheduleIDs() {
        var l = Ledger()
        l.dismiss(key: "new", start: now, end: now.addingTimeInterval(100), scheduleIDs: [UUID()])
        XCTAssertTrue(l.isDismissed(key: "legacy", start: now.addingTimeInterval(50), end: now.addingTimeInterval(200)),
                      "a v1.0 record (not yet adopted) is ended by any overlapping window, as on the RC")
        XCTAssertFalse(l.isDismissed(key: "other", start: now.addingTimeInterval(50), end: now.addingTimeInterval(200),
                                     scheduleIDs: [UUID()]))
    }

    func testUnrelatedRunningSessionDoesNotMakeAWakeUpStartLate() {
        var ledger = Ledger(), system: [SystemAlarm] = []
        let work = occ(-1200, count: 360, ids: [UUID()], profile: SequenceProfile(kind: .work, deskLock: true))
        arm(work, ledger: &ledger, system: &system)
        let wake = occ(-900, count: 360, ids: [UUID()])            // e.g. created after it started
        let p = Reconciler.plan(desired: [work, wake], ledger: ledger, system: system, now: now, budget: 1000)
        XCTAssertFalse(p.toSchedule.contains { $0.occurrence.key == wake.key },
                       "never start ringing in the middle of a morning nobody armed")
    }

    func testLedgerRecordDecodesTolerantlyWithNewFields() throws {
        let json = #"{"key":"k","start":0,"end":60,"deskLock":true,"label":"Deep work"}"#
        let a = try JSONDecoder().decode(ArmedOccurrence.self, from: Data(json.utf8))
        XCTAssertEqual(a.alarms, [:], "missing alarms decodes as empty (RC tolerance)")
        XCTAssertFalse(a.isTest)
        XCTAssertTrue(a.deskLock)
        XCTAssertEqual(a.profile, SequenceProfile(kind: .work, deskLock: true))
    }
}
