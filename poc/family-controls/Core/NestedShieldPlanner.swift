// Pure-Swift rules for one commitment's named ManagedSettingsStore with nested exceptions.
// No Apple framework imports: tokens are generic, so this compiles and is tested on any platform
// (`swift test` in poc/family-controls). The PoC app and its extensions plug in
// ApplicationToken / WebDomainToken / ActivityCategoryToken.
//
// Model (docs/lock-in/ARCHITECTURE.md, "Nested exceptions"):
// - Every commitment owns ONE named store ("poc.c.<id>"). Apple combines named stores as a union,
//   so a store can never subtract another store's shields.
// - An exception (e.g. a 15-min Creator window inside a 4-h work block) therefore never creates an
//   "allow" store. It REWRITES its parent's store for the window:  P − allow + block.
// - At the end of the window the store is recomputed, which restores P.
// - "Recompute, don't toggle": every callback and every app run computes what the store should
//   contain *now* and writes it, so a missed callback is corrected by the next one.
import Foundation

/// What one named store shields. Categories shield both apps and websites in them; the
/// exception sets are the `except:` arguments of `.specific(categories, except:)`.
public struct ShieldSpec<App: Hashable, Web: Hashable, Category: Hashable>: Equatable {
    public var apps: Set<App>
    public var webDomains: Set<Web>
    public var categories: Set<Category>
    /// Apps exempt from the category shield (ShieldSettings.applicationCategories `except:`).
    public var appExceptions: Set<App>
    /// Web domains exempt from the category shield (ShieldSettings.webDomainCategories `except:`).
    public var webExceptions: Set<Web>

    public init(apps: Set<App> = [], webDomains: Set<Web> = [], categories: Set<Category> = [],
                appExceptions: Set<App> = [], webExceptions: Set<Web> = []) {
        self.apps = apps
        self.webDomains = webDomains
        self.categories = categories
        self.appExceptions = appExceptions
        self.webExceptions = webExceptions
    }

    /// True when writing this spec would shield nothing (the store should be cleared instead).
    public var isEmpty: Bool { apps.isEmpty && webDomains.isEmpty && categories.isEmpty }
}

/// Half-open time interval [start, end).
public struct WindowInterval: Equatable {
    public var start: Date
    public var end: Date
    public init(start: Date, end: Date) { self.start = start; self.end = end }
    public func contains(_ d: Date) -> Bool { start <= d && d < end }
    public var duration: TimeInterval { end.timeIntervalSince(start) }
    public func encloses(_ other: WindowInterval) -> Bool { start <= other.start && other.end <= end }
    public func overlaps(_ other: WindowInterval) -> Bool { start < other.end && other.start < end }
}

/// A commitment that owns a store (work block, focus, ...).
public struct ParentBlock<App: Hashable, Web: Hashable, Category: Hashable> {
    public var id: String
    public var interval: WindowInterval
    public var shields: ShieldSpec<App, Web, Category>
    public init(id: String, interval: WindowInterval, shields: ShieldSpec<App, Web, Category>) {
        self.id = id; self.interval = interval; self.shields = shields
    }
}

/// A child window inside a parent. `allow*` loosens (un-shields), `block*` tightens.
public struct NestedException<App: Hashable, Web: Hashable> {
    public var id: String
    public var parentID: String
    public var interval: WindowInterval
    public var allowApps: Set<App>
    public var allowWeb: Set<Web>
    public var blockApps: Set<App>
    public var blockWeb: Set<Web>
    public init(id: String, parentID: String, interval: WindowInterval,
                allowApps: Set<App> = [], allowWeb: Set<Web> = [],
                blockApps: Set<App> = [], blockWeb: Set<Web> = []) {
        self.id = id; self.parentID = parentID; self.interval = interval
        self.allowApps = allowApps; self.allowWeb = allowWeb
        self.blockApps = blockApps; self.blockWeb = blockWeb
    }
}

public enum PlanIssue: Equatable {
    case exceptionOutsideParent(id: String)
    case exceptionsOverlap(String, String)
    case wrongParent(id: String)
    case tooShort(id: String, minutes: Int)
}

public enum NestedShieldPlanner {
    /// DeviceActivity's reported minimum schedule length (UNVERIFIED; device test DT-07).
    public static let minimumWindow: TimeInterval = 15 * 60

    /// The contents the parent's store should have at `now`, or nil when the parent is not active
    /// (the store must then be cleared).
    ///
    /// - `forcedActive` / `forcedInactive`: activity IDs (parent or exception) that a DeviceActivity
    ///   callback has just reported as started / ended. The callback is authoritative even if the
    ///   clock is a moment before/after the stored boundary.
    public static func storeContents<A, W, C>(parent: ParentBlock<A, W, C>,
                                              exceptions: [NestedException<A, W>],
                                              now: Date,
                                              forcedActive: Set<String> = [],
                                              forcedInactive: Set<String> = []) -> ShieldSpec<A, W, C>? {
        func isActive(_ id: String, _ interval: WindowInterval) -> Bool {
            if forcedInactive.contains(id) { return false }
            if forcedActive.contains(id) { return true }
            return interval.contains(now)
        }
        guard isActive(parent.id, parent.interval) else { return nil }
        let active = exceptions.filter { $0.parentID == parent.id && isActive($0.id, $0.interval) }
        let spec = apply(parent.shields, exceptions: active)
        return spec.isEmpty ? nil : spec
    }

    /// P − allow + block. Per token, block beats allow. Allowed tokens are also added to the
    /// category `except:` sets so an app the parent shields only through its category (e.g. the
    /// user picked "Social") opens too.
    public static func apply<A, W, C>(_ p: ShieldSpec<A, W, C>,
                                      exceptions: [NestedException<A, W>]) -> ShieldSpec<A, W, C> {
        let blockA = exceptions.reduce(into: Set<A>()) { $0.formUnion($1.blockApps) }
        let blockW = exceptions.reduce(into: Set<W>()) { $0.formUnion($1.blockWeb) }
        let allowA = exceptions.reduce(into: Set<A>()) { $0.formUnion($1.allowApps) }.subtracting(blockA)
        let allowW = exceptions.reduce(into: Set<W>()) { $0.formUnion($1.allowWeb) }.subtracting(blockW)
        var r = p
        r.apps = p.apps.union(blockA).subtracting(allowA)
        r.webDomains = p.webDomains.union(blockW).subtracting(allowW)
        r.appExceptions = p.appExceptions.union(allowA).subtracting(blockA)
        r.webExceptions = p.webExceptions.union(allowW).subtracting(blockW)
        return r
    }

    /// Editor-time validation (the product refuses to save these).
    public static func validate<A, W, C>(parent: ParentBlock<A, W, C>,
                                         exceptions: [NestedException<A, W>]) -> [PlanIssue] {
        var issues: [PlanIssue] = []
        for e in exceptions {
            if e.parentID != parent.id { issues.append(.wrongParent(id: e.id)); continue }
            if !parent.interval.encloses(e.interval) { issues.append(.exceptionOutsideParent(id: e.id)) }
            if e.interval.duration < minimumWindow {
                issues.append(.tooShort(id: e.id, minutes: Int(e.interval.duration / 60)))
            }
        }
        let mine = exceptions.filter { $0.parentID == parent.id }
        for i in mine.indices {
            for j in mine.indices where j > i && mine[i].interval.overlaps(mine[j].interval) {
                issues.append(.exceptionsOverlap(mine[i].id, mine[j].id))
            }
        }
        if parent.interval.duration < minimumWindow {
            issues.append(.tooShort(id: parent.id, minutes: Int(parent.interval.duration / 60)))
        }
        return issues
    }
}
