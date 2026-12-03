// Turns schedules into concrete, absolute alarm times ("occurrences").
//
// AlarmKit's recurring schedule (`Alarm.Schedule.Relative`) only has hour + minute, so a
// 5-second sequence must be made of `.fixed(Date)` alarms. The planner computes those dates in
// the current calendar/time zone, which is what makes daylight saving correct: each morning's
// start is resolved with that day's UTC offset. If the time zone changes later, the keys change
// and the reconciler replaces the affected occurrences.
import Foundation

/// One wake-up sequence on one morning.
public struct Occurrence: Hashable, Codable, Sendable, Identifiable {
    /// Stable identity: absolute start + shape. Changes if the time zone or settings change.
    public let key: String
    public let start: Date
    public let fireDates: [Date]
    public let scheduleIDs: [UUID]
    /// Desk Lock: ends only with proof at the paired Mac (or emergency override). An occurrence
    /// merged from a wake and a desk schedule is Desk Lock (the stricter rule wins).
    public let deskLock: Bool
    /// Alarm behaviour (kind, dismissal, sound mode). Sequences with different profiles are
    /// never merged: a wake-up and a Work Lock session stay independent even when they overlap.
    public let profile: SequenceProfile
    /// Index (1-based) of the first audible alarm, or nil if the whole sequence is silent.
    public let firstAudibleIndex: Int?

    public var id: String { key }
    public var end: Date { fireDates.last ?? start }
    public var count: Int { fireDates.count }

    public init(start: Date, end: Date, intervalSeconds: Int, scheduleIDs: [UUID], deskLock: Bool = false) {
        self.init(start: start, end: end, intervalSeconds: intervalSeconds, scheduleIDs: scheduleIDs,
                  profile: SequenceProfile(kind: deskLock ? .work : .wake, deskLock: deskLock))
    }

    public init(start: Date, end: Date, intervalSeconds: Int, scheduleIDs: [UUID], profile: SequenceProfile) {
        let deskLock = profile.deskLock
        let interval = TimeInterval(max(intervalSeconds, 1))
        var dates: [Date] = []
        var t = start
        while t <= end.addingTimeInterval(0.001) {
            dates.append(t)
            t = t.addingTimeInterval(interval)
        }
        self.start = start
        self.fireDates = dates
        self.scheduleIDs = scheduleIDs
        self.deskLock = deskLock
        self.profile = profile
        self.firstAudibleIndex = profile.firstAudibleIndex(count: dates.count, intervalSeconds: intervalSeconds)
        self.key = Occurrence.makeKey(start: start, intervalSeconds: intervalSeconds, count: dates.count, profile: profile)
    }

    /// Wake keys are unchanged from v1.0; Desk Lock keys get a "-desk" suffix and other profiles
    /// their own suffix, so changing a schedule's mode re-arms it with the right alarms.
    public static func makeKey(start: Date, intervalSeconds: Int, count: Int, deskLock: Bool = false) -> String {
        makeKey(start: start, intervalSeconds: intervalSeconds, count: count,
                profile: SequenceProfile(kind: deskLock ? .work : .wake, deskLock: deskLock))
    }

    public static func makeKey(start: Date, intervalSeconds: Int, count: Int, profile: SequenceProfile) -> String {
        "\(Int(start.timeIntervalSince1970.rounded()))-\(intervalSeconds)s-x\(count)" + profile.keySuffix
    }

    /// Whether alarm `index` (1-based) plays the audible sound.
    public func isAudible(index: Int) -> Bool { firstAudibleIndex.map { index >= $0 } ?? false }
}

public enum Planner {
    /// Upcoming occurrences, in order, for the next `days` days (today included).
    /// Occurrences still in progress at `now` are included (even one that started yesterday
    /// and crosses midnight); finished ones are not.
    /// Overlapping or identical sequences from schedules with the SAME profile are merged into
    /// one, so two identical alarms can never produce duplicate AlarmKit alarms. Different
    /// commitments (e.g. a wake-up and a Mac-verified work session) are never merged: each keeps
    /// its own sequence and is ended independently, even if they overlap.
    public static func occurrences(for schedules: [WakeSchedule],
                                   settings: SequenceSettings,
                                   now: Date,
                                   calendar: Calendar,
                                   days: Int = 8) -> [Occurrence] {
        // The effective spacing: widened automatically when a long duration would exceed the
        // per-sequence cap (AlarmLimits), so a 90-minute sequence never needs 1,080 alarms.
        let interval = settings.effectiveIntervalSeconds
        let span = TimeInterval((settings.alarmCount - 1) * interval)
        let today = calendar.startOfDay(for: now)

        var windows: [(start: Date, end: Date, ids: [UUID], profile: SequenceProfile)] = []
        // Offset -1 (yesterday) is included so a sequence that started before midnight and is
        // still running stays planned (and can be topped up). Finished ones are dropped by `end >= now`.
        for offset in -1..<max(days, 1) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let weekday = Weekday(rawValue: calendar.component(.weekday, from: day))
            let stamp = DayStamp(day, calendar: calendar)
            for s in schedules where s.isEnabled {
                let matches = s.isOneOff ? (s.oneOffDay == stamp) : (weekday.map { s.days.contains($0) } ?? false)
                guard matches, let start = startDate(hour: s.hour, minute: s.minute, on: day, calendar: calendar)
                else { continue }
                let end = start.addingTimeInterval(span)
                guard end >= now else { continue }
                windows.append((start, end, [s.id], s.profile))
            }
        }

        windows.sort { $0.start < $1.start }
        var merged: [(start: Date, end: Date, ids: [UUID], profile: SequenceProfile)] = []
        for w in windows {
            // Merge into the latest window of the same profile that this one overlaps or abuts.
            if let i = merged.lastIndex(where: { $0.profile == w.profile }),
               w.start <= merged[i].end.addingTimeInterval(TimeInterval(interval)) {
                merged[i].end = max(merged[i].end, w.end)
                merged[i].ids += w.ids.filter { !merged[i].ids.contains($0) }
            } else {
                merged.append(w)
            }
        }
        return merged.map { Occurrence(start: $0.start, end: $0.end, intervalSeconds: interval, scheduleIDs: $0.ids, profile: $0.profile) }
            .sorted { ($0.start, $0.key) < ($1.start, $1.key) }
    }

    /// hour:minute on `day` in the calendar's time zone. A time skipped by a daylight-saving
    /// jump (e.g. 02:30 on spring-forward night) resolves to the next valid time; a repeated
    /// time (fall-back night) resolves to its first occurrence.
    public static func startDate(hour: Int, minute: Int, on day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day,
                      matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }
}
