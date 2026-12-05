import Foundation

/// Closes the "item-to-item" leak that a URL allowlist cannot close on its own
/// (FEASIBILITY.md §4).
///
/// The problem: `/reel/<id>`, `/p/<id>` and `/@user/video/<id>` are allowed
/// because a creator needs to open a reel a friend sent, or their own post, to
/// read and answer comments. But each single-item viewer can move to the *next*
/// single item (swipe to the next reel, "More posts from…" grid, TikTok's
/// next-video arrow, item → someone's profile → their item …). Every step stays
/// inside an allowed pattern, so a pure path policy lets an endless chain through.
///
/// The fix is a small amount of **route history** (categories only):
///
/// - **Anchors.** Some categories are where a creator legitimately *starts*
///   opening items: the inbox, notifications, the composer, Studio, settings, or a
///   native shortcut. Reaching an anchor resets the chain.
/// - **Neutral.** Profiles, auth pages and internal pages neither reset nor
///   count. A profile hop (`item → profile → item`) therefore still counts as a
///   chain: this is the cross-user leak.
/// - **Items.** Each *new* single item since the last anchor increments the
///   chain. Above `maxItemsPerChain` the navigation is refused.
/// - **Rolling budget.** Independently, at most `maxItemsPerWindow` single items
///   in any `window` seconds, so "anchor, item, anchor, item…" can't become a
///   slow feed either.
/// - **Re-visits are free.** Going back to an item already counted in this chain
///   (back swipe, closing a modal) does not count again.
///
/// It stores no paths: only an in-memory `Int` hash per item already seen in the
/// current chain, used for de-duplication (three observers report the same route
/// change). Hashes are seeded per process (`Hasher`) and never persisted or logged.
public struct ChainGuard: Sendable {
    public struct Config: Codable, Equatable, Sendable {
        /// Single items allowed after one anchor before the next one is refused.
        /// 1 = "open the item you were sent, nothing after it" (strictest useful value).
        public var maxItemsPerChain: Int
        /// Rolling budget across chains. `nil` = no budget.
        public var maxItemsPerWindow: Int?
        /// Length of the rolling window in seconds.
        public var window: TimeInterval
        /// Categories that start (reset) a chain.
        public var anchors: Set<RouteCategory>
        /// Whether a single item may be the very first page of a session (e.g. a
        /// restored tab). Default false: a session must start at an anchor.
        public var allowItemWithoutAnchor: Bool

        public init(maxItemsPerChain: Int = 1,
                    maxItemsPerWindow: Int? = 10,
                    window: TimeInterval = 10 * 60,
                    anchors: Set<RouteCategory> = ChainGuard.defaultAnchors,
                    allowItemWithoutAnchor: Bool = false) {
            self.maxItemsPerChain = maxItemsPerChain
            self.maxItemsPerWindow = maxItemsPerWindow
            self.window = window
            self.anchors = anchors
            self.allowItemWithoutAnchor = allowItemWithoutAnchor
        }

        public static let strict = Config(maxItemsPerChain: 1, maxItemsPerWindow: 6)
        public static let relaxed = Config(maxItemsPerChain: 3, maxItemsPerWindow: 20)
        public static let off = Config(maxItemsPerChain: .max, maxItemsPerWindow: nil)
    }

    public static let defaultAnchors: Set<RouteCategory> = [
        .inbox, .notifications, .create, .manage, .settings,
    ]

    /// Categories that neither reset nor count.
    public static let neutral: Set<RouteCategory> = [.profile, .auth, .internalPage]

    public enum Verdict: Equatable, Sendable {
        /// Let it through. `count` is the position of this item in its chain (0 for non-items).
        case allow(count: Int)
        /// Refuse: an item reached from another item beyond the cap.
        case chainCapReached(limit: Int)
        /// Refuse: too many items in the rolling window.
        case windowBudgetReached(limit: Int)
        /// Refuse: an item with no anchor earlier in this session.
        case noAnchor
    }

    public let config: Config
    public private(set) var chainCount = 0
    private var seenInChain: Set<Int> = []
    private var itemTimes: [Date] = []
    private var hasAnchor = false
    private var lastKey: Int?

    public init(config: Config = Config()) {
        self.config = config
    }

    /// Records a navigation the base policy has already **allowed**, and says whether
    /// the chain rules allow it too. Call once per route change; repeats of the same
    /// path (from several observers) are recognised and not double-counted.
    ///
    /// - Parameters:
    ///   - category: from `RouteDecision.category`.
    ///   - path: the raw path. Hashed for de-duplication, never stored.
    ///   - fromNativeShortcut: a native toolbar tap. Always an anchor.
    public mutating func evaluate(category: RouteCategory, path: String,
                                  fromNativeShortcut: Bool = false,
                                  now: Date = Date()) -> Verdict {
        let key = Self.key(for: path)
        if key == lastKey { return .allow(count: category == .singleItem ? chainCount : 0) }

        if fromNativeShortcut || config.anchors.contains(category) {
            resetChain()
            hasAnchor = true
            lastKey = key
            return .allow(count: 0)
        }

        guard category == .singleItem else {
            // Neutral or anything else the base policy allowed: no effect on the chain.
            lastKey = key
            return .allow(count: 0)
        }

        if seenInChain.contains(key) {
            // Back to an item already counted in this chain.
            lastKey = key
            return .allow(count: chainCount)
        }

        if !hasAnchor && !config.allowItemWithoutAnchor {
            return .noAnchor
        }
        if chainCount >= config.maxItemsPerChain {
            return .chainCapReached(limit: config.maxItemsPerChain)
        }
        if let budget = config.maxItemsPerWindow {
            itemTimes.removeAll { now.timeIntervalSince($0) >= config.window }
            if itemTimes.count >= budget {
                return .windowBudgetReached(limit: budget)
            }
        }

        chainCount += 1
        seenInChain.insert(key)
        itemTimes.append(now)
        lastKey = key
        return .allow(count: chainCount)
    }

    /// Forget everything (new browser session, sign-out).
    public mutating func reset() {
        resetChain()
        itemTimes.removeAll()
        hasAnchor = false
        lastKey = nil
    }

    private mutating func resetChain() {
        chainCount = 0
        seenInChain.removeAll()
    }

    static func key(for path: String) -> Int {
        var h = Hasher()
        h.combine(RoutePath.normalize(path))
        return h.finalize()
    }
}

extension ChainGuard.Verdict {
    public var isAllowed: Bool {
        if case .allow = self { return true }
        return false
    }

    /// Rule id for the debug log. Ours, never the user's.
    public var ruleID: String {
        switch self {
        case .allow: return "chain.ok"
        case .chainCapReached: return "chain.cap"
        case .windowBudgetReached: return "chain.budget"
        case .noAnchor: return "chain.no-anchor"
        }
    }

    public var message: String? {
        switch self {
        case .allow: return nil
        case .chainCapReached:
            return "You opened what you came for. Moving from post to post is turned off; go back to your inbox or notifications to open another."
        case .windowBudgetReached:
            return "You've opened a lot of single posts in the last few minutes. Take a break or come back later."
        case .noAnchor:
            return "Open posts from your inbox, notifications or Studio."
        }
    }
}

extension RouteDecision {
    /// Applies a chain verdict to an allowed decision. A refused item becomes a
    /// `.block` carrying `recovery = .goBack`, so the controller returns the user
    /// to the page they came from (normally the anchor) rather than the landing page.
    public func applying(_ verdict: ChainGuard.Verdict) -> RouteDecision {
        guard action == .allow, !verdict.isAllowed else { return self }
        return RouteDecision(action: .block, category: category, ruleID: verdict.ruleID,
                             message: verdict.message, recovery: .goBack)
    }
}
