import Foundation

// Official-API composer: pure planning, no networking.
//
// These types describe what a native "publish" composer would send to the
// Instagram Platform (Instagram API with Instagram Login) and the TikTok Content
// Posting API, and check the user's media against the documented constraints
// *before* anything is uploaded. Nothing here performs a request, holds a token,
// or knows a real account id: requests carry `{placeholders}` that a future
// network layer would fill. See STRATEGY.md §6 for the backend this would need.
//
// Every constraint carries an evidence label. As of 5 Dec 2026 none is better
// than a search-engine extract of the official docs (developers.facebook.com and
// developers.tiktok.com were unreachable from the research machine), so all
// numbers are configurable and should be re-checked against the live docs before
// any implementation.

/// How sure we are of a constraint. Mirrors the labels in STRATEGY.md.
public enum EvidenceLevel: String, Codable, Sendable {
    /// Read in official documentation.
    case verifiedDoc = "VERIFIED-DOC"
    /// Official documentation seen only as a search-engine extract.
    case docExtract = "DOC*"
    /// A credible third party (developer guides, vendor blogs).
    case reported = "REPORTED"
    /// Our own reasoning.
    case theoretical = "THEORETICAL"
}

/// Media file formats a phone is likely to hand the composer.
public enum MediaContainer: String, Codable, CaseIterable, Sendable {
    case jpeg, png, heic, webp, gif
    case mp4, mov, webm

    public var isVideo: Bool { [.mp4, .mov, .webm].contains(self) }
}

/// Metadata about one picked photo or video. The app reads this locally (e.g.
/// from PhotoKit / AVAsset). `localID` is an opaque on-device handle that never
/// leaves the device.
public struct MediaAsset: Codable, Equatable, Sendable {
    public var localID: String
    public var container: MediaContainer
    public var byteCount: Int64
    public var width: Int
    public var height: Int
    /// Seconds; videos only.
    public var duration: TimeInterval?
    /// Frames per second; videos only.
    public var frameRate: Double?

    public init(localID: String, container: MediaContainer, byteCount: Int64,
                width: Int, height: Int, duration: TimeInterval? = nil, frameRate: Double? = nil) {
        self.localID = localID
        self.container = container
        self.byteCount = byteCount
        self.width = width
        self.height = height
        self.duration = duration
        self.frameRate = frameRate
    }

    public var isVideo: Bool { container.isVideo }
    /// width / height.
    public var aspectRatio: Double { height == 0 ? 0 : Double(width) / Double(height) }
}

/// Something the composer can do on the device to make media acceptable.
public enum MediaFix: Equatable, Sendable {
    case convertToJPEG
    case transcodeToMP4
    case cropToAspect(min: Double, max: Double)
    case trimTo(seconds: TimeInterval)
    case compressBelow(bytes: Int64)
    case resizeLongEdge(to: Int)
}

public struct PlanIssue: Equatable, Sendable {
    public enum Severity: String, Sendable { case error, warning }

    /// Stable code for tests and UI mapping, e.g. `ig.image.format`.
    public let code: String
    public let severity: Severity
    public let message: String
    public let evidence: EvidenceLevel
    /// Index of the media item the issue is about, if any.
    public let itemIndex: Int?
    public let fix: MediaFix?

    public init(_ code: String, _ severity: Severity, _ message: String,
                evidence: EvidenceLevel, item: Int? = nil, fix: MediaFix? = nil) {
        self.code = code
        self.severity = severity
        self.message = message
        self.evidence = evidence
        self.itemIndex = item
        self.fix = fix
    }
}

/// One HTTP request the network layer would make. Values in `{braces}` are
/// placeholders; the plan never contains a token, an account id or a URL to the
/// user's media.
public struct PlannedRequest: Equatable, Sendable {
    public enum Method: String, Sendable { case GET, POST, PUT }
    public enum Body: Equatable, Sendable {
        case none
        /// Form or query parameters, sorted by key for stable tests.
        case form([String: String])
        /// A JSON object, written as canonical JSON text for readability and tests.
        case json(String)
        /// Raw bytes of a local media item (or a byte range of it).
        case mediaBytes(item: Int, range: ClosedRange<Int64>?)
    }

    public let step: String
    public let method: Method
    /// `https://host/path`, possibly with `{placeholders}`.
    public let url: String
    public let headers: [String: String]
    public let body: Body
    /// True if the request is repeated until a status says "finished".
    public let polls: Bool

    public init(step: String, _ method: Method, _ url: String, headers: [String: String] = [:],
                body: Body = .none, polls: Bool = false) {
        self.step = step
        self.method = method
        self.url = url
        self.headers = headers
        self.body = body
        self.polls = polls
    }
}

/// Server-side capabilities a plan depends on. The PoC has no server; this is how
/// the plan says what a minimal backend would have to provide (STRATEGY.md §6).
public enum ServerNeed: String, Codable, CaseIterable, Sendable {
    /// OAuth authorization-code exchange that needs the app secret.
    case tokenExchange
    /// Token refresh that needs the app secret (TikTok).
    case tokenRefresh
    /// A short-lived public HTTPS URL for an image (Instagram fetches by URL).
    case publicMediaURL
    /// Media on a domain verified with the platform (TikTok PULL_FROM_URL).
    case verifiedDomainMedia
}

public struct PublishingPlan: Equatable, Sendable {
    public let platform: Platform
    public let summary: String
    public let steps: [PlannedRequest]
    public let issues: [PlanIssue]
    /// How many units of the platform's publishing quota this consumes.
    public let quotaCost: Int
    public let serverNeeds: Set<ServerNeed>

    public var errors: [PlanIssue] { issues.filter { $0.severity == .error } }
    public var isPublishable: Bool { errors.isEmpty }
}

enum JSONText {
    /// Canonical JSON text (sorted keys) for a JSON-compatible value.
    static func encode(_ object: Any) -> String {
        guard JSONSerialization.isValidJSONObject(object),
              let data = try? JSONSerialization.data(withJSONObject: object, options: [.sortedKeys, .withoutEscapingSlashes]),
              let text = String(data: data, encoding: .utf8) else { return "{}" }
        return text
    }
}

extension Int64 {
    public static let kb: Int64 = 1024
    public static let mb: Int64 = 1024 * 1024
    public static let gb: Int64 = 1024 * 1024 * 1024
}
