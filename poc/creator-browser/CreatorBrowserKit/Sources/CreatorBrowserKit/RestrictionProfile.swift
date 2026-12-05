import Foundation

// MARK: - Surfaces

/// A user-facing switch. Each maps onto one or more `RouteCategory` values (and,
/// for a few rule ids, an override), so the UI talks about "Messages", not routes.
public enum Surface: String, Codable, CaseIterable, Sendable {
    /// Composer / upload (IG `/create/**`, TikTok Studio upload).
    case publish
    /// Direct messages.
    case messages
    /// Replying to comments. On Instagram comments live on the single-post page, so
    /// this also opens single items (subject to `ChainGuard`). On TikTok it is the
    /// Studio comment manager.
    case comments
    /// Activity / notifications list.
    case notifications
    /// Profile pages (own and others'). Off = no profile browsing at all.
    case profile
    /// Content management (TikTok Studio posts list, analytics).
    case manage
    /// Opening a single post or video someone sent you (DM-shared reels etc.).
    case sharedItems

    public var title: String {
        switch self {
        case .publish: return "Publish"
        case .messages: return "Messages"
        case .comments: return "Comments"
        case .notifications: return "Notifications"
        case .profile: return "Profiles"
        case .manage: return "Manage posts"
        case .sharedItems: return "Open shared posts"
        }
    }
}

/// Which surfaces each category needs. A category is allowed if **any** of its
/// surfaces is on. Categories not listed here (auth, settings, internal pages) are
/// never restricted by a profile: login and sign-out must always work.
public enum SurfaceMap {
    public static func surfaces(for category: RouteCategory, ruleID: String) -> Set<Surface>? {
        if let override = ruleOverrides[ruleID] { return override }
        switch category {
        case .create: return [.publish]
        case .inbox: return [.messages]
        case .notifications: return [.notifications]
        case .profile: return [.profile]
        case .manage: return [.manage, .publish]
        case .singleItem: return [.sharedItems, .comments]
        default: return nil
        }
    }

    /// Rule-level overrides where a category is too coarse.
    public static let ruleOverrides: [String: Set<Surface>] = [
        "tt.studio.comment": [.comments],
    ]
}

/// Lets `[Platform: …]` encode as a JSON object keyed by "instagram" / "tiktok".
extension Platform: CodingKeyRepresentable {}

// MARK: - Schedule

/// A daily window in local time, e.g. 18:00–18:30 on weekdays. `end < start`
/// crosses midnight (22:00–01:00).
public struct TimeWindow: Codable, Equatable, Sendable {
    /// ISO weekdays, 1 = Monday … 7 = Sunday. Empty = every day.
    public var weekdays: Set<Int>
    /// Minutes after local midnight, 0…1439.
    public var startMinute: Int
    public var endMinute: Int

    public init(weekdays: Set<Int> = [], start: Int, end: Int) {
        self.weekdays = weekdays
        self.startMinute = start
        self.endMinute = end
    }

    /// Convenience: `TimeWindow(hour: 18, minute: 0, durationMinutes: 30)`.
    public init(weekdays: Set<Int> = [], hour: Int, minute: Int = 0, durationMinutes: Int) {
        let start = hour * 60 + minute
        self.init(weekdays: weekdays, start: start, end: (start + durationMinutes) % 1440)
    }

    var crossesMidnight: Bool { endMinute < startMinute }
}

// MARK: - Profile

/// Per-platform restrictions.
public struct PlatformRestrictions: Codable, Equatable, Sendable {
    public var enabled: Bool
    public var surfaces: Set<Surface>
    public var chaining: ChainGuard.Config

    public init(enabled: Bool = true, surfaces: Set<Surface>, chaining: ChainGuard.Config = .init()) {
        self.enabled = enabled
        self.surfaces = surfaces
        self.chaining = chaining
    }
}

/// What a user can configure for the Creator Browser. Codable so the app can keep
/// it in UserDefaults (no server). In Committed / Locked In strictness the app
/// should only let changes take effect from the next window (not implemented here).
public struct RestrictionProfile: Codable, Equatable, Sendable {
    public enum Preset: String, Codable, CaseIterable, Sendable {
        /// Composer only. No inbox, no notifications, no single items.
        case publishOnly
        /// Messages and shared items only.
        case messagesOnly
        /// Publish, messages, comments, notifications. No profile browsing.
        case creator
        /// Everything the base rules allow.
        case full
    }

    public var name: String
    public var platforms: [Platform: PlatformRestrictions]
    /// When the browser may be opened. Empty = any time.
    public var windows: [TimeWindow]
    /// Max length of one browser session, in seconds. `nil` = no cap.
    public var sessionCap: TimeInterval?
    /// Max total browser time per local day, in seconds. `nil` = no cap.
    public var dailyCap: TimeInterval?
    /// Minimum gap between two sessions, in seconds.
    public var cooldown: TimeInterval?

    public init(name: String, platforms: [Platform: PlatformRestrictions],
                windows: [TimeWindow] = [], sessionCap: TimeInterval? = nil,
                dailyCap: TimeInterval? = nil, cooldown: TimeInterval? = nil) {
        self.name = name
        self.platforms = platforms
        self.windows = windows
        self.sessionCap = sessionCap
        self.dailyCap = dailyCap
        self.cooldown = cooldown
    }

    public static func preset(_ preset: Preset) -> RestrictionProfile {
        let surfaces: Set<Surface>
        let chaining: ChainGuard.Config
        switch preset {
        case .publishOnly:
            surfaces = [.publish]
            chaining = .strict
        case .messagesOnly:
            surfaces = [.messages, .sharedItems]
            chaining = .strict
        case .creator:
            surfaces = [.publish, .messages, .comments, .notifications, .manage, .sharedItems]
            chaining = .init()
        case .full:
            surfaces = Set(Surface.allCases)
            chaining = .relaxed
        }
        var platforms: [Platform: PlatformRestrictions] = [:]
        for p in Platform.allCases {
            platforms[p] = PlatformRestrictions(surfaces: surfaces, chaining: chaining)
        }
        return RestrictionProfile(name: preset.rawValue, platforms: platforms,
                                  sessionCap: preset == .full ? nil : 15 * 60)
    }

    public func restrictions(for platform: Platform) -> PlatformRestrictions? {
        platforms[platform]
    }
}

// MARK: - Validation

extension RestrictionProfile {
    /// Problems that would make the profile unusable against a rule set.
    public func validate(against ruleSet: RuleSet) -> [String] {
        var problems: [String] = []
        for w in windows {
            if !(0..<1440).contains(w.startMinute) || !(0..<1440).contains(w.endMinute) {
                problems.append("time window minutes must be 0…1439")
            }
            if w.startMinute == w.endMinute { problems.append("time window has zero length") }
            if w.weekdays.contains(where: { !(1...7).contains($0) }) {
                problems.append("weekday must be 1 (Mon) … 7 (Sun)")
            }
        }
        for (name, value) in [("sessionCap", sessionCap), ("dailyCap", dailyCap), ("cooldown", cooldown)] {
            if let value, value <= 0 { problems.append("\(name) must be positive") }
        }
        if let s = sessionCap, let d = dailyCap, s > d { problems.append("sessionCap exceeds dailyCap") }
        for (platform, r) in platforms where r.enabled {
            if r.chaining.maxItemsPerChain < 0 { problems.append("\(platform.rawValue): negative chain cap") }
            guard let rules = ruleSet.rules(for: platform) else {
                problems.append("\(platform.rawValue): no rules for this platform")
                continue
            }
            let policy = ProfiledRoutePolicy(rules: rules, restrictions: r)
            if policy.landingPath == nil {
                problems.append("\(platform.rawValue): no allowed page to land on with these switches")
            }
        }
        return problems
    }
}

// MARK: - Policy

/// `RoutePolicy` with a user's surface switches applied on top. Same API shape
/// as `RoutePolicy`, so the browser controller can use either.
///
/// - The base policy decides first. A profile can only make things **stricter**:
///   it never turns a redirect or block into an allow.
/// - A surface switched off turns an allowed route into a redirect to the
///   profile's landing page (rule id `profile.<surface>`).
/// - The landing page is the platform's own landing if still allowed, otherwise
///   the first allowed shortcut (publish-only → the composer).
public struct ProfiledRoutePolicy: Sendable {
    public let base: RoutePolicy
    public let restrictions: PlatformRestrictions
    /// `nil` when no page is reachable (the profile is invalid for this platform).
    public let landingPath: String?

    public init(rules: PlatformRules, restrictions: PlatformRestrictions) {
        let base = RoutePolicy(rules: rules)
        self.base = base
        self.restrictions = restrictions
        let candidates = [rules.landingPath] + rules.shortcuts.map(\.path)
        // Settings and auth pages are always reachable but are not a useful place
        // to land; a profile that leaves only those is reported as invalid.
        self.landingPath = candidates.first { path in
            let d = Self.apply(base.decide(path: path), restrictions, landing: path)
            return d.action == .allow && ![.settings, .auth].contains(d.category)
        }
    }

    public var rules: PlatformRules { base.rules }
    public var platform: Platform { base.platform }

    /// Shortcuts whose pages are allowed under this profile.
    public var shortcuts: [Shortcut] {
        rules.shortcuts.filter { decide(path: $0.path).action == .allow }
    }

    public func decide(url: URL, isMainFrame: Bool) -> RouteDecision {
        apply(base.decide(url: url, isMainFrame: isMainFrame))
    }

    public func decide(path: String) -> RouteDecision {
        apply(base.decide(path: path))
    }

    public func url(forPath path: String) -> URL? { base.url(forPath: path) }

    public var landingURL: URL? { landingPath.flatMap { base.url(forPath: $0) } }

    private func apply(_ d: RouteDecision) -> RouteDecision {
        Self.apply(d, restrictions, landing: landingPath ?? rules.landingPath)
    }

    static func apply(_ d: RouteDecision, _ r: PlatformRestrictions, landing: String) -> RouteDecision {
        if !r.enabled {
            // The whole platform is off: nothing loads except sign-in/out plumbing.
            switch d.category {
            case .auth, .settings, .internalPage, .sso, .appHandoff, .offPlatform:
                return d
            default:
                return RouteDecision(action: .block, category: d.category, ruleID: "profile.platform-off",
                                     message: "This platform is switched off in your Creator Browser settings.")
            }
        }
        switch d.action {
        case .allow:
            guard let needed = SurfaceMap.surfaces(for: d.category, ruleID: d.ruleID) else { return d }
            if needed.isDisjoint(with: r.surfaces) {
                let surface = needed.sorted { $0.rawValue < $1.rawValue }.first!
                return RouteDecision(action: .redirect, category: d.category,
                                     ruleID: "profile.\(surface.rawValue)", redirectPath: landing)
            }
            return d
        case .redirect:
            return RouteDecision(action: .redirect, category: d.category, ruleID: d.ruleID,
                                 redirectPath: landing)
        case .block:
            return d
        }
    }
}

// MARK: - Access (time windows and caps)

public enum AccessVerdict: Equatable, Sendable {
    /// May open. `until` is when the session must end (window end, session cap or
    /// daily cap, whichever is first). `nil` = no end.
    case open(until: Date?)
    case outsideWindow(nextOpen: Date?)
    case dailyCapReached
    case coolingDown(until: Date)
    case platformOff
}

extension RestrictionProfile {
    /// Whether a session may start now, and until when.
    ///
    /// - Parameters:
    ///   - usedToday: seconds of Creator Browser time already used today.
    ///   - lastSessionEnd: when the previous session ended, for `cooldown`.
    public func access(for platform: Platform, at now: Date, calendar: Calendar,
                       usedToday: TimeInterval = 0, lastSessionEnd: Date? = nil) -> AccessVerdict {
        guard platforms[platform]?.enabled == true else { return .platformOff }
        if let cooldown, let last = lastSessionEnd, now < last.addingTimeInterval(cooldown) {
            return .coolingDown(until: last.addingTimeInterval(cooldown))
        }
        var ends: [Date] = []
        if let dailyCap {
            let left = dailyCap - usedToday
            if left <= 0 { return .dailyCapReached }
            ends.append(now.addingTimeInterval(left))
        }
        if let sessionCap { ends.append(now.addingTimeInterval(sessionCap)) }
        if !windows.isEmpty {
            guard let end = currentWindowEnd(at: now, calendar: calendar) else {
                return .outsideWindow(nextOpen: nextWindowStart(after: now, calendar: calendar))
            }
            ends.append(end)
        }
        return .open(until: ends.min())
    }

    /// End of the window containing `now`, if any.
    func currentWindowEnd(at now: Date, calendar: Calendar) -> Date? {
        let startOfToday = calendar.startOfDay(for: now)
        let minute = calendar.dateComponents([.minute], from: startOfToday, to: now).minute ?? 0
        let today = Self.isoWeekday(now, calendar)
        let yesterday = today == 1 ? 7 : today - 1
        var ends: [Date] = []
        for w in windows {
            if !w.crossesMidnight {
                if Self.matches(w, today), minute >= w.startMinute, minute < w.endMinute {
                    ends.append(Self.date(startOfToday, plusMinutes: w.endMinute, calendar))
                }
            } else {
                // Started today, runs past midnight.
                if Self.matches(w, today), minute >= w.startMinute {
                    ends.append(Self.date(startOfToday, plusMinutes: 1440 + w.endMinute, calendar))
                }
                // Started yesterday, still running.
                if Self.matches(w, yesterday), minute < w.endMinute {
                    ends.append(Self.date(startOfToday, plusMinutes: w.endMinute, calendar))
                }
            }
        }
        return ends.max()
    }

    /// The next window start after `now`, within 8 days.
    func nextWindowStart(after now: Date, calendar: Calendar) -> Date? {
        let startOfToday = calendar.startOfDay(for: now)
        var best: Date?
        for dayOffset in 0...7 {
            guard let day = calendar.date(byAdding: .day, value: dayOffset, to: startOfToday) else { continue }
            let weekday = Self.isoWeekday(day, calendar)
            for w in windows where Self.matches(w, weekday) {
                let start = Self.date(day, plusMinutes: w.startMinute, calendar)
                if start > now, best.map({ start < $0 }) ?? true { best = start }
            }
            if best != nil { break }
        }
        return best
    }

    static func matches(_ w: TimeWindow, _ isoWeekday: Int) -> Bool {
        w.weekdays.isEmpty || w.weekdays.contains(isoWeekday)
    }

    /// ISO weekday (1 = Monday) regardless of the calendar's `firstWeekday`.
    static func isoWeekday(_ date: Date, _ calendar: Calendar) -> Int {
        let gregorianWeekday = calendar.component(.weekday, from: date) // 1 = Sunday
        return gregorianWeekday == 1 ? 7 : gregorianWeekday - 1
    }

    static func date(_ startOfDay: Date, plusMinutes minutes: Int, _ calendar: Calendar) -> Date {
        // Uses calendar arithmetic so DST days are handled by Foundation.
        let days = minutes / 1440
        let rest = minutes % 1440
        let day = calendar.date(byAdding: .day, value: days, to: startOfDay) ?? startOfDay
        return calendar.date(bySettingHour: rest / 60, minute: rest % 60, second: 0, of: day) ?? day
    }
}
