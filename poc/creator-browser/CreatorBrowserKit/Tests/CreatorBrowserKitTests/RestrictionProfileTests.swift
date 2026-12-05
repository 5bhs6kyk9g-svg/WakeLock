import XCTest
@testable import CreatorBrowserKit

final class RestrictionProfileTests: XCTestCase {
    private var set: RuleSet!
    private var calendar: Calendar!

    override func setUpWithError() throws {
        set = try RuleSet.bundled()
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        calendar = c
    }

    private func policy(_ preset: RestrictionProfile.Preset, _ platform: Platform) throws -> ProfiledRoutePolicy {
        let profile = RestrictionProfile.preset(preset)
        return ProfiledRoutePolicy(rules: try XCTUnwrap(set.rules(for: platform)),
                                   restrictions: try XCTUnwrap(profile.restrictions(for: platform)))
    }

    private func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0) -> Date {
        calendar.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    // MARK: Route mapping

    func testPublishOnlyInstagram() throws {
        let p = try policy(.publishOnly, .instagram)
        XCTAssertEqual(p.landingPath, "/create/select/", "inbox is off, so the composer becomes the landing page")
        XCTAssertEqual(p.decide(path: "/create/details/").action, .allow)
        let inbox = p.decide(path: "/direct/inbox/")
        XCTAssertEqual(inbox.action, .redirect)
        XCTAssertEqual(inbox.ruleID, "profile.messages")
        XCTAssertEqual(inbox.redirectPath, "/create/select/")
        XCTAssertEqual(p.decide(path: "/p/abc/").action, .redirect)
        XCTAssertEqual(p.decide(path: "/accounts/activity/").action, .redirect)
        XCTAssertEqual(p.decide(path: "/someone/").action, .redirect)
        // Feeds still redirect, now to the profile's landing page.
        XCTAssertEqual(p.decide(path: "/reels/").redirectPath, "/create/select/")
        // Login and settings are never restricted.
        XCTAssertEqual(p.decide(path: "/accounts/login/").action, .allow)
        XCTAssertEqual(p.decide(path: "/challenge/x/").action, .allow)
        XCTAssertEqual(p.decide(path: "/accounts/edit/").action, .allow)
        XCTAssertEqual(p.shortcuts.map(\.id), ["create", "settings"])
    }

    func testMessagesOnlyTikTokLandsOnMessages() throws {
        let p = try policy(.messagesOnly, .tiktok)
        XCTAssertEqual(p.landingPath, "/messages")
        XCTAssertEqual(p.decide(path: "/tiktokstudio/upload").action, .redirect)
        XCTAssertEqual(p.decide(path: "/tiktokstudio/comment").ruleID, "profile.comments")
        XCTAssertEqual(p.decide(path: "/@friend/video/1").action, .allow)
    }

    func testCommentsSwitchOpensStudioCommentsAndSingleItems() throws {
        var r = PlatformRestrictions(surfaces: [.comments])
        var p = ProfiledRoutePolicy(rules: try XCTUnwrap(set.rules(for: .tiktok)), restrictions: r)
        XCTAssertEqual(p.decide(path: "/tiktokstudio/comment").action, .allow)
        XCTAssertEqual(p.decide(path: "/tiktokstudio/content").action, .redirect)
        r.surfaces = [.sharedItems]
        p = ProfiledRoutePolicy(rules: try XCTUnwrap(set.rules(for: .instagram)), restrictions: r)
        XCTAssertEqual(p.decide(path: "/p/x/").action, .allow)
        XCTAssertNil(p.landingPath, "shared items alone leave nowhere to land")
    }

    func testProfileNeverLoosensTheBaseRules() throws {
        let p = try policy(.full, .instagram)
        for path in ["/", "/reels/", "/explore/", "/stories/x/1/", "/brand-new-surface/x/y/"] {
            XCTAssertNotEqual(p.decide(path: path).action, .allow, path)
        }
        let blocked = p.decide(url: URL(string: "https://accounts.google.com/o/oauth2")!, isMainFrame: true)
        XCTAssertEqual(blocked.action, .block)
    }

    func testPlatformSwitchedOff() throws {
        var profile = RestrictionProfile.preset(.creator)
        profile.platforms[.tiktok]?.enabled = false
        let p = ProfiledRoutePolicy(rules: try XCTUnwrap(set.rules(for: .tiktok)),
                                    restrictions: try XCTUnwrap(profile.restrictions(for: .tiktok)))
        XCTAssertEqual(p.decide(path: "/tiktokstudio/upload").ruleID, "profile.platform-off")
        XCTAssertEqual(p.decide(path: "/login").action, .allow, "sign-in/out still works")
        XCTAssertEqual(profile.access(for: .tiktok, at: Date(), calendar: calendar), .platformOff)
    }

    func testPresetsValidateAgainstBundledRules() {
        for preset in RestrictionProfile.Preset.allCases {
            XCTAssertEqual(RestrictionProfile.preset(preset).validate(against: set), [], preset.rawValue)
        }
    }

    func testValidationCatchesBadProfiles() {
        var p = RestrictionProfile.preset(.creator)
        p.platforms[.instagram] = PlatformRestrictions(surfaces: [.sharedItems])
        p.windows = [TimeWindow(weekdays: [8], start: 600, end: 600)]
        p.sessionCap = 3600
        p.dailyCap = 600
        let problems = p.validate(against: set)
        XCTAssertTrue(problems.contains { $0.contains("no allowed page") })
        XCTAssertTrue(problems.contains { $0.contains("zero length") })
        XCTAssertTrue(problems.contains { $0.contains("weekday") })
        XCTAssertTrue(problems.contains { $0.contains("sessionCap exceeds dailyCap") })
    }

    func testProfileRoundTripsThroughJSONWithReadableKeys() throws {
        var p = RestrictionProfile.preset(.creator)
        p.windows = [TimeWindow(weekdays: [1, 2, 3, 4, 5], hour: 18, durationMinutes: 30)]
        let data = try JSONEncoder().encode(p)
        XCTAssertEqual(try JSONDecoder().decode(RestrictionProfile.self, from: data), p)
        let text = String(decoding: data, as: UTF8.self)
        XCTAssertTrue(text.contains("\"instagram\""), text)
    }

    // MARK: Time windows and caps

    func testWindowOpenAndClosed() {
        var p = RestrictionProfile.preset(.creator)
        p.sessionCap = nil
        p.windows = [TimeWindow(weekdays: [1, 2, 3, 4, 5], hour: 18, durationMinutes: 30)]
        // Fri 4 Dec 2026, 18:10 local → open until 18:30.
        XCTAssertEqual(p.access(for: .instagram, at: date(2026, 12, 4, 18, 10), calendar: calendar),
                       .open(until: date(2026, 12, 4, 18, 30)))
        // Fri 18:30 → closed; next is Monday 18:00.
        XCTAssertEqual(p.access(for: .instagram, at: date(2026, 12, 4, 18, 30), calendar: calendar),
                       .outsideWindow(nextOpen: date(2026, 12, 7, 18, 0)))
        // Sat → closed.
        XCTAssertEqual(p.access(for: .instagram, at: date(2026, 12, 5, 18, 10), calendar: calendar),
                       .outsideWindow(nextOpen: date(2026, 12, 7, 18, 0)))
    }

    func testWindowAcrossMidnight() {
        var p = RestrictionProfile.preset(.creator)
        p.sessionCap = nil
        p.windows = [TimeWindow(weekdays: [5], start: 23 * 60, end: 30)] // Fri 23:00–00:30
        XCTAssertEqual(p.access(for: .instagram, at: date(2026, 12, 4, 23, 15), calendar: calendar),
                       .open(until: date(2026, 12, 5, 0, 30)))
        XCTAssertEqual(p.access(for: .instagram, at: date(2026, 12, 5, 0, 10), calendar: calendar),
                       .open(until: date(2026, 12, 5, 0, 30)), "Saturday 00:10 belongs to Friday's window")
        if case .open = p.access(for: .instagram, at: date(2026, 12, 6, 0, 10), calendar: calendar) {
            XCTFail("Sunday 00:10 is not in Friday's window")
        }
    }

    func testCapsPickTheEarliestEnd() {
        var p = RestrictionProfile.preset(.creator)
        p.windows = [TimeWindow(hour: 18, durationMinutes: 60)]
        p.sessionCap = 15 * 60
        p.dailyCap = 20 * 60
        let now = date(2026, 12, 4, 18, 0)
        XCTAssertEqual(p.access(for: .instagram, at: now, calendar: calendar),
                       .open(until: now.addingTimeInterval(15 * 60)))
        XCTAssertEqual(p.access(for: .instagram, at: now, calendar: calendar, usedToday: 10 * 60),
                       .open(until: now.addingTimeInterval(10 * 60)))
        XCTAssertEqual(p.access(for: .instagram, at: now, calendar: calendar, usedToday: 20 * 60), .dailyCapReached)
    }

    func testCooldown() {
        var p = RestrictionProfile.preset(.creator)
        p.cooldown = 3600
        let end = date(2026, 12, 4, 12, 0)
        XCTAssertEqual(p.access(for: .instagram, at: end.addingTimeInterval(600), calendar: calendar, lastSessionEnd: end),
                       .coolingDown(until: end.addingTimeInterval(3600)))
        if case .coolingDown = p.access(for: .instagram, at: end.addingTimeInterval(3600), calendar: calendar, lastSessionEnd: end) {
            XCTFail("cooldown should be over")
        }
    }
}
