// Direction 2 hold-to-confirm purposes (GLOSSARY "Holds", Figma LI/Hold to Confirm 5:123).
//   End morning (I'M UP) 5 s · End early (Committed) 3 s · Emergency 3 s.
// Owner decision 5 Dec 2026: EVERY emergency / override hold is 3 s and reads its duration from
// `HoldPurpose.emergency.seconds`: the D2 Emergency hub, the bedtime unlock (D2 and the shared
// v1.2 BlockingSection), the Desk Lock OverrideSheet (was 5 s) and the v1.2 Emergency disarm.
// I'M UP (end morning) stays 5 s: it isn't an emergency.
// The hold itself is the existing pure state machine `HoldToEnd` (Shared/Core/HoldToEnd.swift);
// this file only fixes the durations, labels and accessibility names per purpose, so every screen
// uses the same numbers. VoiceOver / Switch Control never hold: they use the named action, and the
// screen asks for an explicit confirmation (an alert) before acting.
import Foundation

public enum HoldPurpose: String, CaseIterable, Sendable {
    /// "Hold to end · I'M UP": ends the morning. 5 s (owner, 3 Dec 2026).
    case endMorning
    /// Committed early exit, after a reason chip. 3 s.
    case endEarly
    /// Emergency, inside the consequence sheet. 3 s, critical tone, logged as an override.
    case emergency

    /// Seconds the press must be held continuously.
    public var seconds: TimeInterval {
        switch self {
        case .endMorning: return HoldToEnd.defaultRequired   // 5
        case .endEarly: return 3
        case .emergency: return 3
        }
    }

    /// The idle label (a verb, GUIDANCE §1.2).
    public var label: String {
        switch self {
        case .endMorning: return "Hold to end · I'M UP"
        case .endEarly: return "Hold to end early"
        case .emergency: return "Hold for emergency"
        }
    }

    /// Shown once the hold completes and the caller has reported success (Figma: "Session
    /// ended", "Session ended early", "Override logged"). Until then: `pendingLabel`.
    public var completedLabel: String {
        switch self {
        case .endMorning: return "You're up"
        case .endEarly: return "Ended early"
        case .emergency: return "Override logged"
        }
    }

    /// The custom accessibility action that replaces the hold for VoiceOver / Switch Control.
    public var accessibilityActionName: String {
        switch self {
        case .endMorning: return "End morning"
        case .endEarly: return "End early"
        case .emergency: return "Confirm emergency"
        }
    }

    /// Title of the confirmation alert the accessible path shows before acting.
    public var confirmationTitle: String {
        switch self {
        case .endMorning: return "End this morning?"
        case .endEarly: return "End this session early?"
        case .emergency: return "Use Emergency?"
        }
    }

    /// Neutral label from the end of the hold until the caller reports what its action did: the
    /// engine call can still fail, so nothing claims success early (review m1).
    public static let pendingLabel = "Ending…"

    /// Shown when the caller reports that its action failed (the screen shows the details).
    public var failedLabel: String {
        switch self {
        case .endMorning: return "Didn't end · hold again"
        case .endEarly: return "Didn't end"
        case .emergency: return "Didn't finish"
        }
    }

    /// The completed pill's label for `outcome` (nil = not reported yet). `success` overrides
    /// `completedLabel` when the caller knows better ("Arming paused").
    public func completionLabel(outcome: HoldOutcome?, success: String? = nil) -> String {
        switch outcome {
        case .succeeded: return success ?? completedLabel
        case .failed: return failedLabel
        case .cancelled, nil: return Self.pendingLabel
        }
    }

    public var isCritical: Bool { self == .emergency }

    /// "Keep holding · 3" while the press is down.
    public func holdingLabel(secondsLeft: Int) -> String { "Keep holding · \(max(secondsLeft, 1))" }

    /// A fresh state machine for this purpose.
    public func makeMachine(isEnabled: Bool = true) -> HoldToEnd { HoldToEnd(required: seconds, isEnabled: isEnabled) }
}

/// What the caller's action did after a completed hold (LIHoldToConfirm's optional outcome).
public enum HoldOutcome: Equatable, Sendable {
    case succeeded
    case failed
    /// The caller didn't act (e.g. the person cancelled a follow-up confirmation): back to idle.
    case cancelled
}
