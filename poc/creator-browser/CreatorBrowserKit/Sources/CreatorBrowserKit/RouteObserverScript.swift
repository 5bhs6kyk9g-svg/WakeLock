import Foundation

/// The only JavaScript the Creator Browser injects.
///
/// Contract (enforced by `RouteObserverScriptTests`):
/// - It reads exactly one thing: `location.pathname`. No DOM queries, no form
///   fields, no cookies, no storage, no network, no page content.
/// - It posts `{ path: "<pathname>" }` to one native handler when the path changes.
/// - It is meant to run in an isolated `WKContentWorld` (`.defaultClient`), so the
///   page's scripts cannot see or call it, and it cannot see theirs. In an isolated
///   world we cannot wrap the page's `history.pushState`, so it observes instead:
///   `popstate`, `hashchange`, the Navigation API's `navigatesuccess` when present,
///   and a cheap 300 ms `pathname` comparison as the catch-all.
/// - It is injected at document start, main frame only.
///
/// It is a backup for KVO on `WKWebView.url`, which normally also reports
/// same-document (pushState) URL changes. Having two independent observers is what
/// lets the device tests find which one actually catches every SPA route change.
public enum RouteObserverScript {
    public static let handlerName = "creatorRoute"

    public static var source: String {
        """
        (function () {
          'use strict';
          var handler = window.webkit && window.webkit.messageHandlers && window.webkit.messageHandlers.\(handlerName);
          if (!handler) { return; }
          var last = null;
          function report() {
            var p = String(window.location.pathname || '/');
            if (p === last) { return; }
            last = p;
            try { handler.postMessage({ path: p.slice(0, \(RouteMessage.maxPathLength)) }); } catch (e) {}
          }
          window.addEventListener('popstate', report, true);
          window.addEventListener('hashchange', report, true);
          if (window.navigation && window.navigation.addEventListener) {
            window.navigation.addEventListener('navigatesuccess', report);
          }
          setInterval(report, 300);
          report();
        })();
        """
    }

    /// Substrings that must never appear in `source`. A unit test fails if they do.
    public static let forbiddenTokens: [String] = [
        "document.", "querySelector", "getElement", "innerHTML", "innerText",
        "textContent", "value", "cookie", "localStorage", "sessionStorage",
        "indexedDB", "fetch(", "XMLHttpRequest", "sendBeacon", "WebSocket",
        "password", "input", "form", "location.href", "location.search",
        "location.hash", "history.pushState =",
    ]
}

/// Parses a message from the route observer script defensively.
public enum RouteMessage {
    public static let maxPathLength = 512

    /// Returns the path if the body is `{ "path": "/…" }` with a sane length;
    /// otherwise nil. Anything else in the body is ignored.
    public static func path(from body: Any) -> String? {
        guard let dict = body as? [String: Any],
              let path = dict["path"] as? String,
              path.hasPrefix("/"),
              path.count <= maxPathLength
        else { return nil }
        return path
    }
}
