import Foundation

/// A rolling-window counter (e.g. "100 posts per 24 h").
///
/// The local count is a guide for the UI ("3 posts left today"); the platform's
/// own number is authoritative. `reconcile` adopts a higher server-reported usage
/// conservatively: the padding events are dated "now", so they expire later than
/// the real ones and the remaining count errs low, never high.
public struct RollingQuota: Codable, Equatable, Sendable {
    public var limit: Int
    public var window: TimeInterval
    public private(set) var events: [Date] = []

    public init(limit: Int, window: TimeInterval) {
        self.limit = limit
        self.window = window
    }

    public func used(at now: Date) -> Int {
        events.filter { now.timeIntervalSince($0) < window && $0 <= now }.count
    }

    public func remaining(at now: Date) -> Int { max(0, limit - used(at: now)) }

    public func canSpend(_ units: Int = 1, at now: Date) -> Bool { remaining(at: now) >= units }

    /// When enough units will have expired to spend `units`. `now` if already possible.
    public func nextAvailable(_ units: Int = 1, at now: Date) -> Date? {
        guard units <= limit else { return nil }
        if canSpend(units, at: now) { return now }
        let live = events.filter { now.timeIntervalSince($0) < window && $0 <= now }.sorted()
        let mustExpire = live.count + units - limit
        guard mustExpire > 0, mustExpire <= live.count else { return now }
        return live[mustExpire - 1].addingTimeInterval(window)
    }

    public mutating func record(_ units: Int = 1, at now: Date) {
        prune(now)
        events.append(contentsOf: Array(repeating: now, count: max(0, units)))
    }

    /// Adopt the platform's view. `serverLimit` replaces `limit` when given (Meta's
    /// docs state both 50 and 100; `content_publishing_limit` says which applies).
    public mutating func reconcile(serverUsed: Int, serverLimit: Int? = nil, at now: Date) {
        if let serverLimit, serverLimit > 0 { limit = serverLimit }
        prune(now)
        let local = used(at: now)
        if serverUsed > local {
            events.append(contentsOf: Array(repeating: now, count: serverUsed - local))
        }
    }

    mutating func prune(_ now: Date) {
        events.removeAll { now.timeIntervalSince($0) >= window }
    }
}

/// Per-account publishing ledger for the official-API composer. Kept on device.
public struct PublishLedger: Codable, Equatable, Sendable {
    /// Instagram: 100 API-published posts per rolling 24 h (docs also say 50) [DOC*/REPORTED].
    public var instagramPosts = RollingQuota(limit: 100, window: 24 * 3600)
    /// Instagram: 400 containers per rolling 24 h [REPORTED].
    public var instagramContainers = RollingQuota(limit: 400, window: 24 * 3600)
    /// TikTok: about 15 direct posts per creator per day, shared across all API
    /// clients [REPORTED]. The real cap is enforced server-side (`spam_risk_too_many_posts`).
    public var tiktokPosts = RollingQuota(limit: 15, window: 24 * 3600)
    /// TikTok: 6 init requests per minute per user token [REPORTED].
    public var tiktokInits = RollingQuota(limit: 6, window: 60)

    public init() {}

    /// Problems spending `plan` now would hit. Empty = go.
    public func check(_ plan: PublishingPlan, at now: Date) -> [PlanIssue] {
        switch plan.platform {
        case .instagram:
            var issues: [PlanIssue] = []
            if !instagramPosts.canSpend(plan.quotaCost, at: now) {
                issues.append(PlanIssue("ig.quota.posts", .error,
                                        "Instagram's daily publishing limit for apps is reached. Try again later.",
                                        evidence: .docExtract))
            }
            let containers = Self.instagramContainerCount(plan)
            if !instagramContainers.canSpend(containers, at: now) {
                issues.append(PlanIssue("ig.quota.containers", .error,
                                        "Too many uploads started today.", evidence: .reported))
            }
            return issues
        case .tiktok:
            var issues: [PlanIssue] = []
            if !tiktokPosts.canSpend(plan.quotaCost, at: now) {
                issues.append(PlanIssue("tt.quota.posts", .error,
                                        "TikTok's daily posting limit for this account is probably reached.",
                                        evidence: .reported))
            }
            if !tiktokInits.canSpend(1, at: now) {
                issues.append(PlanIssue("tt.quota.rate", .warning,
                                        "Wait a minute before starting another upload.", evidence: .reported))
            }
            return issues
        }
    }

    /// Records a successful publish.
    public mutating func record(_ plan: PublishingPlan, at now: Date) {
        switch plan.platform {
        case .instagram:
            instagramPosts.record(plan.quotaCost, at: now)
            instagramContainers.record(Self.instagramContainerCount(plan), at: now)
        case .tiktok:
            tiktokPosts.record(plan.quotaCost, at: now)
            tiktokInits.record(1, at: now)
        }
    }

    static func instagramContainerCount(_ plan: PublishingPlan) -> Int {
        plan.steps.filter { $0.method == .POST && $0.url.hasSuffix("/{ig-user-id}/media") }.count
    }
}
