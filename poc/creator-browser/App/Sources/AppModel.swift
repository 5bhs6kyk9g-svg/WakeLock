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
    /// The user's Creator Browser restrictions. PoC: chosen from presets on the home
    /// screen, kept in memory only. Production would persist it (UserDefaults) and,
    /// in Committed / Locked In strictness, apply edits only from the next window.
    @Published var preset: RestrictionProfile.Preset = .creator
    var restrictionProfile: RestrictionProfile { .preset(preset) }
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
        let profile = restrictionProfile
        guard let restrictions = profile.restrictions(for: platform) else { return }
        let problems = profile.validate(against: ruleSet)
        guard problems.isEmpty else {
            statusMessage = "Restriction profile invalid: \(problems.joined(separator: "; "))"
            return
        }
        let endsAt: Date?
        switch profile.access(for: platform, at: Date(), calendar: .current) {
        case let .open(until):
            endsAt = until
        case let .outsideWindow(next):
            statusMessage = "Outside your Creator window. Next: \(next.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "none")."
            return
        case .dailyCapReached:
            statusMessage = "Today's Creator Browser time is used up."
            return
        case let .coolingDown(until):
            statusMessage = "Cooling down until \(until.formatted(date: .omitted, time: .shortened))."
            return
        case .platformOff:
            statusMessage = "\(platform.rawValue) is switched off in your restrictions."
            return
        }
        let controller = BrowserController(
            rules: rules,
            rulesVersion: ruleSet.rulesVersion,
            userAgentMode: userAgentModes[platform] ?? .safariMobile,
            restrictions: restrictions,
            sessionEndsAt: endsAt
        )
        controller.onSessionExpired = { [weak self] in self?.close() }
        activeBrowser = controller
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
