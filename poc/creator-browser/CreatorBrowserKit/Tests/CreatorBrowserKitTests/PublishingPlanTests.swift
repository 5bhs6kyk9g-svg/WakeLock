import XCTest
@testable import CreatorBrowserKit

final class PublishingPlanTests: XCTestCase {
    private let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    private func photo(_ c: MediaContainer = .jpeg, w: Int = 1080, h: Int = 1350, bytes: Int64 = 2 * .mb) -> MediaAsset {
        MediaAsset(localID: "local-photo", container: c, byteCount: bytes, width: w, height: h)
    }

    private func video(_ c: MediaContainer = .mp4, seconds: Double = 30, bytes: Int64 = 80 * .mb,
                       w: Int = 1080, h: Int = 1920, fps: Double = 30) -> MediaAsset {
        MediaAsset(localID: "local-video", container: c, byteCount: bytes, width: w, height: h,
                   duration: seconds, frameRate: fps)
    }

    private func codes(_ plan: PublishingPlan) -> Set<String> { Set(plan.errors.map(\.code)) }

    private func json(_ body: PlannedRequest.Body) throws -> [String: Any] {
        guard case let .json(text) = body else { XCTFail("not JSON"); return [:] }
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data(text.utf8)) as? [String: Any])
    }

    // MARK: Instagram

    func testInstagramImagePlanShape() {
        let plan = InstagramPlanner().plan(.image(photo(), caption: "hello #one"))
        XCTAssertTrue(plan.isPublishable, "\(plan.errors)")
        XCTAssertEqual(plan.steps.map(\.step), ["check publishing quota", "create image container 0", "publish"])
        XCTAssertEqual(plan.steps[1].url, "https://graph.instagram.com/{api-version}/{ig-user-id}/media")
        guard case let .form(form) = plan.steps[1].body else { return XCTFail() }
        XCTAssertEqual(form["image_url"], "{public-image-url-0}")
        XCTAssertEqual(plan.serverNeeds, [.tokenExchange, .publicMediaURL])
        XCTAssertEqual(plan.quotaCost, 1)
    }

    func testInstagramReelUploadsFromDeviceWithoutHosting() {
        let plan = InstagramPlanner().plan(.reel(video(), caption: "", shareToFeed: true))
        XCTAssertTrue(plan.isPublishable, "\(plan.errors)")
        XCTAssertFalse(plan.serverNeeds.contains(.publicMediaURL), "videos go to rupload.facebook.com from the device")
        let upload = plan.steps.first { $0.url.hasPrefix("https://rupload.facebook.com/") }
        XCTAssertEqual(upload?.headers["file_size"], String(80 * Int64.mb))
        XCTAssertEqual(upload?.body, .mediaBytes(item: 0, range: nil))
        XCTAssertTrue(plan.steps.contains { $0.polls })
        guard case let .form(form) = plan.steps[1].body else { return XCTFail() }
        XCTAssertEqual(form["media_type"], "REELS")
        XCTAssertEqual(form["upload_type"], "resumable")
    }

    func testInstagramImageConstraints() {
        let planner = InstagramPlanner()
        XCTAssertEqual(codes(planner.plan(.image(photo(.heic), caption: ""))), ["ig.image.format"])
        let heic = planner.plan(.image(photo(.heic), caption: "")).errors.first
        XCTAssertEqual(heic?.fix, .convertToJPEG)
        XCTAssertEqual(codes(planner.plan(.image(photo(bytes: 9 * .mb), caption: ""))), ["ig.image.size"])
        XCTAssertEqual(codes(planner.plan(.image(photo(w: 1080, h: 1920), caption: ""))), ["ig.image.aspect"],
                       "9:16 is too tall for a feed photo")
        let wide = planner.plan(.image(photo(w: 4032, h: 3024), caption: ""))
        XCTAssertTrue(wide.isPublishable)
        XCTAssertEqual(wide.issues.map(\.code), ["ig.image.width"])
    }

    func testInstagramVideoConstraints() {
        let planner = InstagramPlanner()
        XCTAssertEqual(codes(planner.plan(.reel(video(seconds: 2), caption: "", shareToFeed: true))), ["ig.video.short"])
        XCTAssertEqual(codes(planner.plan(.reel(video(seconds: 16 * 60), caption: "", shareToFeed: true))), ["ig.video.long"])
        XCTAssertEqual(codes(planner.plan(.reel(video(.webm), caption: "", shareToFeed: true))), ["ig.video.format"])
        XCTAssertEqual(codes(planner.plan(.reel(video(fps: 120), caption: "", shareToFeed: true))), ["ig.video.fps"])
        XCTAssertEqual(codes(planner.plan(.reel(video(bytes: 400 * .mb), caption: "", shareToFeed: true))), ["ig.video.size"])
        var loose = InstagramLimits()
        loose.reelMaxBytes = 1 * .gb
        XCTAssertTrue(InstagramPlanner(limits: loose).plan(.reel(video(bytes: 400 * .mb), caption: "", shareToFeed: true)).isPublishable)
    }

    func testInstagramCarousel() {
        let planner = InstagramPlanner()
        let plan = planner.plan(.carousel([photo(), video(), photo()], caption: "trip"))
        XCTAssertTrue(plan.isPublishable, "\(plan.errors)")
        XCTAssertEqual(PublishLedger.instagramContainerCount(plan), 4, "3 children + 1 parent")
        let parent = plan.steps.first { $0.step == "create carousel container" }
        guard case let .form(form)? = parent?.body else { return XCTFail() }
        XCTAssertEqual(form["children"], "{container-id-0},{container-id-1},{container-id-2}")
        XCTAssertEqual(plan.quotaCost, 1, "a carousel counts as one post")
        XCTAssertEqual(codes(planner.plan(.carousel([photo()], caption: ""))), ["ig.carousel.count"])
        XCTAssertEqual(codes(planner.plan(.carousel(Array(repeating: photo(), count: 11), caption: ""))), ["ig.carousel.count"])
    }

    func testInstagramStoryAndCaption() {
        let planner = InstagramPlanner()
        let story = planner.plan(.story(video(seconds: 45, bytes: 50 * .mb)))
        XCTAssertTrue(story.isPublishable)
        XCTAssertTrue(story.issues.contains { $0.code == "ig.story.account" && $0.severity == .warning })
        XCTAssertEqual(codes(planner.plan(.story(video(seconds: 90, bytes: 50 * .mb)))), ["ig.video.long"])
        let tags = (0..<31).map { "#t\($0)" }.joined(separator: " ")
        XCTAssertEqual(codes(planner.plan(.image(photo(), caption: tags))), ["ig.caption.hashtags"])
        XCTAssertEqual(codes(planner.plan(.image(photo(), caption: String(repeating: "a", count: 2201)))), ["ig.caption.length"])
    }

    // MARK: TikTok

    private let creator = TikTokCreatorInfo(creatorNickname: "creator", privacyLevelOptions: [.publicToEveryone, .mutualFollowFriends, .selfOnly],
                                            commentDisabled: false, duetDisabled: true, stitchDisabled: false,
                                            maxVideoPostDurationSec: 600)

    func testTikTokDirectVideoPlan() throws {
        var s = TikTokPostSettings(title: "test", privacy: .selfOnly)
        s.allowComment = true
        let plan = TikTokPlanner().plan(.video(video(bytes: 25 * .mb)), settings: s, creator: creator,
                                        mode: .directPost, attestation: .compliant)
        XCTAssertTrue(plan.isPublishable, "\(plan.errors)")
        XCTAssertEqual(plan.steps.first?.url, "https://open.tiktokapis.com/v2/post/publish/creator_info/query/")
        let initStep = try XCTUnwrap(plan.steps.first { $0.step == "init video upload" })
        XCTAssertEqual(initStep.url, "https://open.tiktokapis.com/v2/post/publish/video/init/")
        let body = try json(initStep.body)
        let source = try XCTUnwrap(body["source_info"] as? [String: Any])
        XCTAssertEqual(source["source"] as? String, "FILE_UPLOAD")
        XCTAssertEqual((source["total_chunk_count"] as? NSNumber)?.intValue, 2)
        let post = try XCTUnwrap(body["post_info"] as? [String: Any])
        XCTAssertEqual(post["privacy_level"] as? String, "SELF_ONLY")
        XCTAssertEqual((post["disable_comment"] as? NSNumber)?.boolValue, false)
        XCTAssertEqual((post["disable_duet"] as? NSNumber)?.boolValue, true)
        XCTAssertEqual(plan.steps.filter { $0.method == .PUT }.count, 2)
        XCTAssertFalse(plan.serverNeeds.contains(.verifiedDomainMedia), "video bytes go from the device")
        XCTAssertTrue(plan.serverNeeds.contains(.tokenExchange))
    }

    func testTikTokUXRules() {
        let planner = TikTokPlanner()
        func errs(_ s: TikTokPostSettings, _ a: TikTokComposerAttestation = .compliant, photo: Bool = false) -> Set<String> {
            let post: TikTokPost = photo ? .photos([self.photo()]) : .video(video())
            return codes(planner.plan(post, settings: s, creator: creator, mode: .directPost, attestation: a))
        }
        XCTAssertEqual(errs(TikTokPostSettings(title: "x")), ["tt.privacy.unset"], "no default privacy")
        XCTAssertEqual(errs(TikTokPostSettings(title: "x", privacy: .publicToEveryone)), ["tt.privacy.unaudited"])
        XCTAssertEqual(errs(TikTokPostSettings(title: "x", privacy: .followerOfCreator)),
                       ["tt.privacy.option", "tt.privacy.unaudited"])
        var s = TikTokPostSettings(title: "x", privacy: .selfOnly)
        s.allowDuet = true
        XCTAssertEqual(errs(s), ["tt.interaction.duet"], "creator turned duet off")
        XCTAssertEqual(errs(s, photo: true), ["tt.interaction.photo"])
        s = TikTokPostSettings(title: "x", privacy: .selfOnly)
        s.discloseCommercialContent = true
        XCTAssertEqual(errs(s), ["tt.disclosure.incomplete"])
        s.brandedContent = true
        XCTAssertEqual(errs(s), ["tt.branded.private"])
        s = TikTokPostSettings(title: "x", privacy: .selfOnly)
        XCTAssertEqual(errs(s, TikTokComposerAttestation(showsCreatorNickname: false, showsPolicyDeclaration: true,
                                                         userInitiated: true, showsPreview: true)), ["tt.ux.attestation"])
    }

    func testTikTokAuditedAllowsPublicAndBrandedPublic() {
        var s = TikTokPostSettings(title: "x", privacy: .publicToEveryone)
        s.discloseCommercialContent = true
        s.brandedContent = true
        let plan = TikTokPlanner(clientAudited: true).plan(.video(video()), settings: s, creator: creator,
                                                           mode: .directPost, attestation: .compliant)
        XCTAssertTrue(plan.isPublishable, "\(plan.errors)")
    }

    func testTikTokVideoConstraints() {
        let planner = TikTokPlanner()
        let s = TikTokPostSettings(title: "x", privacy: .selfOnly)
        func errs(_ v: MediaAsset) -> Set<String> {
            codes(planner.plan(.video(v), settings: s, creator: creator, mode: .directPost, attestation: .compliant))
        }
        XCTAssertEqual(errs(video(seconds: 601)), ["tt.video.long"], "creator_info max is 600 s")
        XCTAssertEqual(errs(video(seconds: 2)), ["tt.video.short"])
        XCTAssertEqual(errs(video(w: 4320, h: 7680)), ["tt.video.dimensions"])
        XCTAssertEqual(errs(video(fps: 20)), ["tt.video.fps"])
        XCTAssertEqual(errs(video(bytes: 5 * .gb)), ["tt.video.size"])
        XCTAssertTrue(errs(video(.mov)).isEmpty, "iPhone .mov is accepted by the API")
    }

    func testTikTokInboxModeWarnsAboutNativeApp() throws {
        let plan = TikTokPlanner().plan(.video(video()), settings: TikTokPostSettings(title: "x"), creator: creator,
                                        mode: .uploadToInbox, attestation: .compliant)
        XCTAssertTrue(plan.isPublishable, "privacy is chosen later in the TikTok app")
        XCTAssertTrue(plan.issues.contains { $0.code == "tt.inbox.native-app" })
        let initStep = try XCTUnwrap(plan.steps.first { $0.step == "init video upload" })
        XCTAssertTrue(initStep.url.hasSuffix("/v2/post/publish/inbox/video/init/"))
        XCTAssertNil(try json(initStep.body)["post_info"])
    }

    func testTikTokPhotoPostNeedsVerifiedDomain() throws {
        var s = TikTokPostSettings(title: "photos", privacy: .selfOnly)
        s.photoCoverIndex = 1
        let plan = TikTokPlanner().plan(.photos([photo(), photo(.webp)]), settings: s, creator: creator,
                                        mode: .directPost, attestation: .compliant)
        XCTAssertTrue(plan.isPublishable, "\(plan.errors)")
        XCTAssertTrue(plan.serverNeeds.contains(.verifiedDomainMedia))
        let body = try json(try XCTUnwrap(plan.steps.first { $0.step == "init photo post" }).body)
        XCTAssertEqual(body["media_type"] as? String, "PHOTO")
        let source = try XCTUnwrap(body["source_info"] as? [String: Any])
        XCTAssertEqual(source["source"] as? String, "PULL_FROM_URL")
        XCTAssertEqual((source["photo_images"] as? [String])?.count, 2)
        let tooMany = TikTokPlanner().plan(.photos(Array(repeating: photo(), count: 36)), settings: s, creator: creator,
                                           mode: .directPost, attestation: .compliant)
        XCTAssertEqual(codes(tooMany), ["tt.photo.count"])
        let png = TikTokPlanner().plan(.photos([photo(.png)]), settings: TikTokPostSettings(title: "p", privacy: .selfOnly),
                                       creator: creator, mode: .directPost, attestation: .compliant)
        XCTAssertEqual(codes(png), ["tt.photo.format"])
    }

    func testChunkPlan() throws {
        let small = try XCTUnwrap(TikTokChunkPlan(videoSize: 3 * .mb))
        XCTAssertEqual(small.totalChunkCount, 1)
        XCTAssertEqual(small.chunkSize, 3 * .mb)

        let mid = try XCTUnwrap(TikTokChunkPlan(videoSize: 25 * .mb))
        XCTAssertEqual(mid.chunkSize, 10 * .mb)
        XCTAssertEqual(mid.totalChunkCount, 2, "floor(25/10); the last chunk takes the remainder")
        XCTAssertEqual(mid.ranges.last, (10 * .mb)...(25 * .mb - 1))
        XCTAssertEqual(mid.contentRange(0), "bytes 0-\(10 * Int64.mb - 1)/\(25 * Int64.mb)")

        let huge = try XCTUnwrap(TikTokChunkPlan(videoSize: 4 * .gb))
        XCTAssertLessThanOrEqual(huge.totalChunkCount, TikTokChunkPlan.maxChunks)
        XCTAssertLessThanOrEqual(huge.chunkSize, TikTokChunkPlan.maxChunk)
        XCTAssertLessThan(huge.ranges.last!.count, Int(2 * TikTokChunkPlan.maxChunk), "last chunk ≤ 128 MB")
        // Ranges tile the file exactly.
        for plan in [small, mid, huge] {
            XCTAssertEqual(plan.ranges.first?.lowerBound, 0)
            XCTAssertEqual(plan.ranges.last?.upperBound, plan.videoSize - 1)
            for (a, b) in zip(plan.ranges, plan.ranges.dropFirst()) { XCTAssertEqual(a.upperBound + 1, b.lowerBound) }
        }
        XCTAssertNil(TikTokChunkPlan(videoSize: 0))
    }

    // MARK: Quota

    func testRollingQuota() {
        var q = RollingQuota(limit: 3, window: 100)
        q.record(at: t0)
        q.record(at: t0.addingTimeInterval(10))
        q.record(at: t0.addingTimeInterval(20))
        XCTAssertFalse(q.canSpend(at: t0.addingTimeInterval(30)))
        XCTAssertEqual(q.nextAvailable(at: t0.addingTimeInterval(30)), t0.addingTimeInterval(100))
        XCTAssertEqual(q.nextAvailable(2, at: t0.addingTimeInterval(30)), t0.addingTimeInterval(110))
        XCTAssertTrue(q.canSpend(at: t0.addingTimeInterval(100)))
        XCTAssertNil(q.nextAvailable(4, at: t0))
    }

    func testReconcileWithServerIsConservative() {
        var q = RollingQuota(limit: 100, window: 86_400)
        q.record(at: t0)
        q.reconcile(serverUsed: 49, serverLimit: 50, at: t0.addingTimeInterval(60))
        XCTAssertEqual(q.limit, 50)
        XCTAssertEqual(q.remaining(at: t0.addingTimeInterval(60)), 1)
        q.reconcile(serverUsed: 10, at: t0.addingTimeInterval(120))
        XCTAssertEqual(q.remaining(at: t0.addingTimeInterval(120)), 1, "a lower server number never raises our estimate")
    }

    func testLedgerChecksAndRecords() {
        var ledger = PublishLedger()
        ledger.instagramPosts = RollingQuota(limit: 1, window: 86_400)
        let plan = InstagramPlanner().plan(.image(photo(), caption: ""))
        XCTAssertEqual(ledger.check(plan, at: t0), [])
        ledger.record(plan, at: t0)
        XCTAssertEqual(ledger.check(plan, at: t0.addingTimeInterval(60)).map(\.code), ["ig.quota.posts"])
        XCTAssertEqual(ledger.instagramContainers.used(at: t0), 1)

        let tt = TikTokPlanner().plan(.video(video()), settings: TikTokPostSettings(title: "x", privacy: .selfOnly),
                                      creator: creator, mode: .directPost, attestation: .compliant)
        for i in 0..<6 { ledger.record(tt, at: t0.addingTimeInterval(Double(i))) }
        XCTAssertEqual(ledger.check(tt, at: t0.addingTimeInterval(10)).map(\.code), ["tt.quota.rate"])
        XCTAssertEqual(ledger.check(tt, at: t0.addingTimeInterval(61)), [])
    }

    func testPlansNeverContainSecretsOrRealIDs() {
        let plans = [
            InstagramPlanner().plan(.carousel([photo(), video()], caption: "c")),
            TikTokPlanner().plan(.video(video()), settings: TikTokPostSettings(title: "t", privacy: .selfOnly),
                                 creator: creator, mode: .directPost, attestation: .compliant),
        ]
        for plan in plans {
            for step in plan.steps {
                let text = "\(step.url) \(step.headers) \(step.body)"
                XCTAssertFalse(text.contains("local-photo") || text.contains("local-video"), "on-device ids never leave the device")
                for token in text.components(separatedBy: "access-token") .dropFirst() {
                    XCTAssertTrue(token.hasPrefix("}"), "tokens are placeholders only")
                }
            }
        }
    }
}
