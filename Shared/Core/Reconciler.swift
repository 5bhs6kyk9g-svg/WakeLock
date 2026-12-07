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
    /// IDs this sequence armed that AlarmKit no longer lists (fired, stopped, or hidden while
    /// another alarm is presented), with their fire dates. Kept until the sequence is dropped so
    /// that ending the morning can still stop/cancel them (fix/dismissal-lifecycle): an alarm that
    /// came due behind a Clock alarm may surface later. Never armed again, never counted as present.
    public var departed: [UUID: Date] = [:]

    public init(key: String, start: Date, end: Date, alarms: [UUID: Date] = [:], isTest: Bool = false,
                deskLock: Bool = false, label: String = "", scheduleIDs: [UUID] = [], profile: SequenceProfile? = nil) {
        self.key = key; self.start = start; self.end = end; self.alarms = alarms; self.isTest = isTest
        self.deskLock = deskLock; self.label = label; self.scheduleIDs = scheduleIDs
        self.profile = profile ?? SequenceProfile(kind: deskLock ? .work : .wake, deskLock: deskLock)
    }

    private enum CodingKeys: String, CodingKey { case key, start, end, alarms, isTest, deskLock, label, scheduleIDs, profile, departed }

    public var kind: CommitmentKind { profile.kind }
    /// Running at `now` (started, not past its last alarm).
    public func isRunning(at now: Date) -> Bool { start <= now && now <= end.addingTimeInterval(30) }

    /// Tolerant decoding: a record missing `alarms` or `isTest` still loads, so one odd entry can
    /// never make the whole ledger unreadable (which would turn every alarm into an orphan).
    /// Ledgers written by v1.0 have no deskLock/label/scheduleIDs/profile: they decode as wake
    /// sequences (the engine adopts schedule IDs from the plan on the next reconcile).
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.decode(String.self, forKey: .key)
        start = try c.decode(Date.self, forKey: .start)
        end = try c.decode(Date.self, forKey: .end)
        alarms = try c.decodeIfPresent([UUID: Date].self, forKey: .alarms) ?? [:]
        isTest = try c.decodeIfPresent(Bool.self, forKey: .isTest) ?? false
        deskLock = try c.decodeIfPresent(Bool.self, forKey: .deskLock) ?? false
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        scheduleIDs = try c.decodeIfPresent([UUID].self, forKey: .scheduleIDs) ?? []
        profile = try c.decodeIfPresent(SequenceProfile.self, forKey: .profile)
            ?? SequenceProfile(kind: deskLock ? .work : .wake, deskLock: deskLock)
        departed = try c.decodeIfPresent([UUID: Date].self, forKey: .departed) ?? [:]
    }

    /// Every ID this sequence ever armed that may still exist in AlarmKit: live plus departed.
    public var everyID: [UUID: Date] { departed.merging(alarms) { _, live in live } }

    /// True if `other` is (a copy of) the same commitment: they share a schedule, or one of them
    /// has no schedule IDs (v1.0/v1.1 record) and they end the same way (iPhone vs Mac).
    public func isSameCommitment(as other: ArmedOccurrence) -> Bool {
        if scheduleIDs.isEmpty || other.scheduleIDs.isEmpty { return deskLock == other.deskLock }
        return !Set(scheduleIDs).isDisjoint(with: other.scheduleIDs)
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
    /// Sessions ended by I'M UP / override / emergency, with every pulse ID they owned
    /// (fix/dismissal-lifecycle, DismissalLifecycle.swift). Persisted BEFORE any cancel is issued.
    /// Reconcile never re-arms them and stops/cancels any of their IDs still in AlarmKit, even
    /// ringing or imminent ones. Pruned a day after the session's end.
    public var tombstones: [String: SessionTombstone] = [:]
    /// Sequences reconcile dropped (finished) while they still had `departed` IDs, kept with
    /// those IDs only (`alarms` empty) so that a hidden pulse surfacing after the session ended
    /// can still be attributed to it by I'M UP (review m1). Never armed, never counted as
    /// present; pruned a day after the session's end. Absent in v1.2 ledgers.
    public var retired: [String: ArmedOccurrence] = [:]

    public init() {}

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        occurrences = try c.decodeIfPresent([String: ArmedOccurrence].self, forKey: .occurrences) ?? [:]
        dismissed = try c.decodeIfPresent([String: Date].self, forKey: .dismissed) ?? [:]
        dismissedWindows = try c.decodeIfPresent([DismissedWindow].self, forKey: .dismissedWindows) ?? []
        tombstones = try c.decodeIfPresent([String: SessionTombstone].self, forKey: .tombstones) ?? [:]
        retired = try c.decodeIfPresent([String: ArmedOccurrence].self, forKey: .retired) ?? [:]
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
        isDismissed(key: occ.key, start: occ.start, end: occ.end, scheduleIDs: occ.scheduleIDs)
    }

    /// True if `key` was ended, or `start...end` overlaps a window that ends this commitment:
    /// an unscoped (legacy / untracked) window, or windows that together cover every schedule in
    /// `scheduleIDs`. A record with no schedule IDs (v1.0/v1.1, not yet adopted) is ended by any
    /// overlapping window, as on the release candidate.
    public func isDismissed(key: String, start: Date, end: Date, scheduleIDs: [UUID] = []) -> Bool {
        if dismissed[key] != nil { return true }   // tombstones act on IDs only (never change re-arm rules)
        let overlapping = dismissedWindows.filter { start <= $0.end && end >= $0.start }
        if overlapping.isEmpty { return false }
        if scheduleIDs.isEmpty || overlapping.contains(where: { $0.scheduleIDs.isEmpty }) { return true }
        let ended = Set(overlapping.flatMap(\.scheduleIDs))
        return scheduleIDs.allSatisfy(ended.contains)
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
        retired = retired.filter { $0.value.end > now.addingTimeInterval(-86_400) }
    }

    /// Reconcile drops finished/unwanted sequences: their `departed` IDs (not tombstoned) are
    /// kept in `retired` for a day so a late-surfacing hidden pulse can still be attributed.
    public mutating func drop(_ keys: Set<String>) {
        let tombstoned = tombstonedIDs
        for key in keys {
            guard let occ = occurrences.removeValue(forKey: key) else { continue }
            let departed = occ.departed.filter { !tombstoned.contains($0.key) }
            guard !occ.isTest, !departed.isEmpty else { continue }
            var r = retired[key] ?? occ
            r.alarms = [:]
            r.departed = (retired[key]?.departed ?? [:]).merging(departed) { a, _ in a }
            retired[key] = r
        }
    }

    /// Every pulse ID of every tombstoned (dismissed) session.
    public var tombstonedIDs: Set<UUID> { Set(tombstones.values.flatMap { $0.ids.keys }) }

    /// The dismissed session an ID belonged to, if any.
    public func tombstone(for id: UUID) -> SessionTombstone? {
        tombstones.values.first { $0.ids[id] != nil }
    }

    /// Ledger IDs AlarmKit no longer lists: removed from `alarms` (so they are never counted as
    /// present or re-armed differently than before) but remembered in `departed`, so ending the
    /// morning can still stop and cancel them if they were only hidden.
    public mutating func forget(_ ids: Set<UUID>) {
        guard !ids.isEmpty else { return }
        for key in occurrences.keys {
            guard let occ = occurrences[key] else { continue }
            let gone = occ.alarms.filter { ids.contains($0.key) }
            if gone.isEmpty { continue }
            occurrences[key]?.alarms = occ.alarms.filter { !ids.contains($0.key) }
            occurrences[key]?.departed.merge(gone) { a, _ in a }
        }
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
    /// IDs of dismissed (tombstoned) sessions still in AlarmKit: stopped (if alerting) and
    /// cancelled whatever their state (fix/dismissal-lifecycle). Also contained in `cancel`.
    public var tombstoned: Set<UUID> = []
    /// Of `tombstoned`, those alerting now (stop, then cancel).
    public var stop: Set<UUID> = []
    /// Keys of wanted occurrences left out because they were ended (dismissed / tombstoned)
    /// and are still running or upcoming today: diagnostics only.
    public var skippedDismissed: [String] = []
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

    public var isNoOp: Bool { cancel.isEmpty && stop.isEmpty && dropKeys.isEmpty && toSchedule.isEmpty }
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
                            lead: TimeInterval = defaultLead,
                            forceFirstFuture: Bool = true) -> ReconcilePlan {
        var plan = ReconcilePlan()
        let systemByID = Dictionary(system.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let known = ledger.allIDs
        let cutoff = now.addingTimeInterval(lead)

        // 0. Dismissed sessions (fix/dismissal-lifecycle): any of their pulses still in AlarmKit
        //    is stopped and cancelled, ringing or imminent included. The person ended that
        //    morning; without this, a pulse whose cancel failed (or that was hidden behind another
        //    alarm) became an untracked "orphan", which step 1 protects while anything rings or
        //    when it is due within `lead`, so it rang. IDs are unique per pulse, so another
        //    tracked morning is never affected (untracked orphans that were in the ended window
        //    at I'M UP were tombstoned with it, as I'M UP already cancelled them before).
        let tombstonedIDs = ledger.tombstonedIDs.subtracting(known)
        for alarm in system where tombstonedIDs.contains(alarm.id) {
            plan.tombstoned.insert(alarm.id)
            plan.cancel.insert(alarm.id)
            if alarm.isAlerting { plan.stop.insert(alarm.id) }
        }

        // 1. Orphans: AlarmKit alarms WakeLock has no record of (e.g. after a crash mid-arm).
        //    Future ones are cancelled and re-created under the ledger. Ringing or imminent ones
        //    are left alone, and while anything is ringing no orphan is touched at all: never
        //    silence a wake-up because of bookkeeping.
        let anyRinging = system.contains { $0.isAlerting && !tombstonedIDs.contains($0.id) }
        for alarm in system where !known.contains(alarm.id) && !tombstonedIDs.contains(alarm.id) && !anyRinging {
            if alarm.isAlerting { continue }
            if let fire = alarm.fireDate, fire <= cutoff { continue }
            plan.cancel.insert(alarm.id)
        }

        // 2. Ledger IDs that no longer exist in AlarmKit.
        for id in known where systemByID[id] == nil { plan.forget.insert(id) }

        // 3. Choose the rolling horizon within the alarm budget. Running/imminent occurrences
        //    are always kept; the first future one is chosen even if over budget, unless
        //    `forceFirstFuture` is false (the engine passes false while a running sequence's
        //    remaining alarms already use the total pending cap: see AlarmBudget).
        var used = 0
        var haveFuture = false
        var overBudget = false
        // A sequence that has already started is never replaced by an edited twin: changing a
        // commitment's time, mode or dismissal device while it runs can't be used to escape it.
        let runningArmed = ledger.occurrences.values.filter { !$0.isTest && $0.start <= cutoff && $0.end >= now }
        for occ in desired where occ.end >= now {
            if ledger.isDismissed(occ) {
                if occ.start <= now.addingTimeInterval(lead) { plan.skippedDismissed.append(occ.key) }
                continue
            }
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
            if (!haveFuture && forceFirstFuture) || used + occ.count <= budget {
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
            let dismissed = ledger.isDismissed(key: key, start: armed.start, end: armed.end, scheduleIDs: armed.scheduleIDs)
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
            // Only a copy of the SAME commitment counts: an unrelated work session running at the
            // same time must not make a never-armed wake-up start late.
            let overlapsTracked = ledger.occurrences.values.contains {
                !$0.isTest && $0.key != occ.key && $0.start <= occ.end && $0.end >= occ.start
                    && ($0.scheduleIDs.isEmpty || occ.scheduleIDs.isEmpty || !Set($0.scheduleIDs).isDisjoint(with: occ.scheduleIDs))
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
    /// `matching` restricts the candidates (commitments are independent: I'M UP looks only at
    /// iPhone-dismissed sequences, Mac proof only at Desk Lock ones).
    public static func endTarget(ledger: Ledger, system: [SystemAlarm], now: Date,
                                 earlyWindow: TimeInterval,
                                 matching: (ArmedOccurrence) -> Bool = { _ in true }) -> ArmedOccurrence? {
        let present = Set(system.map(\.id))
        let alerting = Set(system.filter(\.isAlerting).map(\.id))
        // Review m1: a departed (hidden) pulse that surfaces alerting belongs to its sequence,
        // even when that sequence has no listed alarm left or was already dropped (`retired`).
        let surfaced = alerting.subtracting(ledger.tombstonedIDs)
        let departedRinging: (ArmedOccurrence) -> Bool = { $0.departed.keys.contains(where: surfaced.contains) }
        let live = ledger.occurrences.values.filter {
            matching($0) && ($0.alarms.keys.contains(where: present.contains) || departedRinging($0))
        }
        let retired = ledger.retired.values.filter { matching($0) && ledger.occurrences[$0.key] == nil && departedRinging($0) }
        if let ringing = (live + retired).filter({ $0.alarms.keys.contains(where: alerting.contains) || departedRinging($0) })
            .min(by: { $0.start < $1.start }) {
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
    /// `inProgress`: an earlier end is still running (retries / verification); a press then is
    /// always a repeat (review m2), so it can never go on to end a backup within the hour.
    public static func isRepeatPress(lastEnded: Date?, now: Date, anyRinging: Bool,
                                     window: TimeInterval = repeatPressWindow, inProgress: Bool = false) -> Bool {
        if inProgress { return true }
        guard !anyRinging, let last = lastEnded else { return false }
        return now >= last && now.timeIntervalSince(last) < window
    }

    /// What one end action (I'M UP, Desk Lock proof, override) does. Pure: the engine applies it.
    ///  - `matching`: which tracked sequences this action may end (see `endTarget`).
    ///  - `includeUntracked`: whether untracked alarms (e.g. left by a crash mid-arm) are ended
    ///    too. True for I'M UP and the override; Mac proof never ends untracked alarms.
    ///  - `untrackedScope`: when only untracked alarms are ended, the schedules whose window is
    ///    recorded as ended. nil = unscoped (release-candidate behaviour); [] = record nothing.
    /// Only alarms of the ended sequence (and its re-keyed copies, and untracked ones in its
    /// window) are stopped: another commitment ringing at the same time keeps ringing.
    public static func endPlan(ledger: Ledger, system: [SystemAlarm], now: Date,
                               earlyWindow: TimeInterval, span: TimeInterval,
                               matching: (ArmedOccurrence) -> Bool = { _ in true },
                               includeUntracked: Bool = true,
                               untrackedScope: [UUID]? = nil,
                               recentlyStopped: Set<UUID> = []) -> EndPlan {
        var plan = EndPlan()
        let known = ledger.allIDs
        let alerting = system.filter(\.isAlerting)
        let untrackedAlerting = includeUntracked ? alerting.filter { !known.contains($0.id) } : []
        let target = endTarget(ledger: ledger, system: system, now: now, earlyWindow: earlyWindow, matching: matching)
        plan.target = target
        // Nothing tracked to end and nothing untracked ringing: a no-op. In particular it records
        // no dismissal window, so a stray press can never suppress a later morning.
        if target == nil && untrackedAlerting.isEmpty { return plan }

        // The window this press ends: the target sequence, or (if only untracked alarms are
        // ringing) the ringing alarms plus the next `span` of untracked ones.
        let windowStart = target?.start ?? (untrackedAlerting.compactMap(\.fireDate).min() ?? now)
        let windowEnd = target?.end ?? now.addingTimeInterval(span)
        let orphans = includeUntracked ? system.filter {
            !known.contains($0.id)
                && ($0.isAlerting || ($0.fireDate.map { $0 >= windowStart && $0 <= windowEnd.addingTimeInterval(60) } ?? false))
        }.map(\.id) : []
        // Departed IDs (no longer listed, possibly hidden behind another alarm) are cancelled too:
        // cancelling an ID that is really gone is a harmless no-op (fix/dismissal-lifecycle).
        var owned: [UUID: Date] = target?.everyID ?? [:]
        // Any other tracked copy of the SAME commitment (re-keyed mid-sequence by a settings,
        // schedule or time-zone change) ends with it, instead of pulsing until the next
        // reconcile. Other commitments overlapping it are untouched.
        if let target, !target.isTest {
            for other in ledger.occurrences.values
            where !other.isTest && other.key != target.key && other.start <= target.end && other.end >= target.start
                && target.isSameCommitment(as: other) {
                owned.merge(other.everyID) { a, _ in a }
            }
        }
        // Review M2: only pulses that can still matter get an AlarmKit call: everything listed
        // (or alerting), plus unlisted (departed / stale) ones due within the recent window that
        // WakeLock did not see ring and stop. The rest join the tombstone only, so if one
        // surfaces later the guard and reconcile still stop it.
        let eager = DismissalScope.eager(owned, listed: Set(system.map(\.id)), now: now, recentlyStopped: recentlyStopped)
        plan.cancel = eager.union(orphans)
        plan.tombstoneOnly = Set(owned.keys).subtracting(plan.cancel)
        plan.stop = Set(alerting.map(\.id)).intersection(plan.cancel)
        // Pulses already due (fire date passed, or within 5 s) that AlarmKit does not report as
        // alerting: reported to sit hidden in `.alerting` behind another alarm (e.g. Clock) or
        // to be published late. They get stop() as well as cancel() (fix/dismissal-lifecycle).
        let systemFire = Dictionary(system.map { ($0.id, $0.fireDate) }, uniquingKeysWith: { a, _ in a })
        var fireOf: [UUID: Date] = owned
        for occ in ledger.occurrences.values { fireOf.merge(occ.everyID) { a, _ in a } }
        let dueBy = now.addingTimeInterval(5)
        plan.stopDue = Set(plan.cancel.filter { id in
            guard !plan.stop.contains(id) else { return false }
            let fire = (systemFire[id] ?? nil) ?? fireOf[id]
            return fire.map { $0 <= dueBy } ?? false
        })
        if let target {
            // A Quick Test is just removed: recording its window would suppress any real
            // morning that overlaps it.
            if !target.isTest {
                plan.dismissKey = target.key
                plan.dismissWindow = DismissedWindow(start: target.start, end: target.end, scheduleIDs: target.scheduleIDs)
            }
        } else if let scope = untrackedScope {
            if !scope.isEmpty { plan.dismissWindow = DismissedWindow(start: windowStart, end: windowEnd, scheduleIDs: scope) }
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
    /// Alarms to cancel: the target's (live and departed), plus untracked ones in its window.
    public var cancel: Set<UUID> = []
    /// Alarms in `cancel` that are already due but not reported alerting: stop() them too
    /// (they may be hidden behind another alarm). Disjoint from `stop`.
    public var stopDue: Set<UUID> = []
    /// Pulses of the ended sequence that get NO AlarmKit call (unlisted and older than
    /// `DismissalScope.recentWindow`, or seen ringing and stopped): tombstoned only (review M2).
    public var tombstoneOnly: Set<UUID> = []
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
