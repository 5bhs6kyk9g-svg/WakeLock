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
    /// This is the commitment's dismissal device (`dismissal`): .wake = iPhone, .desk = Mac.
    public var endMode: EndMode
    /// Wake-up or Work Lock session. Only affects wording and adherence category.
    public var kind: CommitmentKind
    /// Silent (Watch haptics), Audible, or Escalation (silent, then audible).
    public var alarmMode: AlarmMode
    /// Escalation only: minutes of silent alarms before the audible ones begin.
    public var escalateAfterMinutes: Int
    /// Wake-ups only: the planned bedtime the night before (sleep schedule). nil = none.
    /// In `.recommended` mode this holds the last computed wake − target value (kept in sync by
    /// the engine); use `effectiveBedtime(targetMinutes:)` for the bedtime that applies.
    public var bedtime: ClockTime?
    /// How `bedtime` is set: follows wake − target sleep (`.recommended`) or the user's own time
    /// (`.manual`). nil (schedules saved before v1.2 sleep targets) behaves as `.manual`.
    /// See SleepTarget.swift.
    public var bedtimeMode: BedtimeMode?

    public enum EndMode: String, Codable, Hashable, Sendable, CaseIterable {
        case wake       // I'M UP in the app
        case desk       // Desk Lock: code / QR from the paired Mac, or verified Mac presence
    }

    public init(id: UUID = UUID(), hour: Int, minute: Int, days: Set<Weekday>,
                oneOffDay: DayStamp? = nil, isEnabled: Bool = true, label: String = "", endMode: EndMode = .wake,
                kind: CommitmentKind? = nil, alarmMode: AlarmMode = .silent, escalateAfterMinutes: Int = 5,
                bedtime: ClockTime? = nil, bedtimeMode: BedtimeMode? = nil) {
        self.bedtimeMode = bedtimeMode
        self.id = id; self.hour = hour; self.minute = minute; self.days = days
        self.oneOffDay = oneOffDay; self.isEnabled = isEnabled; self.label = label; self.endMode = endMode
        self.kind = kind ?? (endMode == .desk ? .work : .wake)
        self.alarmMode = alarmMode; self.escalateAfterMinutes = escalateAfterMinutes; self.bedtime = bedtime
    }

    private enum CodingKeys: String, CodingKey {
        case id, hour, minute, days, oneOffDay, isEnabled, label, endMode, kind, alarmMode, escalateAfterMinutes, bedtime, bedtimeMode
    }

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
        // v1.1 Desk Lock schedules were work sessions; everything older is a wake-up. Older
        // schedules are silent, exactly as before.
        kind = try c.decodeIfPresent(CommitmentKind.self, forKey: .kind) ?? (endMode == .desk ? .work : .wake)
        alarmMode = try c.decodeIfPresent(AlarmMode.self, forKey: .alarmMode) ?? .silent
        escalateAfterMinutes = try c.decodeIfPresent(Int.self, forKey: .escalateAfterMinutes) ?? 5
        bedtime = try c.decodeIfPresent(ClockTime.self, forKey: .bedtime)
        // Tolerant: an unknown future value decodes as nil (manual), never as a decoding failure.
        bedtimeMode = try? c.decodeIfPresent(BedtimeMode.self, forKey: .bedtimeMode)
    }

    public var isDesk: Bool { endMode == .desk }
    public var dismissal: Dismissal { endMode == .desk ? .mac : .iphone }

    /// Everything that changes how this commitment's alarms behave. Only commitments with the
    /// same profile are ever merged into one sequence; different ones stay independent.
    public var profile: SequenceProfile {
        SequenceProfile(kind: kind, deskLock: isDesk, mode: alarmMode,
                        escalateAfterMinutes: alarmMode == .escalate ? escalateAfterMinutes : 0)
    }

    /// The wake time as a clock time.
    public var time: ClockTime { ClockTime(hour: hour, minute: minute) }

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

/// Wake-up or Work Lock session.
public enum CommitmentKind: String, Codable, Hashable, Sendable, CaseIterable {
    case wake
    case work
}

/// Where a commitment's sequence can be completed.
public enum Dismissal: String, Codable, Hashable, Sendable, CaseIterable {
    case iphone     // I'M UP in WakeLock on the iPhone
    case mac        // Desk Lock: proof from the paired Mac
}

/// How a commitment's alarms sound.
public enum AlarmMode: String, Codable, Hashable, Sendable, CaseIterable {
    case silent     // silent sound: Watch / iPhone haptics only (the original WakeLock)
    case audible    // the bundled audible alert from the first alarm (explicit opt-in)
    case escalate   // silent first; audible after `escalateAfterMinutes` (explicit opt-in)

    public var isAudibleAtSomePoint: Bool { self != .silent }
    public static let escalationOptions = [2, 5, 10, 15]
}

/// A time of day (no date).
public struct ClockTime: Codable, Hashable, Sendable, Comparable {
    public var hour: Int
    public var minute: Int
    public init(hour: Int, minute: Int) {
        let m = ((hour * 60 + minute) % 1440 + 1440) % 1440
        self.hour = m / 60; self.minute = m % 60
    }
    public init(minutes: Int) { self.init(hour: 0, minute: minutes) }
    public var minutes: Int { hour * 60 + minute }
    public static func < (a: ClockTime, b: ClockTime) -> Bool { a.minutes < b.minutes }

    /// Minutes from `self` forward to `other` (wrapping midnight), 0...1439.
    public func minutes(until other: ClockTime) -> Int { ((other.minutes - minutes) % 1440 + 1440) % 1440 }

    /// Snaps to a step (e.g. 5 minutes).
    public func rounded(to step: Int) -> ClockTime {
        ClockTime(minutes: Int((Double(minutes) / Double(step)).rounded()) * step)
    }
}

/// The alarm behaviour of a sequence. Part of the occurrence key.
public struct SequenceProfile: Codable, Hashable, Sendable {
    public var kind: CommitmentKind
    public var deskLock: Bool
    public var mode: AlarmMode
    /// Escalation delay (0 unless mode == .escalate).
    public var escalateAfterMinutes: Int

    public init(kind: CommitmentKind = .wake, deskLock: Bool = false, mode: AlarmMode = .silent, escalateAfterMinutes: Int = 0) {
        self.kind = kind; self.deskLock = deskLock; self.mode = mode
        self.escalateAfterMinutes = mode == .escalate ? escalateAfterMinutes : 0
    }

    public static let wake = SequenceProfile()

    /// Key suffix. The original silent wake-up has none and v1.1 Desk Lock keeps "-desk", so
    /// existing armed sequences are not re-armed by the upgrade.
    public var keySuffix: String {
        // "-desk" stays the v1.1 Desk Lock (work) suffix; a Mac-dismissed WAKE-UP gets its own,
        // so the two can never share a ledger key.
        var s = deskLock ? (kind == .work ? "-desk" : "-wdesk") : (kind == .work ? "-work" : "")
        switch mode {
        case .silent: break
        case .audible: s += "-aud"
        case .escalate: s += "-esc\(escalateAfterMinutes)"
        }
        return s
    }

    /// 1-based index of the first audible alarm in a sequence of `count` alarms `interval` s
    /// apart, or nil if every alarm is silent.
    public func firstAudibleIndex(count: Int, intervalSeconds: Int) -> Int? {
        switch mode {
        case .silent: return nil
        case .audible: return 1
        case .escalate:
            let i = escalateAfterMinutes * 60 / max(intervalSeconds, 1) + 1
            return i <= count ? i : nil
        }
    }
}

/// AlarmKit capacity limits WakeLock plans against. These are the ONLY numbers to change after
/// the owner's on-device limit test (docs/V1_2_INTEGRATION.md, test L1/L2): AlarmKit documents
/// no fixed per-app maximum ("depending on device state, available resources") and reports
/// `maximumLimitReached` when one is hit, which the engine handles at run time (learned limit).
public enum AlarmLimits {
    /// Most alarms one sequence (one morning of one commitment) may use. A longer duration at a
    /// short spacing is spread out automatically (see `SequenceSettings.effectiveIntervalSeconds`).
    /// 720 = 60 min at 5 s. Device-verified so far: 360 in one sequence (TESTING T9b).
    public static let maxAlarmsPerSequence = 720
    /// Most alarms WakeLock keeps pending in AlarmKit at once, across all sequences, including
    /// the remaining alarms of a sequence that is running. 720 is the release candidate's
    /// promise ("never more than 720"); the prototype armed 1,080 (not verified, TESTING D3).
    public static let maxPendingAlarms = 720
}

/// How each wake-up sequence vibrates. Applies to every schedule.
/// How each wake-up sequence vibrates. Applies to every schedule.
public struct SequenceSettings: Codable, Hashable, Sendable {
    /// Seconds between alarms. 5 s makes alarms stack on the Watch like one continuous alarm.
    public var intervalSeconds: Int
    /// How long a sequence lasts.
    public var durationMinutes: Int
    /// How many upcoming mornings to keep armed at once (rolling horizon).
    public var armAhead: Int

    public init(intervalSeconds: Int = 5, durationMinutes: Int = 15, armAhead: Int = 2) {
        self.intervalSeconds = intervalSeconds
        self.durationMinutes = durationMinutes
        self.armAhead = armAhead
    }

    public static let intervalOptions = [5, 10, 15, 20, 30, 60]
    /// Durations offered. 15 min is the default; up to 90 min is possible because spacing widens
    /// automatically once a sequence would exceed `AlarmLimits.maxAlarmsPerSequence`.
    public static let durationOptions = [5, 10, 15, 20, 30, 45, 60, 90]
    /// Mornings ahead the person may ask for. What is actually armed is `effectiveArmAhead`
    /// (fewer when long sequences would exceed `AlarmLimits.maxPendingAlarms`).
    public static let armAheadOptions = [1, 2, 3]
    public static let minimumInterval = 5
    /// Kept for source compatibility; see `AlarmLimits`.
    public static var maxAlarmsPerSequence: Int { AlarmLimits.maxAlarmsPerSequence }
    public static var maxPendingAlarms: Int { AlarmLimits.maxPendingAlarms }

    /// The spacing actually used: the chosen one, widened to the smallest whole number of seconds
    /// that keeps one sequence within `perSequenceCap` (e.g. 90 min at 5 s → 8 s, 675 alarms).
    public func effectiveIntervalSeconds(perSequenceCap: Int = AlarmLimits.maxAlarmsPerSequence) -> Int {
        let chosen = max(intervalSeconds, Self.minimumInterval)
        let seconds = max(durationMinutes, 1) * 60
        let cap = max(perSequenceCap, 1)
        let needed = (seconds + cap - 1) / cap          // ceil(seconds / cap)
        return max(chosen, needed)
    }
    public var effectiveIntervalSeconds: Int { effectiveIntervalSeconds() }

    /// True when the chosen spacing was widened to stay within the per-sequence cap.
    public var isIntervalWidened: Bool { effectiveIntervalSeconds > max(intervalSeconds, Self.minimumInterval) }

    /// Alarms per sequence: one every `effectiveIntervalSeconds` for `durationMinutes`.
    public func alarmCount(perSequenceCap: Int) -> Int {
        let interval = effectiveIntervalSeconds(perSequenceCap: perSequenceCap)
        return min(max(1, max(durationMinutes, 1) * 60 / interval), max(perSequenceCap, 1))
    }
    public var alarmCount: Int { alarmCount(perSequenceCap: AlarmLimits.maxAlarmsPerSequence) }

    /// Mornings actually kept armed ahead: the chosen number, reduced so that that many
    /// sequences fit within `pendingCap` (never below 1: the next morning is always armed).
    public func effectiveArmAhead(pendingCap: Int = AlarmLimits.maxPendingAlarms,
                                  perSequenceCap: Int = AlarmLimits.maxAlarmsPerSequence) -> Int {
        let wanted = max(armAhead, 1)
        let fits = max(pendingCap, 1) / max(alarmCount(perSequenceCap: perSequenceCap), 1)
        return max(1, min(wanted, fits))
    }
    public var effectiveArmAhead: Int { effectiveArmAhead() }

    /// Total alarms the horizon needs if every armed morning is one separate sequence.
    public var horizonBudget: Int { min(alarmCount * effectiveArmAhead, Self.maxPendingAlarms) }

    /// Settings shipped by the prototype (5 s, 30 min, 3 mornings ahead). Untouched prototype
    /// settings migrate to the shipping defaults (5 s, 15 min, 2 mornings ahead).
    public static let legacyDefaults = SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 3)
}

/// The alarm budget for one reconcile (pure; unit-tested in AlarmBudgetTests).
///
/// Model:
///  1. Per sequence: at most `perSequenceCap` alarms; a long duration widens the spacing.
///  2. Total pending: at most `pendingCap` alarms in AlarmKit, INCLUDING the remaining alarms
///     of sequences already running (`reserved`).
///  3. Rolling horizon: the next sequence is armed in full first, then later ones in order
///     while they fit (the Reconciler fills chronologically). Mornings beyond the effective
///     arm-ahead horizon, or beyond the cap, are armed later by a reconcile (app open, I'M UP,
///     background refresh).
///  4. A limit learned from AlarmKit's `maximumLimitReached` lowers the cap at run time.
public struct AlarmBudget: Equatable, Sendable {
    /// Alarms the Reconciler may add for future sequences.
    public var budget: Int
    /// Remaining alarms of running sequences, counted against the cap.
    public var reserved: Int
    /// The total cap in force (min of the constant and any learned limit).
    public var cap: Int
    /// End of the arm-ahead horizon: sequences starting later are not counted.
    public var horizonEnd: Date

    public static func compute(desired: [Occurrence], settings: SequenceSettings, now: Date,
                               learnedCapacity: Int? = nil,
                               pendingCap: Int = AlarmLimits.maxPendingAlarms,
                               perSequenceCap: Int = AlarmLimits.maxAlarmsPerSequence,
                               lead: TimeInterval = 60) -> AlarmBudget {
        let cap = min(pendingCap, learnedCapacity ?? .max)
        let cutoff = now.addingTimeInterval(lead)
        let reserved = desired.filter { $0.start <= cutoff && $0.end >= now }
            .reduce(0) { $0 + $1.fireDates.filter { $0 > now }.count }
        let ahead = settings.effectiveArmAhead(pendingCap: pendingCap, perSequenceCap: perSequenceCap)
        let horizonEnd = now.addingTimeInterval(TimeInterval(ahead) * 86_400)
        let need = desired.filter { $0.start > cutoff && $0.start < horizonEnd }.reduce(0) { $0 + $1.count }
        let budget = max(0, min(need, cap - reserved))
        return AlarmBudget(budget: budget, reserved: reserved, cap: cap, horizonEnd: horizonEnd)
    }
}
