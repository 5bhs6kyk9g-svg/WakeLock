// Dismissal lifecycle and re-arm batching for the feature/commitments line
// (docs/validation/COMMITMENTS_FIELD_FIXES.md, issue 3).
//
// Ported from fix/precompile-audit (DISMISSAL_LIFECYCLE.md section 7; commits 4aaf419, 7480fe6),
// reduced to the parts the field bug needs and adapted to this line's engine:
//  - A session TOMBSTONE (every pulse ID of the ended session) is persisted BEFORE any
//    stop/cancel, so a suspension or kill right after I'M UP can't leave the rest of the session
//    armed. This line used to remove the session from the ledger first and cancel afterwards in a
//    detached task; when iOS suspended the app (owner left right after I'M UP) the cancels froze,
//    and on a relaunch the survivors were "untracked orphans", which reconcile protects while
//    ringing or imminent, so they kept ringing on the Watch.
//  - Reconcile step 0 (Reconciler.plan) stops and cancels tombstoned IDs, ringing ones included.
//  - The engine cancels listed pulses earliest first, gives feedback, then verifies with backoff
//    and re-sweeps for a few minutes under a background task.
// Pure logic; AlarmEngine applies it.
import Foundation

/// Every pulse of one ended session. Persisted in `Ledger.tombstones`.
public struct SessionTombstone: Codable, Hashable, Sendable {
    public var key: String
    public var start: Date
    public var end: Date
    public var scheduleIDs: [UUID]
    /// Pulse ID → scheduled fire date.
    public var ids: [UUID: Date]
    public var dismissedAt: Date
    /// "imup", "desk", "override", "emergency", "late-arm".
    public var reason: String

    public init(key: String, start: Date, end: Date, scheduleIDs: [UUID] = [], ids: [UUID: Date],
                dismissedAt: Date, reason: String) {
        self.key = key; self.start = start; self.end = end; self.scheduleIDs = scheduleIDs
        self.ids = ids; self.dismissedAt = dismissedAt; self.reason = reason
    }

    /// 1-based pulse number of `id` (by fire date), for log lines.
    public func pulseNumber(of id: UUID) -> Int? {
        guard let d = ids[id] else { return nil }
        return ids.values.filter { $0 < d }.count + 1
    }
}

/// What ending one session does, decided before any AlarmKit call.
public struct DismissalPlan: Equatable, Sendable {
    /// The ledger to PERSIST FIRST.
    public var ledgerAfter: Ledger
    public var tombstone: SessionTombstone?
    /// stop(id:) these first: alerting, or due within 5 s (maybe hidden behind another alert).
    public var stop: [UUID]
    /// Then cancel(id:) these, in this order: listed pulses first, earliest first, so if iOS
    /// suspends the app mid-pass the imminent pulses are already gone.
    public var cancelOrder: [UUID]
    /// In the tombstone but given no call now (unlisted and due long ago; bounded, review M2).
    public var tombstoneOnly: Set<UUID>

    /// Unlisted pulses due longer ago than this get no AlarmKit call at the dismissal (they
    /// fired; a late I'M UP would otherwise issue hundreds of calls before feedback). They are
    /// still tombstoned, so reconcile and the guard end them if they ever show up.
    public static let recentWindow: TimeInterval = 600

    /// `target`: the session being ended (nil: only untracked alarms). `orphans`: untracked
    /// alarms I'M UP / override also ends (alerting, or due inside the ended window).
    /// `trackWindow`: false for tests and legacy sequences without schedule IDs, which record only
    /// their key (an unscoped window would suppress every commitment overlapping it).
    /// Keeps this line's rules: the target leaves the ledger, its key (and scoped window) is
    /// recorded as dismissed. Adds the tombstone.
    public static func make(target: ArmedOccurrence?, orphans: [SystemAlarm], ledger: Ledger, system: [SystemAlarm],
                            now: Date, reason: String) -> DismissalPlan {
        var after = ledger
        var fire: [UUID: Date] = target?.alarms ?? [:]
        for o in orphans { fire[o.id] = o.fireDate ?? fire[o.id] ?? now }
        for a in system where fire[a.id] != nil { if let f = a.fireDate { fire[a.id] = f } }
        guard !fire.isEmpty || target != nil else {
            return DismissalPlan(ledgerAfter: ledger, tombstone: nil, stop: [], cancelOrder: [], tombstoneOnly: [])
        }
        if let t = target {
            if t.isTest || t.scheduleIDs.isEmpty {
                after.dismissed[t.key] = t.end
            } else {
                after.dismiss(key: t.key, start: t.start, end: t.end, scheduleIDs: t.scheduleIDs)
            }
            after.occurrences[t.key] = nil
        }
        var tomb: SessionTombstone?
        if !fire.isEmpty {
            let key = target?.key ?? "untracked-\(Int(now.timeIntervalSince1970))"
            var ids = fire
            if let old = after.tombstones[key] { ids.merge(old.ids) { a, _ in a } }
            let start = target?.start ?? ids.values.min() ?? now
            let end = max(target?.end ?? now, ids.values.max() ?? now)
            tomb = SessionTombstone(key: key, start: start, end: end, scheduleIDs: target?.scheduleIDs ?? [],
                                    ids: ids, dismissedAt: now, reason: reason)
            after.tombstones[key] = tomb
        }
        let listed = Set(system.map(\.id))
        let alerting = Set(system.filter(\.isAlerting).map(\.id))
        let from = now.addingTimeInterval(-recentWindow)
        let eager = Set(fire.filter { id, f in listed.contains(id) || f >= from }.keys)
        let dueBy = now.addingTimeInterval(5)
        let stop = eager.filter { alerting.contains($0) || (fire[$0].map { $0 <= dueBy } ?? false) }
        return DismissalPlan(ledgerAfter: after, tombstone: tomb,
                             stop: order(stop, fire: fire, listed: listed, alerting: alerting),
                             cancelOrder: order(eager, fire: fire, listed: listed, alerting: alerting),
                             tombstoneOnly: Set(fire.keys).subtracting(eager))
    }

    /// Alerting first, then listed, then by fire date (earliest first).
    public static func order(_ ids: Set<UUID>, fire: [UUID: Date], listed: Set<UUID>, alerting: Set<UUID> = []) -> [UUID] {
        ids.sorted { a, b in
            let ra = alerting.contains(a) ? 0 : listed.contains(a) ? 1 : 2
            let rb = alerting.contains(b) ? 0 : listed.contains(b) ? 1 : 2
            if ra != rb { return ra < rb }
            return (fire[a] ?? .distantFuture, a.uuidString) < (fire[b] ?? .distantFuture, b.uuidString)
        }
    }

    /// Emergency disarm: tombstones for the sessions it stops (running or ringing), persisted
    /// before its sweeps, so an interrupted disarm can't leave a running session ringing.
    public static func tombstoning(_ occs: [ArmedOccurrence], in ledger: Ledger, now: Date, reason: String) -> Ledger {
        var l = ledger
        for occ in occs where !occ.alarms.isEmpty {
            var ids = occ.alarms
            if let old = l.tombstones[occ.key] { ids.merge(old.ids) { a, _ in a } }
            l.tombstones[occ.key] = SessionTombstone(key: occ.key, start: occ.start, end: max(occ.end, ids.values.max() ?? occ.end),
                                                     scheduleIDs: occ.scheduleIDs, ids: ids, dismissedAt: now, reason: reason)
        }
        return l
    }
}

/// Verification after a dismissal's calls, and the post-dismissal re-sweeps.
public enum DismissalVerify {
    /// Backoff between re-reads while anything is left (~3.75 s worst case). Runs AFTER the
    /// feedback, inside the background task.
    public static let retryDelays: [TimeInterval] = [0.25, 0.5, 1.0, 2.0]
    /// Re-sweeps (seconds after the dismissal, or after a Stop on a surviving pulse) while the
    /// process lives. Covers the reported 20 s – several minutes late publication of hidden alerts.
    public static let sweepOffsets: [TimeInterval] = [3, 10, 20, 30, 45, 60, 90, 120, 180, 300]

    public static func remaining(of ids: Set<UUID>, in system: [SystemAlarm]) -> [SystemAlarm] {
        system.filter { ids.contains($0.id) }
    }
}

public enum PostDismissalGuard {
    /// Tombstoned pulses still in AlarmKit (never an ID a live ledger session owns).
    public static func hits(ledger: Ledger, system: [SystemAlarm]) -> [SystemAlarm] {
        guard !ledger.tombstones.isEmpty else { return [] }
        let dead = ledger.tombstonedIDs.subtracting(ledger.allIDs)
        return system.filter { dead.contains($0.id) }
            .sorted { ($0.isAlerting ? 0 : 1, $0.fireDate ?? .distantPast) < ($1.isAlerting ? 0 : 1, $1.fireDate ?? .distantPast) }
    }

    /// True while timed re-sweeps should continue, counted from `since` (a Stop on a surviving
    /// pulse restarts them later than the dismissal).
    public static func sweepActive(_ t: SessionTombstone, now: Date, since: Date? = nil) -> Bool {
        let from = max(t.dismissedAt, since ?? t.dismissedAt)
        return now.timeIntervalSince(from) <= (DismissalVerify.sweepOffsets.last ?? 0) + 1
    }
}

extension Ledger {
    /// An arming pass that was awaiting AlarmKit while its session was ended created `ids`
    /// (AlarmEngine.apply aborts and cancels them). They join that session's tombstone so, if the
    /// abort's cancel fails, reconcile still ends them instead of protecting them as orphans.
    public mutating func tombstoneLateArmed(key: String, start: Date, end: Date, scheduleIDs: [UUID], ids: [UUID: Date], now: Date) {
        guard !ids.isEmpty else { return }
        if tombstones[key] != nil {
            tombstones[key]?.ids.merge(ids) { a, _ in a }
        } else {
            tombstones[key] = SessionTombstone(key: key, start: start, end: max(end, ids.values.max() ?? end),
                                               scheduleIDs: scheduleIDs, ids: ids, dismissedAt: now, reason: "late-arm")
        }
    }
}

/// Re-arming (resume after Emergency disarm, sound change, a new horizon) schedules hundreds of
/// AlarmKit alarms one call at a time. These rules keep it bounded and visible.
public enum ArmBatching {
    /// Alarms per batch: the ledger is saved, progress published and the main actor yielded at
    /// every batch boundary (was: progress every 20, save every 60, no yield).
    public static let batchSize = 30
    /// Concurrent schedule(id:configuration:) calls. 1 on purpose: Apple's AlarmKit reference
    /// documents `AlarmManager` as a plain class (no Sendable conformance) and says nothing about
    /// calling `schedule(id:configuration:)` concurrently, so a TaskGroup fan-out would be a guess.
    public static let concurrency = 1

    /// Arming order: sessions earliest first, each session's missing pulses earliest first, so an
    /// interrupted pass (app left, background time over) has armed the next session first.
    public static func ordered(_ requests: [ScheduleRequest]) -> [ScheduleRequest] {
        requests.enumerated()
            .sorted { ($0.element.occurrence.start, $0.offset) < ($1.element.occurrence.start, $1.offset) }
            .map { r in ScheduleRequest(occurrence: r.element.occurrence, missing: r.element.missing.sorted()) }
    }

    /// True after the `done`-th alarm of `total` if a checkpoint (save, progress, yield) is due.
    public static func isCheckpoint(done: Int, total: Int, size: Int = batchSize) -> Bool {
        done > 0 && (done % max(size, 1) == 0 || done == total)
    }

    /// The batches a pass of `total` alarms is split into (sizes), for the progress text and tests.
    public static func batchSizes(total: Int, size: Int = batchSize) -> [Int] {
        guard total > 0 else { return [] }
        let s = max(size, 1)
        return stride(from: 0, to: total, by: s).map { min(s, total - $0) }
    }
}
