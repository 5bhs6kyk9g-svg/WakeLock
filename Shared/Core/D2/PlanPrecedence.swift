// Direction 2 · Plan: who governs an overlap (ARCHITECTURE §2.1, "one commitment governs at a
// time") and what the person can do about it while dragging (Figma D2 · 2g "Conflict while
// dragging", 54:4593). Pure and unit-tested (Tests/WakeLockCoreTests/D2PlanTests.swift).
//
// The ladder, highest first:
//   0. Safety floor: Phone, emergency calls, WakeLock and Settings are never blocked. Not a
//      commitment, so it never appears as a side of a conflict; it always wins.
//   1. A ringing / running alarm (Wake or Desk sequence) pre-empts everything. Alarm sequences
//      never "conflict" with each other: the existing engine merges same-profile sequences and
//      runs different ones independently (Planner). The dial never asks the person to resolve them.
//   2. The Sleep window.
//   3. The highest strictness: Locked In > Committed > Flexible.
//   4. The most restrictive type at equal strictness: Desk/Focus > Creator > Custom.
//   5. The later start (the more specific intent: 9–10 "Calls" inside 9–17 "Work").
//   6. The most recently edited. Then the id, so the result is always deterministic.
// Nested exceptions (A2) are never conflicts with their parent: the child governs only the
// selected apps for its few minutes, everything else of the parent stays on.
import Foundation

public enum PlanPrecedenceReason: Int, Equatable, Sendable, Comparable {
    case ringingAlarm = 1
    case sleepWindow = 2
    case strictness = 3
    case restrictiveType = 4
    case laterStart = 5
    case recentlyEdited = 6
    case identifier = 7

    public static func < (a: Self, b: Self) -> Bool { a.rawValue < b.rawValue }

    /// The safety floor (rung 0) as one line for the explainer.
    public static let safetyFloorLine = "Phone and emergency calls always work. Nothing blocks WakeLock or Settings."
}

public enum PlanPrecedence {
    /// The governing one of two overlapping commitments, and the rung that decided it.
    public static func governor(_ a: PlanCommitment, _ b: PlanCommitment,
                                ringingIDs: Set<String> = []) -> (winner: PlanCommitment, reason: PlanPrecedenceReason) {
        let ra = ringingIDs.contains(a.id), rb = ringingIDs.contains(b.id)
        if ra != rb { return (ra ? a : b, .ringingAlarm) }
        let sa = a.type == .sleep, sb = b.type == .sleep
        if sa != sb { return (sa ? a : b, .sleepWindow) }
        let ka = strictnessRank(a.strictness), kb = strictnessRank(b.strictness)
        if ka != kb { return (ka > kb ? a : b, .strictness) }
        if a.type.restrictiveness != b.type.restrictiveness {
            return (a.type.restrictiveness > b.type.restrictiveness ? a : b, .restrictiveType)
        }
        let aInB = startsInside(a, b), bInA = startsInside(b, a)
        if aInB != bInA { return (aInB ? a : b, .laterStart) }
        switch (a.editedAt, b.editedAt) {
        case let (x?, y?) where x != y: return (x > y ? a : b, .recentlyEdited)
        case (_?, nil): return (a, .recentlyEdited)
        case (nil, _?): return (b, .recentlyEdited)
        default: return (a.id <= b.id ? a : b, .identifier)
        }
    }

    /// Flexible 1, Committed 2, Locked In 3; none (an alarm-backed commitment) 0.
    public static func strictnessRank(_ s: Strictness?) -> Int {
        switch s {
        case .flexible?: return 1
        case .committed?: return 2
        case .lockedIn?: return 3
        case nil: return 0
        }
    }

    /// `x` starts strictly after `y` starts and before `y` ends (circular day).
    static func startsInside(_ x: PlanCommitment, _ y: PlanCommitment) -> Bool {
        let offset = DayDialModel.normalized(x.startMinute - y.startMinute)
        return offset > 0 && offset < y.durationMinutes
    }

    /// The commitment that governs at `minute`, among those that restrict time (window types and
    /// Sleep). Nested children govern inside their parent only for their own apps, so they are
    /// skipped here (the parent still governs the rest).
    public static func governing(at minute: Int, among cs: [PlanCommitment], ringingIDs: Set<String> = []) -> PlanCommitment? {
        let m = DayDialModel.normalized(minute)
        let active = cs.filter { $0.type.dialKind.canConflict && $0.parentID == nil && covers($0, m) }
        return active.dropFirst().reduce(active.first) { best, c in
            guard let best else { return c }
            return governor(best, c, ringingIDs: ringingIDs).winner
        }
    }

    static func covers(_ c: PlanCommitment, _ minute: Int) -> Bool {
        DayDialModel.normalized(minute - c.startMinute) < c.durationMinutes
    }
}

// MARK: - Conflicts while dragging (Figma 2g)

/// How to resolve one overlap. Nothing changes until the person picks one ("Release anywhere
/// else to cancel. Nothing changes until you choose.").
public struct PlanResolution: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable {
        /// Shorten the dragged commitment so it ends where the other starts ("End Gym at 9:00").
        case endDraggedAtOtherStart
        /// Start the dragged commitment where the other ends ("Start Gym at 1:00").
        case startDraggedAtOtherEnd
        /// Move the other's start to where the dragged one ends ("Start Work at 9:30").
        case startOtherAtDraggedEnd
        /// Move the other's end to where the dragged one starts ("End Work at 12:30").
        case endOtherAtDraggedStart
        /// Keep both; the ladder decides who governs the overlap.
        case keepBoth
        /// Make the dragged one a nested exception of the other (A2).
        case nestInside
    }

    public var kind: Kind
    public var title: String
    /// The commitments after the change (dragged and/or other), to save.
    public var changed: [PlanCommitment]
    /// The change loosens a commitment (shorter window): subject to its strictness timing.
    public var loosensID: String?
    public var id: String { kind.rawValue }
}

public struct PlanConflict: Equatable, Sendable {
    public var draggedID: String
    public var otherID: String
    public var overlapMinutes: Int
    /// First overlapping minute (where the governing one takes over).
    public var overlapStartMinute: Int
    public var governorID: String
    public var reason: PlanPrecedenceReason
    /// "OVERLAPS WORK".
    public var eyebrow: String
    /// "Gym 8:30–9:30 · Work 9:00".
    public var detail: String
    /// "Work is Committed and governs from 9:00. Gym would only run 8:30–9:00."
    public var explanation: String
    public var resolutions: [PlanResolution]
}

public enum PlanConflicts {
    /// Conflicts of `dragged` (its new position) with the other commitments of the day. Pairs that
    /// can't conflict (alarm points, wind down, parent/child) are skipped. Biggest overlap first.
    public static func check(dragged: PlanCommitment, among others: [PlanCommitment],
                             style: D2Format.ClockStyle, ringingIDs: Set<String> = []) -> [PlanConflict] {
        guard dragged.type.dialKind.canConflict else { return [] }
        return others.compactMap { other -> PlanConflict? in
            guard other.id != dragged.id, other.type.dialKind.canConflict,
                  other.parentID != dragged.id, dragged.parentID != other.id else { return nil }
            let overlap = DayDialModel.overlapMinutes(dragged.dialItem, other.dialItem)
            guard overlap > 0 else { return nil }
            return conflict(dragged: dragged, other: other, overlap: overlap, style: style, ringingIDs: ringingIDs)
        }
        .sorted { ($0.overlapMinutes, $1.otherID) > ($1.overlapMinutes, $0.otherID) }
    }

    static func conflict(dragged d: PlanCommitment, other o: PlanCommitment, overlap: Int,
                         style: D2Format.ClockStyle, ringingIDs: Set<String>) -> PlanConflict {
        func t(_ m: Int) -> String { D2Format.time(minuteOfDay: m, style: style, meridiem: false) }
        let (winner, reason) = PlanPrecedence.governor(d, o, ringingIDs: ringingIDs)
        let loser = winner.id == d.id ? o : d
        // Where the overlap begins: the later of the two starts (inside the other).
        let dInO = PlanPrecedence.covers(o, d.startMinute)
        let overlapStart = dInO ? d.startMinute : o.startMinute

        var explanation = "\(winner.title) "
        switch reason {
        case .sleepWindow: explanation += "governs until \(t(winner.endMinute))."
        case .strictness, .restrictiveType:
            explanation += winner.strictness.map { "is \($0.title) and governs from \(t(overlapStart))." }
                ?? "governs from \(t(overlapStart))."
        case .ringingAlarm: explanation += "is ringing and comes first."
        default: explanation += "governs from \(t(overlapStart))."
        }
        // What's left of the shadowed one.
        if DayDialModel.contains(winner.dialItem, loser.dialItem) {
            explanation += " \(loser.title) would not run."
        } else if PlanPrecedence.covers(winner, loser.startMinute) {
            explanation += " \(loser.title) would only run \(t(winner.endMinute))–\(t(loser.endMinute))."
        } else {
            explanation += " \(loser.title) would only run \(t(loser.startMinute))–\(t(winner.startMinute))."
        }

        var res: [PlanResolution] = []
        let dEndsInsideO = PlanPrecedence.covers(o, DayDialModel.normalized(d.endMinute - 1)) && !dInO
        let dStartsInsideO = dInO && !PlanPrecedence.covers(o, DayDialModel.normalized(d.endMinute - 1))
        if dEndsInsideO {
            // Gym 8:30–9:30 over Work 9:00–1:00.
            if let trimmed = resized(d, start: d.startMinute, end: o.startMinute) {
                res.append(PlanResolution(kind: .endDraggedAtOtherStart, title: "End \(d.title) at \(t(o.startMinute))",
                                          changed: [trimmed], loosensID: nil))
            }
            if let moved = resized(o, start: d.endMinute, end: o.endMinute) {
                res.append(PlanResolution(kind: .startOtherAtDraggedEnd, title: "Start \(o.title) at \(t(d.endMinute))",
                                          changed: [moved], loosensID: o.id))
            }
        } else if dStartsInsideO {
            if let trimmed = resized(d, start: o.endMinute, end: d.endMinute) {
                res.append(PlanResolution(kind: .startDraggedAtOtherEnd, title: "Start \(d.title) at \(t(o.endMinute))",
                                          changed: [trimmed], loosensID: nil))
            }
            if let moved = resized(o, start: o.startMinute, end: d.startMinute) {
                res.append(PlanResolution(kind: .endOtherAtDraggedStart, title: "End \(o.title) at \(t(d.startMinute))",
                                          changed: [moved], loosensID: o.id))
            }
        } else if PlanNesting.canNest(child: d, inside: o) {
            var child = d
            child.parentID = o.id
            res.append(PlanResolution(kind: .nestInside, title: "Inside \(o.title)", changed: [child], loosensID: nil))
        }
        res.append(PlanResolution(kind: .keepBoth, title: "Keep both · \(winner.title) governs", changed: [d], loosensID: nil))

        return PlanConflict(draggedID: d.id, otherID: o.id, overlapMinutes: overlap, overlapStartMinute: overlapStart,
                            governorID: winner.id, reason: reason,
                            eyebrow: "Overlaps \(o.title)",
                            detail: "\(d.title) \(t(d.startMinute))–\(t(d.endMinute))\(D2Format.separator)\(o.title) \(t(o.startMinute))",
                            explanation: explanation, resolutions: res)
    }

    /// A commitment moved to start…end (circular), or nil when that would be under 5 min.
    static func resized(_ c: PlanCommitment, start: Int, end: Int) -> PlanCommitment? {
        let d = DayDialModel.normalized(end - start)
        guard d >= DialDrag.minimumDurationMinutes else { return nil }
        var out = c
        out.startMinute = DayDialModel.normalized(start)
        out.durationMinutes = d
        return out
    }
}
