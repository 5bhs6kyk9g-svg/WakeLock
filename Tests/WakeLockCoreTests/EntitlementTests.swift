import XCTest
@testable import WakeLockCore

final class EntitlementTests: XCTestCase {
    func cal(_ tz: String = "America/New_York") -> Calendar {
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

    func resolve(owned: Bool = false, start: Date?, now: Date, _ c: Calendar) -> EntitlementState {
        EntitlementState.resolve(lifetimeOwned: owned, trialStart: start, now: now, calendar: c)
    }

    func testLifetimeWinsOverEverything() {
        let c = cal()
        let now = date("2026-12-02 07:00:00", c)
        XCTAssertEqual(resolve(owned: true, start: nil, now: now, c), .unlocked)
        XCTAssertEqual(resolve(owned: true, start: date("2026-01-01 07:00:00", c), now: now, c), .unlocked)
        XCTAssertEqual(resolve(owned: true, start: now, now: now, c), .unlocked)
    }

    func testNoTrialStarted() {
        let c = cal()
        let state = resolve(start: nil, now: date("2026-12-02 07:00:00", c), c)
        XCTAssertEqual(state, .trialAvailable)
        XCTAssertFalse(state.allowsArmingNewMornings)
    }

    func testTrialDayCounting() {
        let c = cal()
        let start = date("2026-12-01 06:30:00", c)
        let endsAt = date("2026-12-08 06:30:00", c)
        XCTAssertEqual(resolve(start: start, now: start, c), .trial(daysLeft: 7, endsAt: endsAt))
        XCTAssertEqual(resolve(start: start, now: date("2026-12-01 23:59:00", c), c).trialDaysLeft, 7)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-02 06:30:00", c), c).trialDaysLeft, 6)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-05 12:00:00", c), c).trialDaysLeft, 3)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-08 06:29:59", c), c).trialDaysLeft, 1)
    }

    func testBoundaryIsExclusive() {
        let c = cal()
        let start = date("2026-12-01 06:30:00", c)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-08 06:29:59", c), c).trialDaysLeft, 1)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-08 06:30:00", c), c), .expired)
    }

    func testExpiredLongAfter() {
        let c = cal()
        let state = resolve(start: date("2026-01-01 07:00:00", c), now: date("2026-12-02 07:00:00", c), c)
        XCTAssertEqual(state, .expired)
        XCTAssertFalse(state.allowsArmingNewMornings)
    }

    func testSpringForwardKeepsWallClockEnd() {
        // US DST starts Sunday 8 Mar 2026 (a 23-hour day).
        let c = cal()
        let start = date("2026-03-05 07:00:00", c)
        let endsAt = date("2026-03-12 07:00:00", c)
        XCTAssertEqual(endsAt.timeIntervalSince(start), 7 * 86_400 - 3_600)
        XCTAssertEqual(resolve(start: start, now: date("2026-03-09 07:00:00", c), c).trialDaysLeft, 3)
        XCTAssertEqual(resolve(start: start, now: date("2026-03-12 06:59:00", c), c),
                       .trial(daysLeft: 1, endsAt: endsAt))
        XCTAssertEqual(resolve(start: start, now: endsAt, c), .expired)
    }

    func testFallBackKeepsWallClockEnd() {
        // US DST ends Sunday 1 Nov 2026 (a 25-hour day).
        let c = cal()
        let start = date("2026-10-29 07:00:00", c)
        let endsAt = date("2026-11-05 07:00:00", c)
        XCTAssertEqual(endsAt.timeIntervalSince(start), 7 * 86_400 + 3_600)
        XCTAssertEqual(resolve(start: start, now: date("2026-11-01 06:59:00", c), c).trialDaysLeft, 5)
        XCTAssertEqual(resolve(start: start, now: date("2026-11-01 07:00:00", c), c).trialDaysLeft, 4)
        // Under fixed 24 h arithmetic this would already be expired; it is not.
        XCTAssertEqual(resolve(start: start, now: date("2026-11-05 06:30:00", c), c).trialDaysLeft, 1)
        XCTAssertEqual(resolve(start: start, now: endsAt, c), .expired)
    }

    func testClockSetBackwardsIsDayZeroNeverNegative() {
        let c = cal()
        let now = date("2026-12-02 07:00:00", c)
        let futureStart = date("2026-12-20 07:00:00", c)
        let state = resolve(start: futureStart, now: now, c)
        XCTAssertEqual(state, .trial(daysLeft: 7, endsAt: date("2026-12-09 07:00:00", c)))
        XCTAssertTrue(state.allowsArmingNewMornings)
    }

    func testCustomTrialLengthAndClamp() {
        let c = cal()
        let start = date("2026-12-01 07:00:00", c)
        XCTAssertEqual(EntitlementState.resolve(lifetimeOwned: false, trialStart: start,
                                                now: start, trialDays: 14, calendar: c).trialDaysLeft, 14)
        // A zero or negative length is treated as one day, never as instantly expired or negative.
        XCTAssertEqual(EntitlementState.resolve(lifetimeOwned: false, trialStart: start,
                                                now: start, trialDays: 0, calendar: c).trialDaysLeft, 1)
    }

    func testOnlyArmingNewMorningsIsEverGated() {
        let all: [EntitlementState] = [.unlocked, .trial(daysLeft: 3, endsAt: Date()), .trialAvailable, .expired]
        for state in all {
            for action in GatedAction.allCases where action != .armNewMorning {
                XCTAssertTrue(EntitlementGate.allows(action, in: state), "\(action) blocked in \(state)")
            }
        }
        XCTAssertTrue(EntitlementGate.allows(.armNewMorning, in: .unlocked))
        XCTAssertTrue(EntitlementGate.allows(.armNewMorning, in: .trial(daysLeft: 1, endsAt: Date())))
        XCTAssertFalse(EntitlementGate.allows(.armNewMorning, in: .expired))
        XCTAssertFalse(EntitlementGate.allows(.armNewMorning, in: .trialAvailable))
    }

    func testCodableRoundTrip() throws {
        let states: [EntitlementState] = [.unlocked, .trialAvailable, .expired,
                                          .trial(daysLeft: 4, endsAt: Date(timeIntervalSince1970: 1_800_000_000))]
        let data = try JSONEncoder().encode(states)
        XCTAssertEqual(try JSONDecoder().decode([EntitlementState].self, from: data), states)
    }
}
