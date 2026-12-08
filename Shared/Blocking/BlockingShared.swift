// Distraction blocking state shared by the app and the DeviceActivity monitor extension.
// Uses Apple's Screen Time frameworks (FamilyControls / ManagedSettings) with INDIVIDUAL
// authorization: the user blocks their own apps and can revoke it in Settings at any time.
//
// Needs the Family Controls capability and an App Group (Config/*.entitlements), which need an
// explicit App ID with those capabilities; see BLOCKING.md. Without them everything here is a
// no-op and the app reports "capability not enabled".
import Foundation
import FamilyControls
import ManagedSettings

enum BlockingShared {
    /// App Group from Info.plist (WakeLockAppGroup = group.$(WAKELOCK_BUNDLE_ID)).
    static var groupID: String? { Bundle.main.object(forInfoDictionaryKey: "WakeLockAppGroup") as? String }
    static var defaults: UserDefaults? {
        guard let g = groupID, FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) != nil else { return nil }
        return UserDefaults(suiteName: g)
    }
    /// True when the App Group is really provisioned (the capability build is installed).
    static var isProvisioned: Bool { defaults != nil }

    static let storeName = ManagedSettingsStore.Name("wakelock.bedtime")
    static var store: ManagedSettingsStore { ManagedSettingsStore(named: storeName) }

    private enum Key {
        static let selection = "blocking.selection.v1"
        static let enabled = "blocking.enabled.v1"
        static let unlockedUntil = "blocking.unlockedUntil.v1"
        static let log = "blocking.log.v1"
        static let windows = "blocking.windows.v1"
        static let focus = "blocking.focus.v1"
    }

    /// Upcoming bedtime windows (start, end), written by the app so the extension can tell whether
    /// another window is still active when one ends (overlapping windows).
    static var windows: [[Date]] {
        get { (defaults?.array(forKey: Key.windows) as? [[Date]]) ?? [] }
        set { defaults?.set(newValue, forKey: Key.windows) }
    }

    static func inWindow(_ now: Date = Date()) -> Bool {
        windows.contains { $0.count == 2 && $0[0] <= now && now < $0[1] } || focusActive(now)
    }

    /// On-demand "Lock in now" session (start, end), shielded like a bedtime window.
    static var focusWindow: [Date]? {
        get { defaults?.array(forKey: Key.focus) as? [Date] }
        set { defaults?.set(newValue, forKey: Key.focus) }
    }

    static func focusActive(_ now: Date = Date()) -> Bool {
        guard let w = focusWindow, w.count == 2 else { return false }
        return w[0] <= now && now < w[1]
    }

    static var selection: FamilyActivitySelection {
        get {
            guard let d = defaults?.data(forKey: Key.selection),
                  let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: d) else { return FamilyActivitySelection() }
            return s
        }
        set { defaults?.set(try? JSONEncoder().encode(newValue), forKey: Key.selection) }
    }

    static var enabled: Bool {
        get { defaults?.bool(forKey: Key.enabled) ?? false }
        set { defaults?.set(newValue, forKey: Key.enabled) }
    }

    /// False until the user (or the first app pick) has set "Block at bedtime" either way.
    static var enabledWasSet: Bool { defaults?.object(forKey: Key.enabled) != nil }

    /// Emergency unlock: no shield until this date (the end of the current bedtime window).
    static var unlockedUntil: Date? {
        get { defaults?.object(forKey: Key.unlockedUntil) as? Date }
        set { defaults?.set(newValue, forKey: Key.unlockedUntil) }
    }

    static func isUnlocked(now: Date = Date()) -> Bool { (unlockedUntil ?? .distantPast) > now }

    /// Shields the selected apps, categories and web domains. Only what the user picked:
    /// nothing else (Phone, Messages, emergency) is touched by WakeLock.
    static func applyShield(reason: String) {
        guard enabled, !isUnlocked() else { clearShield(reason: reason + " (off/unlocked)"); return }
        let sel = selection
        let s = store
        s.shield.applications = sel.applicationTokens.isEmpty ? nil : sel.applicationTokens
        s.shield.applicationCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        s.shield.webDomains = sel.webDomainTokens.isEmpty ? nil : sel.webDomainTokens
        s.shield.webDomainCategories = sel.categoryTokens.isEmpty ? nil : .specific(sel.categoryTokens)
        note("shield ON (\(reason)): \(sel.applicationTokens.count) apps, \(sel.categoryTokens.count) categories")
    }

    static func clearShield(reason: String) {
        store.clearAllSettings()
        note("shield OFF (\(reason))")
    }

    /// Small ring log readable from the app's diagnostics (the extension has no other log).
    static func note(_ s: String) {
        guard let d = defaults else { return }
        var lines = d.stringArray(forKey: Key.log) ?? []
        lines.append("\(Date().formatted(.dateTime.day().month().hour().minute().second())) \(s)")
        d.set(Array(lines.suffix(60)), forKey: Key.log)
    }

    static var logLines: [String] { defaults?.stringArray(forKey: Key.log) ?? [] }
}
