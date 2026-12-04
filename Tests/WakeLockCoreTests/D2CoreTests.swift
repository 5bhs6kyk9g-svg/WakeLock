import XCTest
@testable import WakeLockCore

/// Direction 2 ("dial-first") pure view-state logic: formatting, the 24-h dial geometry, the
/// navigation policy (ARCHITECTURE A1), the Today resolver, the accessible list fallback, hold
/// purposes and the daily philosophy rotation. Canonical sample day: Tue 8 Dec 2026 (GLOSSARY).
final class D2CoreTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    private func at(_ h: Int, _ m: Int, day: Int = 8) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }

    // MARK: Format

    func testTimeFormats() {
        XCTAssertEqual(D2Format.time(minuteOfDay: 240, style: .twelveHour), "4:00 AM")
        XCTAssertEqual(D2Format.time(minuteOfDay: 18 * 60 + 45, style: .twelveHour), "6:45 PM")
        XCTAssertEqual(D2Format.time(minuteOfDay: 0, style: .twelveHour), "12:00 AM")
        XCTAssertEqual(D2Format.time(minuteOfDay: 720, style: .twelveHour), "12:00 PM")
        XCTAssertEqual(D2Format.time(minuteOfDay: 240, style: .twelveHour, meridiem: false), "4:00")
        XCTAssertEqual(D2Format.time(minuteOfDay: 18 * 60 + 45, style: .twentyFourHour), "18:45")
        XCTAssertEqual(D2Format.time(minuteOfDay: -15, style: .twentyFourHour), "23:45")
        XCTAssertEqual(D2Format.time(at(19, 30), calendar: cal, style: .twelveHour), "7:30 PM")
    }

    func testCountdownsFollowTheGlossary() {
        XCTAssertEqual(D2Format.relative(seconds: 25 * 60), "25 min")
        XCTAssertEqual(D2Format.relative(seconds: 24 * 60 + 1), "25 min", "rounds up, never early")
        XCTAssertEqual(D2Format.relative(seconds: 4 * 3600 + 15 * 60), "4h 15m")
        XCTAssertEqual(D2Format.relative(seconds: 2 * 3600), "2h")
        XCTAssertEqual(D2Format.relative(seconds: 0), "now")
        XCTAssertEqual(D2Format.inRelative(seconds: 90), "in 2 min")
        XCTAssertEqual(D2Format.duration(minutes: 84), "1h 24m")
        XCTAssertEqual(D2Format.timer(seconds: 3600 + 24 * 60 + 36), "1:24:36")
        XCTAssertEqual(D2Format.timer(seconds: 24 * 60 + 59), "24:59")
        XCTAssertTrue(D2Format.timerNeedsMinLabel(seconds: 24 * 60))
        XCTAssertFalse(D2Format.timerNeedsMinLabel(seconds: 3600))
        // Never a bare "25:00" for a countdown to a time of day.
        XCTAssertFalse(D2Format.relative(seconds: 25 * 60).contains(":"))
    }

    // MARK: Dial geometry

    func testAnglesMidnightTopClockwise() {
        XCTAssertEqual(DayDialModel.angle(forMinute: 0), 0)
        XCTAssertEqual(DayDialModel.angle(forMinute: 360), 90)
        XCTAssertEqual(DayDialModel.angle(forMinute: 720), 180)
        XCTAssertEqual(DayDialModel.angle(forMinute: 1080), 270)
        XCTAssertEqual(DayDialModel.angle(forMinute: 1440), 0)
        XCTAssertEqual(DayDialModel.angle(forMinute: -60), 345)
        XCTAssertEqual(DayDialModel.minute(forAngle: 90), 360)
        XCTAssertEqual(DayDialModel.minute(forAngle: -90), 1080)
    }

    func testPointsAndInverse() {
        // 6:00 is at 3 o'clock, noon at the bottom (y down).
        let p6 = DayDialModel.point(forMinute: 360, centerX: 100, centerY: 100, radius: 50)
        XCTAssertEqual(p6.x, 150, accuracy: 1e-9); XCTAssertEqual(p6.y, 100, accuracy: 1e-9)
        let p12 = DayDialModel.point(forMinute: 720, centerX: 100, centerY: 100, radius: 50)
        XCTAssertEqual(p12.x, 100, accuracy: 1e-9); XCTAssertEqual(p12.y, 150, accuracy: 1e-9)
        for m in stride(from: 0.0, to: 1440, by: 37) {
            let p = DayDialModel.point(forMinute: m, centerX: 148, centerY: 148, radius: 140)
            XCTAssertEqual(DayDialModel.minute(atX: p.x, y: p.y, centerX: 148, centerY: 148), m, accuracy: 1e-6)
        }
    }

    func testSnapToFiveMinutesWrapsAtMidnight() {
        XCTAssertEqual(DayDialModel.snap(minute: 242.4), 240)
        XCTAssertEqual(DayDialModel.snap(minute: 242.6), 245)
        XCTAssertEqual(DayDialModel.snap(minute: 1438), 0)
        XCTAssertEqual(DayDialModel.snap(minute: 7, step: 15), 0)
    }

    private var canonical: [DialItem] {
        [
            DialItem(id: "windDown", title: "Wind down", kind: .windDown, startMinute: 19 * 60, durationMinutes: 30),
            DialItem(id: "sleep", title: "Sleep", kind: .sleep, startMinute: 19 * 60 + 30, durationMinutes: 510),
            DialItem(id: "wake", title: "Wake", kind: .wake, startMinute: 240, durationMinutes: 15, status: .kept),
            DialItem(id: "desk", title: "Desk Lock", kind: .desk, startMinute: 250, durationMinutes: 5, status: .kept),
            DialItem(id: "deep", title: "Deep Work", kind: .focus, startMinute: 250, durationMinutes: 110, status: .kept),
            DialItem(id: "creator1", title: "Creator window", kind: .creator, startMinute: 360, durationMinutes: 15, status: .kept),
            DialItem(id: "gym", title: "Gym", kind: .custom, startMinute: 390, durationMinutes: 60, status: .kept),
            DialItem(id: "work", title: "Work", kind: .focus, startMinute: 540, durationMinutes: 240, status: .kept),
            DialItem(id: "creator2", title: "Creator window", kind: .creator, startMinute: 660, durationMinutes: 15,
                     status: .kept, parentID: "work"),
            DialItem(id: "review", title: "Evening review", kind: .review, startMinute: 18 * 60 + 45, durationMinutes: 10),
        ]
    }

    func testArcsTicksAndShortItemsForTheCanonicalDay() {
        let dial = DayDialModel(items: canonical, nowMinute: 14 * 60 + 30)
        XCTAssertEqual(dial.arcs.map(\.id), ["deep", "gym", "work"], "≥ 30 min, not sleep/wind down/nested")
        XCTAssertEqual(dial.sleepBand?.startAngle ?? -1, DayDialModel.angle(forMinute: 1170), accuracy: 1e-9)
        XCTAssertEqual(dial.sleepBand?.sweep ?? -1, 127.5, accuracy: 1e-9)
        XCTAssertGreaterThan(dial.sleepBand?.endAngle ?? 0, 360, "crosses midnight")
        XCTAssertEqual(dial.windDownArc?.id, "windDown")
        XCTAssertEqual(Set(dial.ticks.map(\.id)), ["wake", "desk", "creator1", "creator2", "review"])
        XCTAssertEqual(dial.ticks.first { $0.id == "creator2" }?.isNotch, true)
        XCTAssertEqual(dial.nextItemID, "review")
        XCTAssertEqual(dial.ticks.first { $0.id == "review" }?.isNext, true)
        // The list under the dial starts with the next short item after now and wraps.
        XCTAssertEqual(dial.shortItems.first?.id, "review")
        XCTAssertEqual(dial.shortItems.map(\.id), ["review", "wake", "desk", "creator1", "creator2"])
        XCTAssertEqual(dial.nowAngle, 217.5, accuracy: 1e-9)
    }

    func testCanonicalDayHasNoConflicts() {
        // Wake/Desk/Deep Work start together on purpose; the nested Creator window sits inside Work.
        XCTAssertEqual(DayDialModel(items: canonical, nowMinute: 0).conflicts, [])
    }

    func testConflictWhenGymIsDraggedIntoWork() {
        var items = canonical
        let gym = items.firstIndex { $0.id == "gym" }!
        items[gym] = DialDrag.apply(items[gym], handle: .move, toMinute: 12 * 60 + 31)
        XCTAssertEqual(items[gym].startMinute, 750)
        let conflicts = DayDialModel(items: items, nowMinute: 0).conflicts
        XCTAssertEqual(conflicts, [DialConflict(first: "gym", second: "work", overlapMinutes: 30)])
    }

    func testSiblingCreatorOverlappingParentIsAConflictButNestedIsNot() {
        let work = DialItem(id: "work", title: "Work", kind: .focus, startMinute: 540, durationMinutes: 240)
        let nested = DialItem(id: "c", title: "Creator window", kind: .creator, startMinute: 660, durationMinutes: 15, parentID: "work")
        let sibling = DialItem(id: "s", title: "Creator window", kind: .creator, startMinute: 660, durationMinutes: 15)
        XCTAssertTrue(DayDialModel(items: [work, nested], nowMinute: 0).conflicts.isEmpty)
        XCTAssertEqual(DayDialModel(items: [work, sibling], nowMinute: 0).conflicts.count, 1)
        XCTAssertTrue(DayDialModel.contains(work, nested))
    }

    func testOverlapAcrossMidnightAndBackToBack() {
        let sleep = DialItem(id: "sleep", title: "Sleep", kind: .sleep, startMinute: 1350, durationMinutes: 480)  // 22:30–06:30
        let late = DialItem(id: "late", title: "Late build", kind: .focus, startMinute: 1260, durationMinutes: 210) // 21:00–00:30
        XCTAssertEqual(DayDialModel.overlapMinutes(sleep, late), 120)
        let early = DialItem(id: "early", title: "Deep Work", kind: .focus, startMinute: 390, durationMinutes: 60)  // 06:30–07:30
        XCTAssertEqual(DayDialModel.overlapMinutes(sleep, early), 0, "back to back")
        let deep = DialItem(id: "d", title: "Deep Work", kind: .focus, startMinute: 360, durationMinutes: 60)
        XCTAssertEqual(DayDialModel.overlapMinutes(sleep, deep), 30)
        XCTAssertTrue(DayDialModel.contains(late, DialItem(id: "x", title: "w", kind: .creator, startMinute: 1430, durationMinutes: 20)))
    }

    func testHandleDragsSnapAndClamp() {
        let deep = DialItem(id: "d", title: "Deep Work", kind: .focus, startMinute: 250, durationMinutes: 110) // 4:10–6:00
        let earlier = DialDrag.apply(deep, handle: .start, toMinute: 232)
        XCTAssertEqual(earlier.startMinute, 230); XCTAssertEqual(earlier.endMinute, 360)
        let longer = DialDrag.apply(deep, handle: .end, toMinute: 393)
        XCTAssertEqual(longer.startMinute, 250); XCTAssertEqual(longer.endMinute, 395)
        let moved = DialDrag.apply(deep, handle: .move, toMinute: 1438)
        XCTAssertEqual(moved.startMinute, 0); XCTAssertEqual(moved.durationMinutes, 110)
        let collapsed = DialDrag.apply(deep, handle: .end, toMinute: 250)
        XCTAssertEqual(collapsed.durationMinutes, DialDrag.minimumDurationMinutes)
        let wrapped = DialDrag.apply(deep, handle: .start, toMinute: 1420)  // 23:40 → 6:00 next morning
        XCTAssertEqual(wrapped.startMinute, 1420); XCTAssertEqual(wrapped.durationMinutes, 380)
    }

    // MARK: Navigation (ARCHITECTURE A1)

    func testRingingAlarmIsATakeoverWithoutTabsOrSheets() {
        let s = NavPolicy.resolve(NavInputs(ringing: .wake, focus: .lockedIn, sleepPhase: .lightsOut, inSettings: true))
        XCTAssertEqual(s.presentation, .takeover)
        XCTAssertEqual(s.tabBar, .hidden)
        XCTAssertFalse(s.allowsSheets)
        XCTAssertTrue(s.showsEmergency)
        XCTAssertFalse(s.offersMinimise)
    }

    func testDeskRingingTakeoverCanMinimiseToAPinnedBar() {
        let full = NavPolicy.resolve(NavInputs(ringing: .desk))
        XCTAssertEqual(full.presentation, .takeover); XCTAssertTrue(full.offersMinimise)
        let min = NavPolicy.resolve(NavInputs(ringing: .desk, deskMinimised: true))
        XCTAssertEqual(min.presentation, .tabs); XCTAssertEqual(min.tabBar, .visible)
        XCTAssertEqual(min.pinned, .deskRinging); XCTAssertTrue(min.showsEmergency)
    }

    func testFocusLevels() {
        for level in [Strictness.flexible, .committed] {
            let s = NavPolicy.resolve(NavInputs(focus: level))
            XCTAssertEqual(s.presentation, .tabs); XCTAssertEqual(s.tabBar, .visible); XCTAssertTrue(s.showsEmergency)
        }
        let locked = NavPolicy.resolve(NavInputs(focus: .lockedIn))
        XCTAssertEqual(locked.presentation, .immersive); XCTAssertEqual(locked.tabBar, .collapsed)
        XCTAssertTrue(locked.showsEmergency)
        XCTAssertEqual(NavPolicy.resolve(NavInputs(focus: .lockedIn, lockedInTabsRevealed: true)).tabBar, .visible)
    }

    func testCreatorWindowPinsItsCountdown() {
        let s = NavPolicy.resolve(NavInputs(focus: .lockedIn, creatorWindowOpen: true))
        XCTAssertEqual(s.presentation, .tabs); XCTAssertEqual(s.pinned, .creatorCountdown); XCTAssertEqual(s.tabBar, .visible)
    }

    func testNightStates() {
        let wind = NavPolicy.resolve(NavInputs(sleepPhase: .windDown))
        XCTAssertEqual(wind.tabBar, .visible); XCTAssertEqual(wind.palette, .standard); XCTAssertFalse(wind.showsEmergency)
        let night = NavPolicy.resolve(NavInputs(sleepPhase: .lightsOut))
        XCTAssertEqual(night.tabBar, .dimmed); XCTAssertEqual(night.palette, .night); XCTAssertTrue(night.tabsInteractive)
        XCTAssertTrue(night.showsEmergency)
    }

    func testSettingsHidesTabsButRingingStillWins() {
        let s = NavPolicy.resolve(NavInputs(inSettings: true))
        XCTAssertEqual(s.presentation, .pushed); XCTAssertEqual(s.tabBar, .hidden)
        XCTAssertEqual(NavPolicy.resolve(NavInputs(focus: .lockedIn, inSettings: true)).presentation, .pushed,
                       "Settings › Safety stays reachable in Locked In")
        XCTAssertEqual(NavPolicy.resolve(NavInputs(ringing: .wake, inSettings: true)).presentation, .takeover)
        XCTAssertEqual(NavPolicy.resolve(NavInputs()).presentation, .tabs)
    }

    // MARK: Today

    private var night: NightWindow { NightWindow(windDownStart: at(19, 0), bedtime: at(19, 30), wake: at(4, 0, day: 9)) }

    private func items(status: DialItemStatus = .kept) -> [TodayItem] {
        [
            TodayItem(id: "deep", title: "Deep Work", kind: .focus, start: at(4, 10), end: at(6, 0), strictness: .committed, status: status),
            TodayItem(id: "creator", title: "Creator window", kind: .creator, start: at(6, 0), end: at(6, 15), status: status),
            TodayItem(id: "work", title: "Work", kind: .focus, start: at(9, 0), end: at(13, 0), strictness: .committed, status: status),
            TodayItem(id: "nested", title: "Creator window", kind: .creator, start: at(11, 0), end: at(11, 15), status: status, parentID: "work"),
            TodayItem(id: "review", title: "Evening review", kind: .review, start: at(18, 45), end: at(18, 55),
                      detail: TodayResolver.reviewLine),
        ]
    }

    private func inputs(_ now: Date, items: [TodayItem]? = nil, alarm: AlarmReadiness? = nil,
                        wrist: Bool = false, ringing: NavInputs.Ringing? = nil) -> TodayInputs {
        TodayInputs(now: now, calendar: cal, clockStyle: .twelveHour, items: items ?? self.items(),
                    alarm: alarm ?? .armed(next: at(4, 0, day: 9)), blocking: .on, mac: .paired,
                    night: night, wristConfirmed: wrist, ringing: ringing)
    }

    func testFreeTimeMatchesFigma1a() {
        let s = TodayResolver.resolve(inputs(at(14, 30)))
        XCTAssertEqual(s.mode, .free)
        XCTAssertEqual(s.hero.eyebrow, "NEXT · EVENING REVIEW")
        XCTAssertEqual(s.hero.primary, "4h 15m")
        XCTAssertEqual(s.hero.detail, "6:45 PM · Wind down 7:00 PM")
        XCTAssertEqual(s.guidance, "Nothing scheduled until 6:45 PM. Unrestricted.")
        XCTAssertEqual(s.readiness.text, "Alarm 4:00 ✓ · Blocking on · Mac paired")
        XCTAssertEqual(s.next?.id, "review")
        XCTAssertFalse(s.showsEmergency)
    }

    func testReadinessRowRules() {
        let r = ReadinessRowModel.make(alarm: .armed(next: at(4, 0)), blocking: .needsApproval, mac: .notPaired,
                                       calendar: cal, style: .twelveHour)
        XCTAssertEqual(r.text, "Alarm 4:00 ✓ · Blocking needs approval · Mac not paired")
        XCTAssertEqual(r.cells.filter { $0.text.contains("✓") }.map(\.kind), [.alarm], "✓ only on the alarm")
        XCTAssertEqual(r.worstTone, .warning)
        XCTAssertFalse(r.text.lowercased().contains("watch"))
        XCTAssertEqual(r.accessibilityLabel, "Alarm 4:00, armed. Blocking needs approval. Mac not paired")
        let minimal = ReadinessRowModel.make(alarm: .notArmed(next: nil), blocking: .notSetUp, mac: .notSetUp,
                                             calendar: cal, style: .twelveHour)
        XCTAssertEqual(minimal.text, "Alarm not armed"); XCTAssertEqual(minimal.worstTone, .critical)
    }

    func testActiveCommittedFocus() {
        let s = TodayResolver.resolve(inputs(at(4, 45), items: items(status: .upcoming)))
        XCTAssertEqual(s.mode, .active(itemID: "deep"))
        XCTAssertEqual(s.hero.eyebrow, "DEEP WORK · COMMITTED")
        XCTAssertEqual(s.hero.primary, "1:15:00"); XCTAssertTrue(s.hero.isTimer)
        XCTAssertEqual(s.hero.detail, "Ends 6:00 AM · Next: Creator window 6:00")
        XCTAssertEqual(s.guidance, "One task. Undivided attention.")
        XCTAssertTrue(s.showsEmergency)
    }

    func testNestedCreatorWindowGovernsInsideItsParent() {
        let s = TodayResolver.resolve(inputs(at(11, 5), items: items(status: .upcoming)))
        XCTAssertEqual(s.mode, .active(itemID: "nested"))
        XCTAssertEqual(s.guidance, "Create. Publish. Leave.")
        XCTAssertEqual(s.hero.primary, "10:00")
        XCTAssertTrue(s.hero.detail?.hasPrefix("Inside Work · Ends 11:15 AM") ?? false)
    }

    func testWindDown() {
        let s = TodayResolver.resolve(inputs(at(19, 5)))
        XCTAssertEqual(s.mode, .windDown)
        XCTAssertEqual(s.hero.eyebrow, "LIGHTS OUT IN"); XCTAssertEqual(s.hero.primary, "25 min")
        XCTAssertEqual(s.guidance, "Prepare your environment for tomorrow.")
        XCTAssertEqual(s.action, .reviewTomorrow)
    }

    func testLightsOutOwnerLineOnlyWithWristConfirmation() {
        let confirmed = TodayResolver.resolve(inputs(at(19, 30), wrist: true))
        XCTAssertEqual(confirmed.mode, .lightsOut(wristConfirmed: true))
        XCTAssertEqual(confirmed.guidance, "Place me outside your room, plug me in and go to sleep.")
        XCTAssertEqual(confirmed.hero.primary, "4:00 AM")
        XCTAssertEqual(confirmed.hero.detail, "Sleep opportunity 8h 30m")
        XCTAssertNil(confirmed.action)
        XCTAssertTrue(confirmed.showsEmergency, "A1: Emergency stays visible at lights out")
        let unconfirmed = TodayResolver.resolve(inputs(at(21, 20), wrist: false))
        XCTAssertEqual(unconfirmed.mode, .lightsOut(wristConfirmed: false))
        XCTAssertEqual(unconfirmed.guidance, TodayResolver.lightsOutUnconfirmedLine)
        XCTAssertEqual(unconfirmed.action, .runTestAlarm)
        XCTAssertEqual(unconfirmed.hero.detail, "If you sleep now 6h 40m")
    }

    func testAlarmProblemsTakeTheHeroOutsideABlock() {
        let s = TodayResolver.resolve(inputs(at(14, 30), alarm: .notArmed(next: at(4, 0, day: 9))))
        XCTAssertEqual(s.mode, .alarmNotArmed)
        XCTAssertEqual(s.guidance, "Tomorrow's 4:00 AM alarm is not armed. Arm it now.")
        XCTAssertEqual(s.action, .armNow)
        XCTAssertEqual(TodayResolver.resolve(inputs(at(20, 0), alarm: .paused)).mode, .alarmsPaused)
        XCTAssertEqual(TodayResolver.resolve(inputs(at(20, 0), alarm: .paused)).guidance, "Alarms paused · Resume")
        XCTAssertEqual(TodayResolver.resolve(inputs(at(20, 0), alarm: .permissionDenied)).action, .openAlarmSettings)
        // A running block keeps its hero; the readiness row carries the problem.
        let inBlock = TodayResolver.resolve(inputs(at(4, 45), items: items(status: .upcoming), alarm: .paused))
        XCTAssertEqual(inBlock.mode, .active(itemID: "deep"))
        XCTAssertEqual(inBlock.readiness.worstTone, .critical)
    }

    // MARK: Engine status → AlarmReadiness (review M2 / m3)

    private func map(_ status: AlarmEngineStatus, next: Date? = nil, complete: Bool = true, paused: Bool = false,
                     permission: MorePermission = .allowed, readFailed: Bool = false) -> AlarmReadiness {
        AlarmReadinessMapper.readiness(status: status, next: next, nextComplete: complete, paused: paused,
                                       permission: permission, readFailed: readFailed)
    }

    func testRingingIsArmedOnlyWhenTheNextMorningIsFullyHeld() {
        let n = at(4, 0, day: 9)
        XCTAssertEqual(map(.ringing, next: n, complete: true), .armed(next: n))
        XCTAssertEqual(map(.ringing, next: n, complete: false), .notArmed(next: n))
        XCTAssertEqual(map(.ringing, next: nil), .noAlarms)
        XCTAssertEqual(map(.ringing, next: n, paused: true), .paused)
        XCTAssertEqual(map(.ringing, next: n, permission: .denied), .permissionDenied)
        XCTAssertEqual(map(.ringing, next: n, readFailed: true), .unverified(next: n))
        let row = ReadinessRowModel.make(alarm: map(.ringing, next: n, complete: false), blocking: .notSetUp, mac: .notSetUp,
                                         calendar: cal, style: .twelveHour)
        XCTAssertFalse(row.text.contains("✓"))
    }

    func testFailedSystemReadIsNotVerifiedAndNeverChecked() {
        let n = at(4, 0, day: 9)
        let r = map(.armed, next: n, readFailed: true)
        XCTAssertEqual(r, .unverified(next: n))
        let row = ReadinessRowModel.make(alarm: r, blocking: .notSetUp, mac: .notSetUp, calendar: cal, style: .twelveHour)
        XCTAssertEqual(row.cells.first?.text, "Alarm 4:00 · not verified")
        XCTAssertEqual(row.cells.first?.tone, .warning)
        XCTAssertFalse(row.text.contains("✓"))
        XCTAssertEqual(map(.armed, next: n), .armed(next: n))
        XCTAssertEqual(map(.armed, next: n, complete: false), .notArmed(next: n), "never ✓ without full health")
        XCTAssertEqual(map(.notArmed, next: n, readFailed: true), .notArmed(next: n))
        // Today keeps its normal hero; the readiness row carries the warning.
        let t = TodayResolver.resolve(inputs(at(14, 30), alarm: r))
        XCTAssertEqual(t.mode, .free)
        XCTAssertEqual(t.readiness.worstTone, .warning)
        XCTAssertEqual(TodayScreenResolver.lightsOutAlarmStatus(r, time: { _ in "4:00" }), "Alarm not verified · 4:00")
    }

    func testOtherEngineStatusesMapAsBefore() {
        let n = at(4, 0, day: 9)
        XCTAssertEqual(map(.noAlarms), .noAlarms)
        XCTAssertEqual(map(.paused, next: n), .paused)
        XCTAssertEqual(map(.arming, next: n), .arming(next: n))
        XCTAssertEqual(map(.incomplete, next: n), .notArmed(next: n))
        XCTAssertEqual(map(.notArmed, next: nil), .notArmed(next: nil))
        XCTAssertEqual(map(.armed, next: nil), .noAlarms)
    }

    func testNeverAskedAlarmsPermissionOffersAllowAlarmsNotSettings() {
        XCTAssertEqual(map(.needsPermission, permission: .notAsked), .permissionNotAsked)
        XCTAssertEqual(map(.needsPermission, permission: .denied), .permissionDenied)
        let s = TodayResolver.resolve(inputs(at(20, 0), alarm: .permissionNotAsked))
        XCTAssertEqual(s.mode, .alarmsOff)
        XCTAssertEqual(s.action, .allowAlarms)
        XCTAssertEqual(TodayAction(.allowAlarms).title, "Allow alarms")
        XCTAssertEqual(s.readiness.cells.first?.text, "Alarms not allowed")
        XCTAssertEqual(TodayResolver.resolve(inputs(at(20, 0), alarm: .permissionDenied)).action, .openAlarmSettings)
    }

    func testRingingPreemptsEverything() {
        let s = TodayResolver.resolve(inputs(at(4, 45), items: items(status: .upcoming), ringing: .wake))
        XCTAssertEqual(s.mode, .ringing); XCTAssertEqual(s.guidance, "Feet on the floor. The day has begun.")
        XCTAssertTrue(s.showsEmergency)
        XCTAssertEqual(TodayResolver.resolve(inputs(at(4, 12), ringing: .desk)).guidance, "You made a commitment. Take your seat.")
    }

    func testDayDoneOnlyWhenEverythingKept() {
        let done = items().filter { $0.id != "review" }
        var noNight = inputs(at(14, 30), items: done)
        noNight.night = NightWindow(windDownStart: at(21, 30), bedtime: at(22, 0), wake: at(6, 0, day: 9))
        let s = TodayResolver.resolve(noNight)
        XCTAssertEqual(s.mode, .dayDone)
        XCTAssertEqual(s.guidance, "Another promise kept. Wind down at 9:30 PM.")
        var missed = done; missed[0].status = .missed
        XCTAssertEqual(TodayResolver.resolve(inputs(at(14, 30), items: missed)).mode, .free)
    }

    // MARK: Accessible list (Figma 1h)

    func testOrderedListFallback() {
        XCTAssertTrue(DialListModel.prefersList(isAccessibilityTextSize: true, isVoiceOverRunning: false))
        XCTAssertTrue(DialListModel.prefersList(isAccessibilityTextSize: false, isVoiceOverRunning: true))
        XCTAssertFalse(DialListModel.prefersList(isAccessibilityTextSize: false, isVoiceOverRunning: false))
        let rows = DialListModel.rows(items: items(), now: at(14, 30), calendar: cal, style: .twelveHour)
        XCTAssertEqual(rows.first?.section, .now)
        XCTAssertEqual(rows.first?.title, "Free time until 6:45 PM")
        XCTAssertEqual(rows[1].accessibilityLabel, "6:45 PM. Evening review. in 4h 15m. Did your actions reflect your ambitions?")
        XCTAssertEqual(rows.filter { $0.section == .earlier }.map(\.id), ["deep", "creator", "work", "nested"])
        XCTAssertEqual(rows.last?.trailing, "Kept")
        let during = DialListModel.rows(items: items(status: .upcoming), now: at(4, 45), calendar: cal, style: .twelveHour)
        XCTAssertEqual(during.first?.accessibilityLabel, "Now. Deep Work. 1h 15m left.")
    }

    func testDialFromTodayItemsAddsNightBands() {
        let dial = DayDialModel(todayItems: items(), night: night, now: at(14, 30), calendar: cal)
        XCTAssertEqual(dial.nowMinute, 870)
        XCTAssertEqual(dial.sleepBand?.id, "sleep")
        XCTAssertEqual(dial.windDownArc?.sweep ?? 0, 7.5, accuracy: 1e-9)
        XCTAssertEqual(dial.items.first { $0.id == "nested" }?.parentID, "work")
        XCTAssertTrue(dial.conflicts.isEmpty)
    }

    // MARK: Holds

    func testHoldPurposesMatchTheGlossary() {
        XCTAssertEqual(HoldPurpose.endMorning.seconds, 5)
        XCTAssertEqual(HoldPurpose.endEarly.seconds, 3)
        XCTAssertEqual(HoldPurpose.emergency.seconds, 3)
        XCTAssertTrue(HoldPurpose.emergency.isCritical)
        XCTAssertFalse(HoldPurpose.endMorning.isCritical)
        var m = HoldPurpose.emergency.makeMachine()
        let t0 = Date(timeIntervalSinceReferenceDate: 0)
        m.press(at: t0)
        XCTAssertEqual(m.tick(at: t0.addingTimeInterval(2.9)), .none)
        XCTAssertEqual(m.tick(at: t0.addingTimeInterval(3)), .completed)
        XCTAssertEqual(HoldPurpose.endMorning.holdingLabel(secondsLeft: 0), "Keep holding · 1")
        for p in HoldPurpose.allCases { XCTAssertFalse(p.accessibilityActionName.isEmpty) }
    }

    func testCompletedHoldStaysNeutralUntilTheCallerReports() {
        for p in HoldPurpose.allCases {
            XCTAssertEqual(p.completionLabel(outcome: nil), "Ending…")
            XCTAssertEqual(p.completionLabel(outcome: .cancelled), "Ending…")
            XCTAssertEqual(p.completionLabel(outcome: .succeeded), p.completedLabel)
            XCTAssertEqual(p.completionLabel(outcome: .failed), p.failedLabel)
            XCTAssertNotEqual(p.failedLabel, p.completedLabel)
        }
        XCTAssertEqual(HoldPurpose.endMorning.completionLabel(outcome: .failed), "Didn't end · hold again")
        XCTAssertEqual(HoldPurpose.emergency.completionLabel(outcome: .succeeded, success: "Arming paused"), "Arming paused")
        XCTAssertEqual(HoldPurpose.emergency.completionLabel(outcome: nil, success: "Arming paused"), "Ending…")
    }

    // MARK: Daily philosophy

    func testLibraryIsTheGeneratedPhilosophyFile() {
        XCTAssertEqual(PhilosophyLibrary.all.count, 88)
        XCTAssertEqual(Set(PhilosophyLibrary.all.map(\.id)).count, 88)
        XCTAssertEqual(PhilosophyLibrary.all.filter(\.isParaphrase).count, 6)
        for e in PhilosophyLibrary.all where e.isParaphrase {
            XCTAssertTrue(e.attribution.hasPrefix("After ") && e.attribution.hasSuffix(" · paraphrase"), e.id)
            XCTAssertFalse(e.attribution.contains("tr."), e.id)
            XCTAssertFalse(e.displayText.hasPrefix("\u{201C}"), "paraphrases are never quoted: \(e.id)")
        }
        let se03 = PhilosophyLibrary.all.first { $0.id == "SE-03" }
        XCTAssertEqual(se03?.attribution, "Seneca · On the Shortness of Life II · tr. Aubrey Stewart")
        XCTAssertEqual(se03?.displayText.hasPrefix("\u{201C}"), true)
        XCTAssertFalse(PhilosophyLibrary.all.contains { $0.text.contains("!") && $0.calmSurfaces })
        XCTAssertTrue(PhilosophyLibrary.defaultEnabled, "owner decision #6: ON by default")
    }

    func testRotationIsDeterministicAndDoesNotRepeatWithin60Days() {
        let pool = PhilosophyLibrary.pool(for: .home)
        XCTAssertGreaterThanOrEqual(pool.count, PhilosophyLibrary.noRepeatDays)
        XCTAssertTrue(pool.allSatisfy { $0.length <= 160 && $0.calmSurfaces })
        let a = PhilosophyLibrary.entry(for: at(7, 0), calendar: cal)
        let b = PhilosophyLibrary.entry(for: at(23, 59), calendar: cal)
        XCTAssertEqual(a, b, "same line all day")
        var seen = Set<String>()
        for d in 0..<PhilosophyLibrary.noRepeatDays {
            let date = cal.date(byAdding: .day, value: d, to: at(12, 0))!
            let e = PhilosophyLibrary.entry(for: date, calendar: cal)!
            XCTAssertFalse(seen.contains(e.id), "repeat on day \(d)")
            seen.insert(e.id)
        }
        XCTAssertTrue(PhilosophyLibrary.pool(for: .widget).allSatisfy { $0.length <= 90 })
    }
}
