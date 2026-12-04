import CreatorBrowserKit
import SwiftUI
import WebKit

/// App-level state: the loaded rules, per-platform user-agent choice, and the
/// browser session that is currently open (at most one).
@MainActor
final class AppModel: ObservableObject {
    let ruleSet: RuleSet?
    let ruleSetProblems: [String]

    @Published var userAgentModes: [Platform: UserAgentMode] = [
        .instagram: .safariMobile,
        .tiktok: .safariMobile,
    ]
    @Published var activeBrowser: BrowserController?
    @Published var statusMessage: String?

    init() {
        do {
            let set = try RuleSet.bundled()
            ruleSet = set
            ruleSetProblems = set.validate()
            for p in set.platforms {
                if let mode = p.defaultUserAgentMode { userAgentModes[p.platform] = mode }
            }
        } catch {
            ruleSet = nil
            ruleSetProblems = ["Could not load bundled rules: \(error)"]
        }
    }

    func open(_ platform: Platform) {
        guard let ruleSet, ruleSetProblems.isEmpty, let rules = ruleSet.rules(for: platform) else {
            statusMessage = "Rules are invalid; see the list on the home screen."
            return
        }
        activeBrowser = BrowserController(
            rules: rules,
            rulesVersion: ruleSet.rulesVersion,
            userAgentMode: userAgentModes[platform] ?? .safariMobile
        )
    }

    func close() {
        activeBrowser?.tearDown()
        activeBrowser = nil
    }

    /// Signs out by deleting the platform's entire website data store (cookies,
    /// local storage, caches). This is the in-app "revoke access" control that
    /// App Review 5.1.1(v) asks for. We never see the cookies; we only delete the store.
    func signOutAndDeleteData(_ platform: Platform) async {
        if activeBrowser?.platform == platform { close() }
        // Give WebKit a moment to release the store after the web view is gone.
        try? await Task.sleep(nanoseconds: 300_000_000)
        do {
            try await WebsiteDataStores.remove(for: platform)
            statusMessage = "\(platform.rawValue): website data deleted."
        } catch {
            statusMessage = "\(platform.rawValue): could not delete data (\((error as NSError).code)). Close the browser and try again."
        }
    }
}

/// One persistent, isolated `WKWebsiteDataStore` per platform (iOS 17+), so the
/// Instagram and TikTok sessions never share cookies with each other or with any
/// other web view in the app. Fixed identifiers so the session survives relaunch.
enum WebsiteDataStores {
    static func identifier(for platform: Platform) -> UUID {
        switch platform {
        case .instagram: return UUID(uuidString: "6A1F0C2E-0B7B-4C64-9E57-3C1D2B9A0001")!
        case .tiktok: return UUID(uuidString: "6A1F0C2E-0B7B-4C64-9E57-3C1D2B9A0002")!
        }
    }

    static func store(for platform: Platform) -> WKWebsiteDataStore {
        WKWebsiteDataStore(forIdentifier: identifier(for: platform))
    }

    static func remove(for platform: Platform) async throws {
        try await WKWebsiteDataStore.remove(forIdentifier: identifier(for: platform))
    }
}
