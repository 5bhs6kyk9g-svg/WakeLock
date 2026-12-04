import XCTest
@testable import WakeLockCore

/// Direction 2 sleep editor (D2 · 3a–3d): weekday/weekend selection, dial handles, the wake
/// review, reminders mapping and GLOSSARY copy. Canonical sample: wake 4:00 AM, target 8h 30m,
/// bedtime 7:30 PM, wind down 7:00 PM.
final class D2SleepTests: XCTestCase {
    private let weekdayWake = WakeSchedule(hour: 4, minute: 0, days: Weekday.weekdays,
                                           bedtime: ClockTime(hour: 19, minute: 30), bedtimeMode: .recommended)
    private let weekendWake = WakeSchedule(hour: 6, minute: 0, days: Weekday.weekend,
                                           bedtime: ClockTime(hour: 21, minute: 30), bedtimeMode: .recommended)
    private let wd = WindDownSettings(enabled: true, offsets: [30], atBedtime: true)

    // MARK: Groups

    func testGroupsPickEarliestRepeatingWakeUp() {
        let later = WakeSchedule(hour: 5, minute: 0, days: [.monday])
        let desk = WakeSchedule(hour: 3, minute: 0, days: Weekday.weekdays, endMode: .desk)
        let oneOff = WakeSchedule(hour: 2, minute: 0, days: [], oneOffDay: DayStamp(year: 2026, month: 12, day: 9))
        let all = [later, weekdayWake, weekendWake, desk, oneOff]
        let sel = SleepGroups.selection(all, group: .weekdays)
        XCTAssertEqual(sel?.schedule.id, weekdayWake.id)
        XCTAssertEqual(sel?.others.map(\.id), [later.id])
        XCTAssertEqual(sel?.sharedDays, [])
        XCTAssertEqual(SleepGroups.selection(all, group: .weekend)?.schedule.id, weekendWake.id)
        XCTAssertNil(SleepGroups.selection([desk, oneOff], group: .weekdays))
    }

    func testEveryDayAlarmIsSharedBetweenGroups() {
        let every = WakeSchedule(hour: 6, minute: 30, days: Weekday.everyDay)
        XCTAssertEqual(SleepGroups.selection([every], group: .weekdays)?.sharedDays, Weekday.weekend)
        XCTAssertEqual(SleepGroups.selection([every], group: .weekend)?.sharedDays, Weekday.weekdays)
    }

    func testInitialGroupFollowsTonight() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Australia/Sydney")!
        let sat = cal.date(from: DateComponents(year: 2026, month: 12, day: 12, hour: 6))!   // Saturday
        XCTAssertEqual(SleepGroups.initialGroup([weekdayWake, weekendWake], tonightWake: sat, calendar: cal), .weekend)
        XCTAssertEqual(SleepGroups.initialGroup([weekdayWake], tonightWake: sat, calendar: cal), .weekdays)
        XCTAssertEqual(SleepGroups.initialGroup([weekendWake], tonightWake: nil, calendar: cal), .weekend)
    }

    // MARK: State

    func testStateCanonical() {
        let s = SleepEditorState(schedule: weekdayWake, targetMinutes: 510, windDown: wd)
        XCTAssertEqual(s.bedtime, ClockTime(hour: 19, minute: 30))
        XCTAssertEqual(s.windDownStart, ClockTime(hour: 19, minute: 0))
        XCTAssertEqual(s.opportunityMinutes, 510)
        XCTAssertTrue(s.hasSleepSchedule)
        let c = SleepCopy.centre(s, style: .twelveHour)
        XCTAssertEqual(c.eyebrow, "Sleep opportunity")
        XCTAssertEqual(c.value, "8h 30m")
        XCTAssertEqual(c.detail, "7:30 PM → 4:00 AM")
        XCTAssertEqual(SleepCopy.centre(s, style: .twentyFourHour).detail, "19:30 → 04:00")
    }

    func testStateWithoutSleepScheduleShowsRecommendation() {
        let bare = WakeSchedule(hour: 4, minute: 0, days: Weekday.weekdays)
        let s = SleepEditorState(schedule: bare, targetMinutes: 480, windDown: WindDownSettings())
        XCTAssertFalse(s.hasSleepSchedule)
        XCTAssertEqual(s.bedtime, ClockTime(hour: 20, minute: 0))
        XCTAssertNil(s.windDownStart)
    }

    // MARK: Bedtime handle

    func testBedtimeDragSnapsAndClamps() {
        let wake = ClockTime(hour: 4, minute: 0)
        XCTAssertEqual(SleepBedtimeDrag.bedtime(atMinute: 19 * 60 + 32, wake: wake), ClockTime(hour: 19, minute: 30))
        XCTAssertEqual(SleepBedtimeDrag.bedtime(atMinute: 19 * 60 + 33, wake: wake), ClockTime(hour: 19, minute: 35))
        // 2 AM would leave 2 h: clamps to the latest valid (10 PM, 6 h).
        XCTAssertEqual(SleepBedtimeDrag.bedtime(atMinute: 2 * 60, wake: wake), ClockTime(hour: 22, minute: 0))
        // 4 PM would be 12 h: clamps to the earliest (6 PM, 10 h).
        XCTAssertEqual(SleepBedtimeDrag.bedtime(atMinute: 16 * 60, wake: wake), ClockTime(hour: 18, minute: 0))
    }

    func testBedtimeCommitRecommendedSetsTarget() {
        let s = SleepEditorState(schedule: weekdayWake, targetMinutes: 510, windDown: wd)
        XCTAssertEqual(SleepBedtimeDrag.commit(s, bedtime: ClockTime(hour: 20, minute: 5)),
                       .setTarget(minutes: 480, enableSleepSchedule: false))   // 7h 55m → 8h
        XCTAssertEqual(SleepBedtimeDrag.commit(s, bedtime: ClockTime(hour: 19, minute: 30)), .none)
    }

    func testBedtimeCommitManualSetsBedtime() {
        var manual = weekdayWake
        manual.bedtimeMode = .manual
        let s = SleepEditorState(schedule: manual, targetMinutes: 510, windDown: wd)
        XCTAssertEqual(SleepBedtimeDrag.commit(s, bedtime: ClockTime(hour: 20, minute: 5)), .setManual(ClockTime(hour: 20, minute: 5)))
    }

    func testBedtimeCommitWithoutScheduleEnablesIt() {
        let bare = WakeSchedule(hour: 4, minute: 0, days: Weekday.weekdays)
        let s = SleepEditorState(schedule: bare, targetMinutes: 480, windDown: wd)
        XCTAssertEqual(SleepBedtimeDrag.commit(s, bedtime: ClockTime(hour: 20, minute: 0)),
                       .setTarget(minutes: 480, enableSleepSchedule: true))
    }

    func testBedtimeStepStaysInRange() {
        let s = SleepEditorState(schedule: weekdayWake, targetMinutes: 510, windDown: wd)
        // Recommended: 15-min steps, so the committed target really changes.
        let later = SleepBedtimeDrag.stepped(s, from: ClockTime(hour: 19, minute: 30), later: true)
        XCTAssertEqual(later, ClockTime(hour: 19, minute: 45))
        XCTAssertEqual(SleepBedtimeDrag.commit(s, bedtime: later), .setTarget(minutes: 495, enableSleepSchedule: false))
        XCTAssertEqual(SleepBedtimeDrag.stepped(s, from: ClockTime(hour: 22, minute: 0), later: true), ClockTime(hour: 22, minute: 0))
        var manual = weekdayWake
        manual.bedtimeMode = .manual
        let m = SleepEditorState(schedule: manual, targetMinutes: 510, windDown: wd)
        XCTAssertEqual(SleepBedtimeDrag.stepped(m, from: m.bedtime, later: false), ClockTime(hour: 19, minute: 25))
    }

    // MARK: Wake handle

    func testWakeDragKeepsOpportunityRecommended() {
        let s = SleepEditorState(schedule: weekdayWake, targetMinutes: 510, windDown: wd)
        let desk = WakeSchedule(hour: 4, minute: 10, days: Weekday.weekdays, label: "", endMode: .desk)
        let c = SleepWakeDrag.change(schedule: weekdayWake, state: s, newWake: SleepWakeDrag.wake(atMinute: 4 * 60 + 31),
                                     others: [desk])
        XCTAssertEqual(c.newWake, ClockTime(hour: 4, minute: 30))
        XCTAssertEqual(c.newBedtime, ClockTime(hour: 20, minute: 0))
        XCTAssertEqual(c.newWindDown, ClockTime(hour: 19, minute: 30))
        XCTAssertEqual(c.opportunityMinutes, 510)
        XCTAssertEqual(c.updated?.time, ClockTime(hour: 4, minute: 30))
        XCTAssertEqual(c.updated?.bedtime, ClockTime(hour: 20, minute: 0))
        XCTAssertEqual(c.updated?.bedtimeMode, .recommended)
        XCTAssertEqual(c.conflicts.map(\.title), ["Desk Lock"])
        let ctr = SleepCopy.centreDraggingWake(c, style: .twelveHour)
        XCTAssertEqual(ctr.eyebrow, "Wake · keeps 8h 30m")
        XCTAssertEqual(ctr.value, "4:30")
        XCTAssertEqual(ctr.detail, "Bedtime 8:00 PM")
        // The engine's own normalisation keeps it recommended.
        let n = SleepPlan.normalizedEdit(c.updated!, previous: weekdayWake, targetMinutes: 510)
        XCTAssertEqual(n.bedtimeMode, .recommended)
        XCTAssertEqual(n.bedtime, ClockTime(hour: 20, minute: 0))
    }

    func testWakeDragMovesManualBedtime() {
        var manual = weekdayWake
        manual.bedtime = ClockTime(hour: 20, minute: 0)
        manual.bedtimeMode = .manual
        let s = SleepEditorState(schedule: manual, targetMinutes: 510, windDown: wd)
        let c = SleepWakeDrag.change(schedule: manual, state: s, newWake: ClockTime(hour: 3, minute: 45), others: [])
        XCTAssertEqual(c.updated?.bedtime, ClockTime(hour: 19, minute: 45))
        XCTAssertEqual(c.updated?.bedtimeMode, .manual)
        XCTAssertTrue(c.conflicts.isEmpty)   // earlier wake never conflicts
    }

    func testWakeDragNoChange() {
        let s = SleepEditorState(schedule: weekdayWake, targetMinutes: 510, windDown: wd)
        let c = SleepWakeDrag.change(schedule: weekdayWake, state: s, newWake: ClockTime(hour: 4, minute: 0), others: [])
        XCTAssertNil(c.updated)
        XCTAssertFalse(c.isChange)
    }

    func testWakeDragWithoutSleepScheduleDoesNotAddOne() {
        let bare = WakeSchedule(hour: 4, minute: 0, days: Weekday.weekdays)
        let s = SleepEditorState(schedule: bare, targetMinutes: 480, windDown: wd)
        let c = SleepWakeDrag.change(schedule: bare, state: s, newWake: ClockTime(hour: 5, minute: 0), others: [])
        XCTAssertNil(c.updated?.bedtime)
    }

    func testEditGuard() {
        let now = Date(timeIntervalSince1970: 1_000_000)
        XCTAssertFalse(SleepEditGuard.canEditWake(isRunning: true, nextStart: nil, now: now))
        XCTAssertFalse(SleepEditGuard.canEditWake(isRunning: false, nextStart: now.addingTimeInterval(59), now: now))
        XCTAssertTrue(SleepEditGuard.canEditWake(isRunning: false, nextStart: now.addingTimeInterval(61), now: now))
        XCTAssertTrue(SleepEditGuard.canEditWake(isRunning: false, nextStart: nil, now: now))
    }

    // MARK: Reminders

    func testReminderChoiceMapping() {
        XCTAssertEqual(SleepReminderChoice(WindDownSettings()), SleepReminderChoice(windDownOffset: nil, atBedtime: false))
        XCTAssertEqual(SleepReminderChoice(wd), SleepReminderChoice(windDownOffset: 30, atBedtime: true))
        let on = SleepReminderChoice(windDownOffset: 45, atBedtime: false).applied(to: WindDownSettings())
        XCTAssertEqual(on, WindDownSettings(enabled: true, offsets: [45], atBedtime: false))
        let off = SleepReminderChoice(windDownOffset: nil, atBedtime: false).applied(to: wd)
        XCTAssertFalse(off.enabled)
        XCTAssertEqual(SleepReminderChoice(windDownOffset: 20, atBedtime: true).windDownOffset, 30)   // not an option
        XCTAssertFalse(SleepReminderChoice(windDownOffset: nil, atBedtime: false).needsSleepSchedules)
    }

    // MARK: Copy

    func testNights() {
        XCTAssertEqual(SleepCopy.nights(wakeDays: Weekday.weekend), "Fri and Sat nights")
        XCTAssertEqual(SleepCopy.nights(wakeDays: Weekday.weekdays), "Sun–Thu nights")
        XCTAssertEqual(SleepCopy.nights(wakeDays: Weekday.everyDay), "Every night")
        XCTAssertEqual(SleepCopy.nights(wakeDays: [.tuesday, .thursday, .saturday]), "Mon, Wed, Fri nights")
    }

    func testAlarmSummaryAndMaths() {
        XCTAssertEqual(SleepCopy.alarmSummary(weekdayWake, sequenceMinutes: 15), "Silent · 15 min")
        var esc = weekdayWake
        esc.alarmMode = .escalate
        XCTAssertEqual(SleepCopy.alarmSummary(esc, sequenceMinutes: 30), "Sound after 5 min · 30 min")
        XCTAssertEqual(SleepCopy.recommendedMaths(wake: ClockTime(hour: 4, minute: 0), targetMinutes: 510, style: .twelveHour),
                       "Recommended bedtime = wake − target · 4:00 AM − 8h 30m = 7:30 PM")
        XCTAssertEqual(SleepCopy.targetNote(480), "Inside the 7–9 h most adults need.")
        XCTAssertFalse(SleepCopy.targetNote(360).contains("!"))
    }

    func testCopyNeverSaysSleepWithoutHealth() {
        let s = SleepEditorState(schedule: weekdayWake, targetMinutes: 510, windDown: wd)
        let texts = [SleepCopy.centre(s, style: .twelveHour).eyebrow,
                     SleepCopy.centreDraggingBedtime(bedtime: s.bedtime, wake: s.wake, mode: .manual, style: .twelveHour).detail]
        for t in texts { XCTAssertTrue(t.hasPrefix("Sleep opportunity") || !t.lowercased().contains("sleep ")) }
    }
}
