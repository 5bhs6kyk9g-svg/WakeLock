// Reads the EXISTING engine state into the pure Direction 2 inputs (NavInputs, TodayInputs).
// Read-only: nothing here plans, arms, cancels or ends alarms. Arming status comes from
// `status(now:)` / `nextOccurrence` / `health` (RC U8), never from schedules alone.
import SwiftUI

@MainActor
enum D2EngineAdapter {
    static var clockStyle: D2Format.ClockStyle { ClockFormat.uses12Hour ? .twelveHour : .twentyFourHour }

    /// A sequence ringing or running now (also between 5 s pulses), and which kind.
    /// Desk Lock (Mac-dismissed) and Work Lock ("I'M HERE") are `.desk`; everything else `.wake`
    /// (quick tests included: the existing ringing Home handles them).
    static func ringing(_ engine: AlarmEngine, now: Date) -> NavInputs.Ringing? {
        guard engine.isMorningRunning(now: now) else { return nil }
        guard let occ = engine.activeOccurrence(now: now) else { return .wake }   // untracked alarms ringing
        return (occ.deskLock || occ.kind == .work) ? .desk : .wake
    }

    static func navInputs(_ engine: AlarmEngine, now: Date, inSettings: Bool) -> NavInputs {
        var sleep: NavInputs.SleepPhase = .none
        if let n = night(engine, now: now) {
            if now >= n.bedtime && now < n.wake { sleep = .lightsOut } else if now >= n.windDownStart && now < n.bedtime { sleep = .windDown }
        }
        // Focus / Creator commitments don't exist in the engine yet (UIFlags.focusCommitments).
        return NavInputs(ringing: ringing(engine, now: now), deskMinimised: false, focus: nil,
                         creatorWindowOpen: false, sleepPhase: sleep, inSettings: inSettings)
    }

    static func todayInputs(_ engine: AlarmEngine, now: Date) -> TodayInputs {
        let cal = Calendar.autoupdatingCurrent
        return TodayInputs(now: now, calendar: cal, clockStyle: clockStyle,
                           items: items(engine, now: now, calendar: cal),
                           alarm: alarm(engine, now: now), blocking: blocking(engine), mac: mac(engine),
                           night: night(engine, now: now), wristConfirmed: engine.wristStatus.isConfirmed,
                           ringing: ringing(engine, now: now))
    }

    // MARK: Pieces

    /// Pure mapping (AlarmReadinessMapper, tested in D2CoreTests): `.ringing` is ✓ only when the
    /// next morning is fully held; a failed AlarmKit read is "not verified"; a never-asked Alarms
    /// permission offers "Allow alarms" rather than iOS Settings.
    static func alarm(_ engine: AlarmEngine, now: Date) -> AlarmReadiness {
        let next = engine.nextOccurrence(now: now)
        let status: AlarmEngineStatus
        switch engine.status(now: now) {
        case .noAlarms: status = .noAlarms
        case .needsPermission: status = .needsPermission
        case .paused: status = .paused
        case .arming: status = .arming
        case .ringing: status = .ringing
        case .armed: status = .armed
        case .incomplete: status = .incomplete
        case .notArmed: status = .notArmed
        }
        return AlarmReadinessMapper.readiness(status: status, next: next?.start,
                                              nextComplete: next.map { engine.health($0, now: now).isComplete } ?? false,
                                              paused: engine.paused, permission: alarmPermission(engine),
                                              readFailed: engine.systemReadFailed)
    }

    static func blocking(_ engine: AlarmEngine) -> BlockingReadiness {
        let b = BlockingManager.shared
        guard b.isProvisioned, b.enabled else { return .notSetUp }
        guard b.isAuthorized else { return .needsApproval }
        return b.hasSelection ? .on : .off
    }

    static func mac(_ engine: AlarmEngine) -> MacReadiness {
        let usesDesk = engine.schedules.contains { $0.isEnabled && $0.isDesk }
        if !engine.pairings.isEmpty { return .paired }
        return usesDesk ? .notPaired : .notSetUp
    }

    static func night(_ engine: AlarmEngine, now: Date) -> NightWindow? {
        guard let plan = engine.tonight(now: now) else { return nil }
        return NightWindow(windDownStart: plan.windDownStart(offsetMinutes: engine.windDown.windDownOffset),
                           bedtime: plan.bedtime, wake: plan.wake)
    }

    /// Today's alarm commitments as timeline items (wake, Desk Lock, Work Lock). Adherence status
    /// isn't joined yet (Progress phase): past items read "Not recorded", never "Kept".
    static func items(_ engine: AlarmEngine, now: Date, calendar: Calendar) -> [TodayItem] {
        let today = engine.horizon.filter { calendar.isDate($0.start, inSameDayAs: now) || ($0.start > now && $0.start < now.addingTimeInterval(86_400)) }
        return today.map { occ in
            let isDesk = occ.deskLock
            let isWork = occ.profile.kind == .work && !isDesk
            let title = isDesk ? "Desk Lock" : (isWork ? "Work Lock" : (engine.schedule(for: occ)?.label.nilIfEmpty ?? "Wake"))
            return TodayItem(id: occ.key, title: title, kind: isDesk || isWork ? .desk : .wake,
                             start: occ.start, end: occ.end,
                             status: occ.end <= now ? .upcoming : (occ.start <= now ? .active : .upcoming))
        }
    }
}

private extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}
