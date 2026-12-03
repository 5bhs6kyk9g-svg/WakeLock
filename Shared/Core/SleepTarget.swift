// Target sleep duration and recommended bedtime (v1.2 sleep). Pure logic, no Apple frameworks,
// unit-tested in SleepTargetTests. The UI for it is pending the owner's Figma approval; this file
// only provides the rules the engine and the future screens use.
//
// Rules:
//  - Target sleep: default 8 h, 6–10 h in 15-minute steps. 7–9 h is the "healthy" band (a flag
//    for the UI; values outside it are allowed).
//  - Recommended bedtime = wake − target, as a clock time, wrapping midnight
//    (4:45 − 8 h = 20:45; 6:30 − 7 h 45 = 22:45; 0:30 − 8 h = 16:30 the day before).
//  - Each wake schedule's bedtime is either RECOMMENDED (follows wake − target, so it moves
//    whenever the wake time or the target changes) or MANUAL (a fixed clock time the user set,
//    e.g. by dragging the bedtime handle). nil mode = saved before this feature = manual, EXCEPT
//    a legacy bedtime exactly wake − 8 h (the old editor's untouched default), which the owner
//    decided (3 Dec 2026) is treated as recommended (`isLegacyDefault`).
//  - Recommended bedtimes are CLOCK times, exactly like manual ones: on a daylight-saving night
//    the bedtime stays at wake − target on the clock and the real night is 1 h longer or shorter
//    (matches Apple's Sleep Schedule and the existing manual-bedtime behaviour).
//  - Tonight's bedtime comes from the EARLIEST enabled wake-up (kind .wake) of the next morning.
//    Work Lock sessions (kind .work) are ignored, even when they start earlier: they are a work
//    start, not a wake-up. See `SleepPlan.nextNight`.
import Foundation

/// How a wake schedule's bedtime is set.
public enum BedtimeMode: String, Codable, Hashable, Sendable, CaseIterable {
    /// wake − target sleep, recalculated whenever either changes.
    case recommended
    /// A fixed clock time chosen by the user (manual override).
    case manual
}

/// The person's target sleep duration (persisted by the app as `sleepTarget.v1`).
public struct SleepTarget: Codable, Hashable, Sendable {
    public static let defaultMinutes = 8 * 60
    public static let minimumMinutes = 6 * 60
    public static let maximumMinutes = 10 * 60
    public static let stepMinutes = 15
    /// 7–9 h: the band the UI can mark as healthy.
    public static let healthyMinutes = (7 * 60)...(9 * 60)
    /// 6:00, 6:15 … 10:00.
    public static let options: [Int] = Array(stride(from: minimumMinutes, through: maximumMinutes, by: stepMinutes))

    /// Always a valid option (see `snapped`).
    public var minutes: Int

    public init(minutes: Int = SleepTarget.defaultMinutes) {
        self.minutes = Self.snapped(minutes)
    }

    private enum CodingKeys: String, CodingKey { case minutes }

    /// Tolerant: a missing or out-of-range stored value becomes the nearest valid one.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(minutes: (try? c.decodeIfPresent(Int.self, forKey: .minutes)) ?? Self.defaultMinutes)
    }

    public var isHealthy: Bool { Self.isHealthy(minutes) }

    public static func isHealthy(_ minutes: Int) -> Bool { healthyMinutes.contains(minutes) }

    /// In range and on a 15-minute step.
    public static func isValid(_ minutes: Int) -> Bool {
        (minimumMinutes...maximumMinutes).contains(minutes) && minutes % stepMinutes == 0
    }

    /// Nearest valid option: rounded to 15 minutes (halves round up), then clamped to 6–10 h.
    public static func snapped(_ minutes: Int) -> Int {
        let rounded = Int((Double(minutes) / Double(stepMinutes)).rounded()) * stepMinutes
        return min(max(rounded, minimumMinutes), maximumMinutes)
    }

    public enum Validity: Equatable, Sendable {
        case valid
        case tooShort       // under 6 h
        case tooLong        // over 10 h
    }

    /// Range check only (a dragged bedtime need not be on a 15-minute step).
    public static func validity(_ minutes: Int) -> Validity {
        if minutes < minimumMinutes { return .tooShort }
        if minutes > maximumMinutes { return .tooLong }
        return .valid
    }
}

// MARK: - Bedtime rules

extension SleepPlan {
    /// wake − target, wrapping midnight. 4:45 − 8 h = 20:45; 0:30 − 8 h = 16:30.
    public static func recommendedBedtime(wake: ClockTime, targetMinutes: Int) -> ClockTime {
        ClockTime(minutes: wake.minutes - targetMinutes)
    }

    /// The target implied by a bedtime (e.g. one dragged on the dial): wake − bedtime, mod 24 h
    /// (0 counts as 24 h, as in `durationMinutes`).
    public static func derivedTargetMinutes(bedtime: ClockTime, wake: ClockTime) -> Int {
        durationMinutes(bedtime: bedtime, wake: wake)
    }

    /// Result of moving the bedtime handle to `bedtime` for a wake time.
    public struct BedtimeDrag: Equatable, Sendable {
        public var bedtime: ClockTime
        /// wake − bedtime (mod 24 h), in minutes.
        public var derivedMinutes: Int
        public var validity: SleepTarget.Validity
        public var isHealthy: Bool
        /// The nearest valid target (for "set as my target" in the UI).
        public var snappedTargetMinutes: Int
        public var isValid: Bool { validity == .valid }
    }

    public static func drag(bedtime: ClockTime, wake: ClockTime) -> BedtimeDrag {
        let m = derivedTargetMinutes(bedtime: bedtime, wake: wake)
        return BedtimeDrag(bedtime: bedtime, derivedMinutes: m, validity: SleepTarget.validity(m),
                           isHealthy: SleepTarget.isHealthy(m), snappedTargetMinutes: SleepTarget.snapped(m))
    }

    /// The bedtime → Date on the night before the wake-up on `wakeDay` (the same day when the
    /// bedtime is after midnight). Shared by `bedtimes` and `nextNight`.
    static func bedtimeDate(_ bed: ClockTime, wake: ClockTime, wakeDay: Date, calendar: Calendar) -> Date? {
        let bedDay = bed.minutes > wake.minutes || bed == wake
            ? (calendar.date(byAdding: .day, value: -1, to: wakeDay) ?? wakeDay) : wakeDay
        return Planner.startDate(hour: bed.hour, minute: bed.minute, on: bedDay, calendar: calendar)
    }

    /// Wind-down reminder time: bedtime − offset (absolute minutes before the bedtime instant).
    public static func windDownTime(bedtime: Date, offsetMinutes: Int) -> Date {
        bedtime.addingTimeInterval(-TimeInterval(offsetMinutes * 60))
    }

    // MARK: Engine helpers (keep stored values coherent)

    /// Writes the current recommended value into `bedtime` for every recommended-mode schedule
    /// (so screens that read `bedtime`, e.g. the current editor, show what will apply).
    public static func syncingRecommended(_ schedules: [WakeSchedule], targetMinutes: Int) -> [WakeSchedule] {
        schedules.map { s in
            guard s.kind == .wake, s.bedtime != nil, s.bedtimeMode == .recommended else { return s }
            var t = s
            t.bedtime = recommendedBedtime(wake: s.time, targetMinutes: targetMinutes)
            return t
        }
    }

    /// Decides the bedtime mode of an edited schedule before it is saved.
    ///
    /// - An explicit `.manual` stays manual, and so does a bedtime saved before modes existed
    ///   (previous schedule had a bedtime and no mode) unless it is exactly the old editor's
    ///   default, previous wake − 8 h (owner decision: treated as recommended).
    /// - Otherwise, a bedtime the user did not change stays (or becomes) recommended and is
    ///   recalculated for the new wake time. "Not changed" means it equals wake − target for the
    ///   new wake time, the previous recommended value, or the editor's opening default
    ///   (previous wake − 8 h) when the bedtime was just switched on.
    /// - Any other bedtime is a manual override.
    ///
    /// Work sessions and schedules without a bedtime are returned unchanged.
    public static func normalizedEdit(_ edited: WakeSchedule, previous: WakeSchedule?, targetMinutes: Int) -> WakeSchedule {
        guard edited.kind == .wake, let bed = edited.bedtime, edited.bedtimeMode != .manual else { return edited }
        if edited.bedtimeMode == nil, let p = previous, let pb = p.bedtime, !isLegacyDefault(bedtime: pb, wake: p.time) {
            var s = edited
            s.bedtimeMode = .manual
            return s
        }
        let recommended = recommendedBedtime(wake: edited.time, targetMinutes: targetMinutes)
        var untouched: Set<ClockTime> = [recommended]
        if let p = previous {
            if let pb = p.bedtime {
                if p.bedtimeMode == .recommended || (p.bedtimeMode == nil && isLegacyDefault(bedtime: pb, wake: p.time)) {
                    untouched.insert(pb)
                }
            } else {
                untouched.insert(ClockTime(minutes: p.time.minutes - editorDefaultMinutes))
            }
        }
        var s = edited
        if untouched.contains(bed) {
            s.bedtimeMode = .recommended
            s.bedtime = recommended
        } else {
            s.bedtimeMode = .manual
        }
        return s
    }

    /// The v1.2 editor's hard-coded opening bedtime (wake − 8 h) when a bedtime is switched on.
    static let editorDefaultMinutes = 8 * 60

    /// A bedtime saved before modes existed that is exactly wake − 8 h: the old editor's untouched
    /// default. Owner decision (3 Dec 2026): such bedtimes are treated as RECOMMENDED; any other
    /// legacy bedtime stays a manual override.
    public static func isLegacyDefault(bedtime: ClockTime, wake: ClockTime) -> Bool {
        bedtime == ClockTime(minutes: wake.minutes - editorDefaultMinutes)
    }

    /// One-time upgrade of schedules saved before bedtime modes existed:
    /// - a bedtime exactly wake − 8 h (the old editor's default) becomes RECOMMENDED and follows
    ///   wake − target from now on (owner decision, 3 Dec 2026);
    /// - any other bedtime is kept as a MANUAL override;
    /// - a wake-up without a bedtime gets a RECOMMENDED bedtime only when the sleep feature is
    ///   enabled (`sleepFeatureEnabled`, the app passes wind-down on), so nobody who never turned
    ///   wind-down on starts getting bedtime notifications;
    /// - everything else (work sessions, sleep off) is unchanged.
    /// Schedules that already have a mode are never changed.
    public static func migratedBedtimeModes(_ schedules: [WakeSchedule], sleepFeatureEnabled: Bool,
                                            targetMinutes: Int) -> [WakeSchedule] {
        schedules.map { s in
            guard s.bedtimeMode == nil else { return s }
            var t = s
            if let bed = s.bedtime {
                if s.kind == .wake && isLegacyDefault(bedtime: bed, wake: s.time) {
                    t.bedtimeMode = .recommended
                    t.bedtime = recommendedBedtime(wake: s.time, targetMinutes: targetMinutes)
                } else {
                    t.bedtimeMode = .manual
                }
            } else if s.kind == .wake && sleepFeatureEnabled {
                t.bedtimeMode = .recommended
                t.bedtime = recommendedBedtime(wake: s.time, targetMinutes: targetMinutes)
            }
            return t
        }
    }

    // MARK: Tonight

    /// The next night's plan: the EARLIEST enabled wake-up (kind .wake; Work Lock ignored) whose
    /// wake time is within the next 24 hours, and its bedtime. Different wake times on
    /// different weekdays and one-offs are handled by the normal schedule rules. nil when no
    /// wake-up is due in that time (e.g. no alarm tomorrow).
    ///
    /// The bedtime is the schedule's effective bedtime when it has a sleep schedule, otherwise
    /// the recommendation (`hasSleepSchedule == false`: only reminders/adherence of schedules
    /// with a bedtime are active). Between bedtime and wake the plan is still returned, with
    /// `phase == .bedtimePassed`.
    public static func nextNight(for schedules: [WakeSchedule], now: Date, calendar: Calendar,
                                 targetMinutes: Int) -> NightPlan? {
        let horizon = now.addingTimeInterval(86_400)
        var best: (WakeSchedule, Date, Date)?      // schedule, wake, wake day
        var day = calendar.startOfDay(for: now)
        for _ in 0..<3 {
            let weekday = Weekday(rawValue: calendar.component(.weekday, from: day))
            let stamp = DayStamp(day, calendar: calendar)
            for s in schedules where s.isEnabled && s.kind == .wake {
                let matches = s.isOneOff ? (s.oneOffDay == stamp) : (weekday.map { s.days.contains($0) } ?? false)
                guard matches, let wake = Planner.startDate(hour: s.hour, minute: s.minute, on: day, calendar: calendar),
                      wake > now, wake <= horizon else { continue }
                if best == nil || wake < best!.1 { best = (s, wake, day) }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        guard let found = best else { return nil }
        let (s, wake, wakeDay) = found
        let effective = s.effectiveBedtime(targetMinutes: targetMinutes)
        let clock = effective ?? recommendedBedtime(wake: s.time, targetMinutes: targetMinutes)
        guard let bed = bedtimeDate(clock, wake: s.time, wakeDay: wakeDay, calendar: calendar) else { return nil }
        return NightPlan(scheduleID: s.id, wake: wake, bedtime: bed, bedtimeClock: clock,
                         mode: s.effectiveBedtimeMode ?? .recommended, hasSleepSchedule: effective != nil,
                         targetMinutes: targetMinutes)
    }
}

/// Tonight's sleep plan (see `SleepPlan.nextNight`).
public struct NightPlan: Hashable, Sendable {
    public var scheduleID: UUID
    public var wake: Date
    public var bedtime: Date
    public var bedtimeClock: ClockTime
    public var mode: BedtimeMode
    /// False when the wake-up has no sleep schedule: `bedtime` is only the recommendation.
    public var hasSleepSchedule: Bool
    public var targetMinutes: Int

    /// Real minutes between bedtime and wake (differs from the target on a daylight-saving night).
    public var plannedSleepMinutes: Int { Int(wake.timeIntervalSince(bedtime) / 60) }

    public func windDownStart(offsetMinutes: Int) -> Date {
        SleepPlan.windDownTime(bedtime: bedtime, offsetMinutes: offsetMinutes)
    }

    public enum Phase: Equatable, Sendable {
        case beforeWindDown
        case windingDown        // from bedtime − offset until bedtime
        case bedtimePassed      // bedtime has passed; wake still ahead
    }

    public func phase(now: Date, windDownOffsetMinutes: Int = WindDownSettings.defaultBedtimeOffset) -> Phase {
        if now >= bedtime { return .bedtimePassed }
        if now >= windDownStart(offsetMinutes: windDownOffsetMinutes) { return .windingDown }
        return .beforeWindDown
    }
}

extension WakeSchedule {
    /// `.recommended` / `.manual` for a wake-up with a sleep schedule; nil otherwise.
    public var effectiveBedtimeMode: BedtimeMode? {
        guard kind == .wake, bedtime != nil else { return nil }
        return bedtimeMode ?? .manual
    }

    /// The bedtime that applies (reminders, check-in, adherence, blocking): wake − target in
    /// recommended mode, the stored clock time in manual mode, nil without a sleep schedule.
    public func effectiveBedtime(targetMinutes: Int) -> ClockTime? {
        guard let mode = effectiveBedtimeMode, let bed = bedtime else { return nil }
        switch mode {
        case .manual: return bed
        case .recommended: return SleepPlan.recommendedBedtime(wake: time, targetMinutes: targetMinutes)
        }
    }

    /// Manual override from a dragged bedtime. nil (not applied) when wake − bedtime is outside
    /// 6–10 h.
    public func withManualBedtime(_ bed: ClockTime) -> WakeSchedule? {
        guard kind == .wake, SleepPlan.drag(bedtime: bed, wake: time).isValid else { return nil }
        var s = self
        s.bedtime = bed
        s.bedtimeMode = .manual
        return s
    }

    /// Back to following wake − target ("Reset to recommended").
    public func withRecommendedBedtime(targetMinutes: Int) -> WakeSchedule {
        guard kind == .wake else { return self }
        var s = self
        s.bedtimeMode = .recommended
        s.bedtime = SleepPlan.recommendedBedtime(wake: time, targetMinutes: targetMinutes)
        return s
    }
}

extension WindDownSettings {
    /// Wind-down offsets for the v1.2 sleep-target screens (minutes before bedtime).
    public static let bedtimeOffsetOptions = [15, 30, 45, 60]
    public static let defaultBedtimeOffset = 30

    /// The first (largest) reminder offset in force, or the default.
    public var windDownOffset: Int { offsets.filter { $0 > 0 }.max() ?? Self.defaultBedtimeOffset }
}
