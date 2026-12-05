import CreatorBrowserKit
import SwiftUI
import UIKit
import WebKit

/// Owns one WKWebView for one platform and enforces the route policy.
///
/// Three independent route observers feed the same `RoutePolicy`:
/// 1. `decidePolicyFor navigationAction`: full loads, back/forward, form posts.
/// 2. KVO on `WKWebView.url`: updates on same-document (pushState) changes.
/// 3. `RouteObserverScript` in an isolated content world: posts `location.pathname`.
/// The debug log records which observer saw a change first, which is one of the
/// things the device tests need to establish.
///
/// On top of the path rules:
/// - `ProfiledRoutePolicy` applies the user's surface switches (publish-only etc.);
/// - `ChainGuard` refuses item-to-item chains (next reel, "more posts", next video)
///   that stay inside allowed path patterns (FEASIBILITY.md §4, STRATEGY.md §4);
/// - `sessionEndsAt` closes the session when the time window or cap runs out.
///
/// Privacy rules this class follows (see LEGAL_RISK.md §5):
/// - never calls `evaluateJavaScript`, never reads cookies, forms, titles or content;
/// - the only data it gets from the page is a path, used for one decision, then dropped
///   (only the most recent path per observer is kept in memory to de-duplicate);
/// - the log holds rule ids and enums only.
@MainActor
final class BrowserController: NSObject, ObservableObject {
    let platform: Platform
    let policy: ProfiledRoutePolicy
    let rulesVersion: String
    /// When the session must end (window end / session cap). `nil` = no limit.
    let sessionEndsAt: Date?
    let userAgentMode: UserAgentMode

    @Published private(set) var current: RouteDecision?
    @Published private(set) var log = RouteLog()
    /// Native cover shown while loading and while a redirect is in flight, so
    /// redirected surfaces do not flash on screen.
    @Published private(set) var isCovered = true
    @Published var notice: String?
    @Published private(set) var contentRuleStatus = "not compiled"
    @Published private(set) var screenTimeBlocked: Bool?
    @Published private(set) var lastNavigationError: String?
    @Published private(set) var canGoBack = false

    @Published private(set) var webView: WKWebView?
    private var observations: [NSKeyValueObservation] = []
    private var lastPathBySource: [RouteSource: String] = [:]
    private var recentRedirects: [Date] = []
    private var started = false
    private var chainGuard: ChainGuard
    private var sessionTimer: Task<Void, Never>?
    /// Called when the session time is up; the app closes the browser.
    var onSessionExpired: (() -> Void)?

    init(rules: PlatformRules, rulesVersion: String, userAgentMode: UserAgentMode,
         restrictions: PlatformRestrictions, sessionEndsAt: Date?) {
        self.platform = rules.platform
        self.policy = ProfiledRoutePolicy(rules: rules, restrictions: restrictions)
        self.chainGuard = ChainGuard(config: restrictions.chaining)
        self.rulesVersion = rulesVersion
        self.userAgentMode = userAgentMode
        self.sessionEndsAt = sessionEndsAt
        super.init()
    }

    var displayName: String { policy.rules.displayName }
    var shortcuts: [Shortcut] { policy.shortcuts }
    private var landingPath: String { policy.landingPath ?? policy.rules.landingPath }

    // MARK: Lifecycle

    /// Compiles the content rule list, then builds the web view and loads the landing page.
    func start() async {
        guard !started else { return }
        started = true

        let config = WKWebViewConfiguration()
        config.websiteDataStore = WebsiteDataStores.store(for: platform)
        if let appName = userAgentMode.applicationNameForUserAgent {
            config.applicationNameForUserAgent = appName
        }
        config.allowsInlineMediaPlayback = true
        // No autoplay: calmer, and less pull from any video that slips through.
        // Device test U-6 checks this does not break upload previews.
        config.mediaTypesRequiringUserActionForPlayback = .all
        config.defaultWebpagePreferences.preferredContentMode =
            userAgentMode.prefersDesktopContentMode ? .desktop : .mobile

        let controller = config.userContentController
        controller.addUserScript(WKUserScript(
            source: RouteObserverScript.source,
            injectionTime: .atDocumentStart,
            forMainFrameOnly: true,
            in: .defaultClient
        ))
        controller.add(WeakScriptHandler(self), contentWorld: .defaultClient,
                       name: RouteObserverScript.handlerName)

        if let list = await compileContentRules() {
            controller.add(list)
        }

        let webView = WKWebView(frame: .zero, configuration: config)
        webView.navigationDelegate = self
        webView.uiDelegate = self
        webView.allowsBackForwardNavigationGestures = true
        webView.customUserAgent = userAgentMode.customUserAgent
        #if DEBUG
        if #available(iOS 16.4, *) {
            // Lets a tester attach Safari Web Inspector on a Mac to check selectors.
            webView.isInspectable = true
        }
        #endif
        self.webView = webView

        observations = [
            webView.observe(\.url, options: [.new]) { [weak self] view, _ in
                let url = view.url
                Task { @MainActor in self?.handleObserved(url: url) }
            },
            webView.observe(\.canGoBack, options: [.new]) { [weak self] view, _ in
                let value = view.canGoBack
                Task { @MainActor in self?.canGoBack = value }
            },
        ]

        if let url = policy.landingURL {
            webView.load(URLRequest(url: url))
        }
        startSessionTimer()
    }

    private func startSessionTimer() {
        guard let end = sessionEndsAt else { return }
        sessionTimer = Task { [weak self] in
            let seconds = max(0, end.timeIntervalSinceNow)
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.notice = "Creator Browser time is up."
            self?.onSessionExpired?()
        }
    }

    func tearDown() {
        sessionTimer?.cancel()
        sessionTimer = nil
        chainGuard.reset()
        observations.forEach { $0.invalidate() }
        observations = []
        webView?.stopLoading()
        webView?.configuration.userContentController.removeAllScriptMessageHandlers()
        webView?.navigationDelegate = nil
        webView?.uiDelegate = nil
        webView = nil
    }

    // MARK: Native controls

    func open(_ shortcut: Shortcut) {
        guard let url = policy.url(forPath: shortcut.path) else { return }
        let decision = policy.decide(path: shortcut.path)
        record(decision, source: .shortcut)
        // A native toolbar tap is a deliberate start: it anchors a new chain.
        _ = chainGuard.evaluate(category: decision.category, path: shortcut.path, fromNativeShortcut: true)
        webView?.load(URLRequest(url: url))
    }

    func goBack() { webView?.goBack() }
    func reload() { webView?.reload() }
    func clearLog() { log.clear() }

    // MARK: Decisions

    private func record(_ decision: RouteDecision, source: RouteSource) {
        current = decision
        log.record(decision, platform: platform, source: source)
    }

    private func redirect(_ decision: RouteDecision) {
        isCovered = true
        let now = Date()
        recentRedirects = recentRedirects.filter { now.timeIntervalSince($0) < 3 } + [now]
        guard recentRedirects.count <= 5 else {
            // A redirect loop means the rules and the site disagree. Stop and say so
            // rather than hammering the site.
            webView?.stopLoading()
            notice = "Redirect loop detected (rule \(decision.ruleID)). Rules need updating."
            return
        }
        guard let path = decision.redirectPath, let url = policy.url(forPath: path) else { return }
        // Defer: this can run inside decidePolicyFor, before WebKit has processed the cancel.
        DispatchQueue.main.async { [weak self] in
            self?.webView?.load(URLRequest(url: url))
        }
    }

    /// Handles a path change seen after the fact (KVO or script).
    private func handleRouteChange(path: String, source: RouteSource) {
        let normalized = RoutePath.normalize(path)
        guard lastPathBySource[source] != normalized else { return }
        lastPathBySource[source] = normalized

        let decision = chained(policy.decide(path: path), path: path)
        record(decision, source: source)
        switch decision.action {
        case .allow:
            isCovered = false
        case .redirect:
            redirect(decision)
        case .block:
            // A SPA route classified as block is already on screen: leave it.
            notice = decision.message
            if decision.recovery == .goBack, webView?.canGoBack == true {
                isCovered = true
                webView?.goBack()
            } else {
                redirect(RouteDecision(action: .redirect, category: decision.category, ruleID: decision.ruleID,
                                       redirectPath: landingPath))
            }
        }
    }

    /// Runs an allowed decision through the chain guard. Only the path's hash is kept.
    private func chained(_ decision: RouteDecision, path: String) -> RouteDecision {
        guard decision.action == .allow else { return decision }
        return decision.applying(chainGuard.evaluate(category: decision.category, path: path))
    }

    private func handleObserved(url: URL?) {
        guard let url, let host = url.host?.lowercased(),
              policy.rules.primaryHosts.contains(host) else { return }
        handleRouteChange(path: url.path, source: .urlObserver)
    }

    fileprivate func handleScriptMessage(_ message: WKScriptMessage) {
        guard message.frameInfo.isMainFrame,
              let host = webView?.url?.host?.lowercased(),
              policy.rules.primaryHosts.contains(host),
              let path = RouteMessage.path(from: message.body)
        else { return }
        handleRouteChange(path: path, source: .script)
    }

    // MARK: Content rules

    private func compileContentRules() async -> WKContentRuleList? {
        let json = ContentRuleListBuilder.json(for: policy.rules)
        guard json != "[]" else {
            contentRuleStatus = "no hide rules"
            return nil
        }
        let identifier = ContentRuleListBuilder.identifier(platform: platform, rulesVersion: rulesVersion)
        guard let store = WKContentRuleListStore.default() else {
            contentRuleStatus = "no rule list store"
            return nil
        }
        return await withCheckedContinuation { continuation in
            store.compileContentRuleList(forIdentifier: identifier, encodedContentRuleList: json) { list, error in
                Task { @MainActor in
                    if let list {
                        self.contentRuleStatus = "compiled \(self.policy.rules.hideRules.count) hide rules (\(identifier))"
                        continuation.resume(returning: list)
                    } else {
                        // WebKit's error names the failing rule; it contains our selectors, not user data.
                        self.contentRuleStatus = "compile failed: \(error?.localizedDescription ?? "unknown")"
                        continuation.resume(returning: nil)
                    }
                }
            }
        }
    }

    // MARK: Screen Time

    private func refreshScreenTimeFlag() {
        guard let webView else { return }
        if #available(iOS 26.0, *) {
            // iOS 26+: true when Screen Time (App Limits for websites) blocks the page.
            // Content & Privacy / blockedByFilter blocks reportedly surface as
            // navigation errors instead (see RESEARCH.md §7). Symbol name from Apple's
            // docs index; if it fails to compile on your SDK, delete this block.
            screenTimeBlocked = webView.isBlockedByScreenTime
        }
    }
}

// MARK: - WKNavigationDelegate

extension BrowserController: WKNavigationDelegate {
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction,
                 preferences: WKWebpagePreferences) async -> (WKNavigationActionPolicy, WKWebpagePreferences) {
        preferences.preferredContentMode = userAgentMode.prefersDesktopContentMode ? .desktop : .mobile
        guard let url = navigationAction.request.url else { return (.cancel, preferences) }

        // targetFrame is nil for target=_blank; we load those in this view (see uiDelegate),
        // so treat them as main-frame.
        let isMainFrame = navigationAction.targetFrame?.isMainFrame ?? true
        let base = policy.decide(url: url, isMainFrame: isMainFrame)
        guard isMainFrame else { return (base.action == .allow ? .allow : .cancel, preferences) }
        // Only on-platform pages carry a meaningful path for the chain guard.
        let onPlatform = policy.rules.primaryHosts.contains(url.host?.lowercased() ?? "")
        let decision = onPlatform ? chained(base, path: url.path) : base

        record(decision, source: .navigation)
        switch decision.action {
        case .allow:
            return (.allow, preferences)
        case .redirect:
            redirect(decision)
            return (.cancel, preferences)
        case .block:
            notice = decision.message
            return (.cancel, preferences)
        }
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if current?.action == .allow { isCovered = false }
        refreshScreenTimeFlag()
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        noteNavigationError(error)
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        noteNavigationError(error)
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        // Memory pressure (large video uploads) can kill the content process. Log it
        // for performance test P-3 and reload the landing page.
        lastNavigationError = "web content process terminated"
        isCovered = true
        if let url = policy.landingURL { webView.load(URLRequest(url: url)) }
    }

    private func noteNavigationError(_ error: Error) {
        let ns = error as NSError
        // -999 = cancelled, 102 = frame load interrupted: both are our own cancels.
        if ns.code == NSURLErrorCancelled || (ns.domain == "WebKitErrorDomain" && ns.code == 102) { return }
        // Domain and code only; never the failing URL (it can contain ids).
        lastNavigationError = "\(ns.domain) \(ns.code)"
        refreshScreenTimeFlag()
        isCovered = false
    }
}

// MARK: - WKUIDelegate

extension BrowserController: WKUIDelegate {
    /// target=_blank / window.open: load in this view so the route policy still applies.
    func webView(_ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration,
                 for navigationAction: WKNavigationAction, windowFeatures: WKWindowFeatures) -> WKWebView? {
        if navigationAction.targetFrame == nil, navigationAction.request.url != nil {
            webView.load(navigationAction.request)
        }
        return nil
    }

    /// Camera / microphone for in-page capture (e.g. a story camera, if the site offers one).
    /// `.prompt` shows the system prompt; we never grant silently.
    func webView(_ webView: WKWebView, requestMediaCapturePermissionFor origin: WKSecurityOrigin,
                 initiatedByFrame frame: WKFrameInfo, type: WKMediaCaptureType) async -> WKPermissionDecision {
        policy.rules.primaryHosts.contains(origin.host.lowercased()) ? .prompt : .deny
    }

    // JavaScript dialogs: sites use confirm() for "Discard post?" etc. Without these,
    // WebKit silently answers "cancel".
    func webView(_ webView: WKWebView, runJavaScriptAlertPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async {
        await JSDialog.alert(message: message)
    }

    func webView(_ webView: WKWebView, runJavaScriptConfirmPanelWithMessage message: String,
                 initiatedByFrame frame: WKFrameInfo) async -> Bool {
        await JSDialog.confirm(message: message)
    }
}

// MARK: - Script messages

/// Breaks the retain cycle WKUserContentController would create with the controller.
private final class WeakScriptHandler: NSObject, WKScriptMessageHandler {
    weak var target: BrowserController?
    init(_ target: BrowserController) { self.target = target }

    func userContentController(_ userContentController: WKUserContentController,
                               didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated {
            target?.handleScriptMessage(message)
        }
    }
}

// MARK: - JS dialogs

@MainActor
enum JSDialog {
    static func alert(message: String) async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume() })
            guard present(alert) else { return c.resume() }
        }
    }

    static func confirm(message: String) async -> Bool {
        await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
            let alert = UIAlertController(title: nil, message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "Cancel", style: .cancel) { _ in c.resume(returning: false) })
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in c.resume(returning: true) })
            guard present(alert) else { return c.resume(returning: false) }
        }
    }

    private static func present(_ vc: UIViewController) -> Bool {
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        guard var top = scene?.keyWindow?.rootViewController else { return false }
        while let presented = top.presentedViewController { top = presented }
        top.present(vc, animated: true)
        return true
    }
}
