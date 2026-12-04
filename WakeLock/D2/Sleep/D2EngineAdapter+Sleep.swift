// Direction 2 sleep: the ONLY place the D2 sleep screens write. Every write is an existing,
// validated engine API (the same calls the v1.2 Sleep target / Reminders sheets and the Home
// moon made); the decisions come from Shared/Core/D2/SleepEditor.swift.
//   - target / recommended bedtime → AlarmEngine.setSleepTarget, useRecommendedBedtime
//   - own bedtime → AlarmEngine.setManualBedtime (rejects outside 6–10 h)
//   - wake time → AlarmEngine.upsert (normal reconcile; never while running or ≤ 60 s away)
//   - reminders → AlarmEngine.setWindDown (+ BedtimeActivityController.setEnabled)
// Nothing here arms, cancels or ends an alarm directly.
import SwiftUI

@MainActor
enum D2SleepActions {
    static var clockStyle: D2Format.ClockStyle { D2EngineAdapter.clockStyle }

    static func time(_ t: ClockTime) -> String { D2Format.time(minuteOfDay: t.minutes, style: clockStyle) }
    static func time(_ d: Date) -> String { D2Format.time(d, calendar: .autoupdatingCurrent, style: clockStyle) }

    // MARK: Reads

    static func state(_ engine: AlarmEngine, schedule: WakeSchedule) -> SleepEditorState {
        SleepEditorState(schedule: schedule, targetMinutes: engine.sleepTarget.minutes, windDown: engine.windDown)
    }

    /// The wake time may be dragged now (not running, not due within 60 s).
    static func canEditWake(_ engine: AlarmEngine, scheduleID: UUID, now: Date) -> Bool {
        let next = engine.horizon.filter { $0.scheduleIDs.contains(scheduleID) && $0.start > now.addingTimeInterval(-1) }
            .map(\.start).min()
        return SleepEditGuard.canEditWake(isRunning: engine.isLocked(scheduleID, now: now), nextStart: next, now: now)
    }

    /// Other enabled repeating alarms (any kind) on the same mornings: marks on the dial.
    static func markers(_ engine: AlarmEngine, for schedule: WakeSchedule) -> [WakeSchedule] {
        engine.schedules.filter { $0.id != schedule.id && $0.isEnabled && !$0.isOneOff && !$0.days.isDisjoint(with: schedule.days) }
            .sorted { $0.time < $1.time }
    }

    /// v1.2 rule: the global mode reads "own bedtime" as soon as one wake-up has a manual one.
    static func usesRecommended(_ engine: AlarmEngine) -> Bool {
        !engine.nightlyRows().compactMap { $0.schedule.effectiveBedtimeMode }.contains(.manual)
    }

    // MARK: Writes

    /// Bedtime handle released (same effect as the v1.2 Home moon).
    static func apply(_ commit: SleepBedtimeCommit, scheduleID: UUID, engine: AlarmEngine) {
        switch commit {
        case .setTarget(let minutes, let enable):
            engine.setSleepTarget(minutes: minutes)
            if enable { engine.useRecommendedBedtime(for: scheduleID) }
        case .setManual(let bed):
            if !engine.setManualBedtime(bed, for: scheduleID) {
                engine.banner = "Bedtime must leave 6 to 10 h before your alarm."
            }
        case .none:
            break
        }
    }

    /// Saves a reviewed wake-time change through `upsert`. Re-checks the 60 s / running guard.
    @discardableResult
    static func save(_ change: SleepWakeChange, engine: AlarmEngine, now: Date = Date()) -> Bool {
        guard let updated = change.updated else { return false }
        guard canEditWake(engine, scheduleID: updated.id, now: now) else {
            engine.banner = "This alarm is running or about to ring. Change its time after it ends."
            return false
        }
        engine.upsert(updated, askForNotifications: false)
        return true
    }

    /// Target stepper (6–10 h in 15-min steps).
    static func stepTarget(_ engine: AlarmEngine, up: Bool) {
        let m = engine.sleepTarget.minutes + (up ? SleepTarget.stepMinutes : -SleepTarget.stepMinutes)
        guard (SleepTarget.minimumMinutes...SleepTarget.maximumMinutes).contains(m) else { return }
        engine.setSleepTarget(minutes: m)
    }

    /// "Recommended" / "My own bedtime" for every wake-up (the v1.2 Sleep target sheet's Save).
    static func setUsesRecommended(_ recommended: Bool, engine: AlarmEngine) {
        let target = engine.sleepTarget.minutes
        for row in engine.nightlyRows() {
            let s = row.schedule
            if recommended {
                if s.effectiveBedtimeMode != .recommended { engine.useRecommendedBedtime(for: s.id) }
            } else if s.effectiveBedtimeMode == nil {
                engine.setManualBedtime(SleepPlan.recommendedBedtime(wake: s.time, targetMinutes: target), for: s.id)
            } else if s.effectiveBedtimeMode == .recommended, let bed = s.effectiveBedtime(targetMinutes: target) {
                engine.setManualBedtime(bed, for: s.id)
            }
        }
    }

    /// Wind-down choice + bedtime reminder (the v1.2 Reminders sheet's Save, minus the countdown).
    static func setReminders(_ choice: SleepReminderChoice, engine: AlarmEngine) {
        let wd = choice.applied(to: engine.windDown)
        if choice.needsSleepSchedules {
            for row in engine.nightlyRows() where row.schedule.effectiveBedtimeMode == nil {
                engine.useRecommendedBedtime(for: row.schedule.id)
            }
        }
        engine.setWindDown(wd)      // reschedules the notifications and re-syncs the countdown
    }

    /// Bedtime countdown Live Activity on / off (BedtimeActivityController logic unchanged).
    static func setCountdown(_ on: Bool, engine: AlarmEngine) {
        BedtimeActivityController.shared.setEnabled(on)
        Task { await engine.syncBedtimeCountdown() }
    }
}
