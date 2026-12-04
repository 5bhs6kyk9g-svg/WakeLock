import XCTest
@testable import CreatorBrowserKit

final class PathPatternTests: XCTestCase {
    func testNormalize() {
        XCTAssertEqual(RoutePath.normalize(""), "/")
        XCTAssertEqual(RoutePath.normalize("/"), "/")
        XCTAssertEqual(RoutePath.normalize("/Explore/"), "/explore")
        XCTAssertEqual(RoutePath.normalize("//direct///inbox//"), "/direct/inbox")
        XCTAssertEqual(RoutePath.normalize("/a/./b/../c"), "/a/c")
        XCTAssertEqual(RoutePath.normalize("/../../"), "/")
        XCTAssertEqual(RoutePath.normalize("/reels/?x=1#top"), "/reels")
        XCTAssertEqual(RoutePath.normalize("/%65xplore/"), "/explore")
    }

    func testRootOnlyMatchesRoot() {
        let p = PathPattern("/")
        XCTAssertTrue(p.matches(normalizedPath: "/"))
        XCTAssertFalse(p.matches(normalizedPath: "/a"))
    }

    func testSingleStar() {
        let p = PathPattern("/direct/t/*")
        XCTAssertTrue(p.matches(normalizedPath: "/direct/t/123"))
        XCTAssertFalse(p.matches(normalizedPath: "/direct/t"))
        XCTAssertFalse(p.matches(normalizedPath: "/direct/t/123/media"))
    }

    func testDoubleStar() {
        let p = PathPattern("/explore/**")
        XCTAssertTrue(p.matches(normalizedPath: "/explore"))
        XCTAssertTrue(p.matches(normalizedPath: "/explore/tags/x"))
        XCTAssertFalse(p.matches(normalizedPath: "/explorer"))
        XCTAssertFalse(p.matches(normalizedPath: "/"))

        let mid = PathPattern("/a/**/z")
        XCTAssertTrue(mid.matches(normalizedPath: "/a/z"))
        XCTAssertTrue(mid.matches(normalizedPath: "/a/b/c/z"))
        XCTAssertFalse(mid.matches(normalizedPath: "/a/b/c"))
    }

    func testInSegmentWildcard() {
        XCTAssertTrue(PathPattern.segmentMatches("@*", "@alice"))
        XCTAssertFalse(PathPattern.segmentMatches("@*", "alice"))
        XCTAssertTrue(PathPattern.segmentMatches("*.json", "a.json"))
        XCTAssertTrue(PathPattern.segmentMatches("a*b*c", "aXXbYYc"))
        XCTAssertFalse(PathPattern.segmentMatches("a*b*c", "aXXbYY"))
        XCTAssertTrue(PathPattern("/@*/video/*").matches(normalizedPath: "/@bob/video/1"))
    }

    func testTrailingSlashInPatternIgnored() {
        XCTAssertEqual(PathPattern("/direct/inbox/").matches(normalizedPath: "/direct/inbox"), true)
    }
}

final class RuleSetTests: XCTestCase {
    func testBundledRulesDecodeAndValidate() throws {
        let set = try RuleSet.bundled()
        XCTAssertEqual(set.schemaVersion, RuleSet.supportedSchemaVersion)
        XCTAssertEqual(Set(set.platforms.map(\.platform)), Set(Platform.allCases))
        XCTAssertEqual(set.validate(), [])
    }

    func testEverythingStartsUnverified() throws {
        // Flip `verified` only after a device test (DEVICE_TESTS.md). This test is a
        // reminder: when you verify something, update this expectation consciously.
        let set = try RuleSet.bundled()
        for p in set.platforms {
            XCTAssertTrue(p.routes.allSatisfy { !$0.verified }, "\(p.platform)")
            XCTAssertTrue(p.hideRules.allSatisfy { !$0.verified }, "\(p.platform)")
        }
    }

    func testTikTokStartsInDesktopMode() throws {
        // Observed 4 Dec 2026: on a mobile UA, /tiktokstudio/upload hands off to the app
        // and /messages redirects to /foryou. See FEASIBILITY.md.
        let set = try RuleSet.bundled()
        XCTAssertEqual(set.rules(for: .tiktok)?.defaultUserAgentMode, .desktopContentMode)
    }

    func testEvidenceNeverImpliesVerifiedAndIsLabelled() throws {
        let set = try RuleSet.bundled()
        let withEvidence = set.platforms.flatMap(\.routes).filter { !($0.evidence ?? []).isEmpty }
        XCTAssertFalse(withEvidence.isEmpty)
        XCTAssertTrue(withEvidence.allSatisfy { !$0.verified })

        var rules = try XCTUnwrap(set.rules(for: .instagram))
        rules.routes[0].evidence = ["no label"]
        XCTAssertTrue(rules.validate().contains { $0.contains("without a source label") })
    }

    func testUnsupportedSchemaRejected() {
        let json = #"{"schemaVersion": 99, "rulesVersion": "x", "platforms": []}"#
        XCTAssertThrowsError(try RuleSet.decode(Data(json.utf8))) { error in
            XCTAssertEqual(error as? RuleSetError, .unsupportedSchema(99))
        }
    }

    func testValidationCatchesLoopsAndFailOpen() throws {
        var set = try RuleSet.bundled()
        guard let i = set.platforms.firstIndex(where: { $0.platform == .instagram }) else {
            return XCTFail("no instagram rules")
        }
        set.platforms[i].landingPath = "/reels/"
        set.platforms[i].defaultAction = .allow
        set.platforms[i].shortcuts.append(Shortcut(id: "bad", title: "Bad", symbol: "x", path: "/explore/"))
        let problems = set.validate()
        XCTAssertTrue(problems.contains { $0.contains("landingPath") })
        XCTAssertTrue(problems.contains { $0.contains("fails open") })
        XCTAssertTrue(problems.contains { $0.contains("shortcut bad") })
    }
}

final class ContentRuleListBuilderTests: XCTestCase {
    func testJSONIsValidAndScopedToPlatformDomains() throws {
        let rules = try XCTUnwrap(RuleSet.bundled().rules(for: .instagram))
        let json = ContentRuleListBuilder.json(for: rules)
        let parsed = try XCTUnwrap(JSONSerialization.jsonObject(with: Data(json.utf8)) as? [[String: Any]])
        XCTAssertEqual(parsed.count, rules.hideRules.count)
        for entry in parsed {
            let trigger = try XCTUnwrap(entry["trigger"] as? [String: Any])
            let action = try XCTUnwrap(entry["action"] as? [String: Any])
            XCTAssertEqual(action["type"] as? String, "css-display-none")
            XCTAssertNotNil(action["selector"] as? String)
            let domains = try XCTUnwrap(trigger["if-domain"] as? [String])
            XCTAssertTrue(domains.contains("*www.instagram.com"))
            XCTAssertFalse(domains.contains { $0.contains("tiktok") })
        }
    }

    func testVerifiedOnlyCanBeEmpty() throws {
        let rules = try XCTUnwrap(RuleSet.bundled().rules(for: .tiktok))
        XCTAssertEqual(ContentRuleListBuilder.json(for: rules, options: .init(includeUnverified: false)), "[]")
    }

    func testIdentifierIsSafeAndVersioned() {
        XCTAssertEqual(ContentRuleListBuilder.identifier(platform: .instagram, rulesVersion: "2026.12.04-1"),
                       "creator-browser.instagram.2026-12-04-1")
    }
}

final class RouteObserverScriptTests: XCTestCase {
    func testScriptReadsOnlyThePathname() {
        let source = RouteObserverScript.source
        for token in RouteObserverScript.forbiddenTokens {
            XCTAssertFalse(source.contains(token), "script must not contain \(token)")
        }
        XCTAssertTrue(source.contains("location.pathname"))
        XCTAssertTrue(source.contains(RouteObserverScript.handlerName))
    }

    func testMessageParsing() {
        XCTAssertEqual(RouteMessage.path(from: ["path": "/direct/inbox/"]), "/direct/inbox/")
        XCTAssertNil(RouteMessage.path(from: ["path": "direct"]))
        XCTAssertNil(RouteMessage.path(from: ["path": 42]))
        XCTAssertNil(RouteMessage.path(from: "/direct/"))
        XCTAssertNil(RouteMessage.path(from: ["path": "/" + String(repeating: "a", count: 600)]))
        // Extra keys are ignored, never read.
        XCTAssertEqual(RouteMessage.path(from: ["path": "/x", "other": "ignored"]), "/x")
    }
}

final class RouteLogTests: XCTestCase {
    func testRingBufferAndNoPathStored() {
        var log = RouteLog(capacity: 3)
        let policy = RoutePolicy(rules: try! XCTUnwrap(RuleSet.bundled().rules(for: .instagram)))
        for path in ["/reels/", "/direct/t/5550001/", "/explore/", "/someone.private/"] {
            log.record(policy.decide(path: path), platform: .instagram, source: .script)
        }
        XCTAssertEqual(log.entries.count, 3)
        XCTAssertEqual(log.entries.first?.ruleID, "ig.inbox")
        let dump = log.entries.map(\.summary).joined(separator: "\n")
        XCTAssertFalse(dump.contains("5550001"))
        XCTAssertFalse(dump.contains("someone.private"))
        XCTAssertEqual(log.redirectCounts[.explore], 1)
        log.clear()
        XCTAssertTrue(log.entries.isEmpty)
    }
}

final class UserAgentModeTests: XCTestCase {
    func testModes() {
        XCTAssertNil(UserAgentMode.webViewDefault.customUserAgent)
        XCTAssertNil(UserAgentMode.webViewDefault.applicationNameForUserAgent)
        XCTAssertFalse(UserAgentMode.safariMobile.prefersDesktopContentMode)
        XCTAssertTrue(UserAgentMode.desktopContentMode.prefersDesktopContentMode)
        XCTAssertNil(UserAgentMode.desktopContentMode.customUserAgent)
        XCTAssertTrue(UserAgentMode.desktopUserAgent.customUserAgent?.contains("Macintosh") == true)
    }
}
