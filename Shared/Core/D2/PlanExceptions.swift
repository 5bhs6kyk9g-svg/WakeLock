// Direction 2 · Plan: skip today / rest day (ARCHITECTURE §2.2, D1 frame 22 "Skip or rest",
// 55:4779; GUIDANCE §5.17: "A rest day is part of the plan"). Pure, unit-tested.
//
// AUDIT (v1.2, 4 Dec 2026): the engine has NO per-day exception for a repeating schedule. The
// Planner arms every enabled schedule on every matching day; the only existing mechanisms are:
//   - a ONE-OFF commitment can be turned off (`AlarmEngine.setEnabled(id, false)`): that IS a
//     skip, through the existing validated path, so the Plan offers it today;
//   - a repeating commitment can only be turned off for every day (setEnabled) — not a skip.
// One-day skips / rest days for repeating alarms therefore need the additive engine API proposed
// in ARCHITECTURE §3.2. This file holds the pure parts so that change is small and testable:
//   - `PlanExceptionLog`: the record (Codable; persisted by whoever integrates it);
//   - `PlanSkipRules`: who may skip when (strictness allowances);
//   - `PlanSkipFilter.apply`: the ONE call the engine would add after `Planner.occurrences(...)`.
// Everything that depends on it stays behind `UIFlags.oneDaySkips` (OFF until device validation).
// Owner decision 5 Dec 2026: APPROVED subject to engine testing. The engine reads the log through
// `PlanSkipFilter.apply` in `AlarmEngine.reconcileOnce`; `PlanSkipLock` guards each change.
import Foundation

public struct PlanException: Codable, Hashable, Sendable, Identifiable {
    public enum Kind: Codable, Hashable, Sendable {
        /// One occurrence of one commitment (schedule UUID string), on `day`.
        case skip(commitmentID: String)
        /// Every commitment that respects rest days pauses on `day`.
        case restDay
    }

    public var id: UUID
    public var kind: Kind
    /// The occurrence's START day (ARCHITECTURE §1.2: a window belongs to the day it starts).
    public var day: DayStamp
    public var createdAt: Date

    public init(id: UUID = UUID(), kind: Kind, day: DayStamp, createdAt: Date) {
        self.id = id
        self.kind = kind
        self.day = day
        self.createdAt = createdAt
    }
}

public struct PlanExceptionLog: Codable, Equatable, Sendable {
    public var entries: [PlanException]

    public init(entries: [PlanException] = []) { self.entries = entries }

    public func isRestDay(_ day: DayStamp) -> Bool {
        entries.contains { $0.day == day && $0.kind == .restDay }
    }

    public func isSkipped(_ commitmentID: String, on day: DayStamp) -> Bool {
        entries.contains { $0.day == day && $0.kind == .skip(commitmentID: commitmentID) }
    }

    /// Skips (not rest days) recorded for days in the Monday-first week containing `day`.
    public func skipsInWeek(containing day: DayStamp, calendar: Calendar) -> Int {
        guard let date = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) else { return 0 }
        let week = Set(PlanBuilder.week(containing: date, calendar: calendar))
        return entries.filter { e in
            if case .skip = e.kind { return week.contains(e.day) }
            return false
        }.count
    }

    public var restDays: Set<DayStamp> {
        Set(entries.filter { $0.kind == .restDay }.map(\.day))
    }

    public mutating func add(_ e: PlanException) {
        guard !entries.contains(where: { $0.day == e.day && $0.kind == e.kind }) else { return }
        entries.append(e)
    }

    public mutating func remove(kind: PlanException.Kind, day: DayStamp) {
        entries.removeAll { $0.day == day && $0.kind == kind }
    }

    /// Drops entries for days before `today` minus `keepDays` (so the record stays small).
    public mutating func prune(before today: DayStamp, keepDays: Int = 14, calendar: Calendar) {
        guard let t = calendar.date(from: DateComponents(year: today.year, month: today.month, day: today.day)),
              let cut = calendar.date(byAdding: .day, value: -keepDays, to: t) else { return }
        let cutoff = DayStamp(cut, calendar: calendar)
        entries.removeAll { $0.day < cutoff }
    }
}

// MARK: - Rules

public enum PlanSkipRules {
    /// Committed: up to 2 skips per week, before the occurrence starts (ARCHITECTURE §5).
    public static let committedWeeklyAllowance = 2

    public enum Verdict: Equatable, Sendable {
        /// Allowed. `note` reads e.g. "Committed · before 9:00 AM · 1 of 2 skips left this week".
        case allowed(note: String)
        case refused(reason: String)

        public var isAllowed: Bool { if case .allowed = self { return true } else { return false } }
    }

    /// May the occurrence starting at `start` be skipped now? Recorded as `skipped`: neither kept
    /// nor missed. Skips are only ever made before the occurrence starts, so a skip can never act
    /// as a snooze for a ringing or running alarm.
    public static func canSkip(strictness: Strictness?, start: Date, now: Date, skipsThisWeek: Int,
                               calendar: Calendar, style: D2Format.ClockStyle) -> Verdict {
        let startText = D2Format.time(start, calendar: calendar, style: style)
        guard now < start else {
            return .refused(reason: "It has already started. A skip is made before \(startText).")
        }
        switch strictness {
        case nil, .flexible?:
            return .allowed(note: (strictness.map { $0.title + D2Format.separator } ?? "") + "before \(startText)")
        case .committed?:
            let left = committedWeeklyAllowance - skipsThisWeek
            guard left > 0 else {
                return .refused(reason: "Committed allows \(committedWeeklyAllowance) skips a week. Both are used.")
            }
            return .allowed(note: "Committed\(D2Format.separator)before \(startText)\(D2Format.separator)\(left - 1) of \(committedWeeklyAllowance) skips left this week")
        case .lockedIn?:
            // "Locked In commitments can only be skipped the evening before."
            guard now < calendar.startOfDay(for: start) else {
                return .refused(reason: "Locked In commitments can only be skipped the evening before.")
            }
            return .allowed(note: "Locked In\(D2Format.separator)set the evening before")
        }
    }

    /// Skipping a nested exception (e.g. only the Creator window) TIGHTENS its parent: always allowed.
    public static let tighteningSkipNote = "Tightens the parent commitment. Always allowed, at any strictness."

    /// Commitments a rest day pauses on that day.
    public static func pausedByRestDay(_ cs: [PlanCommitment]) -> [PlanCommitment] {
        cs.filter { $0.type.respectsRestDays }
    }

    /// The existing v1.2 path for skipping one occurrence of an alarm-backed commitment.
    public enum V12Path: Equatable, Sendable {
        /// A one-off: turn it off with `setEnabled(id, false)` (existing, validated).
        case turnOffOneOff
        /// A repeating schedule: no existing mechanism. Needs `PlanFeatureGate.oneDaySkips`.
        case needsEngineSupport
        /// Not alarm-backed (no store in v1.2).
        case notAvailable
    }

    public static func v12Path(for c: PlanCommitment) -> V12Path {
        guard c.type.isAlarmBacked, c.scheduleID != nil else { return .notAvailable }
        return c.isOneOff ? .turnOffOneOff : .needsEngineSupport
    }
}

// MARK: - Engine integration (ARCHITECTURE §3.2, approved 5 Dec 2026; behind UIFlags.oneDaySkips, OFF)

public enum PlanSkipFilter {
    /// Removes occurrences that are fully skipped. An occurrence is dropped only when EVERY schedule
    /// merged into it is skipped (or paused by a rest day) on the occurrence's start day: if one
    /// merged schedule still applies, the sequence stays armed (the safe direction for an alarm).
    ///
    /// `protecting`: keys of TRACKED occurrences that are running, ringing or start within the
    /// reconciler's 60-s lead (`PlanSkipLock.protectedKeys`). They are never dropped, so a skip can
    /// never silence or stop topping up a morning that is already happening.
    ///
    /// The engine calls this right after `Planner.occurrences(...)` in `reconcileOnce`. With an
    /// empty log (flag OFF, or nothing skipped, or a fresh upgrade) it returns its input unchanged.
    public static func apply(_ occurrences: [Occurrence], log: PlanExceptionLog, schedules: [WakeSchedule],
                             calendar: Calendar, protecting: Set<String> = []) -> [Occurrence] {
        guard !log.entries.isEmpty else { return occurrences }
        let byID = Dictionary(schedules.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return occurrences.filter { occ in
            protecting.contains(occ.key)
                || !isFullySkipped(start: occ.start, scheduleIDs: occ.scheduleIDs, log: log, schedules: byID, calendar: calendar)
        }
    }

    /// True when every schedule of a sequence starting at `start` is skipped or rest-paused that day.
    /// A sequence with no schedule IDs (v1.0/v1.1 ledger record) is never treated as skipped.
    public static func isFullySkipped(start: Date, scheduleIDs: [UUID], log: PlanExceptionLog,
                                      schedules byID: [UUID: WakeSchedule], calendar: Calendar) -> Bool {
        guard !scheduleIDs.isEmpty, !log.entries.isEmpty else { return false }
        let day = DayStamp(start, calendar: calendar)
        let rest = log.isRestDay(day)
        return scheduleIDs.allSatisfy { id in
            if log.isSkipped(id.uuidString, on: day) { return true }
            guard rest, let s = byID[id] else { return false }
            return PlanBuilder.type(of: s).respectsRestDays
        }
    }

    /// The neutral outcome recorded for a fully skipped sequence: `.skipped` when every schedule in
    /// it was skipped by name, `.rest` when a rest day paused it. nil when it isn't fully skipped.
    public static func plannedOutcome(start: Date, scheduleIDs: [UUID], log: PlanExceptionLog,
                                      schedules byID: [UUID: WakeSchedule], calendar: Calendar) -> AttendanceRecord.Outcome? {
        guard isFullySkipped(start: start, scheduleIDs: scheduleIDs, log: log, schedules: byID, calendar: calendar) else { return nil }
        let day = DayStamp(start, calendar: calendar)
        return scheduleIDs.allSatisfy { log.isSkipped($0.uuidString, on: day) } ? .skipped : .rest
    }

    /// Neutral attendance records for skipped / rest-paused sequences whose start has passed, so
    /// History shows "Skipped" / "Rest day" instead of nothing. `knownKeys`: keys already recorded
    /// or still tracked in the ledger (a sequence that ran anyway gets its own kept / missed record).
    /// `occurrences` is the UNFILTERED planner output for the look-back window.
    public static func plannedRecords(occurrences: [Occurrence], log: PlanExceptionLog, schedules: [WakeSchedule],
                                      calendar: Calendar, now: Date, knownKeys: Set<String>,
                                      label: (Occurrence) -> String) -> [AttendanceRecord] {
        guard !log.entries.isEmpty else { return [] }
        let byID = Dictionary(schedules.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        return occurrences.compactMap { occ in
            guard occ.start <= now, !knownKeys.contains(occ.key),
                  let outcome = plannedOutcome(start: occ.start, scheduleIDs: occ.scheduleIDs, log: log,
                                               schedules: byID, calendar: calendar) else { return nil }
            return AttendanceRecord(sessionKey: occ.key, label: label(occ), scheduledStart: occ.start, endedAt: nil,
                                    outcome: outcome, method: nil, category: occ.profile.kind == .work ? .work : .wake)
        }
    }
}

/// When a skip or rest day may be added or removed. The engine checks this before it saves.
///  - ADD: never for a sequence that is ringing, running or starts within the reconciler's 60-s
///    lead (`Reconciler.defaultLead`): a skip is a plan made beforehand, never a snooze or an
///    escape from a morning that has started. I'M UP or Emergency end those.
///  - REMOVE: allowed while at least one affected sequence hasn't started; it is re-armed by the
///    next reconcile. Once every affected sequence has started, the skip stays.
public enum PlanSkipLock {
    public enum Change: Equatable, Sendable {
        case add(PlanException.Kind, DayStamp)
        case remove(PlanException.Kind, DayStamp)

        public var kind: PlanException.Kind {
            switch self { case .add(let k, _), .remove(let k, _): return k }
        }
        public var day: DayStamp {
            switch self { case .add(_, let d), .remove(_, let d): return d }
        }
    }

    public static let lockedReason = "It's ringing, running or starts in less than a minute. A skip is made before that. To end it now, use I'M UP or Emergency."
    public static let startedReason = "It has already started. The skip stays for that day."

    /// Keys of tracked (non-test) ledger occurrences that are ringing, running or start within `lead`.
    public static func protectedKeys(ledger: Ledger, alerting: Set<UUID>, now: Date,
                                     lead: TimeInterval = Reconciler.defaultLead) -> Set<String> {
        Set(ledger.occurrences.values.filter { a in
            !a.isTest && ((a.start <= now.addingTimeInterval(lead) && a.end.addingTimeInterval(30) >= now)
                          || a.alarms.keys.contains(where: alerting.contains))
        }.map(\.key))
    }

    /// Schedule IDs a change applies to on its day: one schedule for a skip, every rest-respecting
    /// schedule for a rest day.
    static func affects(_ kind: PlanException.Kind, scheduleID: UUID, byID: [UUID: WakeSchedule]) -> Bool {
        switch kind {
        case .skip(let id): return id == scheduleID.uuidString
        case .restDay: return byID[scheduleID].map { PlanBuilder.type(of: $0).respectsRestDays } ?? false
        }
    }

    /// nil = allowed. `planned`: the UNFILTERED planner output (running and future occurrences).
    public static func refusal(_ change: Change, planned: [Occurrence], ledger: Ledger, alerting: Set<UUID>,
                               schedules: [WakeSchedule], calendar: Calendar, now: Date,
                               lead: TimeInterval = Reconciler.defaultLead) -> String? {
        let byID = Dictionary(schedules.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func hits(_ start: Date, _ ids: [UUID]) -> Bool {
            DayStamp(start, calendar: calendar) == change.day && ids.contains { affects(change.kind, scheduleID: $0, byID: byID) }
        }
        let affected = planned.filter { hits($0.start, $0.scheduleIDs) }
        switch change {
        case .add:
            let protected = protectedKeys(ledger: ledger, alerting: alerting, now: now, lead: lead)
            let trackedLocked = ledger.occurrences.values.contains { protected.contains($0.key) && hits($0.start, $0.scheduleIDs) }
            if trackedLocked || affected.contains(where: { $0.start <= now.addingTimeInterval(lead) }) { return lockedReason }
            return nil
        case .remove:
            if !affected.isEmpty && affected.allSatisfy({ $0.start <= now }) { return startedReason }
            return nil
        }
    }

    /// The log after a change (pure; the engine saves it).
    public static func applying(_ change: Change, to log: PlanExceptionLog, now: Date) -> PlanExceptionLog {
        var out = log
        switch change {
        case .add(let k, let d): out.add(PlanException(kind: k, day: d, createdAt: now))
        case .remove(let k, let d): out.remove(kind: k, day: d)
        }
        return out
    }
}
