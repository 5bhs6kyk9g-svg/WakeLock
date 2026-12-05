import XCTest
@testable import WakeLockCore

/// Direction 2 · Plan (Figma D2 · 2a–2i, D1 frames 20 and 22): builder, week rows, list fallback,
/// precedence ladder, conflicts while dragging, nested exceptions, edit timing, skip / rest rules,
/// the skip filter (engine integration point, OFF) and dial edits → existing engine calls.
/// Canonical sample day: Tue 8 Dec 2026 (GLOSSARY).
final class D2PlanTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    private func at(_ h: Int, _ m: Int, day: Int = 8) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }

    private let tue = DayStamp(year: 2026, month: 12, day: 8)
    private let sat = DayStamp(year: 2026, month: 12, day: 12)

    private func wake(_ h: Int, _ m: Int, days: Set<Weekday> = Weekday.weekdays, bed: ClockTime? = nil,
                      mode: BedtimeMode? = nil, label: String = "") -> WakeSchedule {
        WakeSchedule(hour: h, minute: m, days: days, label: label, bedtime: bed, bedtimeMode: mode)
    }

    private func window(_ id: String, _ type: PlanCommitmentType, _ start: Int, _ dur: Int,
                        _ s: Strictness? = nil, parent: String? = nil, title: String? = nil) -> PlanCommitment {
        PlanCommitment(id: id, type: type, title: title ?? type.title, startMinute: start, durationMinutes: dur,
                       days: Weekday.weekdays, strictness: s, parentID: parent)
    }

    // MARK: Types and gate

    func testCreatableTypesFollowFlags() {
        XCTAssertEqual(PlanFeatureGate().creatableTypes, [.wake, .deskLock, .workLock, .sleep])
        XCTAssertEqual(PlanFeatureGate(focusCommitments: true).creatableTypes, [.wake, .deskLock, .workLock, .sleep, .focus, .custom])
        XCTAssertEqual(PlanFeatureGate(creatorWindows: true).creatableTypes, [.wake, .deskLock, .workLock, .sleep, .creator])
        XCTAssertTrue(PlanCommitmentType.allCases.filter(\.functionsInV12).allSatisfy { PlanFeatureGate().isOffered($0) })
    }

    func testTypeMappingFromSchedules() {
        XCTAssertEqual(PlanBuilder.type(of: WakeSchedule(hour: 4, minute: 0, days: [])), .wake)
        XCTAssertEqual(PlanBuilder.type(of: WakeSchedule(hour: 4, minute: 10, days: [], endMode: .desk)), .deskLock)
        XCTAssertEqual(PlanBuilder.type(of: WakeSchedule(hour: 9, minute: 0, days: [], kind: .work)), .workLock)
        XCTAssertEqual(PlanBuilder.title(of: WakeSchedule(hour: 4, minute: 0, days: [], label: "  ")), "Wake")
        XCTAssertEqual(PlanBuilder.title(of: WakeSchedule(hour: 4, minute: 0, days: [], label: "Gym")), "Gym")
    }

    // MARK: Builder

    func testCommitmentsOnDayIncludeSleepBandAndRespectDays() {
        let w = wake(4, 0, bed: ClockTime(hour: 19, minute: 30), mode: .manual)
        let desk = WakeSchedule(hour: 4, minute: 10, days: Weekday.weekdays, endMode: .desk)
        let weekend = wake(6, 0, days: Weekday.weekend)
        let off = WakeSchedule(hour: 5, minute: 0, days: Weekday.everyDay, isEnabled: false)
        let all = [w, desk, weekend, off]
        let tueCs = PlanBuilder.commitments(on: tue, schedules: all, sequenceMinutes: 15, sleepTargetMinutes: 480,
                                            lockedIDs: [desk.id], calendar: cal)
        XCTAssertEqual(tueCs.map(\.type), [.wake, .deskLock, .sleep])
        let sleep = tueCs.first { $0.type == .sleep }!
        XCTAssertEqual(sleep.startMinute, 19 * 60 + 30)
        XCTAssertEqual(sleep.durationMinutes, 510)
        XCTAssertEqual(sleep.endMinute, 240)
        XCTAssertFalse(sleep.followsRecommendedBedtime)
        XCTAssertEqual(tueCs.first { $0.type == .deskLock }!.handles, [], "running: no handles")
        XCTAssertEqual(tueCs.first { $0.type == .wake }!.handles, [.move])
        XCTAssertEqual(sleep.handles, [.start, .end])
        let satCs = PlanBuilder.commitments(on: sat, schedules: all, sequenceMinutes: 15, sleepTargetMinutes: 480, calendar: cal)
        XCTAssertEqual(satCs.map(\.startMinute), [360])
    }

    func testRecommendedSleepBandFollowsTarget() {
        let w = wake(4, 0, bed: ClockTime(hour: 20, minute: 0), mode: .recommended)
        let band = PlanBuilder.sleepBand(for: [w], sleepTargetMinutes: 8 * 60 + 30)!
        XCTAssertEqual(band.startMinute, 19 * 60 + 30)
        XCTAssertTrue(band.followsRecommendedBedtime)
        XCTAssertNil(PlanBuilder.sleepBand(for: [wake(4, 0)], sleepTargetMinutes: 480))
    }

    func testOneOffOccursOnlyOnItsDay() {
        var s = WakeSchedule(hour: 6, minute: 0, days: [])
        s.oneOffDay = tue
        XCTAssertTrue(PlanBuilder.occurs(s, on: tue, calendar: cal))
        XCTAssertFalse(PlanBuilder.occurs(s, on: sat, calendar: cal))
    }

    func testWeekIsMondayFirst() {
        let week = PlanBuilder.week(containing: at(12, 0), calendar: cal)
        XCTAssertEqual(week.first, DayStamp(year: 2026, month: 12, day: 7))
        XCTAssertEqual(week.last, DayStamp(year: 2026, month: 12, day: 13))
        XCTAssertEqual(PlanBuilder.day(offset: 1, from: at(23, 50), calendar: cal), DayStamp(year: 2026, month: 12, day: 9))
    }

    func testWeekRows() {
        let w = wake(4, 0, bed: ClockTime(hour: 21, minute: 30), mode: .manual)
        let desk = WakeSchedule(hour: 4, minute: 10, days: [.monday, .tuesday, .wednesday, .thursday], endMode: .desk)
        let weekend = wake(6, 0, days: Weekday.weekend)
        let rows = PlanWeek.rows(week: PlanBuilder.week(containing: at(12, 0), calendar: cal), today: tue,
                                 schedules: [w, desk, weekend], sequenceMinutes: 15, sleepTargetMinutes: 480,
                                 restDays: [sat], calendar: cal, style: .twelveHour)
        XCTAssertEqual(rows.count, 7)
        XCTAssertEqual(rows[1].title, "Tue 8 · today")
        XCTAssertEqual(rows[1].detail, "Wake 4:00 · 2 commitments")
        XCTAssertEqual(rows[4].detail, "Wake 4:00 · bedtime 9:30 PM")
        XCTAssertEqual(rows[5].title, "Sat 12 · rest")
        XCTAssertTrue(rows[5].accessibilityLabel.hasPrefix("Saturday 12, rest day."))
        XCTAssertEqual(PlanWeek.summary([], style: .twelveHour), "Nothing planned")
        XCTAssertEqual(PlanWeek.summary([window("d", .deskLock, 250, 15)], style: .twelveHour), "Desk Lock 4:10")
    }

    // MARK: List fallback

    func testListRowsAndNudge() {
        let w = PlanBuilder.commitment(for: wake(4, 0), sequenceMinutes: 15, locked: false)
        let rows = PlanListModel.rows([w, window("f", .focus, 250, 110, .committed)], style: .twelveHour)
        XCTAssertEqual(rows.map(\.time), ["4:00 AM", "4:10 AM"])
        XCTAssertEqual(rows[0].detail, "Weekdays")
        XCTAssertEqual(rows[1].detail, "4:10 AM–6:00 AM · 1h 50m · Committed")
        XCTAssertEqual(rows[0].accessibilityLabel, "Wake. 4:00 AM. Weekdays.")
        XCTAssertTrue(rows[0].isAdjustable)
        XCTAssertEqual(PlanListModel.nudge(w, steps: 1)?.startMinute, 245)
        XCTAssertEqual(PlanListModel.nudge(w, steps: -49)?.startMinute, 1435, "wraps past midnight")
        var locked = w
        locked.isLocked = true
        XCTAssertNil(PlanListModel.nudge(locked, steps: 1))
        XCTAssertEqual(PlanListModel.rows([locked], style: .twelveHour).first?.trailing, "Running")
    }

    // MARK: Precedence ladder

    func testLadder() {
        let sleep = window("sleep", .sleep, 19 * 60 + 30, 510)
        let deep = window("deep", .focus, 240, 120, .lockedIn)
        let work = window("work", .focus, 540, 240, .committed)
        let gym = window("gym", .custom, 510, 60, .flexible, title: "Gym")
        let calls = window("calls", .focus, 540, 60, .committed, title: "Calls")
        let creator = window("creator", .creator, 540, 60, .committed)

        XCTAssertEqual(PlanPrecedence.governor(sleep, deep).reason, .sleepWindow)
        XCTAssertEqual(PlanPrecedence.governor(sleep, deep).winner.id, "sleep")
        XCTAssertEqual(PlanPrecedence.governor(sleep, deep, ringingIDs: ["deep"]).winner.id, "deep")
        XCTAssertEqual(PlanPrecedence.governor(gym, work).winner.id, "work")
        XCTAssertEqual(PlanPrecedence.governor(gym, work).reason, .strictness)
        XCTAssertEqual(PlanPrecedence.governor(creator, calls).reason, .restrictiveType)
        XCTAssertEqual(PlanPrecedence.governor(creator, calls).winner.id, "calls")
        let lateCalls = window("calls2", .focus, 600, 60, .committed)
        XCTAssertEqual(PlanPrecedence.governor(work, lateCalls).winner.id, "calls2")
        XCTAssertEqual(PlanPrecedence.governor(work, lateCalls).reason, .laterStart)
        var a = window("a", .focus, 540, 60, .committed), b = window("b", .focus, 540, 60, .committed)
        XCTAssertEqual(PlanPrecedence.governor(a, b).reason, .identifier)
        XCTAssertEqual(PlanPrecedence.governor(a, b).winner.id, "a")
        a.editedAt = at(8, 0); b.editedAt = at(9, 0)
        XCTAssertEqual(PlanPrecedence.governor(a, b).winner.id, "b")
        XCTAssertEqual(PlanPrecedence.governor(a, b).reason, .recentlyEdited)
        // Order independent.
        XCTAssertEqual(PlanPrecedence.governor(work, gym).winner.id, "work")
    }

    func testGoverningAtMinuteSkipsNestedAndAlarms() {
        let work = window("work", .focus, 540, 240, .committed)
        let nested = window("cw", .creator, 660, 15, .committed, parent: "work")
        let wakeC = window("wake", .wake, 660, 15)
        XCTAssertEqual(PlanPrecedence.governing(at: 665, among: [work, nested, wakeC])?.id, "work")
        XCTAssertNil(PlanPrecedence.governing(at: 300, among: [work, nested]))
    }

    // MARK: Conflicts while dragging (2g)

    func testGymOverWorkMatchesFigma2g() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let gym = window("gym", .custom, 510, 60, .flexible, title: "Gym")
        let cs = PlanConflicts.check(dragged: gym, among: [work], style: .twelveHour)
        XCTAssertEqual(cs.count, 1)
        let c = cs[0]
        XCTAssertEqual(c.overlapMinutes, 30)
        XCTAssertEqual(c.eyebrow, "Overlaps Work")
        XCTAssertEqual(c.detail, "Gym 8:30–9:30 · Work 9:00")
        XCTAssertEqual(c.explanation, "Work is Committed and governs from 9:00. Gym would only run 8:30–9:00.")
        XCTAssertEqual(c.resolutions.map(\.title), ["End Gym at 9:00", "Start Work at 9:30", "Keep both · Work governs"])
        XCTAssertEqual(c.resolutions[0].changed.first?.endMinute, 540)
        XCTAssertEqual(c.resolutions[1].changed.first?.startMinute, 570)
        XCTAssertEqual(c.resolutions[1].changed.first?.endMinute, 780)
        XCTAssertEqual(c.resolutions[1].loosensID, "work")
    }

    func testDraggedStartsInsideOther() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let gym = window("gym", .custom, 750, 60, .flexible, title: "Gym")
        let c = PlanConflicts.check(dragged: gym, among: [work], style: .twelveHour)[0]
        XCTAssertEqual(c.resolutions.map(\.kind), [.startDraggedAtOtherEnd, .endOtherAtDraggedStart, .keepBoth])
        XCTAssertEqual(c.explanation, "Work is Committed and governs from 12:30. Gym would only run 1:00–1:30.")
    }

    func testNoConflictForAlarmsParentChildOrBackToBack() {
        let work = window("work", .focus, 540, 240, .committed)
        XCTAssertTrue(PlanConflicts.check(dragged: window("w", .wake, 600, 15), among: [work], style: .twelveHour).isEmpty)
        XCTAssertTrue(PlanConflicts.check(dragged: window("cw", .creator, 660, 15, parent: "work"), among: [work], style: .twelveHour).isEmpty)
        XCTAssertTrue(PlanConflicts.check(dragged: window("g", .custom, 780, 60), among: [work], style: .twelveHour).isEmpty)
    }

    func testInsideOtherOffersNestingForCreator() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let cw = window("cw", .creator, 660, 15, .committed)
        let c = PlanConflicts.check(dragged: cw, among: [work], style: .twelveHour)[0]
        XCTAssertEqual(c.resolutions.map(\.kind), [.nestInside, .keepBoth])
        XCTAssertEqual(c.resolutions[0].changed.first?.parentID, "work")
        XCTAssertTrue(c.explanation.hasSuffix("Creator window would not run."))
    }

    func testSleepConflictExplains() {
        let sleep = window("sleep", .sleep, 19 * 60 + 30, 510)
        let focus = window("f", .focus, 180, 120, .committed, title: "Deep Work")
        let c = PlanConflicts.check(dragged: focus, among: [sleep], style: .twelveHour)[0]
        XCTAssertEqual(c.governorID, "sleep")
        XCTAssertEqual(c.explanation, "Sleep governs until 4:00. Deep Work would only run 4:00–5:00.")
    }

    // MARK: Nesting (2h)

    func testNestingOneLevelAndStructureOnly() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let cw = window("cw", .creator, 660, 15, .committed)
        XCTAssertTrue(PlanNesting.canNest(child: cw, inside: work))
        XCTAssertEqual(PlanNesting.parent(for: cw, among: [work])?.id, "work")
        let nestedParent = window("np", .focus, 600, 120, .committed, parent: "work")
        XCTAssertFalse(PlanNesting.canNest(child: cw, inside: nestedParent), "one level deep")
        XCTAssertFalse(PlanNesting.canNest(child: window("x", .creator, 760, 30), inside: work), "must lie inside")
        XCTAssertFalse(PlanNesting.canNest(child: window("g", .custom, 660, 15), inside: work), "only Creator windows nest")
        XCTAssertTrue(PlanNesting.canNest(child: window("all", .creator, 540, 240), inside: work), "any length that fits")
    }

    /// Owner decision 5 Dec 2026: no 20 % / 2-window budget. Any number of windows, any length,
    /// as long as each fits inside the parent, doesn't overlap another window and meets the
    /// 15-min Screen Time minimum. Same rules at every strictness.
    func testNoBudgetOnlyStructuralValidity() {
        for strictness in [Strictness.flexible, .committed, .lockedIn] {
            let work = window("work", .focus, 540, 240, strictness, title: "Work")
            // Four windows covering 2 h of a 4 h Committed parent (was refused by the budget).
            let ws = [window("a", .creator, 540, 30, parent: "work"), window("b", .creator, 600, 30, parent: "work"),
                      window("c", .creator, 660, 30, parent: "work"), window("d", .creator, 720, 30, parent: "work")]
            for w in ws { XCTAssertEqual(PlanNesting.issues(of: w, inside: work, siblings: ws), [], "\(strictness) \(w.id)") }
            let long = window("long", .creator, 540, 200, parent: "work")
            XCTAssertEqual(PlanNesting.issues(of: long, inside: work, siblings: []), [], "a long window is the person's choice")
        }
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let a = window("a", .creator, 600, 30, parent: "work", title: "Creator")
        // Adjacent: fine. Overlapping: refused, naming the other window.
        XCTAssertEqual(PlanNesting.issues(of: window("adj", .creator, 630, 30, parent: "work"), inside: work, siblings: [a]), [])
        XCTAssertEqual(PlanNesting.issues(of: window("ov", .creator, 620, 30, parent: "work"), inside: work, siblings: [a]),
                       [.overlaps(otherID: "a", otherTitle: "Creator")])
        // Outside the parent, too short, not nestable.
        XCTAssertEqual(PlanNesting.issues(of: window("out", .creator, 770, 30, parent: "work"), inside: work, siblings: []), [.outsideParent])
        XCTAssertEqual(PlanNesting.issues(of: window("tiny", .creator, 600, 10, parent: "work"), inside: work, siblings: []),
                       [.tooShort(minimumMinutes: 15)])
        XCTAssertEqual(PlanNesting.minimumWindowMinutes, 15)
        XCTAssertEqual(PlanNesting.issues(of: window("g", .custom, 600, 30), inside: work, siblings: []), [.notNestable])
        // A window across midnight inside a parent across midnight (ARCHITECTURE A2 example 3).
        let late = window("late", .focus, 1260, 210, .committed, title: "Late build")   // 21:00–00:30
        XCTAssertEqual(PlanNesting.issues(of: window("m", .creator, 1430, 20, parent: "late"), inside: late, siblings: []), [])
        XCTAssertEqual(PlanNesting.Issue.tooShort(minimumMinutes: 15).message(parentTitle: "Work"),
                       "A window needs at least 15 min. Screen Time can't run a shorter one.")
    }

    // MARK: Scoped deltas (A2)

    func testWindowLiftsOnlyWhatItNamesAndUnrelatedRestrictionsRemain() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")   // 9:00–13:00
        let blocked: Set<PlanRestriction> = [.instagram, .tiktok, "messages", "youtube", "news"]
        let cw = PlanNestedWindow(window: window("cw", .creator, 660, 15, parent: "work"))   // 11:00–11:15
        XCTAssertEqual(cw.lifts, [.instagram, .tiktok])
        let during = PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: [cw], atMinute: 665)
        XCTAssertEqual(during, ["messages", "youtube", "news"], "Messages, YouTube and news stay as Work set them")
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: [cw], atMinute: 659), blocked)
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: [cw], atMinute: 675), blocked,
                       "11:15: restored")
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: [cw], atMinute: 800), [],
                       "outside the parent nothing applies")
        // A window naming something the parent doesn't block changes nothing (and the editor can say so).
        let onlyIG: Set<PlanRestriction> = ["messages", .instagram]
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: onlyIG, windows: [cw], atMinute: 665), ["messages"])
        XCTAssertEqual(PlanNesting.liftsWithoutEffect(cw, parentBlocked: onlyIG), [.tiktok])
        XCTAssertEqual(PlanNesting.scopeLine(parentTitle: "Work", liftNames: ["Instagram", "TikTok"], minutes: 15),
                       "Work's other blocks stay on. Only Instagram and TikTok change, for 15 min.")
    }

    func testTwoWindowsAndAdjacentWindowsEachLiftOnlyTheirOwn() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let blocked: Set<PlanRestriction> = [.instagram, .tiktok, "youtube", "messages"]
        let ig = PlanNestedWindow(window: window("ig", .creator, 600, 30, parent: "work"), lifts: [.instagram])       // 10:00–10:30
        let yt = PlanNestedWindow(window: window("yt", .creator, 630, 30, parent: "work"), lifts: ["youtube"])        // 10:30–11:00, adjacent
        let tt = PlanNestedWindow(window: window("tt", .creator, 720, 20, parent: "work"), lifts: [.tiktok])          // 12:00–12:20
        let all = [ig, yt, tt]
        XCTAssertEqual(PlanNesting.issues(of: yt.window, inside: work, siblings: all.map(\.window)), [], "adjacent windows are valid")
        func at(_ m: Int) -> Set<PlanRestriction> { PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: all, atMinute: m) }
        XCTAssertEqual(at(610), [.tiktok, "youtube", "messages"])
        XCTAssertEqual(at(629), [.tiktok, "youtube", "messages"])
        XCTAssertEqual(at(630), [.instagram, .tiktok, "messages"], "hand-off at 10:30: Instagram back on, YouTube off")
        XCTAssertEqual(at(700), blocked, "between windows the parent's full set applies")
        XCTAssertEqual(at(725), [.instagram, "youtube", "messages"])
        XCTAssertEqual(at(740), blocked)
    }

    func testRemovingAWindowRestoresTheParent() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let blocked: Set<PlanRestriction> = [.instagram, .tiktok, "messages"]
        let a = PlanNestedWindow(window: window("a", .creator, 600, 30, parent: "work"))
        let b = PlanNestedWindow(window: window("b", .creator, 700, 30, parent: "work"))
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: [a, b], atMinute: 610), ["messages"])
        let afterRemoval = [b]
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: afterRemoval, atMinute: 610), blocked)
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: afterRemoval, atMinute: 710), ["messages"])
        // A window of another parent never affects this one.
        let other = PlanNestedWindow(window: window("o", .creator, 600, 30, parent: "study"))
        XCTAssertEqual(PlanNesting.effectiveRestrictions(parent: work, parentBlocked: blocked, windows: [other], atMinute: 610), blocked)
    }

    // MARK: Edit timing

    func testEditTiming() {
        let work = window("work", .focus, 540, 240, .committed)
        var longer = work; longer.durationMinutes = 300
        var shorter = work; shorter.durationMinutes = 180
        XCTAssertEqual(PlanEditRules.timing(old: work, new: longer, isActiveNow: true), .now)
        XCTAssertEqual(PlanEditRules.timing(old: work, new: shorter, isActiveNow: true), .choice(waitSeconds: 60))
        XCTAssertEqual(PlanEditRules.timing(old: work, new: shorter, isActiveNow: false), .now)
        var locked = work; locked.strictness = .lockedIn
        var lockedShorter = shorter; lockedShorter.strictness = .lockedIn
        XCTAssertEqual(PlanEditRules.timing(old: locked, new: lockedShorter, isActiveNow: true), .fromNextOccurrence)
        var flex = work; flex.strictness = .flexible
        var flexShorter = shorter; flexShorter.strictness = .flexible
        XCTAssertEqual(PlanEditRules.timing(old: flex, new: flexShorter, isActiveNow: true), .now)
        var lowered = work; lowered.strictness = .flexible
        XCTAssertFalse(PlanEditRules.isTightening(old: work, new: lowered))
    }

    // MARK: Skip / rest

    func testSkipAllowances() {
        let start = at(9, 0)
        XCTAssertEqual(PlanSkipRules.canSkip(strictness: .committed, start: start, now: at(8, 15), skipsThisWeek: 0,
                                             calendar: cal, style: .twelveHour),
                       .allowed(note: "Committed · before 9:00 AM · 1 of 2 skips left this week"))
        XCTAssertFalse(PlanSkipRules.canSkip(strictness: .committed, start: start, now: at(8, 15), skipsThisWeek: 2,
                                             calendar: cal, style: .twelveHour).isAllowed)
        XCTAssertFalse(PlanSkipRules.canSkip(strictness: .flexible, start: start, now: at(9, 0), skipsThisWeek: 0,
                                             calendar: cal, style: .twelveHour).isAllowed, "never once started")
        XCTAssertFalse(PlanSkipRules.canSkip(strictness: .lockedIn, start: start, now: at(8, 0), skipsThisWeek: 0,
                                             calendar: cal, style: .twelveHour).isAllowed)
        XCTAssertTrue(PlanSkipRules.canSkip(strictness: .lockedIn, start: start, now: at(21, 0, day: 7), skipsThisWeek: 0,
                                            calendar: cal, style: .twelveHour).isAllowed)
        XCTAssertTrue(PlanSkipRules.canSkip(strictness: nil, start: start, now: at(8, 0), skipsThisWeek: 9,
                                            calendar: cal, style: .twelveHour).isAllowed)
    }

    func testRestDayPausesDeskFocusCreatorButNotSleepWake() {
        let cs = [window("w", .wake, 240, 15), window("s", .sleep, 1170, 510), window("d", .deskLock, 250, 15),
                  window("f", .focus, 250, 110), window("c", .creator, 360, 15), window("wl", .workLock, 540, 15)]
        XCTAssertEqual(PlanSkipRules.pausedByRestDay(cs).map(\.id), ["d", "f", "c", "wl"])
    }

    func testV12SkipPath() {
        var oneOff = PlanBuilder.commitment(for: WakeSchedule(hour: 6, minute: 0, days: []), sequenceMinutes: 15, locked: false)
        XCTAssertEqual(PlanSkipRules.v12Path(for: oneOff), .turnOffOneOff)
        oneOff.days = Weekday.weekdays
        XCTAssertEqual(PlanSkipRules.v12Path(for: oneOff), .needsEngineSupport)
        XCTAssertEqual(PlanSkipRules.v12Path(for: window("f", .focus, 0, 60)), .notAvailable)
    }

    func testExceptionLog() {
        var log = PlanExceptionLog()
        log.add(PlanException(kind: .skip(commitmentID: "A"), day: tue, createdAt: at(8, 0)))
        log.add(PlanException(kind: .skip(commitmentID: "A"), day: tue, createdAt: at(8, 1)))
        log.add(PlanException(kind: .restDay, day: sat, createdAt: at(8, 0)))
        XCTAssertEqual(log.entries.count, 2, "no duplicates")
        XCTAssertTrue(log.isSkipped("A", on: tue))
        XCTAssertTrue(log.isRestDay(sat))
        XCTAssertEqual(log.skipsInWeek(containing: sat, calendar: cal), 1)
        XCTAssertEqual(log.restDays, [sat])
        let data = try! JSONEncoder().encode(log)
        XCTAssertEqual(try! JSONDecoder().decode(PlanExceptionLog.self, from: data), log)
        log.remove(kind: .restDay, day: sat)
        XCTAssertFalse(log.isRestDay(sat))
        log.prune(before: DayStamp(year: 2027, month: 1, day: 30), calendar: cal)
        XCTAssertTrue(log.entries.isEmpty)
    }

    func testSkipFilterDropsOnlyFullySkippedOccurrences() {
        let w = wake(4, 0)
        let w2 = wake(4, 5)   // same profile, merges with w
        let desk = WakeSchedule(hour: 9, minute: 0, days: Weekday.weekdays, endMode: .desk)
        let settings = SequenceSettings()
        let occ = Planner.occurrences(for: [w, w2, desk], settings: settings, now: at(0, 0), calendar: cal, days: 2)
        XCTAssertEqual(PlanSkipFilter.apply(occ, log: PlanExceptionLog(), schedules: [w, w2, desk], calendar: cal), occ)

        var log = PlanExceptionLog()
        log.add(PlanException(kind: .skip(commitmentID: w.id.uuidString), day: tue, createdAt: at(0, 0)))
        let partly = PlanSkipFilter.apply(occ, log: log, schedules: [w, w2, desk], calendar: cal)
        XCTAssertEqual(partly.count, occ.count, "w2 still needs the merged sequence")

        log.add(PlanException(kind: .skip(commitmentID: w2.id.uuidString), day: tue, createdAt: at(0, 0)))
        let skipped = PlanSkipFilter.apply(occ, log: log, schedules: [w, w2, desk], calendar: cal)
        XCTAssertEqual(skipped.count, occ.count - 1)
        XCTAssertFalse(skipped.contains { !$0.deskLock && cal.isDate($0.start, inSameDayAs: at(4, 0)) })

        var rest = PlanExceptionLog()
        rest.add(PlanException(kind: .restDay, day: tue, createdAt: at(0, 0)))
        let rested = PlanSkipFilter.apply(occ, log: rest, schedules: [w, w2, desk], calendar: cal)
        XCTAssertFalse(rested.contains { $0.deskLock && cal.isDate($0.start, inSameDayAs: at(9, 0)) }, "Desk pauses")
        XCTAssertTrue(rested.contains { !$0.deskLock && cal.isDate($0.start, inSameDayAs: at(4, 0)) }, "Wake stays")
    }

    // MARK: Dial edits → existing engine calls

    func testMoveAlarmSavesNewTime() {
        let s = wake(4, 0)
        let c = PlanBuilder.commitment(for: s, sequenceMinutes: 15, locked: false)
        let moved = DialDrag.apply(c.dialItem, handle: .move, toMinute: 272)   // 4:32 → 4:30
        guard case .save(let out) = PlanEdit.outcome(commitment: c, handle: .move, moved: moved, schedule: s) else {
            return XCTFail("expected save")
        }
        XCTAssertEqual(out.hour, 4); XCTAssertEqual(out.minute, 30)
        XCTAssertEqual(out.id, s.id); XCTAssertEqual(out.days, s.days)
        XCTAssertEqual(PlanEdit.outcome(commitment: c, handle: .move, moved: c.dialItem, schedule: s), .unchanged)
        XCTAssertEqual(PlanEdit.outcome(commitment: c, handle: .end, moved: moved, schedule: s), .refused(.handleNotOffered))
        var locked = c; locked.isLocked = true
        XCTAssertEqual(PlanEdit.outcome(commitment: locked, handle: .move, moved: moved, schedule: s), .refused(.running))
    }

    func testSleepHandles() {
        let s = wake(4, 0, bed: ClockTime(hour: 20, minute: 0), mode: .recommended)
        let band = PlanBuilder.sleepBand(for: [s], sleepTargetMinutes: 480)!
        let moon = DialDrag.apply(band.dialItem, handle: .start, toMinute: 19 * 60 + 30)
        XCTAssertEqual(PlanEdit.outcome(commitment: band, handle: .start, moved: moon, schedule: s),
                       .manualBedtime(ClockTime(hour: 19, minute: 30), scheduleID: s.id))
        let tooLate = DialDrag.apply(band.dialItem, handle: .start, toMinute: 23 * 60)
        XCTAssertEqual(PlanEdit.outcome(commitment: band, handle: .start, moved: tooLate, schedule: s),
                       .refused(.sleepOutOfRange(minutes: 300)))
        let sun = DialDrag.apply(band.dialItem, handle: .end, toMinute: 5 * 60)
        guard case .save(let out) = PlanEdit.outcome(commitment: band, handle: .end, moved: sun, schedule: s) else {
            return XCTFail("expected save")
        }
        XCTAssertEqual(out.hour, 5)
        // Manual bedtime: the wake can't move outside 6–10 h.
        let manual = wake(4, 0, bed: ClockTime(hour: 20, minute: 0), mode: .manual)
        let mband = PlanBuilder.sleepBand(for: [manual], sleepTargetMinutes: 480)!
        let farSun = DialDrag.apply(mband.dialItem, handle: .end, toMinute: 7 * 60)
        XCTAssertEqual(PlanEdit.outcome(commitment: mband, handle: .end, moved: farSun, schedule: manual),
                       .refused(.sleepOutOfRange(minutes: 660)))
        XCTAssertEqual(PlanEdit.outcome(commitment: window("f", .focus, 0, 60), handle: .move,
                                        moved: window("f", .focus, 5, 60).dialItem, schedule: nil),
                       .refused(.notStoredInThisVersion))
    }

    // MARK: Create flow

    func testDraftMakesExistingScheduleShapes() {
        let wakeD = PlanDraft(type: .wake, name: "Wake", startMinute: 240, repeatRule: .weekdays)
        let ws = wakeD.makeSchedule()!
        XCTAssertEqual(ws.kind, .wake); XCTAssertEqual(ws.endMode, .wake); XCTAssertEqual(ws.label, "")
        XCTAssertEqual(ws.days, Weekday.weekdays); XCTAssertEqual(ws.alarmMode, .silent)
        let desk = PlanDraft(type: .deskLock, name: "Studio", startMinute: 250, repeatRule: .once).makeSchedule()!
        XCTAssertTrue(desk.isDesk); XCTAssertEqual(desk.kind, .work); XCTAssertEqual(desk.label, "Studio"); XCTAssertTrue(desk.isOneOff)
        let work = PlanDraft(type: .workLock, startMinute: 540, repeatRule: .daily).makeSchedule()!
        XCTAssertEqual(work.kind, .work); XCTAssertEqual(work.endMode, .wake)
        let sleep = PlanDraft(type: .sleep, startMinute: 19 * 60 + 30, durationMinutes: 510).makeSchedule()!
        XCTAssertEqual(sleep.hour, 4); XCTAssertEqual(sleep.bedtime, ClockTime(hour: 19, minute: 30))
        XCTAssertEqual(sleep.bedtimeMode, .manual)
        XCTAssertNil(PlanDraft(type: .sleep, startMinute: 0, durationMinutes: 120).makeSchedule())
        XCTAssertNil(PlanDraft(type: .focus, startMinute: 900, durationMinutes: 90).makeSchedule())
    }

    func testDraftIssues() {
        let gate = PlanFeatureGate()
        XCTAssertEqual(PlanDraft(type: .wake, startMinute: 240).issues(gate: gate), [])
        XCTAssertEqual(PlanDraft(type: .wake, startMinute: 240, repeatRule: .custom([])).issues(gate: gate), [.customDaysEmpty])
        XCTAssertEqual(PlanDraft(type: .sleep, startMinute: 0, durationMinutes: 120).issues(gate: gate), [.sleepOutOfRange(minutes: 120)])
        XCTAssertEqual(PlanDraft(type: .focus, startMinute: 900).issues(gate: gate), [.typeNotOffered, .notEnforcedYet])
        XCTAssertEqual(PlanDraft(type: .focus, startMinute: 900).issues(gate: PlanFeatureGate(focusCommitments: true)), [.notEnforcedYet])
        XCTAssertEqual(PlanRepeat(days: Weekday.weekdays), .weekdays)
        XCTAssertEqual(PlanRepeat(days: []), .once)
        XCTAssertEqual(PlanRepeat(days: [.monday]), .custom([.monday]))
    }

    func testConfirmSummaryUsesGlossaryAlarmCopy() {
        let d = PlanDraft(type: .wake, startMinute: 240, repeatRule: .weekdays)
        let s = d.summary(style: .twelveHour, sequenceMinutes: 15, intervalSeconds: 5)
        XCTAssertEqual(s.eyebrow, "Wake · Weekdays")
        XCTAssertEqual(s.time, "4:00 AM")
        XCTAssertEqual(s.lines, ["Alarm 4:00 AM, Monday to Friday.",
                                 "Pulses every 5 s for up to 15 min (until 4:15).",
                                 "If you don't hold I'M UP, the morning is recorded as missed."])
        XCTAssertEqual(s.footnote, "Recurring · edit any time in Plan")
        let r = PlanDraft(type: .focus, name: "Reading", startMinute: 900, durationMinutes: 90, repeatRule: .weekdays)
            .summary(style: .twelveHour, sequenceMinutes: 15, intervalSeconds: 5)
        XCTAssertEqual(r.eyebrow, "Reading · Weekdays")
        XCTAssertEqual(r.time, "3:00–4:30")
        XCTAssertEqual(r.lines.first, "Governs 3:00 PM–4:30 PM, Monday to Friday.")
        XCTAssertTrue(r.lines.contains("Preview only. This commitment type isn't enforced yet."))
        XCTAssertTrue(s.lines.allSatisfy { !$0.contains("!") })
    }

    func testDrawingFitLineAndArc() {
        let work = window("work", .focus, 540, 240, .committed, title: "Work")
        let review = window("rev", .custom, 18 * 60 + 45, 10, title: "Evening review")
        XCTAssertEqual(PlanDrawing.fitLine(start: 900, duration: 90, among: [work, review], style: .twelveHour),
                       "Fits between Work (ends 1:00 PM) and Evening review (6:45 PM). Nothing overlaps.")
        XCTAssertEqual(PlanDrawing.fitLine(start: 720, duration: 90, among: [work, review], style: .twelveHour),
                       "Overlaps Work (9:00 AM–1:00 PM).")
        let a = PlanDrawing.arc(from: 901, to: 989)
        XCTAssertEqual(a.start, 900); XCTAssertEqual(a.duration, 90)
        XCTAssertEqual(PlanDrawing.arc(from: 900, to: 899).duration, 5)
    }
}
