// Decides what to cancel and what to schedule so that AlarmKit holds exactly the alarms
// WakeLock wants: no duplicates, no orphans, no gaps. Pure logic; the app applies the plan.
import Foundation

/// What WakeLock believes it has scheduled for one occurrence.
public struct ArmedOccurrence: Codable, Hashable, Sendable {
    public var key: String
    public var start: Date
    public var end: Date
    /// AlarmKit alarm ID → its fire date.
    public var alarms: [UUID: Date]
    public var isTest: Bool

    public init(key: String, start: Date, end: Date, alarms: [UUID: Date] = [:], isTest: Bool = false) {
        self.key = key; self.start = start; self.end = end; self.alarms = alarms; self.isTest = isTest
    }

    /// Tolerant decoding: a record missing `alarms` or `isTest` still loads, so one odd entry can
    /// never make the whole ledger unreadable (which would turn every alarm into an orphan).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        alarms = try c.decodeIfPresent([UUID: Date].self, forKey: .alarms) ?? [:]
        isTest = try c.decodeIfPresent(Bool.self, forKey: .isTest) ?? false
    }
}

/// A time window ended with I'M UP. Any sequence overlapping it is never (re-)armed, even if
/// a settings or schedule change gives that morning a different key.
public struct DismissedWindow: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date
    public init(start: Date, end: Date) { self.start = start; self.end = end }
}

/// Persistent record of every alarm WakeLock scheduled, grouped by occurrence.
public struct Ledger: Codable, Equatable, Sendable {
    public var occurrences: [String: ArmedOccurrence] = [:]
    /// Occurrences ended with I'M UP (key → end date). Never re-armed.
    public var dismissed: [String: Date] = [:]
    public var dismissedWindows: [DismissedWindow] = []

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        occurrences = try c.decodeIfPresent([String: ArmedOccurrence].self, forKey: .occurrences) ?? [:]
        dismissed = try c.decodeIfPresent([String: Date].self, forKey: .dismissed) ?? [:]
        dismissedWindows = try c.decodeIfPresent([DismissedWindow].self, forKey: .dismissedWindows) ?? []
    }

    /// Records that the morning covering `start...end` was ended with I'M UP.
    public mutating func dismiss(key: String, start: Date, end: Date) {
        dismissed[key] = end
        dismissedWindows.append(DismissedWindow(start: start, end: end))
    }

    public func isDismissed(_ occ: Occurrence) -> Bool {
        isDismissed(key: occ.key, start: occ.start, end: occ.end)
    }

    /// True if `key` was ended with I'M UP, or `start...end` overlaps a window that was.
    public func isDismissed(key: String, start: Date, end: Date) -> Bool {
        dismissed[key] != nil || dismissedWindows.contains { start <= $0.end && end >= $0.start }
    }

    public var allIDs: Set<UUID> { Set(occurrences.values.flatMap { $0.alarms.keys }) }

    public func occurrenceKey(for id: UUID) -> String? {
        occurrences.first { $0.value.alarms[id] != nil }?.key
    }

    /// Forget dismissals more than a day old.
    public mutating func pruneDismissed(now: Date) {
        dismissed = dismissed.filter { $0.value > now.addingTimeInterval(-86_400) }
        dismissedWindows = dismissedWindows.filter { $0.end > now.addingTimeInterval(-86_400) }
    }
}

/// An alarm as AlarmKit currently reports it.
public struct SystemAlarm: Hashable, Sendable {
    public var id: UUID
    public var fireDate: Date?
    public var isAlerting: Bool

    public init(id: UUID, fireDate: Date?, isAlerting: Bool) {
        self.id = id; self.fireDate = fireDate; self.isAlerting = isAlerting
    }
}

public struct ScheduleRequest: Equatable, Sendable {
    public var occurrence: Occurrence
    public var missing: [Date]
}

public struct ReconcilePlan: Equatable, Sendable {
    /// AlarmKit IDs to cancel (orphans, unwanted or out-of-budget occurrences).
    public var cancel: Set<UUID> = []
    /// Ledger occurrences to forget entirely.
    public var dropKeys: Set<String> = []
    /// Ledger IDs that AlarmKit no longer has (fired, stopped or removed): forget them.
    public var forget: Set<UUID> = []
    /// Occurrences to arm (or top up), in chronological order.
    public var toSchedule: [ScheduleRequest] = []
    /// Occurrences that should be armed, in order (the rolling horizon).
    public var chosen: [Occurrence] = []
    /// Wanted, but beyond the alarm budget. Armed on a later reconcile.
    public var beyondBudget: [Occurrence] = []

    public var isNoOp: Bool { cancel.isEmpty && dropKeys.isEmpty && toSchedule.isEmpty }
}

public struct OccurrenceHealth: Equatable, Sendable, Identifiable {
    public var key: String
    public var start: Date
    public var end: Date
    /// Alarms that should still fire (fire date after now).
    public var expected: Int
    /// Of those, how many AlarmKit actually holds.
    public var present: Int

    public var id: String { key }
    public var isComplete: Bool { expected > 0 && present >= expected }
    public var isMissing: Bool { present == 0 && expected > 0 }
}

public enum Reconciler {
    /// Occurrences starting within `lead` seconds (or already running) are never touched,
    /// so a sequence that is about to ring or ringing is not disturbed by a reconcile.
    public static let defaultLead: TimeInterval = 60

    public static func plan(desired: [Occurrence],
                            ledger: Ledger,
                            system: [SystemAlarm],
                            now: Date,
                            budget: Int,
                            lead: TimeInterval = defaultLead) -> ReconcilePlan {
        var plan = ReconcilePlan()
        let systemByID = Dictionary(system.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let known = ledger.allIDs
        let cutoff = now.addingTimeInterval(lead)

        // 1. Orphans: AlarmKit alarms WakeLock has no record of (e.g. after a crash mid-arm).
        //    Future ones are cancelled and re-created under the ledger. Ringing or imminent ones
        //    are left alone, and while anything is ringing no orphan is touched at all: never
        //    silence a wake-up because of bookkeeping.
        let anyRinging = system.contains { $0.isAlerting }
        for alarm in system where !known.contains(alarm.id) && !anyRinging {
            if alarm.isAlerting { continue }
            if let fire = alarm.fireDate, fire <= cutoff { continue }
            plan.cancel.insert(alarm.id)
        }

        // 2. Ledger IDs that no longer exist in AlarmKit.
        for id in known where systemByID[id] == nil { plan.forget.insert(id) }

        // 3. Choose the rolling horizon within the alarm budget. Running/imminent occurrences
        //    are always kept; the first future one is always chosen even if over budget.
        var used = 0
        var haveFuture = false
        var overBudget = false
        for occ in desired where occ.end >= now && !ledger.isDismissed(occ) {
            let running = occ.start <= cutoff
            if running {
                plan.chosen.append(occ)
                continue
            }
            if overBudget { plan.beyondBudget.append(occ); continue }
            if !haveFuture || used + occ.count <= budget {
                plan.chosen.append(occ)
                used += occ.count
                haveFuture = true
            } else {
                overBudget = true
                plan.beyondBudget.append(occ)
            }
        }
        let chosenKeys = Set(plan.chosen.map(\.key))

        // 4. Ledger occurrences that are no longer wanted. One that is ringing or running is
        //    left to finish, unless its window was ended with I'M UP: then its remaining alarms
        //    go too (e.g. its key changed mid-sequence after a settings or time-zone change, so
        //    I'M UP ended the other copy of the same morning).
        for (key, armed) in ledger.occurrences where !chosenKeys.contains(key) {
            let presentIDs = armed.alarms.keys.filter { systemByID[$0] != nil }
            let ringing = presentIDs.contains { systemByID[$0]?.isAlerting == true }
            let running = armed.start <= cutoff && armed.end >= now
            let dismissed = ledger.isDismissed(key: key, start: armed.start, end: armed.end)
            if (ringing || running) && !dismissed { continue }   // finish what is already happening
            presentIDs.forEach { plan.cancel.insert($0) }
            plan.dropKeys.insert(key)
        }

        // 5. Missing alarms for chosen occurrences. A running or imminent one is only topped up
        //    (never cancelled), and only with fire dates still comfortably in the future, so
        //    alarms that already rang and were stopped are not re-created.
        //    Fire dates already held by another tracked occurrence that stays (e.g. a running
        //    sequence kept after its key changed) are not scheduled a second time.
        let topUpFrom = now.addingTimeInterval(5)
        var heldElsewhere = Set<Int>()
        for (key, armed) in ledger.occurrences where !armed.isTest && !plan.dropKeys.contains(key) {
            for (id, date) in armed.alarms where systemByID[id] != nil && !plan.cancel.contains(id) {
                heldElsewhere.insert(secondKey(date))
            }
        }
        for occ in plan.chosen {
            // A morning that started more than `lead` ago and was never armed (e.g. a 23:50
            // schedule created at 00:05) is not started late, unless it is a re-keyed copy of
            // a tracked morning that is still running (then only its extra dates are added).
            let tracked = ledger.occurrences[occ.key] != nil
            let overlapsTracked = ledger.occurrences.values.contains {
                !$0.isTest && $0.key != occ.key && $0.start <= occ.end && $0.end >= occ.start
            }
            if !tracked && !overlapsTracked && occ.start < now.addingTimeInterval(-lead) { continue }
            let present: Set<Int> = Set((ledger.occurrences[occ.key]?.alarms ?? [:])
                .filter { systemByID[$0.key] != nil }
                .map { secondKey($0.value) })
            let missing = occ.fireDates.filter {
                $0 > topUpFrom && !present.contains(secondKey($0)) && !heldElsewhere.contains(secondKey($0))
            }
            if !missing.isEmpty { plan.toSchedule.append(ScheduleRequest(occurrence: occ, missing: missing)) }
        }
        return plan
    }

    /// How completely an occurrence is armed right now.
    public static func health(of occ: Occurrence, ledger: Ledger, system: [SystemAlarm], now: Date) -> OccurrenceHealth {
        let systemIDs = Set(system.map(\.id))
        let expected = occ.fireDates.filter { $0 > now }.count
        let present = (ledger.occurrences[occ.key]?.alarms ?? [:])
            .filter { systemIDs.contains($0.key) && $0.value > now }
            .count
        return OccurrenceHealth(key: occ.key, start: occ.start, end: occ.end, expected: expected, present: present)
    }

    /// Fire dates compared at whole-second precision (robust to JSON round trips).
    public static func secondKey(_ date: Date) -> Int { Int(date.timeIntervalSince1970.rounded()) }

    // MARK: - Ending a morning (I'M UP)

    /// I'M UP repeated within this many seconds of a press that ended something, while nothing
    /// is ringing, is treated as the same press (a double tap must not end a separate backup).
    public static let repeatPressWindow: TimeInterval = 10

    /// The one tracked sequence I'M UP would end right now: the one ringing, else the one
    /// running, else the next one starting within `earlyWindow`. Never more than one.
    public static func endTarget(ledger: Ledger, system: [SystemAlarm], now: Date,
                                 earlyWindow: TimeInterval) -> ArmedOccurrence? {
        let present = Set(system.map(\.id))
        let alerting = Set(system.filter(\.isAlerting).map(\.id))
        let live = ledger.occurrences.values.filter { $0.alarms.keys.contains(where: present.contains) }
        if let ringing = live.filter({ $0.alarms.keys.contains(where: alerting.contains) }).min(by: { $0.start < $1.start }) {
            return ringing
        }
        if let running = live.filter({ $0.start <= now && now <= $0.end.addingTimeInterval(30) }).min(by: { $0.start < $1.start }) {
            return running
        }
        return live.filter { now < $0.start && now >= $0.start.addingTimeInterval(-earlyWindow) }
            .min { $0.start < $1.start }
    }

    /// True if this I'M UP press should be ignored as a repeat of the previous one.
    /// A press is never ignored while anything is ringing.
    public static func isRepeatPress(lastEnded: Date?, now: Date, anyRinging: Bool,
                                     window: TimeInterval = repeatPressWindow) -> Bool {
        guard !anyRinging, let last = lastEnded else { return false }
        return now >= last && now.timeIntervalSince(last) < window
    }

    /// What one I'M UP press does. Pure: the engine applies it.
    public static func endPlan(ledger: Ledger, system: [SystemAlarm], now: Date,
                               earlyWindow: TimeInterval, span: TimeInterval) -> EndPlan {
        var plan = EndPlan()
        let alerting = system.filter(\.isAlerting)
        let target = endTarget(ledger: ledger, system: system, now: now, earlyWindow: earlyWindow)
        plan.target = target
        // Nothing tracked to end and nothing ringing: a no-op. In particular it records no
        // dismissal window, so a stray press can never suppress a later morning.
        if target == nil && alerting.isEmpty { return plan }

        // The window this press ends: the target sequence, or (if only untracked alarms are
        // ringing) the ringing alarms plus the next `span` of untracked ones.
        let windowStart = target?.start ?? (alerting.compactMap(\.fireDate).min() ?? now)
        let windowEnd = target?.end ?? now.addingTimeInterval(span)
        let known = ledger.allIDs
        let orphans = system.filter {
            !known.contains($0.id)
                && ($0.isAlerting || ($0.fireDate.map { $0 >= windowStart && $0 <= windowEnd.addingTimeInterval(60) } ?? false))
        }.map(\.id)
        plan.stop = Set(alerting.map(\.id))
        plan.cancel = Set(target.map { Array($0.alarms.keys) } ?? []).union(orphans)
        // Any other tracked copy of the same morning (re-keyed mid-sequence by a settings,
        // schedule or time-zone change) ends with it, instead of pulsing until the next reconcile.
        if let target, !target.isTest {
            for other in ledger.occurrences.values
            where !other.isTest && other.key != target.key && other.start <= target.end && other.end >= target.start {
                plan.cancel.formUnion(other.alarms.keys)
            }
        }
        if let target {
            // A Quick Test is just removed: recording its window would suppress any real
            // morning that overlaps it.
            if !target.isTest {
                plan.dismissKey = target.key
                plan.dismissWindow = DismissedWindow(start: target.start, end: target.end)
            }
        } else {
            plan.dismissWindow = DismissedWindow(start: windowStart, end: windowEnd)
        }
        return plan
    }

    // MARK: - Coverage (how far ahead WakeLock is really armed)

    /// The unbroken run of fully armed upcoming mornings, and the first one that is not.
    /// Mornings already ended with I'M UP are skipped. Pass `system: []` when AlarmKit
    /// permission is not granted: nothing can ring then.
    public static func coverage(desired: [Occurrence], ledger: Ledger, system: [SystemAlarm], now: Date) -> Coverage {
        var c = Coverage()
        for occ in desired where occ.start > now && !ledger.isDismissed(occ) {
            if health(of: occ, ledger: ledger, system: system, now: now).isComplete {
                c.armedThrough = occ.start
                c.armedCount += 1
            } else {
                c.firstGap = occ
                break
            }
        }
        return c
    }
}

/// What one I'M UP press does.
public struct EndPlan: Equatable, Sendable {
    /// The tracked sequence being ended, if any.
    public var target: ArmedOccurrence?
    /// Alarms ringing now: stopped.
    public var stop: Set<UUID> = []
    /// Alarms to cancel: the target's, plus untracked ones in its window.
    public var cancel: Set<UUID> = []
    /// Ledger key recorded as dismissed (nil for a Quick Test or untracked alarms).
    public var dismissKey: String?
    /// Time window recorded as dismissed (never re-armed). Nil for a Quick Test or a no-op.
    public var dismissWindow: DismissedWindow?

    public init() {}

    /// Nothing ringing and nothing tracked to end.
    public var isNoOp: Bool { target == nil && stop.isEmpty && cancel.isEmpty && dismissWindow == nil }
}

/// How far ahead WakeLock is really armed (verified against AlarmKit).
public struct Coverage: Equatable, Sendable {
    /// Start of the last morning in the unbroken run of fully armed upcoming mornings.
    /// Nil if the next morning is not fully armed.
    public var armedThrough: Date?
    /// How many upcoming mornings in a row are fully armed.
    public var armedCount: Int = 0
    /// The first upcoming morning that is not fully armed. It will not ring (or not fully)
    /// unless WakeLock runs before it: app open, I'M UP or a background refresh.
    public var firstGap: Occurrence?

    public init(armedThrough: Date? = nil, armedCount: Int = 0, firstGap: Occurrence? = nil) {
        self.armedThrough = armedThrough; self.armedCount = armedCount; self.firstGap = firstGap
    }
}
