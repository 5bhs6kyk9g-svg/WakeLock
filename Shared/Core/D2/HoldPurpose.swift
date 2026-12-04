// Direction 2 hold-to-confirm purposes (GLOSSARY "Holds", Figma LI/Hold to Confirm 5:123).
//   End morning (I'M UP) 5 s · End early (Committed) 3 s · Emergency 3 s.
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

    /// Shown once the hold completes (Figma: "Session ended", "Session ended early",
    /// "Override logged").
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

    public var isCritical: Bool { self == .emergency }

    /// "Keep holding · 3" while the press is down.
    public func holdingLabel(secondsLeft: Int) -> String { "Keep holding · \(max(secondsLeft, 1))" }

    /// A fresh state machine for this purpose.
    public func makeMachine(isEnabled: Bool = true) -> HoldToEnd { HoldToEnd(required: seconds, isEnabled: isEnabled) }
}
