// Direction 2 sleep editor ("the dial is the editor for Sleep + Wake"), pure and Linux-testable.
// Figma: file UbA3K4rpzwdduaT1AcSQWE, page 06, D2 · 3a (54:6406), 3b dragging wake (54:6538),
// 3c weekend (54:6652), 3d SE (54:6778); shared D1 screens S01 52:2288, S01b 52:2482,
// S02 54:1167, S03 54:1361, S04 54:1555 (page 05).
//
// This file only DECIDES. Every write still goes through the existing engine APIs
// (`AlarmEngine.upsert`, `setSleepTarget`, `setManualBedtime`, `useRecommendedBedtime`,
// `setWindDown`), and the bedtime rules stay in Shared/Core/SleepTarget.swift (SleepPlan).
//
// Rules:
//  - Weekdays / Weekend: a bedtime belongs to the NEXT MORNING's wake-up. "Weekdays" edits the
//    earliest enabled repeating wake-up that rings on Mon–Fri; "Weekend" the one on Sat/Sun.
//    In the existing model they are separate wake alarms. When one alarm covers both (e.g. every
//    day), editing it changes the other mornings too, and the screen says so (`sharedDays`).
//  - Copy (GLOSSARY): Bedtime = the setting; Lights out = the state; the bedtime → wake span is
//    the "Sleep opportunity", never "sleep" unless Apple Health observed it.
//  - Bedtime handle: snaps to 5 min, clamped to 6–10 h before wake. On release it does exactly
//    what the v1.2 Home moon did: recommended mode → sets the TARGET (snapped to 15 min); own
//    bedtime → that wake-up's manual bedtime.
//  - Wake handle: snaps to 5 min and KEEPS the sleep opportunity (bedtime moves with it).
//    Release opens a review; only "Save" writes (through `upsert`). Refused while the alarm is
//    running or due within 60 s.
import Foundation

// MARK: - Weekdays / Weekend

public enum SleepNightGroup: String, CaseIterable, Sendable, Identifiable {
    case weekdays
    case weekend

    public var id: String { rawValue }

    /// Segmented-control title (Figma 3a: "Weekdays" / "Weekend").
    public var title: String { self == .weekdays ? "Weekdays" : "Weekend" }

    /// Wake DAYS in this group (the night before each one is the night that is planned).
    public var wakeDays: Set<Weekday> { self == .weekdays ? Weekday.weekdays : Weekday.weekend }

    /// The group whose morning is `weekday` (used to open the editor on "tonight").
    public static func group(forWakeDay weekday: Weekday) -> SleepNightGroup {
        Weekday.weekend.contains(weekday) ? .weekend : .weekdays
    }
}

/// Which alarm the editor edits for a group.
public struct SleepGroupSelection: Equatable, Sendable {
    /// The wake-up whose bedtime the dial shows (earliest of the group's mornings).
    public var schedule: WakeSchedule
    /// Wake days of `schedule` OUTSIDE the group: editing changes those mornings too.
    public var sharedDays: Set<Weekday>
    /// Other enabled repeating wake-ups in the group with a different time (their nights keep
    /// their own bedtime; the earliest alarm of each morning sets bedtime).
    public var others: [WakeSchedule]
}

public enum SleepGroups {
    /// Enabled, repeating wake-ups (kind .wake) ringing on at least one of the group's days.
    /// One-offs are not part of a weekly schedule; Work Lock sessions never set bedtime.
    public static func candidates(_ schedules: [WakeSchedule], group: SleepNightGroup) -> [WakeSchedule] {
        schedules.filter { $0.isEnabled && $0.kind == .wake && !$0.isOneOff && !$0.days.isDisjoint(with: group.wakeDays) }
            .sorted { ($0.time.minutes, $0.id.uuidString) < ($1.time.minutes, $1.id.uuidString) }
    }

    public static func selection(_ schedules: [WakeSchedule], group: SleepNightGroup) -> SleepGroupSelection? {
        let c = candidates(schedules, group: group)
        guard let first = c.first else { return nil }
        return SleepGroupSelection(schedule: first, sharedDays: first.days.subtracting(group.wakeDays),
                                   others: Array(c.dropFirst()))
    }

    /// The group to open on: the one with tonight's wake-up if any, else the first group with an
    /// alarm, else Weekdays.
    public static func initialGroup(_ schedules: [WakeSchedule], tonightWake: Date?, calendar: Calendar) -> SleepNightGroup {
        if let w = tonightWake, let day = Weekday(rawValue: calendar.component(.weekday, from: w)) {
            let g = SleepNightGroup.group(forWakeDay: day)
            if selection(schedules, group: g) != nil { return g }
        }
        return SleepNightGroup.allCases.first { selection(schedules, group: $0) != nil } ?? .weekdays
    }
}

// MARK: - Editor state (what the dial and tiles show)

public struct SleepEditorState: Equatable, Sendable {
    public var scheduleID: UUID
    public var wake: ClockTime
    public var bedtime: ClockTime
    /// nil when the wind-down reminder is off.
    public var windDownStart: ClockTime?
    public var windDownOffsetMinutes: Int
    public var mode: BedtimeMode
    /// False when the wake-up has no sleep schedule yet: `bedtime` is only the recommendation.
    public var hasSleepSchedule: Bool
    public var targetMinutes: Int
    public var recommendedBedtime: ClockTime

    /// Bedtime → wake on the clock (a daylight-saving night is an hour longer or shorter).
    public var opportunityMinutes: Int { SleepPlan.durationMinutes(bedtime: bedtime, wake: wake) }

    public init(schedule: WakeSchedule, targetMinutes: Int, windDown: WindDownSettings) {
        scheduleID = schedule.id
        wake = schedule.time
        let rec = SleepPlan.recommendedBedtime(wake: schedule.time, targetMinutes: targetMinutes)
        recommendedBedtime = rec
        let effective = schedule.effectiveBedtime(targetMinutes: targetMinutes)
        bedtime = effective ?? rec
        hasSleepSchedule = effective != nil
        mode = schedule.effectiveBedtimeMode ?? .recommended
        self.targetMinutes = targetMinutes
        windDownOffsetMinutes = windDown.windDownOffset
        let on = windDown.enabled && windDown.offsets.contains { $0 > 0 }
        windDownStart = on ? ClockTime(minutes: bedtime.minutes - windDown.windDownOffset) : nil
    }
}

// MARK: - Bedtime handle

public enum SleepBedtimeCommit: Equatable, Sendable {
    /// Recommended mode: the drag sets the target sleep (15-min steps) for every night.
    /// `enableSleepSchedule`: the wake-up had no bedtime yet → `useRecommendedBedtime` too.
    case setTarget(minutes: Int, enableSleepSchedule: Bool)
    /// Own bedtime: this wake-up's manual bedtime.
    case setManual(ClockTime)
    /// Nothing to do (released where it started).
    case none
}

public enum SleepBedtimeDrag {
    /// The finger's minute → bedtime, snapped to 5 min and clamped to 6–10 h before `wake`.
    public static func bedtime(atMinute minute: Double, wake: ClockTime,
                               step: Int = DayDialModel.snapStepMinutes) -> ClockTime {
        let snapped = ClockTime(minutes: DayDialModel.snap(minute: minute, step: step))
        let d = SleepPlan.durationMinutes(bedtime: snapped, wake: wake)
        if d < SleepTarget.minimumMinutes || d > SleepTarget.maximumMinutes {
            // Clamp to the nearer edge (around the circle).
            let earliest = ClockTime(minutes: wake.minutes - SleepTarget.maximumMinutes)
            let latest = ClockTime(minutes: wake.minutes - SleepTarget.minimumMinutes)
            let toEarliest = min(snapped.minutes(until: earliest), earliest.minutes(until: snapped))
            let toLatest = min(snapped.minutes(until: latest), latest.minutes(until: snapped))
            return toEarliest <= toLatest ? earliest : latest
        }
        return snapped
    }

    /// What releasing the bedtime handle at `bedtime` does (same rules as the v1.2 Home moon).
    public static func commit(_ state: SleepEditorState, bedtime: ClockTime) -> SleepBedtimeCommit {
        let d = SleepPlan.drag(bedtime: bedtime, wake: state.wake)
        guard d.isValid else { return .none }
        if state.hasSleepSchedule && state.mode == .manual {
            return bedtime == state.bedtime ? .none : .setManual(bedtime)
        }
        if state.hasSleepSchedule && d.snappedTargetMinutes == state.targetMinutes { return .none }
        return .setTarget(minutes: d.snappedTargetMinutes, enableSleepSchedule: !state.hasSleepSchedule)
    }

    /// Minutes per VoiceOver / button step: 5 for an own bedtime; 15 in recommended mode, where a
    /// release sets the 15-min target (a 5-min step would round back to where it was).
    public static func stepMinutes(_ state: SleepEditorState) -> Int {
        state.hasSleepSchedule && state.mode == .manual ? DayDialModel.snapStepMinutes : SleepTarget.stepMinutes
    }

    /// One VoiceOver / button step later (`later: true`) or earlier, kept inside 6–10 h.
    public static func stepped(_ state: SleepEditorState, from bedtime: ClockTime, later: Bool) -> ClockTime {
        let step = stepMinutes(state)
        let next = ClockTime(minutes: bedtime.minutes + (later ? step : -step))
        return SleepPlan.drag(bedtime: next, wake: state.wake).isValid ? next : bedtime
    }
}

// MARK: - Wake handle

/// A proposed wake-time change, shown for review before it is saved (Figma 3b / S02).
public struct SleepWakeChange: Equatable, Sendable {
    public var oldWake: ClockTime
    public var newWake: ClockTime
    public var oldBedtime: ClockTime
    public var newBedtime: ClockTime
    public var oldWindDown: ClockTime?
    public var newWindDown: ClockTime?
    /// Kept constant by the drag.
    public var opportunityMinutes: Int
    /// The schedule to save with `upsert` (nil when nothing changed).
    public var updated: WakeSchedule?
    /// Other alarms on the same mornings that now start before the new wake time.
    public var conflicts: [SleepWakeConflict]

    public var isChange: Bool { newWake != oldWake }
}

public struct SleepWakeConflict: Equatable, Sendable, Identifiable {
    public var id: UUID
    public var title: String
    public var time: ClockTime
}

public enum SleepWakeDrag {
    /// The finger's minute → wake time, snapped to 5 min.
    public static func wake(atMinute minute: Double, step: Int = DayDialModel.snapStepMinutes) -> ClockTime {
        ClockTime(minutes: DayDialModel.snap(minute: minute, step: step))
    }

    /// The change for moving `schedule`'s wake to `newWake`, keeping the sleep opportunity.
    /// Recommended (or no sleep schedule): bedtime follows wake − target through the engine's own
    /// `normalizedEdit`. Own bedtime: it moves by the same amount.
    public static func change(schedule: WakeSchedule, state: SleepEditorState, newWake: ClockTime,
                              others: [WakeSchedule]) -> SleepWakeChange {
        let delta = newWake.minutes - state.wake.minutes
        let newBed = ClockTime(minutes: state.bedtime.minutes + delta)
        var updated: WakeSchedule?
        if newWake != state.wake {
            var s = schedule
            s.hour = newWake.hour
            s.minute = newWake.minute
            if state.hasSleepSchedule {
                if state.mode == .manual {
                    s.bedtime = newBed
                    s.bedtimeMode = .manual
                } else {
                    s.bedtime = SleepPlan.recommendedBedtime(wake: newWake, targetMinutes: state.targetMinutes)
                    s.bedtimeMode = .recommended
                }
            }
            updated = s
        }
        let offset = state.windDownOffsetMinutes
        return SleepWakeChange(
            oldWake: state.wake, newWake: newWake, oldBedtime: state.bedtime, newBedtime: newBed,
            oldWindDown: state.windDownStart,
            newWindDown: state.windDownStart.map { _ in ClockTime(minutes: newBed.minutes - offset) },
            opportunityMinutes: state.opportunityMinutes, updated: updated,
            conflicts: conflicts(schedule: schedule, newWake: newWake, oldWake: state.wake, others: others))
    }

    /// Enabled alarms (Desk Lock, Work Lock, another wake-up) on any of the same mornings that
    /// start after the old wake time but before the new one. Nothing is moved automatically: the
    /// screen names them so the person can change them in Plan.
    public static func conflicts(schedule: WakeSchedule, newWake: ClockTime, oldWake: ClockTime,
                                 others: [WakeSchedule]) -> [SleepWakeConflict] {
        guard newWake > oldWake else { return [] }
        return others.filter { o in
            o.id != schedule.id && o.isEnabled && !o.isOneOff && !o.days.isDisjoint(with: schedule.days)
                && o.time >= oldWake && o.time < newWake
        }
        .sorted { $0.time < $1.time }
        .map { SleepWakeConflict(id: $0.id, title: SleepCopy.alarmTitle($0), time: $0.time) }
    }
}

/// Whether the wake time may be edited now (engine rule: a running alarm, or one due within
/// 60 s, is never edited from the dial).
public enum SleepEditGuard {
    public static let leadSeconds: TimeInterval = 60

    public static func canEditWake(isRunning: Bool, nextStart: Date?, now: Date) -> Bool {
        if isRunning { return false }
        if let n = nextStart, n > now.addingTimeInterval(-1), n.timeIntervalSince(now) <= leadSeconds { return false }
        return true
    }
}

// MARK: - Reminders (one wind-down choice + bedtime toggle)

public struct SleepReminderChoice: Equatable, Sendable {
    /// 15 / 30 / 45 / 60, or nil = no wind-down reminder.
    public var windDownOffset: Int?
    public var atBedtime: Bool

    public init(windDownOffset: Int?, atBedtime: Bool) {
        self.windDownOffset = windDownOffset.map { WindDownSettings.bedtimeOffsetOptions.contains($0) ? $0 : WindDownSettings.defaultBedtimeOffset }
        self.atBedtime = atBedtime
    }

    /// What is saved today (no "proposal" values: an off reminder reads Off).
    public init(_ s: WindDownSettings) {
        let on = s.enabled && s.offsets.contains { $0 > 0 }
        self.init(windDownOffset: on ? s.windDownOffset : nil, atBedtime: s.enabled && s.atBedtime)
    }

    /// Same mapping as the v1.2 Reminders sheet's Save.
    public func applied(to s: WindDownSettings) -> WindDownSettings {
        var out = s
        out.enabled = windDownOffset != nil || atBedtime
        out.offsets = windDownOffset.map { [$0] } ?? []
        out.atBedtime = atBedtime
        return out
    }

    /// Reminders need a bedtime: wake-ups without a sleep schedule get the recommended one.
    public var needsSleepSchedules: Bool { windDownOffset != nil || atBedtime }
}

// MARK: - Copy (GLOSSARY / GUIDANCE)

public enum SleepCopy {
    public static let opportunityEyebrow = "Sleep opportunity"

    /// "Sun–Thu nights", "Fri and Sat nights", "Every night" (each night is the evening before
    /// a wake day).
    public static func nights(wakeDays: Set<Weekday>) -> String {
        if wakeDays.count == 7 { return "Every night" }
        if wakeDays.isEmpty { return "The night before" }
        let nights = Set(wakeDays.compactMap { Weekday(rawValue: ($0.rawValue + 5) % 7 + 1) })
        return "\(range(nights)) nights"
    }

    /// Monday-first: "Mon–Fri", "Fri and Sat", "Mon, Wed, Fri". Sunday nights before Monday
    /// wake-ups read "Sun–Thu".
    public static func range(_ days: Set<Weekday>) -> String {
        if days.count == 7 { return "Every day" }
        // Rotate so a run that wraps past Sunday stays contiguous (Sun–Thu).
        for start in Weekday.mondayFirst {
            let order = (0..<7).map { Weekday.mondayFirst[(start.mondayFirstIndex + $0) % 7] }.filter { days.contains($0) }
            guard let f = order.first, f == start else { continue }
            let idx = order.map { ($0.mondayFirstIndex - start.mondayFirstIndex + 7) % 7 }
            if order.count >= 3, idx.last == order.count - 1 {
                return "\(order.first!.shortName)–\(order.last!.shortName)"
            }
        }
        let sorted = Weekday.mondayFirst.filter { days.contains($0) }
        if sorted.count == 2 { return "\(sorted[0].shortName) and \(sorted[1].shortName)" }
        return sorted.map(\.shortName).joined(separator: ", ")
    }

    /// "Desk Lock", "Work Lock", or the label / "Wake-up".
    public static func alarmTitle(_ s: WakeSchedule) -> String {
        if s.isDesk { return "Desk Lock" }
        if s.kind == .work { return "Work Lock" }
        return s.label.isEmpty ? "Wake-up" : s.label
    }

    /// The "WakeLock" row (Figma 3a: "Silent · 15 min"): alarm mode · sequence length.
    public static func alarmSummary(_ s: WakeSchedule, sequenceMinutes: Int) -> String {
        let mode: String
        switch s.alarmMode {
        case .silent: mode = "Silent"
        case .audible: mode = "Sound"
        case .escalate: mode = "Sound after \(s.escalateAfterMinutes) min"
        }
        return mode + D2Format.separator + D2Format.duration(minutes: sequenceMinutes)
    }

    /// Target band note (the old Sleep target sheet's copy, no "!").
    public static func targetNote(_ minutes: Int) -> String {
        if SleepTarget.isHealthy(minutes) { return "Inside the 7–9 h most adults need." }
        return minutes < SleepTarget.healthyMinutes.lowerBound
            ? "Below the 7–9 h most adults need. Allowed, your call."
            : "Above the usual 7–9 h. Allowed, your call."
    }

    /// "Recommended bedtime = wake − target · 4:00 AM − 8h 30m = 7:30 PM" (S01).
    public static func recommendedMaths(wake: ClockTime, targetMinutes: Int, style: D2Format.ClockStyle) -> String {
        let bed = SleepPlan.recommendedBedtime(wake: wake, targetMinutes: targetMinutes)
        return "Recommended bedtime = wake − target" + D2Format.separator
            + "\(D2Format.time(minuteOfDay: wake.minutes, style: style)) − \(D2Format.duration(minutes: targetMinutes))"
            + " = \(D2Format.time(minuteOfDay: bed.minutes, style: style))"
    }

    /// Centre of the dial while idle: eyebrow / value / detail.
    public static func centre(_ state: SleepEditorState, style: D2Format.ClockStyle) -> (eyebrow: String, value: String, detail: String) {
        (opportunityEyebrow, D2Format.duration(minutes: state.opportunityMinutes),
         "\(D2Format.time(minuteOfDay: state.bedtime.minutes, style: style)) → \(D2Format.time(minuteOfDay: state.wake.minutes, style: style))")
    }

    /// Centre while dragging the wake handle (Figma 3b: "WAKE · KEEPS 8H 30M", "4:30",
    /// "Bedtime 8:00 PM").
    public static func centreDraggingWake(_ change: SleepWakeChange, style: D2Format.ClockStyle) -> (eyebrow: String, value: String, detail: String) {
        ("Wake" + D2Format.separator + "keeps \(D2Format.duration(minutes: change.opportunityMinutes))",
         D2Format.time(minuteOfDay: change.newWake.minutes, style: style, meridiem: false),
         "Bedtime \(D2Format.time(minuteOfDay: change.newBedtime.minutes, style: style))")
    }

    /// Centre while dragging the bedtime handle.
    public static func centreDraggingBedtime(bedtime: ClockTime, wake: ClockTime, mode: BedtimeMode,
                                             style: D2Format.ClockStyle) -> (eyebrow: String, value: String, detail: String) {
        let d = SleepPlan.drag(bedtime: bedtime, wake: wake)
        let detail = mode == .manual
            ? "\(opportunityEyebrow) \(D2Format.duration(minutes: d.derivedMinutes))"
            : "Target \(D2Format.duration(minutes: d.snappedTargetMinutes))"
        return ("Bedtime", D2Format.time(minuteOfDay: bedtime.minutes, style: style, meridiem: false), detail)
    }

    /// "Blocking lifts until 4:00 AM. Tonight is recorded as an override." (emergency unlock).
    public static func unlockConsequence(wake: Date, calendar: Calendar, style: D2Format.ClockStyle) -> String {
        "Blocking lifts until \(D2Format.time(wake, calendar: calendar, style: style)). Tonight is recorded as an override."
    }
}
