// Direction 2 · Plan tab ("planning on the dial", Figma page 06 frames D2 · 2a–2i): the pure
// view model. No SwiftUI, no AlarmKit. The Plan views only draw what this returns and hand every
// change back through the EXISTING engine API (`AlarmEngine.upsert / delete / setEnabled /
// setManualBedtime`), so scheduling, the Reconciler and its safeguards stay exactly as they are.
//
// What a "commitment" is in v1.2 (audit, 4 Dec 2026):
//  - The only stored commitment is `WakeSchedule` (Shared/Core/WakeModels.swift):
//      Wake       = kind .wake, endMode .wake (I'M UP on the iPhone)
//      Desk Lock  = endMode .desk (proof at the paired Mac); kind .work by default
//      Work Lock  = kind .work, endMode .wake ("I'M HERE" on the iPhone)
//      Sleep      = the `bedtime` of a Wake schedule (recommended = wake − target, or manual)
//  - Wind down is a global setting (reminders before bedtime), not a commitment.
//  - Focus / Creator / Custom windows have no store and no executor yet. They exist here so the
//    pure rules (precedence, conflicts, nesting, skip allowances) are designed and tested, but the
//    UI only offers them with `UIFlags.focusCommitments` / `UIFlags.creatorWindows` ON, and even
//    then never as operational.
import Foundation

// MARK: - Types

/// Every commitment type the Plan can draw. Only the alarm-backed ones and Sleep function in v1.2.
public enum PlanCommitmentType: String, Codable, Sendable, CaseIterable {
    case wake
    case deskLock
    case workLock
    case sleep
    case focus
    case creator
    case custom

    public var title: String {
        switch self {
        case .wake: return "Wake"
        case .deskLock: return "Desk Lock"
        case .workLock: return "Work Lock"
        case .sleep: return "Sleep"
        case .focus: return "Deep Work"
        case .creator: return "Creator window"
        case .custom: return "Custom"
        }
    }

    public var dialKind: DialItemKind {
        switch self {
        case .wake: return .wake
        case .deskLock, .workLock: return .desk
        case .sleep: return .sleep
        case .focus: return .focus
        case .creator: return .creator
        case .custom: return .custom
        }
    }

    /// Stored as a `WakeSchedule` and armed by the existing alarm engine.
    public var isAlarmBacked: Bool { self == .wake || self == .deskLock || self == .workLock }

    /// Works in v1.2 (has a store and an executor).
    public var functionsInV12: Bool { isAlarmBacked || self == .sleep }

    /// ARCHITECTURE §2.2 "Rest day": Desk / Focus / Creator (and Work Lock, a work session) pause;
    /// Sleep and Wake stay.
    public var respectsRestDays: Bool {
        switch self {
        case .wake, .sleep: return false
        case .deskLock, .workLock, .focus, .creator, .custom: return true
        }
    }

    /// Precedence rung 4 ("most restrictive type at equal strictness"): Desk/Focus > Creator > Custom.
    /// Defined by type, never by counting apps (selection tokens are opaque).
    public var restrictiveness: Int {
        switch self {
        case .deskLock, .workLock, .focus: return 3
        case .creator: return 2
        case .custom: return 1
        case .wake, .sleep: return 0
        }
    }

    /// A window that can hold a nested exception (ARCHITECTURE A2: a Creator window inside Work).
    public var canHoldNestedException: Bool { self == .focus || self == .custom }
    /// A type that can be added as a nested exception inside a window.
    public var canBeNestedException: Bool { self == .creator }
}

/// Which types the create flow may offer. Flags OFF (v1.2): Wake, Desk Lock, Work Lock, Sleep.
public struct PlanFeatureGate: Equatable, Sendable {
    public var focusCommitments: Bool
    public var creatorWindows: Bool
    /// One-day skips / rest days for REPEATING alarms need an additive engine API (ARCHITECTURE
    /// §3.2). OFF until the owner approves it; see PlanExceptions.swift.
    public var oneDaySkips: Bool

    public init(focusCommitments: Bool = false, creatorWindows: Bool = false, oneDaySkips: Bool = false) {
        self.focusCommitments = focusCommitments
        self.creatorWindows = creatorWindows
        self.oneDaySkips = oneDaySkips
    }

    public func isOffered(_ type: PlanCommitmentType) -> Bool {
        switch type {
        case .wake, .deskLock, .workLock, .sleep: return true
        case .focus, .custom: return focusCommitments
        case .creator: return creatorWindows
        }
    }

    /// In the order the create sheet lists them.
    public var creatableTypes: [PlanCommitmentType] { PlanCommitmentType.allCases.filter(isOffered) }
}

// MARK: - Commitment (one row / one arc)

/// One commitment as the Plan shows it for one day.
public struct PlanCommitment: Equatable, Sendable, Identifiable {
    /// The schedule's UUID string; "sleep-<uuid>" for the sleep band of a wake-up.
    public var id: String
    /// The backing `WakeSchedule` (nil for flagged window types, which have no store yet).
    public var scheduleID: UUID?
    public var type: PlanCommitmentType
    public var title: String
    public var startMinute: Int
    public var durationMinutes: Int
    public var days: Set<Weekday>
    public var oneOffDay: DayStamp?
    /// Alarm-backed commitments have no strictness in v1.2 (nil).
    public var strictness: Strictness?
    public var isEnabled: Bool
    /// A sequence of this commitment is running or ringing now (`AlarmEngine.isLocked`): its handles
    /// can't be dragged until it ends (the engine would refuse dismissal / mode changes anyway).
    public var isLocked: Bool
    /// Nested exception: the parent commitment's id (A2, one level deep).
    public var parentID: String?
    /// Final precedence tie-break (rung 6).
    public var editedAt: Date?
    /// Sleep only: the bedtime follows wake − target (true) or is the person's own (false).
    public var followsRecommendedBedtime: Bool

    public init(id: String, scheduleID: UUID? = nil, type: PlanCommitmentType, title: String,
                startMinute: Int, durationMinutes: Int, days: Set<Weekday> = [], oneOffDay: DayStamp? = nil,
                strictness: Strictness? = nil, isEnabled: Bool = true, isLocked: Bool = false,
                parentID: String? = nil, editedAt: Date? = nil, followsRecommendedBedtime: Bool = false) {
        self.id = id
        self.scheduleID = scheduleID
        self.type = type
        self.title = title
        self.startMinute = DayDialModel.normalized(startMinute)
        self.durationMinutes = min(max(durationMinutes, 1), DayDialModel.minutesPerDay)
        self.days = days
        self.oneOffDay = oneOffDay
        self.strictness = strictness
        self.isEnabled = isEnabled
        self.isLocked = isLocked
        self.parentID = parentID
        self.editedAt = editedAt
        self.followsRecommendedBedtime = followsRecommendedBedtime
    }

    public var endMinute: Int { DayDialModel.normalized(startMinute + durationMinutes) }
    public var isOneOff: Bool { days.isEmpty }
    public var repeatDescription: String { Weekday.describe(days) }

    /// Which handles the dial offers (Plan 2a: "drag the arc to move it, drag an end to resize").
    ///  - Alarm-backed: move only. The sequence length is the GLOBAL setting (Settings › Alarm),
    ///    per-commitment durations would change the alarm budget maths (ARCHITECTURE §3.1).
    ///  - Sleep: the moon (bedtime, `.start`) and the sun (wake, `.end`).
    ///  - Windows: both ends and the middle.
    ///  - Nothing while locked (running / ringing).
    public var handles: [DialDrag.Handle] {
        if isLocked { return [] }
        switch type {
        case .wake, .deskLock, .workLock: return [.move]
        case .sleep: return [.start, .end]
        case .focus, .creator, .custom: return [.start, .end, .move]
        }
    }

    public var dialItem: DialItem {
        DialItem(id: id, title: title, kind: type.dialKind, startMinute: startMinute,
                 durationMinutes: durationMinutes, parentID: parentID)
    }

    /// The commitment with a dragged item's times.
    public func with(_ item: DialItem) -> PlanCommitment {
        var c = self
        c.startMinute = item.startMinute
        c.durationMinutes = item.durationMinutes
        return c
    }
}

// MARK: - Day selection

/// Plan's segmented control (Figma 2a–2c): Today | Tomorrow | Week.
public enum PlanDaySelection: String, Sendable, CaseIterable {
    case today
    case tomorrow
    case week

    public var title: String {
        switch self {
        case .today: return "Today"
        case .tomorrow: return "Tomorrow"
        case .week: return "Week"
        }
    }
}

// MARK: - Builder (WakeSchedule → commitments for a day)

public enum PlanBuilder {
    /// The title the Plan shows for a schedule: its label, else the type name.
    public static func type(of s: WakeSchedule) -> PlanCommitmentType {
        if s.isDesk { return .deskLock }
        return s.kind == .work ? .workLock : .wake
    }

    public static func title(of s: WakeSchedule) -> String {
        let label = s.label.trimmingCharacters(in: .whitespacesAndNewlines)
        return label.isEmpty ? type(of: s).title : label
    }

    /// The schedule falls on `day` (same rule as `Planner`: repeat weekday or the one-off day).
    public static func occurs(_ s: WakeSchedule, on day: DayStamp, calendar: Calendar) -> Bool {
        if s.isOneOff { return s.oneOffDay == day }
        guard let date = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)),
              let wd = Weekday(rawValue: calendar.component(.weekday, from: date)) else { return false }
        return s.days.contains(wd)
    }

    /// Every commitment (enabled or not), for the list, independent of the day.
    public static func allCommitments(schedules: [WakeSchedule], sequenceMinutes: Int,
                                      lockedIDs: Set<UUID> = []) -> [PlanCommitment] {
        schedules.map { commitment(for: $0, sequenceMinutes: sequenceMinutes, locked: lockedIDs.contains($0.id)) }
            .sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
    }

    public static func commitment(for s: WakeSchedule, sequenceMinutes: Int, locked: Bool) -> PlanCommitment {
        PlanCommitment(id: s.id.uuidString, scheduleID: s.id, type: type(of: s), title: title(of: s),
                       startMinute: s.hour * 60 + s.minute, durationMinutes: max(sequenceMinutes, 1),
                       days: s.days, oneOffDay: s.oneOffDay, isEnabled: s.isEnabled, isLocked: locked)
    }

    /// The commitments ON `day`: enabled alarm schedules that occur that day, plus the sleep band
    /// that ends that morning (bedtime the evening before → the earliest wake-up of the day with a
    /// sleep schedule). Sorted by start.
    public static func commitments(on day: DayStamp, schedules: [WakeSchedule], sequenceMinutes: Int,
                                   sleepTargetMinutes: Int, lockedIDs: Set<UUID> = [],
                                   calendar: Calendar) -> [PlanCommitment] {
        let todays = schedules.filter { $0.isEnabled && occurs($0, on: day, calendar: calendar) }
        var out = todays.map { commitment(for: $0, sequenceMinutes: sequenceMinutes, locked: lockedIDs.contains($0.id)) }
        if let sleep = sleepBand(for: todays, sleepTargetMinutes: sleepTargetMinutes, lockedIDs: lockedIDs) {
            out.append(sleep)
        }
        return out.sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
    }

    /// The sleep band for the earliest wake-up (kind .wake) that has a sleep schedule.
    public static func sleepBand(for schedules: [WakeSchedule], sleepTargetMinutes: Int,
                                 lockedIDs: Set<UUID> = []) -> PlanCommitment? {
        let wakes = schedules.filter { $0.isEnabled && $0.kind == .wake && $0.effectiveBedtime(targetMinutes: sleepTargetMinutes) != nil }
            .sorted { ($0.hour, $0.minute, $0.id.uuidString) < ($1.hour, $1.minute, $1.id.uuidString) }
        guard let w = wakes.first, let bed = w.effectiveBedtime(targetMinutes: sleepTargetMinutes) else { return nil }
        var span = bed.minutes(until: w.time)
        if span == 0 { span = DayDialModel.minutesPerDay }
        return PlanCommitment(id: "sleep-" + w.id.uuidString, scheduleID: w.id, type: .sleep, title: "Sleep",
                              startMinute: bed.minutes, durationMinutes: span, days: w.days, oneOffDay: w.oneOffDay,
                              isEnabled: true, isLocked: lockedIDs.contains(w.id),
                              followsRecommendedBedtime: w.effectiveBedtimeMode == .recommended)
    }

    /// Dial model for a day. `nowMinute` nil (Tomorrow, Week) draws no now hand.
    public static func dial(_ commitments: [PlanCommitment], nowMinute: Int?) -> DayDialModel {
        DayDialModel(items: commitments.map(\.dialItem), nowMinute: nowMinute ?? 0)
    }

    /// The day `offset` days after `now` (0 = today).
    public static func day(offset: Int, from now: Date, calendar: Calendar) -> DayStamp {
        let d = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: now)) ?? now
        return DayStamp(d, calendar: calendar)
    }

    /// Monday-first week containing `now` (Figma 2c lists Mon 7 … Sun 13).
    public static func week(containing now: Date, calendar: Calendar) -> [DayStamp] {
        let today = calendar.startOfDay(for: now)
        let wd = Weekday(rawValue: calendar.component(.weekday, from: today)) ?? .monday
        let monday = calendar.date(byAdding: .day, value: -wd.mondayFirstIndex, to: today) ?? today
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }.map { DayStamp($0, calendar: calendar) }
    }
}

// MARK: - Week rows (Figma 2c)

public struct PlanWeekRow: Equatable, Sendable, Identifiable {
    public var day: DayStamp
    /// "Tue 8 · today", "Sat 12 · rest".
    public var title: String
    /// "Wake 4:00 · 6 commitments", "Nothing planned".
    public var detail: String
    public var isToday: Bool
    public var isRestDay: Bool
    /// Items for the mini dial.
    public var items: [DialItem]
    public var accessibilityLabel: String
    public var id: DayStamp { day }
}

public enum PlanWeek {
    public static func rows(week: [DayStamp], today: DayStamp, schedules: [WakeSchedule], sequenceMinutes: Int,
                            sleepTargetMinutes: Int, restDays: Set<DayStamp> = [], calendar: Calendar,
                            style: D2Format.ClockStyle) -> [PlanWeekRow] {
        week.map { day in
            let cs = PlanBuilder.commitments(on: day, schedules: schedules, sequenceMinutes: sequenceMinutes,
                                             sleepTargetMinutes: sleepTargetMinutes, calendar: calendar)
            let date = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? Date()
            let wd = Weekday(rawValue: calendar.component(.weekday, from: date)) ?? .monday
            let isToday = day == today
            let isRest = restDays.contains(day)
            var title = "\(wd.shortName) \(day.day)"
            if isToday { title += D2Format.separator + "today" }
            if isRest { title += D2Format.separator + "rest" }
            let detail = summary(cs, style: style)
            let long = longName(wd)
            var label = "\(long) \(day.day)"
            if isToday { label += ", today" }
            if isRest { label += ", rest day" }
            label += ". " + detail + "."
            return PlanWeekRow(day: day, title: title, detail: detail, isToday: isToday, isRestDay: isRest,
                               items: cs.map(\.dialItem), accessibilityLabel: label)
        }
    }

    /// "Wake 4:00 · 6 commitments", "Wake 4:00 · bedtime 9:30 PM" (one other), "Nothing planned".
    public static func summary(_ cs: [PlanCommitment], style: D2Format.ClockStyle) -> String {
        let counted = cs.filter { $0.type != .sleep }
        guard !counted.isEmpty else { return "Nothing planned" }
        var parts: [String] = []
        if let wake = counted.first(where: { $0.type == .wake }) {
            parts.append("Wake " + D2Format.time(minuteOfDay: wake.startMinute, style: style, meridiem: false))
        }
        let n = counted.count
        if n == 1, let only = counted.first, only.type != .wake {
            parts.append(only.title + " " + D2Format.time(minuteOfDay: only.startMinute, style: style, meridiem: false))
        } else if n > 1 || parts.isEmpty {
            parts.append(n == 1 ? "1 commitment" : "\(n) commitments")
        } else if let sleep = cs.first(where: { $0.type == .sleep }) {
            parts.append("bedtime " + D2Format.time(minuteOfDay: sleep.startMinute, style: style))
        }
        return parts.joined(separator: D2Format.separator)
    }

    static func longName(_ wd: Weekday) -> String {
        ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"][wd.rawValue - 1]
    }
}

// MARK: - Ordered list fallback (accessibility sizes / VoiceOver)

/// One row of the Plan's ordered list, used instead of the dial at accessibility text sizes or
/// with VoiceOver (`DialListModel.prefersList`). VoiceOver can nudge an editable row by 5 min with
/// the adjustable action (swipe up / down) and open it with a double tap.
public struct PlanListRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var time: String
    public var title: String
    public var detail: String
    public var trailing: String?
    public var isAdjustable: Bool
    public var accessibilityLabel: String
}

public enum PlanListModel {
    public static func rows(_ cs: [PlanCommitment], style: D2Format.ClockStyle) -> [PlanListRow] {
        cs.sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }.map { c in
            let start = D2Format.time(minuteOfDay: c.startMinute, style: style)
            let end = D2Format.time(minuteOfDay: c.endMinute, style: style)
            let detail: String
            let time: String
            switch c.type {
            case .wake, .deskLock, .workLock:
                time = start
                detail = [c.type == .wake && c.title != c.type.title ? c.type.title : nil,
                          c.repeatDescription].compactMap { $0 }.joined(separator: D2Format.separator)
            default:
                time = start
                detail = ["\(start)–\(end)", D2Format.duration(minutes: c.durationMinutes), c.strictness?.title]
                    .compactMap { $0 }.joined(separator: D2Format.separator)
            }
            let trailing: String? = !c.isEnabled ? "Off" : (c.isLocked ? "Running" : nil)
            var label = "\(c.title). \(c.type == .sleep ? "Bedtime \(start), wake \(end)" : start). "
            if c.type != .sleep { label += c.repeatDescription + ". " }
            if let trailing { label += trailing + ". " }
            return PlanListRow(id: c.id, time: time, title: c.title, detail: detail, trailing: trailing,
                               isAdjustable: c.handles.contains(.move), accessibilityLabel: label.trimmingCharacters(in: .whitespaces))
        }
    }

    /// The VoiceOver adjustable action: move a commitment 5 min later (+1) or earlier (−1).
    public static func nudge(_ c: PlanCommitment, steps: Int) -> PlanCommitment? {
        guard c.handles.contains(.move) else { return nil }
        let moved = DialDrag.apply(c.dialItem, handle: .move,
                                   toMinute: Double(c.startMinute + steps * DayDialModel.snapStepMinutes))
        return c.with(moved)
    }
}
