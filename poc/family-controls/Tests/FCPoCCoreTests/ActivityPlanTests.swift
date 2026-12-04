import XCTest
@testable import FCPoCCore

final class ActivityPlanTests: XCTestCase {
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    func testNamingRoundTrip() {
        XCTAssertEqual(ActivityNaming.parse(ActivityNaming.parentActivity("work")), .parent(id: "work"))
        XCTAssertEqual(ActivityNaming.parse(ActivityNaming.exceptionActivity("creator")), .exception(id: "creator"))
        XCTAssertEqual(ActivityNaming.parse(ActivityNaming.dummyActivity(17)), .dummy(index: 17))
        XCTAssertNil(ActivityNaming.parse("wakelock.bed.w2-2200-0600"), "never touch the production bedtime activities")
        XCTAssertNil(ActivityNaming.parse("poc.c."))
        XCTAssertEqual(ActivityNaming.storeName(parent: "work"), "poc.c.work")
    }

    func testMinimumInterval() {
        let ok = WindowInterval(start: t0, end: t0.addingTimeInterval(15 * 60))
        let short = WindowInterval(start: t0, end: t0.addingTimeInterval(14 * 60))
        XCTAssertEqual(ScheduleRules.issues(for: ok, alreadyMonitored: 0), [])
        XCTAssertEqual(ScheduleRules.issues(for: short, alreadyMonitored: 0), [.shorterThanMinimum(minutes: 14)])
        XCTAssertEqual(ScheduleRules.issues(for: WindowInterval(start: t0, end: t0), alreadyMonitored: 0), [.endsBeforeStart])
    }

    func testActivityBudget() {
        let ok = WindowInterval(start: t0, end: t0.addingTimeInterval(3600))
        XCTAssertEqual(ScheduleRules.issues(for: ok, alreadyMonitored: 19), [])
        XCTAssertEqual(ScheduleRules.issues(for: ok, alreadyMonitored: 20), [.overActivityBudget(count: 21, limit: 20)])
    }

    func testWallClockComponentsFollowCalendarTimeZone() {
        var syd = Calendar(identifier: .gregorian); syd.timeZone = TimeZone(identifier: "Australia/Sydney")!
        var la = Calendar(identifier: .gregorian); la.timeZone = TimeZone(identifier: "America/Los_Angeles")!
        let a = ScheduleRules.dailyComponents(t0, calendar: syd)
        let b = ScheduleRules.dailyComponents(t0, calendar: la)
        XCTAssertNotEqual(a.hour, b.hour, "same instant, different wall clock: schedules are wall-clock based")
        let one = ScheduleRules.oneOffComponents(t0, calendar: syd)
        XCTAssertEqual(syd.date(from: one), t0)
    }

    func testAuthorizationTransitions() {
        XCTAssertEqual(AuthorizationRules.transition(from: nil, to: .approved), .unchanged)
        XCTAssertEqual(AuthorizationRules.transition(from: .notDetermined, to: .approved), .granted)
        XCTAssertEqual(AuthorizationRules.transition(from: .approved, to: .notDetermined), .revoked)
        XCTAssertEqual(AuthorizationRules.transition(from: .approved, to: .denied), .revoked)
        XCTAssertEqual(AuthorizationRules.transition(from: .notDetermined, to: .denied), .denied)
        XCTAssertEqual(AuthorizationRules.transition(from: .approved, to: .approved), .unchanged)
    }
}
