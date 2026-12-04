// Validation branch (validation/alarm-engine): pure rules for two owner decisions
// (docs/lock-in/DECISIONS.md #3 and #4). See docs/validation/ALARM_ENGINE_VALIDATION.md.
//
//  - EmergencyScope: Emergency disarm can stop only THIS morning's sequence(s) and keep every
//    future commitment armed (`.thisMorning`), or remove everything and pause arming
//    (`.allFuture`, the existing v1.0–v1.2 behaviour, still reachable unchanged).
//  - AudibleFallbackPolicy + WristDeliveryConfirmation: a policy view over the existing
//    per-commitment AlarmMode (silent / audible / escalate) plus safeguards for people who
//    haven't confirmed that a test alarm reached their wrist. The rules never change a stored
//    choice; they only warn and suggest.
//  - ScheduleListing: a diagnostics summary of what AlarmKit holds, per sequence, including how
//    many alarms are audible, so device tests can record evidence from the log.
//
// Pure Foundation, no AlarmKit: unit-tested in EngineValidationTests.
import Foundation

// MARK: - Emergency scope (decision #3)

/// What Emergency disarm removes.
public enum EmergencyScope: String, Codable, CaseIterable, Sendable {
    /// Stop the sequence(s) ringing or running now (else the one starting within the hour) and
    /// keep every later commitment armed. Owner's chosen default for the redesigned flow.
    case thisMorning
    /// Remove every WakeLock alarm and pause automatic arming until resumed (v1.0–v1.2).
    case allFuture

    /// The owner's default for NEW installs (DECISIONS #3). Existing installs keep `.allFuture`
    /// until they choose otherwise (see `EmergencyScopePreference`).
    public static let productDefault: EmergencyScope = .thisMorning
}

/// The stored preference (UserDefaults `emergency.scope.v1`). No surprise changes: an install
/// that existed before this preference keeps the behaviour it had (`.allFuture`).
public enum EmergencyScopePreference {
    /// The preference to use and whether it must be written back.
    ///  - a valid stored value is kept as is;
    ///  - nothing (or an unreadable value) stored: existing install → `.allFuture`,
    ///    new install → `EmergencyScope.productDefault`; written once so it never flips later.
    public static func resolve(stored: String?, isExistingInstall: Bool) -> (scope: EmergencyScope, needsWrite: Bool) {
        if let stored, let s = EmergencyScope(rawValue: stored) { return (s, false) }
        return (isExistingInstall ? .allFuture : EmergencyScope.productDefault, true)
    }
}

/// What one emergency action does. Pure: the engine applies it.
public struct EmergencyPlan: Equatable, Sendable {
    public var scope: EmergencyScope
    /// Alarms ringing now: stopped.
    public var stop: Set<UUID> = []
    /// Alarms to cancel.
    public var cancel: Set<UUID> = []
    /// Commitments recorded as overridden (never test sequences).
    public var overridden: [ArmedOccurrence] = []
    /// Ledger keys removed by this action.
    public var endedKeys: Set<String> = []
    /// Windows recorded as ended, so a reconcile never re-arms the stopped morning.
    public var dismissals: [EndedWindow] = []
    /// Ledger keys deliberately left armed (future commitments).
    public var preservedKeys: Set<String> = []
    /// True only for `.allFuture`: automatic arming is paused until resumed.
    public var pausesArming: Bool = false
    /// The ledger after the action.
    public var ledgerAfter: Ledger = Ledger()

    public struct EndedWindow: Equatable, Sendable {
        public var key: String?
        public var window: DismissedWindow
    }

    /// Nothing to stop, cancel or record (`.thisMorning` with nothing current).
    public var isNoOp: Bool { stop.isEmpty && cancel.isEmpty && overridden.isEmpty && dismissals.isEmpty && !pausesArming }
}

public enum EmergencyScopeRules {
    /// The sequences "this morning" means right now: every tracked sequence ringing or running
    /// (any commitment: wake-up, Work Lock, Desk Lock, quick test). If none, the ones starting
    /// within `earlyWindow` (already awake). Later mornings are never current.
    public static func current(in ledger: Ledger, alerting: Set<UUID>, now: Date, earlyWindow: TimeInterval) -> [ArmedOccurrence] {
        let live = ledger.occurrences.values.filter { $0.isRunning(at: now) || $0.alarms.keys.contains(where: alerting.contains) }
        if !live.isEmpty { return live.sorted { ($0.start, $0.key) < ($1.start, $1.key) } }
        return ledger.occurrences.values
            .filter { $0.start > now && $0.start <= now.addingTimeInterval(earlyWindow) }
            .sorted { ($0.start, $0.key) < ($1.start, $1.key) }
    }

    /// The plan for `scope`.
    ///  - `read`: a fresh AlarmKit read, or nil if it failed (then `lastKnown` is used, plus,
    ///    for `.allFuture`, every ledger ID, exactly as `EmergencyDisarmRules`).
    ///  - `untrackedScope`: schedule IDs whose window is recorded as ended when only untracked
    ///    alarms (e.g. left by a crash mid-arm) are ringing. [] records nothing.
    public static func plan(scope: EmergencyScope, ledger: Ledger, read: [SystemAlarm]?, lastKnown: [SystemAlarm],
                            now: Date, earlyWindow: TimeInterval, span: TimeInterval,
                            untrackedScope: [UUID] = []) -> EmergencyPlan {
        let system = read ?? lastKnown
        let alerting = Set(system.filter(\.isAlerting).map(\.id))
        var p = EmergencyPlan(scope: scope)

        switch scope {
        case .allFuture:
            // Identical to the release behaviour (EmergencyDisarmRules), one sweep.
            p.overridden = EmergencyDisarmRules.overridden(in: ledger, alerting: alerting, now: now, earlyWindow: earlyWindow)
                .sorted { ($0.start, $0.key) < ($1.start, $1.key) }
            p.stop = Set(EmergencyDisarmRules.toStop(read: read, lastKnown: lastKnown))
            p.cancel = EmergencyDisarmRules.toCancel(read: read, lastKnown: lastKnown, ledgerIDs: ledger.allIDs)
            p.endedKeys = Set(ledger.occurrences.keys)
            p.pausesArming = true
            p.ledgerAfter = EmergencyDisarmRules.ledgerAfterDisarm(ledger)
            return p

        case .thisMorning:
            let targets = current(in: ledger, alerting: alerting, now: now, earlyWindow: earlyWindow)
            var ended = Set(targets.map(\.key))
            // Re-keyed copies of the same commitment overlapping a target end with it (as I'M UP).
            for t in targets where !t.isTest {
                for other in ledger.occurrences.values
                where !other.isTest && !ended.contains(other.key) && other.start <= t.end && other.end >= t.start
                    && t.isSameCommitment(as: other) {
                    ended.insert(other.key)
                }
            }
            let endedOccs = ended.compactMap { ledger.occurrences[$0] }
            var cancel = Set(endedOccs.flatMap { $0.alarms.keys })
            // Untracked alarms: every ringing one, plus those due inside the stopped window.
            let known = ledger.allIDs
            let windowStart = endedOccs.map(\.start).min()
                ?? system.filter { $0.isAlerting && !known.contains($0.id) }.compactMap(\.fireDate).min() ?? now
            let windowEnd = endedOccs.map(\.end).max() ?? now.addingTimeInterval(span)
            let hasWindow = !endedOccs.isEmpty || system.contains { $0.isAlerting && !known.contains($0.id) }
            if hasWindow {
                for a in system where !known.contains(a.id) {
                    if a.isAlerting { cancel.insert(a.id); continue }
                    if let f = a.fireDate, f >= windowStart, f <= windowEnd.addingTimeInterval(60) { cancel.insert(a.id) }
                }
            }
            // Everything ringing stops: in an emergency nothing keeps ringing.
            p.stop = alerting
            p.cancel = cancel.union(alerting)
            p.endedKeys = ended
            p.overridden = endedOccs.filter { !$0.isTest }.sorted { ($0.start, $0.key) < ($1.start, $1.key) }
            p.dismissals = p.overridden.map {
                .init(key: $0.key, window: DismissedWindow(start: $0.start, end: $0.end, scheduleIDs: $0.scheduleIDs))
            }
            if endedOccs.isEmpty, hasWindow, !untrackedScope.isEmpty {
                p.dismissals.append(.init(key: nil, window: DismissedWindow(start: windowStart, end: windowEnd, scheduleIDs: untrackedScope)))
            }
            var after = ledger
            for k in ended { after.occurrences[k] = nil }
            for d in p.dismissals {
                if let k = d.key { after.dismiss(key: k, start: d.window.start, end: d.window.end, scheduleIDs: d.window.scheduleIDs) }
                else { after.dismissedWindows.append(d.window) }
            }
            p.ledgerAfter = after
            p.preservedKeys = Set(after.occurrences.keys)
            p.pausesArming = false
            return p
        }
    }

    /// Mornings that should be armed after the action (what the follow-up reconcile keeps or
    /// re-arms): every planned future occurrence not ended, or none while arming is paused.
    public static func expectedArmedAfter(_ plan: EmergencyPlan, planned: [Occurrence], now: Date) -> [Occurrence] {
        guard !plan.pausesArming else { return [] }
        return planned.filter { $0.start > now && !plan.ledgerAfter.isDismissed($0) }
    }
}

// MARK: - Audible fallback (decision #4)

/// How a commitment's alarms sound, as the owner's policy names it. A view over the existing,
/// stored `AlarmMode` + `escalateAfterMinutes` (no new storage, so no alarm is re-keyed).
public enum AudibleFallbackPolicy: Hashable, Codable, Sendable {
    /// Every alarm silent (Watch haptics). Relies on wrist delivery.
    case silentOnly
    /// Silent first; the remaining alarms play the bundled audible file if the morning is still
    /// running after `minutes` (= not ended with I'M UP; stopping single pulses doesn't count).
    case audibleAfter(minutes: Int)
    /// Audible from the first alarm.
    case audibleAlways

    /// The fallback delay suggested when a safeguard recommends one (must be an escalation option).
    public static let suggestedFallbackMinutes = 5

    public init(mode: AlarmMode, escalateAfterMinutes: Int) {
        switch mode {
        case .silent: self = .silentOnly
        case .audible: self = .audibleAlways
        case .escalate: self = .audibleAfter(minutes: escalateAfterMinutes)
        }
    }

    public init(_ schedule: WakeSchedule) { self.init(mode: schedule.alarmMode, escalateAfterMinutes: schedule.escalateAfterMinutes) }

    public var alarmMode: AlarmMode {
        switch self {
        case .silentOnly: return .silent
        case .audibleAfter: return .escalate
        case .audibleAlways: return .audible
        }
    }

    /// Escalation delay to store (the existing default, 5, for the other modes).
    public var escalateAfterMinutes: Int {
        if case .audibleAfter(let m) = self { return m }
        return 5
    }

    /// Applies this policy to a schedule (only when the PERSON chose it; never automatically).
    public func applied(to s: WakeSchedule) -> WakeSchedule {
        var s = s
        s.alarmMode = alarmMode
        if case .audibleAfter(let m) = self { s.escalateAfterMinutes = m }
        return s
    }

    /// Seconds after the first alarm at which the first audible alarm fires with `settings`,
    /// or nil if no alarm is audible (silent, or the delay is not shorter than the sequence).
    public func firstAudibleOffset(settings: SequenceSettings) -> TimeInterval? {
        let interval = settings.effectiveIntervalSeconds
        let profile = SequenceProfile(mode: alarmMode, escalateAfterMinutes: escalateAfterMinutes)
        return profile.firstAudibleIndex(count: settings.alarmCount, intervalSeconds: interval)
            .map { TimeInterval(($0 - 1) * interval) }
    }
}

/// The person's own statement that a WakeLock test alarm reached their Apple Watch ("It reached
/// my Watch"). WakeLock cannot observe Watch delivery (AlarmKit mirrors alerts to the Watch with
/// no API or callback), so this is user-confirmed evidence, dated, never inferred.
public struct WristDeliveryConfirmation: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable { case quickTest, onboardingTest, devHook }

    public var confirmedAt: Date
    /// iOS version at confirmation (`UIDevice.systemVersion`). A different version later makes
    /// the confirmation stale: iOS updates can change mirroring. Watch changes (new Watch,
    /// re-pair, watchOS update) are NOT detectable without WatchConnectivity, so expiry is
    /// time-based as well.
    public var iosVersion: String
    public var appBuild: String
    public var source: Source

    /// Re-confirm after this many days.
    public static let validDays = 30

    public init(confirmedAt: Date, iosVersion: String, appBuild: String, source: Source) {
        self.confirmedAt = confirmedAt; self.iosVersion = iosVersion; self.appBuild = appBuild; self.source = source
    }

    public var expiresAt: Date { confirmedAt.addingTimeInterval(TimeInterval(Self.validDays) * 86_400) }

    /// Status of an optional stored confirmation. A confirmation dated in the future (clock
    /// moved back) counts as stale, never as confirmed.
    public static func status(of c: WristDeliveryConfirmation?, now: Date, iosVersion: String) -> WristDeliveryStatus {
        guard let c else { return .never }
        if c.confirmedAt > now.addingTimeInterval(300) { return .stale(.clockChanged, confirmedAt: c.confirmedAt) }
        if c.iosVersion != iosVersion { return .stale(.systemUpdated, confirmedAt: c.confirmedAt) }
        if now >= c.expiresAt { return .stale(.expired, confirmedAt: c.confirmedAt) }
        return .confirmed(at: c.confirmedAt, until: c.expiresAt)
    }

    /// Decodes the stored value tolerantly: unreadable data is treated as never confirmed.
    public static func decode(_ data: Data?) -> WristDeliveryConfirmation? {
        data.flatMap { try? JSONDecoder().decode(WristDeliveryConfirmation.self, from: $0) }
    }
}

public enum WristDeliveryStatus: Equatable, Sendable {
    public enum StaleReason: String, Sendable { case expired, systemUpdated, clockChanged }
    case never
    case confirmed(at: Date, until: Date)
    case stale(StaleReason, confirmedAt: Date)

    public var isConfirmed: Bool { if case .confirmed = self { return true }; return false }
}

/// The result of checking one commitment's policy. Advisory only.
public struct AudibleSafeguard: Equatable, Sendable {
    public enum Level: Int, Comparable, Sendable {
        case none, info, caution, critical
        public static func < (a: Level, b: Level) -> Bool { a.rawValue < b.rawValue }
    }
    public enum Reason: String, Sendable {
        case silentUnconfirmed          // silent only, wrist delivery never confirmed
        case silentConfirmationStale    // silent only, confirmation expired / iOS updated
        case fallbackNeverReached       // audible-after delay ≥ the sequence: effectively silent
        case audibleFileMissing         // alert_audible.caf missing: audible alarms would be silent
        case silentPartUnconfirmed      // audible-after: the silent minutes rely on the Watch
        case audibleWakesOthers         // audible: others in the room will hear it
    }
    public enum Action: Equatable, Sendable {
        case runWristTest
        case suggest(AudibleFallbackPolicy)
        case reinstall
    }

    public var level: Level
    public var reasons: [Reason]
    public var actions: [Action]
    /// Always false: a safeguard never switches the person's choice by itself.
    public let changesStoredChoice = false
}

public enum AudibleSafeguardRules {
    /// Checks one commitment. `audibleBundled`: alert_audible.caf is in the bundle.
    public static func evaluate(policy: AudibleFallbackPolicy, status: WristDeliveryStatus,
                                settings: SequenceSettings, audibleBundled: Bool) -> AudibleSafeguard {
        var level = AudibleSafeguard.Level.none
        var reasons: [AudibleSafeguard.Reason] = []
        var actions: [AudibleSafeguard.Action] = []
        func raise(_ l: AudibleSafeguard.Level, _ r: AudibleSafeguard.Reason) { level = max(level, l); reasons.append(r) }

        let reachesAudible = policy.firstAudibleOffset(settings: settings) != nil
        if policy != .silentOnly && !reachesAudible { raise(.caution, .fallbackNeverReached) }
        if reachesAudible && !audibleBundled { raise(.critical, .audibleFileMissing); actions.append(.reinstall) }

        // Effectively silent for the whole morning: the Watch is the only thing that wakes you.
        let effectivelySilent = !reachesAudible || !audibleBundled
        switch status {
        case .confirmed:
            break
        case .never:
            if effectivelySilent {
                raise(.critical, .silentUnconfirmed)
            } else if case .audibleAfter = policy {
                raise(.info, .silentPartUnconfirmed)
            }
            actions.append(.runWristTest)
        case .stale:
            if effectivelySilent {
                raise(.caution, .silentConfirmationStale)
            } else if case .audibleAfter = policy {
                raise(.info, .silentPartUnconfirmed)
            }
            actions.append(.runWristTest)
        }
        if effectivelySilent && !status.isConfirmed && audibleBundled {
            actions.append(.suggest(.audibleAfter(minutes: AudibleFallbackPolicy.suggestedFallbackMinutes)))
        }
        if policy == .audibleAlways { raise(.info, .audibleWakesOthers) }
        return AudibleSafeguard(level: level, reasons: reasons, actions: actions)
    }

    /// What the engine arms with: ALWAYS the stored choice. The safeguard only warns; it never
    /// switches a person's silent choice to audible (or back) behind their back.
    public static func armedPolicy(stored: AudibleFallbackPolicy, status: WristDeliveryStatus) -> AudibleFallbackPolicy { stored }

    /// The policy a NEW commitment's editor starts from (not wired into production UI yet).
    ///  - Existing installs: silent, exactly as before (no surprise change).
    ///  - New installs with a confirmed wrist test: silent (the product's identity).
    ///  - New installs without one: audible after `suggestedFallbackMinutes` (owner to confirm;
    ///    the alternative is to start silent and require the prompt).
    public static func defaultPolicyForNewCommitment(isExistingInstall: Bool, status: WristDeliveryStatus) -> AudibleFallbackPolicy {
        if isExistingInstall || status.isConfirmed { return .silentOnly }
        return .audibleAfter(minutes: AudibleFallbackPolicy.suggestedFallbackMinutes)
    }
}

// MARK: - Diagnostics: what AlarmKit holds

public enum ScheduleListing {
    public struct Row: Equatable, Sendable {
        public var key: String
        public var start: Date
        public var end: Date
        /// Alarms the ledger records for this sequence.
        public var tracked: Int
        /// Of those, how many AlarmKit holds now.
        public var present: Int
        /// Of those present, how many are alerting.
        public var alerting: Int
        /// Of those present, how many use the audible file (by the sequence's profile).
        public var audible: Int
        public var isTest: Bool
        public var profile: SequenceProfile
    }

    public struct Summary: Equatable, Sendable {
        public var rows: [Row]
        /// AlarmKit alarms with no ledger record.
        public var untracked: Int
        public var totalInSystem: Int
        public var totalAudible: Int
    }

    /// Per-sequence summary. Audible alarms are counted by index in the sequence, the same rule
    /// as `Occurrence.isAudible`: the n-th alarm (by fire date, from the sequence start at
    /// `intervalSeconds`, 5 s for quick tests) is audible if n ≥ the profile's first audible index.
    public static func summarize(ledger: Ledger, system: [SystemAlarm], intervalSeconds: Int) -> Summary {
        let byID = Dictionary(system.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var rows: [Row] = []
        for occ in ledger.occurrences.values {
            let interval = occ.isTest ? 5 : max(intervalSeconds, 1)
            let n = Int((occ.end.timeIntervalSince(occ.start) / TimeInterval(interval)).rounded()) + 1
            let first = occ.profile.firstAudibleIndex(count: n, intervalSeconds: interval)
            var present = 0, alerting = 0, audible = 0
            for (id, date) in occ.alarms {
                guard let a = byID[id] else { continue }
                present += 1
                if a.isAlerting { alerting += 1 }
                let index = Int((date.timeIntervalSince(occ.start) / TimeInterval(interval)).rounded()) + 1
                if let first, index >= first { audible += 1 }
            }
            rows.append(Row(key: occ.key, start: occ.start, end: occ.end, tracked: occ.alarms.count, present: present,
                            alerting: alerting, audible: audible, isTest: occ.isTest, profile: occ.profile))
        }
        rows.sort { ($0.start, $0.key) < ($1.start, $1.key) }
        let known = ledger.allIDs
        return Summary(rows: rows, untracked: system.filter { !known.contains($0.id) }.count,
                       totalInSystem: system.count, totalAudible: rows.reduce(0) { $0 + $1.audible })
    }
}
