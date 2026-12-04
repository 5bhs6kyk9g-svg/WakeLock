// State and store writing shared by the PoC app and all three extensions (monitor, shield
// configuration, shield action). Compiled into every target together with Core/.
//
// Everything lives in the PoC's OWN App Group (group.$(POC_BUNDLE_ID)) and its own store names
// ("poc.*"), so it can't touch WakeLock's production group, store ("wakelock.bedtime") or
// activities ("wakelock.bed.*") even when both apps are installed on the same iPhone.
import Foundation
import FamilyControls
import ManagedSettings

typealias TokenSpec = ShieldSpec<ApplicationToken, WebDomainToken, ActivityCategoryToken>

enum PoCShared {
    static let workID = "work"
    static let creatorID = "creator"
    static let otherID = "other"

    static var groupID: String? { Bundle.main.object(forInfoDictionaryKey: "PoCAppGroup") as? String }
    static var defaults: UserDefaults? {
        guard let g = groupID,
              FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: g) != nil else { return nil }
        return UserDefaults(suiteName: g)
    }

    private enum Key {
        static let work = "poc.selection.work"
        static let creator = "poc.selection.creator"
        static let plan = "poc.plan"
        static let log = "poc.log"
        static let auth = "poc.auth.last"
        static let otherOn = "poc.other.on"
        static let webFilterOn = "poc.webfilter.on"
    }

    // MARK: Selections (opaque tokens; only ever stored in the App Group on this device)

    static func selection(_ key: String) -> FamilyActivitySelection {
        guard let d = defaults?.data(forKey: key),
              let s = try? JSONDecoder().decode(FamilyActivitySelection.self, from: d) else { return FamilyActivitySelection() }
        return s
    }
    static func setSelection(_ s: FamilyActivitySelection, _ key: String) {
        defaults?.set(try? JSONEncoder().encode(s), forKey: key)
    }
    /// What the 4-h work block shields (apps, categories, websites).
    static var workSelection: FamilyActivitySelection {
        get { selection(Key.work) } set { setSelection(newValue, Key.work) }
    }
    /// What the Creator window un-shields (the user picks Instagram + TikTok, and their websites).
    static var creatorSelection: FamilyActivitySelection {
        get { selection(Key.creator) } set { setSelection(newValue, Key.creator) }
    }

    // MARK: Plan (the absolute times of the parent and the nested window)

    struct Plan: Codable, Equatable {
        var workStart: Date
        var workEnd: Date
        var creatorStart: Date
        var creatorEnd: Date
    }
    static var plan: Plan? {
        get { defaults?.data(forKey: Key.plan).flatMap { try? JSONDecoder().decode(Plan.self, from: $0) } }
        set { defaults?.set(newValue.flatMap { try? JSONEncoder().encode($0) }, forKey: Key.plan) }
    }

    static var otherCommitmentOn: Bool {
        get { defaults?.bool(forKey: Key.otherOn) ?? false } set { defaults?.set(newValue, forKey: Key.otherOn) }
    }
    static var webFilterOn: Bool {
        get { defaults?.bool(forKey: Key.webFilterOn) ?? false } set { defaults?.set(newValue, forKey: Key.webFilterOn) }
    }

    // MARK: Authorization (revocation detection)

    static func authState(_ s: AuthorizationStatus) -> AuthState {
        switch s {
        case .approved: return .approved
        case .denied: return .denied
        default: return .notDetermined // .notDetermined and any future case
        }
    }

    /// Compares the current status with the last one we saw and logs a transition. Revocation can
    /// only be noticed when our code runs (app foreground or an extension callback): iOS does not
    /// call us at the moment of revocation.
    @discardableResult
    static func checkAuthorization(source: String) -> AuthTransition {
        let current = authState(AuthorizationCenter.shared.authorizationStatus)
        let previous = defaults?.string(forKey: Key.auth).flatMap(AuthState.init(rawValue:))
        let t = AuthorizationRules.transition(from: previous, to: current)
        defaults?.set(current.rawValue, forKey: Key.auth)
        if t != .unchanged { note("AUTH \(t) (\(previous?.rawValue ?? "nil") → \(current.rawValue)) seen by \(source)") }
        return t
    }

    // MARK: Log (the extensions have no other visible output)

    static func note(_ s: String) {
        guard let d = defaults else { return }
        var lines = d.stringArray(forKey: Key.log) ?? []
        let ts = Date().formatted(.dateTime.month().day().hour().minute().second())
        lines.append("\(ts) [\(Bundle.main.bundleIdentifier?.split(separator: ".").last ?? "?")] \(s)")
        d.set(Array(lines.suffix(200)), forKey: Key.log)
    }
    static var logLines: [String] { defaults?.stringArray(forKey: Key.log) ?? [] }
    static func clearLog() { defaults?.removeObject(forKey: Key.log) }
}

/// Writes the named stores from Core's planner. "Recompute, don't toggle."
enum PoCEnforcer {
    static func store(_ parentID: String) -> ManagedSettingsStore {
        ManagedSettingsStore(named: ManagedSettingsStore.Name(ActivityNaming.storeName(parent: parentID)))
    }
    static let webFilterStore = ManagedSettingsStore(named: ManagedSettingsStore.Name("poc.webfilter"))

    static func spec(from s: FamilyActivitySelection) -> TokenSpec {
        TokenSpec(apps: s.applicationTokens, webDomains: s.webDomainTokens, categories: s.categoryTokens)
    }

    /// Recomputes the work store (with its nested Creator window) and the optional second store.
    static func recompute(reason: String, now: Date = Date(),
                          forcedActive: Set<String> = [], forcedInactive: Set<String> = []) {
        PoCShared.checkAuthorization(source: reason)
        if let p = PoCShared.plan {
            let creator = PoCShared.creatorSelection
            let parent = ParentBlock(id: PoCShared.workID,
                                     interval: WindowInterval(start: p.workStart, end: p.workEnd),
                                     shields: spec(from: PoCShared.workSelection))
            let window = NestedException<ApplicationToken, WebDomainToken>(
                id: PoCShared.creatorID, parentID: PoCShared.workID,
                interval: WindowInterval(start: p.creatorStart, end: p.creatorEnd),
                allowApps: creator.applicationTokens, allowWeb: creator.webDomainTokens)
            let contents = NestedShieldPlanner.storeContents(parent: parent, exceptions: [window], now: now,
                                                             forcedActive: forcedActive, forcedInactive: forcedInactive)
            write(contents, to: store(PoCShared.workID))
            let inWindow = contents != nil && (forcedActive.contains(PoCShared.creatorID)
                || (!forcedInactive.contains(PoCShared.creatorID) && window.interval.contains(now)))
            PoCShared.note("recompute (\(reason)): work store \(contents == nil ? "CLEARED" : "apps=\(contents!.apps.count) web=\(contents!.webDomains.count) cats=\(contents!.categories.count) exceptApps=\(contents!.appExceptions.count)")\(inWindow ? " [creator window]" : "")")
        } else {
            store(PoCShared.workID).clearAllSettings()
            PoCShared.note("recompute (\(reason)): no plan, work store cleared")
        }
        // A second, independent commitment that shields the Creator apps all the time. Proves the
        // union rule: the Creator window rewrites ONLY the work store, so these stay shielded.
        if PoCShared.otherCommitmentOn {
            write(spec(from: PoCShared.creatorSelection), to: store(PoCShared.otherID))
        } else {
            store(PoCShared.otherID).clearAllSettings()
        }
        applyWebFilter()
    }

    static func write(_ spec: TokenSpec?, to store: ManagedSettingsStore) {
        guard let spec, !spec.isEmpty else { store.clearAllSettings(); return }
        store.shield.applications = spec.apps.isEmpty ? nil : spec.apps
        store.shield.webDomains = spec.webDomains.isEmpty ? nil : spec.webDomains
        if spec.categories.isEmpty {
            store.shield.applicationCategories = nil
            store.shield.webDomainCategories = nil
        } else {
            store.shield.applicationCategories = .specific(spec.categories, except: spec.appExceptions)
            store.shield.webDomainCategories = .specific(spec.categories, except: spec.webExceptions)
        }
    }

    /// String-based web filter (no picker needed): instagram.com and tiktok.com. Shown by Safari
    /// as a restriction page, not our shield. Used for the WKWebView question (DT-11).
    static let filteredDomains = ["instagram.com", "tiktok.com"]
    static func applyWebFilter() {
        if PoCShared.webFilterOn {
            webFilterStore.webContent.blockedByFilter = .specific(Set(filteredDomains.map { WebDomain(domain: $0) }))
        } else {
            webFilterStore.clearAllSettings()
        }
    }

    /// Shield "Emergency access" (PoC): lifts every PoC store at once, as the product's Emergency would.
    static func emergencyClearAll(source: String) {
        store(PoCShared.workID).clearAllSettings()
        store(PoCShared.otherID).clearAllSettings()
        webFilterStore.clearAllSettings()
        PoCShared.plan = nil
        PoCShared.otherCommitmentOn = false
        PoCShared.webFilterOn = false
        PoCShared.note("EMERGENCY: all PoC stores cleared by \(source)")
    }
}
