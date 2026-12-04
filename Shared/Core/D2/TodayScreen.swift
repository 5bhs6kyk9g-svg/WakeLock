// Direction 2 Today screen: everything the dial-first Today draws, resolved from TodayInputs plus
// the few facts the resolver doesn't carry (feature flags, the I'M UP time, the wrist-test date,
// today's kept count). Pure and unit-tested (Tests/WakeLockCoreTests/D2TodayTests.swift); the
// SwiftUI view (WakeLock/D2/Today/) only draws what this returns.
//
// Figma file UbA3K4rpzwdduaT1AcSQWE, page 06, section 51:1157 "D2 · 1 · Home states":
//   1a 52:1088 free · 1b 52:1211 morning after wake · 1c 52:1336 wind down · 1d 52:1468 lights
//   out (test confirmed) · 1d-b 68:6194 lights out (test not confirmed) · 1e 53:233 Committed
//   focus · 1f 53:365 Locked In · 1g 53:428 Creator window · 1h 53:561 large text / VoiceOver ·
//   1i 53:635 SE 375.
//
// Rules (binding):
//  - Owner lines verbatim (GUIDANCE §3, TodayResolver constants). No "!".
//  - Focus / Locked In / Creator states exist ONLY when their flags are on. With the flags off,
//    focus and creator items are dropped before resolving, so Today shows only the alarm, sleep
//    and Desk states that exist in v1.2.
//  - Lights out shows the owner line only with a user-confirmed wrist test; otherwise the
//    GLOSSARY warning and "Run test alarm" (1d-b).
//  - The daily philosophy shows only in free states (free, day done) and only when enabled.
//  - The quick "Lock in" action shows only with `focusCommitments` on, and only in free states.
//  - Never "slept" (sleep opportunity), never Watch delivery as fact (it is the person's own
//    confirmation, dated), never "you are at your desk".
import Foundation

/// The later-phase surfaces Today may show. Mirrors `UIFlags` (app) so the core stays pure.
public struct TodayFeatureFlags: Equatable, Sendable {
    /// Focus / Deep Work commitments with strictness, and Locked In immersive mode.
    public var focusCommitments: Bool
    /// Creator windows.
    public var creatorWindows: Bool
    /// `d2.dailyPhilosophy.enabled` (owner decision #6: ON by default).
    public var dailyPhilosophy: Bool

    public init(focusCommitments: Bool = false, creatorWindows: Bool = false, dailyPhilosophy: Bool = true) {
        self.focusCommitments = focusCommitments
        self.creatorWindows = creatorWindows
        self.dailyPhilosophy = dailyPhilosophy
    }

    /// What v1.2 can actually do today: no focus, no creator windows.
    public static let v12 = TodayFeatureFlags()
}

/// "5 of 5 kept": today's recorded commitments (attendance), never inferred.
public struct TodayKeptCount: Equatable, Sendable {
    public var kept: Int
    public var total: Int
    public init(kept: Int, total: Int) {
        self.kept = max(kept, 0)
        self.total = max(total, 0)
    }
    public var text: String { "\(kept) of \(total) kept" }
}

public struct TodayScreenInputs: Equatable, Sendable {
    public var today: TodayInputs
    public var flags: TodayFeatureFlags
    /// When I'M UP ended this morning's wake sequence (an observed event, from attendance).
    public var morningEndedAt: Date?
    /// When the person confirmed a test alarm reached their Watch (only used when
    /// `today.wristConfirmed` is true, i.e. the confirmation is current).
    public var wristConfirmedAt: Date?
    public var kept: TodayKeptCount?
    /// The quick action's Focus length ("Lock in · 60 min Focus").
    public var quickLockInMinutes: Int
    /// Tonight's handles can be dragged (wind down, before bedtime, with a sleep plan).
    public var canAdjustTonight: Bool

    public init(today: TodayInputs, flags: TodayFeatureFlags = .v12, morningEndedAt: Date? = nil,
                wristConfirmedAt: Date? = nil, kept: TodayKeptCount? = nil, quickLockInMinutes: Int = 60,
                canAdjustTonight: Bool = false) {
        self.today = today
        self.flags = flags
        self.morningEndedAt = morningEndedAt
        self.wristConfirmedAt = wristConfirmedAt
        self.kept = kept
        self.quickLockInMinutes = quickLockInMinutes
        self.canAdjustTonight = canAdjustTonight
    }
}

/// Which Today layout to draw.
public enum TodayScreenKind: Equatable, Sendable {
    /// 1a / 1i: free time, what's next.
    case free
    /// "ALL KEPT": everything recorded today was kept.
    case dayDone
    /// 1b: I'M UP held; the morning has begun.
    case morning
    /// Alarm not armed / paused / off: the hero is the problem and its one action.
    case alarmProblem
    /// 1c.
    case windDown
    /// 1d (confirmed) / 1d-b (not confirmed).
    case lightsOut(wristConfirmed: Bool)
    /// 1e: Flexible or Committed focus (flag).
    case focus(Strictness)
    /// 1f: Locked In immersive (flag).
    case lockedIn
    /// 1g: Creator window (flag).
    case creator
    /// A sequence is ringing: the shell shows the takeover; Today only keeps Emergency reachable.
    case ringing

    /// Free states: the only ones with the daily philosophy and the quick action.
    public var isFree: Bool { self == .free || self == .dayDone }
    /// The night palette (lights out).
    public var isNight: Bool { if case .lightsOut = self { return true }; return false }
}

/// The one action under the guidance line.
public enum TodayAction: Equatable, Sendable {
    case armNow
    case resumeArming
    case openAlarmSettings
    /// The Alarms permission was never asked: "Allow alarms" requests it.
    case allowAlarms
    case runTestAlarm
    case reviewTomorrow
    /// 1b: Desk Lock pending → the existing Desk proof flow ("Scan code at your Mac").
    case scanAtMac
    /// Quick action, `focusCommitments` only.
    case lockIn(minutes: Int)
    /// 1e Committed: "Hold 3 s to end early" (HoldPurpose.endEarly).
    case holdToEndEarly
    /// 1e Flexible: one tap + one confirm alert.
    case endFlexible

    public var title: String {
        switch self {
        case .armNow: return "Arm now"
        case .resumeArming: return "Resume arming"
        case .openAlarmSettings: return "Open iOS Settings"
        case .allowAlarms: return "Allow alarms"
        case .runTestAlarm: return "Run test alarm"
        case .reviewTomorrow: return "Review tomorrow"
        case .scanAtMac: return "Scan code at your Mac"
        case .lockIn(let m): return "Lock in" + D2Format.separator + "\(m) min Focus"
        case .holdToEndEarly: return "Hold 3 s to end early"
        case .endFlexible: return "End"
        }
    }

    /// The single primary (off-white) button on the screen; others are secondary.
    public var isPrimary: Bool {
        switch self {
        case .lockIn, .scanAtMac, .armNow, .allowAlarms: return true
        default: return false
        }
    }

    init(_ g: GuidanceAction) {
        switch g {
        case .armNow: self = .armNow
        case .resumeArming: self = .resumeArming
        case .openAlarmSettings: self = .openAlarmSettings
        case .allowAlarms: self = .allowAlarms
        case .runTestAlarm: self = .runTestAlarm
        case .reviewTomorrow: self = .reviewTomorrow
        }
    }
}

/// What sits in the centre of the dial.
public struct TodayDialCentre: Equatable, Sendable {
    public enum Style: Equatable, Sendable {
        /// "4h 15m" / "25 min" (numerals L) with an eyebrow and a detail.
        case countdown
        /// An owner line in the centre (1b, 1d, 1d-b), guidance size.
        case ownerLine
        /// A running session timer (1e, 1f): "1:15:00", or "24:59" with a "min" label.
        case timer
        /// A time of day or state word ("Paused", "4:00 AM").
        case value
    }

    public var style: Style
    public var eyebrow: String?
    public var primary: String
    public var detail: String?
    /// The live target for countdowns / timers (the view ticks it every second).
    public var target: Date?
}

/// A big value under the dial (lights out: "WAKE / 4:00 AM / Sleep opportunity 8h 30m").
public struct TodayBelowDial: Equatable, Sendable {
    public var eyebrow: String
    public var primary: String
    public var detail: String?
}

/// A short item (< 30 min, or a nested exception) listed under the dial ("LI/Local/D2 Short
/// Item Row" 51:1208): a tick on the ring and this row.
public struct TodayShortRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var time: String
    public var title: String
    public var detail: String?
    public var trailing: String?
    public var isNext: Bool
    public var accessibilityLabel: String
}

public struct TodayScreenModel: Equatable, Sendable {
    public var kind: TodayScreenKind
    /// Label Caps at the top left: "TUESDAY 8 DECEMBER", "MORNING · ENDED 4:02",
    /// "WIND DOWN · 7:00–7:30 PM", "LIGHTS OUT", "DEEP WORK · COMMITTED".
    public var header: String
    /// Top right in free states: "5 of 5 kept".
    public var headerTrailing: String?
    public var centre: TodayDialCentre
    public var below: TodayBelowDial?
    /// A line in Guidance size above the guidance (1b: "Desk Lock in 7 min").
    public var headline: String?
    /// The guidance line (owner lines verbatim).
    public var guidance: String
    /// A caption under the guidance (1b "Water. Daylight. Desk by 4:10.", 1c drag hint, 1d-b
    /// the warning's second sentence, 1d the confirmed test date).
    public var subline: String?
    /// 1d / 1d-b: "Alarm armed · 4:00 AM".
    public var alarmStatus: String?
    public var action: TodayAction?
    public var showsPhilosophy: Bool
    public var showsEmergency: Bool
    /// 1c: the moon and sun handles are draggable.
    public var showsTonightHandles: Bool
    /// The dial shows only the night (sleep band + wind down) in the night palette.
    public var dialNightOnly: Bool
    /// "Done for tonight" (lights out).
    public var showsDoneForTonight: Bool
    public var shortRows: [TodayShortRow]
    public var readiness: ReadinessRowModel
    /// The items the dial draws (focus / creator removed when their flags are off).
    public var dial: DayDialModel
    /// The resolver's state, for anything else the view needs.
    public var state: TodayState
    /// The full sentence VoiceOver reads for the dial centre.
    public var centreAccessibilityLabel: String
}

public enum TodayScreenResolver {
    /// GUIDANCE §5.7 after wake (supporting line).
    public static func afterWakeLine(deskBy: String?) -> String {
        deskBy.map { "Water. Daylight. Desk by \($0)." } ?? "Water. Daylight."
    }
    /// 1c: the signature interaction hint.
    public static let dragHint = "Drag the moon or the sun to adjust tonight."
    /// 1f: GLOSSARY strictness rule for Locked In.
    public static let lockedInRule = "Locked In: no early end. Emergency only."
    /// How long the morning state stays after I'M UP when no Desk Lock is pending.
    public static let morningMinutes = 60
    /// A pending Desk Lock keeps the morning state up to this long after I'M UP.
    public static let morningDeskMaxMinutes = 180

    /// Drops what the flags don't allow (focus, creator), so the resolver never sees them.
    public static func allowedItems(_ items: [TodayItem], flags: TodayFeatureFlags) -> [TodayItem] {
        items.filter { item in
            switch item.kind {
            case .focus: return flags.focusCommitments
            case .creator: return flags.creatorWindows
            case .custom: return flags.focusCommitments
            default: return true
            }
        }
    }

    public static func resolve(_ input: TodayScreenInputs) -> TodayScreenModel {
        var i = input.today
        i.items = allowedItems(i.items, flags: input.flags)
        let state = TodayResolver.resolve(i)
        let cal = i.calendar, style = i.clockStyle, now = i.now
        func time(_ d: Date) -> String { D2Format.time(d, calendar: cal, style: style) }
        func bare(_ d: Date) -> String { D2Format.time(d, calendar: cal, style: style, meridiem: false) }
        /// "7:00–7:30 PM" (one meridiem when both share it).
        func range(_ a: Date, _ b: Date) -> String {
            let ta = time(a), tb = time(b)
            if style == .twelveHour, ta.suffix(2) == tb.suffix(2) { return bare(a) + "–" + tb }
            return ta + "–" + tb
        }

        let dial = DayDialModel(todayItems: i.items, night: i.night, now: now, calendar: cal)
        let dateHeader = dayHeader(now, calendar: cal)
        let rows = shortRows(i.items, now: now, calendar: cal, style: style, nextID: state.next?.id)

        var m = TodayScreenModel(
            kind: .free, header: dateHeader, headerTrailing: input.kept.flatMap { $0.total > 0 ? $0.text : nil },
            centre: TodayDialCentre(style: .countdown, eyebrow: state.hero.eyebrow, primary: state.hero.primary,
                                    detail: state.hero.detail, target: state.next?.start),
            below: nil, headline: nil, guidance: state.guidance, subline: nil, alarmStatus: nil,
            action: state.action.map(TodayAction.init), showsPhilosophy: false,
            showsEmergency: state.showsEmergency, showsTonightHandles: false, dialNightOnly: false,
            showsDoneForTonight: false, shortRows: rows, readiness: state.readiness, dial: dial, state: state,
            centreAccessibilityLabel: "")

        switch state.mode {
        case .ringing, .deskRinging:
            m.kind = .ringing
            m.centre = TodayDialCentre(style: .ownerLine, eyebrow: state.hero.eyebrow, primary: state.guidance,
                                       detail: nil, target: nil)
            m.headerTrailing = nil
            m.showsEmergency = true

        case .active(let id):
            let g = state.now ?? i.items.first { $0.id == id }
            let end = g?.end ?? now
            let start = g?.start ?? now
            let left = end.timeIntervalSince(now)
            m.headerTrailing = nil
            if g?.kind == .creator {
                m.kind = .creator
                m.header = "CREATOR WINDOW" + D2Format.separator + range(start, end)
                m.centre = TodayDialCentre(style: .countdown, eyebrow: "LEFT IN WINDOW",
                                           primary: D2Format.relative(seconds: left),
                                           detail: "closes \(time(end))", target: end)
                m.subline = "Your chosen apps open normally until \(bare(end))."
                m.action = nil
            } else if g?.strictness == .lockedIn {
                m.kind = .lockedIn
                m.header = "LOCKED IN" + D2Format.separator + (g?.title.uppercased() ?? "FOCUS")
                m.centre = TodayDialCentre(style: .timer, eyebrow: "REMAINING", primary: D2Format.timer(seconds: left),
                                           detail: "\(bare(start)) → \(time(end))", target: end)
                m.subline = state.next.map { "Next: \($0.title)" + D2Format.separator + time($0.start) }
                m.action = nil
            } else {
                let strict = g?.strictness ?? .flexible
                m.kind = .focus(strict)
                m.header = (g?.title.uppercased() ?? "FOCUS") + D2Format.separator + strict.title.uppercased()
                m.centre = TodayDialCentre(style: .timer, eyebrow: "REMAINING", primary: D2Format.timer(seconds: left),
                                           detail: "until \(time(end))", target: end)
                m.action = strict == .committed ? .holdToEndEarly : .endFlexible
            }
            m.showsEmergency = true

        case .alarmNotArmed, .alarmsPaused, .alarmsOff:
            m.kind = .alarmProblem
            m.centre = TodayDialCentre(style: .value, eyebrow: state.hero.eyebrow, primary: state.hero.primary,
                                       detail: state.hero.detail, target: nil)

        case .windDown:
            m.kind = .windDown
            if let n = i.night {
                m.header = "WIND DOWN" + D2Format.separator + range(n.windDownStart, n.bedtime)
                m.centre = TodayDialCentre(style: .countdown, eyebrow: "LIGHTS OUT IN",
                                           primary: D2Format.relative(seconds: n.bedtime.timeIntervalSince(now)),
                                           detail: time(n.bedtime) + D2Format.separator + "wake \(time(n.wake))",
                                           target: n.bedtime)
            }
            m.headerTrailing = nil
            m.showsTonightHandles = input.canAdjustTonight
            m.subline = input.canAdjustTonight ? dragHint : nil

        case .lightsOut(let confirmed):
            m.kind = .lightsOut(wristConfirmed: confirmed)
            m.header = "LIGHTS OUT"
            m.headerTrailing = nil
            m.dialNightOnly = true
            m.showsDoneForTonight = true
            if let n = i.night {
                let asleepSince = now.timeIntervalSince(n.bedtime) >= 60
                let detail = asleepSince
                    ? "If you sleep now \(D2Format.duration(minutes: Int(n.wake.timeIntervalSince(now) / 60)))"
                    : "Sleep opportunity \(D2Format.duration(minutes: Int(n.wake.timeIntervalSince(n.bedtime) / 60)))"
                m.below = TodayBelowDial(eyebrow: "WAKE", primary: time(n.wake), detail: detail)
            }
            m.alarmStatus = lightsOutAlarmStatus(i.alarm, time: time)
            if confirmed {
                m.centre = TodayDialCentre(style: .ownerLine, eyebrow: nil, primary: TodayResolver.lightsOutLine,
                                           detail: nil, target: nil)
                m.subline = input.wristConfirmedAt.map {
                    "You confirmed a test alarm on your Watch" + D2Format.separator + shortDate($0, calendar: cal)
                }
                m.action = nil
            } else {
                let parts = splitFirstSentence(TodayResolver.lightsOutUnconfirmedLine)
                m.centre = TodayDialCentre(style: .ownerLine, eyebrow: nil, primary: parts.first,
                                           detail: nil, target: nil)
                m.subline = parts.rest
                m.action = .runTestAlarm
            }

        case .dayDone, .free:
            m.kind = state.mode == .dayDone ? .dayDone : .free
            if let ended = input.morningEndedAt, let pendingDesk = morning(state: state, items: i.items, ended: ended, now: now) {
                m.kind = .morning
                m.header = "MORNING" + D2Format.separator + "ENDED \(bare(ended))"
                m.headerTrailing = nil
                m.centre = TodayDialCentre(style: .ownerLine, eyebrow: "MORNING", primary: TodayResolver.wakeLine,
                                           detail: nil, target: nil)
                if let desk = pendingDesk {
                    m.headline = "\(desk.title) in \(D2Format.relative(seconds: desk.start.timeIntervalSince(now)))"
                    m.guidance = afterWakeLine(deskBy: bare(desk.start))
                    m.action = .scanAtMac
                } else {
                    m.guidance = afterWakeLine(deskBy: nil)
                    m.action = nil
                }
            } else {
                m.showsPhilosophy = input.flags.dailyPhilosophy
                if input.flags.focusCommitments {
                    m.action = .lockIn(minutes: max(input.quickLockInMinutes, 5))
                }
                if state.mode == .free, state.next == nil, let n = i.night, n.windDownStart > now {
                    m.centre.target = n.bedtime
                }
                if m.centre.target == nil { m.centre.style = .value }
            }
        }

        m.centreAccessibilityLabel = [m.centre.eyebrow, m.centre.primary, m.centre.detail]
            .compactMap { $0 }
            .map { $0.capitalizedFirstOnlyIfAllCaps }
            .joined(separator: ". ")
        if case .lightsOut(false) = m.kind {
            m.centreAccessibilityLabel = TodayResolver.lightsOutUnconfirmedLine
        }
        return m
    }

    // MARK: Pieces

    /// "TUESDAY 8 DECEMBER" (en, fixed so tests are stable; the view may localise).
    public static func dayHeader(_ date: Date, calendar: Calendar) -> String {
        let weekdays = ["SUNDAY", "MONDAY", "TUESDAY", "WEDNESDAY", "THURSDAY", "FRIDAY", "SATURDAY"]
        let months = ["JANUARY", "FEBRUARY", "MARCH", "APRIL", "MAY", "JUNE", "JULY", "AUGUST",
                      "SEPTEMBER", "OCTOBER", "NOVEMBER", "DECEMBER"]
        let c = calendar.dateComponents([.weekday, .day, .month], from: date)
        let wd = weekdays[((c.weekday ?? 1) - 1 + 7) % 7]
        let mo = months[((c.month ?? 1) - 1 + 12) % 12]
        return "\(wd) \(c.day ?? 1) \(mo)"
    }

    /// "Mon 7 Dec".
    public static func shortDate(_ date: Date, calendar: Calendar) -> String {
        let weekdays = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let c = calendar.dateComponents([.weekday, .day, .month], from: date)
        return "\(weekdays[((c.weekday ?? 1) - 1 + 7) % 7]) \(c.day ?? 1) \(months[((c.month ?? 1) - 1 + 12) % 12])"
    }

    /// The morning state applies after I'M UP: up to `morningMinutes`, or until a pending Desk
    /// Lock starts (at most `morningDeskMaxMinutes` after I'M UP). Returns nil when it doesn't
    /// apply, `.some(nil)` with no Desk Lock pending, `.some(desk)` with one.
    static func morning(state: TodayState, items: [TodayItem], ended: Date, now: Date) -> TodayItem?? {
        let since = now.timeIntervalSince(ended)
        guard since >= 0 else { return nil }
        let desk = items.filter { $0.kind == .desk && $0.status == .upcoming && $0.start > now
            && $0.start.timeIntervalSince(ended) <= Double(morningDeskMaxMinutes) * 60 }
            .min { $0.start < $1.start }
        if let desk { return .some(desk) }
        if since <= Double(morningMinutes) * 60 { return .some(nil) }
        return nil
    }

    static func lightsOutAlarmStatus(_ a: AlarmReadiness, time: (Date) -> String) -> String? {
        switch a {
        case .armed(let next): return "Alarm armed" + D2Format.separator + time(next)
        case .unverified(let next): return "Alarm not verified" + D2Format.separator + time(next)
        case .arming: return "Alarm arming"
        case .notArmed, .paused, .permissionDenied, .permissionNotAsked: return "Alarm not armed"
        case .noAlarms: return nil
        }
    }

    /// "Your alarm is silent and relies on your Watch." + "Run a test alarm before …".
    static func splitFirstSentence(_ s: String) -> (first: String, rest: String?) {
        guard let r = s.range(of: ". ") else { return (s, nil) }
        let first = String(s[..<r.lowerBound]) + "."
        let rest = String(s[r.upperBound...])
        return (first, rest.isEmpty ? nil : rest)
    }

    /// Short items (< 30 min, nested exceptions) still to come, in time order (max 3). Items
    /// tomorrow read "· tomorrow". The next one is marked (tick in text/primary).
    public static func shortRows(_ items: [TodayItem], now: Date, calendar: Calendar, style: D2Format.ClockStyle,
                                 nextID: String?, limit: Int = 3) -> [TodayShortRow] {
        let short = items.filter { item in
            let minutes = item.end.timeIntervalSince(item.start) / 60
            return (minutes < Double(DayDialModel.arcThresholdMinutes) || item.parentID != nil)
                && item.kind != .sleep && item.kind != .windDown
                && item.end > now && (item.status == .upcoming || item.status == .active)
        }
        .sorted { ($0.start, $0.id) < ($1.start, $1.id) }
        let firstUpcoming = nextID ?? short.first { $0.start > now }?.id
        return short.prefix(limit).map { item in
            let tomorrow = calendar.isDateInTomorrow(item.start, relativeTo: now)
            let title = tomorrow ? item.title + D2Format.separator + "tomorrow" : item.title
            let t = D2Format.time(item.start, calendar: calendar, style: style)
            let trailing: String
            if item.start <= now {
                trailing = D2Format.relative(seconds: item.end.timeIntervalSince(now)) + " left"
            } else if tomorrow {
                trailing = t
            } else {
                trailing = D2Format.inRelative(seconds: item.start.timeIntervalSince(now))
            }
            var label = "\(t). \(title). \(trailing)."
            if let d = item.detail { label += " \(d)" }
            return TodayShortRow(id: item.id, time: t,
                                 title: title, detail: item.detail, trailing: tomorrow ? nil : trailing,
                                 isNext: item.id == firstUpcoming, accessibilityLabel: label)
        }
    }
}

// MARK: - Dial legend (REVIEW #13: first-time users can't read the arcs)

/// One entry of the compact legend line under the dial, and of the long-press explanation.
public struct DialLegendEntry: Equatable, Sendable, Identifiable {
    public enum Mark: String, Equatable, Sendable {
        case band       // sleep
        case thinArc    // wind down
        case arc        // a block of 30 min or more
        case tick       // under 30 min
        case notch      // nested exception
        case hand       // now
        case kept       // filled
        case missed     // dashed
    }
    public var mark: Mark
    /// "Sleep", "30 min+", "Under 30 min" (legend line).
    public var label: String
    /// The explanation shown on long-press.
    public var explanation: String
    public var id: String { mark.rawValue }
}

/// A named arc for the long-press explanation: "Sleep opportunity · 7:30 PM–4:00 AM".
public struct DialExplainRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var mark: DialLegendEntry.Mark
    public var title: String
    public var detail: String
}

public enum DialLegend {
    /// Legend entries for what this dial actually draws, in a fixed order. Figma 5a legend
    /// ("Band · sleep", "Arc · 30 min+", "Tick · under 30 min", "Fill · kept", "Dashed · missed").
    public static func entries(for dial: DayDialModel) -> [DialLegendEntry] {
        var out: [DialLegendEntry] = []
        if dial.sleepBand != nil {
            out.append(.init(mark: .band, label: "Sleep",
                             explanation: "The wide band is tonight's sleep opportunity, bedtime to wake."))
        }
        if dial.windDownArc != nil {
            out.append(.init(mark: .thinArc, label: "Wind down",
                             explanation: "The thin arc before it is wind down."))
        }
        if !dial.arcs.isEmpty {
            out.append(.init(mark: .arc, label: "30 min+",
                             explanation: "Arcs are commitments of 30 minutes or more."))
        }
        if dial.ticks.contains(where: { !$0.isNotch }) {
            out.append(.init(mark: .tick, label: "Under 30 min",
                             explanation: "Ticks are shorter commitments. They are also listed under the dial."))
        }
        if dial.ticks.contains(where: { $0.isNotch }) {
            out.append(.init(mark: .notch, label: "Inside a block",
                             explanation: "A notch is an exception inside a longer block."))
        }
        let statuses = Set(dial.items.map(\.status))
        if statuses.contains(.kept) {
            out.append(.init(mark: .kept, label: "Kept", explanation: "A filled arc or tick was kept."))
        }
        if statuses.contains(.missed) {
            out.append(.init(mark: .missed, label: "Missed", explanation: "A dashed arc was missed."))
        }
        out.append(.init(mark: .hand, label: "Now",
                         explanation: "The hand is now. Midnight is at the top, noon at the bottom, and time runs clockwise."))
        return out
    }

    /// The compact legend line: "Sleep · 30 min+ · Under 30 min" (marks drawn by the view).
    /// The hand and statuses are left to the long-press explanation to keep it to one line.
    public static func compact(_ entries: [DialLegendEntry]) -> [DialLegendEntry] {
        entries.filter { [.band, .arc, .tick].contains($0.mark) }
    }

    /// Every drawn item named, in time order from now (the long-press explanation).
    public static func explain(_ dial: DayDialModel, style: D2Format.ClockStyle) -> [DialExplainRow] {
        func t(_ m: Int) -> String { D2Format.time(minuteOfDay: m, style: style) }
        func status(_ s: DialItemStatus) -> String {
            switch s {
            case .upcoming: return ""
            case .active: return D2Format.separator + "now"
            default: return D2Format.separator + DialListModel.statusWord(s)
            }
        }
        let ordered = dial.items.sorted {
            (dial.minutesFromNow($0.startMinute), $0.id) < (dial.minutesFromNow($1.startMinute), $1.id)
        }
        return ordered.map { item in
            let mark: DialLegendEntry.Mark
            switch item.kind {
            case .sleep: mark = .band
            case .windDown: mark = .thinArc
            default: mark = item.isNested ? .notch : (item.isShort ? .tick : .arc)
            }
            let title = item.kind == .sleep ? "Sleep opportunity" : item.title
            let detail = mark == .tick || mark == .notch
                ? t(item.startMinute) + status(item.status)
                : t(item.startMinute) + "–" + t(item.endMinute) + status(item.status)
            return DialExplainRow(id: item.id, mark: mark, title: title, detail: detail)
        }
    }
}

// MARK: - Ordered list (1h: large text / VoiceOver)

/// One numbered row of the accessible Today list ("1. NOW · UNTIL 6:45 PM / Free time /
/// Unrestricted.").
public struct TodayListRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var number: Int
    /// "NOW · UNTIL 6:45 PM", "6:45 PM", "TOMORROW" (Label Caps; the number is prefixed by the view).
    public var eyebrow: String
    public var title: String
    public var detail: String?
    public var isCurrent: Bool
    public var accessibilityLabel: String
}

public enum TodayOrderedList {
    /// The day in reading order: now, then everything still to come today including wind down
    /// and lights out, then "Ready for tomorrow" with the readiness facts.
    public static func rows(_ input: TodayScreenInputs, model: TodayScreenModel) -> [TodayListRow] {
        let i = input.today
        let cal = i.calendar, style = i.clockStyle, now = i.now
        func time(_ d: Date) -> String { D2Format.time(d, calendar: cal, style: style) }
        let items = TodayScreenResolver.allowedItems(i.items, flags: input.flags)
            .filter { $0.kind != .sleep && $0.kind != .windDown }
            .sorted { ($0.start, $0.id) < ($1.start, $1.id) }

        struct Entry { var id: String; var start: Date; var eyebrow: String; var title: String; var detail: String?; var current: Bool }
        var entries: [Entry] = []

        // Now.
        let running = items.filter { $0.isActive(at: now) && $0.status != .skipped }
        if let n = i.night, now >= n.bedtime, now < n.wake {
            entries.append(Entry(id: "now", start: now, eyebrow: "NOW" + D2Format.separator + "UNTIL \(time(n.wake))",
                                 title: "Lights out", detail: model.guidance, current: true))
        } else if let n = i.night, now >= n.windDownStart, now < n.bedtime {
            entries.append(Entry(id: "now", start: now, eyebrow: "NOW" + D2Format.separator + "UNTIL \(time(n.bedtime))",
                                 title: "Wind down", detail: model.guidance, current: true))
        } else if let g = running.last {
            entries.append(Entry(id: g.id, start: g.start, eyebrow: "NOW" + D2Format.separator + "UNTIL \(time(g.end))",
                                 title: g.title, detail: model.guidance, current: true))
        } else {
            let nextStart = items.first { $0.start > now && $0.status == .upcoming }?.start
                ?? i.night.flatMap { $0.windDownStart > now ? $0.windDownStart : nil }
            let eyebrow = "NOW" + (nextStart.map { D2Format.separator + "UNTIL \(time($0))" } ?? "")
            let isFree = model.kind.isFree
            entries.append(Entry(id: "now", start: now, eyebrow: eyebrow,
                                 title: isFree ? "Free time" : model.centre.primary,
                                 detail: isFree ? "Unrestricted." : model.guidance, current: true))
        }

        // Still to come today.
        for it in items where it.start > now && it.status == .upcoming && cal.isDate(it.start, inSameDayAs: now) {
            entries.append(Entry(id: it.id, start: it.start, eyebrow: time(it.start), title: it.title,
                                 detail: it.detail, current: false))
        }
        if let n = i.night {
            if n.windDownStart > now {
                entries.append(Entry(id: "windDown", start: n.windDownStart, eyebrow: time(n.windDownStart),
                                     title: "Wind down", detail: nil, current: false))
            }
            if n.bedtime > now {
                let armed: String
                switch i.alarm {
                case .armed: armed = "alarm armed"
                case .unverified: armed = "alarm not verified"
                case .arming: armed = "alarm arming"
                case .noAlarms: armed = "no alarm"
                default: armed = "alarm not armed"
                }
                entries.append(Entry(id: "lightsOut", start: n.bedtime, eyebrow: time(n.bedtime), title: "Lights out",
                                     detail: "Wake \(time(n.wake))" + D2Format.separator + armed, current: false))
            }
        }
        entries.sort { a, b in
            if a.current != b.current { return a.current }
            return (a.start, a.id) < (b.start, b.id)
        }
        entries.append(Entry(id: "tomorrow", start: .distantFuture, eyebrow: "TOMORROW", title: "Ready for tomorrow",
                             detail: model.readiness.cells.isEmpty ? nil : model.readiness.text, current: false))

        return entries.enumerated().map { idx, e in
            let n = idx + 1
            var label = "\(n). \(e.eyebrow.capitalizedFirstOnlyIfAllCaps). \(e.title)."
            if e.id == "tomorrow" {
                if !model.readiness.cells.isEmpty { label += " \(model.readiness.accessibilityLabel)." }
            } else if let d = e.detail {
                label += " \(d)"
            }
            return TodayListRow(id: e.id, number: n, eyebrow: e.eyebrow, title: e.title, detail: e.detail,
                                isCurrent: e.current, accessibilityLabel: label)
        }
    }
}

extension String {
    /// "NOW · UNTIL 6:45 PM" → "Now · until 6:45 PM" for VoiceOver (caps are read letter by
    /// letter on some voices). Leaves mixed-case strings alone.
    var capitalizedFirstOnlyIfAllCaps: String {
        guard self == uppercased(), contains(where: \.isLetter) else { return self }
        let lower = lowercased()
            .replacingOccurrences(of: " am", with: " AM")
            .replacingOccurrences(of: " pm", with: " PM")
        return lower.prefix(1).uppercased() + lower.dropFirst()
    }
}
