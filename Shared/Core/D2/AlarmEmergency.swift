// Direction 2 · Alarm: the Emergency hub, its consequence sheets and the results (ARCHITECTURE A3;
// Figma D2 4a "Emergency"; D1 S09a 54:5873 current engine, S09a′ 69:3797 wake-only, S09b 54:6117
// paused, 09c 69:3860 another commitment's own exit). Pure and unit-tested (D2AlarmTests).
//
// What each action does is the EXISTING engine API, nothing new:
//  - `.stopWakeAlarm`        → `emergencyDisarm(scope: .currentWakeAlarm)` (merged validation work):
//    stops the wake alarm ringing or running now; future alarms and other commitments stay.
//    Offered ONLY when `UIFlags.wakeOnlyEmergency` is ON (device tests V1–V12) and a wake alarm is
//    actually ringing/running (otherwise the engine call is a no-op, so it isn't offered).
//  - `.turnOffFutureAlarms`  → `emergencyDisarm(scope: .allFuture)` with the flag ON: the separate,
//    explicit option (owner decision #3 / #11).
//  - `.emergencyDisarm`      → `emergencyDisarm()` (= `.allFuture`) with the flag OFF: exactly the
//    v1.2 behaviour, with honest copy (it pauses everything until Resume).
// Other active restrictions keep their own exits: Desk Lock → its Emergency override (3 s hold,
// existing `OverrideSheet`); bedtime blocking → its emergency unlock in the sleep area.
// Every action: tap → consequence sheet → 3 s hold (`HoldPurpose.emergency`) → logged override.
import Foundation

public enum EmergencyActionKind: String, Equatable, Sendable, CaseIterable {
    case stopWakeAlarm
    case turnOffFutureAlarms
    case emergencyDisarm

    /// The engine scope this action calls `emergencyDisarm(scope:)` with.
    public var scope: EmergencyScope {
        switch self {
        case .stopWakeAlarm: return .currentWakeAlarm
        case .turnOffFutureAlarms, .emergencyDisarm: return .allFuture
        }
    }

    public var pausesArming: Bool { scope == .allFuture }
}

public struct EmergencyAction: Equatable, Sendable, Identifiable {
    public var kind: EmergencyActionKind
    public var id: String { kind.rawValue }
    /// Button in the hub ("Stop this wake alarm").
    public var title: String
    /// One-line summary under the button in the hub.
    public var summary: String
    /// Consequence sheet: the body (A3.2: what happens, in one or two sentences).
    public var consequence: String
    /// Consequence sheet: the small print (how it's recorded, what else is separate).
    public var recordLine: String
    /// The 3 s hold's label ("Hold 3 s · stop this wake alarm").
    public var holdLabel: String
    /// Message of the accessible confirmation alert (VoiceOver / Switch Control).
    public var accessibleConfirmation: String
    /// The default (prominent) action in the hub.
    public var isDefault: Bool
}

public struct EmergencyOtherExit: Equatable, Sendable, Identifiable {
    public enum Kind: String, Equatable, Sendable { case deskOverride, bedtimeUnlock }
    public var kind: Kind
    public var id: String { kind.rawValue }
    public var title: String
    public var detail: String
}

public struct EmergencyHubInputs: Equatable, Sendable {
    public var now: Date
    public var calendar: Calendar
    public var clockStyle: D2Format.ClockStyle
    /// `UIFlags.wakeOnlyEmergency`.
    public var wakeOnlyEnabled: Bool
    /// A wake alarm is ringing or running now: `EmergencyScopeRules.current(...)` is not empty, or
    /// untracked alarms ring (the `.currentWakeAlarm` plan stops those too).
    public var wakeAlarmStoppable: Bool
    /// What rings is a test alarm (never recorded).
    public var ringingIsTest: Bool
    /// Anything is ringing or running now (for the flag-OFF copy).
    public var anythingRinging: Bool
    /// A Desk Lock session is active (`activeDesk`): it has its own Emergency override.
    public var deskSessionActive: Bool
    /// Bedtime blocking is shielding now (`BlockingManager.isShieldingNow`).
    public var bedtimeBlockingActive: Bool
    /// The next wake alarm AFTER the one ringing (or the next one, if none rings).
    public var next: AlarmNext?
    /// Arming is already paused (an earlier Emergency disarm).
    public var alreadyPaused: Bool
    /// iOS still holds WakeLock alarms (`!systemAlarms.isEmpty || untrackedRinging`). After an
    /// Emergency disarm that left survivors the engine is paused but asks "Try again".
    public var alarmsPresent: Bool
    /// The last AlarmKit read failed, so "nothing held" can't be claimed (`systemReadFailed`).
    public var alarmsUnverified: Bool

    public init(now: Date, calendar: Calendar, clockStyle: D2Format.ClockStyle, wakeOnlyEnabled: Bool,
                wakeAlarmStoppable: Bool, ringingIsTest: Bool = false, anythingRinging: Bool,
                deskSessionActive: Bool = false, bedtimeBlockingActive: Bool = false, next: AlarmNext?,
                alreadyPaused: Bool = false, alarmsPresent: Bool = false, alarmsUnverified: Bool = false) {
        self.now = now; self.calendar = calendar; self.clockStyle = clockStyle; self.wakeOnlyEnabled = wakeOnlyEnabled
        self.wakeAlarmStoppable = wakeAlarmStoppable; self.ringingIsTest = ringingIsTest; self.anythingRinging = anythingRinging
        self.deskSessionActive = deskSessionActive; self.bedtimeBlockingActive = bedtimeBlockingActive; self.next = next
        self.alreadyPaused = alreadyPaused; self.alarmsPresent = alarmsPresent; self.alarmsUnverified = alarmsUnverified
    }
}

public struct EmergencyHubState: Equatable, Sendable {
    public var title = "Emergency"
    public var safetyLine = AlarmCopy.safetyLine
    /// Alarm actions, default first.
    public var actions: [EmergencyAction]
    /// Shown when the flag is ON but no wake alarm rings ("No wake alarm is ringing…").
    public var note: String?
    /// Other restrictions and their own exits.
    public var otherExits: [EmergencyOtherExit]

    public var defaultAction: EmergencyAction? { actions.first { $0.isDefault } }
}

public enum EmergencyHubResolver {
    public static func resolve(_ i: EmergencyHubInputs) -> EmergencyHubState {
        var actions: [EmergencyAction] = []
        var note: String?
        let nextSentence = i.next.map { AlarmCopy.dayTimeInSentence($0.start, now: i.now, calendar: i.calendar, style: i.clockStyle) }

        if i.alreadyPaused {
            // Paused, but an earlier disarm may have left alarms behind (the engine's banner asks
            // "Try again"): the same all-alarms disarm stays available as the retry. "Nothing is
            // scheduled" is only said when iOS verifiably holds no WakeLock alarm.
            if i.anythingRinging || i.alarmsPresent {
                note = i.anythingRinging
                    ? "Arming is paused, but a WakeLock alarm is still ringing. Emergency disarm again to stop it."
                    : "Arming is paused, but iOS still holds WakeLock alarms. Emergency disarm again to remove them."
                actions.append(retryDisarm(i))
            } else if i.alarmsUnverified {
                note = "Arming is paused. WakeLock couldn't check iOS alarms just now. Emergency disarm again to make sure none are left."
                actions.append(retryDisarm(i))
            } else {
                note = "Arming is already paused. iOS holds no WakeLock alarm, and none is scheduled until you resume."
            }
        } else if i.wakeOnlyEnabled {
            if i.wakeAlarmStoppable {
                actions.append(stopWake(i, nextSentence: nextSentence))
            } else {
                note = "No wake alarm is ringing. Your upcoming alarms stay armed."
            }
            actions.append(turnOffFuture(i, nextSentence: nextSentence, isDefault: false))
        } else {
            actions.append(legacyDisarm(i, nextSentence: nextSentence))
        }

        var exits: [EmergencyOtherExit] = []
        if i.deskSessionActive {
            exits.append(EmergencyOtherExit(kind: .deskOverride, title: "Desk Lock emergency override",
                                            detail: "Desk Lock ends at your Mac. Its own override ends this session only and is recorded."))
        }
        if i.bedtimeBlockingActive {
            exits.append(EmergencyOtherExit(kind: .bedtimeUnlock, title: "Unlock bedtime blocking",
                                            detail: "Bedtime blocking has its own emergency unlock. Alarms are not affected."))
        }
        return EmergencyHubState(actions: actions, note: note, otherExits: exits)
    }

    private static func stopWake(_ i: EmergencyHubInputs, nextSentence: String?) -> EmergencyAction {
        var consequence = "Stops this wake alarm now."
        if let n = i.next, let s = nextSentence {
            consequence += n.armed ? " \(s) stays armed." : " Your future alarms are not changed. \(s) isn't fully armed yet; check Today afterwards."
        } else {
            consequence += " Your future alarms are not changed."
        }
        if i.deskSessionActive { consequence += " Desk Lock keeps running and ends at your Mac." }
        let record = i.ringingIsTest
            ? "Test alarms are never recorded. Turning off every alarm is a separate choice."
            : "Recorded as an emergency for this alarm only. Turning off every alarm is a separate choice."
        return EmergencyAction(kind: .stopWakeAlarm, title: "Stop this wake alarm",
                               summary: "Only the alarm ringing now. Future alarms and other commitments stay.",
                               consequence: consequence, recordLine: record,
                               holdLabel: "Hold 3 s · stop this wake alarm",
                               accessibleConfirmation: consequence, isDefault: true)
    }

    private static func turnOffFuture(_ i: EmergencyHubInputs, nextSentence: String?, isDefault: Bool) -> EmergencyAction {
        let consequence = pauseConsequence(i, nextSentence: nextSentence)
        return EmergencyAction(kind: .turnOffFutureAlarms, title: "Turn off future alarms",
                               summary: "Removes every WakeLock alarm, including Desk Lock, and pauses arming until you resume.",
                               consequence: consequence,
                               recordLine: "Recorded as an emergency, and so is each alarm that passes while arming is paused.",
                               holdLabel: "Hold 3 s to turn off all alarms",
                               accessibleConfirmation: consequence, isDefault: isDefault)
    }

    private static func legacyDisarm(_ i: EmergencyHubInputs, nextSentence: String?) -> EmergencyAction {
        let consequence = pauseConsequence(i, nextSentence: nextSentence)
        return EmergencyAction(kind: .emergencyDisarm, title: "Emergency disarm",
                               summary: "Stops every WakeLock alarm and pauses arming until you resume.",
                               consequence: consequence,
                               recordLine: "Recorded as an emergency, and so is each alarm that passes while arming is paused.",
                               holdLabel: "Hold 3 s to stop all alarms",
                               accessibleConfirmation: consequence, isDefault: true)
    }

    /// Paused already: the same `emergencyDisarm()` call (`.allFuture`), again, to remove what's left.
    private static func retryDisarm(_ i: EmergencyHubInputs) -> EmergencyAction {
        let consequence = i.anythingRinging
            ? "Stops the alarm ringing now and removes every WakeLock alarm iOS still holds. Arming stays paused until you tap Resume."
            : "Removes every WakeLock alarm iOS still holds. Arming stays paused until you tap Resume."
        return EmergencyAction(kind: .emergencyDisarm, title: "Emergency disarm again",
                               summary: "Arming is already paused. This removes the WakeLock alarms that are left.",
                               consequence: consequence,
                               recordLine: "Recorded as an emergency, and so is each alarm that passes while arming is paused.",
                               holdLabel: "Hold 3 s to stop all alarms",
                               accessibleConfirmation: consequence, isDefault: true)
    }

    /// S09a (current engine), honest: it stops everything and pauses until Resume.
    private static func pauseConsequence(_ i: EmergencyHubInputs, nextSentence: String?) -> String {
        let lead = i.anythingRinging
            ? "Stops this alarm now and pauses all WakeLock alarms until you tap Resume."
            : "Removes every WakeLock alarm and pauses arming until you tap Resume."
        if let s = nextSentence {
            // "Tomorrow, Wed 4:00 AM, will not ring unless you resume."
            return "\(lead) \(s) will not ring unless you resume."
        }
        return lead + " Nothing will ring until you resume."
    }
}

// MARK: - Results

/// What the takeover / Today shows after an emergency action.
public enum EmergencyResult: Equatable, Sendable {
    case paused
    case wakeStopped
}

/// S09b: arming paused. Resume is the ONLY prominent action.
public struct AlarmPausedState: Equatable, Sendable {
    public var eyebrow = "Emergency · arming paused"
    public var headline = "All WakeLock alarms are paused."
    public var body: String
    public var statusTitle = "Alarms paused"
    public var statusDetail = "Shown on Today until you resume."
    public var recordLine = "Recorded as an emergency. Each alarm that passes while paused is recorded too, so it ends the wake streak."
    public var resumeTitle = "Resume arming"
    public var resumeBusyTitle = "Resuming…"
    public var footer = "Alarms stay paused until you resume."
}

public enum AlarmPausedResolver {
    public static func resolve(next: Date?, now: Date, calendar: Calendar, style: D2Format.ClockStyle) -> AlarmPausedState {
        guard let next else { return AlarmPausedState(body: "No WakeLock alarm will ring until you resume.") }
        let s = AlarmCopy.dayTimeInSentence(next, now: now, calendar: calendar, style: style)
        return AlarmPausedState(body: s + " will not ring until you resume.")
    }
}

/// After `.currentWakeAlarm`: the wake alarm is off, everything else kept.
public struct AlarmWakeStoppedState: Equatable, Sendable {
    public var eyebrow = "Emergency · wake alarm stopped"
    public var headline = "This wake alarm is off."
    public var body: String
    public var recordLine: String
}

public enum AlarmWakeStoppedResolver {
    public static func resolve(next: AlarmNext?, wasTest: Bool, now: Date, calendar: Calendar,
                               style: D2Format.ClockStyle) -> AlarmWakeStoppedState {
        let body: String
        if let next {
            let s = AlarmCopy.dayTimeInSentence(next.start, now: now, calendar: calendar, style: style)
            body = next.armed ? "\(s) stays armed. Other commitments keep running."
                : "Your future alarms are kept. \(s) isn't fully armed yet. Open Readiness to check it."
        } else {
            body = "Your future alarms are kept. Other commitments keep running."
        }
        return AlarmWakeStoppedState(body: body,
                                     recordLine: wasTest ? "Test alarms are never recorded." : "Recorded as an emergency for this alarm only.")
    }
}
