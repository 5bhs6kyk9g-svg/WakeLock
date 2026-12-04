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
// Everything that depends on it stays behind `PlanFeatureGate.oneDaySkips` (OFF).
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

// MARK: - Engine integration point (OFF)

public enum PlanSkipFilter {
    /// Removes occurrences that are fully skipped. An occurrence is dropped only when EVERY schedule
    /// merged into it is skipped (or paused by a rest day) on the occurrence's start day: if one
    /// merged schedule still applies, the sequence stays armed (the safe direction for an alarm).
    /// Pure; the engine would call it right after `Planner.occurrences(...)` once
    /// `PlanFeatureGate.oneDaySkips` is approved. Not called anywhere in v1.2.
    public static func apply(_ occurrences: [Occurrence], log: PlanExceptionLog, schedules: [WakeSchedule],
                             calendar: Calendar) -> [Occurrence] {
        guard !log.entries.isEmpty else { return occurrences }
        let byID = Dictionary(uniqueKeysWithValues: schedules.map { ($0.id, $0) })
        return occurrences.filter { occ in
            let day = DayStamp(occ.start, calendar: calendar)
            let rest = log.isRestDay(day)
            let allSkipped = occ.scheduleIDs.allSatisfy { id in
                if log.isSkipped(id.uuidString, on: day) { return true }
                guard rest, let s = byID[id] else { return false }
                return PlanBuilder.type(of: s).respectsRestDays
            }
            return !(allSkipped && !occ.scheduleIDs.isEmpty)
        }
    }
}
