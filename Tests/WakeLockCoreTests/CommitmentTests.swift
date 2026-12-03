import XCTest
@testable import WakeLockCore

/// v1.2 commitments: alarm modes, escalation, independent wake / work sequences, edit locking,
/// sleep schedule, wind-down, adherence rules, and migration from v1.0 / v1.1 data.
final class CommitmentTests: XCTestCase {
    /// The commitments branch was written against 5 s × 30 min; the RC default is 15 min. These
    /// tests pin 30 min so their overlap assumptions don't depend on the shipping default.
    static let thirtyMinutes = SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 3)

    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()
    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    // Monday 7 Dec 2026, 01:00 Sydney.
    var monday: Date { date(2026, 12, 7, 1) }

    // MARK: Migration

    func testV10ScheduleDecodesAsSilentWakeWithIPhoneDismissal() throws {
        let json = #"{"id":"6A0E2A43-9E9B-4C8F-9E54-1D1B8E2B6F00","hour":4,"minute":45,"days":[2,3],"isEnabled":true,"label":""}"#
        let s = try JSONDecoder().decode(WakeSchedule.self, from: Data(json.utf8))
        XCTAssertEqual(s.kind, .wake)
        XCTAssertEqual(s.alarmMode, .silent)
        XCTAssertEqual(s.dismissal, .iphone)
        XCTAssertNil(s.bedtime)
        XCTAssertEqual(s.profile, .wake)
    }

    func testV11DeskScheduleDecodesAsSilentWorkSessionWithMacDismissal() throws {
        let json = #"{"id":"6A0E2A43-9E9B-4C8F-9E54-1D1B8E2B6F00","hour":5,"minute":0,"days":[2],"isEnabled":true,"label":"Deep work","endMode":"desk"}"#
        let s = try JSONDecoder().decode(WakeSchedule.self, from: Data(json.utf8))
        XCTAssertEqual(s.kind, .work)
        XCTAssertEqual(s.dismissal, .mac)
        XCTAssertEqual(s.alarmMode, .silent)
    }

    func testV11AttendanceDecodesAsWork() throws {
        let json = #"[{"sessionKey":"k","label":"Deep work","scheduledStart":0,"endedAt":60,"outcome":"atDesk","method":"qr"}]"#
        let r = try JSONDecoder().decode([AttendanceRecord].self, from: Data(json.utf8))
        XCTAssertEqual(r[0].category, .work)
        XCTAssertEqual(r[0].secondsToComplete, 60)
    }

    func testKeysUnchangedForV10AndV11ProfilesSoUpgradeDoesNotReArm() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(Occurrence.makeKey(start: t, intervalSeconds: 5, count: 360, profile: .wake), "1800000000-5s-x360")
        let desk = SequenceProfile(kind: .work, deskLock: true)
        XCTAssertEqual(Occurrence.makeKey(start: t, intervalSeconds: 5, count: 360, profile: desk), "1800000000-5s-x360-desk")
        // New profiles get distinct keys, so changing mode re-arms with the right sounds.
        let esc = SequenceProfile(kind: .wake, mode: .escalate, escalateAfterMinutes: 10)
        XCTAssertEqual(esc.keySuffix, "-esc10")
        XCTAssertEqual(SequenceProfile(kind: .work).keySuffix, "-work")
        XCTAssertEqual(SequenceProfile(mode: .audible).keySuffix, "-aud")
    }

    // MARK: Alarm modes

    func testSilentSequenceHasNoAudibleAlarms() {
        let o = Occurrence(start: monday, end: monday.addingTimeInterval(1795), intervalSeconds: 5, scheduleIDs: [], profile: .wake)
        XCTAssertNil(o.firstAudibleIndex)
        XCTAssertFalse((1...o.count).contains { o.isAudible(index: $0) })
    }

    func testEscalationStartsAudibleExactlyAfterDelay() {
        for minutes in AlarmMode.escalationOptions {
            let p = SequenceProfile(kind: .wake, mode: .escalate, escalateAfterMinutes: minutes)
            let o = Occurrence(start: monday, end: monday.addingTimeInterval(1795), intervalSeconds: 5, scheduleIDs: [], profile: p)
            let first = try! XCTUnwrap(o.firstAudibleIndex)
            // Alarm `first` fires `minutes` after the start; every earlier one is silent.
            XCTAssertEqual(o.fireDates[first - 1].timeIntervalSince(o.start), TimeInterval(minutes * 60))
            XCTAssertFalse(o.isAudible(index: first - 1))
            XCTAssertTrue(o.isAudible(index: first))
            XCTAssertTrue(o.isAudible(index: o.count))
        }
    }

    func testEscalationBeyondSequenceNeverTurnsAudible() {
        let p = SequenceProfile(mode: .escalate, escalateAfterMinutes: 15)
        let o = Occurrence(start: monday, end: monday.addingTimeInterval(600), intervalSeconds: 5, scheduleIDs: [], profile: p)
        XCTAssertNil(o.firstAudibleIndex)
    }

    func testAudibleIsAudibleFromFirstAlarm() {
        let o = Occurrence(start: monday, end: monday.addingTimeInterval(60), intervalSeconds: 5, scheduleIDs: [],
                           profile: SequenceProfile(mode: .audible))
        XCTAssertEqual(o.firstAudibleIndex, 1)
    }

    func testSilentScheduleNeverEscalatesEvenWithStoredDelay() {
        let s = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay, alarmMode: .silent, escalateAfterMinutes: 2)
        XCTAssertEqual(s.profile.escalateAfterMinutes, 0)
        XCTAssertEqual(s.profile.mode, .silent)
    }

    // MARK: Independence

    func testWakeAndWorkSessionsAreSeparateSequences() {
        let wake = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay, label: "Wake")
        let deep = WakeSchedule(hour: 5, minute: 0, days: Weekday.everyDay, label: "Morning deep work", endMode: .desk)
        let biz = WakeSchedule(hour: 18, minute: 0, days: Weekday.everyDay, label: "Business", endMode: .desk)
        let occ = Planner.occurrences(for: [wake, deep, biz], settings: Self.thirtyMinutes, now: monday, calendar: cal, days: 1)
        XCTAssertEqual(occ.map(\.scheduleIDs), [[wake.id], [deep.id], [biz.id]])
        XCTAssertEqual(occ.map(\.deskLock), [false, true, true])
        XCTAssertLessThan(occ[1].start, occ[0].end, "4:45 (30 min) and 5:00 overlap and stay separate")
    }

    func testSameProfileOverlapStillMergesToAvoidDuplicates() {
        let a = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 4, minute: 50, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [a, b], settings: Self.thirtyMinutes, now: monday, calendar: cal, days: 1)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(Set(occ[0].scheduleIDs), [a.id, b.id])
    }

    func testDifferentAlarmModesDoNotMerge() {
        let a = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 4, minute: 50, days: Weekday.everyDay, alarmMode: .escalate, escalateAfterMinutes: 5)
        let occ = Planner.occurrences(for: [a, b], settings: Self.thirtyMinutes, now: monday, calendar: cal, days: 1)
        XCTAssertEqual(occ.count, 2)
    }

    func testDismissingWakeDoesNotDismissOverlappingWorkSession() {
        let wake = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay)
        let deep = WakeSchedule(hour: 5, minute: 0, days: Weekday.everyDay, endMode: .desk)
        let occ = Planner.occurrences(for: [wake, deep], settings: Self.thirtyMinutes, now: monday, calendar: cal, days: 1)
        var ledger = Ledger()
        ledger.dismiss(key: occ[0].key, start: occ[0].start, end: occ[0].end, scheduleIDs: occ[0].scheduleIDs)
        XCTAssertTrue(ledger.isDismissed(occ[0]))
        XCTAssertFalse(ledger.isDismissed(occ[1]), "I'M UP must not cancel the 5:00 work commitment")
        // And the reconciler still arms it.
        let plan = Reconciler.plan(desired: occ, ledger: ledger, system: [], now: monday, budget: 10_000)
        XCTAssertEqual(plan.chosen.map(\.key), [occ[1].key])
    }

    func testLegacyDismissedWindowStillCoversEverything() throws {
        let json = #"{"occurrences":{},"dismissed":{},"dismissedWindows":[{"start":0,"end":4102444800}]}"#
        let ledger = try JSONDecoder().decode(Ledger.self, from: Data(json.utf8))
        let o = Occurrence(start: monday, end: monday.addingTimeInterval(60), intervalSeconds: 5, scheduleIDs: [UUID()])
        XCTAssertTrue(ledger.isDismissed(o))
    }

    func testOldLedgerOccurrenceDecodesWithEmptyScheduleIDs() throws {
        let json = #"{"key":"k","start":0,"end":60,"alarms":[],"deskLock":true}"#
        let a = try JSONDecoder().decode(ArmedOccurrence.self, from: Data(json.utf8))
        XCTAssertEqual(a.scheduleIDs, [])
        XCTAssertEqual(a.profile, SequenceProfile(kind: .work, deskLock: true))
    }

    // MARK: Edit locking

    func testEditingARunningCommitmentDoesNotCreateAnEscapeTwin() {
        let id = UUID()
        let start = monday.addingTimeInterval(-120)          // started 2 min ago
        let desk = Occurrence(start: start, end: start.addingTimeInterval(1795), intervalSeconds: 5, scheduleIDs: [id],
                              profile: SequenceProfile(kind: .work, deskLock: true))
        var ledger = Ledger()
        ledger.occurrences[desk.key] = ArmedOccurrence(key: desk.key, start: desk.start, end: desk.end,
                                                       alarms: [UUID(): desk.end], deskLock: true, scheduleIDs: [id], profile: desk.profile)
        // User switches the same schedule to iPhone dismissal while it runs.
        let edited = Occurrence(start: start, end: start.addingTimeInterval(1795), intervalSeconds: 5, scheduleIDs: [id], profile: .wake)
        let plan = Reconciler.plan(desired: [edited], ledger: ledger, system: [], now: monday, budget: 10_000)
        XCTAssertFalse(plan.chosen.contains { $0.key == edited.key }, "no iPhone-dismissable twin while the Mac session runs")
        XCTAssertFalse(plan.dropKeys.contains(desk.key), "the running Mac session keeps going")
    }

    func testEditedTwinOfAnotherScheduleIsStillArmed() {
        let start = monday.addingTimeInterval(-120)
        let running = Occurrence(start: start, end: start.addingTimeInterval(1795), intervalSeconds: 5, scheduleIDs: [UUID()],
                                 profile: SequenceProfile(kind: .work, deskLock: true))
        var ledger = Ledger()
        ledger.occurrences[running.key] = ArmedOccurrence(key: running.key, start: running.start, end: running.end,
                                                          deskLock: true, scheduleIDs: running.scheduleIDs, profile: running.profile)
        let other = Occurrence(start: monday.addingTimeInterval(300), end: monday.addingTimeInterval(600), intervalSeconds: 5,
                               scheduleIDs: [UUID()])
        let plan = Reconciler.plan(desired: [other], ledger: ledger, system: [], now: monday, budget: 10_000)
        XCTAssertEqual(plan.chosen.map(\.key), [other.key])
    }

    // MARK: Sleep schedule

    func testSleepDurationWrapsMidnight() {
        XCTAssertEqual(SleepPlan.durationMinutes(bedtime: ClockTime(hour: 20, minute: 10), wake: ClockTime(hour: 4, minute: 10)), 480)
        XCTAssertEqual(SleepPlan.durationMinutes(bedtime: ClockTime(hour: 1, minute: 0), wake: ClockTime(hour: 9, minute: 30)), 510)
        XCTAssertEqual(SleepPlan.describe(minutes: 480), "8 hr")
        XCTAssertEqual(SleepPlan.describe(minutes: 450), "7 hr 30 min")
    }

    func testClockTimeNormalisesAndRounds() {
        XCTAssertEqual(ClockTime(hour: 25, minute: 70), ClockTime(hour: 2, minute: 10))
        XCTAssertEqual(ClockTime(minutes: -10), ClockTime(hour: 23, minute: 50))
        XCTAssertEqual(ClockTime(hour: 4, minute: 12).rounded(to: 5), ClockTime(hour: 4, minute: 10))
    }

    func testBedtimeIsEveningBeforeWeekdayWake() {
        let wake = WakeSchedule(hour: 4, minute: 10, days: Weekday.weekdays, bedtime: ClockTime(hour: 20, minute: 10))
        // From Sunday noon: first bedtime is Sunday 20:10 for Monday's wake.
        let beds = SleepPlan.bedtimes(for: [wake], from: date(2026, 12, 6, 12), to: date(2026, 12, 8, 12), calendar: cal)
        XCTAssertEqual(beds.first?.bedtime, date(2026, 12, 6, 20, 10))
        XCTAssertEqual(beds.first?.wake, date(2026, 12, 7, 4, 10))
        // Friday night has no bedtime (no Saturday wake on a weekday schedule).
        let fri = SleepPlan.bedtimes(for: [wake], from: date(2026, 12, 11, 12), to: date(2026, 12, 12, 12), calendar: cal)
        XCTAssertTrue(fri.isEmpty)
    }

    func testWeekdayAndWeekendSleepSchedules() {
        let wd = WakeSchedule(hour: 4, minute: 10, days: Weekday.weekdays, bedtime: ClockTime(hour: 20, minute: 10))
        let we = WakeSchedule(hour: 7, minute: 0, days: Weekday.weekend, bedtime: ClockTime(hour: 22, minute: 30))
        let beds = SleepPlan.bedtimes(for: [wd, we], from: date(2026, 12, 11, 12), to: date(2026, 12, 13, 12), calendar: cal)
        XCTAssertEqual(beds.map(\.bedtime), [date(2026, 12, 11, 22, 30), date(2026, 12, 12, 22, 30)])
    }

    func testBedtimeAcrossDaylightSavingKeepsChosenClockTime() {
        // Sydney DST ends Sunday 5 Apr 2026 03:00 → 02:00. Bedtime Sat 22:00, wake Sun 06:00.
        let s = WakeSchedule(hour: 6, minute: 0, days: [.sunday], bedtime: ClockTime(hour: 22, minute: 0))
        let beds = SleepPlan.bedtimes(for: [s], from: date(2026, 4, 4, 12), to: date(2026, 4, 5, 12), calendar: cal)
        let b = try! XCTUnwrap(beds.first)
        XCTAssertEqual(b.wake, date(2026, 4, 5, 6))
        XCTAssertEqual(b.bedtime, date(2026, 4, 4, 22), "bedtime stays at the 22:00 the user picked")
        XCTAssertEqual(b.wake.timeIntervalSince(b.bedtime), 9 * 3600, "the clock goes back, so the real night is 9 h")
    }

    func testActiveBlockingWindow() {
        let wake = WakeSchedule(hour: 4, minute: 10, days: Weekday.everyDay, bedtime: ClockTime(hour: 20, minute: 10))
        XCTAssertNotNil(SleepPlan.activeWindow(for: [wake], now: date(2026, 12, 7, 23), calendar: cal))
        XCTAssertNotNil(SleepPlan.activeWindow(for: [wake], now: date(2026, 12, 7, 3), calendar: cal))
        XCTAssertNil(SleepPlan.activeWindow(for: [wake], now: date(2026, 12, 7, 12), calendar: cal))
        XCTAssertNil(SleepPlan.activeWindow(for: [wake], now: date(2026, 12, 7, 4, 10), calendar: cal), "ends at wake")
    }

    // MARK: Wind-down

    func testWindDownMatchesBriefExample() {
        let wake = WakeSchedule(hour: 4, minute: 10, days: Weekday.everyDay, bedtime: ClockTime(hour: 20, minute: 10))
        let r = WindDown.reminders(for: [wake], settings: WindDownSettings(enabled: true, offsets: [30, 10], atBedtime: true),
                                   now: date(2026, 12, 7, 12), calendar: cal, days: 1)
        XCTAssertEqual(Array(r.prefix(3)).map(\.date), [date(2026, 12, 7, 19, 40), date(2026, 12, 7, 20, 0), date(2026, 12, 7, 20, 10)])
        XCTAssertEqual(Set(r.map(\.id)).count, r.count)
    }

    func testWindDownOffAndCapped() {
        let wake = WakeSchedule(hour: 4, minute: 10, days: Weekday.everyDay, bedtime: ClockTime(hour: 20, minute: 10))
        XCTAssertTrue(WindDown.reminders(for: [wake], settings: WindDownSettings(enabled: false), now: monday, calendar: cal).isEmpty)
        let many = WindDown.reminders(for: [wake], settings: WindDownSettings(enabled: true, offsets: [90, 60, 45, 30, 20, 10, 5]),
                                      now: monday, calendar: cal, days: 30)
        XCTAssertLessThanOrEqual(many.count, WindDown.maxPending)
    }

    // MARK: Bedtime verification

    func testBedtimeVerification() {
        let bed = date(2026, 12, 7, 20, 10)
        let now = bed.addingTimeInterval(3600)
        XCTAssertEqual(BedtimeVerifier.outcome(bedtime: bed, checkIn: bed.addingTimeInterval(-600), healthSleepStart: nil, now: now)?.0, .atDesk)
        XCTAssertEqual(BedtimeVerifier.outcome(bedtime: bed, checkIn: bed.addingTimeInterval(1800), healthSleepStart: nil, now: now)?.0, .missed)
        XCTAssertNil(BedtimeVerifier.outcome(bedtime: bed, checkIn: bed.addingTimeInterval(-5 * 3600), healthSleepStart: nil, now: now),
                     "a check-in hours early doesn't count; still waiting")
        XCTAssertNil(BedtimeVerifier.outcome(bedtime: bed, checkIn: nil, healthSleepStart: nil, now: now))
        XCTAssertEqual(BedtimeVerifier.outcome(bedtime: bed, checkIn: nil, healthSleepStart: nil, now: bed.addingTimeInterval(9 * 3600))?.0, .unverified)
        // Health wins over a check-in.
        let h = BedtimeVerifier.outcome(bedtime: bed, checkIn: bed, healthSleepStart: bed.addingTimeInterval(3600), now: now)
        XCTAssertEqual(h?.0, .missed); XCTAssertEqual(h?.1, .health)
    }

    func testHealthSleepStartIgnoresNapsAndShortSamples() {
        let bed = date(2026, 12, 7, 20, 10)
        let samples: [(start: Date, end: Date)] = [
            (bed.addingTimeInterval(-6 * 3600), bed.addingTimeInterval(-5 * 3600)),   // afternoon nap
            (bed.addingTimeInterval(300), bed.addingTimeInterval(400)),               // < 10 min
            (bed.addingTimeInterval(900), bed.addingTimeInterval(8 * 3600)),
        ]
        XCTAssertEqual(BedtimeVerifier.sleepStart(around: bed, samples: samples), bed.addingTimeInterval(900))
    }

    // MARK: Adherence

    func rec(_ day: Int, _ cat: AdherenceCategory, _ outcome: AttendanceRecord.Outcome, seconds: Int = 60) -> AttendanceRecord {
        let s = date(2026, 12, day, cat == .bedtime ? 21 : 5)
        return AttendanceRecord(sessionKey: "\(day)-\(cat)-\(UUID())", label: "", scheduledStart: s,
                                endedAt: s.addingTimeInterval(TimeInterval(seconds)), outcome: outcome, category: cat)
    }

    func testDayStatusRules() {
        let today = DayStamp(year: 2026, month: 12, day: 10)
        let d = DayStamp(year: 2026, month: 12, day: 5)
        XCTAssertEqual(Adherence.status(of: [], day: d, today: today), .unscheduled)
        XCTAssertEqual(Adherence.status(of: [], day: today, today: today), .pending)
        XCTAssertEqual(Adherence.status(of: [], day: DayStamp(year: 2026, month: 12, day: 11), today: today), .future)
        XCTAssertEqual(Adherence.status(of: [rec(5, .wake, .atDesk), rec(5, .work, .atDesk)], day: d, today: today), .success)
        XCTAssertEqual(Adherence.status(of: [rec(5, .wake, .atDesk), rec(5, .work, .missed)], day: d, today: today), .missed)
        XCTAssertEqual(Adherence.status(of: [rec(5, .wake, .override), rec(5, .work, .atDesk)], day: d, today: today), .overridden)
        XCTAssertEqual(Adherence.status(of: [rec(5, .wake, .atDesk), rec(5, .bedtime, .unverified)], day: d, today: today), .unverified)
        XCTAssertEqual(Adherence.status(of: [rec(5, .wake, .override), rec(5, .work, .missed)], day: d, today: today), .missed)
    }

    func testStreaksSkipUnscheduledAndUnverifiedButBreakOnMissOrOverride() {
        let today = DayStamp(year: 2026, month: 12, day: 10)
        var rs = [rec(1, .wake, .atDesk), rec(2, .wake, .atDesk), rec(3, .wake, .missed),
                  rec(4, .wake, .atDesk), rec(5, .wake, .atDesk), rec(6, .wake, .atDesk),
                  // 7: unscheduled
                  rec(8, .wake, .atDesk), rec(8, .bedtime, .unverified),
                  rec(9, .wake, .atDesk)]
        var s = Adherence.streaks(rs, category: nil, today: today, calendar: cal)
        XCTAssertEqual(s.current, 4)     // 4, 5, 6, 9 (7 unscheduled, 8 unverified: skipped)
        // 10 is today and nothing is resolved yet: doesn't break it.
        XCTAssertEqual(s.longest, 4)
        rs.append(rec(10, .work, .override))
        s = Adherence.streaks(rs, category: nil, today: today, calendar: cal)
        XCTAssertEqual(s.current, 0)
        XCTAssertEqual(s.longest, 4)
        // Wake-only streak ignores the work override.
        XCTAssertEqual(Adherence.streaks(rs, category: .wake, today: today, calendar: cal).current, 5)
    }

    func testMonthStats() {
        let today = DayStamp(year: 2026, month: 12, day: 10)
        let rs = [rec(1, .wake, .atDesk, seconds: 30), rec(2, .wake, .atDesk, seconds: 90), rec(3, .wake, .missed),
                  rec(4, .work, .override), rec(5, .bedtime, .unverified)]
        let s = Adherence.stats(rs, category: nil, year: 2026, month: 12, today: today, calendar: cal)
        XCTAssertEqual(s.successDays, 2)
        XCTAssertEqual(s.missedDays, 1)
        XCTAssertEqual(s.overriddenDays, 1)
        XCTAssertEqual(s.unverifiedDays, 1)
        XCTAssertEqual(s.monthRate!, 0.5, accuracy: 0.0001)
        XCTAssertEqual(s.averageSecondsToComplete, 60)
        let wake = Adherence.stats(rs, category: .wake, year: 2026, month: 12, today: today, calendar: cal)
        XCTAssertEqual(wake.monthRate!, 2.0 / 3.0, accuracy: 0.0001)
    }

    func testBedtimeHasNoTimeToComplete() {
        XCTAssertNil(rec(1, .bedtime, .atDesk).secondsToComplete)
        XCTAssertEqual(rec(1, .wake, .atDesk, seconds: 42).secondsToComplete, 42)
    }

    func testMissedRecordsKeepCategory() {
        let out = Attendance.withMissed([], finished: [("k", "Wake", monday)], category: .wake)
        XCTAssertEqual(out.first?.category, .wake)
        XCTAssertEqual(out.first?.outcome, .missed)
    }

    // MARK: Review regressions (3 Dec 2026)

    func testMacDismissedWakeAndWorkLockNeverShareAKey() {
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let wakeMac = SequenceProfile(kind: .wake, deskLock: true)
        let work = SequenceProfile(kind: .work, deskLock: true)
        XCTAssertNotEqual(Occurrence.makeKey(start: t, intervalSeconds: 5, count: 360, profile: wakeMac),
                          Occurrence.makeKey(start: t, intervalSeconds: 5, count: 360, profile: work))
        XCTAssertEqual(work.keySuffix, "-desk", "v1.1 Desk Lock keys unchanged")
    }

    func testScheduleAddedAfterEarlyDismissalStillRings() {
        let a = WakeSchedule(hour: 7, minute: 0, days: Weekday.everyDay)
        let first = Planner.occurrences(for: [a], settings: Self.thirtyMinutes, now: monday, calendar: cal, days: 1)[0]
        var ledger = Ledger()
        ledger.dismiss(key: first.key, start: first.start, end: first.end, scheduleIDs: [a.id])
        let c = WakeSchedule(hour: 7, minute: 5, days: Weekday.everyDay)
        let merged = Planner.occurrences(for: [a, c], settings: Self.thirtyMinutes, now: monday, calendar: cal, days: 1)[0]
        XCTAssertEqual(Set(merged.scheduleIDs), [a.id, c.id])
        XCTAssertFalse(ledger.isDismissed(merged), "C was never dismissed")
    }

    func testBedtimesBeforeAndAfterMidnightLandOnTheSameEvening() {
        let late = AttendanceRecord(sessionKey: "a", label: "", scheduledStart: date(2026, 12, 7, 23, 50), endedAt: nil, outcome: .atDesk, category: .bedtime)
        let later = AttendanceRecord(sessionKey: "b", label: "", scheduledStart: date(2026, 12, 8, 0, 10), endedAt: nil, outcome: .atDesk, category: .bedtime)
        XCTAssertEqual(Adherence.day(of: late, calendar: cal), Adherence.day(of: later, calendar: cal))
        XCTAssertEqual(Adherence.day(of: later, calendar: cal), DayStamp(year: 2026, month: 12, day: 7))
    }

    func testOneBedtimePerNightEvenWithTwoWakeUps() {
        let a = WakeSchedule(hour: 6, minute: 45, days: Weekday.everyDay, bedtime: ClockTime(hour: 22, minute: 0))
        let b = WakeSchedule(hour: 7, minute: 15, days: Weekday.everyDay, bedtime: ClockTime(hour: 22, minute: 30))
        let beds = SleepPlan.bedtimes(for: [a, b], from: date(2026, 12, 7, 12), to: date(2026, 12, 8, 12), calendar: cal)
        XCTAssertEqual(beds.map(\.bedtime), [date(2026, 12, 7, 22)])
    }

    func testOneOffBedtimeIsMarked() {
        let s = WakeSchedule(hour: 6, minute: 0, days: [], oneOffDay: DayStamp(year: 2026, month: 12, day: 8), bedtime: ClockTime(hour: 22, minute: 0))
        let beds = SleepPlan.bedtimes(for: [s], from: date(2026, 12, 7, 12), to: date(2026, 12, 8, 12), calendar: cal)
        XCTAssertEqual(beds.first?.isOneOff, true)
    }
}
