import XCTest
@testable import WakeLockCore

final class PlannerTests: XCTestCase {
    func cal(_ tz: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: tz)!
        return c
    }

    func date(_ s: String, _ c: Calendar) -> Date {
        let f = DateFormatter()
        f.calendar = c
        f.timeZone = c.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f.date(from: s)!
    }

    func local(_ d: Date, _ c: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = c
        f.timeZone = c.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss EEE"
        return f.string(from: d)
    }

    // Fixed 5 s / 30 min shape so these planner tests don't depend on the shipping defaults.
    let defaults = SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 3)

    func testDefaultsAre5sFor30Min() {
        XCTAssertEqual(defaults.intervalSeconds, 5)
        XCTAssertEqual(defaults.durationMinutes, 30)
        XCTAssertEqual(defaults.alarmCount, 360)
    }

    func testDailyScheduleProducesOneOccurrencePerDay() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c) // Tuesday evening
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 8)
        XCTAssertEqual(occ.count, 7) // today's 06:30 has passed
        XCTAssertEqual(local(occ[0].start, c), "2026-12-02 06:30:00 Wed")
        XCTAssertEqual(occ[0].count, 360)
        XCTAssertEqual(local(occ[0].end, c), "2026-12-02 06:59:55 Wed")
        XCTAssertEqual(occ[0].fireDates[1].timeIntervalSince(occ[0].fireDates[0]), 5)
    }

    func testWeekdayAndWeekendTimes() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-04 07:30:00", c) // Friday after the alarm
        let weekday = WakeSchedule(hour: 6, minute: 0, days: Weekday.weekdays)
        let weekend = WakeSchedule(hour: 8, minute: 30, days: Weekday.weekend)
        let occ = Planner.occurrences(for: [weekday, weekend], settings: defaults, now: now, calendar: c, days: 4)
        XCTAssertEqual(occ.map { local($0.start, c) }, [
            "2026-12-05 08:30:00 Sat",
            "2026-12-06 08:30:00 Sun",
            "2026-12-07 06:00:00 Mon",
        ])
    }

    func testCustomDays() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 00:00:00", c) // Tuesday
        let s = WakeSchedule(hour: 7, minute: 0, days: [.monday, .wednesday, .friday])
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 7)
        XCTAssertEqual(occ.map { local($0.start, c) }, [
            "2026-12-02 07:00:00 Wed", "2026-12-04 07:00:00 Fri", "2026-12-07 07:00:00 Mon",
        ])
    }

    func testOneOff() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 22:00:00", c)
        let day = WakeSchedule.nextOneOffDay(hour: 6, minute: 15, now: now, calendar: c)
        XCTAssertEqual(day, DayStamp(year: 2026, month: 12, day: 2))
        let s = WakeSchedule(hour: 6, minute: 15, days: [], oneOffDay: day)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(local(occ[0].start, c), "2026-12-02 06:15:00 Wed")
        // Once it has finished, it produces nothing.
        let later = date("2026-12-02 07:00:00", c)
        XCTAssertTrue(Planner.occurrences(for: [s], settings: defaults, now: later, calendar: c).isEmpty)
    }

    func testOneOffLaterToday() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 05:00:00", c)
        XCTAssertEqual(WakeSchedule.nextOneOffDay(hour: 6, minute: 0, now: now, calendar: c),
                       DayStamp(year: 2026, month: 12, day: 1))
    }

    func testDisabledScheduleIgnored() {
        let c = cal("Australia/Sydney")
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, isEnabled: false)
        XCTAssertTrue(Planner.occurrences(for: [s], settings: defaults, now: Date(), calendar: c).isEmpty)
    }

    func testInProgressOccurrenceIncluded() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-02 06:40:00", c)
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(local(occ[0].start, c), "2026-12-02 06:30:00 Wed")
    }

    // MARK: Duplicates and overlaps

    func testIdenticalSchedulesMergeIntoOneSequence() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c)
        let a = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 6, minute: 30, days: Weekday.weekdays)
        let occ = Planner.occurrences(for: [a, b], settings: defaults, now: now, calendar: c, days: 1 + 1)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(occ[0].count, 360)
        XCTAssertEqual(Set(occ[0].scheduleIDs), [a.id, b.id])
        XCTAssertEqual(Set(occ[0].fireDates).count, occ[0].fireDates.count, "no duplicate fire dates")
    }

    func testOverlappingWindowsMergeWithoutDuplicates() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c)
        let a = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 6, minute: 45, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [a, b], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(local(occ[0].start, c), "2026-12-02 06:30:00 Wed")
        XCTAssertEqual(local(occ[0].end, c), "2026-12-02 07:14:55 Wed")
        XCTAssertEqual(occ[0].count, 540)
    }

    // MARK: Daylight saving and time zones

    func testSpringForwardKeepsLocalWakeTime() {
        // Sydney DST starts Sunday 4 Oct 2026 at 02:00 → 03:00.
        let c = cal("Australia/Sydney")
        let now = date("2026-10-02 20:00:00", c)
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 5)
        XCTAssertEqual(occ.map { local($0.start, c) }, [
            "2026-10-03 06:30:00 Sat", "2026-10-04 06:30:00 Sun",
            "2026-10-05 06:30:00 Mon", "2026-10-06 06:30:00 Tue",
        ])
        // Across the jump, consecutive mornings are 23 h apart in absolute time.
        XCTAssertEqual(occ[1].start.timeIntervalSince(occ[0].start), 23 * 3600)
    }

    func testFallBackKeepsLocalWakeTime() {
        // Sydney DST ends Sunday 5 Apr 2026 at 03:00 → 02:00.
        let c = cal("Australia/Sydney")
        let now = date("2026-04-03 20:00:00", c)
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 3)
        XCTAssertEqual(occ.map { local($0.start, c) }, [
            "2026-04-04 06:30:00 Sat", "2026-04-05 06:30:00 Sun",
        ])
        XCTAssertEqual(occ[1].start.timeIntervalSince(occ[0].start), 25 * 3600)
    }

    func testSkippedTimeOnSpringForwardNight() {
        // 02:30 does not exist on 4 Oct 2026 in Sydney; it resolves to 03:00, the first valid time.
        let c = cal("Australia/Sydney")
        let now = date("2026-10-03 20:00:00", c)
        let s = WakeSchedule(hour: 2, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(local(occ[0].start, c), "2026-10-04 03:00:00 Sun") // first valid time after the gap
    }

    func testRepeatedTimeOnFallBackNightFiresOnce() {
        // 02:30 happens twice on 5 Apr 2026 in Sydney; only the first is used.
        let c = cal("Australia/Sydney")
        let now = date("2026-04-04 20:00:00", c)
        let s = WakeSchedule(hour: 2, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(occ[0].start, ISO8601DateFormatter().date(from: "2026-04-04T15:30:00Z")) // 02:30 +11:00, the first one
    }

    func testTimeZoneChangeChangesKeys() {
        let syd = cal("Australia/Sydney"), per = cal("Australia/Perth")
        let now = date("2026-12-01 20:00:00", syd)
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let a = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: syd, days: 3)
        let b = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: per, days: 3)
        XCTAssertEqual(local(b[0].start, per), "2026-12-02 06:30:00 Wed")
        XCTAssertTrue(Set(a.map(\.key)).isDisjoint(with: Set(b.map(\.key))))
    }

    func testSettingsChangeChangesKeys() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c)
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let a = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        let b = Planner.occurrences(for: [s], settings: SequenceSettings(intervalSeconds: 10), now: now, calendar: c, days: 2)
        XCTAssertNotEqual(a[0].key, b[0].key)
        XCTAssertEqual(b[0].count, 180)
    }

    func testDescriptions() {
        XCTAssertEqual(Weekday.describe(Weekday.everyDay), "Every day")
        XCTAssertEqual(Weekday.describe(Weekday.weekdays), "Weekdays")
        XCTAssertEqual(Weekday.describe(Weekday.weekend), "Weekends")
        XCTAssertEqual(Weekday.describe([]), "Once")
        XCTAssertEqual(Weekday.describe([.sunday, .monday, .wednesday]), "Mon, Wed, Sun")
    }

    func testAlarmCountClampsToMinimumInterval() {
        XCTAssertEqual(SequenceSettings(intervalSeconds: 1, durationMinutes: 30).alarmCount, 360)
        XCTAssertEqual(SequenceSettings(intervalSeconds: 5, durationMinutes: 60).alarmCount, 360, "capped at maxAlarmsPerSequence")
        XCTAssertEqual(SequenceSettings(intervalSeconds: 60, durationMinutes: 5).alarmCount, 5)
    }

    // MARK: Shipping defaults and the pending-alarm cap

    func testShippingDefaultsAre5sFor30MinTwoMorningsAhead() {
        let s = SequenceSettings()
        XCTAssertEqual(s.intervalSeconds, 5)
        XCTAssertEqual(s.durationMinutes, 30)
        XCTAssertEqual(s.armAhead, 2)
        XCTAssertEqual(s.alarmCount, 360)
        XCTAssertEqual(s.horizonBudget, 720, "two mornings of 360 = the 720 cap")
    }

    func testHorizonBudgetNeverExceedsPendingCap() {
        for interval in SequenceSettings.intervalOptions {
            for duration in SequenceSettings.durationOptions {
                for ahead in SequenceSettings.armAheadOptions {
                    let s = SequenceSettings(intervalSeconds: interval, durationMinutes: duration, armAhead: ahead)
                    XCTAssertLessThanOrEqual(s.horizonBudget, SequenceSettings.maxPendingAlarms)
                    XCTAssertLessThanOrEqual(s.alarmCount, SequenceSettings.maxAlarmsPerSequence)
                }
            }
        }
    }

    func testLegacyDefaultsAreRecognised() {
        XCTAssertEqual(SequenceSettings.legacyDefaults, SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 3))
        XCTAssertNotEqual(SequenceSettings.legacyDefaults, SequenceSettings())
    }
}
