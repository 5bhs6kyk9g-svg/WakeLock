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

    public var id: String { key }
    public var end: Date { fireDates.last ?? start }
    public var count: Int { fireDates.count }

    public init(start: Date, end: Date, intervalSeconds: Int, scheduleIDs: [UUID]) {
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
        self.key = Occurrence.makeKey(start: start, intervalSeconds: intervalSeconds, count: dates.count)
    }

    public static func makeKey(start: Date, intervalSeconds: Int, count: Int) -> String {
        "\(Int(start.timeIntervalSince1970.rounded()))-\(intervalSeconds)s-x\(count)"
    }
}

public enum Planner {
    /// Upcoming occurrences, in order, for the next `days` days (today included).
    /// Occurrences still in progress at `now` are included (even one that started yesterday
    /// and crosses midnight); finished ones are not.
    /// Overlapping or identical sequences from different schedules are merged into one,
    /// so two alarms at the same time can never produce duplicate AlarmKit alarms.
    public static func occurrences(for schedules: [WakeSchedule],
                                   settings: SequenceSettings,
                                   now: Date,
                                   calendar: Calendar,
                                   days: Int = 8) -> [Occurrence] {
        let interval = max(settings.intervalSeconds, SequenceSettings.minimumInterval)
        let span = TimeInterval((settings.alarmCount - 1) * interval)
        let today = calendar.startOfDay(for: now)

        var windows: [(start: Date, end: Date, ids: [UUID])] = []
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
                windows.append((start, end, [s.id]))
            }
        }

        windows.sort { $0.start < $1.start }
        var merged: [(start: Date, end: Date, ids: [UUID])] = []
        for w in windows {
            if var last = merged.last, w.start <= last.end.addingTimeInterval(TimeInterval(interval)) {
                last.end = max(last.end, w.end)
                last.ids += w.ids.filter { !last.ids.contains($0) }
                merged[merged.count - 1] = last
            } else {
                merged.append(w)
            }
        }
        return merged.map { Occurrence(start: $0.start, end: $0.end, intervalSeconds: interval, scheduleIDs: $0.ids) }
    }

    /// hour:minute on `day` in the calendar's time zone. A time skipped by a daylight-saving
    /// jump (e.g. 02:30 on spring-forward night) resolves to the next valid time; a repeated
    /// time (fall-back night) resolves to its first occurrence.
    public static func startDate(hour: Int, minute: Int, on day: Date, calendar: Calendar) -> Date? {
        calendar.date(bySettingHour: hour, minute: minute, second: 0, of: day,
                      matchingPolicy: .nextTime, repeatedTimePolicy: .first, direction: .forward)
    }
}
