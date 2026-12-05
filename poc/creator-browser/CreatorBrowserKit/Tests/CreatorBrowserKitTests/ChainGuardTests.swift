import XCTest
@testable import CreatorBrowserKit

final class ChainGuardTests: XCTestCase {
    private var instagram: RoutePolicy!
    private var tiktok: RoutePolicy!
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUpWithError() throws {
        let set = try RuleSet.bundled()
        instagram = RoutePolicy(rules: try XCTUnwrap(set.rules(for: .instagram)))
        tiktok = RoutePolicy(rules: try XCTUnwrap(set.rules(for: .tiktok)))
    }

    /// Runs paths through base policy + guard, the way BrowserController does.
    private func walk(_ policy: RoutePolicy, _ guardState: inout ChainGuard, _ paths: [String],
                      start: Date? = nil, step: TimeInterval = 5) -> [RouteDecision] {
        var now = start ?? t0
        return paths.map { path in
            defer { now = now.addingTimeInterval(step) }
            let base = policy.decide(path: path)
            guard base.action == .allow else { return base }
            return base.applying(guardState.evaluate(category: base.category, path: path, now: now))
        }
    }

    func testDMSharedReelThenSwipeToNextReelIsBlocked() {
        var g = ChainGuard()
        let d = walk(instagram, &g, ["/direct/inbox/", "/direct/t/123/", "/reel/AAA/", "/reel/BBB/"])
        XCTAssertEqual(d.map(\.action), [.allow, .allow, .allow, .block])
        XCTAssertEqual(d[3].ruleID, "chain.cap")
        XCTAssertEqual(d[3].recovery, .goBack)
        XCTAssertNotNil(d[3].message)
    }

    func testMorePostsGridChainIsBlockedAfterCap() {
        var g = ChainGuard(config: .init(maxItemsPerChain: 2, maxItemsPerWindow: nil))
        let d = walk(instagram, &g, ["/accounts/activity/", "/p/one/", "/p/two/", "/p/three/"])
        XCTAssertEqual(d.map(\.action), [.allow, .allow, .allow, .block])
    }

    func testProfileHopDoesNotResetTheChain() {
        // item → someone's profile → their item: the cross-user leak.
        var g = ChainGuard()
        let d = walk(instagram, &g, ["/direct/inbox/", "/p/one/", "/someone/", "/p/two/"])
        XCTAssertEqual(d.map(\.action), [.allow, .allow, .allow, .block])
    }

    func testReturningToAnAnchorResetsTheChain() {
        var g = ChainGuard()
        let d = walk(instagram, &g, ["/direct/inbox/", "/reel/A/", "/direct/t/9/", "/reel/B/", "/accounts/activity/", "/p/C/"])
        XCTAssertTrue(d.allSatisfy { $0.action == .allow })
    }

    func testBackToAnAlreadySeenItemIsFree() {
        var g = ChainGuard(config: .init(maxItemsPerChain: 2, maxItemsPerWindow: nil))
        let d = walk(instagram, &g, ["/direct/inbox/", "/p/A/", "/p/B/", "/p/A/", "/p/B/", "/p/C/"])
        XCTAssertEqual(d.map(\.action), [.allow, .allow, .allow, .allow, .allow, .block])
    }

    func testDuplicateReportsFromSeveralObserversCountOnce() {
        var g = ChainGuard()
        let d = walk(instagram, &g, ["/direct/inbox/", "/reel/A/", "/reel/A", "/reel/A/"])
        XCTAssertTrue(d.allSatisfy { $0.action == .allow })
        XCTAssertEqual(g.chainCount, 1)
    }

    func testItemWithoutAnchorIsRefusedByDefault() {
        var g = ChainGuard()
        let d = walk(instagram, &g, ["/p/cold-start/"])
        XCTAssertEqual(d[0].ruleID, "chain.no-anchor")
        var lenient = ChainGuard(config: .init(allowItemWithoutAnchor: true))
        XCTAssertEqual(walk(instagram, &lenient, ["/p/cold-start/"])[0].action, .allow)
    }

    func testNativeShortcutIsAnAnchor() {
        var g = ChainGuard()
        XCTAssertTrue(g.evaluate(category: .profile, path: "/me/", fromNativeShortcut: true, now: t0).isAllowed)
        XCTAssertTrue(g.evaluate(category: .singleItem, path: "/p/x/", now: t0).isAllowed)
    }

    func testRollingWindowBudgetStopsSlowFeeds() {
        // anchor, item, anchor, item … is fine per chain but adds up.
        var g = ChainGuard(config: .init(maxItemsPerChain: 1, maxItemsPerWindow: 3, window: 600))
        var paths: [String] = []
        for i in 0..<4 { paths += ["/direct/t/\(i)/", "/reel/\(i)/"] }
        let d = walk(instagram, &g, paths, step: 10)
        XCTAssertEqual(d.filter { $0.category == .singleItem }.map(\.action), [.allow, .allow, .allow, .block])
        XCTAssertEqual(d.last?.ruleID, "chain.budget")
        // After the window, budget is back.
        XCTAssertTrue(g.evaluate(category: .inbox, path: "/direct/inbox/", now: t0.addingTimeInterval(700)).isAllowed)
        XCTAssertTrue(g.evaluate(category: .singleItem, path: "/reel/late/", now: t0.addingTimeInterval(701)).isAllowed)
    }

    func testTikTokNextVideoChainFromStudio() {
        var g = ChainGuard()
        let d = walk(tiktok, &g, ["/tiktokstudio/content", "/@me/video/1", "/@other/video/2", "/@third/video/3"])
        XCTAssertEqual(d.map(\.action), [.allow, .allow, .block, .block])
    }

    func testRedirectedRoutesAreUntouched() {
        var g = ChainGuard()
        let d = walk(instagram, &g, ["/direct/inbox/", "/reels/", "/explore/"])
        XCTAssertEqual(d.map(\.action), [.allow, .redirect, .redirect])
        XCTAssertEqual(d[1].ruleID, "ig.reels.tab")
    }

    func testOffConfigNeverBlocks() {
        var g = ChainGuard(config: .off)
        let paths = ["/direct/inbox/"] + (0..<50).map { "/reel/\($0)/" }
        XCTAssertTrue(walk(instagram, &g, paths).allSatisfy { $0.action == .allow })
    }

    func testResetForgetsAnchorAndBudget() {
        var g = ChainGuard()
        _ = walk(instagram, &g, ["/direct/inbox/", "/reel/A/"])
        g.reset()
        XCTAssertEqual(g.evaluate(category: .singleItem, path: "/reel/B/", now: t0), .noAnchor)
    }

    func testGuardStoresNoPaths() {
        var g = ChainGuard()
        _ = walk(instagram, &g, ["/direct/inbox/", "/reel/SECRET_ID_123/"])
        XCTAssertFalse(String(reflecting: g).contains("SECRET_ID_123"))
    }

    func testConfigRoundTripsThroughJSON() throws {
        let config = ChainGuard.Config(maxItemsPerChain: 2, maxItemsPerWindow: 7, window: 300)
        let data = try JSONEncoder().encode(config)
        XCTAssertEqual(try JSONDecoder().decode(ChainGuard.Config.self, from: data), config)
    }
}
