import XCTest
@testable import WakeLockCore

/// Target sleep duration, recommended bedtime, bedtime modes, tonight's plan, wind-down timing,
/// migration and daylight saving (Shared/Core/SleepTarget.swift).
final class SleepTargetTests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()
    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }
    func t(_ h: Int, _ m: Int) -> ClockTime { ClockTime(hour: h, minute: m) }
    func recommended(_ h: Int, _ m: Int, days: Set<Weekday> = Weekday.everyDay) -> WakeSchedule {
        WakeSchedule(hour: h, minute: m, days: days, bedtime: t(0, 0), bedtimeMode: .recommended)
    }
    // Dec 2026: Mon 7, Fri 11, Sat 12, Sun 13.

    // MARK: Target

    func testTargetDefaultsRangeAndSteps() {
        XCTAssertEqual(SleepTarget().minutes, 480)
        XCTAssertEqual(SleepTarget.options.first, 360)
        XCTAssertEqual(SleepTarget.options.last, 600)
        XCTAssertEqual(SleepTarget.options.count, 17)
        XCTAssertTrue(SleepTarget.options.allSatisfy(SleepTarget.isValid))
        XCTAssertTrue(SleepTarget.isValid(465))
        XCTAssertFalse(SleepTarget.isValid(470), "not on a 15-minute step")
        XCTAssertFalse(SleepTarget.isValid(345))
        XCTAssertFalse(SleepTarget.isValid(615))
        XCTAssertEqual(SleepTarget(minutes: 500).minutes, 495)
        XCTAssertEqual(SleepTarget(minutes: 503).minutes, 510)
        XCTAssertEqual(SleepTarget(minutes: 200).minutes, 360)
        XCTAssertEqual(SleepTarget(minutes: 900).minutes, 600)
    }

    func testHealthyBandIsSevenToNineHours() {
        XCTAssertTrue(SleepTarget(minutes: 420).isHealthy)
        XCTAssertTrue(SleepTarget(minutes: 540).isHealthy)
        XCTAssertTrue(SleepTarget().isHealthy)
        XCTAssertFalse(SleepTarget(minutes: 405).isHealthy)
        XCTAssertFalse(SleepTarget(minutes: 555).isHealthy)
    }

    func testTargetDecodesTolerantly() throws {
        let dec = JSONDecoder()
        XCTAssertEqual(try dec.decode(SleepTarget.self, from: Data(#"{"minutes":450}"#.utf8)).minutes, 450)
        XCTAssertEqual(try dec.decode(SleepTarget.self, from: Data(#"{"minutes":1000}"#.utf8)).minutes, 600)
        XCTAssertEqual(try dec.decode(SleepTarget.self, from: Data(#"{}"#.utf8)).minutes, 480)
        let round = try dec.decode(SleepTarget.self, from: JSONEncoder().encode(SleepTarget(minutes: 435)))
        XCTAssertEqual(round.minutes, 435)
    }

    // MARK: Recommended bedtime

    func testRecommendedBedtimeExamples() {
        XCTAssertEqual(SleepPlan.recommendedBedtime(wake: t(4, 45), targetMinutes: 480), t(20, 45))
        XCTAssertEqual(SleepPlan.recommendedBedtime(wake: t(6, 30), targetMinutes: 465), t(22, 45))
        XCTAssertEqual(SleepPlan.recommendedBedtime(wake: t(0, 30), targetMinutes: 480), t(16, 30))
        XCTAssertEqual(SleepPlan.recommendedBedtime(wake: t(9, 0), targetMinutes: 480), t(1, 0))
        XCTAssertEqual(SleepPlan.recommendedBedtime(wake: t(10, 0), targetMinutes: 600), t(0, 0))
    }

    func testRecommendedBedtimeWrapsToThePreviousEvening() {
        // Wake Tuesday 00:30, 8 h → Monday 16:30.
        let s = recommended(0, 30, days: [.tuesday])
        let beds = SleepPlan.bedtimes(for: [s], from: date(2026, 12, 7, 12), to: date(2026, 12, 8, 12), calendar: cal, targetMinutes: 480)
        XCTAssertEqual(beds.map(\.bedtime), [date(2026, 12, 7, 16, 30)])
        XCTAssertEqual(beds.first?.wake, date(2026, 12, 8, 0, 30))
    }

    func testRecommendedBedtimeAfterMidnightIsTheSameDay() {
        // Wake 09:00, 8 h → 01:00 the same morning.
        let s = recommended(9, 0)
        let beds = SleepPlan.bedtimes(for: [s], from: date(2026, 12, 7, 12), to: date(2026, 12, 8, 12), calendar: cal, targetMinutes: 480)
        XCTAssertEqual(beds.map(\.bedtime), [date(2026, 12, 8, 1)])
    }

    func testRecommendedFollowsTargetAndIgnoresAStaleStoredValue() {
        var s = recommended(4, 45)
        s.bedtime = t(22, 0)     // stale cached value
        XCTAssertEqual(s.effectiveBedtime(targetMinutes: 480), t(20, 45))
        XCTAssertEqual(s.effectiveBedtime(targetMinutes: 420), t(21, 45))
        let beds = SleepPlan.bedtimes(for: [s], from: date(2026, 12, 7, 12), to: date(2026, 12, 8, 12), calendar: cal, targetMinutes: 420)
        XCTAssertEqual(beds.map(\.bedtime), [date(2026, 12, 7, 21, 45)])
    }

    func testManualOverrideKeepsItsClockTime() {
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(21, 0), bedtimeMode: .manual)
        XCTAssertEqual(s.effectiveBedtime(targetMinutes: 480), t(21, 0))
        XCTAssertEqual(s.effectiveBedtime(targetMinutes: 360), t(21, 0))
        XCTAssertEqual(s.effectiveBedtimeMode, .manual)
    }

    func testLegacyBedtimeWithoutModeIsManualAndNoBedtimeIsOff() {
        let legacy = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(23, 0))
        XCTAssertEqual(legacy.effectiveBedtimeMode, .manual)
        XCTAssertEqual(legacy.effectiveBedtime(targetMinutes: 480), t(23, 0))
        let off = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtimeMode: .recommended)
        XCTAssertNil(off.effectiveBedtime(targetMinutes: 480), "no bedtime = sleep schedule off, whatever the mode")
        let work = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, kind: .work, bedtime: t(22, 0), bedtimeMode: .recommended)
        XCTAssertNil(work.effectiveBedtime(targetMinutes: 480), "work sessions have no bedtime")
    }

    func testDifferentWakeTimesPerWeekday() {
        let wd = recommended(4, 45, days: Weekday.weekdays)
        let we = recommended(7, 0, days: Weekday.weekend)
        // Thu noon → Mon noon: Thu 20:45 (Fri), Fri 23:00 (Sat), Sat 23:00 (Sun), Sun 20:45 (Mon).
        let beds = SleepPlan.bedtimes(for: [wd, we], from: date(2026, 12, 10, 12), to: date(2026, 12, 14, 12), calendar: cal, targetMinutes: 480)
        XCTAssertEqual(beds.map(\.bedtime), [date(2026, 12, 10, 20, 45), date(2026, 12, 11, 23), date(2026, 12, 12, 23),
                                             date(2026, 12, 13, 20, 45)])
    }

    func testScheduleEncodesAndDecodesBedtimeMode() throws {
        let s = recommended(4, 45)
        let back = try JSONDecoder().decode(WakeSchedule.self, from: JSONEncoder().encode(s))
        XCTAssertEqual(back.bedtimeMode, .recommended)
        XCTAssertEqual(back, s)
        let json = #"{"id":"6A0E2A43-9E9B-4C8F-9E54-1D1B8E2B6F00","hour":4,"minute":45,"days":[2],"isEnabled":true,"bedtime":{"hour":20,"minute":0},"bedtimeMode":"someFutureMode"}"#
        let future = try JSONDecoder().decode(WakeSchedule.self, from: Data(json.utf8))
        XCTAssertNil(future.bedtimeMode, "unknown mode decodes as nil (manual), not a failure")
        XCTAssertEqual(future.effectiveBedtime(targetMinutes: 480), t(20, 0))
    }

    // MARK: Dragging the bedtime handle

    func testDraggedBedtimeDerivesTheTarget() {
        let d = SleepPlan.drag(bedtime: t(22, 10), wake: t(6, 0))
        XCTAssertEqual(d.derivedMinutes, 470)
        XCTAssertTrue(d.isValid)
        XCTAssertTrue(d.isHealthy)
        XCTAssertEqual(d.snappedTargetMinutes, 465)
        XCTAssertEqual(SleepPlan.derivedTargetMinutes(bedtime: t(20, 45), wake: t(4, 45)), 480)
        XCTAssertEqual(SleepPlan.derivedTargetMinutes(bedtime: t(16, 30), wake: t(0, 30)), 480, "wraps midnight")
    }

    func testDraggedBedtimeOutsideSixToTenHoursIsRejected() {
        XCTAssertEqual(SleepPlan.drag(bedtime: t(1, 0), wake: t(6, 0)).validity, .tooShort)
        XCTAssertEqual(SleepPlan.drag(bedtime: t(19, 0), wake: t(6, 0)).validity, .tooLong)
        XCTAssertEqual(SleepPlan.drag(bedtime: t(0, 0), wake: t(6, 0)).validity, .valid, "exactly 6 h")
        XCTAssertEqual(SleepPlan.drag(bedtime: t(20, 0), wake: t(6, 0)).validity, .valid, "exactly 10 h")
        XCTAssertFalse(SleepPlan.drag(bedtime: t(20, 0), wake: t(6, 0)).isHealthy)
        let s = recommended(6, 0)
        XCTAssertNil(s.withManualBedtime(t(1, 0)))
        let m = try! XCTUnwrap(s.withManualBedtime(t(22, 10)))
        XCTAssertEqual(m.bedtimeMode, .manual)
        XCTAssertEqual(m.effectiveBedtime(targetMinutes: 480), t(22, 10))
        let reset = m.withRecommendedBedtime(targetMinutes: 480)
        XCTAssertEqual(reset.bedtimeMode, .recommended)
        XCTAssertEqual(reset.bedtime, t(22, 0))
    }

    // MARK: Editing (engine hook)

    func testEditKeepsRecommendedAndMovesBedtimeWithTheWakeTime() {
        let before = recommended(4, 45).withRecommendedBedtime(targetMinutes: 480)    // 20:45
        var edited = before
        edited.hour = 5; edited.minute = 30                                          // bedtime left at 20:45
        let saved = SleepPlan.normalizedEdit(edited, previous: before, targetMinutes: 480)
        XCTAssertEqual(saved.bedtimeMode, .recommended)
        XCTAssertEqual(saved.bedtime, t(21, 30))
    }

    func testEditingTheBedtimeBecomesAManualOverride() {
        let before = recommended(4, 45).withRecommendedBedtime(targetMinutes: 480)
        var edited = before
        edited.bedtime = t(21, 10)
        let saved = SleepPlan.normalizedEdit(edited, previous: before, targetMinutes: 480)
        XCTAssertEqual(saved.bedtimeMode, .manual)
        XCTAssertEqual(saved.bedtime, t(21, 10))
        // A later wake change keeps the manual bedtime.
        var again = saved
        again.hour = 6
        XCTAssertEqual(SleepPlan.normalizedEdit(again, previous: saved, targetMinutes: 480).bedtime, t(21, 10))
    }

    func testSwitchingBedtimeOnWithTheEditorDefaultIsRecommended() {
        // The current editor opens a new bedtime at stored wake − 8 h; with a 7 h 30 target the
        // untouched default still means "recommended".
        let before = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        var edited = before
        edited.bedtime = t(22, 30)
        let saved = SleepPlan.normalizedEdit(edited, previous: before, targetMinutes: 450)
        XCTAssertEqual(saved.bedtimeMode, .recommended)
        XCTAssertEqual(saved.bedtime, t(23, 0))
        // New schedule at the recommended time → recommended; any other time → manual.
        let new = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay, bedtime: t(20, 45))
        XCTAssertEqual(SleepPlan.normalizedEdit(new, previous: nil, targetMinutes: 480).bedtimeMode, .recommended)
        let other = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay, bedtime: t(21, 0))
        XCTAssertEqual(SleepPlan.normalizedEdit(other, previous: nil, targetMinutes: 480).bedtimeMode, .manual)
    }

    func testEditOfALegacyDefaultBedtimeBecomesRecommended() {
        // Owner decision (3 Dec 2026): a legacy bedtime exactly wake − 8 h is the old editor's
        // untouched default, so it is treated as recommended.
        let legacy = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(22, 0))
        var edited = legacy
        edited.label = "Gym"
        let saved = SleepPlan.normalizedEdit(edited, previous: legacy, targetMinutes: 450)
        XCTAssertEqual(saved.bedtimeMode, .recommended)
        XCTAssertEqual(saved.bedtime, t(22, 30), "follows wake − target (7 h 30)")
    }

    func testEditOfAnyOtherLegacyBedtimeStaysManual() {
        let legacy = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(22, 15))
        var edited = legacy
        edited.label = "Gym"
        let saved = SleepPlan.normalizedEdit(edited, previous: legacy, targetMinutes: 480)
        XCTAssertEqual(saved.bedtimeMode, .manual)
        XCTAssertEqual(saved.bedtime, t(22, 15))
        XCTAssertTrue(SleepPlan.isLegacyDefault(bedtime: t(20, 45), wake: t(4, 45)))
        XCTAssertTrue(SleepPlan.isLegacyDefault(bedtime: t(16, 30), wake: t(0, 30)), "wraps midnight")
        XCTAssertFalse(SleepPlan.isLegacyDefault(bedtime: t(22, 15), wake: t(6, 0)))
    }

    func testEditOfWorkSessionOrBedtimeOffIsUnchanged() {
        let work = WakeSchedule(hour: 8, minute: 0, days: Weekday.weekdays, kind: .work)
        XCTAssertEqual(SleepPlan.normalizedEdit(work, previous: nil, targetMinutes: 480), work)
        var off = recommended(6, 0)
        off.bedtime = nil
        XCTAssertEqual(SleepPlan.normalizedEdit(off, previous: recommended(6, 0), targetMinutes: 480), off)
    }

    func testTargetChangeSyncsOnlyRecommendedSchedules() {
        let rec = recommended(4, 45)
        let manual = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(21, 0), bedtimeMode: .manual)
        let none = WakeSchedule(hour: 7, minute: 0, days: Weekday.everyDay)
        let out = SleepPlan.syncingRecommended([rec, manual, none], targetMinutes: 435)
        XCTAssertEqual(out[0].bedtime, t(21, 30))
        XCTAssertEqual(out[1], manual)
        XCTAssertEqual(out[2], none)
    }

    // MARK: Migration

    func testMigrationKeepsManualBedtimesAndAddsRecommendedOnlyWhenSleepIsOn() {
        let withBed = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(22, 15))
        let legacyDefault = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(22, 0))
        let noBed = WakeSchedule(hour: 4, minute: 45, days: Weekday.weekdays)
        let work = WakeSchedule(hour: 9, minute: 0, days: Weekday.weekdays, kind: .work)
        let already = WakeSchedule(hour: 5, minute: 0, days: Weekday.everyDay, bedtimeMode: .recommended)

        let off = SleepPlan.migratedBedtimeModes([withBed, noBed, work, already, legacyDefault], sleepFeatureEnabled: false,
                                                 targetMinutes: 450)
        XCTAssertEqual(off[0].bedtimeMode, .manual)
        XCTAssertEqual(off[0].bedtime, t(22, 15), "a bedtime the user chose stays their manual bedtime")
        XCTAssertNil(off[1].bedtime, "never enabled the sleep feature: no bedtime, so no new notifications")
        XCTAssertNil(off[1].bedtimeMode)
        XCTAssertEqual(off[2], work)
        XCTAssertEqual(off[3], already)
        XCTAssertEqual(off[4].bedtimeMode, .recommended, "exactly wake − 8 h = the old default → recommended (owner)")
        XCTAssertEqual(off[4].bedtime, t(22, 30), "and it now follows wake − target")

        let on = SleepPlan.migratedBedtimeModes([withBed, noBed, work], sleepFeatureEnabled: true, targetMinutes: 480)
        XCTAssertEqual(on[0].bedtimeMode, .manual)
        XCTAssertEqual(on[1].bedtimeMode, .recommended)
        XCTAssertEqual(on[1].bedtime, t(20, 45))
        XCTAssertNil(on[2].bedtime, "work sessions never get a bedtime")
        // Idempotent.
        XCTAssertEqual(SleepPlan.migratedBedtimeModes(on, sleepFeatureEnabled: true, targetMinutes: 480), on)
    }

    // MARK: Wind-down reminders

    func testWindDownOffsetOptionsAndTimes() {
        XCTAssertEqual(WindDownSettings.bedtimeOffsetOptions, [15, 30, 45, 60])
        XCTAssertEqual(WindDownSettings.defaultBedtimeOffset, 30)
        let bed = date(2026, 12, 7, 20, 45)
        XCTAssertEqual(WindDownSettings.bedtimeOffsetOptions.map { SleepPlan.windDownTime(bedtime: bed, offsetMinutes: $0) },
                       [date(2026, 12, 7, 20, 30), date(2026, 12, 7, 20, 15), date(2026, 12, 7, 20), date(2026, 12, 7, 19, 45)])
        XCTAssertEqual(WindDownSettings(enabled: true, offsets: [30, 10]).windDownOffset, 30)
        XCTAssertEqual(WindDownSettings(enabled: true, offsets: []).windDownOffset, 30)
    }

    func testRemindersFollowTheRecommendedBedtimeAndMoveWithTargetAndWake() {
        let settings = WindDownSettings(enabled: true, offsets: [30], atBedtime: true)
        let now = date(2026, 12, 7, 12)
        var s = recommended(4, 45)
        func times(_ target: Int) -> [Date] {
            WindDown.reminders(for: [s], settings: settings, now: now, calendar: cal, days: 1, targetMinutes: target).map(\.date)
        }
        XCTAssertEqual(Array(times(480).prefix(2)), [date(2026, 12, 7, 20, 15), date(2026, 12, 7, 20, 45)])
        XCTAssertEqual(Array(times(420).prefix(2)), [date(2026, 12, 7, 21, 15), date(2026, 12, 7, 21, 45)], "target change")
        s.hour = 5; s.minute = 45
        XCTAssertEqual(Array(times(480).prefix(2)), [date(2026, 12, 7, 21, 15), date(2026, 12, 7, 21, 45)], "wake change")
    }

    func testNoRemindersForWakeUpsWithoutABedtime() {
        let s = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay)
        XCTAssertTrue(WindDown.reminders(for: [s], settings: WindDownSettings(enabled: true), now: date(2026, 12, 7, 12),
                                         calendar: cal, targetMinutes: 480).isEmpty)
    }

    // MARK: Adherence uses the effective bedtime

    func testBedtimeAdherenceUsesTheEffectiveBedtime() {
        var s = recommended(4, 45)
        s.bedtime = t(22, 0)     // stale stored value; effective is 20:45
        let b = try! XCTUnwrap(SleepPlan.bedtimes(for: [s], from: date(2026, 12, 7, 12), to: date(2026, 12, 8, 12),
                                                  calendar: cal, targetMinutes: 480).first)
        XCTAssertEqual(b.bedtime, date(2026, 12, 7, 20, 45))
        // Check-in at 21:30 is late for 20:45 (grace 15 min), though it would be on time for 22:00.
        let late = BedtimeVerifier.outcome(bedtime: b.bedtime, checkIn: date(2026, 12, 7, 21, 30), healthSleepStart: nil,
                                           now: date(2026, 12, 8, 6))
        XCTAssertEqual(late?.0, .missed)
        let onTime = BedtimeVerifier.outcome(bedtime: b.bedtime, checkIn: date(2026, 12, 7, 20, 50), healthSleepStart: nil,
                                             now: date(2026, 12, 8, 6))
        XCTAssertEqual(onTime?.0, .atDesk)
        // v1.2 Home (no check-in): Apple Health decides.
        XCTAssertEqual(BedtimeVerifier.outcome(bedtime: b.bedtime, healthSleepStart: date(2026, 12, 7, 20, 55),
                                               now: date(2026, 12, 8, 6))?.0, .atDesk)
        XCTAssertEqual(BedtimeVerifier.outcome(bedtime: b.bedtime, healthSleepStart: date(2026, 12, 7, 21, 30),
                                               now: date(2026, 12, 8, 6))?.0, .missed)
        // The blocking window uses it too.
        XCTAssertNotNil(SleepPlan.activeWindow(for: [s], now: date(2026, 12, 7, 21), calendar: cal, targetMinutes: 480))
        XCTAssertNil(SleepPlan.activeWindow(for: [s], now: date(2026, 12, 7, 20, 30), calendar: cal, targetMinutes: 480))
    }

    // MARK: Tonight

    func testTonightUsesTheEarliestWakeUpAndIgnoresWorkSessions() {
        let six = recommended(6, 0)
        let five = WakeSchedule(hour: 5, minute: 0, days: Weekday.everyDay)          // no sleep schedule
        let work = WakeSchedule(hour: 4, minute: 0, days: Weekday.everyDay, kind: .work)
        let off = WakeSchedule(hour: 3, minute: 0, days: Weekday.everyDay, isEnabled: false, bedtime: t(19, 0))
        let n = try! XCTUnwrap(SleepPlan.nextNight(for: [six, five, work, off], now: date(2026, 12, 7, 12), calendar: cal, targetMinutes: 480))
        XCTAssertEqual(n.scheduleID, five.id)
        XCTAssertEqual(n.wake, date(2026, 12, 8, 5))
        XCTAssertEqual(n.bedtime, date(2026, 12, 7, 21))
        XCTAssertFalse(n.hasSleepSchedule, "the earliest wake-up has no bedtime: this is only the recommendation")
        XCTAssertEqual(n.mode, .recommended)
        XCTAssertEqual(n.plannedSleepMinutes, 480)
    }

    func testTonightUsesAManualOverride() {
        let s = WakeSchedule(hour: 6, minute: 0, days: Weekday.everyDay, bedtime: t(22, 30), bedtimeMode: .manual)
        let n = try! XCTUnwrap(SleepPlan.nextNight(for: [s], now: date(2026, 12, 7, 12), calendar: cal, targetMinutes: 480))
        XCTAssertEqual(n.bedtime, date(2026, 12, 7, 22, 30))
        XCTAssertEqual(n.mode, .manual)
        XCTAssertTrue(n.hasSleepSchedule)
        XCTAssertEqual(n.plannedSleepMinutes, 450)
    }

    func testTonightFollowsEachWeekdaysWakeTime() {
        let wd = recommended(4, 45, days: Weekday.weekdays)
        let we = recommended(7, 0, days: Weekday.weekend)
        let fri = SleepPlan.nextNight(for: [wd, we], now: date(2026, 12, 11, 12), calendar: cal, targetMinutes: 480)
        XCTAssertEqual(fri?.bedtime, date(2026, 12, 11, 23))
        XCTAssertEqual(fri?.wake, date(2026, 12, 12, 7))
        let sun = SleepPlan.nextNight(for: [wd, we], now: date(2026, 12, 13, 12), calendar: cal, targetMinutes: 480)
        XCTAssertEqual(sun?.bedtime, date(2026, 12, 13, 20, 45))
        XCTAssertEqual(sun?.wake, date(2026, 12, 14, 4, 45))
    }

    func testNoWakeUpTomorrowMeansNoBedtimeTonight() {
        let wd = recommended(4, 45, days: Weekday.weekdays)
        XCTAssertNil(SleepPlan.nextNight(for: [wd], now: date(2026, 12, 11, 12), calendar: cal, targetMinutes: 480), "Friday: no Saturday alarm")
        XCTAssertNil(SleepPlan.nextNight(for: [], now: date(2026, 12, 11, 12), calendar: cal, targetMinutes: 480))
        let work = WakeSchedule(hour: 8, minute: 0, days: Weekday.everyDay, kind: .work)
        XCTAssertNil(SleepPlan.nextNight(for: [work], now: date(2026, 12, 11, 12), calendar: cal, targetMinutes: 480))
    }

    func testTonightOneOff() {
        let s = WakeSchedule(hour: 6, minute: 0, days: [], oneOffDay: DayStamp(year: 2026, month: 12, day: 8))
        XCTAssertEqual(SleepPlan.nextNight(for: [s], now: date(2026, 12, 7, 12), calendar: cal, targetMinutes: 480)?.bedtime,
                       date(2026, 12, 7, 22))
        XCTAssertNil(SleepPlan.nextNight(for: [s], now: date(2026, 12, 8, 7), calendar: cal, targetMinutes: 480))
    }

    func testTonightPhasesAndBedtimeAlreadyPassed() {
        let s = recommended(4, 45, days: Weekday.weekdays)
        let n = try! XCTUnwrap(SleepPlan.nextNight(for: [s], now: date(2026, 12, 13, 12), calendar: cal, targetMinutes: 480))
        XCTAssertEqual(n.bedtime, date(2026, 12, 13, 20, 45))
        XCTAssertEqual(n.phase(now: date(2026, 12, 13, 20)), .beforeWindDown)
        XCTAssertEqual(n.phase(now: date(2026, 12, 13, 20, 15)), .windingDown)
        XCTAssertEqual(n.phase(now: date(2026, 12, 13, 19, 50), windDownOffsetMinutes: 60), .windingDown)
        XCTAssertEqual(n.phase(now: date(2026, 12, 13, 20, 45)), .bedtimePassed)
        XCTAssertEqual(n.windDownStart(offsetMinutes: 45), date(2026, 12, 13, 20))
        // After midnight, before the alarm: the plan is still tonight's, bedtime passed.
        let late = try! XCTUnwrap(SleepPlan.nextNight(for: [s], now: date(2026, 12, 14, 1), calendar: cal, targetMinutes: 480))
        XCTAssertEqual(late.bedtime, date(2026, 12, 13, 20, 45))
        XCTAssertEqual(late.phase(now: date(2026, 12, 14, 1)), .bedtimePassed)
        // After the alarm: the next night.
        let after = SleepPlan.nextNight(for: [s], now: date(2026, 12, 14, 5), calendar: cal, targetMinutes: 480)
        XCTAssertEqual(after?.bedtime, date(2026, 12, 14, 20, 45))
    }

    // MARK: Daylight saving (Australia/Sydney)

    func testSpringForwardNightKeepsTheClockBedtimeAndIsAnHourShorter() {
        // DST starts Sun 4 Oct 2026, 02:00 → 03:00. Wake 06:30, 8 h → Sat 22:30, real night 7 h.
        let s = recommended(6, 30, days: [.sunday])
        let n = try! XCTUnwrap(SleepPlan.nextNight(for: [s], now: date(2026, 10, 3, 12), calendar: cal, targetMinutes: 480))
        XCTAssertEqual(n.bedtimeClock, t(22, 30))
        XCTAssertEqual(n.bedtime, date(2026, 10, 3, 22, 30))
        XCTAssertEqual(n.wake, date(2026, 10, 4, 6, 30))
        XCTAssertEqual(n.plannedSleepMinutes, 420)
        let r = WindDown.reminders(for: [s], settings: WindDownSettings(enabled: true, offsets: [30], atBedtime: true),
                                   now: date(2026, 10, 3, 12), calendar: cal, days: 1, targetMinutes: 480)
        XCTAssertEqual(Array(r.prefix(2)).map(\.date), [date(2026, 10, 3, 22), date(2026, 10, 3, 22, 30)])
    }

    func testFallBackNightIsAnHourLonger() {
        // DST ends Sun 5 Apr 2026, 03:00 → 02:00. Wake 06:00, 8 h → Sat 22:00, real night 9 h.
        let s = recommended(6, 0, days: [.sunday])
        let n = try! XCTUnwrap(SleepPlan.nextNight(for: [s], now: date(2026, 4, 4, 12), calendar: cal, targetMinutes: 480))
        XCTAssertEqual(n.bedtime, date(2026, 4, 4, 22))
        XCTAssertEqual(n.plannedSleepMinutes, 540)
    }

    func testRecommendedBedtimeInsideTheSpringForwardGapResolvesToThreeAM() {
        // Wake 10:30, 8 h → 02:30, which doesn't exist on 4 Oct 2026; resolves like alarms (03:00).
        let s = recommended(10, 30, days: [.sunday])
        let beds = SleepPlan.bedtimes(for: [s], from: date(2026, 10, 3, 12), to: date(2026, 10, 4, 12), calendar: cal, targetMinutes: 480)
        XCTAssertEqual(beds.map(\.bedtime), [date(2026, 10, 4, 3)])
        XCTAssertEqual(SleepPlan.nextNight(for: [s], now: date(2026, 10, 3, 12), calendar: cal, targetMinutes: 480)?.bedtime,
                       date(2026, 10, 4, 3))
    }
}
