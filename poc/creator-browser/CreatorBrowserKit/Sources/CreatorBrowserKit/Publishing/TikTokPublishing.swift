import Foundation

/// Privacy levels returned by `creator_info/query` [DOC*].
public enum TikTokPrivacy: String, Codable, CaseIterable, Sendable {
    case publicToEveryone = "PUBLIC_TO_EVERYONE"
    case mutualFollowFriends = "MUTUAL_FOLLOW_FRIENDS"
    case followerOfCreator = "FOLLOWER_OF_CREATOR"
    case selfOnly = "SELF_ONLY"
}

/// The subset of `POST /v2/post/publish/creator_info/query/` the composer needs.
/// TikTok requires querying it fresh each time the composer opens [DOC*/REPORTED].
public struct TikTokCreatorInfo: Codable, Equatable, Sendable {
    public var creatorNickname: String
    public var privacyLevelOptions: [TikTokPrivacy]
    public var commentDisabled: Bool
    public var duetDisabled: Bool
    public var stitchDisabled: Bool
    public var maxVideoPostDurationSec: Int

    public init(creatorNickname: String, privacyLevelOptions: [TikTokPrivacy],
                commentDisabled: Bool = false, duetDisabled: Bool = false, stitchDisabled: Bool = false,
                maxVideoPostDurationSec: Int) {
        self.creatorNickname = creatorNickname
        self.privacyLevelOptions = privacyLevelOptions
        self.commentDisabled = commentDisabled
        self.duetDisabled = duetDisabled
        self.stitchDisabled = stitchDisabled
        self.maxVideoPostDurationSec = maxVideoPostDurationSec
    }
}

/// What the creator chose in our composer. Defaults follow TikTok's content
/// sharing guidelines as reported: **no default privacy**, interactions unchecked,
/// commercial disclosure off [DOC* + REPORTED].
public struct TikTokPostSettings: Equatable, Sendable {
    public var title: String
    /// `nil` until the creator picks one. Direct Post refuses `nil`.
    public var privacy: TikTokPrivacy?
    public var allowComment = false
    public var allowDuet = false
    public var allowStitch = false
    /// "Disclose post content" toggle.
    public var discloseCommercialContent = false
    /// "Your brand" (brand_organic_toggle).
    public var yourBrand = false
    /// "Branded content" (brand_content_toggle). Cannot be private.
    public var brandedContent = false
    /// Photo posts: let TikTok add music.
    public var autoAddMusic = false
    /// Photo posts: which image is the cover.
    public var photoCoverIndex = 0

    public init(title: String, privacy: TikTokPrivacy? = nil) {
        self.title = title
        self.privacy = privacy
    }
}

/// UI facts the plan cannot see; the composer asserts them. TikTok's audit checks
/// these screens [REPORTED].
public struct TikTokComposerAttestation: Equatable, Sendable {
    /// The creator's nickname from creator_info is shown on the posting screen.
    public var showsCreatorNickname: Bool
    /// The music usage / branded content policy declaration is shown before posting.
    public var showsPolicyDeclaration: Bool
    /// The post is sent only after an explicit tap by the creator; no auto-posting.
    public var userInitiated: Bool
    /// The creator previewed the media.
    public var showsPreview: Bool

    public init(showsCreatorNickname: Bool, showsPolicyDeclaration: Bool,
                userInitiated: Bool, showsPreview: Bool) {
        self.showsCreatorNickname = showsCreatorNickname
        self.showsPolicyDeclaration = showsPolicyDeclaration
        self.userInitiated = userInitiated
        self.showsPreview = showsPreview
    }

    public static let compliant = TikTokComposerAttestation(showsCreatorNickname: true, showsPolicyDeclaration: true,
                                                            userInitiated: true, showsPreview: true)
}

public enum TikTokPostMode: String, Sendable {
    /// Publishes directly. Needs `video.publish`; unaudited clients: SELF_ONLY only.
    case directPost
    /// Sends to the creator's TikTok inbox as a draft; the creator finishes **in the
    /// TikTok app**. Needs `video.upload`. Note: in Creator Mode the native app is
    /// shielded, so this mode implies a short Creator Window.
    case uploadToInbox
}

public enum TikTokPost: Equatable, Sendable {
    case video(MediaAsset)
    case photos([MediaAsset])
}

public struct TikTokLimits: Codable, Equatable, Sendable {
    /// MP4, WebM, MOV [REPORTED, consistent]. MP4 recommended.
    public var videoContainers: Set<MediaContainer> = [.mp4, .webm, .mov]
    /// ≤ 4 GB [REPORTED; one guide says 1 GB].
    public var videoMaxBytes: Int64 = 4 * .gb
    /// Each side 360 … 4096 px [REPORTED, consistent].
    public var videoSide: ClosedRange<Int> = 360...4096
    /// 23 … 60 fps [REPORTED, consistent].
    public var videoFrameRate: ClosedRange<Double> = 23...60
    /// ≥ 3 s [REPORTED]. The max comes from creator_info.
    public var videoMinDuration: TimeInterval = 3
    /// Photo posts: 1 … 35 images [DOC* photo post reference].
    public var photoCount: ClosedRange<Int> = 1...35
    /// JPEG or WEBP [REPORTED].
    public var photoContainers: Set<MediaContainer> = [.jpeg, .webp]
    /// Title ≤ 2,200 characters for video [REPORTED]; photo title ≤ 90 [REPORTED].
    public var videoTitleMax = 2200
    public var photoTitleMax = 90

    public init() {}
}

/// Chunking for `source = FILE_UPLOAD` [DOC* media transfer guide, REPORTED]:
/// - a file under 5 MB goes up whole (`chunk_size = video_size`, 1 chunk);
/// - otherwise chunks are 5 … 64 MB; `total_chunk_count = floor(size / chunk)`,
///   and the last chunk absorbs the remainder (so it can be up to 128 MB);
/// - at most 1,000 chunks.
public struct TikTokChunkPlan: Equatable, Sendable {
    public let videoSize: Int64
    public let chunkSize: Int64
    public let totalChunkCount: Int
    public let ranges: [ClosedRange<Int64>]

    public static let minChunk: Int64 = 5 * .mb
    public static let maxChunk: Int64 = 64 * .mb
    public static let maxChunks = 1000

    public init?(videoSize: Int64, preferredChunk: Int64 = 10 * .mb) {
        guard videoSize > 0 else { return nil }
        self.videoSize = videoSize
        if videoSize < Self.minChunk {
            chunkSize = videoSize
            totalChunkCount = 1
        } else {
            var chunk = min(max(preferredChunk, Self.minChunk), Self.maxChunk)
            if chunk > videoSize { chunk = videoSize }
            // Grow the chunk if the count would exceed the cap.
            while videoSize / chunk > Int64(Self.maxChunks) && chunk < Self.maxChunk {
                chunk = min(chunk * 2, Self.maxChunk)
            }
            let count = Int(videoSize / chunk)
            guard count <= Self.maxChunks else { return nil }
            chunkSize = chunk
            totalChunkCount = count
        }
        var r: [ClosedRange<Int64>] = []
        for i in 0..<totalChunkCount {
            let start = Int64(i) * chunkSize
            let end = i == totalChunkCount - 1 ? videoSize - 1 : start + chunkSize - 1
            r.append(start...end)
        }
        ranges = r
    }

    /// `Content-Range` header value for chunk `i`.
    public func contentRange(_ i: Int) -> String {
        "bytes \(ranges[i].lowerBound)-\(ranges[i].upperBound)/\(videoSize)"
    }
}

/// Builds a `PublishingPlan` for the TikTok Content Posting API.
///
/// Flow [DOC*]:
/// 1. `POST /v2/post/publish/creator_info/query/` (fresh, every time).
/// 2. Video: `POST /v2/post/publish/video/init/` (direct) or
///    `/v2/post/publish/inbox/video/init/` (inbox) with `source_info.source =
///    FILE_UPLOAD`; then `PUT {upload_url}` per chunk **from the device** — no
///    media hosting needed.
///    Photos: `POST /v2/post/publish/content/init/` with `PULL_FROM_URL` only —
///    images must sit on a domain verified with TikTok → needs hosting.
/// 3. `POST /v2/post/publish/status/fetch/` until published.
public struct TikTokPlanner: Sendable {
    public var limits: TikTokLimits
    public var host: String
    /// Unaudited clients may only post SELF_ONLY, for ≤ 5 creators per 24 h [DOC*].
    public var clientAudited: Bool

    public init(limits: TikTokLimits = TikTokLimits(), host: String = "open.tiktokapis.com",
                clientAudited: Bool = false) {
        self.limits = limits
        self.host = host
        self.clientAudited = clientAudited
    }

    public func plan(_ post: TikTokPost, settings: TikTokPostSettings, creator: TikTokCreatorInfo,
                     mode: TikTokPostMode, attestation: TikTokComposerAttestation) -> PublishingPlan {
        var issues: [PlanIssue] = []
        var steps: [PlannedRequest] = [creatorInfoQuery()]
        var needs: Set<ServerNeed> = [.tokenExchange, .tokenRefresh]
        let isPhoto: Bool
        if case .photos = post { isPhoto = true } else { isPhoto = false }

        if mode == .directPost {
            issues += validateDirectPost(settings, creator: creator, isPhoto: isPhoto, attestation: attestation)
        } else {
            issues.append(PlanIssue("tt.inbox.native-app", .warning,
                                    "Upload-to-inbox drafts are finished in the TikTok app, which Creator Mode shields. Plan a short Creator Window.",
                                    evidence: .theoretical))
        }

        let summary: String
        switch post {
        case let .video(asset):
            summary = "TikTok video (\(mode.rawValue))"
            issues += validateVideo(asset, creator: creator)
            if settings.title.count > limits.videoTitleMax {
                issues.append(PlanIssue("tt.title.length", .error, "Title is too long.", evidence: .reported))
            }
            guard let chunks = TikTokChunkPlan(videoSize: asset.byteCount) else {
                issues.append(PlanIssue("tt.video.chunks", .error, "The file can't be split into ≤ 1,000 chunks.",
                                        evidence: .docExtract, item: 0))
                return PublishingPlan(platform: .tiktok, summary: summary, steps: steps, issues: issues,
                                      quotaCost: 1, serverNeeds: needs)
            }
            let source: [String: Any] = [
                "source": "FILE_UPLOAD",
                "video_size": asset.byteCount,
                "chunk_size": chunks.chunkSize,
                "total_chunk_count": chunks.totalChunkCount,
            ]
            var body: [String: Any] = ["source_info": source]
            let path: String
            if mode == .directPost {
                body["post_info"] = postInfo(settings, isPhoto: false)
                path = "/v2/post/publish/video/init/"
            } else {
                path = "/v2/post/publish/inbox/video/init/"
            }
            steps.append(PlannedRequest(step: "init video upload", .POST, "https://\(host)\(path)",
                                        headers: jsonHeaders, body: .json(JSONText.encode(body))))
            for i in 0..<chunks.totalChunkCount {
                steps.append(PlannedRequest(step: "upload chunk \(i + 1)/\(chunks.totalChunkCount) from device", .PUT,
                                            "{upload-url}",
                                            headers: ["Content-Type": contentType(asset.container),
                                                      "Content-Range": chunks.contentRange(i)],
                                            body: .mediaBytes(item: 0, range: chunks.ranges[i])))
            }

        case let .photos(assets):
            summary = "TikTok photo post (\(assets.count) images, \(mode.rawValue))"
            needs.insert(.verifiedDomainMedia)
            if !limits.photoCount.contains(assets.count) {
                issues.append(PlanIssue("tt.photo.count", .error,
                                        "Photo posts take \(limits.photoCount.lowerBound)–\(limits.photoCount.upperBound) images.",
                                        evidence: .docExtract))
            }
            if settings.title.count > limits.photoTitleMax {
                issues.append(PlanIssue("tt.title.length", .error, "Photo titles are limited to \(limits.photoTitleMax) characters.",
                                        evidence: .reported))
            }
            if !assets.indices.contains(settings.photoCoverIndex) {
                issues.append(PlanIssue("tt.photo.cover", .error, "Cover index is out of range.", evidence: .docExtract))
            }
            for (i, a) in assets.enumerated() where a.isVideo || !limits.photoContainers.contains(a.container) {
                issues.append(PlanIssue("tt.photo.format", .error, "Photos must be JPEG or WEBP.",
                                        evidence: .reported, item: i, fix: .convertToJPEG))
            }
            var body: [String: Any] = [
                "media_type": "PHOTO",
                "post_mode": mode == .directPost ? "DIRECT_POST" : "MEDIA_UPLOAD",
                "source_info": [
                    "source": "PULL_FROM_URL",
                    "photo_cover_index": settings.photoCoverIndex,
                    "photo_images": assets.indices.map { "{verified-domain-image-url-\($0)}" },
                ] as [String: Any],
            ]
            body["post_info"] = postInfo(settings, isPhoto: true)
            steps.append(PlannedRequest(step: "init photo post", .POST, "https://\(host)/v2/post/publish/content/init/",
                                        headers: jsonHeaders, body: .json(JSONText.encode(body))))
        }

        steps.append(PlannedRequest(step: "wait for publish status", .POST,
                                    "https://\(host)/v2/post/publish/status/fetch/",
                                    headers: jsonHeaders, body: .json(JSONText.encode(["publish_id": "{publish-id}"])),
                                    polls: true))
        return PublishingPlan(platform: .tiktok, summary: summary, steps: steps, issues: issues,
                              quotaCost: 1, serverNeeds: needs)
    }

    // MARK: Requests

    private var jsonHeaders: [String: String] {
        ["Authorization": "Bearer {access-token}", "Content-Type": "application/json; charset=UTF-8"]
    }

    private func creatorInfoQuery() -> PlannedRequest {
        PlannedRequest(step: "query creator info", .POST, "https://\(host)/v2/post/publish/creator_info/query/",
                       headers: jsonHeaders)
    }

    private func postInfo(_ s: TikTokPostSettings, isPhoto: Bool) -> [String: Any] {
        var info: [String: Any] = [
            "title": s.title,
            "privacy_level": s.privacy?.rawValue ?? "{unset}",
            "disable_comment": !s.allowComment,
            "brand_content_toggle": s.brandedContent,
            "brand_organic_toggle": s.yourBrand,
        ]
        if isPhoto {
            info["auto_add_music"] = s.autoAddMusic
        } else {
            info["disable_duet"] = !s.allowDuet
            info["disable_stitch"] = !s.allowStitch
        }
        return info
    }

    private func contentType(_ c: MediaContainer) -> String {
        switch c {
        case .mov: return "video/quicktime"
        case .webm: return "video/webm"
        default: return "video/mp4"
        }
    }

    // MARK: Validation

    func validateDirectPost(_ s: TikTokPostSettings, creator: TikTokCreatorInfo, isPhoto: Bool,
                            attestation: TikTokComposerAttestation) -> [PlanIssue] {
        var issues: [PlanIssue] = []
        if let privacy = s.privacy {
            if !creator.privacyLevelOptions.contains(privacy) {
                issues.append(PlanIssue("tt.privacy.option", .error,
                                        "That privacy level isn't available for this account.", evidence: .docExtract))
            }
            if !clientAudited && privacy != .selfOnly {
                issues.append(PlanIssue("tt.privacy.unaudited", .error,
                                        "Until TikTok audits this app, posts can only be private (Only me).",
                                        evidence: .docExtract))
            }
            if s.brandedContent && privacy == .selfOnly {
                issues.append(PlanIssue("tt.branded.private", .error,
                                        "Branded content can't be private.", evidence: .reported))
            }
        } else {
            issues.append(PlanIssue("tt.privacy.unset", .error,
                                    "Choose who can see this post. TikTok requires an explicit choice with no default.",
                                    evidence: .docExtract))
        }
        if s.discloseCommercialContent && !s.yourBrand && !s.brandedContent {
            issues.append(PlanIssue("tt.disclosure.incomplete", .error,
                                    "Pick \"Your brand\", \"Branded content\" or both.", evidence: .reported))
        }
        if !s.discloseCommercialContent && (s.yourBrand || s.brandedContent) {
            issues.append(PlanIssue("tt.disclosure.hidden", .error,
                                    "Brand options need the disclosure switch on.", evidence: .theoretical))
        }
        if s.allowComment && creator.commentDisabled {
            issues.append(PlanIssue("tt.interaction.comment", .error,
                                    "Comments are turned off for this account in TikTok.", evidence: .docExtract))
        }
        if isPhoto && (s.allowDuet || s.allowStitch) {
            issues.append(PlanIssue("tt.interaction.photo", .error,
                                    "Duet and Stitch don't apply to photo posts.", evidence: .reported))
        }
        if !isPhoto && s.allowDuet && creator.duetDisabled {
            issues.append(PlanIssue("tt.interaction.duet", .error, "Duet is off for this account.", evidence: .docExtract))
        }
        if !isPhoto && s.allowStitch && creator.stitchDisabled {
            issues.append(PlanIssue("tt.interaction.stitch", .error, "Stitch is off for this account.", evidence: .docExtract))
        }
        let a = attestation
        if !(a.showsCreatorNickname && a.showsPolicyDeclaration && a.userInitiated && a.showsPreview) {
            issues.append(PlanIssue("tt.ux.attestation", .error,
                                    "The composer must show the creator's nickname, a preview and the policy declaration, and post only on the creator's tap.",
                                    evidence: .reported))
        }
        return issues
    }

    func validateVideo(_ a: MediaAsset, creator: TikTokCreatorInfo) -> [PlanIssue] {
        var issues: [PlanIssue] = []
        guard a.isVideo else {
            return [PlanIssue("tt.video.kind", .error, "Expected a video.", evidence: .theoretical, item: 0)]
        }
        if !limits.videoContainers.contains(a.container) {
            issues.append(PlanIssue("tt.video.format", .error, "Use MP4, WebM or MOV.",
                                    evidence: .reported, item: 0, fix: .transcodeToMP4))
        }
        if a.byteCount > limits.videoMaxBytes {
            issues.append(PlanIssue("tt.video.size", .error, "Video is larger than 4 GB.",
                                    evidence: .reported, item: 0, fix: .compressBelow(bytes: limits.videoMaxBytes)))
        }
        if !limits.videoSide.contains(a.width) || !limits.videoSide.contains(a.height) {
            issues.append(PlanIssue("tt.video.dimensions", .error, "Each side must be 360–4096 px.",
                                    evidence: .reported, item: 0, fix: .resizeLongEdge(to: limits.videoSide.upperBound)))
        }
        if let fps = a.frameRate, !limits.videoFrameRate.contains(fps) {
            issues.append(PlanIssue("tt.video.fps", .error, "Frame rate must be 23–60 fps.",
                                    evidence: .reported, item: 0, fix: .transcodeToMP4))
        }
        if let d = a.duration {
            if d < limits.videoMinDuration {
                issues.append(PlanIssue("tt.video.short", .error, "Video must be at least 3 s.", evidence: .reported, item: 0))
            }
            if d > TimeInterval(creator.maxVideoPostDurationSec) {
                issues.append(PlanIssue("tt.video.long", .error,
                                        "This account can post videos up to \(creator.maxVideoPostDurationSec) s.",
                                        evidence: .docExtract, item: 0,
                                        fix: .trimTo(seconds: TimeInterval(creator.maxVideoPostDurationSec))))
            }
        } else {
            issues.append(PlanIssue("tt.video.duration-unknown", .error, "Video duration is unknown.",
                                    evidence: .theoretical, item: 0))
        }
        return issues
    }
}
