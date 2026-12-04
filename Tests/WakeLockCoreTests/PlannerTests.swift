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
        XCTAssertEqual(b[0].count, 90, "15 min default at 10 s")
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
        XCTAssertEqual(SequenceSettings(intervalSeconds: 5, durationMinutes: 60).alarmCount, 720, "60 min at 5 s = the per-sequence cap")
        XCTAssertEqual(SequenceSettings(intervalSeconds: 5, durationMinutes: 90).alarmCount, 675, "90 min widens to 8 s instead of exceeding the cap")
        XCTAssertEqual(SequenceSettings(intervalSeconds: 60, durationMinutes: 5).alarmCount, 5)
    }

    // MARK: Shipping defaults and the pending-alarm cap

    func testShippingDefaultsAre5sFor15MinTwoMorningsAhead() {
        let s = SequenceSettings()
        XCTAssertEqual(s.intervalSeconds, 5)
        XCTAssertEqual(s.durationMinutes, 15)
        XCTAssertEqual(s.armAhead, 2)
        XCTAssertEqual(s.alarmCount, 180)
        XCTAssertEqual(s.horizonBudget, 360, "default: two 15-minute mornings = 360 pending")
        XCTAssertEqual(SequenceSettings(durationMinutes: 30).horizonBudget, 720, "30 min optional: 720 pending")
        XCTAssertTrue(SequenceSettings.durationOptions.contains(30))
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

    // MARK: RC reliability audit: schedules

    func testSequenceCrossingMidnightStaysPlannedAfterMidnight() {
        // 23:50 for 30 min runs until 00:19:55. At 00:05 it is still running and must stay
        // planned (so it can be topped up and I'M UP/health still see it).
        let c = cal("Australia/Sydney")
        let now = date("2026-12-02 00:05:00", c)
        let s = WakeSchedule(hour: 23, minute: 50, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.map { local($0.start, c) }, [
            "2026-12-01 23:50:00 Tue", "2026-12-02 23:50:00 Wed", "2026-12-03 23:50:00 Thu",
        ])
        XCTAssertEqual(local(occ[0].end, c), "2026-12-02 00:19:55 Wed")
        XCTAssertEqual(occ[0].count, 360)
    }

    func testFinishedSequenceFromYesterdayIsNotPlanned() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-02 00:25:00", c) // yesterday's 23:50 ended at 00:19:55
        let s = WakeSchedule(hour: 23, minute: 50, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 1)
        XCTAssertEqual(occ.map { local($0.start, c) }, ["2026-12-02 23:50:00 Wed"])
    }

    func testWeekdaysOnlySkipsTheWeekend() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-04 07:30:00", c) // Friday, after the alarm
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.weekdays)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 4)
        XCTAssertEqual(occ.map { local($0.start, c) }, ["2026-12-07 06:00:00 Mon"])
    }

    func testWeekendOnlySkipsWeekdays() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-07 07:30:00", c) // Monday
        let s = WakeSchedule(hour: 9, minute: 0, days: Weekday.weekend)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 8)
        XCTAssertEqual(occ.map { local($0.start, c) }, ["2026-12-12 09:00:00 Sat", "2026-12-13 09:00:00 Sun"])
    }

    func testOneOffNeverRepeats() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 22:00:00", c)
        let s = WakeSchedule(hour: 6, minute: 15, days: [], oneOffDay: DayStamp(year: 2026, month: 12, day: 2))
        XCTAssertEqual(Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 14).count, 1)
    }

    func testOneOffAtExactlyNowMovesToTomorrow() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 06:00:00", c)
        XCTAssertEqual(WakeSchedule.nextOneOffDay(hour: 6, minute: 0, now: now, calendar: c),
                       DayStamp(year: 2026, month: 12, day: 2))
        let after = date("2026-12-01 07:00:00", c)
        XCTAssertEqual(WakeSchedule.nextOneOffDay(hour: 6, minute: 0, now: after, calendar: c),
                       DayStamp(year: 2026, month: 12, day: 2))
    }

    func testOneOffAcrossMonthAndYearEnd() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-31 23:00:00", c)
        XCTAssertEqual(WakeSchedule.nextOneOffDay(hour: 6, minute: 0, now: now, calendar: c),
                       DayStamp(year: 2027, month: 1, day: 1))
    }

    // MARK: RC reliability audit: overlapping schedules

    func testBackToBackSchedulesMergeIntoOneLongMorning() {
        // 06:30 ends 06:59:55; 07:00 starts exactly one interval later, so it is merged.
        // Documented behaviour: one I'M UP ends both. A merged morning can exceed the
        // 360-per-sequence cap (720 here), which uses the whole 720 budget.
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c)
        let a = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 7, minute: 0, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [a, b], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(local(occ[0].end, c), "2026-12-02 07:29:55 Wed")
        XCTAssertEqual(occ[0].count, 720)
        XCTAssertEqual(Set(occ[0].scheduleIDs), [a.id, b.id])
    }

    func testScheduleStartingMoreThanOneIntervalLaterStaysSeparate() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c)
        let a = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 7, minute: 1, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [a, b], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.map { local($0.start, c) }, ["2026-12-02 06:30:00 Wed", "2026-12-02 07:01:00 Wed"])
        XCTAssertTrue(Set(occ[0].fireDates).isDisjoint(with: Set(occ[1].fireDates)))
    }

    func testOverlapOnlyOnSharedDays() {
        // Daily 06:30 + Mon/Wed 06:40: merged on Wednesday only.
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c) // Tuesday
        let a = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let b = WakeSchedule(hour: 6, minute: 40, days: [.monday, .wednesday])
        let occ = Planner.occurrences(for: [a, b], settings: defaults, now: now, calendar: c, days: 3)
        XCTAssertEqual(occ.map(\.count), [480, 360]) // Wed 06:30–07:09:55, Thu 06:30–06:59:55
        XCTAssertEqual(occ[0].scheduleIDs.count, 2)
        XCTAssertEqual(occ[1].scheduleIDs, [a.id])
    }

    // MARK: RC reliability audit: editing

    func testEditingTheTimeGivesNewKeysAndDates() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c)
        var s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let before = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        s.minute = 45
        let after = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(local(after[0].start, c), "2026-12-02 06:45:00 Wed")
        XCTAssertNotEqual(before[0].key, after[0].key)
        XCTAssertEqual(after[0].start.timeIntervalSince(before[0].start), 15 * 60)
    }

    func testEditingOnlyTheLabelKeepsKeys() {
        let c = cal("Australia/Sydney")
        let now = date("2026-12-01 20:00:00", c)
        var s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let before = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 3).map(\.key)
        s.label = "Gym"
        XCTAssertEqual(Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 3).map(\.key), before,
                       "a label-only edit must not re-arm anything")
    }

    // MARK: RC reliability audit: DST (US rules) and time zones

    func testUSSpringForwardWakeTimeInsideTheGap() {
        // New York: 8 Mar 2026, 02:00 EST → 03:00 EDT. 02:30 doesn't exist; resolves to 03:00.
        let c = cal("America/New_York")
        let now = date("2026-03-07 20:00:00", c)
        let s = WakeSchedule(hour: 2, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(local(occ[0].start, c), "2026-03-08 03:00:00 Sun")
        XCTAssertEqual(occ[0].count, 360)
    }

    func testUSFallBackRepeatedHourRingsOnce() {
        // New York: 1 Nov 2026, 02:00 EDT → 01:00 EST. 01:30 happens twice; only the first (EDT).
        let c = cal("America/New_York")
        let now = date("2026-10-31 20:00:00", c)
        let s = WakeSchedule(hour: 1, minute: 30, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(occ[0].start, ISO8601DateFormatter().date(from: "2026-11-01T05:30:00Z"))
    }

    func testSequenceSpanningSpringForwardKeepsAbsoluteSpacing() {
        // 01:45 EST for 30 real minutes ends at 03:14:55 EDT: spacing stays 5 s across the jump.
        let c = cal("America/New_York")
        let now = date("2026-03-07 20:00:00", c)
        let s = WakeSchedule(hour: 1, minute: 45, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(occ[0].count, 360)
        XCTAssertEqual(local(occ[0].end, c), "2026-03-08 03:14:55 Sun")
        let gaps = Set(zip(occ[0].fireDates, occ[0].fireDates.dropFirst()).map { $1.timeIntervalSince($0) })
        XCTAssertEqual(gaps, [5])
    }

    func testSequenceSpanningFallBackLastsThirtyRealMinutes() {
        // 01:45 EDT + 30 real minutes = 01:14:55 EST (the clock went back an hour).
        let c = cal("America/New_York")
        let now = date("2026-10-31 20:00:00", c)
        let s = WakeSchedule(hour: 1, minute: 45, days: Weekday.everyDay)
        let occ = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: c, days: 2)
        XCTAssertEqual(occ.count, 1)
        XCTAssertEqual(occ[0].count, 360)
        XCTAssertEqual(occ[0].end.timeIntervalSince(occ[0].start), 1795)
        XCTAssertEqual(local(occ[0].end, c), "2026-11-01 01:14:55 Sun")
    }

    func testTravelToAnotherZoneKeepsLocalWakeTime() {
        // Sydney (UTC+11) → Tokyo (UTC+9): 06:30 local is 2 h later in absolute time.
        let syd = cal("Australia/Sydney"), tyo = cal("Asia/Tokyo")
        let now = date("2026-12-01 20:00:00", syd)
        let s = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        let a = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: syd, days: 2)
        let b = Planner.occurrences(for: [s], settings: defaults, now: now, calendar: tyo, days: 2)
        XCTAssertEqual(local(b[0].start, tyo), "2026-12-02 06:30:00 Wed")
        XCTAssertEqual(b[0].start.timeIntervalSince(a[0].start), 7200)
        XCTAssertNotEqual(a[0].key, b[0].key)
    }

    // MARK: RC reliability audit: settings, budget and persistence

    func testAlarmCountForEveryDurationOptionAt5s() {
        let counts = SequenceSettings.durationOptions.map { SequenceSettings(intervalSeconds: 5, durationMinutes: $0).alarmCount }
        XCTAssertEqual(counts, [60, 120, 180, 240, 360, 540, 720, 675])
    }

    func testOneMorningAheadBudgetIsOneSequence() {
        XCTAssertEqual(SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 1).horizonBudget, 360)
        XCTAssertEqual(SequenceSettings(intervalSeconds: 10, durationMinutes: 30, armAhead: 2).horizonBudget, 360)
    }

    func testScheduleAndSettingsRoundTripThroughJSON() throws {
        let schedules = [
            WakeSchedule(hour: 6, minute: 30, days: Weekday.weekdays, label: "Work"),
            WakeSchedule(hour: 9, minute: 5, days: [], oneOffDay: DayStamp(year: 2027, month: 1, day: 2), isEnabled: false),
        ]
        let decoded = try JSONDecoder().decode([WakeSchedule].self, from: JSONEncoder().encode(schedules))
        XCTAssertEqual(decoded, schedules)
        XCTAssertTrue(decoded[1].isOneOff)
        let settings = SequenceSettings(intervalSeconds: 10, durationMinutes: 20, armAhead: 1)
        XCTAssertEqual(try JSONDecoder().decode(SequenceSettings.self, from: JSONEncoder().encode(settings)), settings)
    }
}
