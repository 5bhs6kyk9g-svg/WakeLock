// Direction 2 · Alarm: reads the EXISTING engine state into the pure alarm inputs
// (Shared/Core/D2/AlarmSurfaces.swift, AlarmEmergency.swift, AlarmConfig.swift).
// Read-only: nothing here plans, arms, cancels or ends alarms. Engine APIs read:
//   isMorningRunning(now:), activePhoneOccurrence(now:), activeDesk, untrackedRinging,
//   settings, nextOccurrence(now:), health(_:now:), planned, ledger, systemAlarms, status(now:),
//   paused, lastReconcile, systemReadFailed, schedules, wristStatus, audibleSafeguards(),
//   audibleFallbackConsent; EmergencyScopeRules.current(in:alerting:now:) (pure, merged validation).
import SwiftUI

@MainActor
enum D2AlarmAdapter {
    static var style: D2Format.ClockStyle { D2EngineAdapter.clockStyle }
    static var calendar: Calendar { Calendar.autoupdatingCurrent }

    /// The next morning after `after` (or after now), with its verified arming state.
    static func next(_ engine: AlarmEngine, now: Date, after: Date? = nil) -> AlarmNext? {
        let cutoff = max(after ?? now, now)
        guard let occ = engine.planned.first(where: { $0.start > cutoff && !engine.ledger.isDismissed($0) }) else { return nil }
        // Paused: nothing is armed, whatever the ledger says. `health` already counts nothing as
        // present without the Alarms permission.
        let armed = !engine.paused && engine.health(occ, now: now).isComplete
        return AlarmNext(start: occ.start, armed: armed)
    }

    static func ringingInputs(_ engine: AlarmEngine, now: Date) -> AlarmRingingInputs {
        let phone = engine.activePhoneOccurrence(now: now)
        let desk = engine.activeDesk
        let activeEnd = (phone ?? desk)?.end
        return AlarmRingingInputs(now: now, calendar: calendar, clockStyle: style,
                                  phone: phone.map(AlarmSequence.init), desk: desk.map(AlarmSequence.init),
                                  untrackedRinging: engine.untrackedRinging,
                                  intervalSeconds: engine.settings.effectiveIntervalSeconds,
                                  durationMinutes: engine.settings.durationMinutes,
                                  next: next(engine, now: now, after: activeEnd),
                                  earlyWindow: AlarmEngine.earlyDismissWindow)
    }

    /// The same targets `emergencyStopCurrentWakeAlarm` would stop (EmergencyScopeRules, pure),
    /// plus untracked ringing alarms (that plan stops them too). Empty = the call would be a no-op.
    static func wakeAlarmStoppable(_ engine: AlarmEngine, now: Date) -> Bool {
        let alerting = Set(engine.systemAlarms.filter(\.isAlerting).map(\.id))
        return !EmergencyScopeRules.current(in: engine.ledger, alerting: alerting, now: now).isEmpty || engine.untrackedRinging
    }

    static func hubInputs(_ engine: AlarmEngine, now: Date) -> EmergencyHubInputs {
        let alerting = Set(engine.systemAlarms.filter(\.isAlerting).map(\.id))
        let current = EmergencyScopeRules.current(in: engine.ledger, alerting: alerting, now: now)
        let afterCurrent = current.map(\.end).max()
        return EmergencyHubInputs(now: now, calendar: calendar, clockStyle: style,
                                  wakeOnlyEnabled: UIFlags.wakeOnlyEmergency,
                                  wakeAlarmStoppable: !current.isEmpty || engine.untrackedRinging,
                                  ringingIsTest: !current.isEmpty && current.allSatisfy(\.isTest),
                                  anythingRinging: engine.isMorningRunning(now: now),
                                  deskSessionActive: engine.activeDesk != nil,
                                  bedtimeBlockingActive: BlockingManager.shared.isShieldingNow,
                                  next: next(engine, now: now, after: afterCurrent),
                                  alreadyPaused: engine.paused,
                                  alarmsPresent: !engine.systemAlarms.isEmpty || engine.untrackedRinging,
                                  alarmsUnverified: engine.systemReadFailed)
    }

    /// The pure arming phase for one commitment (or the next morning overall when `scheduleID` is nil).
    static func armingPhase(_ engine: AlarmEngine, scheduleID: UUID?, now: Date) -> (AlarmArmingPhase, Occurrence?) {
        let occ = nextOccurrence(engine, scheduleID: scheduleID, now: now)
        if let id = scheduleID, let s = engine.schedules.first(where: { $0.id == id }), !s.isEnabled { return (.off, nil) }
        switch engine.status(now: now) {
        case .noAlarms: return (.noAlarms, occ)
        case .needsPermission: return (.needsPermission, occ)
        case .paused: return (.paused, occ)
        case .arming(let p): return (.arming(done: p.done, total: p.total), occ)
        case .ringing: return (.ringing, occ)
        case .armed, .incomplete, .notArmed:
            guard let occ else { return (.noAlarms, nil) }
            let h = engine.health(occ, now: now)
            if h.isComplete { return (.armed, occ) }
            return (h.present > 0 ? .partial(present: h.present, expected: h.expected) : .notArmed, occ)
        }
    }

    static func nextOccurrence(_ engine: AlarmEngine, scheduleID: UUID?, now: Date) -> Occurrence? {
        guard let id = scheduleID else { return engine.nextOccurrence(now: now) }
        return engine.planned.first { $0.start > now && $0.scheduleIDs.contains(id) && !engine.ledger.isDismissed($0) }
    }

    static func armingStatus(_ engine: AlarmEngine, scheduleID: UUID?, now: Date) -> AlarmArmingStatus {
        let (phase, occ) = armingPhase(engine, scheduleID: scheduleID, now: now)
        return AlarmArmingResolver.resolve(phase: phase, next: occ?.start, checkedAt: engine.lastReconcile,
                                           readFailed: engine.systemReadFailed, now: now, calendar: calendar, style: style)
    }

    /// The safeguard decision for one commitment (merged `AudibleFallbackRules.decide`).
    static func safeguard(_ engine: AlarmEngine, scheduleID: UUID) -> AudibleFallbackDecision? {
        engine.audibleSafeguards().first { $0.schedule.id == scheduleID }?.decision
    }
}
