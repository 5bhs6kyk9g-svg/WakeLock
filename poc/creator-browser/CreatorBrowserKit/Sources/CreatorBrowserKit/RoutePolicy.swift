import Foundation

/// Classifies URLs (from `decidePolicyFor`) and SPA paths (from the route observer)
/// into allow / redirect / block.
///
/// Pure value type: no WebKit, no state, no logging. The web view controller owns
/// the side effects.
public struct RoutePolicy: Sendable {
    public let platform: Platform
    public let rules: PlatformRules
    private let compiled: [(RouteRule, PathPattern)]

    public init(rules: PlatformRules) {
        self.platform = rules.platform
        self.rules = rules
        self.compiled = rules.routes.map { ($0, PathPattern($0.pattern)) }
    }

    /// Schemes WebKit uses internally for blobs, previews and empty frames.
    static let internalSchemes: Set<String> = ["about", "blob", "data"]

    // MARK: Full navigations

    /// Classify a navigation seen by `webView(_:decidePolicyFor:decisionHandler:)`.
    ///
    /// - Parameter isMainFrame: subframe navigations (iframes for embeds, captcha
    ///   widgets, payment frames) are allowed so that login challenges keep working;
    ///   the route policy is about the top-level page the user is looking at.
    public func decide(url: URL, isMainFrame: Bool) -> RouteDecision {
        let scheme = (url.scheme ?? "").lowercased()

        if Self.internalSchemes.contains(scheme) {
            // about:blank as a main-frame load is harmless; data:/blob: as a top-level
            // document is unusual and could be used to show arbitrary content.
            if !isMainFrame || url.absoluteString == "about:blank" {
                return RouteDecision(action: .allow, category: .internalPage, ruleID: "scheme.internal")
            }
            return RouteDecision(action: .block, category: .internalPage, ruleID: "scheme.internal.main",
                                 message: "This page type isn't supported here.")
        }

        if scheme != "https" && scheme != "http" {
            // instagram://, snssdk1233://, intent://, itms-apps://, mailto:, tel: …
            // The native apps are shielded in Creator Mode; never hand off.
            return RouteDecision(action: .block, category: .appHandoff, ruleID: "scheme.app",
                                 message: "Links that open other apps are turned off in Creator Browser.")
        }

        if !isMainFrame {
            return RouteDecision(action: .allow, category: .internalPage, ruleID: "frame.sub")
        }

        let host = (url.host ?? "").lowercased()

        if rules.ssoHosts.contains(host) {
            return RouteDecision(action: .block, category: .sso, ruleID: "host.sso",
                                 message: "Sign-in with Google, Apple or Facebook doesn't work inside an in-app browser. Use your \(rules.displayName) username and password, or use the \(rules.displayName) app.")
        }

        if let extra = rules.extraHosts.first(where: { $0.host == host }) {
            return RouteDecision(action: .allow, category: extra.category, ruleID: "host.extra:\(extra.host)")
        }

        guard rules.primaryHosts.contains(host) else {
            return RouteDecision(action: .block, category: .offPlatform, ruleID: "host.other",
                                 message: "Creator Browser only opens \(rules.displayName). Other links are turned off.")
        }

        return decide(path: url.path)
    }

    // MARK: SPA route changes

    /// Classify a path reported by the route observer (KVO on `WKWebView.url`, or the
    /// injected script). The path is never stored.
    public func decide(path rawPath: String) -> RouteDecision {
        let path = RoutePath.normalize(rawPath)
        let first = RoutePath.segments(path).first.map(String.init)

        for (rule, pattern) in compiled {
            if rule.exceptReserved == true, let first, rules.reservedFirstSegments.contains(first) {
                continue
            }
            if pattern.matches(normalizedPath: path) {
                return decision(for: rule.action, category: rule.category, ruleID: rule.id)
            }
        }
        return decision(for: rules.defaultAction, category: .unknown, ruleID: "default")
    }

    private func decision(for action: RouteAction, category: RouteCategory, ruleID: String) -> RouteDecision {
        switch action {
        case .allow:
            return RouteDecision(action: .allow, category: category, ruleID: ruleID)
        case .redirect:
            return RouteDecision(action: .redirect, category: category, ruleID: ruleID,
                                 redirectPath: rules.landingPath)
        case .block:
            return RouteDecision(action: .block, category: category, ruleID: ruleID,
                                 message: "This part of \(rules.displayName) is hidden in Creator Browser.")
        }
    }

    // MARK: Helpers

    /// `https://<first primary host><path>`.
    public func url(forPath path: String) -> URL? {
        guard let host = rules.primaryHosts.first(where: { $0.hasPrefix("www.") }) ?? rules.primaryHosts.first else {
            return nil
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = path.hasPrefix("/") ? path : "/" + path
        return components.url
    }

    public var landingURL: URL? { url(forPath: rules.landingPath) }
}
