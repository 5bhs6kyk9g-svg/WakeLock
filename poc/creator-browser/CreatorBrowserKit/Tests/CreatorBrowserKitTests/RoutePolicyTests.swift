import XCTest
@testable import CreatorBrowserKit

final class RoutePolicyTests: XCTestCase {
    private var instagram: RoutePolicy!
    private var tiktok: RoutePolicy!

    override func setUpWithError() throws {
        let set = try RuleSet.bundled()
        instagram = RoutePolicy(rules: try XCTUnwrap(set.rules(for: .instagram)))
        tiktok = RoutePolicy(rules: try XCTUnwrap(set.rules(for: .tiktok)))
    }

    private func assertURL(_ policy: RoutePolicy, _ string: String,
                           _ action: RouteAction, _ category: RouteCategory,
                           mainFrame: Bool = true, file: StaticString = #filePath, line: UInt = #line) {
        guard let url = URL(string: string) else {
            return XCTFail("bad URL \(string)", file: file, line: line)
        }
        let d = policy.decide(url: url, isMainFrame: mainFrame)
        XCTAssertEqual(d.action, action, "\(string) → \(d.ruleID)", file: file, line: line)
        XCTAssertEqual(d.category, category, "\(string) → \(d.ruleID)", file: file, line: line)
    }

    // MARK: Instagram

    func testInstagramFeedSurfacesRedirect() {
        let cases: [(String, RouteCategory)] = [
            ("https://www.instagram.com/", .feed),
            ("https://www.instagram.com", .feed),
            ("https://instagram.com/?utm_source=ig_web", .feed),
            ("https://www.instagram.com/explore/", .explore),
            ("https://www.instagram.com/explore/search/", .explore),
            ("https://www.instagram.com/explore/tags/cats/", .explore),
            ("https://www.instagram.com/explore/people/", .explore),
            ("https://www.instagram.com/reels/", .reels),
            ("https://www.instagram.com/reels/C1a2b3/", .reels),
            ("https://www.instagram.com/stories/someone/123/", .stories),
            ("https://www.instagram.com/someone/live/", .live),
            ("https://WWW.INSTAGRAM.COM/EXPLORE/", .explore),
            ("https://www.instagram.com//explore//", .explore),
            ("https://www.instagram.com/direct/../explore/", .explore),
        ]
        for (url, category) in cases {
            assertURL(instagram, url, .redirect, category)
        }
    }

    func testInstagramCreatorSurfacesAllowed() {
        let cases: [(String, RouteCategory)] = [
            ("https://www.instagram.com/direct/inbox/", .inbox),
            ("https://www.instagram.com/direct/t/1234567890/", .inbox),
            ("https://www.instagram.com/direct/new/", .inbox),
            ("https://www.instagram.com/create/select/", .create),
            ("https://www.instagram.com/create/details/", .create),
            ("https://www.instagram.com/accounts/activity/", .notifications),
            ("https://www.instagram.com/accounts/edit/", .settings),
            ("https://www.instagram.com/my.handle/", .profile),
            ("https://www.instagram.com/my_handle", .profile),
            ("https://www.instagram.com/my.handle/reels/", .profile),
            ("https://www.instagram.com/my.handle/tagged/", .profile),
            ("https://www.instagram.com/my.handle/saved/all-posts/", .profile),
            ("https://www.instagram.com/p/C1a2b3/", .singleItem),
            ("https://www.instagram.com/reel/C1a2b3/", .singleItem),
            ("https://accountscenter.instagram.com/password_and_security/", .settings),
        ]
        for (url, category) in cases {
            assertURL(instagram, url, .allow, category)
        }
    }

    func testInstagramAuthPagesAllowed() {
        for url in [
            "https://www.instagram.com/accounts/login/",
            "https://www.instagram.com/accounts/login/?next=%2Fdirect%2Finbox%2F",
            "https://www.instagram.com/accounts/login/two_factor/?next=%2F",
            "https://www.instagram.com/accounts/onetap/?next=%2F",
            "https://www.instagram.com/challenge/AbC/xyz/",
            "https://www.instagram.com/accounts/password/reset/",
        ] {
            assertURL(instagram, url, .allow, .auth)
        }
    }

    func testInstagramReservedSegmentsAreNotProfiles() {
        // A path under a reserved first segment that no rule covers must fail closed,
        // not be mistaken for /<username>.
        assertURL(instagram, "https://www.instagram.com/threads/", .redirect, .unknown)
        assertURL(instagram, "https://www.instagram.com/explore", .redirect, .explore)
        assertURL(instagram, "https://www.instagram.com/p/", .redirect, .unknown)
        assertURL(instagram, "https://www.instagram.com/legal/privacy/", .redirect, .unknown)
    }

    func testInstagramUnknownDeepPathFailsClosed() {
        assertURL(instagram, "https://www.instagram.com/someone/some/new/surface/", .redirect, .unknown)
    }

    // MARK: TikTok

    func testTikTokFeedSurfacesRedirect() {
        let cases: [(String, RouteCategory)] = [
            ("https://www.tiktok.com/", .forYou),
            ("https://www.tiktok.com/foryou", .forYou),
            ("https://www.tiktok.com/foryou?lang=en", .forYou),
            ("https://www.tiktok.com/following", .forYou),
            ("https://www.tiktok.com/friends", .forYou),
            ("https://www.tiktok.com/explore", .explore),
            ("https://www.tiktok.com/discover/cats", .explore),
            ("https://www.tiktok.com/tag/cats", .explore),
            ("https://www.tiktok.com/live", .live),
            ("https://www.tiktok.com/@someone/live", .live),
            ("https://www.tiktok.com/search?q=cats", .search),
            ("https://m.tiktok.com/foryou", .forYou),
        ]
        for (url, category) in cases {
            assertURL(tiktok, url, .redirect, category)
        }
    }

    func testTikTokCreatorSurfacesAllowed() {
        let cases: [(String, RouteCategory)] = [
            ("https://www.tiktok.com/tiktokstudio/upload?from=webapp", .create),
            ("https://www.tiktok.com/tiktokstudio/upload", .create),
            ("https://www.tiktok.com/upload?lang=en", .create),
            ("https://www.tiktok.com/tiktokstudio/content", .manage),
            ("https://www.tiktok.com/tiktokstudio/comment", .manage),
            ("https://www.tiktok.com/messages", .inbox),
            ("https://www.tiktok.com/login", .auth),
            ("https://www.tiktok.com/login/phone-or-email/email", .auth),
            ("https://www.tiktok.com/@My.Handle", .profile),
            ("https://www.tiktok.com/@my.handle/video/7300000000000000000", .singleItem),
            ("https://vm.tiktok.com/ZMabc123/", .singleItem),
            ("https://www.tiktok.com/setting", .settings),
        ]
        for (url, category) in cases {
            assertURL(tiktok, url, .allow, category)
        }
    }

    func testTikTokUnknownFailsClosed() {
        assertURL(tiktok, "https://www.tiktok.com/shop", .redirect, .unknown)
        assertURL(tiktok, "https://www.tiktok.com/notatprofile", .redirect, .unknown)
        assertURL(tiktok, "https://www.tiktok.com/@someone/collection/abc-123", .redirect, .unknown)
    }

    // MARK: Hosts and schemes

    func testSSOHostsAreBlockedWithMessage() {
        for url in [
            "https://accounts.google.com/o/oauth2/v2/auth?client_id=x",
            "https://appleid.apple.com/auth/authorize",
            "https://www.facebook.com/login.php",
        ] {
            let d = tiktok.decide(url: URL(string: url)!, isMainFrame: true)
            XCTAssertEqual(d.action, .block, url)
            XCTAssertEqual(d.category, .sso, url)
            XCTAssertNotNil(d.message)
        }
        assertURL(instagram, "https://www.facebook.com/dialog/oauth", .block, .sso)
    }

    func testOtherHostsAndAppSchemesBlocked() {
        assertURL(instagram, "https://example.com/", .block, .offPlatform)
        assertURL(instagram, "https://l.instagram.com/?u=https%3A%2F%2Fexample.com", .block, .offPlatform)
        assertURL(instagram, "https://www.tiktok.com/", .block, .offPlatform)
        assertURL(instagram, "instagram://reels", .block, .appHandoff)
        assertURL(tiktok, "snssdk1233://feed", .block, .appHandoff)
        assertURL(tiktok, "itms-apps://apps.apple.com/app/id835599320", .block, .appHandoff)
        assertURL(tiktok, "intent://foryou#Intent;scheme=snssdk1233;end", .block, .appHandoff)
    }

    func testSubframesAndInternalSchemes() {
        // Subframes (captcha widgets, embeds) are not route-checked.
        assertURL(instagram, "https://www.google.com/recaptcha/api2/anchor", .allow, .internalPage, mainFrame: false)
        assertURL(instagram, "https://www.instagram.com/reels/", .allow, .internalPage, mainFrame: false)
        assertURL(instagram, "about:blank", .allow, .internalPage)
        assertURL(instagram, "blob:https://www.instagram.com/abc", .allow, .internalPage, mainFrame: false)
        assertURL(instagram, "data:text/html,hello", .block, .internalPage)
    }

    // MARK: SPA paths

    func testSPAPathsUseSameRules() {
        XCTAssertEqual(instagram.decide(path: "/reels/").action, .redirect)
        XCTAssertEqual(instagram.decide(path: "/reels/").redirectPath, "/direct/inbox/")
        XCTAssertEqual(instagram.decide(path: "/direct/t/42/").action, .allow)
        XCTAssertEqual(tiktok.decide(path: "/foryou").redirectPath, "/tiktokstudio/upload")
        XCTAssertEqual(tiktok.decide(path: "/tiktokstudio/upload").action, .allow)
    }

    func testDecisionNeverEchoesThePath() {
        let d = instagram.decide(path: "/direct/t/98765432123/")
        let rendered = "\(d.ruleID) \(d.redirectPath ?? "") \(d.message ?? "")"
        XCTAssertFalse(rendered.contains("98765432123"))
        let p = tiktok.decide(path: "/@secret.handle/video/111")
        XCTAssertFalse("\(p.ruleID) \(p.message ?? "")".contains("secret"))
    }

    func testLandingURLs() {
        XCTAssertEqual(instagram.landingURL?.absoluteString, "https://www.instagram.com/direct/inbox/")
        XCTAssertEqual(tiktok.landingURL?.absoluteString, "https://www.tiktok.com/tiktokstudio/upload")
    }
}
