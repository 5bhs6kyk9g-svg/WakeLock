import XCTest
@testable import WakeLockCore

/// D2 one-day skips and rest days through the alarm engine's pure path (owner decision 5 Dec 2026,
/// approved subject to engine testing; `UIFlags.oneDaySkips` stays OFF until the device tests pass).
///
/// The engine change is: `planned = PlanSkipFilter.apply(Planner.occurrences(…), log:, schedules:,
/// calendar:, protecting: PlanSkipLock.protectedKeys(…))` in `AlarmEngine.reconcileOnce`, then the
/// unchanged `AlarmBudget` + `Reconciler.plan`. These tests drive exactly that chain over a
/// simulated AlarmKit (ledger + system alarms), as `EngineValidationTests` does for Emergency.
final class D2SkipEngineTests: XCTestCase {
    private func cal(_ zone: String = "Australia/Sydney") -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private func date(_ c: Calendar, _ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Int = 0) -> Date {
        c.date(from: DateComponents(year: y, month: mo, day: d, hour: h, minute: mi, second: s))!
    }

    // MARK: Simulated engine

    private struct World {
        var ledger = Ledger()
        var system: [SystemAlarm] = []
    }

    /// One reconcile, as `AlarmEngine.reconcileOnce` does it (no pause, no audible consent).
    @discardableResult
    private func reconcile(_ w: inout World, schedules: [WakeSchedule], settings: SequenceSettings, log: PlanExceptionLog,
                           now: Date, calendar: Calendar, paused: Bool = false) -> (plan: ReconcilePlan, planned: [Occurrence]) {
        let raw = Planner.occurrences(for: schedules, settings: settings, now: now, calendar: calendar,
                                      days: max(8, settings.armAhead + 2))
        let alerting = Set(w.system.filter(\.isAlerting).map(\.id))
        let planned = PlanSkipFilter.apply(raw, log: log, schedules: schedules, calendar: calendar,
                                           protecting: PlanSkipLock.protectedKeys(ledger: w.ledger, alerting: alerting, now: now))
        let desired = paused ? [] : planned
        let b = AlarmBudget.compute(desired: desired.filter { !w.ledger.isDismissed($0) }, settings: settings, now: now)
        let plan = Reconciler.plan(desired: desired, ledger: w.ledger, system: w.system, now: now, budget: b.budget,
                                   forceFirstFuture: b.reserved == 0)
        // Apply: cancel, drop, forget, then schedule (new AlarmKit IDs).
        w.system.removeAll { plan.cancel.contains($0.id) }
        for key in plan.dropKeys { w.ledger.occurrences[key] = nil }
        for key in Array(w.ledger.occurrences.keys) {
            let kept = w.ledger.occurrences[key]!.alarms.filter { !plan.cancel.contains($0.key) && !plan.forget.contains($0.key) }
            w.ledger.occurrences[key]?.alarms = kept
        }
        for req in plan.toSchedule {
            let occ = req.occurrence
            var armed = w.ledger.occurrences[occ.key]
                ?? ArmedOccurrence(key: occ.key, start: occ.start, end: occ.end, deskLock: occ.deskLock,
                                   scheduleIDs: occ.scheduleIDs, profile: occ.profile)
            for d in req.missing {
                let id = UUID()
                armed.alarms[id] = d
                w.system.append(SystemAlarm(id: id, fireDate: d, isAlerting: false))
            }
            w.ledger.occurrences[occ.key] = armed
        }
        return (plan, planned)
    }

    private func armedKeys(_ w: World) -> Set<String> {
        let present = Set(w.system.map(\.id))
        return Set(w.ledger.occurrences.values.filter { $0.alarms.keys.contains(where: present.contains) }.map(\.key))
    }

    private func occurrence(on day: DayStamp, of id: UUID, in xs: [Occurrence], calendar: Calendar) -> Occurrence? {
        xs.first { DayStamp($0.start, calendar: calendar) == day && $0.scheduleIDs.contains(id) }
    }

    private func skip(_ id: UUID, _ day: DayStamp) -> PlanSkipLock.Change {
        .add(.skip(commitmentID: id.uuidString), day)
    }

    // MARK: Skip tomorrow while armed → cancelled, day after still armed; unskip → re-armed

    func testSkipTomorrowWhileArmedCancelsItAndKeepsTheDayAfter() {
        let c = cal()
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let settings = SequenceSettings()   // 5 s × 15 min, 2 mornings ahead
        let evening = date(c, 2026, 12, 7, 21, 0)
        var w = World()
        let (_, planned) = reconcile(&w, schedules: [s], settings: settings, log: PlanExceptionLog(), now: evening, calendar: c)
        let tue = DayStamp(year: 2026, month: 12, day: 8), wed = DayStamp(year: 2026, month: 12, day: 9)
        let tomorrow = occurrence(on: tue, of: s.id, in: planned, calendar: c)!
        let dayAfter = occurrence(on: wed, of: s.id, in: planned, calendar: c)!
        XCTAssertEqual(armedKeys(w), [tomorrow.key, dayAfter.key])

        // The engine's guard allows it (evening before, nothing running).
        XCTAssertNil(PlanSkipLock.refusal(skip(s.id, tue), planned: planned, ledger: w.ledger, alerting: [], schedules: [s],
                                          calendar: c, now: evening))
        let log = PlanSkipLock.applying(skip(s.id, tue), to: PlanExceptionLog(), now: evening)
        let tomorrowIDs = Set(w.ledger.occurrences[tomorrow.key]!.alarms.keys)
        let (plan, after) = reconcile(&w, schedules: [s], settings: settings, log: log, now: evening.addingTimeInterval(5), calendar: c)
        XCTAssertTrue(tomorrowIDs.isSubset(of: plan.cancel), "every alarm of the skipped morning is cancelled")
        XCTAssertTrue(plan.dropKeys.contains(tomorrow.key))
        XCTAssertNil(occurrence(on: tue, of: s.id, in: after, calendar: c))
        XCTAssertTrue(armedKeys(w).contains(dayAfter.key), "the day after stays armed")
        XCTAssertFalse(armedKeys(w).contains(tomorrow.key))
        XCTAssertTrue(w.system.allSatisfy { !c.isDate($0.fireDate!, inSameDayAs: tomorrow.start) })

        // Unskip → the next reconcile re-arms tomorrow in full.
        let now2 = evening.addingTimeInterval(600)
        XCTAssertNil(PlanSkipLock.refusal(.remove(.skip(commitmentID: s.id.uuidString), tue), planned: planned, ledger: w.ledger,
                                          alerting: [], schedules: [s], calendar: c, now: now2))
        let cleared = PlanSkipLock.applying(.remove(.skip(commitmentID: s.id.uuidString), tue), to: log, now: now2)
        XCTAssertTrue(cleared.entries.isEmpty)
        let (rePlan, _) = reconcile(&w, schedules: [s], settings: settings, log: cleared, now: now2, calendar: c)
        XCTAssertEqual(rePlan.toSchedule.first { $0.occurrence.key == tomorrow.key }?.missing.count, tomorrow.count)
        XCTAssertEqual(armedKeys(w), [tomorrow.key, dayAfter.key])
        XCTAssertEqual(w.system.count, tomorrow.count + dayAfter.count, "no duplicates after re-arming")
    }

    // MARK: The 60-s lock and ringing / running mornings

    func testSkipRefusedWhileRingingRunningOrWithinTheSixtySecondLock() {
        let c = cal()
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let settings = SequenceSettings()
        var w = World()
        let tue = DayStamp(year: 2026, month: 12, day: 8)
        let (_, planned) = reconcile(&w, schedules: [s], settings: settings, log: PlanExceptionLog(),
                                     now: date(c, 2026, 12, 7, 21, 0), calendar: c)
        let start = occurrence(on: tue, of: s.id, in: planned, calendar: c)!.start

        // 61 s before: allowed. 59 s before, at the start, and while it runs: refused.
        let raw: (Date) -> [Occurrence] = { Planner.occurrences(for: [s], settings: settings, now: $0, calendar: c) }
        let early = start.addingTimeInterval(-61)
        XCTAssertNil(PlanSkipLock.refusal(skip(s.id, tue), planned: raw(early), ledger: w.ledger, alerting: [],
                                          schedules: [s], calendar: c, now: early))
        for offset in [-59.0, 0, 120] {
            let now = start.addingTimeInterval(offset)
            XCTAssertEqual(PlanSkipLock.refusal(skip(s.id, tue), planned: raw(now), ledger: w.ledger, alerting: [],
                                                schedules: [s], calendar: c, now: now), PlanSkipLock.lockedReason, "\(offset) s")
        }
        // Ringing (an alerting alarm) is refused even when the clock says otherwise.
        let firstID = w.ledger.occurrences.values.first { DayStamp($0.start, calendar: c) == tue }!.alarms.keys.first!
        XCTAssertEqual(PlanSkipLock.refusal(skip(s.id, tue), planned: raw(early), ledger: w.ledger, alerting: [firstID],
                                            schedules: [s], calendar: c, now: early), PlanSkipLock.lockedReason)
        // A rest day is refused the same way for a Desk Lock about to start; a wake-only day isn't affected.
        XCTAssertNil(PlanSkipLock.refusal(.add(.restDay, tue), planned: raw(start), ledger: w.ledger, alerting: [],
                                          schedules: [s], calendar: c, now: start), "Wake stays on a rest day: nothing to refuse")
    }

    func testProtectedSequenceIsNeverDroppedEvenIfALogSaysSkipped() {
        // Defence in depth: if a skip reached the log for a morning that is already running
        // (e.g. written before the guard existed), the running sequence keeps ringing and is topped up.
        let c = cal()
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let settings = SequenceSettings()
        var w = World()
        let tue = DayStamp(year: 2026, month: 12, day: 8)
        let (_, planned) = reconcile(&w, schedules: [s], settings: settings, log: PlanExceptionLog(),
                                     now: date(c, 2026, 12, 7, 21, 0), calendar: c)
        let morning = occurrence(on: tue, of: s.id, in: planned, calendar: c)!
        var log = PlanExceptionLog()
        log.add(PlanException(kind: .skip(commitmentID: s.id.uuidString), day: tue, createdAt: morning.start))
        for offset in [-30.0, 60] {    // imminent, then ringing
            var copy = w
            let now = morning.start.addingTimeInterval(offset)
            let (plan, after) = reconcile(&copy, schedules: [s], settings: settings, log: log, now: now, calendar: c)
            XCTAssertTrue(after.contains { $0.key == morning.key }, "\(offset) s: still planned")
            XCTAssertFalse(plan.dropKeys.contains(morning.key))
            XCTAssertTrue(plan.cancel.isEmpty)
        }
        // A morning that was never armed is not armed at the last minute because of the skip.
        var fresh = World()
        let (late, _) = reconcile(&fresh, schedules: [s], settings: settings, log: log, now: morning.start.addingTimeInterval(-30), calendar: c)
        XCTAssertFalse(late.toSchedule.contains { $0.occurrence.key == morning.key })
    }

    // MARK: Rest day spanning DST

    func testRestDayOnDaylightSavingDaysPausesDeskAndKeepsWake() {
        // Sydney springs forward on Sun 4 Oct 2026 at 02:00 → 03:00; Berlin falls back on Sun 25 Oct 2026.
        for (zone, y, m, d, hour) in [("Australia/Sydney", 2026, 10, 4, 2), ("Europe/Berlin", 2026, 10, 25, 2)] {
            let c = cal(zone)
            let wake = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
            let desk = WakeSchedule(hour: hour, minute: 30, days: Weekday.everyDay, endMode: .desk)   // inside the DST hour
            let lateDesk = WakeSchedule(hour: 23, minute: 55, days: Weekday.everyDay, endMode: .desk)  // crosses midnight
            let day = DayStamp(year: y, month: m, day: d)
            var log = PlanExceptionLog()
            log.add(PlanException(kind: .restDay, day: day, createdAt: Date(timeIntervalSince1970: 0)))
            let raw = Planner.occurrences(for: [wake, desk, lateDesk], settings: SequenceSettings(),
                                          now: date(c, y, m, d - 1, 12, 0), calendar: c, days: 4)
            let out = PlanSkipFilter.apply(raw, log: log, schedules: [wake, desk, lateDesk], calendar: c)
            let onDay = out.filter { DayStamp($0.start, calendar: c) == day }
            XCTAssertEqual(onDay.map(\.scheduleIDs), [[wake.id]], "\(zone): only the wake stays on the rest day")
            // The late Desk Lock of the evening BEFORE (starts the day before, runs past midnight) stays.
            XCTAssertTrue(out.contains { $0.scheduleIDs == [lateDesk.id] && DayStamp($0.start, calendar: c) == DayStamp(year: y, month: m, day: d - 1) })
            // The rest day's own late Desk Lock (starts on the rest day, ends the next day) pauses.
            XCTAssertFalse(out.contains { $0.scheduleIDs == [lateDesk.id] && DayStamp($0.start, calendar: c) == day })
            // The next day is untouched.
            XCTAssertEqual(out.filter { DayStamp($0.start, calendar: c) == DayStamp(year: y, month: m, day: d + 1) }.count, 3)
        }
    }

    // MARK: Skip + Emergency

    func testSkipAndEmergencyDisarm() {
        let c = cal("Europe/Berlin")
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let settings = SequenceSettings()
        var w = World()
        let tue = DayStamp(year: 2026, month: 12, day: 8)
        let evening = date(c, 2026, 12, 7, 21, 0)
        let (_, planned) = reconcile(&w, schedules: [s], settings: settings, log: PlanExceptionLog(), now: evening, calendar: c)
        let skipped = occurrence(on: tue, of: s.id, in: planned, calendar: c)!
        let log = PlanSkipLock.applying(skip(s.id, tue), to: PlanExceptionLog(), now: evening)
        reconcile(&w, schedules: [s], settings: settings, log: log, now: evening, calendar: c)

        // Emergency "all future" while the skip is in place: everything is removed, arming paused.
        let p = EmergencyScopeRules.plan(scope: .allFuture, ledger: w.ledger, read: w.system, lastKnown: w.system,
                                         now: evening.addingTimeInterval(60), earlyWindow: 3600, span: 900)
        XCTAssertFalse(p.preservedKeys.contains(skipped.key))
        w.system.removeAll { p.cancel.contains($0.id) || p.stop.contains($0.id) }
        w.ledger = p.ledgerAfter
        let (pausedPlan, _) = reconcile(&w, schedules: [s], settings: settings, log: log, now: evening.addingTimeInterval(120),
                                        calendar: c, paused: true)
        XCTAssertTrue(pausedPlan.toSchedule.isEmpty)

        // While paused, the morning that passes is NOT recorded as overridden: the paused-commitment
        // recorder runs the planner through the same filter.
        let since = evening, later = date(c, 2026, 12, 8, 12, 0)
        let wouldOverride = PlanSkipFilter.apply(Planner.occurrences(for: [s], settings: settings, now: since, calendar: c, days: 3),
                                                 log: log, schedules: [s], calendar: c)
            .filter { $0.start > since && $0.start <= later }
        XCTAssertTrue(wouldOverride.isEmpty)
        // It is recorded as skipped (neutral) instead.
        let neutral = PlanSkipFilter.plannedRecords(occurrences: Planner.occurrences(for: [s], settings: settings, now: since, calendar: c, days: 3),
                                                    log: log, schedules: [s], calendar: c, now: later, knownKeys: [], label: { _ in "Wake" })
        XCTAssertEqual(neutral.map(\.sessionKey), [skipped.key])
        XCTAssertEqual(neutral.first?.outcome, .skipped)
        XCTAssertEqual(neutral.first?.category, .wake)

        // Resume arming after the skipped day: the skipped morning stays unarmed, the next one arms.
        let resume = date(c, 2026, 12, 8, 5, 0)
        reconcile(&w, schedules: [s], settings: settings, log: log, now: resume, calendar: c)
        XCTAssertFalse(armedKeys(w).contains(skipped.key))
        let wed = occurrence(on: DayStamp(year: 2026, month: 12, day: 9), of: s.id, in: planned, calendar: c)!
        XCTAssertEqual(armedKeys(w), [wed.key], "Wed armed (Thu is past the 2-day horizon at 5:00)")
        // The wake-only Emergency scope's expected state also excludes the skipped morning.
        XCTAssertFalse(EmergencyScopeRules.expectedArmedAfter(p, planned: PlanSkipFilter.apply(planned, log: log, schedules: [s], calendar: c),
                                                              now: evening).contains { $0.key == skipped.key })
    }

    // MARK: Merged mornings

    func testSkipOfAMergedMorningNeedsEverySchedule() {
        let c = cal()
        let a = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 6, minute: 5, days: Weekday.everyDay)   // merges with a
        let settings = SequenceSettings()
        let tue = DayStamp(year: 2026, month: 12, day: 8)
        let evening = date(c, 2026, 12, 7, 21, 0)
        var w = World()
        let (_, planned) = reconcile(&w, schedules: [a, b], settings: settings, log: PlanExceptionLog(), now: evening, calendar: c)
        let merged = occurrence(on: tue, of: a.id, in: planned, calendar: c)!
        XCTAssertEqual(Set(merged.scheduleIDs), [a.id, b.id])

        let onlyA = PlanSkipLock.applying(skip(a.id, tue), to: PlanExceptionLog(), now: evening)
        let (p1, _) = reconcile(&w, schedules: [a, b], settings: settings, log: onlyA, now: evening, calendar: c)
        XCTAssertTrue(p1.cancel.isEmpty, "b still needs the merged sequence: nothing is cancelled")
        XCTAssertTrue(armedKeys(w).contains(merged.key))

        let both = PlanSkipLock.applying(skip(b.id, tue), to: onlyA, now: evening)
        let (p2, _) = reconcile(&w, schedules: [a, b], settings: settings, log: both, now: evening, calendar: c)
        XCTAssertTrue(p2.dropKeys.contains(merged.key))
        XCTAssertFalse(armedKeys(w).contains(merged.key))
        XCTAssertEqual(PlanSkipFilter.plannedOutcome(start: merged.start, scheduleIDs: merged.scheduleIDs, log: both,
                                                     schedules: [a.id: a, b.id: b], calendar: c), .skipped)
        XCTAssertNil(PlanSkipFilter.plannedOutcome(start: merged.start, scheduleIDs: merged.scheduleIDs, log: onlyA,
                                                   schedules: [a.id: a, b.id: b], calendar: c))
    }

    // MARK: 720 cap

    func testSkipNeverExceedsThePendingCapAndFreesTheBudget() {
        let c = cal()
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let settings = SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 3)   // 361 per morning
        let tue = DayStamp(year: 2026, month: 12, day: 8)
        let evening = date(c, 2026, 12, 7, 21, 0)
        var w = World()
        reconcile(&w, schedules: [s], settings: settings, log: PlanExceptionLog(), now: evening, calendar: c)
        XCTAssertLessThanOrEqual(w.system.count, AlarmLimits.maxPendingAlarms)
        let before = armedKeys(w)

        let log = PlanSkipLock.applying(skip(s.id, tue), to: PlanExceptionLog(), now: evening)
        let (plan, _) = reconcile(&w, schedules: [s], settings: settings, log: log, now: evening.addingTimeInterval(5), calendar: c)
        XCTAssertLessThanOrEqual(w.system.count, AlarmLimits.maxPendingAlarms, "never above 720")
        XCTAssertFalse(armedKeys(w).contains { k in w.ledger.occurrences[k].map { DayStamp($0.start, calendar: c) == tue } ?? false })
        XCTAssertFalse(plan.chosen.isEmpty)
        XCTAssertEqual(plan.chosen.first.map { DayStamp($0.start, calendar: c) }, DayStamp(year: 2026, month: 12, day: 9),
                       "the next unskipped morning becomes the primary one")
        XCTAssertNotEqual(armedKeys(w), before)
    }

    // MARK: Persistence and migration

    func testExceptionLogPersistenceRoundTrip() throws {
        let c = cal()
        let id = UUID()
        var log = PlanExceptionLog()
        log.add(PlanException(kind: .skip(commitmentID: id.uuidString), day: DayStamp(year: 2026, month: 12, day: 8),
                              createdAt: date(c, 2026, 12, 7, 21, 0)))
        log.add(PlanException(kind: .restDay, day: DayStamp(year: 2026, month: 12, day: 12), createdAt: date(c, 2026, 12, 7, 21, 1)))
        let data = try JSONEncoder().encode(log)
        let back = try JSONDecoder().decode(PlanExceptionLog.self, from: data)
        XCTAssertEqual(back, log)
        XCTAssertTrue(back.isSkipped(id.uuidString, on: DayStamp(year: 2026, month: 12, day: 8)))
        XCTAssertTrue(back.isRestDay(DayStamp(year: 2026, month: 12, day: 12)))
        // Neutral attendance records survive the attendance store's coding too.
        let r = AttendanceRecord(sessionKey: "k", label: "Wake", scheduledStart: date(c, 2026, 12, 8, 6, 0), endedAt: nil,
                                 outcome: .rest, category: .work)
        let rBack = try JSONDecoder().decode(AttendanceRecord.self, from: JSONEncoder().encode(r))
        XCTAssertEqual(rBack, r)
        XCTAssertEqual(rBack.outcome.rawValue, "rest")
        XCTAssertEqual(AttendanceRecord.Outcome.skipped.rawValue, "skipped")
    }

    func testUpgradeHasNoExceptionsAndPlansExactlyAsBefore() {
        // An install upgrading from v1.2 / the RC has no `d2.plan.exceptions.v1` value: the store
        // reads an empty log, and the filter returns the planner output unchanged (same keys, so
        // nothing re-arms on upgrade).
        XCTAssertNil(try? JSONDecoder().decode(PlanExceptionLog.self, from: Data()))   // → store falls back to empty
        let empty = PlanExceptionLog()
        XCTAssertTrue(empty.entries.isEmpty)
        let c = cal()
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.weekdays)
        let desk = WakeSchedule(hour: 9, minute: 0, days: Weekday.weekdays, endMode: .desk)
        let raw = Planner.occurrences(for: [s, desk], settings: SequenceSettings(), now: date(c, 2026, 12, 7, 21, 0), calendar: c)
        XCTAssertEqual(PlanSkipFilter.apply(raw, log: empty, schedules: [s, desk], calendar: c), raw)
        XCTAssertTrue(PlanSkipFilter.plannedRecords(occurrences: raw, log: empty, schedules: [s, desk], calendar: c,
                                                    now: .distantFuture, knownKeys: [], label: { _ in "" }).isEmpty)
        // Attendance written by earlier builds decodes unchanged.
        let old = #"{"sessionKey":"a","label":"Wake","scheduledStart":0,"outcome":"atDesk","category":"wake"}"#
        XCTAssertEqual(try JSONDecoder().decode(AttendanceRecord.self, from: Data(old.utf8)).outcome, .atDesk)
    }

    // MARK: Missed / overridden recorders and neutral records

    func testNeutralRecordsSkipTrackedAndKnownSequences() {
        let c = cal()
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay)
        let desk = WakeSchedule(hour: 9, minute: 0, days: Weekday.everyDay, endMode: .desk)
        let tue = DayStamp(year: 2026, month: 12, day: 8)
        var log = PlanExceptionLog()
        log.add(PlanException(kind: .restDay, day: tue, createdAt: .distantPast))
        log.add(PlanException(kind: .skip(commitmentID: s.id.uuidString), day: tue, createdAt: .distantPast))
        let raw = Planner.occurrences(for: [s, desk], settings: SequenceSettings(), now: date(c, 2026, 12, 7, 12, 0), calendar: c, days: 3)
        let noon = date(c, 2026, 12, 8, 12, 0)
        let recs = PlanSkipFilter.plannedRecords(occurrences: raw, log: log, schedules: [s, desk], calendar: c, now: noon,
                                                 knownKeys: [], label: { _ in "x" })
        XCTAssertEqual(recs.map(\.outcome), [.skipped, .rest], "wake skipped by name, Desk paused by the rest day")
        XCTAssertEqual(recs.map(\.category), [.wake, .work])
        // Already recorded or still tracked: left alone.
        let known = Set(recs.prefix(1).map(\.sessionKey))
        XCTAssertEqual(PlanSkipFilter.plannedRecords(occurrences: raw, log: log, schedules: [s, desk], calendar: c, now: noon,
                                                     knownKeys: known, label: { _ in "x" }).count, 1)
        // Before the start nothing is recorded yet.
        XCTAssertTrue(PlanSkipFilter.plannedRecords(occurrences: raw, log: log, schedules: [s, desk], calendar: c,
                                                    now: date(c, 2026, 12, 8, 5, 0), knownKeys: [], label: { _ in "x" }).isEmpty)
        // The missed recorder's check: a skipped sequence that ran out anyway is not "missed".
        let wakeOcc = raw.first { DayStamp($0.start, calendar: c) == tue && $0.scheduleIDs == [s.id] }!
        XCTAssertTrue(PlanSkipFilter.isFullySkipped(start: wakeOcc.start, scheduleIDs: wakeOcc.scheduleIDs, log: log,
                                                    schedules: [s.id: s, desk.id: desk], calendar: c))
        XCTAssertFalse(PlanSkipFilter.isFullySkipped(start: wakeOcc.start, scheduleIDs: [], log: log,
                                                     schedules: [:], calendar: c), "v1.0 record without IDs: never skipped")
    }

    // MARK: Adherence and streaks

    private func rec(_ c: Calendar, _ d: Int, _ outcome: AttendanceRecord.Outcome, _ cat: AdherenceCategory = .wake,
                     key: String? = nil) -> AttendanceRecord {
        AttendanceRecord(sessionKey: key ?? "\(cat.rawValue)-\(d)-\(outcome.rawValue)", label: "", scheduledStart: date(c, 2026, 12, d, 6, 0),
                         endedAt: outcome == .atDesk ? date(c, 2026, 12, d, 6, 2) : nil, outcome: outcome, category: cat)
    }

    func testStreakContinuesAcrossRestAndSkippedDays() {
        let c = cal()
        let today = DayStamp(year: 2026, month: 12, day: 7)
        let rs = [rec(c, 1, .atDesk), rec(c, 2, .atDesk), rec(c, 3, .rest, .work), rec(c, 4, .skipped),
                  rec(c, 5, .atDesk), rec(c, 6, .atDesk), rec(c, 7, .atDesk)]
        let overall = Adherence.streaks(rs, category: nil, today: today, calendar: c)
        XCTAssertEqual(overall.current, 5, "rest and skipped days neither extend nor break it")
        XCTAssertEqual(Adherence.streaks(rs, category: .wake, today: today, calendar: c).current, 5)
        let sums = Adherence.summaries(rs, days: (1...7).map { DayStamp(year: 2026, month: 12, day: $0) }, today: today, calendar: c)
        XCTAssertEqual(sums[2].overall, .rest)
        XCTAssertEqual(sums[3].overall, .skipped)
        XCTAssertFalse(DayStatus.rest.isCounted)
        XCTAssertFalse(DayStatus.skipped.isCounted)
        // A rest day where Wake was kept (Wake stays on rest days) is a normal kept day.
        let mixed = [rec(c, 3, .rest, .work), rec(c, 3, .atDesk)]
        XCTAssertEqual(Adherence.status(of: mixed, day: DayStamp(year: 2026, month: 12, day: 3), today: today), .success)
        // A miss on a rest day still counts (Wake is not paused).
        let missed = [rec(c, 3, .rest, .work), rec(c, 3, .missed)]
        XCTAssertEqual(Adherence.status(of: missed, day: DayStamp(year: 2026, month: 12, day: 3), today: today), .missed)
        // Desk streak passes over skipped / rest sessions.
        let desk = [rec(c, 1, .atDesk, .work), rec(c, 2, .skipped, .work), rec(c, 3, .rest, .work), rec(c, 4, .atDesk, .work)]
        XCTAssertEqual(Attendance.streak(desk), 2)
    }

    func testAdherenceRatioExcludesRestAndSkipped() {
        let c = cal()
        let today = DayStamp(year: 2026, month: 12, day: 7)
        let rs = [rec(c, 1, .atDesk), rec(c, 2, .missed), rec(c, 3, .rest, .work), rec(c, 4, .skipped), rec(c, 5, .atDesk)]
        let st = Adherence.stats(rs, category: nil, year: 2026, month: 12, today: today, calendar: c)
        XCTAssertEqual(st.successDays, 2)
        XCTAssertEqual(st.missedDays, 1)
        XCTAssertEqual(st.monthRate!, 2.0 / 3.0, accuracy: 0.0001, "rest and skipped days are left out of the ratio")

        // D2 Progress: marks, kept / resolved and the adherence row leave them out too.
        let ctx = ProgressContext()
        let week = ProgressModel.week(records: rs, now: date(c, 2026, 12, 7, 12, 0), calendar: c, style: .twelveHour, context: ctx)
        XCTAssertEqual(week.kept, 2)
        XCTAssertEqual(week.resolved, 3)
        XCTAssertEqual(week.rows.first { $0.id == "adherence" }?.value, "67%")
        let restDay = week.days.first { $0.day == DayStamp(year: 2026, month: 12, day: 3) }!
        XCTAssertTrue(restDay.marks.isEmpty)
        XCTAssertEqual(restDay.countLabel, "Rest day")
        XCTAssertEqual(week.days.first { $0.day == DayStamp(year: 2026, month: 12, day: 4) }?.countLabel, "Skipped")
        let month = ProgressModel.month(year: 2026, month: 12, records: rs, now: date(c, 2026, 12, 7, 12, 0), calendar: c, context: ctx)
        XCTAssertEqual(month.kept, 2)
        XCTAssertEqual(month.resolved, 3)
        XCTAssertTrue(month.cells.contains { $0.accessibilityLabel.hasSuffix("Rest day.") })
    }
}
