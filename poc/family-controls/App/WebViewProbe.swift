// WKWebView probe for the critical Creator Browser question (DT-11): does a Screen Time
// web-domain shield or web filter on instagram.com, set by THIS app, also block instagram.com
// inside THIS app's own WKWebView?
// Shows WKWebView.isBlockedByScreenTime (iOS 26+), the current URL, and navigation errors, and
// writes each observation to the shared log.
import SwiftUI
import WebKit

struct WebViewProbe: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var probe = WebProbeModel()
    @State private var address = "https://www.instagram.com/"

    var body: some View {
        NavigationStack {
            VStack(spacing: 8) {
                HStack {
                    TextField("URL", text: $address).textFieldStyle(.roundedBorder)
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Go") { probe.load(address) }
                }
                HStack(spacing: 12) {
                    Button("instagram.com") { address = "https://www.instagram.com/"; probe.load(address) }
                    Button("tiktok.com") { address = "https://www.tiktok.com/"; probe.load(address) }
                    Button("example.com") { address = "https://example.com/"; probe.load(address) }
                }.font(.footnote)
                Text("isBlockedByScreenTime: \(probe.blocked ? "TRUE" : "false") · \(probe.state)")
                    .font(.footnote.monospaced())
                    .foregroundStyle(probe.blocked ? .red : .primary)
                WebViewHost(webView: probe.webView)
            }
            .padding(.horizontal)
            .navigationTitle("WKWebView probe")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { Button("Done") { dismiss() } }
            .onAppear { probe.load(address) }
        }
    }
}

@MainActor
final class WebProbeModel: NSObject, ObservableObject, WKNavigationDelegate {
    let webView: WKWebView
    @Published var blocked = false
    @Published var state = "idle"
    private var observation: NSKeyValueObservation?
    private var timer: Timer?

    override init() {
        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent() // no cookies kept; nothing read from the page
        webView = WKWebView(frame: .zero, configuration: config)
        super.init()
        webView.navigationDelegate = self
        // KVO compliance of isBlockedByScreenTime is undocumented, so also poll once a second.
        observation = webView.observe(\.isBlockedByScreenTime, options: [.new]) { [weak self] wv, _ in
            Task { @MainActor in self?.update(from: wv, why: "kvo") }
        }
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.update(from: self.webView, why: "poll")
            }
        }
    }

    deinit { timer?.invalidate() }

    func load(_ s: String) {
        guard let u = URL(string: s) else { return }
        state = "loading \(u.host ?? s)"
        PoCShared.note("WKWebView load \(u.absoluteString)")
        webView.load(URLRequest(url: u))
    }

    private func update(from wv: WKWebView, why: String) {
        let b = wv.isBlockedByScreenTime
        if b != blocked {
            blocked = b
            PoCShared.note("WKWebView isBlockedByScreenTime=\(b) (\(why)) url=\(wv.url?.host ?? "-")")
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        Task { @MainActor in
            self.state = "finished \(webView.url?.host ?? "-")"
            PoCShared.note("WKWebView finished \(webView.url?.absoluteString ?? "-") blocked=\(webView.isBlockedByScreenTime)")
        }
    }

    nonisolated func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        report(webView, error, "didFail")
    }

    nonisolated func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        report(webView, error, "didFailProvisional")
    }

    nonisolated private func report(_ webView: WKWebView, _ error: Error, _ kind: String) {
        let ns = error as NSError
        Task { @MainActor in
            self.state = "\(kind) \(ns.domain) \(ns.code)"
            PoCShared.note("WKWebView \(kind): \(ns.domain) \(ns.code) \(ns.localizedDescription) blocked=\(webView.isBlockedByScreenTime)")
        }
    }
}

struct WebViewHost: UIViewRepresentable {
    let webView: WKWebView
    func makeUIView(context: Context) -> WKWebView { webView }
    func updateUIView(_ uiView: WKWebView, context: Context) {}
}
