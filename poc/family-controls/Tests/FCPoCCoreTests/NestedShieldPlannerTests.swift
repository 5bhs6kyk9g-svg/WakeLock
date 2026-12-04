import XCTest
@testable import FCPoCCore

/// The brief's case: a 4-h work block 9:00–13:00 shields Instagram, TikTok, YouTube, Messages,
/// news.com and the Social category. A 15-min Creator window 11:00–11:15 inside it un-shields only
/// Instagram and TikTok; everything else stays shielded, and 11:15 restores the block.
final class NestedShieldPlannerTests: XCTestCase {
    typealias Spec = ShieldSpec<String, String, String>
    typealias Parent = ParentBlock<String, String, String>
    typealias Exc = NestedException<String, String>

    let t0 = Date(timeIntervalSince1970: 1_800_000_000) // stands for 9:00
    func at(_ minutes: Double) -> Date { t0.addingTimeInterval(minutes * 60) }

    lazy var work = Parent(
        id: "work",
        interval: WindowInterval(start: at(0), end: at(240)),
        shields: Spec(apps: ["instagram", "tiktok", "youtube", "messages"],
                      webDomains: ["news.com", "instagram.com"],
                      categories: ["social"]))
    lazy var creator = Exc(id: "creator", parentID: "work",
                           interval: WindowInterval(start: at(120), end: at(135)),
                           allowApps: ["instagram", "tiktok"], allowWeb: ["instagram.com"])

    func contents(_ m: Double, forcedActive: Set<String> = [], forcedInactive: Set<String> = []) -> Spec? {
        NestedShieldPlanner.storeContents(parent: work, exceptions: [creator], now: at(m),
                                          forcedActive: forcedActive, forcedInactive: forcedInactive)
    }

    func testBeforeParentStoreIsCleared() {
        XCTAssertNil(contents(-1))
    }

    func testDuringParentOutsideWindowShieldsEverything() {
        XCTAssertEqual(contents(60), work.shields)
        XCTAssertEqual(contents(119.99), work.shields)
    }

    func testCreatorWindowUnshieldsOnlyInstagramAndTikTok() {
        let s = contents(120)!
        XCTAssertEqual(s.apps, ["youtube", "messages"])
        XCTAssertEqual(s.webDomains, ["news.com"])
        XCTAssertEqual(s.categories, ["social"], "category shield stays on")
        XCTAssertEqual(s.appExceptions, ["instagram", "tiktok"], "allowed apps exempt from the Social category")
        XCTAssertEqual(s.webExceptions, ["instagram.com"])
    }

    func testWindowEndRestoresParentExactly() {
        XCTAssertEqual(contents(135), work.shields)
        XCTAssertEqual(contents(200), work.shields)
    }

    func testParentEndClearsEvenIfWindowWereLate() {
        XCTAssertNil(contents(240))
    }

    func testCallbackIsAuthoritativeOverClock() {
        // intervalDidStart for the exception arrives a moment early (clock still 10:59:59).
        XCTAssertEqual(contents(119.98, forcedActive: ["creator"])?.apps, ["youtube", "messages"])
        // intervalDidEnd for the exception arrives a moment early (clock still 11:14:59).
        XCTAssertEqual(contents(134.98, forcedInactive: ["creator"]), work.shields)
        // intervalDidEnd for the parent: cleared even if the clock says 12:59:59.
        XCTAssertNil(contents(239.98, forcedInactive: ["work"]))
    }

    func testExceptionOfAnotherParentIsIgnored() {
        var other = creator
        other.parentID = "evening"
        let s = NestedShieldPlanner.storeContents(parent: work, exceptions: [other], now: at(125))
        XCTAssertEqual(s, work.shields)
    }

    func testBlockBeatsAllowPerToken() {
        let tighten = Exc(id: "t", parentID: "work", interval: WindowInterval(start: at(120), end: at(135)),
                          blockApps: ["tiktok", "safari"], blockWeb: ["instagram.com"])
        let s = NestedShieldPlanner.apply(work.shields, exceptions: [creator, tighten])
        XCTAssertEqual(s.apps, ["youtube", "messages", "tiktok", "safari"])
        XCTAssertEqual(s.appExceptions, ["instagram"])
        XCTAssertEqual(s.webDomains, ["news.com", "instagram.com"])
        XCTAssertEqual(s.webExceptions, [])
    }

    func testAllowingEverythingWithNoCategoriesClearsStore() {
        let p = Parent(id: "p", interval: WindowInterval(start: at(0), end: at(60)),
                       shields: Spec(apps: ["instagram"]))
        let e = Exc(id: "e", parentID: "p", interval: WindowInterval(start: at(10), end: at(25)),
                    allowApps: ["instagram"])
        XCTAssertNil(NestedShieldPlanner.storeContents(parent: p, exceptions: [e], now: at(15)),
                     "an empty spec means clear the store, not write empty sets")
    }

    func testApplyIsPureParentUnchanged() {
        let before = work.shields
        _ = NestedShieldPlanner.apply(work.shields, exceptions: [creator])
        XCTAssertEqual(work.shields, before)
    }

    func testValidation() {
        XCTAssertEqual(NestedShieldPlanner.validate(parent: work, exceptions: [creator]), [])
        let outside = Exc(id: "o", parentID: "work", interval: WindowInterval(start: at(230), end: at(250)))
        let short = Exc(id: "s", parentID: "work", interval: WindowInterval(start: at(10), end: at(20)))
        let overlap = Exc(id: "v", parentID: "work", interval: WindowInterval(start: at(130), end: at(150)))
        let issues = NestedShieldPlanner.validate(parent: work, exceptions: [creator, outside, short, overlap])
        XCTAssertTrue(issues.contains(.exceptionOutsideParent(id: "o")))
        XCTAssertTrue(issues.contains(.tooShort(id: "s", minutes: 10)))
        XCTAssertTrue(issues.contains(.exceptionsOverlap("creator", "v")))
    }
}
