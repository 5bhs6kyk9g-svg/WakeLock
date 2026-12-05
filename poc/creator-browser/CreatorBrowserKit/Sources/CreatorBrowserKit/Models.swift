import Foundation

/// A social platform the Creator Browser can host.
public enum Platform: String, Codable, CaseIterable, Sendable {
    case instagram
    case tiktok
}

/// What kind of surface a URL or SPA route represents.
///
/// Categories are deliberately coarse. They exist so the debug screen and the
/// device-test matrix can talk about "a feed leak" without logging the URL itself.
public enum RouteCategory: String, Codable, CaseIterable, Sendable {
    // Allowed by default
    case create         // compose / upload flows
    case inbox          // direct messages
    case profile        // a profile page (own or someone else's)
    case notifications  // activity / notifications
    case manage         // content management, e.g. TikTok Studio
    case settings       // account settings, Accounts Center
    case auth           // login, 2FA, checkpoint / challenge pages
    case singleItem     // one post / one video (known leak path: "more posts" below)

    // Redirected by default
    case feed           // home feed
    case explore
    case reels          // Reels tab, short-video feed
    case stories        // other people's stories tray / viewer
    case live
    case search
    case forYou         // TikTok For You / Following feeds

    // Not a page on the platform
    case sso            // third-party identity provider (Google, Apple, Facebook)
    case appHandoff     // custom scheme that would open a native app
    case offPlatform    // any other website
    case internalPage   // about:blank, blob:, data: in subframes
    case unknown        // matched no rule
}

/// What the browser should do with a navigation or a route change.
public enum RouteAction: String, Codable, Sendable {
    /// Let it load / stay.
    case allow
    /// Cancel it and load the platform's landing page instead.
    case redirect
    /// Cancel it and explain why in native UI (no navigation happens).
    case block
}

/// The result of classifying a URL or path. Contains no part of the URL.
public struct RouteDecision: Equatable, Sendable {
    public let action: RouteAction
    public let category: RouteCategory
    /// The id of the rule that matched (e.g. `ig.inbox.thread`), or a synthetic id
    /// such as `default`, `host.sso`, `scheme.app`. Safe to log: it is ours, not the user's.
    public let ruleID: String
    /// Only for `.redirect`: the path to load instead.
    public let redirectPath: String?
    /// Only for `.block`: a short, user-facing reason.
    public let message: String?
    /// Only for `.block` of a route that is already on screen (SPA change): how to
    /// get the user off it. `nil` means "load the landing page" (the old behaviour).
    public let recovery: RouteRecovery?

    public init(action: RouteAction, category: RouteCategory, ruleID: String,
                redirectPath: String? = nil, message: String? = nil,
                recovery: RouteRecovery? = nil) {
        self.action = action
        self.category = category
        self.ruleID = ruleID
        self.redirectPath = redirectPath
        self.message = message
        self.recovery = recovery
    }
}

/// How the controller should leave a blocked page that is already showing.
public enum RouteRecovery: String, Codable, Sendable {
    /// `webView.goBack()`, falling back to the landing page if there is no history.
    case goBack
    /// Load the landing page.
    case landing
}

/// How the web view presents itself to the site.
///
/// `desktopContentMode` uses `WKWebpagePreferences.preferredContentMode = .desktop`,
/// which is the same mechanism as Safari's own "Request Desktop Website" button.
/// `desktopUserAgent` sets an explicit `customUserAgent` and is the fallback if
/// content mode alone does not unlock a desktop-only flow.
public enum UserAgentMode: String, Codable, CaseIterable, Sendable {
    case webViewDefault
    case safariMobile
    case desktopContentMode
    case desktopUserAgent

    public var title: String {
        switch self {
        case .webViewDefault: return "WKWebView default"
        case .safariMobile: return "Safari-like mobile"
        case .desktopContentMode: return "Desktop (content mode)"
        case .desktopUserAgent: return "Desktop (custom UA)"
        }
    }

    /// Value for `WKWebViewConfiguration.applicationNameForUserAgent`, appended by WebKit
    /// to its default UA. WKWebView's default UA lacks the `Version/… Safari/…` tokens
    /// that some sites use to tell Safari apart from an embedded web view.
    /// Version numbers are examples; keep them current with the shipping iOS.
    public var applicationNameForUserAgent: String? {
        switch self {
        case .safariMobile: return "Version/26.0 Mobile/15E148 Safari/604.1"
        default: return nil
        }
    }

    /// Value for `WKWebView.customUserAgent` (nil = leave WebKit's default).
    public var customUserAgent: String? {
        switch self {
        case .desktopUserAgent:
            return "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/26.0 Safari/605.1.15"
        default: return nil
        }
    }

    /// Whether to ask WebKit for the desktop content mode.
    public var prefersDesktopContentMode: Bool {
        self == .desktopContentMode || self == .desktopUserAgent
    }
}
