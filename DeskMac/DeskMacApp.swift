// WakeLock Desk: menu-bar companion that proves you are at your Mac.
import SwiftUI
import AppKit

@main
struct DeskMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @StateObject private var state = DeskState.shared

    var body: some Scene {
        MenuBarExtra {
            MenuPanel().environmentObject(state)
        } label: {
            Image(systemName: state.activeSession != nil ? "desktopcomputer.and.arrow.down" : "desktopcomputer")
        }
        .menuBarExtraStyle(.window)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ n: Notification) {
        if CommandLine.handled() { exit(0) }
        Task { @MainActor in
            DeskState.shared.start()
            // Opened by hand (Spotlight, Finder): show the code so the app is visibly there.
            WindowController.shared.showCode()
        }
    }

    /// Opening the app again while it's already running (Spotlight, Finder, Dock) shows the code
    /// window instead of doing nothing. The app otherwise lives only in the menu bar.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        Task { @MainActor in WindowController.shared.showCode() }
        return true
    }
}

extension CommandLine {
    /// Terminal helpers for testing: --pairing-url, --code-url, --confirm (debug builds).
    static func handled() -> Bool {
        let args = arguments.dropFirst()
        let id = DeskIdentity.loadOrCreate()
        if args.contains("--pairing-url") { print(id.pairing.pairingURL.absoluteString); return true }
        if args.contains("--code-url") {
            print(DeskCodeLink(macID: id.macID, code: DeskLock.code(secret: id.secret, at: Date())).url.absoluteString)
            return true
        }
        #if DEBUG
        if let i = args.firstIndex(of: "--render-previews"), args.indices.contains(i + 1) {
            MainActor.assumeIsolated { renderPreviews(to: URL(fileURLWithPath: args[i + 1])) }
            return true
        }
        if args.contains("--confirm") {
            DistributedNotificationCenter.default().postNotificationName(.init("com.wakelock.desk.confirm"), object: nil,
                                                                         userInfo: nil, deliverImmediately: true)
            return true
        }
        #endif
        return false
    }
}

/// Code and pairing windows (plain AppKit so they can open without a SwiftUI scene).
@MainActor
final class WindowController {
    static let shared = WindowController()
    private var code: NSWindow?
    private var pair: NSWindow?

    func showCode() {
        code = present(code, title: "WakeLock Desk", size: NSSize(width: 560, height: 720), floating: true) {
            CodeWindow().environmentObject(DeskState.shared)
        }
    }

    func showPairing() {
        // The code window floats; hide it so the pairing QR isn't opened behind it.
        code?.orderOut(nil)
        pair = present(pair, title: "Pair iPhone", size: NSSize(width: 560, height: 720), floating: true) {
            PairingWindow().environmentObject(DeskState.shared)
        }
    }

    private func present<V: View>(_ existing: NSWindow?, title: String, size: NSSize, floating: Bool, view: () -> V) -> NSWindow {
        let w = existing ?? {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled, .closable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.titlebarAppearsTransparent = true
            w.appearance = NSAppearance(named: .darkAqua)
            w.backgroundColor = .black
            w.isReleasedWhenClosed = false
            w.title = title
            w.contentView = NSHostingView(rootView: view())
            w.center()
            return w
        }()
        w.level = floating ? .floating : .normal
        NSApp.activate(ignoringOtherApps: true)
        w.makeKeyAndOrderFront(nil)
        return w
    }
}

#if DEBUG
/// Writes PNGs of the Mac screens for design review (no screen-recording permission needed).
@MainActor
private func renderPreviews(to dir: URL) {
    let st = DeskState.shared
    func write<V: View>(_ name: String, _ v: V) {
        let r = ImageRenderer(content: v.environmentObject(st))
        r.scale = 2
        guard let img = r.nsImage, let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
              let png = rep.representation(using: .png, properties: [:]) else { return }
        try? png.write(to: dir.appendingPathComponent(name + ".png"))
    }
    write("menu", MenuPanel())
    write("pairing", PairingWindow().frame(width: 560, height: 720))
    write("code", CodeWindow().frame(width: 560, height: 720))
}
#endif
