// Direction 2 Progress (Figma page 06: 5a Week 55:803, 5b Month 55:933, 5c Week SE 55:1112;
// D1 P1–P3 54:3609 … reused per the shared-screens board 55:4954). Pure, Linux-testable.
//
// Built ONLY from the existing v1.2 evidence ledger (`AttendanceRecord`, Shared/Core/DeskLock.swift)
// and the existing streak rules (`Adherence`, Shared/Core/Adherence.swift), which are reused
// unchanged. Evidence taxonomy (ARCHITECTURE §7 on strategy/lock-in):
//  - OBSERVED: the system recorded it. I'M UP hold (wake), Mac code / QR / LAN presence / intent
//    or I'M HERE (Desk / Work Lock), Apple Health sleep start (bedtime), a sequence that ran out
//    (missed), an emergency override.
//  - CONFIRMED BY YOU: the person said so. Only the bedtime check-ins saved by builds before the
//    v1.2 Home (`Method.checkIn`) — they still decode and count as they were recorded.
//  - SCHEDULED: derived from the plan. The sleep-opportunity band on the dials, protected focus
//    time (only with `UIFlags.focusCommitments`). Never "slept", never "worked".
//  - NOT VERIFIED: a bedtime with no Health data. Never kept, never missed, never breaks a streak.
//
// Counting rule (one rule everywhere, so the numbers add up): a commitment is RESOLVED when it was
// kept, missed or ended with an emergency. "k of n kept" = kept ÷ resolved; not-verified nights
// are listed but left out. Per-day counts sum to the week's per-type rows, which sum to the
// week's total.
import Foundation

// MARK: - Evidence and marks

public enum ProgressEvidence: String, Equatable, Sendable {
    case observed
    case userConfirmed
    case scheduled
    case notVerified

    /// Short label shown next to a figure.
    public var label: String {
        switch self {
        case .observed: return "observed"
        case .userConfirmed: return "confirmed by you"
        case .scheduled: return "scheduled"
        case .notVerified: return "not verified"
        }
    }
}

/// How a commitment is drawn on a day dial (monochrome; never colour alone).
public enum ProgressMarkStyle: String, Equatable, Sendable, CaseIterable {
    /// Solid fill: kept, observed.
    case kept
    /// Outline: kept, confirmed by you.
    case confirmed
    /// Dashed outline: missed.
    case missed
    /// Half tone: ended with an emergency (recorded, never counted as kept).
    case emergency
    /// Small dot: bedtime not verified (no Health data).
    case notVerified

    /// Legend text (Figma 5a "Dial legend" 68:6336).
    public var legend: String {
        switch self {
        case .kept: return "Fill · kept"
        case .confirmed: return "Outline · you confirmed"
        case .missed: return "Dashed · missed"
        case .emergency: return "Half tone · emergency"
        case .notVerified: return "Dot · not verified"
        }
    }

    public var word: String {
        switch self {
        case .kept, .confirmed: return "kept"
        case .missed: return "missed"
        case .emergency: return "emergency"
        case .notVerified: return "not verified"
        }
    }
}

public struct ProgressMark: Equatable, Sendable, Identifiable {
    public var id: String
    public var category: AdherenceCategory
    public var style: ProgressMarkStyle
    public var evidence: ProgressEvidence
    /// Ring position, minutes from local midnight (0..<1440). Time runs clockwise from the top.
    public var startMinute: Int
    /// Drawn end (> startMinute; may pass 1440, the view wraps it). Spans are widened to
    /// `ProgressModel.minimumMarkMinutes` so the fill / outline / dash stays legible.
    public var endMinute: Int
    public var scheduledStart: Date
    public var endedAt: Date?
    /// "Wake 4:01 AM, kept, observed."
    public var accessibilityLabel: String
}

/// The scheduled sleep-opportunity band (bedtime → wake), in ring minutes.
public struct ProgressBand: Equatable, Sendable {
    public var startMinute: Int
    public var endMinute: Int
}

// MARK: - Day

public struct ProgressDay: Equatable, Sendable, Identifiable {
    public var day: DayStamp
    public var isToday: Bool
    public var marks: [ProgressMark]
    public var bands: [ProgressBand]
    public var kept: Int
    public var missed: Int
    public var emergencies: Int
    public var notVerified: Int
    /// kept + missed + emergencies.
    public var resolved: Int { kept + missed + emergencies }
    /// "Wed 2"
    public var shortTitle: String
    /// "Wednesday 2 December"
    public var longTitle: String
    /// "2 of 3 kept" · "2 of 2 so far" · "Nothing recorded" · "Nothing yet" · "Not verified"
    public var countLabel: String
    /// "+1 not verified", shown only next to a count.
    public var secondaryLabel: String?
    public var accessibilityLabel: String
    public var id: DayStamp { day }

    public func keptCount(_ c: AdherenceCategory) -> Int { marks.filter { $0.category == c && ($0.style == .kept || $0.style == .confirmed) }.count }
    public func resolvedCount(_ c: AdherenceCategory) -> Int { marks.filter { $0.category == c && $0.style != .notVerified }.count }
}

// MARK: - Rows

public struct ProgressRow: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    /// Evidence line under the title ("observed · I'M UP hold").
    public var detail: String
    /// Tabular value ("6 / 7", "90%", "14h 40m").
    public var value: String
    public var evidence: ProgressEvidence
    public var accessibilityLabel: String
}

/// One missed or emergency commitment, listed as a fact (no judgement).
public struct ProgressException: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var detail: String
}

// MARK: - Week

public struct ProgressWeek: Equatable, Sendable {
    /// Seven days, oldest first, ending today.
    public var days: [ProgressDay]
    /// "LAST 7 DAYS · 2–8 DEC"
    public var rangeLabel: String
    public var rows: [ProgressRow]
    public var exceptions: [ProgressException]
    public var kept: Int
    public var resolved: Int
    public var notVerified: Int
    /// "28 of 31 kept this week. Next: 4:00 AM." / "No commitments recorded this week."
    public var footer: String
    /// No record at all in the ledger (new user).
    public var isEmpty: Bool
}

// MARK: - Month

public enum ProgressHeatLevel: Int, Equatable, Sendable, CaseIterable {
    /// Something resolved, none kept.
    case noneKept = 0
    /// Under half kept.
    case fewKept
    /// Half or more kept.
    case mostKept
    /// All kept.
    case allKept

    /// Opacity steps of the single tone (Figma 5b "Kept ratio" cells; D1 P3 one tone, no scale).
    public var opacity: Double {
        switch self {
        case .noneKept: return 0.12
        case .fewKept: return 0.32
        case .mostKept: return 0.58
        case .allKept: return 0.9
        }
    }

    /// Text on the cell must flip to the inverse colour from this level up.
    public var isDark: Bool { self == .mostKept || self == .allKept }

    public static func level(kept: Int, resolved: Int) -> ProgressHeatLevel? {
        guard resolved > 0 else { return nil }
        if kept == resolved { return .allKept }
        if kept == 0 { return .noneKept }
        return kept * 2 >= resolved ? .mostKept : .fewKept
    }
}

public struct ProgressMonthCell: Equatable, Sendable, Identifiable {
    /// nil = a leading blank before the 1st.
    public var day: DayStamp?
    public var index: Int
    /// nil = nothing resolved (nothing recorded, not verified only, or upcoming).
    public var level: ProgressHeatLevel?
    /// A missed or emergency commitment that day (small marker; not colour alone).
    public var hasException: Bool
    public var isToday: Bool
    public var isFuture: Bool
    public var accessibilityLabel: String
    public var id: Int { index }
}

public struct ProgressStreak: Equatable, Sendable, Identifiable {
    public var category: AdherenceCategory
    public var current: Int
    public var longest: Int
    public var title: String
    /// "3 mornings" / "1 night"
    public var value: String
    public var detail: String
    public var id: String { category.rawValue }
}

public struct ProgressMonth: Equatable, Sendable {
    public var year: Int
    public var month: Int
    /// "December 2026"
    public var title: String
    /// Very short weekday headers in the calendar's first-weekday order ("M T W T F S S").
    public var weekdayHeaders: [String]
    public var cells: [ProgressMonthCell]
    public var rows: [ProgressRow]
    public var streaks: [ProgressStreak]
    /// "Wake streak reset. The next one counts." (GUIDANCE 5.14) or nil.
    public var streakNote: String?
    public var kept: Int
    public var resolved: Int
    public var canGoBack: Bool
    public var canGoForward: Bool
    public var isEmpty: Bool
}

/// What the plan says exists, so a new user sees honest empty rows rather than nothing.
public struct ProgressContext: Equatable, Sendable {
    public var hasWakeSchedules: Bool
    public var hasSleepSchedules: Bool
    public var hasDeskSchedules: Bool
    /// Apple Health sleep reading is on (`HealthSleep.isEnabled`). Off → bedtime can only be
    /// "not verified" and the GUIDANCE 5.16 note shows.
    public var healthEnabled: Bool
    /// `UIFlags.focusCommitments`. Off → no focus rows at all.
    public var focusEnabled: Bool
    /// Protected focus minutes (scheduled restriction time). No engine source in v1.2: nil.
    public var protectedFocusMinutes: Int?
    /// Next wake / Desk start (`engine.nextOccurrence(now:)`), for "Next: 4:00 AM."
    public var nextCommitment: Date?

    public init(hasWakeSchedules: Bool = false, hasSleepSchedules: Bool = false, hasDeskSchedules: Bool = false,
                healthEnabled: Bool = false, focusEnabled: Bool = false, protectedFocusMinutes: Int? = nil,
                nextCommitment: Date? = nil) {
        self.hasWakeSchedules = hasWakeSchedules; self.hasSleepSchedules = hasSleepSchedules
        self.hasDeskSchedules = hasDeskSchedules; self.healthEnabled = healthEnabled
        self.focusEnabled = focusEnabled; self.protectedFocusMinutes = protectedFocusMinutes
        self.nextCommitment = nextCommitment
    }
}

// MARK: - Builder

public enum ProgressModel {
    /// Shortest span drawn on a 80-pt dial so fill / outline / dash stay distinguishable.
    public static let minimumMarkMinutes = 40
    /// Longest span drawn for a wake / Desk sequence (start → end of the sequence).
    public static let maximumMarkMinutes = 90

    /// Health note (GUIDANCE 5.16, verbatim).
    public static let healthOffNote = "Bedtime shows as scheduled only. Health access is off."
    /// "How we measure" lines (ARCHITECTURE §7).
    public static let evidenceExplainer: [(title: String, text: String)] = [
        ("Observed", "WakeLock recorded it: your I'M UP hold, a code or presence from your Mac, Apple Health sleep data, an emergency."),
        ("Confirmed by you", "You said so. Only bedtime check-ins saved by earlier versions."),
        ("Scheduled", "From your plan, not measured. The band on each dial is your sleep opportunity, not sleep."),
        ("Not verified", "A bedtime with no Health data. Never kept, never missed, never breaks a streak."),
    ]

    // MARK: Evidence of one record

    /// Records that count: planned skips and rest days (D2, `UIFlags.oneDaySkips`) are neutral,
    /// so they are left out of marks, kept / resolved counts and the adherence ratio.
    public static func countable(_ rs: [AttendanceRecord]) -> [AttendanceRecord] {
        rs.filter { !$0.outcome.isPlannedException }
    }

    public static func evidence(of r: AttendanceRecord) -> ProgressEvidence {
        if r.outcome == .unverified { return .notVerified }
        if r.category == .bedtime && r.method == .checkIn { return .userConfirmed }
        return .observed
    }

    public static func style(of r: AttendanceRecord) -> ProgressMarkStyle {
        switch r.outcome {
        case .atDesk: return evidence(of: r) == .userConfirmed ? .confirmed : .kept
        case .missed: return .missed
        case .override: return .emergency
        // Planned skips / rest days are filtered out before marks are drawn (`countable`); this
        // case only keeps the switch exhaustive.
        case .unverified, .skipped, .rest: return .notVerified
        }
    }

    /// "Wake", "Bedtime", "Desk".
    public static func title(_ c: AdherenceCategory) -> String {
        switch c {
        case .wake: return "Wake"
        case .bedtime: return "Bedtime"
        case .work: return "Desk"
        }
    }

    // MARK: Day

    public static func day(_ stamp: DayStamp, records: [AttendanceRecord], allRecords: [AttendanceRecord],
                           today: DayStamp, calendar: Calendar, style clock: D2Format.ClockStyle) -> ProgressDay {
        let planned = records.filter { $0.outcome.isPlannedException }
        let records = countable(records)
        let sorted = records.sorted { ($0.scheduledStart, $0.sessionKey) < ($1.scheduledStart, $1.sessionKey) }
        let marks = sorted.map { mark(for: $0, calendar: calendar, style: clock) }
        let kept = marks.filter { $0.style == .kept || $0.style == .confirmed }.count
        let missed = marks.filter { $0.style == .missed }.count
        let emergencies = marks.filter { $0.style == .emergency }.count
        let notVerified = marks.filter { $0.style == .notVerified }.count
        let resolved = kept + missed + emergencies
        let isToday = stamp == today

        let count: String
        var secondary: String?
        if resolved == 0 {
            if notVerified > 0 { count = "Not verified" }
            else if !planned.isEmpty { count = planned.contains { $0.outcome == .rest } ? "Rest day" : "Skipped" }
            else { count = isToday ? "Nothing yet" : "Nothing recorded" }
        } else {
            count = "\(kept) of \(resolved) " + (isToday ? "so far" : "kept")
            if notVerified > 0 { secondary = "+\(notVerified) not verified" }
        }
        let long = longTitle(stamp, calendar: calendar)
        var a11y = (isToday ? "Today, " : "") + long + ". " + count + "."
        if let s = secondary { a11y += " " + s + "." }
        for m in marks { a11y += " " + m.accessibilityLabel }

        return ProgressDay(day: stamp, isToday: isToday, marks: marks,
                           bands: bands(for: stamp, allRecords: allRecords, calendar: calendar),
                           kept: kept, missed: missed, emergencies: emergencies, notVerified: notVerified,
                           shortTitle: shortTitle(stamp, calendar: calendar), longTitle: long,
                           countLabel: count, secondaryLabel: secondary, accessibilityLabel: a11y)
    }

    static func mark(for r: AttendanceRecord, calendar: Calendar, style clock: D2Format.ClockStyle) -> ProgressMark {
        let st = style(of: r)
        let ev = evidence(of: r)
        let start = D2Format.minuteOfDay(r.scheduledStart, calendar: calendar)
        var span = minimumMarkMinutes
        if r.category != .bedtime, let e = r.endedAt {
            span = min(max(Int(e.timeIntervalSince(r.scheduledStart) / 60), minimumMarkMinutes), maximumMarkMinutes)
        }
        // The time a person reads: when it was kept (I'M UP, Mac, Health) or when it was due.
        let shown: Date = (r.outcome == .atDesk ? r.endedAt : nil) ?? r.scheduledStart
        let time = D2Format.time(shown, calendar: calendar, style: clock)
        var label = "\(title(r.category)) \(time), \(st.word)"
        if ev == .observed || ev == .userConfirmed { label += ", \(ev.label)" }
        label += "."
        return ProgressMark(id: r.sessionKey, category: r.category, style: st, evidence: ev,
                            startMinute: start, endMinute: start + span, scheduledStart: r.scheduledStart,
                            endedAt: r.endedAt, accessibilityLabel: label)
    }

    /// Scheduled sleep-opportunity band on a day's ring, from the RECORDED bedtimes and wakes:
    /// last evening's bedtime → this morning's wake, and tonight's bedtime → midnight when the
    /// next morning has a wake record. Text: "sleep opportunity" (never "sleep").
    static func bands(for stamp: DayStamp, allRecords: [AttendanceRecord], calendar: Calendar) -> [ProgressBand] {
        guard let date = date(stamp, calendar),
              let prev = calendar.date(byAdding: .day, value: -1, to: date),
              let next = calendar.date(byAdding: .day, value: 1, to: date) else { return [] }
        let prevStamp = DayStamp(prev, calendar: calendar), nextStamp = DayStamp(next, calendar: calendar)
        func bed(_ d: DayStamp) -> AttendanceRecord? {
            allRecords.filter { $0.category == .bedtime && Adherence.day(of: $0, calendar: calendar) == d }
                .min { $0.scheduledStart < $1.scheduledStart }
        }
        func wake(_ d: DayStamp) -> AttendanceRecord? {
            allRecords.filter { $0.category == .wake && Adherence.day(of: $0, calendar: calendar) == d }
                .min { $0.scheduledStart < $1.scheduledStart }
        }
        var out: [ProgressBand] = []
        if let w = wake(stamp), let b = bed(prevStamp), b.scheduledStart < w.scheduledStart,
           w.scheduledStart.timeIntervalSince(b.scheduledStart) < 16 * 3600 {
            let start = DayStamp(b.scheduledStart, calendar: calendar) == stamp ? D2Format.minuteOfDay(b.scheduledStart, calendar: calendar) : 0
            let end = D2Format.minuteOfDay(w.scheduledStart, calendar: calendar)
            if end > start { out.append(ProgressBand(startMinute: start, endMinute: end)) }
        }
        if let b = bed(stamp), DayStamp(b.scheduledStart, calendar: calendar) == stamp, let w = wake(nextStamp),
           w.scheduledStart.timeIntervalSince(b.scheduledStart) < 16 * 3600, w.scheduledStart > b.scheduledStart {
            out.append(ProgressBand(startMinute: D2Format.minuteOfDay(b.scheduledStart, calendar: calendar), endMinute: 1440))
        }
        return out
    }

    // MARK: Week

    public static func week(records: [AttendanceRecord], now: Date, calendar: Calendar,
                            style clock: D2Format.ClockStyle, context: ProgressContext) -> ProgressWeek {
        let today = DayStamp(now, calendar: calendar)
        let stamps = (0..<7).reversed().compactMap { back -> DayStamp? in
            calendar.date(byAdding: .day, value: -back, to: now).map { DayStamp($0, calendar: calendar) }
        }
        let byDay = Dictionary(grouping: records, by: { Adherence.day(of: $0, calendar: calendar) })
        let days = stamps.map { day($0, records: byDay[$0] ?? [], allRecords: records, today: today, calendar: calendar, style: clock) }
        let inWeek = countable(days.flatMap { d in (byDay[d.day] ?? []) })
        let rows = metricRows(inWeek, context: context, perPeriod: "week", slashed: true)
        let kept = days.reduce(0) { $0 + $1.kept }
        let resolved = days.reduce(0) { $0 + $1.resolved }
        var footer = resolved > 0 ? "\(kept) of \(resolved) kept this week." : "No commitments resolved this week."
        if let n = context.nextCommitment, n > now { footer += " Next: " + nextText(n, now: now, calendar: calendar, style: clock) + "." }
        let exceptions = days.flatMap { d in
            d.marks.filter { $0.style == .missed || $0.style == .emergency }.map { exception($0, day: d, calendar: calendar, style: clock) }
        }
        return ProgressWeek(days: days, rangeLabel: rangeLabel(stamps, calendar: calendar), rows: rows,
                            exceptions: exceptions, kept: kept, resolved: resolved,
                            notVerified: days.reduce(0) { $0 + $1.notVerified }, footer: footer,
                            isEmpty: records.isEmpty)
    }

    static func exception(_ m: ProgressMark, day: ProgressDay, calendar: Calendar, style clock: D2Format.ClockStyle) -> ProgressException {
        let time = D2Format.time(m.scheduledStart, calendar: calendar, style: clock)
        let detail: String
        switch (m.style, m.category) {
        case (.emergency, _): return ProgressException(id: m.id, title: "\(day.shortTitle) · \(title(m.category)) \(time) · emergency",
                                                       detail: "Recorded as an emergency. Never counted as kept.")
        case (_, .bedtime):
            detail = m.evidence == .userConfirmed ? "Your check-in was after bedtime + 15 min."
                : "Apple Health shows bed after bedtime + 15 min."
        case (_, .wake): detail = "The alarm ran out with no I'M UP hold."
        case (_, .work): detail = "The session ran out with no confirmation."
        }
        return ProgressException(id: m.id, title: "\(day.shortTitle) · \(title(m.category)) \(time) · missed", detail: detail)
    }

    /// Per-type rows. The per-type resolved counts sum to the period total in the last row.
    static func metricRows(_ rs: [AttendanceRecord], context: ProgressContext, perPeriod: String, slashed: Bool) -> [ProgressRow] {
        func count(_ k: Int, _ n: Int) -> String { slashed ? "\(k) / \(n)" : "\(k) of \(n)" }
        func stats(_ c: AdherenceCategory?) -> (kept: Int, resolved: Int, notVerified: Int, confirmed: Int, emergencies: Int) {
            let xs = c.map { cat in rs.filter { $0.category == cat } } ?? rs
            let kept = xs.filter { $0.outcome == .atDesk }.count
            let missed = xs.filter { $0.outcome == .missed }.count
            let em = xs.filter { $0.outcome == .override }.count
            return (kept, kept + missed + em, xs.filter { $0.outcome == .unverified }.count,
                    xs.filter { $0.outcome != .unverified && evidence(of: $0) == .userConfirmed }.count, em)
        }
        var rows: [ProgressRow] = []

        let w = stats(.wake)
        if w.resolved > 0 || context.hasWakeSchedules {
            let detail = "observed · I'M UP hold"
            rows.append(ProgressRow(id: "wake", title: "Wake", detail: detail, value: w.resolved > 0 ? count(w.kept, w.resolved) : "–",
                                    evidence: .observed,
                                    accessibilityLabel: w.resolved > 0 ? "Wake. \(w.kept) of \(w.resolved) kept. Observed, I'M UP hold."
                                        : "Wake. Nothing resolved yet."))
        }

        let b = stats(.bedtime)
        if b.resolved > 0 || b.notVerified > 0 || context.hasSleepSchedules {
            var parts: [String] = [b.resolved > b.confirmed || context.healthEnabled ? "observed · Apple Health" : "Health access is off"]
            if b.confirmed > 0 { parts.append("\(b.confirmed) confirmed by you") }
            if b.notVerified > 0 { parts.append("\(b.notVerified) not verified") }
            let detail = parts.joined(separator: D2Format.separator)
            rows.append(ProgressRow(id: "bedtime", title: "Bedtime", detail: detail,
                                    value: b.resolved > 0 ? count(b.kept, b.resolved) : "–",
                                    evidence: b.resolved > 0 && b.confirmed == b.resolved ? .userConfirmed : (b.resolved > 0 ? .observed : .notVerified),
                                    accessibilityLabel: "Bedtime. " + (b.resolved > 0 ? "\(b.kept) of \(b.resolved) kept. " : "Nothing resolved. ")
                                        + detail.replacingOccurrences(of: D2Format.separator, with: ". ") + "."))
        }

        let d = stats(.work)
        if d.resolved > 0 || context.hasDeskSchedules {
            let xs = rs.filter { $0.category == .work && $0.outcome == .atDesk }
            let mac = xs.contains { isMacProof($0.method) }
            let here = xs.contains { $0.method == .iphone }
            let detail = mac && here ? "confirmed on Mac or I'M HERE" : (here ? "observed · I'M HERE" : "confirmed on Mac")
            rows.append(ProgressRow(id: "desk", title: "Desk", detail: detail, value: d.resolved > 0 ? count(d.kept, d.resolved) : "–",
                                    evidence: .observed,
                                    accessibilityLabel: "Desk. " + (d.resolved > 0 ? "\(d.kept) of \(d.resolved) kept, \(detail)." : "Nothing resolved yet.")))
        }

        let all = stats(nil)
        if all.emergencies > 0 {
            rows.append(ProgressRow(id: "emergency", title: "Emergencies", detail: "recorded · never counted as kept",
                                    value: "\(all.emergencies)", evidence: .observed,
                                    accessibilityLabel: "Emergencies. \(all.emergencies). Recorded, never counted as kept."))
        }

        if context.focusEnabled, let m = context.protectedFocusMinutes {
            rows.append(ProgressRow(id: "protectedFocus", title: "Protected focus", detail: "scheduled time, not work",
                                    value: D2Format.duration(minutes: m), evidence: .scheduled,
                                    accessibilityLabel: "Protected focus. \(D2Format.duration(minutes: m)). Scheduled time, not work."))
        }

        if all.resolved > 0 {
            let pct = Int((Double(all.kept) / Double(all.resolved) * 100).rounded())
            let detail = "\(all.kept) of \(all.resolved) kept" + (all.notVerified > 0 ? " · not verified left out" : "")
            rows.append(ProgressRow(id: "adherence", title: "Commitment adherence", detail: detail, value: "\(pct)%",
                                    evidence: .observed,
                                    accessibilityLabel: "Commitment adherence. \(pct) percent. \(all.kept) of \(all.resolved) kept this \(perPeriod)."))
        }
        return rows
    }

    static func isMacProof(_ m: AttendanceRecord.Method?) -> Bool {
        switch m {
        case .qr?, .code?, .lan?, .intent?: return true
        default: return false
        }
    }

    // MARK: Month

    public static func month(year: Int, month: Int, records: [AttendanceRecord], now: Date, calendar: Calendar,
                             context: ProgressContext) -> ProgressMonth {
        let today = DayStamp(now, calendar: calendar)
        let stamps = Adherence.days(year: year, month: month, calendar: calendar)
        let byDay = Dictionary(grouping: records, by: { Adherence.day(of: $0, calendar: calendar) })
        var cells: [ProgressMonthCell] = []
        let lead: Int = {
            guard let first = stamps.first, let d = date(first, calendar) else { return 0 }
            return (calendar.component(.weekday, from: d) - calendar.firstWeekday + 7) % 7
        }()
        for i in 0..<lead {
            cells.append(ProgressMonthCell(day: nil, index: i, level: nil, hasException: false, isToday: false, isFuture: false,
                                           accessibilityLabel: ""))
        }
        var inMonth: [AttendanceRecord] = []
        for (i, s) in stamps.enumerated() {
            let all = byDay[s] ?? []
            let rs = countable(all)
            inMonth += rs
            let kept = rs.filter { $0.outcome == .atDesk }.count
            let resolved = rs.filter { $0.outcome != .unverified }.count
            let exc = rs.contains { $0.outcome == .missed || $0.outcome == .override }
            let future = s > today
            let level = future ? nil : ProgressHeatLevel.level(kept: kept, resolved: resolved)
            var a11y = longTitle(s, calendar: calendar) + ". "
            if future { a11y += "Upcoming." }
            else if resolved > 0 { a11y += "\(kept) of \(resolved) kept." + (exc ? " Includes a missed commitment or emergency." : "") }
            else if !rs.isEmpty { a11y += "Not verified." }
            else if all.contains(where: { $0.outcome == .rest }) { a11y += "Rest day." }
            else if !all.isEmpty { a11y += "Skipped." }
            else { a11y += "Nothing recorded." }
            if s == today { a11y = "Today, " + a11y }
            cells.append(ProgressMonthCell(day: s, index: lead + i, level: level, hasException: exc && !future,
                                           isToday: s == today, isFuture: future, accessibilityLabel: a11y))
        }
        let rows = monthRows(inMonth, context: context)
        let wake = Adherence.streaks(records, category: .wake, today: today, calendar: calendar)
        let bed = Adherence.streaks(records, category: .bedtime, today: today, calendar: calendar)
        var streaks: [ProgressStreak] = []
        if wake.longest > 0 || records.contains(where: { $0.category == .wake }) || context.hasWakeSchedules {
            streaks.append(ProgressStreak(category: .wake, current: wake.current, longest: wake.longest, title: "Wake",
                                          value: wake.current == 1 ? "1 morning" : "\(wake.current) mornings",
                                          detail: "Observed · I'M UP hold. Best \(wake.longest)."))
        }
        if bed.longest > 0 || records.contains(where: { $0.category == .bedtime }) || context.hasSleepSchedules {
            streaks.append(ProgressStreak(category: .bedtime, current: bed.current, longest: bed.longest, title: "Bedtime",
                                          value: bed.current == 1 ? "1 night" : "\(bed.current) nights",
                                          detail: "From Apple Health only. Nights without Health data: not verified. Best \(bed.longest)."))
        }
        var note: String?
        let reset = streaks.filter { $0.current == 0 && $0.longest > 0 }.map { $0.title }
        if !reset.isEmpty { note = reset.joined(separator: " and ") + " streak reset. The next one counts." }

        let earliest = records.map { Adherence.day(of: $0, calendar: calendar) }.min()
        let isCurrent = year == today.year && month == today.month
        let canBack = earliest.map { (year, month) > ($0.year, $0.month) } ?? false
        let kept = inMonth.filter { $0.outcome == .atDesk }.count
        let resolved = inMonth.filter { $0.outcome != .unverified }.count
        return ProgressMonth(year: year, month: month, title: monthTitle(year: year, month: month, calendar: calendar),
                             weekdayHeaders: weekdayHeaders(calendar), cells: cells, rows: rows, streaks: streaks,
                             streakNote: note, kept: kept, resolved: resolved, canGoBack: canBack,
                             canGoForward: !isCurrent && (year, month) < (today.year, today.month),
                             isEmpty: records.isEmpty)
    }

    static func monthRows(_ rs: [AttendanceRecord], context: ProgressContext) -> [ProgressRow] {
        var rows: [ProgressRow] = []
        let kept = rs.filter { $0.outcome == .atDesk }.count
        let resolved = rs.filter { $0.outcome != .unverified }.count
        if resolved > 0 {
            rows.append(ProgressRow(id: "kept", title: "Commitments kept", detail: "kept ÷ resolved · not verified left out",
                                    value: "\(kept) of \(resolved)", evidence: .observed,
                                    accessibilityLabel: "Commitments kept. \(kept) of \(resolved)."))
        }
        // Per-type rows (same rule as the week), without the duplicate adherence row.
        rows += metricRows(rs, context: context, perPeriod: "month", slashed: false).filter { $0.id != "adherence" }
        let nv = rs.filter { $0.outcome == .unverified }.count
        if nv > 0 {
            rows.append(ProgressRow(id: "notVerified", title: "Not verified", detail: "nights without Health data · never break a streak",
                                    value: nv == 1 ? "1 night" : "\(nv) nights", evidence: .notVerified,
                                    accessibilityLabel: "Not verified. \(nv) nights without Health data. Never break a streak."))
        }
        return rows
    }

    /// Months that hold any record, plus the current one (for ‹ › bounds).
    public static func shift(year: Int, month: Int, by delta: Int) -> (year: Int, month: Int) {
        let total = year * 12 + (month - 1) + delta
        return (total / 12, total % 12 + 1)
    }

    // MARK: Accessibility (ordered list instead of the dials)

    /// The week as an ordered list, newest day first (what VoiceOver and accessibility text
    /// sizes get instead of the seven dials; DialAccessibility pattern).
    public static func accessibleList(_ week: ProgressWeek) -> [DialListRow] {
        week.days.reversed().map { d in
            let detail = d.marks.map { m -> String in
                var s = m.accessibilityLabel
                if s.hasSuffix(".") { s.removeLast() }
                return s
            }.joined(separator: "; ")
            return DialListRow(id: "\(d.day.year)-\(d.day.month)-\(d.day.day)", section: d.isToday ? .now : .earlier,
                               time: d.isToday ? "Today" : d.shortTitle,
                               title: detail.isEmpty ? d.countLabel : detail,
                               trailing: d.resolved > 0 ? d.countLabel : "",
                               accessibilityLabel: d.accessibilityLabel)
        }
    }

    // MARK: Text helpers

    static func date(_ s: DayStamp, _ calendar: Calendar) -> Date? {
        calendar.date(from: DateComponents(year: s.year, month: s.month, day: s.day, hour: 12))
    }

    static func weekdayIndex(_ s: DayStamp, calendar: Calendar) -> Int {
        date(s, calendar).map { calendar.component(.weekday, from: $0) - 1 } ?? 0
    }

    public static func shortTitle(_ s: DayStamp, calendar: Calendar) -> String {
        "\(calendar.shortWeekdaySymbols[weekdayIndex(s, calendar: calendar)]) \(s.day)"
    }

    public static func longTitle(_ s: DayStamp, calendar: Calendar) -> String {
        "\(calendar.weekdaySymbols[weekdayIndex(s, calendar: calendar)]) \(s.day) \(calendar.monthSymbols[s.month - 1])"
    }

    public static func monthTitle(year: Int, month: Int, calendar: Calendar) -> String {
        "\(calendar.monthSymbols[month - 1]) \(year)"
    }

    static func weekdayHeaders(_ calendar: Calendar) -> [String] {
        let s = calendar.veryShortStandaloneWeekdaySymbols
        let f = calendar.firstWeekday - 1
        return Array(s[f...] + s[..<f])
    }

    /// "LAST 7 DAYS · 2–8 DEC" / "LAST 7 DAYS · 28 NOV – 4 DEC" (caps applied by the view's style).
    static func rangeLabel(_ stamps: [DayStamp], calendar: Calendar) -> String {
        guard let a = stamps.first, let b = stamps.last else { return "Last 7 days" }
        let m = calendar.shortMonthSymbols
        let range = a.month == b.month ? "\(a.day)–\(b.day) \(m[b.month - 1])"
            : "\(a.day) \(m[a.month - 1]) – \(b.day) \(m[b.month - 1])"
        return "Last 7 days · " + range
    }

    /// "4:00 AM" within 24 h, else "Mon 4:00 AM".
    static func nextText(_ d: Date, now: Date, calendar: Calendar, style clock: D2Format.ClockStyle) -> String {
        let t = D2Format.time(d, calendar: calendar, style: clock)
        if d.timeIntervalSince(now) < 24 * 3600 { return t }
        let wd = calendar.shortWeekdaySymbols[calendar.component(.weekday, from: d) - 1]
        return "\(wd) \(t)"
    }
}
