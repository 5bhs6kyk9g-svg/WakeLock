import Foundation

/// Constraints of the Instagram Platform content-publishing API (Instagram API
/// with Instagram Login, host `graph.instagram.com`).
///
/// Sources (STRATEGY.md §5.1): Meta "Content Publishing" and "IG User Media"
/// reference, seen as search extracts [DOC*]; numbers that only third-party
/// guides give are [REPORTED]. Where sources conflict the default is the
/// stricter value, and the field is configurable.
public struct InstagramLimits: Codable, Equatable, Sendable {
    /// Feed images: JPEG only [DOC* via guides citing IG User Media].
    public var imageContainers: Set<MediaContainer> = [.jpeg]
    /// Feed images ≤ 8 MB [REPORTED, consistent across guides].
    public var imageMaxBytes: Int64 = 8 * .mb
    /// Aspect ratio 4:5 … 1.91:1 [REPORTED, consistent].
    public var imageAspect: ClosedRange<Double> = 0.8...1.91
    /// Width outside this is rescaled by Instagram [REPORTED]; a warning only.
    public var imageWidth: ClosedRange<Int> = 320...1440
    /// Video containers [REPORTED].
    public var videoContainers: Set<MediaContainer> = [.mp4, .mov]
    /// Reels duration 3 s … 15 min [REPORTED].
    public var reelDuration: ClosedRange<TimeInterval> = 3...(15 * 60)
    /// Reels size: guides say 300 MB or 1 GB; stricter default [REPORTED, conflicting].
    public var reelMaxBytes: Int64 = 300 * .mb
    /// Frame rate 23 … 60 fps [REPORTED].
    public var videoFrameRate: ClosedRange<Double> = 23...60
    /// Story video ≤ 60 s, ≤ 100 MB [REPORTED, single source].
    public var storyVideoMaxDuration: TimeInterval = 60
    public var storyVideoMaxBytes: Int64 = 100 * .mb
    /// Carousel 2 … 10 items; one guide says 20 [DOC* 10 / REPORTED 20].
    public var carouselItems: ClosedRange<Int> = 2...10
    /// Caption ≤ 2,200 characters [REPORTED].
    public var captionMaxCharacters = 2200
    /// ≤ 30 hashtags per caption [REPORTED].
    public var maxHashtags = 30

    public init() {}
}

/// What the user wants to publish.
public enum InstagramPost: Equatable, Sendable {
    case image(MediaAsset, caption: String)
    case reel(MediaAsset, caption: String, shareToFeed: Bool)
    case carousel([MediaAsset], caption: String)
    /// Stories via API: [DOC*] "media_type=STORIES" (2023 launch post). Earlier docs
    /// limited this to Business accounts; unresolved for Creator accounts.
    case story(MediaAsset)
}

/// Builds a `PublishingPlan` for the Instagram API with Instagram Login.
///
/// Flow (all [DOC*]):
/// 1. `GET /{ig-user-id}/content_publishing_limit` — quota check.
/// 2. Create a container per item: `POST /{ig-user-id}/media`.
///    - images: `image_url=` a **public** URL Meta fetches → needs hosting;
///    - videos (Reels, Stories, carousel videos): `upload_type=resumable`, then the
///      bytes go from the device straight to `rupload.facebook.com` → no hosting.
/// 3. Poll `GET /{container-id}?fields=status_code` until `FINISHED` (videos).
/// 4. Carousels: a parent container `media_type=CAROUSEL&children=…`.
/// 5. `POST /{ig-user-id}/media_publish?creation_id=…`.
public struct InstagramPlanner: Sendable {
    public var limits: InstagramLimits
    public var apiVersion: String
    public var host: String

    public init(limits: InstagramLimits = InstagramLimits(),
                apiVersion: String = "{api-version}",
                host: String = "graph.instagram.com") {
        self.limits = limits
        self.apiVersion = apiVersion
        self.host = host
    }

    public func plan(_ post: InstagramPost) -> PublishingPlan {
        var issues: [PlanIssue] = []
        var steps: [PlannedRequest] = [quotaCheck()]
        var needs: Set<ServerNeed> = [.tokenExchange]
        let summary: String

        switch post {
        case let .image(asset, caption):
            summary = "Instagram single image"
            issues += validateCaption(caption)
            issues += validateImage(asset, item: 0)
            steps += imageContainer(item: 0, extra: ["caption": caption])
            needs.insert(.publicMediaURL)
            steps.append(publish(container: "{container-id-0}"))

        case let .reel(asset, caption, shareToFeed):
            summary = "Instagram Reel"
            issues += validateCaption(caption)
            issues += validateVideo(asset, item: 0, duration: limits.reelDuration, maxBytes: limits.reelMaxBytes)
            steps += videoContainer(item: 0, asset: asset, mediaType: "REELS",
                                    extra: ["caption": caption, "share_to_feed": shareToFeed ? "true" : "false"])
            steps.append(publish(container: "{container-id-0}"))

        case let .carousel(assets, caption):
            summary = "Instagram carousel (\(assets.count) items)"
            issues += validateCaption(caption)
            if !limits.carouselItems.contains(assets.count) {
                issues.append(PlanIssue("ig.carousel.count", .error,
                                        "A carousel needs \(limits.carouselItems.lowerBound)–\(limits.carouselItems.upperBound) items.",
                                        evidence: .docExtract))
            }
            for (i, asset) in assets.enumerated() {
                if asset.isVideo {
                    issues += validateVideo(asset, item: i, duration: limits.reelDuration, maxBytes: limits.reelMaxBytes)
                    steps += videoContainer(item: i, asset: asset, mediaType: "VIDEO",
                                            extra: ["is_carousel_item": "true"])
                } else {
                    issues += validateImage(asset, item: i)
                    steps += imageContainer(item: i, extra: ["is_carousel_item": "true"])
                    needs.insert(.publicMediaURL)
                }
            }
            let children = assets.indices.map { "{container-id-\($0)}" }.joined(separator: ",")
            steps.append(PlannedRequest(step: "create carousel container", .POST, mediaURL,
                                        body: .form(["media_type": "CAROUSEL", "children": children,
                                                     "caption": caption, "access_token": "{access-token}"])))
            steps.append(publish(container: "{carousel-container-id}"))

        case let .story(asset):
            summary = "Instagram story"
            issues.append(PlanIssue("ig.story.account", .warning,
                                    "Story publishing via the API may be limited to Business accounts (older docs); confirm for Creator accounts.",
                                    evidence: .docExtract))
            if asset.isVideo {
                let duration = 3...limits.storyVideoMaxDuration
                issues += validateVideo(asset, item: 0, duration: duration, maxBytes: limits.storyVideoMaxBytes)
                steps += videoContainer(item: 0, asset: asset, mediaType: "STORIES", extra: [:])
            } else {
                issues += validateImage(asset, item: 0, checkAspect: false)
                steps += imageContainer(item: 0, extra: ["media_type": "STORIES"])
                needs.insert(.publicMediaURL)
            }
            steps.append(publish(container: "{container-id-0}"))
        }

        return PublishingPlan(platform: .instagram, summary: summary, steps: steps, issues: issues,
                              quotaCost: 1, serverNeeds: needs)
    }

    // MARK: Requests

    private var base: String { "https://\(host)/\(apiVersion)" }
    private var mediaURL: String { "\(base)/{ig-user-id}/media" }

    private func quotaCheck() -> PlannedRequest {
        PlannedRequest(step: "check publishing quota", .GET,
                       "\(base)/{ig-user-id}/content_publishing_limit",
                       body: .form(["fields": "quota_usage,config", "access_token": "{access-token}"]))
    }

    private func imageContainer(item: Int, extra: [String: String]) -> [PlannedRequest] {
        var form = extra
        form["image_url"] = "{public-image-url-\(item)}"
        form["access_token"] = "{access-token}"
        return [PlannedRequest(step: "create image container \(item)", .POST, mediaURL, body: .form(form))]
    }

    private func videoContainer(item: Int, asset: MediaAsset, mediaType: String,
                                extra: [String: String]) -> [PlannedRequest] {
        var form = extra
        form["media_type"] = mediaType
        form["upload_type"] = "resumable"
        form["access_token"] = "{access-token}"
        return [
            PlannedRequest(step: "create video container \(item)", .POST, mediaURL, body: .form(form)),
            PlannedRequest(step: "upload video \(item) from device", .POST,
                           "https://rupload.facebook.com/ig-api-upload/\(apiVersion)/{container-id-\(item)}",
                           headers: ["Authorization": "OAuth {access-token}", "offset": "0",
                                     "file_size": String(asset.byteCount)],
                           body: .mediaBytes(item: item, range: nil)),
            PlannedRequest(step: "wait for video \(item) processing", .GET,
                           "\(base)/{container-id-\(item)}",
                           body: .form(["fields": "status_code", "access_token": "{access-token}"]),
                           polls: true),
        ]
    }

    private func publish(container: String) -> PlannedRequest {
        PlannedRequest(step: "publish", .POST, "\(base)/{ig-user-id}/media_publish",
                       body: .form(["creation_id": container, "access_token": "{access-token}"]))
    }

    // MARK: Validation

    func validateCaption(_ caption: String) -> [PlanIssue] {
        var issues: [PlanIssue] = []
        if caption.count > limits.captionMaxCharacters {
            issues.append(PlanIssue("ig.caption.length", .error,
                                    "Captions are limited to \(limits.captionMaxCharacters) characters.",
                                    evidence: .reported))
        }
        let hashtags = caption.split(whereSeparator: { $0.isWhitespace }).filter { $0.hasPrefix("#") }.count
        if hashtags > limits.maxHashtags {
            issues.append(PlanIssue("ig.caption.hashtags", .error,
                                    "At most \(limits.maxHashtags) hashtags.", evidence: .reported))
        }
        return issues
    }

    func validateImage(_ a: MediaAsset, item: Int, checkAspect: Bool = true) -> [PlanIssue] {
        var issues: [PlanIssue] = []
        if a.isVideo {
            return [PlanIssue("ig.image.kind", .error, "Expected a photo.", evidence: .theoretical, item: item)]
        }
        if !limits.imageContainers.contains(a.container) {
            issues.append(PlanIssue("ig.image.format", .error,
                                    "Instagram's API takes JPEG only; convert \(a.container.rawValue.uppercased()) on the device first.",
                                    evidence: .reported, item: item, fix: .convertToJPEG))
        }
        if a.byteCount > limits.imageMaxBytes {
            issues.append(PlanIssue("ig.image.size", .error, "Photos must be 8 MB or smaller.",
                                    evidence: .reported, item: item, fix: .compressBelow(bytes: limits.imageMaxBytes)))
        }
        if checkAspect && !limits.imageAspect.contains(a.aspectRatio) {
            issues.append(PlanIssue("ig.image.aspect", .error,
                                    "Aspect ratio must be between 4:5 and 1.91:1.",
                                    evidence: .reported, item: item,
                                    fix: .cropToAspect(min: limits.imageAspect.lowerBound, max: limits.imageAspect.upperBound)))
        }
        if !limits.imageWidth.contains(a.width) {
            issues.append(PlanIssue("ig.image.width", .warning,
                                    "Instagram rescales photos outside \(limits.imageWidth.lowerBound)–\(limits.imageWidth.upperBound) px wide.",
                                    evidence: .reported, item: item,
                                    fix: a.width > limits.imageWidth.upperBound ? .resizeLongEdge(to: limits.imageWidth.upperBound) : nil))
        }
        return issues
    }

    func validateVideo(_ a: MediaAsset, item: Int, duration: ClosedRange<TimeInterval>, maxBytes: Int64) -> [PlanIssue] {
        var issues: [PlanIssue] = []
        guard a.isVideo else {
            return [PlanIssue("ig.video.kind", .error, "Expected a video.", evidence: .theoretical, item: item)]
        }
        if !limits.videoContainers.contains(a.container) {
            issues.append(PlanIssue("ig.video.format", .error, "Use MP4 or MOV.",
                                    evidence: .reported, item: item, fix: .transcodeToMP4))
        }
        if let d = a.duration {
            if d < duration.lowerBound {
                issues.append(PlanIssue("ig.video.short", .error,
                                        "Video must be at least \(Int(duration.lowerBound)) s.",
                                        evidence: .reported, item: item))
            } else if d > duration.upperBound {
                issues.append(PlanIssue("ig.video.long", .error,
                                        "Video must be \(Int(duration.upperBound)) s or shorter.",
                                        evidence: .reported, item: item, fix: .trimTo(seconds: duration.upperBound)))
            }
        } else {
            issues.append(PlanIssue("ig.video.duration-unknown", .error, "Video duration is unknown.",
                                    evidence: .theoretical, item: item))
        }
        if a.byteCount > maxBytes {
            issues.append(PlanIssue("ig.video.size", .error, "Video is larger than \(maxBytes / .mb) MB.",
                                    evidence: .reported, item: item, fix: .compressBelow(bytes: maxBytes)))
        }
        if let fps = a.frameRate, !limits.videoFrameRate.contains(fps) {
            issues.append(PlanIssue("ig.video.fps", .error, "Frame rate must be 23–60 fps.",
                                    evidence: .reported, item: item, fix: .transcodeToMP4))
        }
        return issues
    }
}
