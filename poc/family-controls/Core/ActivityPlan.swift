// Pure-Swift naming, schedule-budget and authorization-transition rules shared by the PoC app
// and its extensions. No Apple framework imports (tested with `swift test`).
import Foundation

/// Activity and store names. Parents and exceptions get different prefixes so a monitor callback
/// knows what kind of boundary it is handling without reading anything else.
public enum ActivityNaming {
    public static let parentPrefix = "poc.c."
    public static let exceptionPrefix = "poc.x."
    public static let dummyPrefix = "poc.limit."

    public enum Kind: Equatable {
        case parent(id: String)
        case exception(id: String)
        case dummy(index: Int)
    }

    public static func parentActivity(_ id: String) -> String { parentPrefix + id }
    public static func exceptionActivity(_ id: String) -> String { exceptionPrefix + id }
    public static func dummyActivity(_ i: Int) -> String { dummyPrefix + String(i) }
    /// One named ManagedSettingsStore per commitment (parent). Exceptions never get a store.
    public static func storeName(parent id: String) -> String { parentPrefix + id }

    public static func parse(_ raw: String) -> Kind? {
        if raw.hasPrefix(parentPrefix), raw.count > parentPrefix.count {
            return .parent(id: String(raw.dropFirst(parentPrefix.count)))
        }
        if raw.hasPrefix(exceptionPrefix), raw.count > exceptionPrefix.count {
            return .exception(id: String(raw.dropFirst(exceptionPrefix.count)))
        }
        if raw.hasPrefix(dummyPrefix), let i = Int(raw.dropFirst(dummyPrefix.count)) {
            return .dummy(index: i)
        }
        return nil
    }
}

public enum ScheduleIssue: Equatable {
    case endsBeforeStart
    case shorterThanMinimum(minutes: Int)
    case overActivityBudget(count: Int, limit: Int)
}

public enum ScheduleRules {
    /// Reported (not documented) limits. Device tests DT-06 and DT-07 measure the real values.
    public static let minimumInterval: TimeInterval = 15 * 60
    public static let reportedActivityLimit = 20

    /// Pre-flight check before `DeviceActivityCenter.startMonitoring`. The real API also throws
    /// (`intervalTooShort`, `excessiveActivities`); the PoC logs both so the device test can
    /// compare our rule with iOS's.
    public static func issues(for interval: WindowInterval, alreadyMonitored: Int) -> [ScheduleIssue] {
        var r: [ScheduleIssue] = []
        if interval.end <= interval.start { r.append(.endsBeforeStart) }
        else if interval.duration < minimumInterval {
            r.append(.shorterThanMinimum(minutes: Int(interval.duration / 60)))
        }
        if alreadyMonitored + 1 > reportedActivityLimit {
            r.append(.overActivityBudget(count: alreadyMonitored + 1, limit: reportedActivityLimit))
        }
        return r
    }

    /// Wall-clock components for a one-off DeviceActivitySchedule. DeviceActivity reads these in
    /// the device's CURRENT time zone, so a one-off pinned with year/month/day/hour/minute moves in
    /// absolute time when the user changes time zone (device test DT-13 checks this).
    public static func oneOffComponents(_ date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
    }

    /// Wall-clock components for a daily-repeating schedule (hour/minute only).
    public static func dailyComponents(_ date: Date, calendar: Calendar) -> DateComponents {
        calendar.dateComponents([.hour, .minute], from: date)
    }
}

/// FamilyControls `AuthorizationStatus`, mirrored so the transition logic is testable.
public enum AuthState: String, Codable {
    case notDetermined, denied, approved
}

public enum AuthTransition: Equatable {
    case unchanged
    case granted
    /// Was approved, now is not: the user revoked access (Settings › Screen Time or Settings › Apps).
    case revoked
    case denied
}

public enum AuthorizationRules {
    /// `previous` is what we last persisted (nil on first launch).
    public static func transition(from previous: AuthState?, to current: AuthState) -> AuthTransition {
        guard let previous, previous != current else { return .unchanged }
        switch (previous, current) {
        case (.approved, _): return .revoked
        case (_, .approved): return .granted
        case (_, .denied): return .denied
        default: return .unchanged
        }
    }
}
