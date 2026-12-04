// Direction 2 · failure states (D1 F1–F6, 55:4138 … 55:4539; SE check 55:4823). One banner per
// failure, each with exactly one fix, driven by real engine / system state. Pure and
// Linux-testable; the adapter fills the inputs.
//
//  F1 Alarms permission off       → Open Settings (or Allow, if never asked)
//  F2 Screen Time access removed  → Restore access
//  F3 Reminders only (pre-approval build: no Family Controls capability) → See readiness
//  F4 Mac unreachable during a started Desk Lock session → Enter code (works offline)
//  F5 Alarm not armed             → Arm now (one reconcile pass)
//  F6 Time zone changed           → Keep local time (acknowledge; the engine already re-armed
//                                   in local time; the arming status is restated)
//
// Copy: GUIDANCE §5.5, §5.16, §5.18 and the F frames; WakeLock is the product name on these
// surfaces (GLOSSARY). Never "you disabled"; never "Blocking paused"; no exclamation marks.
import Foundation

public enum MoreFailureKind: String, CaseIterable, Sendable {
    case alarmsPermissionOff
    case macUnreachable
    case alarmNotArmed
    case screenTimeRevoked
    case timeZoneChanged
    case remindersOnly
}

public enum MoreFailureAction: Equatable, Sendable {
    case openSystemSettings
    case allowAlarms
    case restoreScreenTime
    case openReadiness
    case enterDeskCode
    case armNow
    case acknowledgeTimeZone

    public var title: String {
        switch self {
        case .openSystemSettings: return "Open Settings"
        case .allowAlarms: return "Allow alarms"
        case .restoreScreenTime: return "Restore access"
        case .openReadiness: return "See readiness"
        case .enterDeskCode: return "Enter code"
        case .armNow: return "Arm now"
        case .acknowledgeTimeZone: return "Keep local time"
        }
    }
}

public struct MoreFailureBanner: Equatable, Sendable, Identifiable {
    public enum Tone: Equatable, Sendable { case critical, warning, info }

    public var kind: MoreFailureKind
    public var tone: Tone
    public var title: String
    public var detail: String
    public var action: MoreFailureAction

    public var id: String { kind.rawValue }
    public var accessibilityLabel: String { "\(title) \(detail)" }
}

public struct MoreFailureInputs: Equatable, Sendable {
    public var alarmPermission: MorePermission
    public var hasEnabledSchedules: Bool
    public var alarm: AlarmReadiness
    public var blockingProvisioned: Bool
    public var blockingEnabled: Bool
    public var blockingAuthorized: Bool
    /// A feature that would lock apps is switched on (UIFlags.focusCommitments / creatorWindows).
    public var lockingFeaturesOn: Bool
    /// A Desk Lock session has started (ringing or running).
    public var deskSessionStarted: Bool
    /// The last Mac check during that session couldn't reach any paired Mac.
    public var macUnreachable: Bool
    public var macName: String?
    /// The time zone WakeLock last acknowledged (nil on first run: nothing to compare).
    public var acknowledgedTimeZone: String?
    public var currentTimeZone: String
    public var calendar: Calendar
    public var clockStyle: D2Format.ClockStyle

    public init(alarmPermission: MorePermission, hasEnabledSchedules: Bool, alarm: AlarmReadiness,
                blockingProvisioned: Bool, blockingEnabled: Bool, blockingAuthorized: Bool,
                lockingFeaturesOn: Bool, deskSessionStarted: Bool, macUnreachable: Bool, macName: String?,
                acknowledgedTimeZone: String?, currentTimeZone: String, calendar: Calendar,
                clockStyle: D2Format.ClockStyle) {
        self.alarmPermission = alarmPermission
        self.hasEnabledSchedules = hasEnabledSchedules
        self.alarm = alarm
        self.blockingProvisioned = blockingProvisioned
        self.blockingEnabled = blockingEnabled
        self.blockingAuthorized = blockingAuthorized
        self.lockingFeaturesOn = lockingFeaturesOn
        self.deskSessionStarted = deskSessionStarted
        self.macUnreachable = macUnreachable
        self.macName = macName
        self.acknowledgedTimeZone = acknowledgedTimeZone
        self.currentTimeZone = currentTimeZone
        self.calendar = calendar
        self.clockStyle = clockStyle
    }
}

public enum MoreFailures {
    /// UserDefaults key for the acknowledged time zone (F6).
    public static let acknowledgedTimeZoneKey = "d2.acknowledgedTimeZone"

    /// All current failures, most urgent first. Show `banners(_:).first` where there is room for
    /// one (Today, above the hero); the readiness page lists every row anyway.
    public static func banners(_ i: MoreFailureInputs) -> [MoreFailureBanner] {
        var out: [MoreFailureBanner] = []
        let t = { (d: Date) in D2Format.time(d, calendar: i.calendar, style: i.clockStyle) }

        // F1: the alarm can't ring at all.
        if i.hasEnabledSchedules && i.alarmPermission != .allowed {
            let when = nextAlarm(i.alarm).map { "\(t($0)) is not armed." } ?? "Your next alarm is not armed."
            if i.alarmPermission == .denied {
                out.append(.init(kind: .alarmsPermissionOff, tone: .critical, title: "Alarms off for WakeLock.",
                                 detail: "\(when) Turn on Settings › WakeLock › Alarms. WakeLock re-arms when you come back.",
                                 action: .openSystemSettings))
            } else {
                out.append(.init(kind: .alarmsPermissionOff, tone: .critical, title: "Alarms not allowed yet.",
                                 detail: "\(when) Allow alarms so WakeLock can arm it.",
                                 action: .allowAlarms))
            }
        }

        // F4: during a started Desk Lock session, no paired Mac answered.
        if i.deskSessionStarted && i.macUnreachable {
            let mac = i.macName ?? "Your Mac"
            out.append(.init(kind: .macUnreachable, tone: .warning, title: "\(mac) isn't answering.",
                             detail: "Presence couldn't reach your Mac on this network. Enter the code from the Mac's menu bar. It works offline.",
                             action: .enterDeskCode))
        }

        // F5: allowed, but the next alarm isn't (fully) armed.
        if i.alarmPermission == .allowed, case .notArmed(let next) = i.alarm {
            out.append(.init(kind: .alarmNotArmed, tone: .critical, title: "Alarm not armed.",
                             detail: next.map { "Arm \(t($0)) now. Nothing else needs to change." } ?? "Arm your next alarm now. Nothing else needs to change.",
                             action: .armNow))
        }

        // F2: blocking was set up and Screen Time access is gone.
        if i.blockingProvisioned && i.blockingEnabled && !i.blockingAuthorized {
            out.append(.init(kind: .screenTimeRevoked, tone: .warning, title: "Blocking is off.",
                             detail: "Screen Time access was removed. Apps aren't locked until you restore it.",
                             action: .restoreScreenTime))
        }

        // F6: a new time zone since the last acknowledgement.
        if let old = i.acknowledgedTimeZone, old != i.currentTimeZone {
            let arming: String
            switch i.alarm {
            case .armed(let next): arming = "Alarm armed · \(t(next)) local."
            case .unverified(let next): arming = "\(t(next)) local is not verified yet."
            case .arming: arming = "Arming now in local time."
            case .notArmed(let next): arming = next.map { "\(t($0)) local is not armed yet." } ?? "Your next alarm is not armed yet."
            case .paused: arming = "Arming is paused."
            case .permissionDenied: arming = "Alarms are off for WakeLock."
            case .permissionNotAsked: arming = "Alarms aren't allowed for WakeLock yet."
            case .noAlarms: arming = "No alarm is set."
            }
            let wake = nextAlarm(i.alarm).map { "Wake time is \(t($0)) local." } ?? "Alarms follow local time."
            out.append(.init(kind: .timeZoneChanged, tone: .info, title: "New time zone. \(wake)",
                             detail: "\(city(old)) → \(city(i.currentTimeZone)). \(arming) Alarms and schedules run on this iPhone; no connection needed.",
                             action: .acknowledgeTimeZone))
        }

        // F3: this build can't lock apps (no Family Controls capability yet).
        if !i.blockingProvisioned && (i.lockingFeaturesOn || i.blockingEnabled) {
            out.append(.init(kind: .remindersOnly, tone: .info, title: "App locking isn't available yet.",
                             detail: "This version runs focus blocks as reminders: a countdown and a note at the end. Your apps stay open.",
                             action: .openReadiness))
        }
        return out
    }

    static func nextAlarm(_ a: AlarmReadiness) -> Date? {
        switch a {
        case .armed(let d), .unverified(let d): return d
        case .arming(let d), .notArmed(let d): return d
        case .paused, .permissionDenied, .permissionNotAsked, .noAlarms: return nil
        }
    }

    /// "Australia/Sydney" → "Sydney", "America/Los_Angeles" → "Los Angeles".
    public static func city(_ identifier: String) -> String {
        (identifier.split(separator: "/").last.map(String.init) ?? identifier).replacingOccurrences(of: "_", with: " ")
    }
}
