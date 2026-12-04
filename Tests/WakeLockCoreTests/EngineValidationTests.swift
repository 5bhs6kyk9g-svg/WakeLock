import XCTest
@testable import WakeLockCore

/// Validation branch: Emergency scope (DECISIONS #3), audible fallback + wrist-delivery
/// safeguards (DECISIONS #4), preference migration and the diagnostics schedule listing.
/// See docs/validation/ALARM_ENGINE_VALIDATION.md.
final class EngineValidationTests: XCTestCase {
    let hour: TimeInterval = 3600
    let day: TimeInterval = 86_400

    // MARK: Helpers

    func cal(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    func local(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int = 0, _ s: Int = 0, _ c: Calendar) -> Date {
        c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))!
    }

    /// Arms `occs` fully: one ledger record and one AlarmKit alarm per fire date. Alarms with a
    /// fire date in `alertingFrom...now` are alerting; alarms before `now` that are not alerting
    /// are gone (fired and stopped).
    func arm(_ occs: [Occurrence], now: Date, alertingFrom: Date? = nil, isTest: Bool = false,
             into ledger: Ledger = Ledger(), system: [SystemAlarm] = []) -> (Ledger, [SystemAlarm]) {
        var ledger = ledger
        var system = system
        for occ in occs {
            var armed = ArmedOccurrence(key: occ.key, start: occ.start, end: occ.end, isTest: isTest, deskLock: occ.deskLock,
                                        scheduleIDs: occ.scheduleIDs, profile: occ.profile)
            for d in occ.fireDates {
                let id = UUID()
                armed.alarms[id] = d
                if d > now {
                    system.append(SystemAlarm(id: id, fireDate: d, isAlerting: false))
                } else if let from = alertingFrom, d >= from {
                    system.append(SystemAlarm(id: id, fireDate: d, isAlerting: true))
                }
            }
            ledger.occurrences[occ.key] = armed
        }
        return (ledger, system)
    }

    /// Applies an emergency plan to AlarmKit's list (what the engine does).
    func applied(_ p: EmergencyPlan, to system: [SystemAlarm]) -> [SystemAlarm] {
        system.filter { !p.cancel.contains($0.id) && !p.stop.contains($0.id) }
    }

    func plan(_ scope: EmergencyScope, _ ledger: Ledger, _ system: [SystemAlarm], _ now: Date,
              read ok: Bool = true, untrackedScope: [UUID] = []) -> EmergencyPlan {
        EmergencyScopeRules.plan(scope: scope, ledger: ledger, read: ok ? system : nil, lastKnown: system, now: now,
                                 earlyWindow: 3600, span: 15 * 60, untrackedScope: untrackedScope)
    }

    // MARK: Emergency: this morning vs all future

    func testThisMorningStopsTheRingingMorningAndKeepsTomorrowArmed() {
        let c = cal("Europe/London")
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let evening = local(2026, 12, 3, 22, 0, 0, c)
        let planned = Planner.occurrences(for: [s], settings: SequenceSettings(), now: evening, calendar: c, days: 4)
        let today = planned[0], tomorrow = planned[1]
        let now = today.start.addingTimeInterval(62)
        let (ledger, system) = arm([today, tomorrow], now: now, alertingFrom: now.addingTimeInterval(-6))

        let p = plan(.thisMorning, ledger, system, now)
        XCTAssertEqual(p.endedKeys, [today.key])
        XCTAssertEqual(p.preservedKeys, [tomorrow.key])
        XCTAssertFalse(p.pausesArming)
        XCTAssertEqual(p.overridden.map(\.key), [today.key])
        XCTAssertTrue(p.stop.allSatisfy { ledger.occurrences[today.key]!.alarms[$0] != nil })
        XCTAssertFalse(p.stop.isEmpty)
        XCTAssertTrue(Set(ledger.occurrences[tomorrow.key]!.alarms.keys).isDisjoint(with: p.cancel), "tomorrow untouched")
        XCTAssertTrue(Set(ledger.occurrences[today.key]!.alarms.keys).filter { id in system.contains { $0.id == id } }
            .isSubset(of: p.cancel))

        // The follow-up reconcile: today's morning is never re-armed, tomorrow stays complete.
        let after = applied(p, to: system)
        XCTAssertTrue(after.allSatisfy { ledger.occurrences[tomorrow.key]!.alarms[$0.id] != nil })
        let r = Reconciler.plan(desired: planned, ledger: p.ledgerAfter, system: after, now: now.addingTimeInterval(1), budget: 720)
        XCTAssertFalse(r.toSchedule.contains { $0.occurrence.key == today.key }, "stopped morning not re-armed")
        XCTAssertTrue(r.cancel.isEmpty)
        XCTAssertTrue(Reconciler.health(of: tomorrow, ledger: p.ledgerAfter, system: after, now: now).isComplete)
        XCTAssertEqual(EmergencyScopeRules.expectedArmedAfter(p, planned: planned, now: now).first?.key, tomorrow.key)
    }

    func testAllFutureIsTheReleaseBehaviourUnchanged() {
        let c = cal("Europe/London")
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let planned = Planner.occurrences(for: [s], settings: SequenceSettings(), now: local(2026, 12, 3, 22, 0, 0, c), calendar: c, days: 4)
        let now = planned[0].start.addingTimeInterval(62)
        var (ledger, system) = arm([planned[0], planned[1]], now: now, alertingFrom: now.addingTimeInterval(-6))
        ledger.dismiss(key: "earlier", start: now.addingTimeInterval(-day), end: now.addingTimeInterval(-day + 900))

        let p = plan(.allFuture, ledger, system, now)
        XCTAssertTrue(p.pausesArming)
        XCTAssertEqual(p.cancel, EmergencyDisarmRules.toCancel(read: system, lastKnown: system, ledgerIDs: ledger.allIDs))
        XCTAssertEqual(p.stop, Set(EmergencyDisarmRules.toStop(read: system, lastKnown: system)))
        XCTAssertEqual(p.ledgerAfter, EmergencyDisarmRules.ledgerAfterDisarm(ledger))
        XCTAssertTrue(p.ledgerAfter.occurrences.isEmpty)
        XCTAssertEqual(p.ledgerAfter.dismissed["earlier"] != nil, true, "dismissed mornings are kept")
        XCTAssertTrue(applied(p, to: system).isEmpty, "everything is removed")
        XCTAssertTrue(EmergencyScopeRules.expectedArmedAfter(p, planned: planned, now: now).isEmpty, "paused: nothing armed")
        // Read failure: ledger IDs are cancelled too (never nothing).
        let blind = plan(.allFuture, ledger, [], now, read: false)
        XCTAssertEqual(blind.cancel, ledger.allIDs)
    }

    func testEmergencyDuringTheLastPulse() {
        let c = cal("America/New_York")
        let s = WakeSchedule(hour: 7, minute: 0, days: Weekday.everyDay)
        let planned = Planner.occurrences(for: [s], settings: SequenceSettings(), now: local(2026, 12, 3, 21, 0, 0, c), calendar: c, days: 4)
        let today = planned[0], tomorrow = planned[1]
        let now = today.end.addingTimeInterval(2)          // the last alarm is ringing
        let (ledger, system) = arm([today, tomorrow], now: now, alertingFrom: today.end)
        XCTAssertEqual(system.filter(\.isAlerting).count, 1)

        let p = plan(.thisMorning, ledger, system, now)
        XCTAssertEqual(p.endedKeys, [today.key])
        XCTAssertEqual(p.stop.count, 1)
        XCTAssertEqual(p.preservedKeys, [tomorrow.key])

        // After the sequence has finished, nothing is "this morning": a no-op that keeps tomorrow.
        let later = today.end.addingTimeInterval(45)
        let (l2, s2) = arm([tomorrow], now: later)
        var l3 = l2; l3.occurrences[today.key] = ledger.occurrences[today.key]
        let idle = plan(.thisMorning, l3, s2, later)
        XCTAssertTrue(idle.isNoOp)
        XCTAssertTrue(idle.preservedKeys.contains(tomorrow.key))
    }

    func testTomorrowNotYetArmedIsReArmedAfterThisMorningStop() {
        let c = cal("Australia/Melbourne")
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let planned = Planner.occurrences(for: [s], settings: SequenceSettings(armAhead: 1), now: local(2026, 12, 3, 21, 0, 0, c), calendar: c, days: 4)
        let today = planned[0], tomorrow = planned[1]
        let now = today.start.addingTimeInterval(30)
        let (ledger, system) = arm([today], now: now, alertingFrom: today.start)   // only today armed
        let p = plan(.thisMorning, ledger, system, now)
        let after = applied(p, to: system)
        let budget = AlarmBudget.compute(desired: planned.filter { !p.ledgerAfter.isDismissed($0) },
                                         settings: SequenceSettings(armAhead: 1), now: now)
        let r = Reconciler.plan(desired: planned, ledger: p.ledgerAfter, system: after, now: now, budget: budget.budget,
                                forceFirstFuture: budget.reserved == 0)
        XCTAssertEqual(r.toSchedule.first?.occurrence.key, tomorrow.key, "tomorrow is armed by the follow-up reconcile")
        XCTAssertEqual(r.toSchedule.first?.missing.count, tomorrow.count)
        XCTAssertFalse(r.toSchedule.contains { $0.occurrence.key == today.key })
    }

    func testEarlyStopWithinTheHourEndsOnlyTheNextMorning() {
        let c = cal("Europe/Berlin")
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let planned = Planner.occurrences(for: [s], settings: SequenceSettings(), now: local(2026, 12, 3, 22, 0, 0, c), calendar: c, days: 4)
        let now = planned[0].start.addingTimeInterval(-20 * 60)
        let (ledger, system) = arm([planned[0], planned[1]], now: now)
        let p = plan(.thisMorning, ledger, system, now)
        XCTAssertEqual(p.endedKeys, [planned[0].key])
        XCTAssertTrue(p.stop.isEmpty)
        XCTAssertEqual(p.preservedKeys, [planned[1].key])
        // Two hours before: nothing is current.
        XCTAssertTrue(plan(.thisMorning, ledger, system, planned[0].start.addingTimeInterval(-2 * hour)).isNoOp)
    }

    func testMorningBoundarySequenceCrossingMidnightIsThisMorning() {
        let c = cal("Europe/London")
        let s = WakeSchedule(hour: 23, minute: 55, days: Weekday.everyDay)
        let planned = Planner.occurrences(for: [s], settings: SequenceSettings(durationMinutes: 15), now: local(2026, 12, 3, 20, 0, 0, c), calendar: c, days: 4)
        let tonight = planned[0], next = planned[1]
        let now = local(2026, 12, 4, 0, 2, 0, c)          // after midnight, still running
        XCTAssertTrue(tonight.start < now && tonight.end > now)
        let (ledger, system) = arm([tonight, next], now: now, alertingFrom: now.addingTimeInterval(-4))
        let p = plan(.thisMorning, ledger, system, now)
        XCTAssertEqual(p.endedKeys, [tonight.key])
        XCTAssertEqual(p.preservedKeys, [next.key], "the next night (calendar 'today') is preserved")
    }

    func testDSTFallBackAndSpringForwardKeepTheNextMorning() {
        let c = cal("America/New_York")
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        for (y, m, d) in [(2026, 11, 1), (2027, 3, 14)] {           // fall back; spring forward
            let planned = Planner.occurrences(for: [s], settings: SequenceSettings(), now: local(y, m, d - 1, 21, 0, 0, c), calendar: c, days: 4)
            let today = planned[0], tomorrow = planned[1]
            XCTAssertEqual(c.component(.hour, from: today.start), 6)
            XCTAssertEqual(c.component(.hour, from: tomorrow.start), 6)
            XCTAssertEqual(c.component(.day, from: today.start), d)
            let now = today.start.addingTimeInterval(90)
            let (ledger, system) = arm([today, tomorrow], now: now, alertingFrom: now.addingTimeInterval(-3))
            let p = plan(.thisMorning, ledger, system, now)
            XCTAssertEqual(p.endedKeys, [today.key], "\(m)/\(d)")
            XCTAssertEqual(p.preservedKeys, [tomorrow.key], "\(m)/\(d)")
            let after = applied(p, to: system)
            XCTAssertTrue(Reconciler.health(of: tomorrow, ledger: p.ledgerAfter, system: after, now: now).isComplete)
        }
        // A wake time inside the spring-forward gap (02:30 → 03:00) is still this morning.
        let gap = WakeSchedule(hour: 2, minute: 30, days: Weekday.everyDay)
        let planned = Planner.occurrences(for: [gap], settings: SequenceSettings(), now: local(2027, 3, 13, 21, 0, 0, c), calendar: c, days: 3)
        let now = planned[0].start.addingTimeInterval(10)
        let (ledger, system) = arm(Array(planned.prefix(2)), now: now, alertingFrom: planned[0].start)
        let p = plan(.thisMorning, ledger, system, now)
        XCTAssertEqual(p.endedKeys, [planned[0].key])
        XCTAssertEqual(p.preservedKeys, [planned[1].key])
    }

    func testThisMorningEndsEveryCurrentCommitmentButNoLaterOne() {
        let c = cal("Europe/London")
        let wake = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let work = WakeSchedule(hour: 6, minute: 35, days: Weekday.everyDay, endMode: .desk)
        let backup = WakeSchedule(hour: 8, minute: 0, days: Weekday.everyDay)
        let planned = Planner.occurrences(for: [wake, work, backup], settings: SequenceSettings(), now: local(2026, 12, 3, 22, 0, 0, c), calendar: c, days: 2)
        let now = local(2026, 12, 4, 6, 36, 0, c)
        let todays = planned.filter { c.isDate($0.start, inSameDayAs: now) }
        let (ledger, system) = arm(todays, now: now, alertingFrom: now.addingTimeInterval(-4))
        let p = plan(.thisMorning, ledger, system, now)
        let wakeKey = todays.first { $0.scheduleIDs == [wake.id] }!.key
        let workKey = todays.first { $0.scheduleIDs == [work.id] }!.key
        let backupKey = todays.first { $0.scheduleIDs == [backup.id] }!.key
        XCTAssertEqual(p.endedKeys, [wakeKey, workKey], "everything ringing ends (emergency is an override)")
        XCTAssertTrue(p.preservedKeys.contains(backupKey), "a separate 08:00 backup stays armed")
        XCTAssertEqual(Set(p.overridden.map(\.key)), [wakeKey, workKey])
    }

    func testReKeyedCopyAndUntrackedAlarmsInTheWindowEndToo() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let id = UUID()
        let a = Occurrence(start: start, end: start.addingTimeInterval(895), intervalSeconds: 5, scheduleIDs: [id])
        let copy = Occurrence(start: start.addingTimeInterval(300), end: start.addingTimeInterval(1195), intervalSeconds: 5, scheduleIDs: [id])
        let tomorrow = Occurrence(start: start.addingTimeInterval(day), end: start.addingTimeInterval(day + 895), intervalSeconds: 5, scheduleIDs: [id])
        let now = start.addingTimeInterval(60)
        var (ledger, system) = arm([a, copy, tomorrow], now: now, alertingFrom: now.addingTimeInterval(-4))
        let orphanNow = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(-1), isAlerting: true)
        let orphanInWindow = SystemAlarm(id: UUID(), fireDate: start.addingTimeInterval(600), isAlerting: false)
        let orphanTomorrow = SystemAlarm(id: UUID(), fireDate: start.addingTimeInterval(day + 10), isAlerting: false)
        system += [orphanNow, orphanInWindow, orphanTomorrow]
        let p = plan(.thisMorning, ledger, system, now)
        XCTAssertEqual(p.endedKeys, [a.key, copy.key])
        XCTAssertTrue(p.cancel.contains(orphanNow.id))
        XCTAssertTrue(p.cancel.contains(orphanInWindow.id))
        XCTAssertFalse(p.cancel.contains(orphanTomorrow.id), "a future orphan is left for the reconciler")
        XCTAssertTrue(p.stop.contains(orphanNow.id))
        ledger = p.ledgerAfter
        XCTAssertEqual(Set(ledger.occurrences.keys), [tomorrow.key])
        XCTAssertTrue(ledger.isDismissed(a) && ledger.isDismissed(copy))
        XCTAssertFalse(ledger.isDismissed(tomorrow))
    }

    func testOnlyUntrackedRingingRecordsAScopedWindowOrNothing() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let orphan = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(-2), isAlerting: true)
        let s = UUID()
        let scoped = plan(.thisMorning, Ledger(), [orphan], now, untrackedScope: [s])
        XCTAssertEqual(scoped.stop, [orphan.id])
        XCTAssertEqual(scoped.dismissals.count, 1)
        XCTAssertEqual(scoped.dismissals.first?.window.scheduleIDs, [s])
        let none = plan(.thisMorning, Ledger(), [orphan], now)
        XCTAssertTrue(none.dismissals.isEmpty, "no scope: no window, so no later morning can be suppressed")
        XCTAssertEqual(none.cancel, [orphan.id])
    }

    func testQuickTestIsStoppedButNeitherRecordedNorDismissed() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let t = Occurrence(start: now.addingTimeInterval(-10), end: now.addingTimeInterval(45), intervalSeconds: 5, scheduleIDs: [])
        let (ledger, system) = arm([t], now: now, alertingFrom: now.addingTimeInterval(-5), isTest: true)
        let p = plan(.thisMorning, ledger, system, now)
        XCTAssertEqual(p.endedKeys, [t.key])
        XCTAssertTrue(p.overridden.isEmpty)
        XCTAssertTrue(p.dismissals.isEmpty)
        XCTAssertTrue(p.ledgerAfter.occurrences.isEmpty)
    }

    func testThisMorningWithAFailedReadUsesTheLastKnownListAndTheLedger() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let a = Occurrence(start: now.addingTimeInterval(-60), end: now.addingTimeInterval(840), intervalSeconds: 5, scheduleIDs: [UUID()])
        let (ledger, system) = arm([a], now: now, alertingFrom: now.addingTimeInterval(-4))
        let p = EmergencyScopeRules.plan(scope: .thisMorning, ledger: ledger, read: nil, lastKnown: system, now: now,
                                         earlyWindow: 3600, span: 900)
        XCTAssertEqual(p.cancel, Set(ledger.occurrences[a.key]!.alarms.keys), "every ledger alarm of the morning, present or not")
        XCTAssertFalse(p.stop.isEmpty)
    }

    // MARK: Preference migration (no surprise changes)

    func testEmergencyScopePreferenceKeepsExistingInstallsOnTheCurrentBehaviour() {
        XCTAssertEqual(EmergencyScopePreference.resolve(stored: nil, isExistingInstall: true).scope, .allFuture)
        XCTAssertTrue(EmergencyScopePreference.resolve(stored: nil, isExistingInstall: true).needsWrite)
        XCTAssertEqual(EmergencyScopePreference.resolve(stored: nil, isExistingInstall: false).scope, .thisMorning)
        XCTAssertEqual(EmergencyScopePreference.resolve(stored: "thisMorning", isExistingInstall: true).scope, .thisMorning)
        XCTAssertFalse(EmergencyScopePreference.resolve(stored: "thisMorning", isExistingInstall: true).needsWrite)
        XCTAssertEqual(EmergencyScopePreference.resolve(stored: "allFuture", isExistingInstall: false).scope, .allFuture)
        XCTAssertEqual(EmergencyScopePreference.resolve(stored: "garbage", isExistingInstall: true).scope, .allFuture)
        // Once written, a later launch never flips it.
        let first = EmergencyScopePreference.resolve(stored: nil, isExistingInstall: true)
        XCTAssertEqual(EmergencyScopePreference.resolve(stored: first.scope.rawValue, isExistingInstall: false).scope, .allFuture)
    }

    func testV10SchedulesKeepTheirSilentPolicyAndKeys() throws {
        let json = #"[{"id":"6F1C2C1E-6B5B-4C55-9E0B-7E6B7A1D2E3F","hour":6,"minute":30,"days":[2,3,4,5,6],"isEnabled":true}]"#
        let decoded = try JSONDecoder().decode([WakeSchedule].self, from: Data(json.utf8))
        XCTAssertEqual(AudibleFallbackPolicy(decoded[0]), .silentOnly)
        XCTAssertEqual(decoded[0].profile.keySuffix, "", "v1.0 occurrence keys unchanged: nothing re-armed")
        // An escalating v1.2 schedule stays exactly as chosen.
        let esc = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay, alarmMode: .escalate, escalateAfterMinutes: 10)
        let round = try JSONDecoder().decode(WakeSchedule.self, from: JSONEncoder().encode(esc))
        XCTAssertEqual(AudibleFallbackPolicy(round), .audibleAfter(minutes: 10))
        XCTAssertEqual(round.profile, esc.profile)
    }

    func testPolicyRoundTripsThroughTheStoredAlarmMode() {
        let base = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        for p in [AudibleFallbackPolicy.silentOnly, .audibleAlways, .audibleAfter(minutes: 2), .audibleAfter(minutes: 15)] {
            XCTAssertEqual(AudibleFallbackPolicy(p.applied(to: base)), p)
        }
        // Choosing silent keeps a previously chosen delay (the editor shows it again later).
        let esc = AudibleFallbackPolicy.audibleAfter(minutes: 10).applied(to: base)
        XCTAssertEqual(AudibleFallbackPolicy.silentOnly.applied(to: esc).escalateAfterMinutes, 10)
        XCTAssertTrue(AlarmMode.escalationOptions.contains(AudibleFallbackPolicy.suggestedFallbackMinutes))
    }

    // MARK: Audible fallback timing

    func testFirstAudibleOffsetAtDefaultAndWidenedSpacing() {
        XCTAssertNil(AudibleFallbackPolicy.silentOnly.firstAudibleOffset(settings: SequenceSettings()))
        XCTAssertEqual(AudibleFallbackPolicy.audibleAlways.firstAudibleOffset(settings: SequenceSettings()), 0)
        XCTAssertEqual(AudibleFallbackPolicy.audibleAfter(minutes: 5).firstAudibleOffset(settings: SequenceSettings()), 300)
        // 90 min widens to 8 s: the first audible alarm is the last one at or before 5 min.
        let long = SequenceSettings(intervalSeconds: 5, durationMinutes: 90)
        XCTAssertEqual(long.effectiveIntervalSeconds, 8)
        let off = AudibleFallbackPolicy.audibleAfter(minutes: 5).firstAudibleOffset(settings: long)!
        XCTAssertLessThanOrEqual(off, 300)
        XCTAssertGreaterThan(off, 300 - 8)
        // Delay not shorter than the sequence: never audible.
        XCTAssertNil(AudibleFallbackPolicy.audibleAfter(minutes: 15).firstAudibleOffset(settings: SequenceSettings(durationMinutes: 15)))
        XCTAssertNil(AudibleFallbackPolicy.audibleAfter(minutes: 15).firstAudibleOffset(settings: SequenceSettings(durationMinutes: 10)))
    }

    func testOccurrenceAudibleIndicesMatchThePolicyOffset() {
        let c = cal("Europe/London")
        for settings in [SequenceSettings(), SequenceSettings(intervalSeconds: 5, durationMinutes: 90), SequenceSettings(intervalSeconds: 10, durationMinutes: 30)] {
            let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay, alarmMode: .escalate, escalateAfterMinutes: 5)
            let occ = Planner.occurrences(for: [s], settings: settings, now: local(2026, 12, 3, 22, 0, 0, c), calendar: c, days: 2)[0]
            let firstAudible = occ.fireDates.enumerated().first { occ.isAudible(index: $0.offset + 1) }!.element
            XCTAssertEqual(firstAudible.timeIntervalSince(occ.start), AudibleFallbackPolicy(s).firstAudibleOffset(settings: settings))
            let audible = (1...occ.count).filter(occ.isAudible).count
            XCTAssertEqual(audible + (1...occ.count).filter { !occ.isAudible(index: $0) }.count, occ.count)
            XCTAssertLessThanOrEqual(occ.count, AlarmLimits.maxAlarmsPerSequence)
        }
    }

    // MARK: Caps with mixed audible / silent sequences

    func testMixedSilentAndAudibleCommitmentsShareThePendingCap() {
        let c = cal("Europe/London")
        let silent = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let esc = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay, alarmMode: .escalate, escalateAfterMinutes: 5)
        let loud = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay, alarmMode: .audible)
        let settings = SequenceSettings()                 // 180 alarms, 2 mornings ahead
        let now = local(2026, 12, 3, 22, 0, 0, c)
        let desired = Planner.occurrences(for: [silent, esc, loud], settings: settings, now: now, calendar: c, days: 4)
        XCTAssertEqual(Set(desired.prefix(3).map(\.profile.mode)), [.silent, .escalate, .audible], "different sound modes never merge")
        let b = AlarmBudget.compute(desired: desired, settings: settings, now: now)
        let r = Reconciler.plan(desired: desired, ledger: Ledger(), system: [], now: now, budget: b.budget, forceFirstFuture: b.reserved == 0)
        let total = r.toSchedule.reduce(0) { $0 + $1.missing.count }
        XCTAssertLessThanOrEqual(total, AlarmLimits.maxPendingAlarms, "sound never changes the count: the cap holds")
        XCTAssertEqual(total, 720)                        // 4 sequences of 180 fit; the rest waits
        XCTAssertFalse(r.beyondBudget.isEmpty)
        // A silent wake-up is never given audible alarms by sharing a morning with an audible one.
        for req in r.toSchedule where req.occurrence.profile.mode == .silent {
            XCTAssertNil(req.occurrence.firstAudibleIndex)
        }
    }

    func testListingCountsAudibleAlarmsPerSequence() {
        let c = cal("Europe/London")
        let silent = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let esc = WakeSchedule(hour: 7, minute: 0, days: Weekday.everyDay, alarmMode: .escalate, escalateAfterMinutes: 5)
        let settings = SequenceSettings()
        let now = local(2026, 12, 3, 22, 0, 0, c)
        let occs = Array(Planner.occurrences(for: [silent, esc], settings: settings, now: now, calendar: c, days: 2).prefix(2))
        var (ledger, system) = arm(occs, now: now)
        system.append(SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(hour), isAlerting: false))
        let sum = ScheduleListing.summarize(ledger: ledger, system: system, intervalSeconds: settings.effectiveIntervalSeconds)
        XCTAssertEqual(sum.rows.count, 2)
        XCTAssertEqual(sum.rows[0].audible, 0)
        XCTAssertEqual(sum.rows[1].audible, (1...occs[1].count).filter(occs[1].isAudible).count)
        XCTAssertEqual(sum.rows[1].audible, 180 - 60)
        XCTAssertEqual(sum.untracked, 1)
        XCTAssertEqual(sum.totalInSystem, 361)
        XCTAssertEqual(sum.rows[0].present, 180)
        ledger.occurrences[occs[0].key] = nil
        XCTAssertEqual(ScheduleListing.summarize(ledger: ledger, system: system, intervalSeconds: 5).untracked, 181)
    }

    // MARK: Wrist delivery confirmation

    func testConfirmationStatus() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let c = WristDeliveryConfirmation(confirmedAt: t0, iosVersion: "26.2", appBuild: "42", source: .quickTest)
        XCTAssertEqual(WristDeliveryConfirmation.status(of: nil, now: t0, iosVersion: "26.2"), .never)
        XCTAssertTrue(WristDeliveryConfirmation.status(of: c, now: t0.addingTimeInterval(29 * day), iosVersion: "26.2").isConfirmed)
        XCTAssertEqual(WristDeliveryConfirmation.status(of: c, now: t0.addingTimeInterval(30 * day), iosVersion: "26.2"),
                       .stale(.expired, confirmedAt: t0))
        XCTAssertEqual(WristDeliveryConfirmation.status(of: c, now: t0.addingTimeInterval(day), iosVersion: "26.3"),
                       .stale(.systemUpdated, confirmedAt: t0))
        XCTAssertEqual(WristDeliveryConfirmation.status(of: c, now: t0.addingTimeInterval(-day), iosVersion: "26.2"),
                       .stale(.clockChanged, confirmedAt: t0))
        // Stored data round-trips; garbage reads as never confirmed.
        let data = try! JSONEncoder().encode(c)
        XCTAssertEqual(WristDeliveryConfirmation.decode(data), c)
        XCTAssertNil(WristDeliveryConfirmation.decode(Data("nope".utf8)))
        XCTAssertNil(WristDeliveryConfirmation.decode(nil))
    }

    // MARK: Safeguards

    func eval(_ p: AudibleFallbackPolicy, _ s: WristDeliveryStatus, settings: SequenceSettings = SequenceSettings(),
              bundled: Bool = true) -> AudibleSafeguard {
        AudibleSafeguardRules.evaluate(policy: p, status: s, settings: settings, audibleBundled: bundled)
    }

    func testSafeguardRules() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let ok = WristDeliveryStatus.confirmed(at: t0, until: t0.addingTimeInterval(30 * day))
        let stale = WristDeliveryStatus.stale(.expired, confirmedAt: t0)

        XCTAssertEqual(eval(.silentOnly, ok).level, .none)
        let never = eval(.silentOnly, .never)
        XCTAssertEqual(never.level, .critical)
        XCTAssertEqual(never.reasons, [.silentUnconfirmed])
        XCTAssertTrue(never.actions.contains(.runWristTest))
        XCTAssertTrue(never.actions.contains(.suggest(.audibleAfter(minutes: 5))))
        XCTAssertEqual(eval(.silentOnly, stale).level, .caution)
        XCTAssertEqual(eval(.silentOnly, stale).reasons, [.silentConfirmationStale])

        XCTAssertEqual(eval(.audibleAfter(minutes: 5), .never).level, .info)
        XCTAssertEqual(eval(.audibleAfter(minutes: 5), .never).reasons, [.silentPartUnconfirmed])
        XCTAssertEqual(eval(.audibleAfter(minutes: 5), ok).level, .none)
        // Delay as long as the sequence = effectively silent, so the silent rules apply too.
        let never15 = eval(.audibleAfter(minutes: 15), .never, settings: SequenceSettings(durationMinutes: 15))
        XCTAssertEqual(never15.level, .critical)
        XCTAssertEqual(Set(never15.reasons), [.fallbackNeverReached, .silentUnconfirmed])

        // The audible file missing means the "audible" alarms are silent.
        let missing = eval(.audibleAlways, .never, bundled: false)
        XCTAssertEqual(missing.level, .critical)
        XCTAssertTrue(missing.reasons.contains(.audibleFileMissing))
        XCTAssertTrue(missing.reasons.contains(.silentUnconfirmed))
        XCTAssertFalse(missing.actions.contains { if case .suggest = $0 { return true }; return false },
                       "no audible suggestion while the file is missing")

        XCTAssertEqual(eval(.audibleAlways, .never).reasons, [.audibleWakesOthers])
        XCTAssertEqual(eval(.audibleAlways, .never).level, .info)
        XCTAssertFalse(never.changesStoredChoice)
    }

    func testSafeguardsNeverSwitchTheStoredChoice() {
        for p in [AudibleFallbackPolicy.silentOnly, .audibleAfter(minutes: 10), .audibleAlways] {
            for s in [WristDeliveryStatus.never, .stale(.systemUpdated, confirmedAt: Date())] {
                XCTAssertEqual(AudibleSafeguardRules.armedPolicy(stored: p, status: s), p)
            }
        }
    }

    func testDefaultPolicyForNewCommitments() {
        let t0 = Date(timeIntervalSince1970: 1_800_000_000)
        let ok = WristDeliveryStatus.confirmed(at: t0, until: t0.addingTimeInterval(day))
        XCTAssertEqual(AudibleSafeguardRules.defaultPolicyForNewCommitment(isExistingInstall: true, status: .never), .silentOnly)
        XCTAssertEqual(AudibleSafeguardRules.defaultPolicyForNewCommitment(isExistingInstall: false, status: ok), .silentOnly)
        XCTAssertEqual(AudibleSafeguardRules.defaultPolicyForNewCommitment(isExistingInstall: false, status: .never),
                       .audibleAfter(minutes: AudibleFallbackPolicy.suggestedFallbackMinutes))
    }
}
