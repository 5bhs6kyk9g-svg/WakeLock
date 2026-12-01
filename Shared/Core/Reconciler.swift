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
}
