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
    /// Ends only with Desk Lock proof (or emergency override).
    public var deskLock: Bool
    /// Schedule names, for the Mac's code screen and attendance history.
    public var label: String
    /// The schedules this sequence came from (for edit locking and adherence).
    public var scheduleIDs: [UUID]
    /// Alarm behaviour the sequence was armed with.
    public var profile: SequenceProfile

    public init(key: String, start: Date, end: Date, alarms: [UUID: Date] = [:], isTest: Bool = false,
                deskLock: Bool = false, label: String = "", scheduleIDs: [UUID] = [], profile: SequenceProfile? = nil) {
        self.key = key; self.start = start; self.end = end; self.alarms = alarms; self.isTest = isTest
        self.deskLock = deskLock; self.label = label; self.scheduleIDs = scheduleIDs
        self.profile = profile ?? SequenceProfile(kind: deskLock ? .work : .wake, deskLock: deskLock)
    }

    private enum CodingKeys: String, CodingKey { case key, start, end, alarms, isTest, deskLock, label, scheduleIDs, profile }

    public var kind: CommitmentKind { profile.kind }
    /// Running at `now` (started, not past its last alarm).
    public func isRunning(at now: Date) -> Bool { start <= now && now <= end.addingTimeInterval(30) }

    /// Ledgers written by v1.0 have no deskLock/label: they decode as wake sequences.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        alarms = try c.decode([UUID: Date].self, forKey: .alarms)
        isTest = try c.decodeIfPresent(Bool.self, forKey: .isTest) ?? false
        deskLock = try c.decodeIfPresent(Bool.self, forKey: .deskLock) ?? false
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        scheduleIDs = try c.decodeIfPresent([UUID].self, forKey: .scheduleIDs) ?? []
        profile = try c.decodeIfPresent(SequenceProfile.self, forKey: .profile)
            ?? SequenceProfile(kind: deskLock ? .work : .wake, deskLock: deskLock)
    }
}

/// A time window ended with I'M UP. Any sequence OF THE SAME COMMITMENT overlapping it is never
/// (re-)armed, even if a settings or schedule change gives that morning a different key.
/// `scheduleIDs` empty (v1.0/v1.1 windows, or untracked alarms) matches every sequence.
public struct DismissedWindow: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var scheduleIDs: [UUID]
    public init(start: Date, end: Date, scheduleIDs: [UUID] = []) {
        self.start = start; self.end = end; self.scheduleIDs = scheduleIDs
    }
    private enum CodingKeys: String, CodingKey { case start, end, scheduleIDs }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        scheduleIDs = try c.decodeIfPresent([UUID].self, forKey: .scheduleIDs) ?? []
    }

    func covers(_ occ: Occurrence) -> Bool {
        guard occ.start <= end && occ.end >= start else { return false }
        return scheduleIDs.isEmpty || !Set(scheduleIDs).isDisjoint(with: occ.scheduleIDs)
    }
}

/// Persistent record of every alarm WakeLock scheduled, grouped by occurrence.
public struct Ledger: Codable, Equatable, Sendable {
    public var occurrences: [String: ArmedOccurrence] = [:]
    /// Occurrences ended with I'M UP (key → end date). Never re-armed.
    public var dismissed: [String: Date] = [:]
    public var dismissedWindows: [DismissedWindow] = []
    /// Every pulse ID of sessions ended by I'M UP / Desk proof / override / emergency, persisted
    /// BEFORE their alarms are cancelled (DismissalLifecycle.swift). Only ever used to stop and
    /// cancel those exact IDs; never changes which sessions are (re-)armed.
    public var tombstones: [String: SessionTombstone] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        occurrences = try c.decodeIfPresent([String: ArmedOccurrence].self, forKey: .occurrences) ?? [:]
        dismissed = try c.decodeIfPresent([String: Date].self, forKey: .dismissed) ?? [:]
        dismissedWindows = try c.decodeIfPresent([DismissedWindow].self, forKey: .dismissedWindows) ?? []
        tombstones = try c.decodeIfPresent([String: SessionTombstone].self, forKey: .tombstones) ?? [:]
    }

    /// Records that the morning covering `start...end` was ended with I'M UP.
    public mutating func dismiss(key: String, start: Date, end: Date, scheduleIDs: [UUID] = []) {
        dismissed[key] = end
        dismissedWindows.append(DismissedWindow(start: start, end: end, scheduleIDs: scheduleIDs))
    }

    /// A sequence is dismissed if its key was ended, a legacy (unscoped) window overlaps it, or
    /// EVERY schedule in it was ended in an overlapping window. So a schedule added after another
    /// was ended early is still armed even if the planner merges the two.
    public func isDismissed(_ occ: Occurrence) -> Bool {
        if dismissed[occ.key] != nil { return true }
        let overlapping = dismissedWindows.filter { occ.start <= $0.end && occ.end >= $0.start }
        if overlapping.contains(where: { $0.scheduleIDs.isEmpty }) { return true }
        guard !occ.scheduleIDs.isEmpty else { return false }
        let ended = Set(overlapping.flatMap(\.scheduleIDs))
        return occ.scheduleIDs.allSatisfy(ended.contains)
    }

    public var allIDs: Set<UUID> { Set(occurrences.values.flatMap { $0.alarms.keys }) }

    public func occurrenceKey(for id: UUID) -> String? {
        occurrences.first { $0.value.alarms[id] != nil }?.key
    }

    /// Forget dismissals more than a day old.
    public mutating func pruneDismissed(now: Date) {
        dismissed = dismissed.filter { $0.value > now.addingTimeInterval(-86_400) }
        dismissedWindows = dismissedWindows.filter { $0.end > now.addingTimeInterval(-86_400) }
        tombstones = tombstones.filter { $0.value.end > now.addingTimeInterval(-86_400) }
    }

    /// Every pulse ID in a tombstone.
    public var tombstonedIDs: Set<UUID> { Set(tombstones.values.flatMap { $0.ids.keys }) }

    public func tombstone(for id: UUID) -> SessionTombstone? {
        tombstones.values.first { $0.ids[id] != nil }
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
    /// Pulses of ended sessions (tombstoned) that are still in AlarmKit. All are in `cancel`;
    /// the alerting ones are also in `stop`. Ringing or imminent ones included.
    public var tombstoned: Set<UUID> = []
    /// stop(id:) these before cancelling.
    public var stop: Set<UUID> = []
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

        // 0. Pulses of sessions that were ended (tombstoned) but are still in AlarmKit, e.g. the
        //    app was suspended or killed mid-cancel right after I'M UP. They are stopped and
        //    cancelled even while ringing or imminent: the end was persisted, it must hold.
        //    Only exact tombstoned IDs; live ledger IDs never (a tombstone can't touch a session
        //    that is armed again).
        let dead = ledger.tombstonedIDs.subtracting(known)
        for alarm in system where dead.contains(alarm.id) {
            plan.tombstoned.insert(alarm.id)
            plan.cancel.insert(alarm.id)
            if alarm.isAlerting { plan.stop.insert(alarm.id) }
        }

        // 1. Orphans: AlarmKit alarms WakeLock has no record of (e.g. after a crash mid-arm).
        //    Future ones are cancelled and re-created under the ledger. Ringing or imminent ones
        //    are left alone, and while anything is ringing no orphan is touched at all: never
        //    silence a wake-up because of bookkeeping.
        let anyRinging = system.contains { $0.isAlerting && !dead.contains($0.id) }
        for alarm in system where !known.contains(alarm.id) && !dead.contains(alarm.id) && !anyRinging {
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
        // A sequence that has already started is never replaced by an edited twin: changing a
        // commitment's time, mode or dismissal device while it runs can't be used to escape it.
        let runningArmed = ledger.occurrences.values.filter { !$0.isTest && $0.start <= cutoff && $0.end >= now }
        for occ in desired where occ.end >= now && !ledger.isDismissed(occ) {
            if runningArmed.contains(where: { $0.key != occ.key && $0.start <= occ.end && $0.end >= occ.start
                && !Set($0.scheduleIDs).isDisjoint(with: occ.scheduleIDs) }) {
                continue
            }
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

        // 4. Ledger occurrences that are no longer wanted.
        for (key, armed) in ledger.occurrences where !chosenKeys.contains(key) {
            let presentIDs = armed.alarms.keys.filter { systemByID[$0] != nil }
            let ringing = presentIDs.contains { systemByID[$0]?.isAlerting == true }
            let running = armed.start <= cutoff && armed.end >= now
            if ringing || running { continue }          // finish what is already happening
            presentIDs.forEach { plan.cancel.insert($0) }
            plan.dropKeys.insert(key)
        }

        // 5. Missing alarms for chosen occurrences. A running or imminent one is only topped up
        //    (never cancelled), and only with fire dates still comfortably in the future, so
        //    alarms that already rang and were stopped are not re-created.
        let topUpFrom = now.addingTimeInterval(5)
        for occ in plan.chosen {
            let present: Set<Int> = Set((ledger.occurrences[occ.key]?.alarms ?? [:])
                .filter { systemByID[$0.key] != nil }
                .map { secondKey($0.value) })
            let missing = occ.fireDates.filter { $0 > topUpFrom && !present.contains(secondKey($0)) }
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
