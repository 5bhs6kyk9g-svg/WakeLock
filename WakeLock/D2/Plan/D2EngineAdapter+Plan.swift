// Direction 2 · Plan ↔ the EXISTING engine. Reads `AlarmEngine` state into the pure Plan model
// (Shared/Core/D2/Plan*.swift) and applies a `PlanEditOutcome` through the existing public API
// only: `upsert`, `setEnabled`, `setManualBedtime`, `useRecommendedBedtime`. Nothing here plans,
// arms or cancels alarms itself; every write re-arms through the engine's own reconcile.
import SwiftUI

/// Plan-only switches. `oneDaySkips` uses the additive engine change (ARCHITECTURE §3.2, approved
/// 5 Dec 2026; `AlarmEngine.applyPlanException`); see Shared/Core/D2/PlanExceptions.swift and
/// WakeLock/D2/Plan/README.md. The value lives in `UIFlags.oneDaySkips` (OFF until device tests).
enum PlanFlags {
    /// Skip one day of a REPEATING alarm / rest days. The engine reads the exception log only
    /// while this is ON, so the UI and the engine switch together.
    static var oneDaySkips: Bool { UIFlags.oneDaySkips }
}

@MainActor
extension D2EngineAdapter {
    static var planGate: PlanFeatureGate {
        PlanFeatureGate(focusCommitments: UIFlags.focusCommitments, creatorWindows: UIFlags.creatorWindows,
                        oneDaySkips: PlanFlags.oneDaySkips)
    }

    /// Schedules with a sequence running or ringing now (`AlarmEngine.isLocked`).
    static func planLockedIDs(_ engine: AlarmEngine, now: Date) -> Set<UUID> {
        Set(engine.schedules.map(\.id).filter { engine.isLocked($0, now: now) })
    }

    static func planCommitments(_ engine: AlarmEngine, on day: DayStamp, now: Date) -> [PlanCommitment] {
        PlanBuilder.commitments(on: day, schedules: engine.schedules, sequenceMinutes: engine.settings.durationMinutes,
                                sleepTargetMinutes: engine.sleepTarget.minutes,
                                lockedIDs: planLockedIDs(engine, now: now), calendar: Calendar.autoupdatingCurrent)
    }

    static func planWeekRows(_ engine: AlarmEngine, now: Date, restDays: Set<DayStamp>) -> [PlanWeekRow] {
        let cal = Calendar.autoupdatingCurrent
        return PlanWeek.rows(week: PlanBuilder.week(containing: now, calendar: cal), today: DayStamp(now, calendar: cal),
                             schedules: engine.schedules, sequenceMinutes: engine.settings.durationMinutes,
                             sleepTargetMinutes: engine.sleepTarget.minutes, restDays: restDays,
                             calendar: cal, style: clockStyle)
    }

    static func planSchedule(_ engine: AlarmEngine, for c: PlanCommitment) -> WakeSchedule? {
        guard let id = c.scheduleID else { return nil }
        return engine.schedules.first { $0.id == id }
    }

    /// Applies an outcome through the existing engine API. Returns a message to show when the
    /// change was refused (nothing saved), else nil.
    @discardableResult
    static func planApply(_ outcome: PlanEditOutcome, engine: AlarmEngine) -> String? {
        switch outcome {
        case .unchanged:
            return nil
        case .save(let s):
            engine.upsert(s)
            return nil
        case .manualBedtime(let bed, let id):
            return engine.setManualBedtime(bed, for: id) ? nil : "Sleep must be 6 to 10 hours."
        case .refused(let r):
            return r.message
        }
    }
}

/// The skip / rest-day record (UserDefaults JSON). Only written while `PlanFlags.oneDaySkips` is ON
/// (through `AlarmEngine.applyPlanException`, which checks the 60-s lock first), and read by the
/// engine through `PlanSkipFilter.apply` only while it is ON. Missing / unreadable = empty log.
enum PlanExceptionStore {
    static let key = "d2.plan.exceptions.v1"

    static func load() -> PlanExceptionLog {
        guard let d = UserDefaults.standard.data(forKey: key),
              let log = try? JSONDecoder().decode(PlanExceptionLog.self, from: d) else { return PlanExceptionLog() }
        return log
    }

    static func save(_ log: PlanExceptionLog) {
        guard PlanFlags.oneDaySkips else { return }
        var pruned = log
        pruned.prune(before: DayStamp(Date(), calendar: .autoupdatingCurrent), calendar: .autoupdatingCurrent)
        UserDefaults.standard.set(try? JSONEncoder().encode(pruned), forKey: key)
    }
}

// MARK: - Small shared helpers for the Plan views

@MainActor
enum PlanTime {
    /// A Date today at `minute` (for DatePicker bindings).
    static func date(minute: Int) -> Date {
        let cal = Calendar.autoupdatingCurrent
        return cal.date(bySettingHour: minute / 60 % 24, minute: minute % 60, second: 0, of: Date()) ?? Date()
    }

    static func minute(_ date: Date) -> Int {
        D2Format.minuteOfDay(date, calendar: .autoupdatingCurrent)
    }

    static func text(_ minute: Int, meridiem: Bool = true) -> String {
        D2Format.time(minuteOfDay: minute, style: D2EngineAdapter.clockStyle, meridiem: meridiem)
    }

    /// "9:00–1:00" for windows, "4:00 AM" for points.
    static func range(_ c: PlanCommitment) -> String {
        c.type.isAlarmBacked ? text(c.startMinute) : "\(text(c.startMinute, meridiem: false))–\(text(c.endMinute, meridiem: false))"
    }

    static func icon(_ t: PlanCommitmentType) -> LIIcon {
        switch t {
        case .wake: return .sun
        case .deskLock: return .desk
        case .workLock: return .lock
        case .sleep: return .moon
        case .focus: return .focus
        case .creator: return .creator
        case .custom: return .calendar
        }
    }
}
