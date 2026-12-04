// Direction 2 · Focus (D1 15–19, 55:5270 … 56:3638) and Creator windows (D1 C1a 51:1496,
// C5 53:1523, 07). Pure and Linux-testable.
//
// NOT OPERATIONAL. There is no Day engine and no per-commitment Screen Time restriction yet:
// app locking needs Apple's Family Controls distribution approval and device validation. The
// views that use this are compiled behind `UIFlags.focusCommitments` / `UIFlags.creatorWindows`
// (both OFF) and take every fact as input; nothing here claims apps are locked unless the caller
// says blocking is active for that block. The Creator Browser (Phase 4) is out of scope.
//
// Exit rules (GLOSSARY "Strictness", DECISIONS #1):
//   Flexible  → tap End, one confirm alert.
//   Committed → reason chip + 3-s hold (HoldPurpose.endEarly).
//   Locked In → no early end. Emergency only. (Option B "5-min wait" was rejected.)
//   Emergency (any level) → consequence sheet → 3-s hold → logged override.
import Foundation

public enum MoreFocusExit: Equatable, Sendable {
    case tapAndConfirm
    case reasonAndHold(seconds: TimeInterval)
    case emergencyOnly

    public static func rule(for s: Strictness) -> MoreFocusExit {
        switch s {
        case .flexible: return .tapAndConfirm
        case .committed: return .reasonAndHold(seconds: HoldPurpose.endEarly.seconds)
        case .lockedIn: return .emergencyOnly
        }
    }

    /// One line explaining the rule (onboarding / config / Settings › Strictness).
    public static func explanation(for s: Strictness) -> String {
        switch s {
        case .flexible: return "End any time: tap End, then confirm."
        case .committed: return "End early with a reason and a 3-second hold."
        case .lockedIn: return "No early end. Emergency only."
        }
    }
}

public enum MoreFocusEndReason: String, CaseIterable, Sendable, Identifiable {
    case doneEarly
    case plansChanged
    case notToday

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .doneEarly: return "Done early"
        case .plansChanged: return "Plans changed"
        case .notToday: return "Not today"
        }
    }
}

/// One focus block as the caller knows it. `blockingActive` is true only when Screen Time
/// restrictions are really applied to this block (approved, authorised, apps chosen).
public struct MoreFocusSession: Equatable, Sendable {
    public var title: String
    public var strictness: Strictness
    public var start: Date
    public var end: Date
    public var blockingActive: Bool

    public init(title: String = "Deep Work", strictness: Strictness, start: Date, end: Date, blockingActive: Bool) {
        self.title = title
        self.strictness = strictness
        self.start = start
        self.end = end
        self.blockingActive = blockingActive
    }

    public var exit: MoreFocusExit { .rule(for: strictness) }
    public var durationMinutes: Int { max(Int((end.timeIntervalSince(start) / 60).rounded()), 0) }

    public func remaining(at now: Date) -> TimeInterval { max(end.timeIntervalSince(now), 0) }

    /// Elapsed fraction 0…1 (the ring shows ELAPSED, labelled as such).
    public func elapsedFraction(at now: Date) -> Double {
        let total = end.timeIntervalSince(start)
        guard total > 0 else { return 1 }
        return min(max(now.timeIntervalSince(start) / total, 0), 1)
    }

    public func isFinished(at now: Date) -> Bool { now >= end }

    /// GUIDANCE §5.9 owner line, verbatim.
    public static let ownerLine = "One task. Undivided attention."

    /// Hero eyebrow: "Deep Work · Committed".
    public var eyebrow: String { "\(title) · \(strictness.title)" }

    /// What restricts this block right now. Never claims locking that isn't applied.
    public var restrictionLine: String {
        blockingActive ? "Blocking on until the block ends." : "Reminders only: your apps stay open."
    }

    /// End-early sheet body (18a/18b). Only states what will actually change.
    public func endEarlyBody(at now: Date) -> String {
        let unused = D2Format.duration(minutes: Int((remaining(at: now) / 60).rounded(.down)))
        let lifts = blockingActive ? " Blocking for this block ends now." : ""
        return "Ending now leaves \(unused) unused.\(lifts)"
    }

    /// Completion headline (19): only when the block ran to its end.
    public var completedHeadline: String { "\(title) complete · \(D2Format.duration(minutes: durationMinutes))" }

    /// The observed evidence line on the completion card.
    public func observedLine(calendar: Calendar, style: D2Format.ClockStyle) -> String {
        let span = "\(D2Format.time(start, calendar: calendar, style: style, meridiem: false))–\(D2Format.time(end, calendar: calendar, style: style))"
        return blockingActive ? "Restrictions ran \(span) · no early exit" : "Reminder block ran \(span) · no early exit"
    }

    public static let notMeasuredLine = "Not measured: what you worked on, or how well."
}

/// A Creator window (Phase 1: timed native un-shield). Phase 4 Creator Browser NOT implemented.
public struct MoreCreatorWindow: Equatable, Sendable {
    public var start: Date
    public var end: Date
    /// Names the person typed for the apps (tokens are opaque: we can't read the real names).
    public var appNames: [String]
    /// Screen Time restrictions are really applied outside this window.
    public var blockingActive: Bool
    /// Parent commitment when the window is a nested exception ("inside Work").
    public var parentTitle: String?

    public init(start: Date, end: Date, appNames: [String], blockingActive: Bool, parentTitle: String? = nil) {
        self.start = start
        self.end = end
        self.appNames = appNames
        self.blockingActive = blockingActive
        self.parentTitle = parentTitle
    }

    /// GUIDANCE §5.10 owner line, verbatim.
    public static let ownerLine = "Create. Publish. Leave."
    public static let notSeenLine = "We can't see your posts. \u{201C}I published\u{201D} is recorded as confirmed by you."
    public static let publishedLine = "Published. Another promise kept."

    public var appsText: String {
        switch appNames.count {
        case 0: return "Your chosen apps"
        case 1: return appNames[0]
        default: return appNames.dropLast().joined(separator: ", ") + " and " + appNames[appNames.count - 1]
        }
    }

    public func eyebrow(calendar: Calendar, style: D2Format.ClockStyle) -> String {
        var s = "Creator window · \(D2Format.time(start, calendar: calendar, style: style, meridiem: false))–\(D2Format.time(end, calendar: calendar, style: style))"
        if let parentTitle { s += " · inside \(parentTitle)" }
        return s
    }

    /// While open (C1a / 07). Feeds are never hidden in the native apps: the length is the limit.
    public func openLine(calendar: Calendar, style: D2Format.ClockStyle) -> String {
        let until = D2Format.time(end, calendar: calendar, style: style)
        return blockingActive
            ? "\(appsText) open normally until \(until). Their feeds are not hidden."
            : "Reminder only: your apps were never locked. This window ends at \(until)."
    }

    /// Ending (C5). REVIEW #9: "lock again" only when blocking is really active.
    public func endingLine(calendar: Calendar, style: D2Format.ClockStyle) -> String {
        let at = D2Format.time(end, calendar: calendar, style: style)
        return blockingActive ? "\(appsText) lock again at \(at)." : "\(appsText) reminders end at \(at)."
    }

    /// The last two minutes count as "ending" (GUIDANCE §5.10 "Two minutes. Finish the post.").
    public func isEnding(at now: Date) -> Bool { now < end && end.timeIntervalSince(now) <= 120 }
}
