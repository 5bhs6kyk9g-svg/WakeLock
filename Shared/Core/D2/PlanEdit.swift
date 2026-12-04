// Direction 2 · Plan: turning a dial gesture or the create sheet into ONE existing engine call.
// Pure, unit-tested. The app applies the outcome with:
//   .save(s)              → AlarmEngine.upsert(s)              (existing; re-arms via reconcile)
//   .manualBedtime(b, id) → AlarmEngine.setManualBedtime(b, for: id)  (existing; 6–10 h rule)
//   .refused(_)           → nothing changes; the reason is shown
// so every safeguard of the engine (isLocked dismissal/mode freeze, one-off day choice,
// recommended-bedtime sync, the Reconciler) keeps applying unchanged.
import Foundation

public enum PlanEditRefusal: Equatable, Sendable {
    /// A sequence of this commitment is running or ringing.
    case running
    /// Sleep would be outside 6–10 h (SleepTarget range). Carries the dragged length.
    case sleepOutOfRange(minutes: Int)
    /// The handle isn't offered for this type (e.g. resizing an alarm's global duration).
    case handleNotOffered
    /// Window types have no store in v1.2.
    case notStoredInThisVersion

    public var message: String {
        switch self {
        case .running: return "This commitment is running. It can change after it ends."
        case .sleepOutOfRange(let m):
            return "Sleep must be 6 to 10 hours. This is \(D2Format.duration(minutes: m))."
        case .handleNotOffered: return "The alarm length is set in Settings › Alarm and applies to every alarm."
        case .notStoredInThisVersion: return "Not available in this version."
        }
    }
}

public enum PlanEditOutcome: Equatable, Sendable {
    case unchanged
    case save(WakeSchedule)
    case manualBedtime(ClockTime, scheduleID: UUID)
    case refused(PlanEditRefusal)
}

public enum PlanEdit {
    /// The outcome of dragging `handle` of `commitment` so that it becomes `moved` (already snapped
    /// by `DialDrag.apply`). `schedule` is the backing `WakeSchedule`.
    public static func outcome(commitment c: PlanCommitment, handle: DialDrag.Handle, moved: DialItem,
                               schedule: WakeSchedule?) -> PlanEditOutcome {
        guard !c.isLocked else { return .refused(.running) }
        guard c.handles.contains(handle) else { return .refused(.handleNotOffered) }
        guard let s = schedule, s.id == c.scheduleID else { return .refused(.notStoredInThisVersion) }
        switch c.type {
        case .wake, .deskLock, .workLock:
            let m = moved.startMinute
            guard m != s.hour * 60 + s.minute else { return .unchanged }
            var out = s
            out.hour = m / 60
            out.minute = m % 60
            return .save(out)
        case .sleep:
            switch handle {
            case .start:
                // The moon: a manual bedtime for this wake-up (the existing "drag the moon" path).
                let bed = ClockTime(minutes: moved.startMinute)
                guard bed.minutes != c.startMinute || c.followsRecommendedBedtime else { return .unchanged }
                let drag = SleepPlan.drag(bedtime: bed, wake: s.time)
                guard drag.isValid else { return .refused(.sleepOutOfRange(minutes: drag.derivedMinutes)) }
                return .manualBedtime(bed, scheduleID: s.id)
            case .end:
                // The sun: the wake time. A recommended bedtime follows it (engine `sleepAdjusted`);
                // a manual one stays, so the span must stay 6–10 h.
                let wake = ClockTime(minutes: moved.endMinute)
                guard wake != s.time else { return .unchanged }
                if s.effectiveBedtimeMode == .manual, let bed = s.bedtime {
                    let drag = SleepPlan.drag(bedtime: bed, wake: wake)
                    guard drag.isValid else { return .refused(.sleepOutOfRange(minutes: drag.derivedMinutes)) }
                }
                var out = s
                out.hour = wake.hour
                out.minute = wake.minute
                return .save(out)
            case .move:
                return .refused(.handleNotOffered)
            }
        case .focus, .creator, .custom:
            return .refused(.notStoredInThisVersion)
        }
    }
}

// MARK: - Create flow (Figma 2d draw → 2e sheet → 2f confirm)

public enum PlanRepeat: Equatable, Sendable, Hashable {
    case once
    case weekdays
    case daily
    case custom(Set<Weekday>)

    public var days: Set<Weekday> {
        switch self {
        case .once: return []
        case .weekdays: return Weekday.weekdays
        case .daily: return Weekday.everyDay
        case .custom(let d): return d
        }
    }

    public init(days: Set<Weekday>) {
        if days.isEmpty { self = .once } else if days == Weekday.weekdays { self = .weekdays }
        else if days == Weekday.everyDay { self = .daily } else { self = .custom(days) }
    }

    /// "Monday to Friday", "every day", "on Mon, Wed", "once".
    public var phrase: String {
        switch self {
        case .once: return "once"
        case .weekdays: return "Monday to Friday"
        case .daily: return "every day"
        case .custom(let d): return d.isEmpty ? "once" : "on " + Weekday.describe(d)
        }
    }
}

public struct PlanDraft: Equatable, Sendable {
    public var type: PlanCommitmentType
    public var name: String
    public var startMinute: Int
    /// The drawn length. Alarm-backed types ignore it (the sequence length is global).
    public var durationMinutes: Int
    public var repeatRule: PlanRepeat
    /// Window types only (flags ON).
    public var strictness: Strictness

    public init(type: PlanCommitmentType = .wake, name: String = "", startMinute: Int, durationMinutes: Int = 30,
                repeatRule: PlanRepeat = .weekdays, strictness: Strictness = .committed) {
        self.type = type
        self.name = name
        self.startMinute = DayDialModel.normalized(startMinute)
        self.durationMinutes = min(max(durationMinutes, DialDrag.minimumDurationMinutes), DayDialModel.minutesPerDay - DialDrag.minimumDurationMinutes)
        self.repeatRule = repeatRule
        self.strictness = strictness
    }

    public var endMinute: Int { DayDialModel.normalized(startMinute + durationMinutes) }

    public enum Issue: Equatable, Sendable {
        case customDaysEmpty
        case sleepOutOfRange(minutes: Int)
        case typeNotOffered
        /// Focus / Creator / Custom have no executor yet: they can be drafted with the flags ON but
        /// not committed.
        case notEnforcedYet

        public var message: String {
            switch self {
            case .customDaysEmpty: return "Pick at least one day."
            case .sleepOutOfRange(let m): return "Sleep must be 6 to 10 hours. This is \(D2Format.duration(minutes: m))."
            case .typeNotOffered: return "Not available in this version."
            case .notEnforcedYet: return "Preview only. This commitment type isn't enforced yet."
            }
        }
    }

    public func issues(gate: PlanFeatureGate) -> [Issue] {
        var out: [Issue] = []
        if !gate.isOffered(type) { out.append(.typeNotOffered) }
        if case .custom(let d) = repeatRule, d.isEmpty { out.append(.customDaysEmpty) }
        if type == .sleep {
            let drag = SleepPlan.drag(bedtime: ClockTime(minutes: startMinute), wake: ClockTime(minutes: endMinute))
            if !drag.isValid { out.append(.sleepOutOfRange(minutes: drag.derivedMinutes)) }
        }
        if !type.functionsInV12 { out.append(.notEnforcedYet) }
        return out
    }

    /// The `WakeSchedule` to pass to `AlarmEngine.upsert` (nil for types without a store).
    ///  - Wake / Desk Lock / Work Lock: an alarm at the start minute (default alarm mode: silent,
    ///    as every new schedule; the full alarm editor stays one tap away).
    ///  - Sleep: a Wake at the END of the drawn arc with a MANUAL bedtime at its start (bedtime →
    ///    wake), validated 6–10 h by the existing `withManualBedtime`.
    /// One-off days are chosen by the engine on save (`upsert` → `nextOneOffDay`).
    public func makeSchedule(id: UUID = UUID()) -> WakeSchedule? {
        let label = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let storedLabel = label == type.title ? "" : label
        let days = repeatRule.days
        switch type {
        case .wake:
            return WakeSchedule(id: id, hour: startMinute / 60, minute: startMinute % 60, days: days,
                                label: storedLabel, endMode: .wake, kind: .wake)
        case .deskLock:
            return WakeSchedule(id: id, hour: startMinute / 60, minute: startMinute % 60, days: days,
                                label: storedLabel, endMode: .desk, kind: .work)
        case .workLock:
            return WakeSchedule(id: id, hour: startMinute / 60, minute: startMinute % 60, days: days,
                                label: storedLabel, endMode: .wake, kind: .work)
        case .sleep:
            let wake = WakeSchedule(id: id, hour: endMinute / 60, minute: endMinute % 60, days: days,
                                    label: storedLabel, endMode: .wake, kind: .wake)
            return wake.withManualBedtime(ClockTime(minutes: startMinute))
        case .focus, .creator, .custom:
            return nil
        }
    }

    /// The confirm screen (Figma 2f): eyebrow, big time, detail, and the effect lines.
    public struct Summary: Equatable, Sendable {
        public var eyebrow: String
        public var time: String
        public var detail: String
        public var lines: [String]
        public var footnote: String
    }

    public func summary(style: D2Format.ClockStyle, sequenceMinutes: Int, intervalSeconds: Int,
                        conflicts: [PlanConflict] = []) -> Summary {
        func t(_ m: Int, _ mer: Bool = true) -> String { D2Format.time(minuteOfDay: m, style: style, meridiem: mer) }
        let title = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? type.title : name
        let repeatWord: String = {
            switch repeatRule {
            case .once: return "Once"
            case .weekdays: return "Weekdays"
            case .daily: return "Daily"
            case .custom(let d): return Weekday.describe(d)
            }
        }()
        let eyebrow = title + D2Format.separator + repeatWord
        let footnote = repeatRule == .once ? "Once" + D2Format.separator + "edit any time in Plan"
            : "Recurring" + D2Format.separator + "edit any time in Plan"
        switch type {
        case .wake, .deskLock, .workLock:
            let end = startMinute + sequenceMinutes
            var lines = ["Alarm \(t(startMinute)), \(repeatRule.phrase)."]
            // GLOSSARY "Alarm copy" (binding).
            lines.append("Pulses every \(intervalSeconds) s for up to \(sequenceMinutes) min (until \(t(end, false))).")
            switch type {
            case .wake: lines.append("If you don't hold I'M UP, the morning is recorded as missed.")
            case .deskLock: lines.append("Ends with a code or QR from your paired Mac. If it isn't ended, the session is recorded as missed.")
            default: lines.append("Ends with I'M HERE on this iPhone. If it isn't ended, the session is recorded as missed.")
            }
            return Summary(eyebrow: eyebrow, time: t(startMinute), detail: type.title, lines: lines, footnote: footnote)
        case .sleep:
            let lines = ["Bedtime \(t(startMinute)), wake \(t(endMinute)), \(repeatRule.phrase).",
                         "Sleep opportunity \(D2Format.duration(minutes: durationMinutes)). Your own bedtime, not the recommended one.",
                         "Alarm \(t(endMinute)): pulses every \(intervalSeconds) s for up to \(sequenceMinutes) min (until \(t(endMinute + sequenceMinutes, false))). If you don't hold I'M UP, the morning is recorded as missed."]
            return Summary(eyebrow: eyebrow, time: "\(t(startMinute, false))–\(t(endMinute, false))",
                           detail: "Sleep" + D2Format.separator + D2Format.duration(minutes: durationMinutes),
                           lines: lines, footnote: footnote)
        case .focus, .creator, .custom:
            var lines = ["Governs \(t(startMinute))–\(t(endMinute)), \(repeatRule.phrase)."]
            if let c = conflicts.first { lines.append(c.explanation) } else { lines.append("Nothing else governs then.") }
            lines.append("Preview only. This commitment type isn't enforced yet.")
            return Summary(eyebrow: eyebrow, time: "\(t(startMinute, false))–\(t(endMinute, false))",
                           detail: "\(type.title)\(D2Format.separator)\(strictness.title)", lines: lines, footnote: footnote)
        }
    }

    /// The draft as a commitment (to check conflicts on the dial before committing).
    public var asCommitment: PlanCommitment {
        PlanCommitment(id: "draft", type: type, title: name.isEmpty ? type.title : name, startMinute: startMinute,
                       durationMinutes: type.isAlarmBacked ? DialDrag.minimumDurationMinutes : durationMinutes,
                       days: repeatRule.days, strictness: type.isAlarmBacked || type == .sleep ? nil : strictness)
    }
}

// MARK: - Drawing a new arc (Figma 2d)

public enum PlanDrawing {
    /// "Fits between Work (ends 1:00 PM) and Evening review (6:45 PM). Nothing overlaps."
    public static func fitLine(start: Int, duration: Int, among cs: [PlanCommitment], style: D2Format.ClockStyle) -> String {
        func t(_ m: Int) -> String { D2Format.time(minuteOfDay: m, style: style) }
        let probe = DialItem(id: "draft", title: "", kind: .custom, startMinute: start, durationMinutes: duration)
        let overlapping = cs.filter { $0.type.dialKind.canConflict && DayDialModel.overlapMinutes(probe, $0.dialItem) > 0 }
        if let o = overlapping.first {
            return "Overlaps \(o.title) (\(t(o.startMinute))–\(t(o.endMinute)))."
        }
        let end = DayDialModel.normalized(start + duration)
        let before = cs.filter { $0.type != .sleep }.min { DayDialModel.normalized(start - $0.endMinute) < DayDialModel.normalized(start - $1.endMinute) }
        let after = cs.filter { $0.type != .sleep }.min { DayDialModel.normalized($0.startMinute - end) < DayDialModel.normalized($1.startMinute - end) }
        switch (before, after) {
        case let (b?, a?) where b.id != a.id:
            return "Fits between \(b.title) (ends \(t(b.endMinute))) and \(a.title) (\(t(a.startMinute))). Nothing overlaps."
        case let (_, a?):
            return "Before \(a.title) (\(t(a.startMinute))). Nothing overlaps."
        default:
            return "Nothing overlaps."
        }
    }

    /// The arc being drawn from `anchor` to the finger (both snapped), at least 5 min.
    public static func arc(from anchor: Double, to finger: Double) -> (start: Int, duration: Int) {
        let a = DayDialModel.snap(minute: anchor), b = DayDialModel.snap(minute: finger)
        let d = DayDialModel.normalized(b - a)
        return (a, max(d, DialDrag.minimumDurationMinutes))
    }
}
