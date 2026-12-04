// Direction 2 · Plan: nested exceptions (ARCHITECTURE A2, Figma D2 · 2h "Nested exception",
// 54:4705) and the strictness timing of edits (D1 frame 20 "commitment editor", 55:4640:
// "tighten now, loosen later"). Pure, unit-tested.
//
// Nested exception rules:
//  - ONE level deep: a Creator window can sit inside Work / Deep Work (a window that holds
//    exceptions); a window that is itself nested can't hold another.
//  - The child lies entirely inside the parent and is shorter than it.
//  - It is a notch on the parent's arc, never a conflict with it.
//  - Budget (design-derived, owner to confirm): Committed parents allow up to 20 % of their length
//    in at most 2 windows ("Committed budget: up to 48 min in 2 windows" for a 4 h Work); Flexible
//    has no budget; Locked In uses the Committed budget but windows must be set the day before.
import Foundation

public enum PlanNesting {
    public static let committedBudgetFraction = 0.2
    public static let committedMaxWindows = 2

    public enum Placement: String, Equatable, Sendable {
        /// "Inside Work · recommended": the parent's other blocks stay on; only the child's apps change.
        case insideParent
        /// "Replace Work for this time": the child's own preset governs its minutes.
        case replaceParent
    }

    /// `child` may be nested inside `parent`.
    public static func canNest(child: PlanCommitment, inside parent: PlanCommitment) -> Bool {
        child.type.canBeNestedException && parent.type.canHoldNestedException
            && parent.parentID == nil && child.id != parent.id
            && child.durationMinutes < parent.durationMinutes
            && DayDialModel.contains(parent.dialItem, child.dialItem)
    }

    /// The smallest top-level window that can hold `child`, if any.
    public static func parent(for child: PlanCommitment, among cs: [PlanCommitment]) -> PlanCommitment? {
        cs.filter { canNest(child: child, inside: $0) }
            .min { ($0.durationMinutes, $0.id) < ($1.durationMinutes, $1.id) }
    }

    public struct Budget: Equatable, Sendable {
        /// nil = no limit (Flexible).
        public var maxMinutes: Int?
        public var maxWindows: Int?
        public var usedMinutes: Int
        public var usedWindows: Int

        public func allows(addingMinutes m: Int) -> Bool {
            if let w = maxWindows, usedWindows + 1 > w { return false }
            if let cap = maxMinutes, usedMinutes + m > cap { return false }
            return true
        }

        /// "Committed budget: up to 48 min in 2 windows. This uses 15 min."
        public func line(strictness: Strictness?, adding m: Int) -> String? {
            guard let cap = maxMinutes, let w = maxWindows else { return nil }
            let name = strictness?.title ?? "Committed"
            return "\(name) budget: up to \(cap) min in \(w) windows. This uses \(m) min."
        }
    }

    public static func budget(for parent: PlanCommitment, children: [PlanCommitment]) -> Budget {
        let mine = children.filter { $0.parentID == parent.id }
        let used = mine.reduce(0) { $0 + $1.durationMinutes }
        switch parent.strictness {
        case .flexible?, nil:
            return Budget(maxMinutes: nil, maxWindows: nil, usedMinutes: used, usedWindows: mine.count)
        case .committed?, .lockedIn?:
            return Budget(maxMinutes: Int(Double(parent.durationMinutes) * committedBudgetFraction),
                          maxWindows: committedMaxWindows, usedMinutes: used, usedWindows: mine.count)
        }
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
