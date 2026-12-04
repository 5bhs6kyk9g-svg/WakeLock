// Direction 2 Today: "what now / what next / am I ready", resolved from engine facts. Pure.
// The app builds `TodayInputs` from AlarmEngine / BlockingManager / Desk pairings
// (WakeLock/D2/Shell/D2EngineAdapter.swift); every rule lives here and is unit-tested.
//
// Copy is BINDING: GUIDANCE.md §3/§5.1 owner lines verbatim, GLOSSARY.md readiness row,
// countdowns and the lights-out rule (strategy/lock-in).
//   Readiness: "Alarm 4:00 ✓ · Blocking on · Mac paired". ✓ only on the alarm (arming is
//   verifiable); Mac is never ✓ (presence is only checked at desk time); never a Watch item.
//   Lights out: the owner line "Place me outside your room, plug me in and go to sleep." shows
//   ONLY when the person confirmed a test alarm reached their Watch. Otherwise the warning
//   "Your alarm is silent and relies on your Watch. Run a test alarm before you leave your
//   phone outside." with the action "Run test alarm".
import Foundation

/// One commitment occurrence for today's timeline, in absolute time.
public struct TodayItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var kind: DialItemKind
    public var start: Date
    public var end: Date
    public var strictness: Strictness?
    public var status: DialItemStatus
    /// Nested exception: the parent commitment's id (ARCHITECTURE A2).
    public var parentID: String?
    /// Optional secondary line ("Did your actions reflect your ambitions?").
    public var detail: String?

    public init(id: String, title: String, kind: DialItemKind, start: Date, end: Date,
                strictness: Strictness? = nil, status: DialItemStatus = .upcoming,
                parentID: String? = nil, detail: String? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.start = start
        self.end = max(end, start)
        self.strictness = strictness
        self.status = status
        self.parentID = parentID
        self.detail = detail
    }

    public func isActive(at now: Date) -> Bool { start <= now && now < end }
    /// Blocks that govern a stretch of time (shown as the "now" hero while they run).
    public var isGoverningBlock: Bool { kind == .focus || kind == .creator || kind == .custom }
}

/// AlarmKit arming, from `AlarmEngine.status(now:)` / `coverage(now:)` (RC U8), never from
/// schedules alone.
public enum AlarmReadiness: Equatable, Sendable {
    /// The next wake alarm is fully armed, verified against a successful AlarmKit read (RC U8).
    case armed(next: Date)
    /// The status says armed, but the last AlarmKit read failed (`systemReadFailed`), so it is
    /// computed from a stale list: never shown with ✓ (v1.2 "Not verified").
    case unverified(next: Date)
    /// Arming is in progress.
    case arming(next: Date?)
    /// The next alarm is not (fully) armed.
    case notArmed(next: Date?)
    /// Emergency / pause: automatic arming is off until Resume.
    case paused
    /// Alarms are off for WakeLock in iOS Settings.
    case permissionDenied
    /// The Alarms permission was never requested: iOS Settings has no switch yet, so the fix is
    /// to ask (`requestAlarmsPermission()`), not to open Settings.
    case permissionNotAsked
    /// No alarm is set.
    case noAlarms
}

/// The engine's `HomeStatus` (app target), mirrored so the mapping to `AlarmReadiness` is pure
/// and tested. `arming` drops the progress count (readiness doesn't show it).
public enum AlarmEngineStatus: Equatable, Sendable {
    case noAlarms, needsPermission, paused, arming, ringing, armed, incomplete, notArmed
}

/// `AlarmEngine` state → `AlarmReadiness` (D2EngineAdapter.alarm). ✓ (`.armed`) only for a next
/// morning iOS verifiably holds in full (RC U8), matching v1.2 HomeModel / ReadinessView:
///  - `.ringing` is reported before pause, permission and health are checked, so they are checked
///    here; it is never ✓ unless `health(next).isComplete` (v1.2 never shows Ready while ringing).
///  - a failed AlarmKit read (`systemReadFailed`) makes an otherwise armed morning `.unverified`.
///  - `.needsPermission` splits into never asked (request it) and denied (iOS Settings).
public enum AlarmReadinessMapper {
    public static func readiness(status: AlarmEngineStatus, next: Date?, nextComplete: Bool, paused: Bool,
                                 permission: MorePermission, readFailed: Bool) -> AlarmReadiness {
        func verified(_ d: Date) -> AlarmReadiness {
            guard nextComplete else { return .notArmed(next: d) }
            return readFailed ? .unverified(next: d) : .armed(next: d)
        }
        func permissionState() -> AlarmReadiness { permission == .notAsked ? .permissionNotAsked : .permissionDenied }
        switch status {
        case .noAlarms: return .noAlarms
        case .needsPermission: return permissionState()
        case .paused: return .paused
        case .arming: return .arming(next: next)
        case .ringing:
            if permission != .allowed { return permissionState() }
            if paused { return .paused }
            guard let next else { return .noAlarms }
            return verified(next)
        case .armed:
            guard let next else { return .noAlarms }
            return verified(next)
        case .incomplete, .notArmed: return .notArmed(next: next)
        }
    }
}

public enum BlockingReadiness: Equatable, Sendable {
    case on
    case off
    /// Screen Time access not approved.
    case needsApproval
    /// The person hasn't set blocking up: the cell is left out.
    case notSetUp
}

public enum MacReadiness: Equatable, Sendable {
    case paired
    case notPaired
    /// No Desk Lock in use: the cell is left out.
    case notSetUp
}

/// Tonight's sleep plan (from `AlarmEngine.tonight(now:)`).
public struct NightWindow: Equatable, Sendable {
    public var windDownStart: Date
    public var bedtime: Date
    public var wake: Date

    public init(windDownStart: Date, bedtime: Date, wake: Date) {
        self.windDownStart = windDownStart
        self.bedtime = bedtime
        self.wake = wake
    }
}

public struct TodayInputs: Equatable, Sendable {
    public var now: Date
    public var calendar: Calendar
    public var clockStyle: D2Format.ClockStyle
    public var items: [TodayItem]
    public var alarm: AlarmReadiness
    public var blocking: BlockingReadiness
    public var mac: MacReadiness
    public var night: NightWindow?
    /// The person confirmed a test alarm reached their Watch (and it isn't stale).
    public var wristConfirmed: Bool
    public var ringing: NavInputs.Ringing?

    public init(now: Date, calendar: Calendar, clockStyle: D2Format.ClockStyle, items: [TodayItem] = [],
                alarm: AlarmReadiness, blocking: BlockingReadiness = .notSetUp, mac: MacReadiness = .notSetUp,
                night: NightWindow? = nil, wristConfirmed: Bool = false, ringing: NavInputs.Ringing? = nil) {
        self.now = now
        self.calendar = calendar
        self.clockStyle = clockStyle
        self.items = items
        self.alarm = alarm
        self.blocking = blocking
        self.mac = mac
        self.night = night
        self.wristConfirmed = wristConfirmed
        self.ringing = ringing
    }
}

// MARK: - Readiness row

public struct ReadinessCell: Equatable, Sendable {
    public enum Kind: Equatable, Sendable { case alarm, blocking, mac }
    public enum Tone: Equatable, Sendable { case normal, warning, critical }

    public var kind: Kind
    public var text: String
    public var tone: Tone
}

public struct ReadinessRowModel: Equatable, Sendable {
    public var cells: [ReadinessCell]

    /// "Alarm 4:00 ✓ · Blocking on · Mac paired".
    public var text: String { cells.map(\.text).joined(separator: D2Format.separator) }
    /// VoiceOver reads "armed" instead of the check mark.
    public var accessibilityLabel: String {
        cells.map { $0.text.replacingOccurrences(of: " ✓", with: ", armed") }.joined(separator: ". ")
    }
    public var worstTone: ReadinessCell.Tone {
        if cells.contains(where: { $0.tone == .critical }) { return .critical }
        if cells.contains(where: { $0.tone == .warning }) { return .warning }
        return .normal
    }

    public static func make(alarm: AlarmReadiness, blocking: BlockingReadiness, mac: MacReadiness,
                            calendar: Calendar, style: D2Format.ClockStyle) -> ReadinessRowModel {
        var cells: [ReadinessCell] = []
        func t(_ d: Date) -> String { D2Format.time(d, calendar: calendar, style: style, meridiem: false) }
        switch alarm {
        case .armed(let next): cells.append(.init(kind: .alarm, text: "Alarm \(t(next)) ✓", tone: .normal))
        case .unverified(let next): cells.append(.init(kind: .alarm, text: "Alarm \(t(next))" + D2Format.separator + "not verified", tone: .warning))
        case .arming: cells.append(.init(kind: .alarm, text: "Alarm arming", tone: .warning))
        case .notArmed: cells.append(.init(kind: .alarm, text: "Alarm not armed", tone: .critical))
        case .paused: cells.append(.init(kind: .alarm, text: "Alarms paused", tone: .critical))
        case .permissionDenied: cells.append(.init(kind: .alarm, text: "Alarms off", tone: .critical))
        case .permissionNotAsked: cells.append(.init(kind: .alarm, text: "Alarms not allowed", tone: .critical))
        case .noAlarms: cells.append(.init(kind: .alarm, text: "No alarm", tone: .normal))
        }
        switch blocking {
        case .on: cells.append(.init(kind: .blocking, text: "Blocking on", tone: .normal))
        case .off: cells.append(.init(kind: .blocking, text: "Blocking off", tone: .normal))
        case .needsApproval: cells.append(.init(kind: .blocking, text: "Blocking needs approval", tone: .warning))
        case .notSetUp: break
        }
        switch mac {
        case .paired: cells.append(.init(kind: .mac, text: "Mac paired", tone: .normal))
        case .notPaired: cells.append(.init(kind: .mac, text: "Mac not paired", tone: .warning))
        case .notSetUp: break
        }
        return ReadinessRowModel(cells: cells)
    }
}

// MARK: - Today state

public enum TodayMode: Equatable, Sendable {
    /// A wake alarm is ringing (the shell shows the ringing takeover).
    case ringing
    /// A Desk / Work Lock sequence is ringing.
    case deskRinging
    /// A governing block runs now (Focus, Creator window, Custom).
    case active(itemID: String)
    case alarmNotArmed
    case alarmsPaused
    case alarmsOff
    case windDown
    /// Bedtime → wake. `wristConfirmed` picks the owner line or the test-alarm warning.
    case lightsOut(wristConfirmed: Bool)
    case dayDone
    case free
}

/// The action under the guidance line, if any.
public enum GuidanceAction: Equatable, Sendable {
    case armNow
    case resumeArming
    case openAlarmSettings
    /// The Alarms permission was never asked: request it (existing `requestAlarmsPermission()`).
    case allowAlarms
    case runTestAlarm
    case reviewTomorrow
}

public struct TodayHero: Equatable, Sendable {
    /// Label Caps above the numeral: "NEXT · EVENING REVIEW".
    public var eyebrow: String
    /// The numeral or state: "4h 15m", "25 min", "1:15:00", "4:00 AM".
    public var primary: String
    /// Under the numeral: "6:45 PM · Wind down 7:00 PM".
    public var detail: String?
    /// The primary is a running session timer (show the "min" label when under an hour).
    public var isTimer: Bool
}

public struct TodayState: Equatable, Sendable {
    public var mode: TodayMode
    public var hero: TodayHero
    public var guidance: String
    public var action: GuidanceAction?
    /// The governing item now (the child if a nested exception is open).
    public var now: TodayItem?
    public var next: TodayItem?
    /// Everything still to come today, in start order.
    public var upcoming: [TodayItem]
    public var readiness: ReadinessRowModel
    /// The Emergency text button is shown (any active or ringing state).
    public var showsEmergency: Bool
}

public enum TodayResolver {
    // Owner lines, verbatim (GUIDANCE §3). Do not edit without the owner.
    public static let windDownLine = "Prepare your environment for tomorrow."
    public static let lightsOutLine = "Place me outside your room, plug me in and go to sleep."
    public static let wakeLine = "Feet on the floor. The day has begun."
    public static let deskLine = "You made a commitment. Take your seat."
    public static let focusLine = "One task. Undivided attention."
    public static let creatorLine = "Create. Publish. Leave."
    public static let completedLine = "Another promise kept."
    public static let reviewLine = "Did your actions reflect your ambitions?"
    /// GLOSSARY "Lights out & the silent alarm": shown instead of the owner line until the person
    /// has confirmed a test alarm reached their Watch.
    public static let lightsOutUnconfirmedLine = "Your alarm is silent and relies on your Watch. Run a test alarm before you leave your phone outside."

    public static func resolve(_ i: TodayInputs) -> TodayState {
        let readiness = ReadinessRowModel.make(alarm: i.alarm, blocking: i.blocking, mac: i.mac,
                                               calendar: i.calendar, style: i.clockStyle)
        func time(_ d: Date) -> String { D2Format.time(d, calendar: i.calendar, style: i.clockStyle) }
        let sorted = i.items.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
        let upcoming = sorted.filter { $0.start > i.now && $0.status == .upcoming }
        let next = upcoming.first
        let governing = governingItem(sorted, now: i.now)
        let nextLine: String? = next.map { "Next: \($0.title) \(D2Format.time($0.start, calendar: i.calendar, style: i.clockStyle, meridiem: false))" }

        func state(_ mode: TodayMode, _ hero: TodayHero, _ guidance: String, _ action: GuidanceAction? = nil,
                   emergency: Bool = false) -> TodayState {
            TodayState(mode: mode, hero: hero, guidance: guidance, action: action, now: governing, next: next,
                       upcoming: upcoming, readiness: readiness, showsEmergency: emergency)
        }

        // 1. Ringing pre-empts everything.
        if i.ringing == .wake {
            return state(.ringing, TodayHero(eyebrow: "WAKE", primary: time(i.now), detail: nil, isTimer: false),
                         wakeLine, emergency: true)
        }
        if i.ringing == .desk {
            return state(.deskRinging, TodayHero(eyebrow: "DESK LOCK", primary: time(i.now), detail: nil, isTimer: false),
                         deskLine, emergency: true)
        }

        // 2. A governing block running now.
        if let g = governing {
            let remaining = g.end.timeIntervalSince(i.now)
            var eyebrow = g.title.uppercased()
            if let s = g.strictness { eyebrow += D2Format.separator + s.title.uppercased() }
            var detail = "Ends \(time(g.end))"
            if let parent = g.parentID.flatMap({ id in sorted.first { $0.id == id } }) {
                detail = "Inside \(parent.title)" + D2Format.separator + detail
            }
            if let nextLine { detail += D2Format.separator + nextLine }
            let line: String
            switch g.kind {
            case .creator: line = creatorLine
            case .focus: line = focusLine
            default: line = g.detail ?? focusLine
            }
            return state(.active(itemID: g.id),
                         TodayHero(eyebrow: eyebrow, primary: D2Format.timer(seconds: remaining), detail: detail, isTimer: true),
                         line, emergency: true)
        }

        // 3. Alarm problems (any time outside a running block).
        switch i.alarm {
        case .notArmed(let nextWake):
            let guidance: String
            if let w = nextWake {
                let day = i.calendar.isDate(w, inSameDayAs: i.now) ? "Today's"
                    : (i.calendar.isDateInTomorrow(w, relativeTo: i.now) ? "Tomorrow's" : "Your next")
                guidance = "\(day) \(time(w)) alarm is not armed. Arm it now."
            } else {
                guidance = "Your next alarm is not armed. Arm it now."
            }
            return state(.alarmNotArmed,
                         TodayHero(eyebrow: "ALARM NOT ARMED", primary: nextWake.map(time) ?? "--:--", detail: nil, isTimer: false),
                         guidance, .armNow)
        case .paused:
            return state(.alarmsPaused,
                         TodayHero(eyebrow: "ALARMS PAUSED", primary: "Paused", detail: nil, isTimer: false),
                         "Alarms paused · Resume", .resumeArming)
        case .permissionDenied:
            return state(.alarmsOff,
                         TodayHero(eyebrow: "ALARMS OFF", primary: "Off", detail: nil, isTimer: false),
                         "Alarms are off for WakeLock in iOS Settings. Turn them on to arm.", .openAlarmSettings)
        case .permissionNotAsked:
            return state(.alarmsOff,
                         TodayHero(eyebrow: "ALARMS NOT ALLOWED", primary: "Off", detail: nil, isTimer: false),
                         "WakeLock isn't allowed to set alarms yet. Allow alarms to arm.", .allowAlarms)
        case .armed, .unverified, .arming, .noAlarms:
            break
        }

        // 4. Night.
        if let n = i.night {
            if i.now >= n.bedtime && i.now < n.wake {
                let left = Int(n.wake.timeIntervalSince(i.now) / 60)
                let planned = Int(n.wake.timeIntervalSince(n.bedtime) / 60)
                let detail = i.now.timeIntervalSince(n.bedtime) >= 60
                    ? "If you sleep now \(D2Format.duration(minutes: left))"
                    : "Sleep opportunity \(D2Format.duration(minutes: planned))"
                let hero = TodayHero(eyebrow: "LIGHTS OUT", primary: time(n.wake), detail: detail, isTimer: false)
                return i.wristConfirmed
                    ? state(.lightsOut(wristConfirmed: true), hero, lightsOutLine, emergency: true)
                    : state(.lightsOut(wristConfirmed: false), hero, lightsOutUnconfirmedLine, .runTestAlarm, emergency: true)
            }
            if i.now >= n.windDownStart && i.now < n.bedtime {
                let hero = TodayHero(eyebrow: "LIGHTS OUT IN",
                                     primary: D2Format.relative(seconds: n.bedtime.timeIntervalSince(i.now)),
                                     detail: "Bedtime \(time(n.bedtime))" + D2Format.separator + "Wake \(time(n.wake))",
                                     isTimer: false)
                return state(.windDown, hero, windDownLine, .reviewTomorrow)
            }
        }

        // 5. Free time / day done.
        let windDownLater = i.night.flatMap { $0.windDownStart > i.now ? $0.windDownStart : nil }
        if let next {
            var detail = time(next.start)
            if let w = windDownLater, w > next.start { detail += D2Format.separator + "Wind down \(time(w))" }
            let hero = TodayHero(eyebrow: "NEXT" + D2Format.separator + next.title.uppercased(),
                                 primary: D2Format.relative(seconds: next.start.timeIntervalSince(i.now)),
                                 detail: detail, isTimer: false)
            return state(.free, hero, "Nothing scheduled until \(time(next.start)). Unrestricted.")
        }
        let doneToday = sorted.filter { i.calendar.isDate($0.start, inSameDayAs: i.now) && $0.end <= i.now }
        if !doneToday.isEmpty && doneToday.allSatisfy({ $0.status == .kept }) {
            var line = completedLine
            if let w = windDownLater { line += " Wind down at \(time(w))." }
            return state(.dayDone, TodayHero(eyebrow: "ALL KEPT", primary: time(i.now), detail: nil, isTimer: false), line)
        }
        if let w = windDownLater {
            let hero = TodayHero(eyebrow: "LIGHTS OUT IN",
                                 primary: D2Format.relative(seconds: (i.night?.bedtime ?? w).timeIntervalSince(i.now)),
                                 detail: "Wind down \(time(w))", isTimer: false)
            return state(.free, hero, "Nothing scheduled until \(time(w)). Unrestricted.")
        }
        return state(.free, TodayHero(eyebrow: "TODAY", primary: time(i.now), detail: nil, isTimer: false),
                     "Nothing scheduled. Unrestricted.")
    }

    /// The block governing now: an open nested exception wins over its parent; otherwise the
    /// running block that started last (ladder details are the Day engine's job, later phases).
    static func governingItem(_ sorted: [TodayItem], now: Date) -> TodayItem? {
        let running = sorted.filter { $0.isGoverningBlock && $0.isActive(at: now) && $0.status != .skipped }
        if let child = running.last(where: { $0.parentID != nil }) { return child }
        return running.last
    }
}
