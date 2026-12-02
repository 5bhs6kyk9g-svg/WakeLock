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

    func testDefaultTrialIsThreeDays() {
        XCTAssertEqual(EntitlementState.defaultTrialDays, 3)
    }

    /// Boundaries at 0, 1, 2 and 3 days after the start.
    func testTrialDayCounting() {
        let c = cal()
        let start = date("2026-12-01 06:30:00", c)
        let endsAt = date("2026-12-04 06:30:00", c)
        // Day 0
        XCTAssertEqual(resolve(start: start, now: start, c), .trial(daysLeft: 3, endsAt: endsAt))
        XCTAssertEqual(resolve(start: start, now: date("2026-12-01 23:59:00", c), c).trialDaysLeft, 3)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-02 06:29:59", c), c).trialDaysLeft, 3)
        // Day 1
        XCTAssertEqual(resolve(start: start, now: date("2026-12-02 06:30:00", c), c).trialDaysLeft, 2)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-03 06:29:59", c), c).trialDaysLeft, 2)
        // Day 2
        XCTAssertEqual(resolve(start: start, now: date("2026-12-03 06:30:00", c), c).trialDaysLeft, 1)
        XCTAssertEqual(resolve(start: start, now: date("2026-12-04 06:29:59", c), c).trialDaysLeft, 1)
        // Day 3
        XCTAssertEqual(resolve(start: start, now: endsAt, c), .expired)
    }

    func testBoundaryIsExclusive() {
        let c = cal()
        let start = date("2026-12-01 06:30:00", c)
        XCTAssertTrue(resolve(start: start, now: date("2026-12-04 06:29:59", c), c).allowsArmingNewMornings)
        let ended = resolve(start: start, now: date("2026-12-04 06:30:00", c), c)
        XCTAssertEqual(ended, .expired)
        XCTAssertFalse(ended.allowsArmingNewMornings)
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
        let start = date("2026-03-07 07:00:00", c)
        let endsAt = date("2026-03-10 07:00:00", c)
        XCTAssertEqual(endsAt.timeIntervalSince(start), 3 * 86_400 - 3_600)
        XCTAssertEqual(resolve(start: start, now: date("2026-03-08 07:00:00", c), c).trialDaysLeft, 2)
        XCTAssertEqual(resolve(start: start, now: date("2026-03-10 06:59:00", c), c),
                       .trial(daysLeft: 1, endsAt: endsAt))
        XCTAssertEqual(resolve(start: start, now: endsAt, c), .expired)
    }

    func testFallBackKeepsWallClockEnd() {
        // US DST ends Sunday 1 Nov 2026 (a 25-hour day).
        let c = cal()
        let start = date("2026-10-31 07:00:00", c)
        let endsAt = date("2026-11-03 07:00:00", c)
        XCTAssertEqual(endsAt.timeIntervalSince(start), 3 * 86_400 + 3_600)
        XCTAssertEqual(resolve(start: start, now: date("2026-11-01 06:59:00", c), c).trialDaysLeft, 3)
        XCTAssertEqual(resolve(start: start, now: date("2026-11-01 07:00:00", c), c).trialDaysLeft, 2)
        // Under fixed 24 h arithmetic this would already be expired; it is not.
        XCTAssertEqual(resolve(start: start, now: date("2026-11-03 06:30:00", c), c).trialDaysLeft, 1)
        XCTAssertEqual(resolve(start: start, now: endsAt, c), .expired)
    }

    func testClockSetBackwardsIsDayZeroNeverNegative() {
        let c = cal()
        let now = date("2026-12-02 07:00:00", c)
        let futureStart = date("2026-12-20 07:00:00", c)
        let state = resolve(start: futureStart, now: now, c)
        XCTAssertEqual(state, .trial(daysLeft: 3, endsAt: date("2026-12-05 07:00:00", c)))
        XCTAssertTrue(state.allowsArmingNewMornings)
        XCTAssertEqual(state.trialLabel(now: now, calendar: c), "Trial · 3 days left")
    }

    func testClockSetBackwardsDuringTrialNeverAddsDays() {
        // Trial started at 06:30 on 1 Dec; the customer winds the clock back to 30 Nov.
        let c = cal()
        let start = date("2026-12-01 06:30:00", c)
        let state = resolve(start: start, now: date("2026-11-30 06:30:00", c), c)
        XCTAssertEqual(state.trialDaysLeft, 3)
        XCTAssertLessThanOrEqual(state.trialDaysLeft ?? 0, EntitlementState.defaultTrialDays)
    }

    func testTrialLabel() {
        let c = cal()
        let start = date("2026-12-01 06:30:00", c)
        func label(_ s: String) -> String? {
            let now = date(s, c)
            return resolve(start: start, now: now, c).trialLabel(now: now, calendar: c)
        }
        XCTAssertEqual(label("2026-12-01 06:30:00"), "Trial · 3 days left")
        XCTAssertEqual(label("2026-12-02 06:30:00"), "Trial · 2 days left")
        XCTAssertEqual(label("2026-12-03 06:30:00"), "Trial · 1 day left")
        XCTAssertEqual(label("2026-12-03 23:59:00"), "Trial · 1 day left")
        XCTAssertEqual(label("2026-12-04 00:00:00"), "Trial · ends today")
        XCTAssertEqual(label("2026-12-04 06:29:59"), "Trial · ends today")
        XCTAssertNil(label("2026-12-04 06:30:00"))
        XCTAssertNil(EntitlementState.unlocked.trialLabel(now: start, calendar: c))
        XCTAssertNil(EntitlementState.trialAvailable.trialLabel(now: start, calendar: c))
        XCTAssertNil(EntitlementState.expired.trialLabel(now: start, calendar: c))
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
        let all: [EntitlementState] = [.unlocked, .trial(daysLeft: 2, endsAt: Date()), .trialAvailable, .expired]
        for state in all {
            for action in GatedAction.allCases where action != .armNewMorning {
                XCTAssertTrue(EntitlementGate.allows(action, in: state), "\(action) blocked in \(state)")
            }
        }
        XCTAssertTrue(EntitlementGate.allows(.armNewMorning, in: .unlocked))
        // Expiry never stops a running morning, I'M UP, Emergency disarm, the test alarm or settings.
        for action: GatedAction in [.keepRunningMorning, .keepArmedMorning, .imUp, .emergencyDisarm,
                                    .testAlarm, .readSettings, .editSettings] {
            XCTAssertTrue(EntitlementGate.allows(action, in: .expired), "\(action) blocked after expiry")
        }
        XCTAssertTrue(EntitlementGate.allows(.armNewMorning, in: .trial(daysLeft: 1, endsAt: Date())))
        XCTAssertFalse(EntitlementGate.allows(.armNewMorning, in: .expired))
        XCTAssertFalse(EntitlementGate.allows(.armNewMorning, in: .trialAvailable))
    }

    func testCodableRoundTrip() throws {
        let states: [EntitlementState] = [.unlocked, .trialAvailable, .expired,
                                          .trial(daysLeft: 2, endsAt: Date(timeIntervalSince1970: 1_800_000_000))]
        let data = try JSONEncoder().encode(states)
        XCTAssertEqual(try JSONDecoder().decode([EntitlementState].self, from: data), states)
    }
}
