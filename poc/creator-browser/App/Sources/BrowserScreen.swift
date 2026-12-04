import CreatorBrowserKit
import SwiftUI
import WebKit

struct BrowserScreen: View {
    @ObservedObject var controller: BrowserController
    let onClose: () -> Void
    @State private var showDebug = false

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                WebViewHost(controller: controller)
                if controller.isCovered {
                    cover
                }
            }
            shortcutBar
        }
        .overlay(alignment: .top) {
            if let notice = controller.notice {
                NoticeBanner(text: notice) { controller.notice = nil }
                    .padding(.top, 56)
                    .padding(.horizontal, 16)
            }
        }
        .sheet(isPresented: $showDebug) {
            DebugScreen(controller: controller)
        }
        .task { await controller.start() }
    }

    private var topBar: some View {
        HStack(spacing: 16) {
            Button("Done", action: onClose)
            Button { controller.goBack() } label: { Image(systemName: "chevron.backward") }
                .disabled(!controller.canGoBack)
                .accessibilityLabel("Back")
            Spacer()
            Text(controller.displayName).font(.headline)
            Spacer()
            Button { controller.reload() } label: { Image(systemName: "arrow.clockwise") }
                .accessibilityLabel("Reload")
            Button { showDebug = true } label: {
                Text(controller.current?.category.rawValue ?? "…")
                    .font(.caption.monospaced())
                    .padding(.horizontal, 8).padding(.vertical, 4)
                    .background(chipColor.opacity(0.2), in: Capsule())
            }
            .accessibilityLabel("Debug")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }

    private var chipColor: Color {
        switch controller.current?.action {
        case .allow?: return .green
        case .redirect?: return .orange
        case .block?: return .red
        case nil: return .gray
        }
    }

    private var shortcutBar: some View {
        HStack {
            ForEach(controller.shortcuts) { shortcut in
                Button { controller.open(shortcut) } label: {
                    VStack(spacing: 2) {
                        Image(systemName: shortcut.symbol)
                        Text(shortcut.title).font(.caption2)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.vertical, 8)
        .background(.bar)
    }

    private var cover: some View {
        ZStack {
            Color(.systemBackground)
            VStack(spacing: 12) {
                ProgressView()
                Text("Keeping the feed out of view…")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct NoticeBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top) {
            Text(text).font(.footnote)
            Spacer()
            Button(action: dismiss) { Image(systemName: "xmark") }
                .accessibilityLabel("Dismiss")
        }
        .padding(12)
        .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }
}

/// Hosts the controller's WKWebView. The view is created in `controller.start()`,
/// so this shows an empty container until then.
private struct WebViewHost: UIViewRepresentable {
    @ObservedObject var controller: BrowserController

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .systemBackground
        return container
    }

    func updateUIView(_ container: UIView, context: Context) {
        guard let webView = controller.webView, webView.superview !== container else { return }
        container.subviews.forEach { $0.removeFromSuperview() }
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.topAnchor.constraint(equalTo: container.topAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
    }
}
