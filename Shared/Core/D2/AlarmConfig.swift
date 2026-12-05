// Direction 2 · Alarm: the alarm configuration (D1 S05 54:4155, S05b 54:4231), the verifiable
// arming status (S06 54:4344), the sound options with their safeguards, and the audible-fallback
// consent copy v1 (docs/validation/ALARM_ENGINE_VALIDATION.md §0.2). Pure and unit-tested.
//
// Nothing here changes how alarms are planned or armed:
//  - duration / spacing / arm-ahead are the existing `SequenceSettings` (5–90 min, default 15,
//    spacing widened automatically past `AlarmLimits.maxAlarmsPerSequence`), saved with the
//    existing `AlarmEngine.updateSettings`;
//  - the sound options ARE the existing per-commitment `AlarmMode` + `escalateAfterMinutes`, via
//    the merged `AudibleFallbackPolicy` view (Silent only / Audible after N min / Audible always),
//    saved with the existing `AlarmEngine.upsert` (which refuses mode changes while it runs);
//  - safeguards come from the merged `AudibleFallbackRules.decide` (advisory, never switch a choice);
//  - arming status comes from `status(now:)` / `health(_:)`, never from schedules alone (RC U8).
import Foundation

// MARK: - Spacing and duration

public struct AlarmSpacingModel: Equatable, Sendable {
    public var settings: SequenceSettings

    public init(_ settings: SequenceSettings) { self.settings = settings }

    /// The durations offered: 5–90 min (`SequenceSettings.durationOptions`). Default 15.
    public static let durationOptions = SequenceSettings.durationOptions
    public static let defaultDuration = SequenceSettings().durationMinutes

    /// "Every 5 s · 180 pulses."
    public var pulsesLine: String {
        "Every \(AlarmCopy.interval(seconds: settings.effectiveIntervalSeconds)) · \(settings.alarmCount) pulses."
    }

    /// The auto-widen explanation, only when the chosen spacing was widened:
    /// "At 90 min the spacing widens from 5 s to 8 s to stay within the alarm budget (720 per morning)."
    public var widenLine: String? {
        guard settings.isIntervalWidened else { return nil }
        let chosen = max(settings.intervalSeconds, SequenceSettings.minimumInterval)
        return "At \(D2Format.duration(minutes: settings.durationMinutes)) the spacing widens from \(AlarmCopy.interval(seconds: chosen)) "
            + "to \(AlarmCopy.interval(seconds: settings.effectiveIntervalSeconds)) to stay within the alarm budget "
            + "(\(AlarmLimits.maxAlarmsPerSequence) per morning)."
    }

    /// Always-shown explanation of the rule (Figma S05b): "Longer alarms keep at most 720 pulses: …".
    public static let widenRule = "One morning holds at most \(AlarmLimits.maxAlarmsPerSequence) pulses. Longer alarms space them out automatically."

    /// Mornings armed ahead: "The next 2 wake-ups." plus the reduction when long sequences need it.
    public var armAheadLine: String {
        let eff = settings.effectiveArmAhead
        var s = "The next \(eff == 1 ? "wake-up" : "\(eff) wake-ups"), not days."
        if eff < settings.armAhead {
            s += " At \(D2Format.duration(minutes: settings.durationMinutes)) WakeLock keeps \(eff) armed so iOS never holds more than "
                + "\(AlarmLimits.maxPendingAlarms) alarms. Opening WakeLock, I'M UP and background refresh arm the next."
        }
        return s
    }
}

// MARK: - Sound options

public enum AlarmSoundOptions {
    /// The three options, in order.
    public enum Choice: String, Equatable, Sendable, CaseIterable {
        case silentOnly, audibleAfter, audibleAlways
        public var title: String {
            switch self {
            case .silentOnly: return "Silent only"
            case .audibleAfter: return "Audible after"
            case .audibleAlways: return "Audible always"
            }
        }
    }

    public static func choice(of p: AudibleFallbackPolicy) -> Choice {
        switch p {
        case .silentOnly: return .silentOnly
        case .audibleAfter: return .audibleAfter
        case .audibleAlways: return .audibleAlways
        }
    }

    /// Minutes offered for "Audible after": the existing escalation options shorter than the
    /// sequence (plus the current value, so it is never silently changed).
    public static func afterOptions(durationMinutes: Int, current: Int?) -> [Int] {
        AlarmMode.escalationOptions.filter { $0 < durationMinutes || $0 == current }
    }

    /// The policy a choice maps to, keeping the current delay when there is one.
    public static func policy(for choice: Choice, current: AudibleFallbackPolicy, durationMinutes: Int) -> AudibleFallbackPolicy {
        switch choice {
        case .silentOnly: return .silentOnly
        case .audibleAlways: return .audibleAlways
        case .audibleAfter:
            if case .audibleAfter(let m) = current { return .audibleAfter(minutes: m) }
            let options = afterOptions(durationMinutes: durationMinutes, current: nil)
            let m = options.contains(AudibleFallbackPolicy.suggestedFallbackMinutes)
                ? AudibleFallbackPolicy.suggestedFallbackMinutes : (options.first ?? AudibleFallbackPolicy.suggestedFallbackMinutes)
            return .audibleAfter(minutes: m)
        }
    }

    /// "Silent only" / "Audible after 5 min" / "Audible always".
    public static func title(_ p: AudibleFallbackPolicy) -> String {
        switch p {
        case .silentOnly: return "Silent only"
        case .audibleAfter(let m): return "Audible after \(m) min"
        case .audibleAlways: return "Audible always"
        }
    }

    /// What the option does, in one sentence.
    public static func explanation(_ p: AudibleFallbackPolicy, settings: SequenceSettings) -> String {
        switch p {
        case .silentOnly:
            return "Every pulse is silent. It relies on your Watch."
        case .audibleAfter(let m):
            if p.firstAudibleOffset(settings: settings) == nil {
                return "Your alarm lasts \(D2Format.duration(minutes: settings.durationMinutes)), so it would never reach sound. Choose a shorter delay or a longer alarm."
            }
            return "Starts silent. If you haven't held I'M UP after \(m) min, the rest plays a sound from your iPhone until you do."
        case .audibleAlways:
            return "Every pulse plays a sound from your iPhone from the start."
        }
    }

    /// Making the alarm audible (or audible sooner) needs an explicit confirmation, as in the
    /// existing editor ("Turn on sound"). Going quieter never does.
    public static func needsConfirmation(from old: AudibleFallbackPolicy, to new: AudibleFallbackPolicy,
                                         settings: SequenceSettings) -> Bool {
        guard let newOffset = new.firstAudibleOffset(settings: settings) else { return false }
        guard let oldOffset = old.firstAudibleOffset(settings: settings) else { return true }
        return newOffset < oldOffset
    }

    public static func confirmationTitle(_ p: AudibleFallbackPolicy) -> String {
        if case .audibleAlways = p { return "Play sound?" }
        return "Add sound after a delay?"
    }

    public static func confirmationMessage(_ p: AudibleFallbackPolicy) -> String {
        switch p {
        case .audibleAlways:
            return "Every pulse plays a sound through your iPhone speaker. Anyone nearby may hear it. Use it only where sound is OK."
        case .audibleAfter(let m):
            return "Starts silent. If you haven't held I'M UP after \(m) min, the rest plays a sound through your iPhone speaker. Anyone nearby may hear it."
        case .silentOnly:
            return ""
        }
    }

    public static let confirmTitle = "Turn on sound"
    public static let keepSilentTitle = "Keep silent"
}

// MARK: - Safeguard warnings

public struct AlarmSafeguardLine: Equatable, Sendable, Identifiable {
    public enum Tone: Equatable, Sendable { case info, caution, critical }
    public enum Action: Equatable, Sendable { case runTestAlarm, askConsent, reinstall }
    public var id: String
    public var tone: Tone
    public var text: String
    public var action: Action?
}

public enum AlarmSafeguardCopy {
    /// Lines for one commitment's decision (from `AlarmEngine.audibleSafeguards()`).
    /// `consentStepEnabled`: `UIFlags.audibleFallbackConsent`; without it the consent step is never offered.
    public static func lines(_ d: AudibleFallbackDecision, settings: SequenceSettings,
                             consentStepEnabled: Bool) -> [AlarmSafeguardLine] {
        let g = d.safeguard
        let tone: AlarmSafeguardLine.Tone = g.level == .critical ? .critical : (g.level == .caution ? .caution : .info)
        var out: [AlarmSafeguardLine] = []
        for r in g.reasons {
            switch r {
            case .silentUnconfirmed:
                out.append(.init(id: r.rawValue, tone: tone,
                                 text: "Your alarm is silent and relies on your Watch. You haven't confirmed that a test alarm reached it.",
                                 action: .runTestAlarm))
            case .silentConfirmationStale:
                out.append(.init(id: r.rawValue, tone: tone,
                                 text: "Your Watch test is out of date (over 30 days, or iOS updated). Run it again.",
                                 action: .runTestAlarm))
            case .fallbackNeverReached:
                out.append(.init(id: r.rawValue, tone: .caution,
                                 text: "The sound delay is as long as the alarm, so it would never play.", action: nil))
            case .audibleFileMissing:
                out.append(.init(id: r.rawValue, tone: .critical,
                                 text: "The alarm sound is missing from this install, so audible pulses would be silent. Reinstall WakeLock.",
                                 action: .reinstall))
            case .silentPartUnconfirmed:
                out.append(.init(id: r.rawValue, tone: .info,
                                 text: "The first \(firstMinutes(d.armed, settings: settings)) are silent and rely on your Watch.",
                                 action: .runTestAlarm))
            case .audibleWakesOthers:
                out.append(.init(id: r.rawValue, tone: .info,
                                 text: "Sound plays from your iPhone speaker. Anyone nearby may hear it.", action: nil))
            case .audibleFallbackByConsent:
                out.append(.init(id: r.rawValue, tone: .info,
                                 text: "You allowed a sound backup: until you confirm a Watch test, sound starts after \(AudibleFallbackRules.fallbackMinutes) min.",
                                 action: .runTestAlarm))
            }
        }
        if consentStepEnabled, g.actions.contains(.askFallbackConsent) {
            out.append(.init(id: "askConsent", tone: .info, text: "You can add a sound backup in case your Watch doesn't wake you.",
                             action: .askConsent))
        }
        return out
    }

    private static func firstMinutes(_ p: AudibleFallbackPolicy, settings: SequenceSettings) -> String {
        if case .audibleAfter(let m) = p { return D2Format.duration(minutes: m) }
        return "minutes"
    }
}

// MARK: - Arming status (verifiable)

/// A pure mirror of the engine's `HomeStatus` plus the health of the commitment's next morning.
public enum AlarmArmingPhase: Equatable, Sendable {
    case noAlarms
    case off
    case needsPermission
    case paused
    case arming(done: Int, total: Int)
    case ringing
    case armed
    case partial(present: Int, expected: Int)
    case notArmed
}

public struct AlarmArmingStatus: Equatable, Sendable {
    public enum Tone: Equatable, Sendable { case lockedIn, neutral, warning, critical }
    /// Chip text (caps in the view): "Armed", "Partly armed", "Not armed", "Paused", "Arming", "Off".
    public var chip: String
    public var tone: Tone
    /// "Armed for Wed 4:00 AM".
    public var title: String
    /// "Read back from iOS at 2:36 PM" / problem detail.
    public var detail: String?
}

public enum AlarmArmingResolver {
    /// `next`: the commitment's next morning; `checkedAt`: the last reconcile (iOS read back);
    /// `readFailed`: the last AlarmKit read failed.
    public static func resolve(phase: AlarmArmingPhase, next: Date?, checkedAt: Date?, readFailed: Bool,
                               now: Date, calendar: Calendar, style: D2Format.ClockStyle) -> AlarmArmingStatus {
        let when = next.map { AlarmCopy.dayTime($0, now: now, calendar: calendar, style: style) }
        let readBack = checkedAt.map { "Read back from iOS at \(D2Format.time($0, calendar: calendar, style: style))" }
        switch phase {
        case .armed:
            if readFailed {
                return AlarmArmingStatus(chip: "Not verified", tone: .warning, title: when.map { "\($0) · last seen armed" } ?? "Last seen armed",
                                         detail: "Couldn't read iOS alarms just now. Tap Verify now.")
            }
            return AlarmArmingStatus(chip: "Armed", tone: .lockedIn, title: when.map { "Armed for \($0)" } ?? "Armed", detail: readBack)
        case .partial(let present, let expected):
            return AlarmArmingStatus(chip: "Partly armed", tone: .warning, title: when.map { "\($0) is only partly armed" } ?? "Partly armed",
                                     detail: "\(present) of \(expected) pulses are scheduled. Tap Verify now, or shorten the duration.")
        case .notArmed:
            return AlarmArmingStatus(chip: "Not armed", tone: .critical, title: when.map { "\($0) is not armed" } ?? "Not armed",
                                     detail: "Tap Verify now. If it stays this way, see Readiness.")
        case .arming(let done, let total):
            return AlarmArmingStatus(chip: "Arming", tone: .neutral, title: "Scheduling pulses · \(done) of \(total)", detail: nil)
        case .paused:
            return AlarmArmingStatus(chip: "Paused", tone: .warning, title: "Arming is paused",
                                     detail: "Emergency disarm is on. Nothing rings until you resume arming.")
        case .needsPermission:
            return AlarmArmingStatus(chip: "Not armed", tone: .critical, title: "Alarms are off for WakeLock",
                                     detail: "Nothing can ring. Turn on Alarms in Settings › Apps › WakeLock.")
        case .ringing:
            return AlarmArmingStatus(chip: "Ringing", tone: .neutral, title: "Ringing now", detail: nil)
        case .off:
            return AlarmArmingStatus(chip: "Off", tone: .neutral, title: "This alarm is off", detail: "Turn it on to arm it.")
        case .noAlarms:
            return AlarmArmingStatus(chip: "Not armed", tone: .neutral, title: "Nothing coming up", detail: nil)
        }
    }
}

// MARK: - Audible fallback consent (copy v1)

/// The consent step's copy, version 1 (docs/validation/ALARM_ENGINE_VALIDATION.md §0.2, "Consent
/// copy proposal (copy version 1, for owner approval)"). `version` must equal
/// `AudibleFallbackConsent.currentCopyVersion`: a material change bumps both.
///
/// Deviation from the proposal, deliberately: the bracketed "It can play even when your iPhone is
/// on Silent." sentence is NOT shown (it is pending device test V4 step 6; never claim what isn't
/// verified), and the bracketed Settings location is filled with where this UI puts it.
///
/// Owner edit 5 Dec 2026: the speaker line now reads "The sound comes from your iPhone's speaker.
/// Anyone in the room will hear it." and the who-hears line "Who will hear it: …". Still copy
/// version 1: it has not shipped, and the whole copy is PENDING OWNER APPROVAL (no grant has been
/// recorded on any released build). The Silent-mode sentence stays out pending device test V4.
public enum AudibleConsentCopy {
    public static let version = 1
    public static let title = "If your Watch doesn't wake you"
    public static let intro = "WakeLock alarms are silent. They tap your wrist through your Apple Watch. You haven't yet confirmed that a test alarm reached your Watch, so WakeLock can add sound as a backup."
    public static let ifYouAllow = "If you allow sound:"
    public static let points = [
        "Your alarm starts silent, as usual.",
        "If you haven't held I'M UP after 5 minutes, the rest of that alarm plays a sound from your iPhone until you do. Stopping a single pulse on your Watch doesn't prevent this; only I'M UP does.",
        "The sound comes from your iPhone's speaker. Anyone in the room will hear it.",
        "When you confirm that a test alarm reached your Watch, your alarms go back to fully silent. If that confirmation is more than 30 days old, or iOS has updated since, the sound backup comes back until you confirm again.",
        "Desk Lock and work sessions never use this sound.",
    ]
    public static let whoHears = "Who will hear it: anyone in the room or nearby, such as a partner, family or housemates."
    public static let changeLater = "You can change this any time in an alarm's Sound settings."
    public static let allow = "Allow sound after 5 minutes"
    public static let decline = "Keep silent"
    public static let afterDecline = "Your alarms stay silent. Because a silent alarm only works if it reaches your wrist, WakeLock will keep reminding you to test your Watch."
    public static let afterAllow = "Sound backup on. Your alarm starts silent; if you haven't held I'M UP after 5 minutes, it plays a sound until you do."

    /// "Sound backup: allowed · copy v1" etc. for the settings row.
    public static func stateLine(_ s: AudibleFallbackConsentState) -> String {
        switch s {
        case .notAsked: return "Not set"
        case .granted: return "Allowed after 5 min"
        case .declined: return "Kept silent"
        }
    }
}
