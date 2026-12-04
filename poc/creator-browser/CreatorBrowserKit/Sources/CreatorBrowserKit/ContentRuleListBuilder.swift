import Foundation

/// Builds the JSON for a `WKContentRuleList` that hides feed elements with
/// `css-display-none`. This is the second layer behind `RoutePolicy`.
///
/// Limits to keep in mind (see RESEARCH.md §6):
/// - Content rules are compiled once and cannot see SPA route changes, so a selector
///   applies on every page of the platform's domains. Only use selectors that are
///   safe everywhere (e.g. links to `/reels/`), not "the third div on the home page".
/// - `if-domain` and `unless-domain` cannot be combined in one rule.
/// - Whether one invalid selector breaks the whole list or only that rule is
///   unverified; the PoC compiles one rule per selector so a device test can tell.
public enum ContentRuleListBuilder {
    public struct Options: Sendable {
        /// Include rules not yet confirmed on a device. `true` in the PoC.
        public var includeUnverified: Bool
        public init(includeUnverified: Bool = true) { self.includeUnverified = includeUnverified }
    }

    /// Identifier for `WKContentRuleListStore`. Includes the rules version so a new
    /// version compiles fresh instead of reusing a stale cached list.
    public static func identifier(platform: Platform, rulesVersion: String) -> String {
        let safe = rulesVersion.map { $0.isLetter || $0.isNumber ? $0 : "-" }
        return "creator-browser.\(platform.rawValue).\(String(safe))"
    }

    /// Returns a JSON array string, or `"[]"` if there is nothing to hide.
    public static func json(for rules: PlatformRules, options: Options = .init()) -> String {
        let domains = (rules.primaryHosts + rules.extraHosts.map(\.host)).map { "*" + $0 }
        let entries: [[String: Any]] = rules.hideRules
            .filter { options.includeUnverified || $0.verified }
            .map { rule -> [String: Any] in
                [
                    "trigger": ["url-filter": ".*", "if-domain": domains] as [String: Any],
                    "action": ["type": "css-display-none", "selector": rule.selector],
                ]
            }
        guard !entries.isEmpty,
              let data = try? JSONSerialization.data(withJSONObject: entries, options: [.sortedKeys]),
              let string = String(data: data, encoding: .utf8)
        else { return "[]" }
        return string
    }
}
