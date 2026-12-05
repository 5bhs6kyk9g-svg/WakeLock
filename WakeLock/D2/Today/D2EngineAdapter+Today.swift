// Today-specific engine reads for the Direction 2 Today tab (WakeLock/D2/Today/TodayView.swift).
// Read-only except `commitBedtime`, which calls the SAME existing engine APIs the v1.2 Home dial
// uses when the moon is dragged (HomeSleepViews.commitDrag: SleepPlan.drag validation, then
// setManualBedtime / setSleepTarget / useRecommendedBedtime). Nothing here arms, cancels or ends
// alarms directly; the engine's own upsert → reconcile path does that, unchanged.
import SwiftUI

@MainActor
extension D2EngineAdapter {
    /// Everything the Today screen needs, from the engine.
    static func todayScreenInputs(_ engine: AlarmEngine, now: Date, flags: TodayFeatureFlags) -> TodayScreenInputs {
        var today = todayInputs(engine, now: now)
        today.items = joinAttendance(today.items, engine: engine, now: now)
        return TodayScreenInputs(today: today, flags: flags,
                                 morningEndedAt: morningEndedAt(engine, now: now),
                                 wristConfirmedAt: wristConfirmedAt(engine),
                                 kept: keptToday(engine, now: now),
                                 canAdjustTonight: canAdjustTonight(engine, now: now))
    }

    /// Today's items with their recorded outcome (attendance), so the dial can show kept /
    /// missed. Unrecorded past items stay `.upcoming` ("Not recorded"), never "Kept".
    static func joinAttendance(_ items: [TodayItem], engine: AlarmEngine, now: Date) -> [TodayItem] {
        let byKey = Dictionary(engine.attendance.map { ($0.sessionKey, $0) }, uniquingKeysWith: { a, _ in a })
        return items.map { item in
            guard let r = byKey[item.id] else { return item }
            var out = item
            switch r.outcome {
            case .atDesk: out.status = .kept
            case .missed: out.status = .missed
            case .override: out.status = .skipped     // emergency exit: never framed as a failure
            case .skipped, .rest: out.status = .skipped   // planned: neutral
            case .unverified: break
            }
            return out
        }
    }

    /// When I'M UP ended this morning's wake-up (iPhone-dismissed, completed), today only.
    static func morningEndedAt(_ engine: AlarmEngine, now: Date) -> Date? {
        let cal = Calendar.autoupdatingCurrent
        return engine.attendance
            .filter { $0.category == .wake && $0.outcome == .atDesk && $0.method == .iphone }
            .compactMap(\.endedAt)
            .filter { cal.isDate($0, inSameDayAs: now) && $0 <= now }
            .max()
    }

    /// The date the person confirmed a test alarm reached their Watch, only while current.
    static func wristConfirmedAt(_ engine: AlarmEngine) -> Date? {
        if case .confirmed(let at, _) = engine.wristStatus { return at }
        return nil
    }

    /// "5 of 5 kept": today's recorded wake-ups and work sessions (bedtimes are left out: they
    /// belong to the night). Nil when nothing is recorded yet.
    static func keptToday(_ engine: AlarmEngine, now: Date) -> TodayKeptCount? {
        let cal = Calendar.autoupdatingCurrent
        let today = engine.attendance.filter {
            $0.category != .bedtime && $0.outcome != .unverified && !$0.outcome.isPlannedException && cal.isDate($0.scheduledStart, inSameDayAs: now)
        }
        guard !today.isEmpty else { return nil }
        return TodayKeptCount(kept: today.filter(\.isCompleted).count, total: today.count)
    }

    /// The moon / sun can be dragged during wind down, as on the v1.2 Home dial.
    static func canAdjustTonight(_ engine: AlarmEngine, now: Date) -> Bool {
        guard let plan = engine.tonight(now: now),
              engine.schedules.contains(where: { $0.id == plan.scheduleID }) else { return false }
        return plan.phase(now: now, windDownOffsetMinutes: engine.windDown.windDownOffset) == .windingDown
    }

    /// Tonight's bedtime after the moon was dragged to `minuteOfDay`. Same rules and engine calls
    /// as the v1.2 Home dial. Returns a banner message when the drag is rejected.
    @discardableResult
    static func commitBedtime(_ engine: AlarmEngine, minuteOfDay: Int, now: Date) -> String? {
        guard let plan = engine.tonight(now: now),
              let s = engine.schedules.first(where: { $0.id == plan.scheduleID }) else { return nil }
        let bed = ClockTime(minutes: minuteOfDay)
        let d = SleepPlan.drag(bedtime: bed, wake: s.time)
        guard d.isValid else {
            let msg = d.validity == .tooShort ? "Bedtime must leave at least 6 h of sleep." : "Bedtime can be at most 10 h before your alarm."
            engine.banner = msg
            return msg
        }
        if plan.hasSleepSchedule && plan.mode == .manual {
            engine.setManualBedtime(bed, for: s.id)
        } else {
            engine.setSleepTarget(minutes: d.snappedTargetMinutes)
            if !plan.hasSleepSchedule { engine.useRecommendedBedtime(for: s.id) }
        }
        return nil
    }

    /// The wake-up schedule with its time moved to `minuteOfDay` (the sun was dragged), for the
    /// EXISTING schedule editor to review and save. Nothing is saved here.
    static func proposedWake(_ engine: AlarmEngine, minuteOfDay: Int, now: Date) -> WakeSchedule? {
        guard let plan = engine.tonight(now: now),
              var s = engine.schedules.first(where: { $0.id == plan.scheduleID }) else { return nil }
        let t = ClockTime(minutes: minuteOfDay)
        s.hour = t.hour
        s.minute = t.minute
        return s
    }
}
