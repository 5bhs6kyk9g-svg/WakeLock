import XCTest
@testable import WakeLockCore

/// Direction 2 Today screen (Figma page 06, frames 1a–1i, 1d-b): the screen model the dial-first
/// Today draws. Canonical sample day Tue 8 Dec 2026 (GLOSSARY).
final class D2TodayTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    private func at(_ h: Int, _ m: Int, day: Int = 8) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }

    private var night: NightWindow { NightWindow(windDownStart: at(19, 0), bedtime: at(19, 30), wake: at(4, 0, day: 9)) }

    /// v1.2-shaped day: wake, Desk Lock, Evening review, plus focus/creator blocks that only
    /// exist behind flags.
    private func items(status: DialItemStatus = .kept) -> [TodayItem] {
        [
            TodayItem(id: "wake", title: "Wake", kind: .wake, start: at(4, 0), end: at(4, 15), status: status),
            TodayItem(id: "desk", title: "Desk Lock", kind: .desk, start: at(4, 10), end: at(4, 15), status: status,
                      detail: "Studio · confirm on your Mac"),
            TodayItem(id: "deep", title: "Deep Work", kind: .focus, start: at(4, 10), end: at(6, 0), strictness: .committed, status: status),
            TodayItem(id: "creator", title: "Creator window", kind: .creator, start: at(6, 0), end: at(6, 15), status: status),
            TodayItem(id: "work", title: "Work", kind: .focus, start: at(9, 0), end: at(13, 0), strictness: .committed, status: status),
            TodayItem(id: "review", title: "Evening review", kind: .review, start: at(18, 45), end: at(18, 55),
                      detail: TodayResolver.reviewLine),
            TodayItem(id: "deskTomorrow", title: "Desk Lock", kind: .desk, start: at(4, 10, day: 9), end: at(4, 15, day: 9),
                      detail: "Studio · first commitment"),
        ]
    }

    private func screen(_ now: Date, items: [TodayItem]? = nil, alarm: AlarmReadiness? = nil, wrist: Bool = false,
                        flags: TodayFeatureFlags = .v12, morning: Date? = nil, wristAt: Date? = nil,
                        kept: TodayKeptCount? = nil, adjust: Bool = false) -> (TodayScreenInputs, TodayScreenModel) {
        let t = TodayInputs(now: now, calendar: cal, clockStyle: .twelveHour, items: items ?? self.items(),
                            alarm: alarm ?? .armed(next: at(4, 0, day: 9)), blocking: .on, mac: .paired,
                            night: night, wristConfirmed: wrist)
        let input = TodayScreenInputs(today: t, flags: flags, morningEndedAt: morning, wristConfirmedAt: wristAt,
                                      kept: kept, canAdjustTonight: adjust)
        return (input, TodayScreenResolver.resolve(input))
    }

    // MARK: 1a free

    func test1aFreeTimeMatchesFigma() {
        let (_, m) = screen(at(14, 30), kept: TodayKeptCount(kept: 5, total: 5))
        XCTAssertEqual(m.kind, .free)
        XCTAssertEqual(m.header, "TUESDAY 8 DECEMBER")
        XCTAssertEqual(m.headerTrailing, "5 of 5 kept")
        XCTAssertEqual(m.centre.eyebrow, "NEXT · EVENING REVIEW")
        XCTAssertEqual(m.centre.primary, "4h 15m")
        XCTAssertEqual(m.centre.detail, "6:45 PM · Wind down 7:00 PM")
        XCTAssertEqual(m.centre.style, .countdown)
        XCTAssertEqual(m.centre.target, at(18, 45))
        XCTAssertEqual(m.guidance, "Nothing scheduled until 6:45 PM. Unrestricted.")
        XCTAssertTrue(m.showsPhilosophy)
        XCTAssertFalse(m.showsEmergency)
        XCTAssertNil(m.action, "no quick Lock in while focusCommitments is off")
        XCTAssertEqual(m.shortRows.first?.title, "Evening review")
        XCTAssertEqual(m.shortRows.first?.trailing, "in 4h 15m")
        XCTAssertEqual(m.shortRows.first?.detail, "Did your actions reflect your ambitions?")
        XCTAssertEqual(m.shortRows.first?.isNext, true)
        XCTAssertEqual(m.readiness.text, "Alarm 4:00 ✓ · Blocking on · Mac paired")
    }

    func testFlagsOffDropFocusAndCreatorFromTheDial() {
        let (_, m) = screen(at(5, 0))
        XCTAssertFalse(m.dial.items.contains { $0.kind == .focus || $0.kind == .creator })
        XCTAssertNotEqual(m.kind, .focus(.committed), "Deep Work 4:10–6:00 is not a state without the flag")
        XCTAssertFalse(m.dial.arcs.contains { $0.id == "deep" })
    }

    func testQuickLockInOnlyWithTheFlagAndOnlyInFreeStates() {
        let flags = TodayFeatureFlags(focusCommitments: true, creatorWindows: false, dailyPhilosophy: true)
        let (_, free) = screen(at(14, 30), flags: flags)
        XCTAssertEqual(free.action, .lockIn(minutes: 60))
        XCTAssertEqual(free.action?.title, "Lock in · 60 min Focus")
        let (_, wind) = screen(at(19, 5), flags: flags)
        XCTAssertNotEqual(wind.action, .lockIn(minutes: 60))
    }

    func testPhilosophyOnlyInFreeStatesAndWhenEnabled() {
        let off = TodayFeatureFlags(focusCommitments: false, creatorWindows: false, dailyPhilosophy: false)
        XCTAssertFalse(screen(at(14, 30), flags: off).1.showsPhilosophy)
        XCTAssertFalse(screen(at(19, 5)).1.showsPhilosophy, "wind down")
        XCTAssertFalse(screen(at(20, 0), wrist: true).1.showsPhilosophy, "lights out")
        XCTAssertFalse(screen(at(14, 30), alarm: .notArmed(next: at(4, 0, day: 9))).1.showsPhilosophy)
        XCTAssertFalse(screen(at(4, 5), morning: at(4, 2)).1.showsPhilosophy, "morning")
    }

    // MARK: 1b morning

    func test1bMorningAfterImUpWithDeskPending() {
        var its = items(status: .upcoming)
        its[0].status = .kept
        let (_, m) = screen(at(4, 3), items: its, morning: at(4, 2))
        XCTAssertEqual(m.kind, .morning)
        XCTAssertEqual(m.header, "MORNING · ENDED 4:02")
        XCTAssertEqual(m.centre.style, .ownerLine)
        XCTAssertEqual(m.centre.primary, "Feet on the floor. The day has begun.")
        XCTAssertEqual(m.headline, "Desk Lock in 7 min")
        XCTAssertEqual(m.guidance, "Water. Daylight. Desk by 4:10.")
        XCTAssertEqual(m.action, .scanAtMac)
        XCTAssertEqual(m.action?.title, "Scan code at your Mac")
        XCTAssertEqual(m.shortRows.first?.title, "Desk Lock")
        XCTAssertEqual(m.shortRows.first?.trailing, "in 7 min")
    }

    func testMorningEndsAfterAnHourWithoutDesk() {
        let its = items().filter { $0.kind != .desk }
        XCTAssertEqual(screen(at(4, 30), items: its, morning: at(4, 2)).1.kind, .morning)
        XCTAssertEqual(screen(at(4, 30), items: its, morning: at(4, 2)).1.guidance, "Water. Daylight.")
        XCTAssertNotEqual(screen(at(5, 10), items: its, morning: at(4, 2)).1.kind, .morning)
    }

    // MARK: 1c wind down

    func test1cWindDown() {
        let (_, m) = screen(at(19, 5), adjust: true)
        XCTAssertEqual(m.kind, .windDown)
        XCTAssertEqual(m.header, "WIND DOWN · 7:00–7:30 PM")
        XCTAssertEqual(m.centre.eyebrow, "LIGHTS OUT IN")
        XCTAssertEqual(m.centre.primary, "25 min", "never a bare 25:00")
        XCTAssertEqual(m.centre.detail, "7:30 PM · wake 4:00 AM", "no 'Sleep': not Health-observed")
        XCTAssertEqual(m.guidance, "Prepare your environment for tomorrow.")
        XCTAssertEqual(m.subline, TodayScreenResolver.dragHint)
        XCTAssertTrue(m.showsTonightHandles)
        XCTAssertEqual(m.action, .reviewTomorrow)
        XCTAssertEqual(m.shortRows.first?.title, "Desk Lock · tomorrow")
        XCTAssertEqual(m.shortRows.first?.detail, "Studio · first commitment")
        XCTAssertNil(m.headerTrailing)
        XCTAssertFalse(screen(at(19, 5), adjust: false).1.showsTonightHandles)
    }

    // MARK: 1d / 1d-b lights out

    func test1dLightsOutConfirmedShowsTheOwnerLine() {
        let (_, m) = screen(at(19, 30), wrist: true, wristAt: at(20, 0, day: 7))
        XCTAssertEqual(m.kind, .lightsOut(wristConfirmed: true))
        XCTAssertEqual(m.header, "LIGHTS OUT")
        XCTAssertEqual(m.centre.primary, "Place me outside your room, plug me in and go to sleep.")
        XCTAssertEqual(m.below, TodayBelowDial(eyebrow: "WAKE", primary: "4:00 AM", detail: "Sleep opportunity 8h 30m"))
        XCTAssertEqual(m.alarmStatus, "Alarm armed · 4:00 AM")
        XCTAssertEqual(m.subline, "You confirmed a test alarm on your Watch · Mon 7 Dec")
        XCTAssertNil(m.action)
        XCTAssertTrue(m.showsEmergency)
        XCTAssertTrue(m.dialNightOnly)
        XCTAssertTrue(m.showsDoneForTonight)
    }

    func test1dbLightsOutNotConfirmedNeverShowsTheOwnerLine() {
        let (_, m) = screen(at(19, 30), wrist: false)
        XCTAssertEqual(m.kind, .lightsOut(wristConfirmed: false))
        XCTAssertEqual(m.centre.primary, "Your alarm is silent and relies on your Watch.")
        XCTAssertEqual(m.subline, "Run a test alarm before you leave your phone outside.")
        XCTAssertEqual(m.action, .runTestAlarm)
        XCTAssertEqual(m.action?.title, "Run test alarm")
        XCTAssertEqual(m.centreAccessibilityLabel, TodayResolver.lightsOutUnconfirmedLine)
        for text in [m.centre.primary, m.guidance, m.subline ?? ""] {
            XCTAssertFalse(text.contains("Place me outside"))
        }
        // Even a stored date doesn't show without a current confirmation.
        XCTAssertNotEqual(screen(at(19, 30), wrist: false, wristAt: at(20, 0, day: 7)).1.subline,
                          "You confirmed a test alarm on your Watch · Mon 7 Dec")
    }

    func testLightsOutLaterReadsIfYouSleepNow() {
        let (_, m) = screen(at(22, 0), wrist: true)
        XCTAssertEqual(m.below?.detail, "If you sleep now 6h")
    }

    // MARK: Alarm problems

    func testAlarmNotArmedTakesTheCentreWithItsAction() {
        let (_, m) = screen(at(14, 30), alarm: .notArmed(next: at(4, 0, day: 9)))
        XCTAssertEqual(m.kind, .alarmProblem)
        XCTAssertEqual(m.centre.eyebrow, "ALARM NOT ARMED")
        XCTAssertEqual(m.guidance, "Tomorrow's 4:00 AM alarm is not armed. Arm it now.")
        XCTAssertEqual(m.action, .armNow)
    }

    // MARK: 1e–1g (flags on)

    func test1eCommittedFocusWithTheFlag() {
        let flags = TodayFeatureFlags(focusCommitments: true, creatorWindows: true, dailyPhilosophy: true)
        let (_, m) = screen(at(4, 45), flags: flags)
        XCTAssertEqual(m.kind, .focus(.committed))
        XCTAssertEqual(m.header, "DEEP WORK · COMMITTED")
        XCTAssertEqual(m.centre.eyebrow, "REMAINING")
        XCTAssertEqual(m.centre.primary, "1:15:00")
        XCTAssertEqual(m.centre.detail, "until 6:00 AM")
        XCTAssertEqual(m.guidance, "One task. Undivided attention.")
        XCTAssertEqual(m.action, .holdToEndEarly)
        XCTAssertTrue(m.showsEmergency)
    }

    func test1fLockedInWithTheFlag() {
        let flags = TodayFeatureFlags(focusCommitments: true, creatorWindows: true, dailyPhilosophy: true)
        var its = items(status: .upcoming)
        its[2].strictness = .lockedIn
        let (_, m) = screen(at(4, 45), items: its, flags: flags)
        XCTAssertEqual(m.kind, .lockedIn)
        XCTAssertEqual(m.header, "LOCKED IN · DEEP WORK")
        XCTAssertEqual(m.centre.detail, "4:10 → 6:00 AM")
        XCTAssertEqual(m.subline, "Next: Creator window · 6:00 AM")
        XCTAssertNil(m.action, "Locked In: no early end")
    }

    func test1gCreatorWindowWithTheFlag() {
        let flags = TodayFeatureFlags(focusCommitments: true, creatorWindows: true, dailyPhilosophy: true)
        let (_, m) = screen(at(6, 5), flags: flags)
        XCTAssertEqual(m.kind, .creator)
        XCTAssertEqual(m.header, "CREATOR WINDOW · 6:00–6:15 AM")
        XCTAssertEqual(m.centre.eyebrow, "LEFT IN WINDOW")
        XCTAssertEqual(m.centre.primary, "10 min")
        XCTAssertEqual(m.centre.detail, "closes 6:15 AM")
        XCTAssertEqual(m.guidance, "Create. Publish. Leave.")
    }

    func testCreatorWithoutItsFlagIsNotAState() {
        let flags = TodayFeatureFlags(focusCommitments: true, creatorWindows: false, dailyPhilosophy: true)
        XCTAssertNotEqual(screen(at(6, 5), flags: flags).1.kind, .creator)
    }

    // MARK: Legend (REVIEW #13)

    func testLegendNamesOnlyWhatTheDialDraws() {
        let (_, m) = screen(at(14, 30))
        let marks = DialLegend.entries(for: m.dial).map(\.mark)
        XCTAssertEqual(marks, [.band, .thinArc, .tick, .kept, .hand], "no arcs ≥ 30 min without focus")
        XCTAssertEqual(DialLegend.compact(DialLegend.entries(for: m.dial)).map(\.label), ["Sleep", "Under 30 min"])
        let flags = TodayFeatureFlags(focusCommitments: true, creatorWindows: true, dailyPhilosophy: true)
        let withFocus = DialLegend.entries(for: screen(at(14, 30), flags: flags).1.dial).map(\.mark)
        XCTAssertTrue(withFocus.contains(.arc))
    }

    func testLongPressExplanationNamesEveryMark() {
        let (_, m) = screen(at(14, 30))
        let rows = DialLegend.explain(m.dial, style: .twelveHour)
        XCTAssertEqual(rows.first?.title, "Evening review", "starts from now")
        XCTAssertEqual(rows.first { $0.id == "sleep" }?.title, "Sleep opportunity")
        XCTAssertEqual(rows.first { $0.id == "sleep" }?.detail, "7:30 PM–4:00 AM")
        XCTAssertEqual(rows.first { $0.id == "windDown" }?.mark, .thinArc)
        XCTAssertEqual(rows.first { $0.id == "wake" }?.detail, "4:00 AM · Kept")
    }

    // MARK: 1h ordered list

    func test1hOrderedListReadsTheDayInOrder() {
        let (input, m) = screen(at(14, 30), kept: TodayKeptCount(kept: 5, total: 5))
        let rows = TodayOrderedList.rows(input, model: m)
        XCTAssertEqual(rows.map(\.title), ["Free time", "Evening review", "Wind down", "Lights out", "Ready for tomorrow"])
        XCTAssertEqual(rows.map(\.number), [1, 2, 3, 4, 5])
        XCTAssertEqual(rows[0].eyebrow, "NOW · UNTIL 6:45 PM")
        XCTAssertEqual(rows[0].detail, "Unrestricted.")
        XCTAssertTrue(rows[0].isCurrent)
        XCTAssertEqual(rows[3].detail, "Wake 4:00 AM · alarm armed")
        XCTAssertEqual(rows[4].eyebrow, "TOMORROW")
        XCTAssertEqual(rows[4].detail, "Alarm 4:00 ✓ · Blocking on · Mac paired")
        XCTAssertTrue(rows[4].accessibilityLabel.contains("Alarm 4:00, armed"))
        XCTAssertEqual(rows[0].accessibilityLabel, "1. Now · until 6:45 PM. Free time. Unrestricted.")
    }

    func testOrderedListAtLightsOutLeadsWithTheGuidance() {
        let (input, m) = screen(at(19, 40), wrist: false)
        let rows = TodayOrderedList.rows(input, model: m)
        XCTAssertEqual(rows.first?.title, "Lights out")
        XCTAssertEqual(rows.first?.detail, m.guidance)
        XCTAssertFalse(rows.contains { $0.detail?.contains("Place me outside") == true })
    }

    // MARK: Formatting helpers

    func testHeadersAndDates() {
        XCTAssertEqual(TodayScreenResolver.dayHeader(at(14, 30), calendar: cal), "TUESDAY 8 DECEMBER")
        XCTAssertEqual(TodayScreenResolver.shortDate(at(20, 0, day: 7), calendar: cal), "Mon 7 Dec")
        XCTAssertEqual(TodayKeptCount(kept: 3, total: 4).text, "3 of 4 kept")
    }
}
