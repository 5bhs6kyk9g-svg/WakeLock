// Pure Foundation models shared by the app and the WakeLockCore unit tests (swift test).
// No AlarmKit / UIKit here, so everything in Shared/Core can be tested on a Mac.
import Foundation

/// Calendar weekday numbers (1 = Sunday … 7 = Saturday), matching `Calendar.component(.weekday, …)`.
public enum Weekday: Int, Codable, CaseIterable, Comparable, Sendable, Identifiable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public var id: Int { rawValue }
    public static func < (a: Weekday, b: Weekday) -> Bool { a.mondayFirstIndex < b.mondayFirstIndex }

    /// Monday-first ordering for display.
    public var mondayFirstIndex: Int { (rawValue + 5) % 7 }
    public static let mondayFirst: [Weekday] = allCases.sorted()
    public static let weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
    public static let weekend: Set<Weekday> = [.saturday, .sunday]
    public static let everyDay: Set<Weekday> = Set(allCases)

    public var shortName: String {
        ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"][rawValue - 1]
    }
    public var initial: String {
        ["S", "M", "T", "W", "T", "F", "S"][rawValue - 1]
    }

    /// "Every day", "Weekdays", "Weekends", "Once" or "Mon, Wed, Fri".
    public static func describe(_ days: Set<Weekday>) -> String {
        if days.isEmpty { return "Once" }
        if days == everyDay { return "Every day" }
        if days == weekdays { return "Weekdays" }
        if days == weekend { return "Weekends" }
        return days.sorted().map(\.shortName).joined(separator: ", ")
    }
}

/// A calendar day (no time, no time zone), used for one-off alarms.
public struct DayStamp: Codable, Hashable, Comparable, Sendable {
    public var year: Int
    public var month: Int
    public var day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year; self.month = month; self.day = day
    }

    public init(_ date: Date, calendar: Calendar) {
        let c = calendar.dateComponents([.year, .month, .day], from: date)
        self.init(year: c.year ?? 1970, month: c.month ?? 1, day: c.day ?? 1)
    }

    public static func < (a: DayStamp, b: DayStamp) -> Bool {
        (a.year, a.month, a.day) < (b.year, b.month, b.day)
    }
}

/// One user-facing alarm: a wake time that repeats on some weekdays, or happens once.
public struct WakeSchedule: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var hour: Int
    public var minute: Int
    /// Empty = one-off on `oneOffDay`.
    public var days: Set<Weekday>
    public var oneOffDay: DayStamp?
    public var isEnabled: Bool
    public var label: String
    /// How the sequence ends: I'M UP in the app, or proof at the paired Mac (Desk Lock).
    public var endMode: EndMode

    public enum EndMode: String, Codable, Hashable, Sendable, CaseIterable {
        case wake       // I'M UP in the app
        case desk       // Desk Lock: code / QR from the paired Mac, or verified Mac presence
    }

    public init(id: UUID = UUID(), hour: Int, minute: Int, days: Set<Weekday>,
                oneOffDay: DayStamp? = nil, isEnabled: Bool = true, label: String = "", endMode: EndMode = .wake) {
        self.id = id; self.hour = hour; self.minute = minute; self.days = days
        self.oneOffDay = oneOffDay; self.isEnabled = isEnabled; self.label = label; self.endMode = endMode
    }

    private enum CodingKeys: String, CodingKey { case id, hour, minute, days, oneOffDay, isEnabled, label, endMode }

    /// Schedules saved before Desk Lock existed decode as `.wake`.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        hour = try c.decode(Int.self, forKey: .hour)
        minute = try c.decode(Int.self, forKey: .minute)
        days = try c.decode(Set<Weekday>.self, forKey: .days)
        oneOffDay = try c.decodeIfPresent(DayStamp.self, forKey: .oneOffDay)
        isEnabled = try c.decode(Bool.self, forKey: .isEnabled)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        endMode = try c.decodeIfPresent(EndMode.self, forKey: .endMode) ?? .wake
    }

    public var isDesk: Bool { endMode == .desk }

    public var isOneOff: Bool { days.isEmpty }
    public var repeatDescription: String { Weekday.describe(days) }

    /// For a one-off alarm: the next day on which hour:minute is still ahead of `now`.
    public static func nextOneOffDay(hour: Int, minute: Int, now: Date, calendar: Calendar) -> DayStamp {
        let today = calendar.startOfDay(for: now)
        if let t = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: today), t > now {
            return DayStamp(today, calendar: calendar)
        }
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: today) ?? today
        return DayStamp(tomorrow, calendar: calendar)
    }
}

/// How each wake-up sequence vibrates. Applies to every schedule.
public struct SequenceSettings: Codable, Hashable, Sendable {
    /// Seconds between alarms. 5 s makes alarms stack on the Watch like one continuous alarm.
    public var intervalSeconds: Int
    /// How long a sequence lasts.
    public var durationMinutes: Int
    /// How many upcoming mornings to keep armed at once (rolling horizon).
    public var armAhead: Int

    public init(intervalSeconds: Int = 5, durationMinutes: Int = 30, armAhead: Int = 3) {
        self.intervalSeconds = intervalSeconds
        self.durationMinutes = durationMinutes
        self.armAhead = armAhead
    }

    public static let intervalOptions = [5, 10, 15, 20, 30, 60]
    public static let durationOptions = [5, 10, 15, 20, 30, 45, 60]
    public static let armAheadOptions = [1, 2, 3, 5, 7]
    public static let minimumInterval = 5
    public static let maxAlarmsPerSequence = 720

    /// Alarms per sequence: one every `intervalSeconds` for `durationMinutes`.
    public var alarmCount: Int {
        let interval = max(intervalSeconds, Self.minimumInterval)
        return min(max(1, durationMinutes * 60 / interval), Self.maxAlarmsPerSequence)
    }

    /// Total alarms the horizon would need if every armed morning is a separate sequence.
    public var horizonBudget: Int { alarmCount * max(armAhead, 1) }
}
