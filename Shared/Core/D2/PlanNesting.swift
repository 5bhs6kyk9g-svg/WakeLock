// Direction 2 · Plan: nested exceptions (ARCHITECTURE A2, Figma D2 · 2h "Nested exception",
// 54:4705) and the strictness timing of edits (D1 frame 20 "commitment editor", 55:4640:
// "tighten now, loosen later"). Pure, unit-tested. Behind `UIFlags.creatorWindows` (OFF).
//
// Owner decision 5 Dec 2026: NO budget. The earlier "20 % of the parent in at most 2 windows"
// (read off Figma) is removed. People configure their own windows: any number, any length,
// as long as the plan is structurally valid. The app enforces the plan they set in advance; it
// imposes no productivity rules of its own. The only rules left are structural:
//  - ONE level deep: a Creator window sits inside a Focus / Custom window (a window that holds
//    exceptions); a window that is itself nested can't hold another.
//  - INSIDE the parent: it starts at or after the parent's start and ends at or before its end
//    (it may be as long as the parent).
//  - NO OVERLAP with another window in the same parent (back to back is fine).
//  - AT LEAST `minimumWindowMinutes` (15 min). This is a PLATFORM limit, not a productivity
//    rule: each window is a DeviceActivity interval, and DeviceActivityCenter refuses intervals
//    that are too short (`DeviceActivityCenter.MonitoringError.intervalTooShort`); the minimum
//    is reported as about 15 min (ARCHITECTURE A2 › Limits, NEEDS PoC "DA-L"). If the PoC finds a
//    different minimum, change only this constant.
//
// Scoped deltas (A2): a window LIFTS ONLY THE RESTRICTIONS IT NAMES (e.g. Instagram and TikTok)
// and only while it is active; every other restriction of the parent (Messages, YouTube, news,
// web domains, strictness, end method) stays on. Removing a window restores the parent's full
// set for its minutes. A window naming something the parent doesn't block changes nothing.
import Foundation

/// One restriction a commitment applies (an app, category or domain). Opaque: on device it maps
/// to a Screen Time token the person picked; here only its identity matters.
public struct PlanRestriction: Hashable, Comparable, Sendable, ExpressibleByStringLiteral {
    public var id: String
    public init(_ id: String) { self.id = id }
    public init(stringLiteral value: String) { self.id = value }
    public static func < (a: PlanRestriction, b: PlanRestriction) -> Bool { a.id < b.id }

    public static let instagram: PlanRestriction = "instagram"
    public static let tiktok: PlanRestriction = "tiktok"
}

/// A window nested in a parent window, with the restrictions it lifts while it runs.
public struct PlanNestedWindow: Equatable, Sendable, Identifiable {
    public var window: PlanCommitment
    /// What this window lifts (A2 `allowAdd`). A Creator window lifts Instagram and TikTok.
    public var lifts: Set<PlanRestriction>
    public var id: String { window.id }

    public init(window: PlanCommitment, lifts: Set<PlanRestriction> = PlanNesting.creatorLifts) {
        self.window = window
        self.lifts = lifts
    }
}

public enum PlanNesting {
    /// Platform minimum for a window (DeviceActivity interval), see the header.
    public static let minimumWindowMinutes = 15
    /// What a Creator window lifts (Phase 1: the Instagram and TikTok tokens the person picked).
    public static let creatorLifts: Set<PlanRestriction> = [.instagram, .tiktok]

    public enum Placement: String, Equatable, Sendable {
        /// "Inside Work · recommended": the parent's other blocks stay on; only the child's apps change.
        case insideParent
        /// "Replace Work for this time": the child's own preset governs its minutes.
        case replaceParent
    }

    /// Why a window can't be saved where it is. Structural only.
    public enum Issue: Equatable, Sendable {
        case notNestable
        case outsideParent
        case tooShort(minimumMinutes: Int)
        case overlaps(otherID: String, otherTitle: String)

        /// One sentence for the sheet.
        public func message(parentTitle: String) -> String {
            switch self {
            case .notNestable: return "Only a Creator window can sit inside a Focus or Custom window, one level deep."
            case .outsideParent: return "A window has to fit inside \(parentTitle)."
            case .tooShort(let m): return "A window needs at least \(m) min. Screen Time can't run a shorter one."
            case .overlaps(_, let title): return "It overlaps \(title). Windows in \(parentTitle) can touch but not overlap."
            }
        }
    }

    /// `child` may be nested inside `parent` (type, depth and position; any length up to the parent's).
    public static func canNest(child: PlanCommitment, inside parent: PlanCommitment) -> Bool {
        child.type.canBeNestedException && parent.type.canHoldNestedException
            && parent.parentID == nil && child.id != parent.id
            && child.durationMinutes <= parent.durationMinutes
            && DayDialModel.contains(parent.dialItem, child.dialItem)
    }

    /// The smallest top-level window that can hold `child`, if any.
    public static func parent(for child: PlanCommitment, among cs: [PlanCommitment]) -> PlanCommitment? {
        cs.filter { canNest(child: child, inside: $0) }
            .min { ($0.durationMinutes, $0.id) < ($1.durationMinutes, $1.id) }
    }

    /// Minutes from the parent's start (handles windows across midnight).
    static func offset(of child: PlanCommitment, in parent: PlanCommitment) -> Int {
        DayDialModel.normalized(child.startMinute - parent.startMinute)
    }

    /// Structural problems of `child` inside `parent`, given the parent's other windows. Empty =
    /// valid. There is no limit on how many windows or how much of the parent they cover.
    public static func issues(of child: PlanCommitment, inside parent: PlanCommitment,
                              siblings: [PlanCommitment]) -> [Issue] {
        var out: [Issue] = []
        guard child.type.canBeNestedException, parent.type.canHoldNestedException, parent.parentID == nil else {
            return [.notNestable]
        }
        if !(child.durationMinutes <= parent.durationMinutes && DayDialModel.contains(parent.dialItem, child.dialItem)) {
            out.append(.outsideParent)
        }
        if child.durationMinutes < minimumWindowMinutes { out.append(.tooShort(minimumMinutes: minimumWindowMinutes)) }
        let a = offset(of: child, in: parent)
        for o in siblings where o.id != child.id && o.parentID == parent.id {
            let b = offset(of: o, in: parent)
            if a < b + o.durationMinutes && b < a + child.durationMinutes {
                out.append(.overlaps(otherID: o.id, otherTitle: o.title))
            }
        }
        return out
    }

    // MARK: Scoped deltas (A2)

    /// The restrictions in force at `minute` (minute of day) while `parent` governs, with its
    /// nested windows. `parentBlocked − ∪ (lifts of the windows active at minute)`: a window lifts
    /// only what it names, never an unrelated restriction of the parent. Outside the parent: [].
    public static func effectiveRestrictions(parent: PlanCommitment, parentBlocked: Set<PlanRestriction>,
                                             windows: [PlanNestedWindow], atMinute minute: Int) -> Set<PlanRestriction> {
        let t = DayDialModel.normalized(minute - parent.startMinute)
        guard t < parent.durationMinutes else { return [] }
        var lifted = Set<PlanRestriction>()
        for w in windows where w.window.parentID == parent.id {
            let a = offset(of: w.window, in: parent)
            if t >= a && t < a + w.window.durationMinutes { lifted.formUnion(w.lifts) }
        }
        return parentBlocked.subtracting(lifted)
    }

    /// What a window names that the parent doesn't block (A2: "Deep Work doesn't block this app."):
    /// those names do nothing.
    public static func liftsWithoutEffect(_ w: PlanNestedWindow, parentBlocked: Set<PlanRestriction>) -> Set<PlanRestriction> {
        w.lifts.subtracting(parentBlocked)
    }

    /// Editor footer: "Work's other blocks stay on. Only Instagram and TikTok change, for 15 min."
    public static func scopeLine(parentTitle: String, liftNames: [String], minutes: Int) -> String {
        let names: String
        switch liftNames.count {
        case 0: names = "nothing"
        case 1: names = liftNames[0]
        default: names = liftNames.dropLast().joined(separator: ", ") + " and " + liftNames.last!
        }
        let verb = liftNames.count == 1 ? "changes" : "change"
        return "\(parentTitle)'s other blocks stay on. Only \(names) \(verb), for \(D2Format.duration(minutes: minutes))."
    }
}

// MARK: - Edit timing by strictness

/// When an edit of a commitment takes effect (ARCHITECTURE §5, D1 frame 20):
///  - tightening (the window only grows, or strictness goes up) always applies now;
///  - loosening while the commitment is active: Flexible now; Committed after a 60 s wait or from
///    tomorrow; Locked In from tomorrow only;
///  - loosening when it isn't active applies now (to the next occurrence).
/// Alarm-backed commitments (no strictness in v1.2) follow the EXISTING engine rule instead: while
/// a sequence runs or rings, the dial refuses the drag (`PlanCommitment.handles` is empty).
public enum PlanEditTiming: Equatable, Sendable {
    case now
    case choice(waitSeconds: Int)   // "From tomorrow" or "Today, after 60 s"
    case fromNextOccurrence
}

public enum PlanEditRules {
    public static let committedWaitSeconds = 60

    /// True when `new` covers at least everything `old` did (it only grew).
    public static func isTightening(old: PlanCommitment, new: PlanCommitment) -> Bool {
        PlanPrecedence.strictnessRank(new.strictness) >= PlanPrecedence.strictnessRank(old.strictness)
            && DayDialModel.contains(new.dialItem, old.dialItem)
    }

    public static func timing(old: PlanCommitment, new: PlanCommitment, isActiveNow: Bool) -> PlanEditTiming {
        if isTightening(old: old, new: new) || !isActiveNow { return .now }
        switch old.strictness {
        case .flexible?, nil: return .now
        case .committed?: return .choice(waitSeconds: committedWaitSeconds)
        case .lockedIn?: return .fromNextOccurrence
        }
    }

    /// The loosening table under the editor ("LOOSENING WHILE ACTIVE").
    public static let looseningTable: [(Strictness, String)] = [
        (.flexible, "Applies now"),
        (.committed, "60 s wait or tomorrow"),
        (.lockedIn, "From tomorrow"),
    ]
}
