import Foundation

/// Where a classification came from.
public enum RouteSource: String, Codable, Sendable {
    /// `decidePolicyFor navigationAction` (full page load, back/forward, form submit).
    case navigation
    /// KVO on `WKWebView.url` (fires for `history.pushState` in practice; verify on device).
    case urlObserver
    /// The injected route observer script (`RouteObserverScript`).
    case script
    /// A native toolbar shortcut.
    case shortcut
}

/// One debug-log line. By construction it holds no URL, path, query, title or page
/// content: only our own rule id and enums. Usernames, DM thread ids and post ids
/// therefore never reach the log.
public struct RouteLogEntry: Equatable, Sendable, Identifiable {
    public let id: Int
    public let date: Date
    public let platform: Platform
    public let source: RouteSource
    public let category: RouteCategory
    public let action: RouteAction
    public let ruleID: String

    public var summary: String {
        "\(source.rawValue) · \(category.rawValue) · \(action.rawValue) · \(ruleID)"
    }
}

/// In-memory ring buffer for the debug screen. Never persisted, never sent anywhere.
public struct RouteLog: Sendable {
    public private(set) var entries: [RouteLogEntry] = []
    public let capacity: Int
    private var nextID = 0

    public init(capacity: Int = 200) {
        self.capacity = max(1, capacity)
    }

    public mutating func record(_ decision: RouteDecision, platform: Platform,
                                source: RouteSource, date: Date = Date()) {
        entries.append(RouteLogEntry(id: nextID, date: date, platform: platform, source: source,
                                     category: decision.category, action: decision.action,
                                     ruleID: decision.ruleID))
        nextID += 1
        if entries.count > capacity {
            entries.removeFirst(entries.count - capacity)
        }
    }

    public mutating func clear() { entries.removeAll() }

    /// Counts of redirected categories: a quick "how often did the feed try to appear" view.
    public var redirectCounts: [RouteCategory: Int] {
        entries.filter { $0.action == .redirect }
            .reduce(into: [:]) { $0[$1.category, default: 0] += 1 }
    }
}
