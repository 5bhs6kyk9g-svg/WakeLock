// Adherence: what counts as a kept commitment, a successful day and a streak. Pure logic
// (no Apple frameworks), so it is unit-tested on a Mac and can be reused by any future
// platform-specific alarm engine (see ARCHITECTURE.md).
//
// Rules (also shown to the user in the app):
//  - A commitment is KEPT when its sequence was completed with its dismissal requirement
//    (I'M UP on iPhone, or proof at the Mac), or, for bedtime, when Apple Health sleep data
//    shows bed / asleep by bedtime + grace.
//  - MISSED: the sequence ran out without being completed, or Health shows bed after
//    bedtime + grace.
//  - OVERRIDDEN: ended with the emergency override (never counts as kept).
//  - UNVERIFIED: a bedtime with no Health data (Health off, not authorised, or no samples).
//    Neither kept nor missed, so it never breaks a streak.
//  - v1.2 Home (owner, 3 Dec 2026): there is NO "I'm in bed" check-in any more (the phone is
//    meant to stay outside the bedroom). Check-in records saved by earlier builds still decode
//    and still count as they were recorded; new bedtimes use Health only
//    (`BedtimeVerifier.outcome(bedtime:healthSleepStart:now:)`).
//  - Days with no commitments are UNSCHEDULED; days after today are FUTURE.
//  - A day is SUCCESSFUL when every commitment recorded on it was kept. Any miss makes it
//    missed; otherwise any override makes it overridden; otherwise any unverified bedtime makes
//    it unverified.
//  - Streak: consecutive successful days. Unscheduled and unverified days, and today while nothing
//    on it is resolved yet, neither extend nor break it. Today counts as soon as its recorded
//    commitments are all kept (and breaks it if one is missed or overridden).
//  - A bedtime belongs to the evening it starts (00:10 counts for the evening before).
//  - D2 planned exceptions (`UIFlags.oneDaySkips`): SKIPPED (one occurrence skipped before it
//    started) and REST (paused by a planned rest day) records are NEUTRAL. They are left out
//    before a day's status is worked out, so they are never kept, never missed and never counted
//    in the adherence ratio. A day whose only records are planned exceptions is a REST or
//    SKIPPED day: it neither extends nor breaks the streak (the streak continues across it).
//    Commitments that stay on during a rest day (Wake, Sleep) still count as usual.
import Foundation

// AdherenceCategory lives in DeskLock.swift (next to AttendanceRecord, which the Mac app also compiles).

public enum DayStatus: String, Codable, Hashable, Sendable {
    case success, missed, overridden, unverified
    /// Only planned rest-day records (D2). Neutral.
    case rest
    /// Only planned skips (D2). Neutral.
    case skipped
    case pending        // today, nothing resolved yet
    case unscheduled
    case future

    /// Counts towards the month's adherence percentage.
    public var isCounted: Bool { self == .success || self == .missed || self == .overridden }
}

public struct DaySummary: Hashable, Sendable, Identifiable {
    public var day: DayStamp
    public var overall: DayStatus
    public var byCategory: [AdherenceCategory: DayStatus]
    public var id: DayStamp { day }
    public func status(_ category: AdherenceCategory?) -> DayStatus {
        category.map { byCategory[$0] ?? .unscheduled } ?? overall
    }
}

public struct AdherenceStats: Hashable, Sendable {
    public var currentStreak: Int
    public var longestStreak: Int
    /// Successful / (successful + missed + overridden) days this month, 0...1. nil = no counted days.
    public var monthRate: Double?
    public var successDays: Int
    public var missedDays: Int
    public var overriddenDays: Int
    public var unverifiedDays: Int
    /// Mean seconds from scheduled start to completion this month (wake + work only).
    public var averageSecondsToComplete: Int?
}

public enum Adherence {
    /// Status of one day from the records on it. `category` nil = all commitments (overall).
    public static func status(of records: [AttendanceRecord], day: DayStamp, today: DayStamp) -> DayStatus {
        if day > today { return .future }
        if records.isEmpty { return day == today ? .pending : .unscheduled }
        let planned = records.filter { $0.outcome.isPlannedException }
        if !planned.isEmpty {
            let counted = records.filter { !$0.outcome.isPlannedException }
            if counted.isEmpty { return planned.contains { $0.outcome == .rest } ? .rest : .skipped }
            return status(of: counted, day: day, today: today)
        }
        if records.contains(where: { $0.outcome == .missed }) { return .missed }
        if records.contains(where: { $0.outcome == .override }) { return .overridden }
        if records.contains(where: { $0.outcome == .unverified }) { return .unverified }
        return .success
    }

    /// Calendar day a record belongs to: the day its commitment was scheduled.
    /// Bedtimes belong to the evening they start (a 00:10 bedtime counts for the evening before),
    /// so 23:50 and 00:10 bedtimes land on the same day.
    public static func day(of r: AttendanceRecord, calendar: Calendar) -> DayStamp {
        r.category == .bedtime ? DayStamp(r.scheduledStart.addingTimeInterval(-6 * 3600), calendar: calendar)
            : DayStamp(r.scheduledStart, calendar: calendar)
    }

    public static func summaries(_ records: [AttendanceRecord], days: [DayStamp], today: DayStamp,
                                 calendar: Calendar) -> [DaySummary] {
        let byDay = Dictionary(grouping: records, by: { day(of: $0, calendar: calendar) })
        return days.map { d in
            let rs = byDay[d] ?? []
            var cats: [AdherenceCategory: DayStatus] = [:]
            for c in AdherenceCategory.allCases {
                cats[c] = status(of: rs.filter { $0.category == c }, day: d, today: today)
            }
            return DaySummary(day: d, overall: status(of: rs, day: d, today: today), byCategory: cats)
        }
    }

    /// Every day of a month.
    public static func days(year: Int, month: Int, calendar: Calendar) -> [DayStamp] {
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1)),
              let range = calendar.range(of: .day, in: .month, for: first) else { return [] }
        return range.map { DayStamp(year: year, month: month, day: $0) }
    }

    /// (current, longest) streak of successful days for a category (nil = overall).
    public static func streaks(_ records: [AttendanceRecord], category: AdherenceCategory?, today: DayStamp,
                               calendar: Calendar) -> (current: Int, longest: Int) {
        let rs = category.map { c in records.filter { $0.category == c } } ?? records
        let byDay = Dictionary(grouping: rs, by: { day(of: $0, calendar: calendar) })
        guard let first = byDay.keys.min(), let todayDate = date(today, calendar), var d = date(first, calendar)
        else { return (0, 0) }
        var run = 0, longest = 0
        while d <= todayDate {
            let stamp = DayStamp(d, calendar: calendar)
            switch status(of: byDay[stamp] ?? [], day: stamp, today: today) {
            case .success: run += 1; longest = max(longest, run)
            case .missed, .overridden: run = 0
            case .unverified, .rest, .skipped, .pending, .unscheduled, .future: break
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: d) else { break }
            d = next
        }
        return (run, longest)
    }

    public static func stats(_ records: [AttendanceRecord], category: AdherenceCategory?, year: Int, month: Int,
                             today: DayStamp, calendar: Calendar) -> AdherenceStats {
        let rs = category.map { c in records.filter { $0.category == c } } ?? records
        let days = days(year: year, month: month, calendar: calendar)
        let sums = summaries(rs, days: days, today: today, calendar: calendar).map { $0.overall }
        let s = streaks(records, category: category, today: today, calendar: calendar)
        let success = sums.filter { $0 == .success }.count
        let missed = sums.filter { $0 == .missed }.count
        let over = sums.filter { $0 == .overridden }.count
        let counted = success + missed + over
        let monthSet = Set(days)
        let times = rs.filter { monthSet.contains(day(of: $0, calendar: calendar)) }.compactMap(\.secondsToComplete)
        return AdherenceStats(currentStreak: s.current, longestStreak: s.longest,
                              monthRate: counted > 0 ? Double(success) / Double(counted) : nil,
                              successDays: success, missedDays: missed, overriddenDays: over,
                              unverifiedDays: sums.filter { $0 == .unverified }.count,
                              averageSecondsToComplete: times.isEmpty ? nil : times.reduce(0, +) / times.count)
    }

    private static func date(_ s: DayStamp, _ calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: s.year, month: s.month, day: s.day))
    }
}

// MARK: - Bedtime

/// Bedtime verification. WakeLock never claims you were asleep: it records that Apple Health's
/// in-bed/asleep data shows you in bed by bedtime + grace. (Earlier builds also accepted a
/// self-reported check-in; that path is kept only so old data and tests stay valid.)
public enum BedtimeVerifier {
    public static let grace: TimeInterval = 15 * 60
    /// Check-ins earlier than this before bedtime don't count (can't check in at noon).
    public static let earliestCheckIn: TimeInterval = 60 * 60
    /// A bedtime is resolved (unverified if no data) this long after it.
    public static let resolveAfter: TimeInterval = 8 * 3600

    /// v1.2 Home: Apple Health only. Kept / missed from the first in-bed or asleep sample;
    /// otherwise UNVERIFIED once `resolveAfter` has passed (a later Health sample still upgrades
    /// it: see `AlarmEngine.recordBedtime`). nil = not resolved yet. Never "missed" for lack of data.
    public static func outcome(bedtime: Date, healthSleepStart: Date?, now: Date)
        -> (AttendanceRecord.Outcome, AttendanceRecord.Method?, Date?)? {
        outcome(bedtime: bedtime, checkIn: nil, healthSleepStart: healthSleepStart, now: now)
    }

    /// Pre-v1.2-Home rules (check-in accepted). nil = not resolved yet.
    public static func outcome(bedtime: Date, checkIn: Date?, healthSleepStart: Date?, now: Date)
        -> (AttendanceRecord.Outcome, AttendanceRecord.Method?, Date?)? {
        if let h = healthSleepStart {
            return h <= bedtime.addingTimeInterval(grace) ? (.atDesk, .health, h) : (.missed, .health, h)
        }
        if let c = checkIn, c >= bedtime.addingTimeInterval(-earliestCheckIn) {
            if c <= bedtime.addingTimeInterval(grace) { return (.atDesk, .checkIn, c) }
            return (.missed, .checkIn, c)
        }
        if now >= bedtime.addingTimeInterval(resolveAfter) { return (.unverified, nil, nil) }
        if now > bedtime.addingTimeInterval(grace) && healthSleepStart == nil && checkIn == nil {
            return nil      // still waiting: Health data can arrive in the morning
        }
        return nil
    }

    /// The first in-bed/asleep sample start in the window around a bedtime, from Health samples
    /// given as (start, end). Samples starting more than 3 h before bedtime (naps) are ignored.
    public static func sleepStart(around bedtime: Date, samples: [(start: Date, end: Date)]) -> Date? {
        samples.filter { $0.start >= bedtime.addingTimeInterval(-3 * 3600) && $0.start <= bedtime.addingTimeInterval(6 * 3600)
            && $0.end.timeIntervalSince($0.start) >= 10 * 60 }
            .map(\.start).min()
    }
}

// MARK: - Sleep schedule

public struct Bedtime: Hashable, Sendable, Identifiable {
    public var scheduleID: UUID
    public var bedtime: Date
    public var wake: Date
    public var isOneOff: Bool = false
    public var id: String { "\(scheduleID.uuidString)-\(Int(bedtime.timeIntervalSince1970))" }
    public var key: String { "bed-\(Int(bedtime.timeIntervalSince1970))" }
}

public enum SleepPlan {
    /// Planned sleep in minutes from bedtime to wake (wrapping midnight). 0 is treated as 24 h.
    public static func durationMinutes(bedtime: ClockTime, wake: ClockTime) -> Int {
        let m = bedtime.minutes(until: wake)
        return m == 0 ? 1440 : m
    }

    /// "8 hr", "7 hr 30 min".
    public static func describe(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if m == 0 { return "\(h) hr" }
        if h == 0 { return "\(m) min" }
        return "\(h) hr \(m) min"
    }

    /// "8 h", "7 h 45", "45 min" (the Signature screens' style).
    public static func compact(minutes: Int) -> String {
        let h = minutes / 60, m = minutes % 60
        if h == 0 { return "\(m) min" }
        if m == 0 { return "\(h) h" }
        return "\(h) h \(m < 10 ? "0" : "")\(m)"
    }

    /// Bedtimes of wake schedules with a sleep schedule, in [from, to). Each bedtime is the
    /// schedule's effective clock time (the user's manual bedtime, or wake − `targetMinutes` in
    /// recommended mode; see SleepTarget.swift), on the evening before the wake-up (or the same
    /// day when the bedtime is after midnight), so on a daylight-saving night it stays at that
    /// clock time and the real sleep window is an hour longer or shorter.
    public static func bedtimes(for schedules: [WakeSchedule], from: Date, to: Date, calendar: Calendar,
                                targetMinutes: Int = SleepTarget.defaultMinutes) -> [Bedtime] {
        var out: [Bedtime] = []
        let startDay = calendar.startOfDay(for: from.addingTimeInterval(-86_400))
        var day = startDay
        while day < to.addingTimeInterval(2 * 86_400) {
            let weekday = Weekday(rawValue: calendar.component(.weekday, from: day))
            let stamp = DayStamp(day, calendar: calendar)
            for s in schedules where s.isEnabled && s.kind == .wake {
                guard let bed = s.effectiveBedtime(targetMinutes: targetMinutes) else { continue }
                let matches = s.isOneOff ? (s.oneOffDay == stamp) : (weekday.map { s.days.contains($0) } ?? false)
                guard matches, let wake = Planner.startDate(hour: s.hour, minute: s.minute, on: day, calendar: calendar)
                else { continue }
                guard let b = bedtimeDate(bed, wake: s.time, wakeDay: day, calendar: calendar) else { continue }
                if b >= from && b < to { out.append(Bedtime(scheduleID: s.id, bedtime: b, wake: wake, isOneOff: s.isOneOff)) }
            }
            guard let next = calendar.date(byAdding: .day, value: 1, to: day) else { break }
            day = next
        }
        // Two wake schedules on one morning: keep the earliest bedtime.
        var seen = Set<DayStamp>()
        return out.sorted { $0.bedtime < $1.bedtime }.filter { b in
            seen.insert(DayStamp(b.wake, calendar: calendar)).inserted
        }
    }

    /// The bedtime → wake window containing `now`, if any (for distraction blocking).
    public static func activeWindow(for schedules: [WakeSchedule], now: Date, calendar: Calendar,
                                    targetMinutes: Int = SleepTarget.defaultMinutes) -> Bedtime? {
        bedtimes(for: schedules, from: now.addingTimeInterval(-86_400), to: now.addingTimeInterval(1), calendar: calendar,
                 targetMinutes: targetMinutes)
            .first { $0.bedtime <= now && now < $0.wake }
    }
}

// MARK: - Wind-down

public struct WindDownSettings: Codable, Hashable, Sendable {
    public var enabled: Bool
    /// Minutes before bedtime for each reminder, e.g. [30, 10].
    public var offsets: [Int]
    /// Also notify at bedtime itself.
    public var atBedtime: Bool

    public init(enabled: Bool = false, offsets: [Int] = [30, 10], atBedtime: Bool = true) {
        self.enabled = enabled; self.offsets = offsets; self.atBedtime = atBedtime
    }

    public static let offsetOptions = [5, 10, 15, 20, 30, 45, 60, 90]
}

public struct WindDownReminder: Hashable, Sendable, Identifiable {
    public var id: String
    public var date: Date
    public var title: String
    public var body: String
}

public enum WindDown {
    /// iOS keeps at most 64 pending local notifications per app; WakeLock uses one elsewhere.
    public static let maxPending = 48

    public static func reminders(for schedules: [WakeSchedule], settings: WindDownSettings, now: Date,
                                 calendar: Calendar, days: Int = 7,
                                 targetMinutes: Int = SleepTarget.defaultMinutes) -> [WindDownReminder] {
        guard settings.enabled else { return [] }
        // Follows each schedule's effective bedtime (recommended or manual), so a new wake time
        // or target moves the reminders on the next `scheduleWindDown` (every reconcile).
        let beds = SleepPlan.bedtimes(for: schedules, from: now, to: now.addingTimeInterval(TimeInterval(days) * 86_400),
                                      calendar: calendar, targetMinutes: targetMinutes)
        var out: [WindDownReminder] = []
        for b in beds {
            let wakeText = b.wake.formatted(date: .omitted, time: .shortened)
            let bedText = b.bedtime.formatted(date: .omitted, time: .shortened)
            let sleep = SleepPlan.compact(minutes: max(Int(b.wake.timeIntervalSince(b.bedtime) / 60), 0))
            for off in Set(settings.offsets).sorted(by: >) where off > 0 {
                let d = SleepPlan.windDownTime(bedtime: b.bedtime, offsetMinutes: off)
                guard d > now else { continue }
                // v1.2 Home: no check-in. The phone is meant to stay outside the bedroom; tapping
                // the notification opens WakeLock, which starts the bedtime countdown.
                let title = off >= 20 ? "Wind down" : "Bedtime in \(off) min"
                out.append(WindDownReminder(id: "winddown-\(Int(b.bedtime.timeIntervalSince1970))-\(off)", date: d,
                                            title: title, body: "Bed at \(bedText) gives you \(sleep) before your \(wakeText) alarm."))
            }
            if settings.atBedtime, b.bedtime > now {
                out.append(WindDownReminder(id: "winddown-\(Int(b.bedtime.timeIntervalSince1970))-0", date: b.bedtime,
                                            title: "Bedtime", body: "Phone outside the bedroom, then lights out. Wake at \(wakeText)."))
            }
        }
        return Array(out.sorted { $0.date < $1.date }.prefix(maxPending))
    }
}
