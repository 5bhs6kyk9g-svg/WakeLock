// Dismissal lifecycle (fix/dismissal-lifecycle, docs/validation/DISMISSAL_LIFECYCLE.md).
//
// Ending a morning (I'M UP, Desk proof, override, emergency) must end EVERY pulse of that wake
// session and nothing else. Field report 7 Dec: after I'M UP "all stopped", then ~1 min later
// three more pulses of the same morning rang, each needing a manual stop. Pulses that came due
// while a Clock alarm was presented are reported to sit hidden in `.alerting` and surface later;
// a single snapshot-and-cancel can miss them, and the follow-up reconcile then treated any
// survivor as an untracked orphan that it protects while ringing or imminent.
//
// Pure decisions here; AlarmEngine applies them:
//  1. A session-wide TOMBSTONE (every pulse ID the session ever owned, live or departed) is
//     written into the ledger and persisted BEFORE any stop/cancel is issued.
//  2. Reconcile honours it (Reconciler step 0): tombstoned IDs still in AlarmKit are stopped and
//     cancelled, ringing or imminent included (also across relaunch). Re-arm rules are unchanged:
//     the existing `dismissed` key + window (written in the same first save) keep the morning
//     from being re-armed; the tombstone only acts on the session's own pulse IDs.
//  3. Verify after cancel: re-read AlarmKit, retry with backoff, log requested vs confirmed.
//  4. Post-dismissal guard: any tombstoned pulse seen in AlarmKit (alarmUpdates, refresh, the
//     stop intent) is stopped + cancelled at once and logged as a "post-dismissal alert".
//  5. Delivery timing: lateness of every observed alert vs its scheduled fire date.
import Foundation

/// Flags for the dismissal-lifecycle work. See DISMISSAL_LIFECYCLE.md for why each default is safe.
public enum DismissalLifecycleFlags {
    /// Guard + timed re-sweeps for a few minutes after a dismissal, while the app process lives.
    /// They only ever stop/cancel IDs recorded in a tombstone (the dismissed session's own
    /// pulses, unique UUIDs), so no other morning can be touched. ON (narrow fix for 7 Dec).
    public static let postDismissalGuard = true
    /// Also stop UNTRACKED alarms that start alerting inside a dismissed window after the
    /// dismissal (e.g. left by a crash mid-arm). Speculative: such an alarm cannot be attributed
    /// to the dismissed session with certainty. OFF: logged only.
    public static let guardUntrackedInWindow = false
}

/// Every pulse of one ended session. Persisted in `Ledger.tombstones`.
public struct SessionTombstone: Codable, Hashable, Sendable {
    public var key: String
    public var start: Date
    public var end: Date
    public var scheduleIDs: [UUID]
    /// Pulse ID → scheduled fire date (nil-free: unknown dates use the session start).
    public var ids: [UUID: Date]
    public var dismissedAt: Date
    /// "imup", "desk", "override", "emergency", "emergency-wake", "test".
    public var reason: String

    public init(key: String, start: Date, end: Date, scheduleIDs: [UUID] = [], ids: [UUID: Date],
                dismissedAt: Date, reason: String) {
        self.key = key; self.start = start; self.end = end; self.scheduleIDs = scheduleIDs
        self.ids = ids; self.dismissedAt = dismissedAt; self.reason = reason
    }

    /// 1-based pulse number of `id` in this session (by fire date), for log lines.
    public func pulseNumber(of id: UUID) -> Int? {
        guard let d = ids[id] else { return nil }
        return ids.values.filter { $0 < d }.count + 1
    }
}

/// What applying one EndPlan does to the ledger.
public struct DismissalPlan: Equatable, Sendable {
    /// The ledger to PERSIST FIRST, before any stop/cancel is issued.
    public var ledgerAfter: Ledger
    public var tombstone: SessionTombstone?
    /// stop() these (alerting, or already due and maybe hidden), then cancel() `cancel`.
    public var stop: Set<UUID>
    public var cancel: Set<UUID>

    /// Pure version of what AlarmEngine.endActive did after `Reconciler.endPlan`, plus the
    /// tombstone: the target and its re-keyed copies leave the ledger, the key/window is
    /// recorded as dismissed (unchanged rules), and every ID being stopped/cancelled is recorded
    /// with its fire date. A no-op EndPlan changes nothing (a stray press records nothing).
    public static func make(end: EndPlan, ledger: Ledger, system: [SystemAlarm], now: Date, reason: String) -> DismissalPlan {
        var after = ledger
        let stop = end.stop.union(end.stopDue)
        let cancel = end.cancel.union(stop)
        guard !end.isNoOp else { return DismissalPlan(ledgerAfter: ledger, tombstone: nil, stop: [], cancel: []) }
        var fire: [UUID: Date] = [:]
        for occ in ledger.occurrences.values { fire.merge(occ.everyID) { a, _ in a } }
        for a in system { if let f = a.fireDate, fire[a.id] == nil { fire[a.id] = f } }
        if let t = end.target { after.occurrences[t.key] = nil }
        // Re-keyed copies of the same commitment were cancelled with it: forget them too.
        for (key, armed) in after.occurrences where !armed.alarms.isEmpty && Set(armed.alarms.keys).isSubset(of: cancel) {
            after.occurrences[key] = nil
        }
        if let w = end.dismissWindow {
            if let key = end.dismissKey {
                after.dismiss(key: key, start: w.start, end: w.end, scheduleIDs: w.scheduleIDs)
            } else {
                after.dismissedWindows.append(w)
            }
        }
        var tomb: SessionTombstone?
        if !cancel.isEmpty {
            let start = end.target?.start ?? end.dismissWindow?.start ?? now
            let endDate = end.target?.end ?? end.dismissWindow?.end ?? now
            let key = end.target?.key ?? "untracked-\(Int(now.timeIntervalSince1970))"
            var ids: [UUID: Date] = [:]
            for id in cancel { ids[id] = fire[id] ?? start }
            // A key ended twice (e.g. a second press for leftovers) keeps every ID.
            if var old = after.tombstones[key] { old.ids.merge(ids) { a, _ in a }; ids = old.ids }
            tomb = SessionTombstone(key: key, start: start, end: max(endDate, ids.values.max() ?? endDate),
                                    scheduleIDs: end.target?.scheduleIDs ?? end.dismissWindow?.scheduleIDs ?? [],
                                    ids: ids, dismissedAt: now, reason: reason)
            after.tombstones[key] = tomb
        }
        return DismissalPlan(ledgerAfter: after, tombstone: tomb, stop: stop, cancel: cancel)
    }

    /// Tombstones for sessions an emergency stops (all of their IDs, live and departed). Added
    /// to the ledger and persisted before the emergency sweeps.
    public static func tombstoning(_ occs: [ArmedOccurrence], in ledger: Ledger, now: Date, reason: String) -> Ledger {
        var l = ledger
        for occ in occs where !occ.everyID.isEmpty {
            var ids = occ.everyID
            if let old = l.tombstones[occ.key] { ids.merge(old.ids) { a, _ in a } }
            l.tombstones[occ.key] = SessionTombstone(key: occ.key, start: occ.start, end: occ.end, scheduleIDs: occ.scheduleIDs,
                                                     ids: ids, dismissedAt: now, reason: reason)
        }
        return l
    }
}

/// Verification after a dismissal's stop/cancel calls.
public enum DismissalVerify {
    /// Backoff between re-reads while anything is left (seconds). ~3.75 s worst case, so the
    /// I'M UP hold result is not held up noticeably in the normal (nothing left) case.
    public static let retryDelays: [TimeInterval] = [0.25, 0.5, 1.0, 2.0]
    /// Post-dismissal re-sweeps (seconds after the dismissal), while the process lives.
    /// Covers the reported 20 s – several minute late publication of hidden alerts.
    public static let sweepOffsets: [TimeInterval] = [3, 10, 20, 30, 45, 60, 90, 120, 180, 300]

    /// Alarms of the dismissal still in AlarmKit.
    public static func remaining(of ids: Set<UUID>, in system: [SystemAlarm]) -> [SystemAlarm] {
        system.filter { ids.contains($0.id) }
    }

    /// One line for the Troubleshooting log.
    public static func summary(requested: Int, cancelErrors: Int, left: Int, attempts: Int) -> String {
        "requested \(requested), confirmed gone \(requested - left), still present \(left), "
            + "cancel errors \(cancelErrors) (expected for already-fired pulses), attempts \(attempts)"
    }
}

/// A tombstoned (dismissed) pulse seen in AlarmKit after its dismissal.
public struct PostDismissalHit: Equatable, Sendable {
    public var id: UUID
    public var sessionKey: String
    public var pulse: Int?
    public var fireDate: Date?
    public var isAlerting: Bool
    public var secondsSinceDismissal: TimeInterval
    /// Observed-at minus scheduled fire date (alerting hits only).
    public var lateness: TimeInterval?
}

public enum PostDismissalGuard {
    /// Tombstoned IDs still present in AlarmKit. Alerting ones must be stopped and cancelled,
    /// present ones cancelled. Never returns an ID that isn't in a tombstone.
    public static func hits(ledger: Ledger, system: [SystemAlarm], now: Date) -> [PostDismissalHit] {
        guard !ledger.tombstones.isEmpty else { return [] }
        let live = ledger.allIDs
        var out: [PostDismissalHit] = []
        for a in system where !live.contains(a.id) {
            guard let t = ledger.tombstone(for: a.id) else { continue }
            let fire = a.fireDate ?? t.ids[a.id]
            out.append(PostDismissalHit(id: a.id, sessionKey: t.key, pulse: t.pulseNumber(of: a.id), fireDate: fire,
                                        isAlerting: a.isAlerting, secondsSinceDismissal: now.timeIntervalSince(t.dismissedAt),
                                        lateness: a.isAlerting ? fire.map { now.timeIntervalSince($0) } : nil))
        }
        return out.sorted { ($0.fireDate ?? .distantPast) < ($1.fireDate ?? .distantPast) }
    }

    /// Untracked alarms alerting inside a dismissed session's window after its dismissal
    /// (not attributable with certainty: logged; acted on only with `guardUntrackedInWindow`).
    public static func untrackedInWindow(ledger: Ledger, system: [SystemAlarm], now: Date) -> [UUID] {
        let known = ledger.allIDs.union(ledger.tombstonedIDs)
        return system.filter { a in
            a.isAlerting && !known.contains(a.id) && ledger.tombstones.values.contains { t in
                now >= t.dismissedAt && now <= t.end.addingTimeInterval(600)
                    && (a.fireDate.map { f in f >= t.start && f <= t.end.addingTimeInterval(60) } ?? true)
            }
        }.map(\.id)
    }

    /// True while timed re-sweeps should continue for this tombstone.
    public static func sweepActive(_ t: SessionTombstone, now: Date) -> Bool {
        now.timeIntervalSince(t.dismissedAt) <= (DismissalVerify.sweepOffsets.last ?? 0) + 1
    }
}

/// How late an alert was observed vs its scheduled fire date.
public enum AlertTiming {
    /// Above this the alert is flagged as delivered late (5-s pulses: one interval).
    public static let lateThreshold: TimeInterval = 5
    /// Above this, the likely causes are another alarm being presented (Clock / Sleep schedule:
    /// AlarmKit presents one alert at a time, REPORTED) or locked-device deferral (REPORTED).
    public static let overlapThreshold: TimeInterval = 15

    public static func lateness(fireDate: Date?, observedAt: Date) -> TimeInterval? {
        fireDate.map { observedAt.timeIntervalSince($0) }
    }

    /// Suffix for a RINGING log line, e.g. " (due 06:30:05, +31 s late: another alarm ringing or OS deferral?)".
    public static func describe(fireDate: Date?, observedAt: Date, clock: (Date) -> String) -> String {
        guard let f = fireDate, let late = lateness(fireDate: f, observedAt: observedAt) else { return "" }
        let s = Int(late.rounded())
        if late > overlapThreshold {
            return " (due \(clock(f)), +\(s) s late: another alarm (e.g. Clock) presented first, or OS deferral)"
        }
        if late > lateThreshold { return " (due \(clock(f)), +\(s) s late)" }
        return " (due \(clock(f)), on time)"
    }
}

extension Ledger {
    /// An arming pass that was awaiting AlarmKit while the morning was ended created `ids` for
    /// it (AlarmEngine.apply aborts and cancels them). They join that session's tombstone, so if
    /// the abort's cancel fails they are still stopped/cancelled by reconcile and the guard
    /// instead of surviving as untracked orphans (which reconcile protects while imminent).
    public mutating func tombstoneLateArmed(_ occ: Occurrence, ids: [UUID: Date], now: Date) {
        guard !ids.isEmpty else { return }
        let key: String? = tombstones[occ.key] != nil ? occ.key : tombstones.values.first { t in
            t.start <= occ.end && t.end >= occ.start
                && (t.scheduleIDs.isEmpty || occ.scheduleIDs.isEmpty || !Set(t.scheduleIDs).isDisjoint(with: occ.scheduleIDs))
        }?.key
        if let key {
            tombstones[key]?.ids.merge(ids) { a, _ in a }
        } else {
            tombstones[occ.key] = SessionTombstone(key: occ.key, start: occ.start, end: occ.end, scheduleIDs: occ.scheduleIDs,
                                                   ids: ids, dismissedAt: now, reason: "late-arm")
        }
    }
}
