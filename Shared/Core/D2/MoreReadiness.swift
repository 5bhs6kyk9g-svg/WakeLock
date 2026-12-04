// Direction 2 · Permissions & readiness (D1 S3 54:7041). Every dependency with its state and one
// fix. Pure and Linux-testable; the adapter (WakeLock/D2/More/Settings/D2EngineAdapter+More.swift)
// fills the inputs from AlarmEngine, BlockingManager, HealthSleep and the bedtime countdown.
//
// Rules (GLOSSARY "Readiness row", GUIDANCE §1.4 and §5.16):
//  - States: OK / Needs action / Revoked, plus "Not in use" for something the person hasn't set
//    up (it never counts as a problem).
//  - "Revoked" only where we have evidence the feature was set up and the OS access is now gone.
//    Copy uses the passive "was removed" (the cause may be iOS or an update).
//  - Alarm "armed" comes from the engine's verified status, never from schedules alone.
//  - No Apple Watch row: delivery to the wrist is not verifiable.
//  - Mac presence is never polled in the background: "checked only at desk time".
import Foundation

public enum MorePermission: Equatable, Sendable {
    case allowed
    case denied
    case notAsked
}

public struct MoreReadinessInputs: Equatable, Sendable {
    public var alarmPermission: MorePermission
    public var alarm: AlarmReadiness
    public var notifications: MorePermission
    /// This build has the Family Controls capability (`BlockingManager.isProvisioned`).
    public var blockingProvisioned: Bool
    /// The person turned bedtime blocking on (`BlockingManager.enabled`).
    public var blockingEnabled: Bool
    public var blockingAuthorized: Bool
    public var blockingHasSelection: Bool
    public var healthAvailable: Bool
    public var healthEnabled: Bool
    public var healthError: Bool
    /// The bedtime countdown (Live Activity) is on in WakeLock.
    public var liveActivityOn: Bool
    /// Live Activities are allowed for WakeLock in iOS Settings.
    public var liveActivitiesAllowed: Bool
    public var macNames: [String]
    /// An enabled schedule ends at the Mac (Desk Lock).
    public var usesDesk: Bool
    public var calendar: Calendar
    public var clockStyle: D2Format.ClockStyle

    public init(alarmPermission: MorePermission, alarm: AlarmReadiness, notifications: MorePermission,
                blockingProvisioned: Bool, blockingEnabled: Bool, blockingAuthorized: Bool,
                blockingHasSelection: Bool, healthAvailable: Bool, healthEnabled: Bool, healthError: Bool = false,
                liveActivityOn: Bool, liveActivitiesAllowed: Bool, macNames: [String], usesDesk: Bool,
                calendar: Calendar, clockStyle: D2Format.ClockStyle) {
        self.alarmPermission = alarmPermission
        self.alarm = alarm
        self.notifications = notifications
        self.blockingProvisioned = blockingProvisioned
        self.blockingEnabled = blockingEnabled
        self.blockingAuthorized = blockingAuthorized
        self.blockingHasSelection = blockingHasSelection
        self.healthAvailable = healthAvailable
        self.healthEnabled = healthEnabled
        self.healthError = healthError
        self.liveActivityOn = liveActivityOn
        self.liveActivitiesAllowed = liveActivitiesAllowed
        self.macNames = macNames
        self.usesDesk = usesDesk
        self.calendar = calendar
        self.clockStyle = clockStyle
    }
}

public struct MoreReadinessItem: Equatable, Sendable, Identifiable {
    public enum ID: String, CaseIterable, Sendable {
        case alarms, notifications, screenTime, health, liveActivities, mac
    }

    public enum State: Equatable, Sendable {
        case ok
        case needsAction
        case revoked
        /// Not set up / not available in this build. Neutral, never counted as a problem.
        case notInUse

        public var label: String {
            switch self {
            case .ok: return "OK"
            case .needsAction: return "Needs action"
            case .revoked: return "Revoked"
            case .notInUse: return "Not in use"
            }
        }

        public var isProblem: Bool { self == .needsAction || self == .revoked }
    }

    /// The one fix a row offers. The view maps each to an existing engine call or screen.
    public enum Fix: Equatable, Sendable {
        case allowAlarms
        case allowNotifications
        case openSystemSettings
        case armNow
        case resumeArming
        case restoreScreenTime
        case openBlocking
        case openHealth
        case openReminders
        case pairMac
        case openDesk

        public var title: String {
            switch self {
            case .allowAlarms, .allowNotifications: return "Allow"
            case .openSystemSettings: return "Open Settings"
            case .armNow: return "Arm now"
            case .resumeArming: return "Resume arming"
            case .restoreScreenTime: return "Restore access"
            case .openBlocking: return "Set up"
            case .openHealth: return "Connect"
            case .openReminders: return "Turn on"
            case .pairMac: return "Pair Mac"
            case .openDesk: return "Manage"
            }
        }
    }

    public var id: ID
    public var title: String
    public var detail: String
    public var state: State
    public var fix: Fix?

    public init(id: ID, title: String, detail: String, state: State, fix: Fix?) {
        self.id = id
        self.title = title
        self.detail = detail
        self.state = state
        self.fix = fix
    }

    public var accessibilityLabel: String { "\(title), \(state.label). \(detail)" }
}

public enum MoreReadiness {
    public static func items(_ i: MoreReadinessInputs) -> [MoreReadinessItem] {
        [alarms(i), notifications(i), screenTime(i), health(i), liveActivities(i), mac(i)]
    }

    /// Settings › Readiness value: "2 need action" / "1 needs action" / "All set".
    public static func summary(_ items: [MoreReadinessItem]) -> (text: String, isProblem: Bool) {
        let n = items.filter(\.state.isProblem).count
        if n == 0 { return ("All set", false) }
        return (n == 1 ? "1 needs action" : "\(n) need action", true)
    }

    /// Eyebrow of the readiness page: "Ready for Wed · 4:00 AM" only when the next alarm is
    /// verified armed; otherwise the plain state.
    public static func eyebrow(_ i: MoreReadinessInputs) -> String {
        switch i.alarm {
        case .armed(let next):
            return "Ready for \(weekday(next, calendar: i.calendar)) · \(D2Format.time(next, calendar: i.calendar, style: i.clockStyle))"
        case .unverified(let next):
            return "Not verified · \(weekday(next, calendar: i.calendar)) \(D2Format.time(next, calendar: i.calendar, style: i.clockStyle))"
        case .arming: return "Arming"
        case .notArmed: return "Not ready: alarm not armed"
        case .paused: return "Arming paused"
        case .permissionDenied: return "Not ready: Alarms off"
        case .permissionNotAsked: return "Not ready: Alarms not allowed"
        case .noAlarms: return "No alarm set"
        }
    }

    // MARK: Rows

    static func alarms(_ i: MoreReadinessInputs) -> MoreReadinessItem {
        func item(_ d: String, _ s: MoreReadinessItem.State, _ f: MoreReadinessItem.Fix?) -> MoreReadinessItem {
            MoreReadinessItem(id: .alarms, title: "Alarms", detail: d, state: s, fix: f)
        }
        switch i.alarmPermission {
        case .notAsked:
            return item("Not allowed yet. Nothing can ring until you allow it.", .needsAction, .allowAlarms)
        case .denied:
            return item("Off for WakeLock in iOS Settings. Nothing can ring.", .needsAction, .openSystemSettings)
        case .allowed:
            break
        }
        let t = { (d: Date) in D2Format.time(d, calendar: i.calendar, style: i.clockStyle) }
        switch i.alarm {
        case .armed(let next):
            return item("Allowed · \(weekday(next, calendar: i.calendar)) \(t(next)) armed", .ok, nil)
        case .unverified(let next):
            // Reconcile re-reads AlarmKit and arms whatever is missing.
            return item("Allowed · \(weekday(next, calendar: i.calendar)) \(t(next)) not verified. Couldn't check iOS alarms.",
                        .needsAction, .armNow)
        case .arming:
            return item("Allowed · arming now", .ok, nil)
        case .notArmed(let next):
            return item("Allowed · " + (next.map { "\(t($0)) not armed" } ?? "next alarm not armed"), .needsAction, .armNow)
        case .paused:
            return item("Allowed · arming paused by Emergency", .needsAction, .resumeArming)
        case .permissionDenied:
            return item("Off for WakeLock in iOS Settings. Nothing can ring.", .needsAction, .openSystemSettings)
        case .permissionNotAsked:
            return item("Not allowed yet. Nothing can ring until you allow it.", .needsAction, .allowAlarms)
        case .noAlarms:
            return item("Allowed · no alarm set", .ok, nil)
        }
    }

    static func notifications(_ i: MoreReadinessInputs) -> MoreReadinessItem {
        switch i.notifications {
        case .allowed:
            return MoreReadinessItem(id: .notifications, title: "Notifications", detail: "Allowed", state: .ok, fix: nil)
        case .notAsked:
            return MoreReadinessItem(id: .notifications, title: "Notifications",
                                     detail: "Not allowed yet. Wind down and Desk reminders won't appear.",
                                     state: .needsAction, fix: .allowNotifications)
        case .denied:
            return MoreReadinessItem(id: .notifications, title: "Notifications",
                                     detail: "Notifications off. Wind down and Desk reminders won't appear.",
                                     state: .needsAction, fix: .openSystemSettings)
        }
    }

    static func screenTime(_ i: MoreReadinessInputs) -> MoreReadinessItem {
        func item(_ d: String, _ s: MoreReadinessItem.State, _ f: MoreReadinessItem.Fix?) -> MoreReadinessItem {
            MoreReadinessItem(id: .screenTime, title: "Screen Time", detail: d, state: s, fix: f)
        }
        guard i.blockingProvisioned else {
            return item("Waiting for Apple's approval. Blocking is off in this version.", .notInUse, nil)
        }
        if i.blockingEnabled && !i.blockingAuthorized {
            return item("Access was removed. Blocking is off.", .revoked, .restoreScreenTime)
        }
        guard i.blockingEnabled else { return item("Blocking is off.", .notInUse, .openBlocking) }
        guard i.blockingHasSelection else { return item("No apps chosen. Blocking is off.", .needsAction, .openBlocking) }
        return item("Allowed · blocking on at bedtime", .ok, nil)
    }

    static func health(_ i: MoreReadinessInputs) -> MoreReadinessItem {
        func item(_ d: String, _ s: MoreReadinessItem.State, _ f: MoreReadinessItem.Fix?) -> MoreReadinessItem {
            MoreReadinessItem(id: .health, title: "Apple Health", detail: d, state: s, fix: f)
        }
        guard i.healthAvailable || i.healthEnabled else {
            return item("Not in this version. Bedtime shows as not verified.", .notInUse, nil)
        }
        guard i.healthEnabled else { return item("Not connected. Bedtime shows as not verified.", .notInUse, .openHealth) }
        if i.healthError { return item("Couldn't read sleep data. Bedtime shows as not verified.", .needsAction, .openHealth) }
        return item("Connected · reads in-bed and asleep times", .ok, nil)
    }

    static func liveActivities(_ i: MoreReadinessInputs) -> MoreReadinessItem {
        func item(_ d: String, _ s: MoreReadinessItem.State, _ f: MoreReadinessItem.Fix?) -> MoreReadinessItem {
            MoreReadinessItem(id: .liveActivities, title: "Live Activities", detail: d, state: s, fix: f)
        }
        guard i.liveActivityOn else { return item("Bedtime countdown is off.", .notInUse, .openReminders) }
        guard i.liveActivitiesAllowed else {
            return item("Off for WakeLock in iOS Settings. The bedtime countdown can't show.", .revoked, .openSystemSettings)
        }
        return item("Allowed · bedtime countdown on", .ok, nil)
    }

    static func mac(_ i: MoreReadinessInputs) -> MoreReadinessItem {
        if !i.macNames.isEmpty {
            return MoreReadinessItem(id: .mac, title: "Mac pairing",
                                     detail: "\(i.macNames.joined(separator: ", ")) · checked only at desk time",
                                     state: .ok, fix: .openDesk)
        }
        if i.usesDesk {
            return MoreReadinessItem(id: .mac, title: "Mac pairing", detail: "Mac not paired. Desk Lock can't confirm.",
                                     state: .needsAction, fix: .pairMac)
        }
        return MoreReadinessItem(id: .mac, title: "Mac pairing", detail: "Not paired", state: .notInUse, fix: .pairMac)
    }

    static func weekday(_ d: Date, calendar: Calendar) -> String {
        let f = DateFormatter()
        f.calendar = calendar
        f.timeZone = calendar.timeZone
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "EEE"
        return f.string(from: d)
    }
}
