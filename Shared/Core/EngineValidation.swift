// Validation branch (validation/alarm-engine): pure rules for two owner decisions
// (docs/lock-in/DECISIONS.md #3 and #4, final owner decisions 2026-12-04). See docs/validation/ALARM_ENGINE_VALIDATION.md.
//
//  - EmergencyScope: Emergency disarm stops only the CURRENT WAKE ALARM (`.currentWakeAlarm`):
//    future alarms, a morning that hasn't started and other commitments (Desk Lock, Work Lock,
//    bedtime blocking) are untouched. `.allFuture` (remove everything and pause arming, the
//    v1.0–v1.2 behaviour) remains as the separate, explicit scope.
//  - AudibleFallbackPolicy + WristDeliveryConfirmation + AudibleFallbackConsent: a policy view
//    over the existing per-commitment AlarmMode (silent / audible / escalate), safeguards for
//    people who haven't confirmed that a test alarm reached their wrist, and the five-minute
//    audible fallback the engine applies ONLY with the person's recorded consent. Without
//    consent the stored choice is armed unchanged and the safeguard warns instead.
//  - ScheduleListing: a diagnostics summary of what AlarmKit holds, per sequence, including how
//    many alarms are audible, so device tests can record evidence from the log.
//
// Pure Foundation, no AlarmKit: unit-tested in EngineValidationTests.
import Foundation

// MARK: - Emergency scope (decision #3, final)

/// What Emergency disarm removes.
public enum EmergencyScope: String, Codable, CaseIterable, Sendable {
    /// Stop the wake alarm ringing or running NOW (one wake alarm = the wake sequence in progress
    /// plus every wake sequence overlapping it: merged mornings end together). Nothing else:
    /// future alarms stay armed, a morning that hasn't started stays armed, and other commitments
    /// (Desk Lock, Work Lock, bedtime blocking) keep running with their own emergency exits.
    /// Owner's default for the redesigned flow (final decision, 2026-12-04).
    case currentWakeAlarm
    /// Remove every WakeLock alarm and pause automatic arming until resumed (v1.0–v1.2). The
    /// separate, explicit "turn off all future alarms" scope.
    case allFuture

    /// The owner's default for NEW installs. Existing installs keep `.allFuture` until they
    /// choose otherwise (see `EmergencyScopePreference`).
    public static let productDefault: EmergencyScope = .currentWakeAlarm

    /// Reads a stored value, accepting the earlier validation-build name "thisMorning" (only
    /// ever written by DEBUG validation builds) as `.currentWakeAlarm`.
    public init?(stored: String) {
        if stored == "thisMorning" { self = .currentWakeAlarm; return }
        self.init(rawValue: stored)
    }
}

/// The stored preference (UserDefaults `emergency.scope.v1`). No surprise changes: an install
/// that existed before this preference keeps the behaviour it had (`.allFuture`).
public enum EmergencyScopePreference {
    /// The preference to use and whether it must be written back.
    ///  - a valid stored value is kept as is (a legacy alias is rewritten under its new name);
    ///  - nothing (or an unreadable value) stored: existing install → `.allFuture`,
    ///    new install → `EmergencyScope.productDefault`; written once so it never flips later.
    public static func resolve(stored: String?, isExistingInstall: Bool) -> (scope: EmergencyScope, needsWrite: Bool) {
        if let stored, let s = EmergencyScope(stored: stored) { return (s, s.rawValue != stored) }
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
    /// Windows recorded as ended, so a reconcile never re-arms the stopped wake alarm.
    public var dismissals: [EndedWindow] = []
    /// Ledger keys deliberately left armed (future alarms and other commitments).
    public var preservedKeys: Set<String> = []
    /// `.currentWakeAlarm` only: other commitments (Desk Lock, Work Lock) ringing, running or
    /// due within the hour that were deliberately left alone. They end through their own exits.
    public var otherCommitmentsKept: Set<String> = []
    /// `.currentWakeAlarm` only: wake alarms due within the hour that have NOT started and stay
    /// armed (an emergency never pre-cancels a morning; "turn off all future alarms" does).
    public var upcomingWakeKept: Set<String> = []
    /// True only for `.allFuture`: automatic arming is paused until resumed.
    public var pausesArming: Bool = false
    /// The ledger after the action.
    public var ledgerAfter: Ledger = Ledger()

    public struct EndedWindow: Equatable, Sendable {
        public var key: String?
        public var window: DismissedWindow
    }

    /// Nothing to stop, cancel or record (`.currentWakeAlarm` with no wake alarm in progress).
    public var isNoOp: Bool { stop.isEmpty && cancel.isEmpty && overridden.isEmpty && dismissals.isEmpty && !pausesArming }
}

public enum EmergencyScopeRules {
    /// A wake alarm (wake-up commitment, iPhone- or Mac-dismissed), as opposed to a Work Lock or
    /// Desk Lock work session. Quick tests are wake-style test alarms.
    static func isWake(_ occ: ArmedOccurrence) -> Bool { occ.kind == .wake }

    /// The wake alarm "current" means right now: every wake sequence ringing or running, plus
    /// every wake sequence overlapping one of those (transitively: merged / overlapping wake
    /// schedules are one wake alarm and end together, as with I'M UP). Never a Desk Lock or Work
    /// Lock session, and never a wake alarm that hasn't started (no early window).
    public static func current(in ledger: Ledger, alerting: Set<UUID>, now: Date) -> [ArmedOccurrence] {
        let wakes = ledger.occurrences.values.filter(isWake)
        var targets = wakes.filter { $0.isRunning(at: now) || $0.alarms.keys.contains(where: alerting.contains) }
        guard !targets.isEmpty else { return [] }
        var keys = Set(targets.map(\.key))
        var grew = true
        while grew {
            grew = false
            for other in wakes where !keys.contains(other.key) && !other.isTest {
                if targets.contains(where: { !$0.isTest && other.start <= $0.end && other.end >= $0.start }) {
                    targets.append(other); keys.insert(other.key); grew = true
                }
            }
        }
        return targets.sorted { ($0.start, $0.key) < ($1.start, $1.key) }
    }

    /// The plan for `scope`.
    ///  - `read`: a fresh AlarmKit read, or nil if it failed (then `lastKnown` is used, plus,
    ///    for `.allFuture`, every ledger ID, exactly as `EmergencyDisarmRules`).
    ///  - `earlyWindow`: `.allFuture` records commitments due within it as overridden (release
    ///    behaviour); `.currentWakeAlarm` only reports wake alarms due within it as kept.
    ///  - `untrackedScope`: WAKE schedule IDs whose window is recorded as ended when only
    ///    untracked alarms (e.g. left by a crash mid-arm) are ringing. [] records nothing.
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

        case .currentWakeAlarm:
            let targets = current(in: ledger, alerting: alerting, now: now)
            var ended = Set(targets.map(\.key))
            // Re-keyed copies of the same wake commitment overlapping a target end with it (as I'M UP).
            for t in targets where !t.isTest {
                for other in ledger.occurrences.values
                where isWake(other) && !other.isTest && !ended.contains(other.key)
                    && other.start <= t.end && other.end >= t.start && t.isSameCommitment(as: other) {
                    ended.insert(other.key)
                }
            }
            let endedOccs = ended.compactMap { ledger.occurrences[$0] }
            let endedIDs = Set(endedOccs.flatMap { $0.alarms.keys })
            var cancel = endedIDs
            // Untracked alarms cannot be attributed to a commitment. Every ringing one is stopped
            // (it may be the wake alarm; stopping it cannot end a tracked commitment), and those
            // due inside the stopped wake window are cancelled.
            let known = ledger.allIDs
            let untrackedRinging = system.filter { $0.isAlerting && !known.contains($0.id) }
            let windowStart = endedOccs.map(\.start).min() ?? untrackedRinging.compactMap(\.fireDate).min() ?? now
            let windowEnd = endedOccs.map(\.end).max() ?? now.addingTimeInterval(span)
            let hasWindow = !endedOccs.isEmpty || !untrackedRinging.isEmpty
            if hasWindow {
                for a in system where !known.contains(a.id) {
                    if a.isAlerting { cancel.insert(a.id); continue }
                    if let f = a.fireDate, f >= windowStart, f <= windowEnd.addingTimeInterval(60) { cancel.insert(a.id) }
                }
            }
            let untrackedRingingIDs = Set(untrackedRinging.map(\.id))
            // Only the wake alarm's own pulses (and unattributable ones) stop: a Desk Lock or Work
            // Lock alarm ringing at the same time keeps ringing.
            p.stop = alerting.intersection(endedIDs.union(untrackedRingingIDs))
            p.cancel = cancel.union(p.stop)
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
            let soon = now.addingTimeInterval(earlyWindow)
            p.otherCommitmentsKept = Set(after.occurrences.values.filter {
                !isWake($0) && ($0.start <= soon && $0.end.addingTimeInterval(30) >= now)
            }.map(\.key))
            p.upcomingWakeKept = Set(after.occurrences.values.filter {
                isWake($0) && !$0.isTest && $0.start > now && $0.start <= soon
            }.map(\.key))
            p.pausesArming = false
            return p
        }
    }

    /// Commitments that should be armed after the action (what the follow-up reconcile keeps or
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
        case audibleFallbackByConsent   // silent choice, armed with sound after 5 min (consented)
    }
    public enum Action: Equatable, Sendable {
        case runWristTest
        case suggest(AudibleFallbackPolicy)
        case reinstall
        /// Show the audible-fallback consent step (never asked yet).
        case askFallbackConsent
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

    /// The policy a NEW commitment's editor starts from: always silent (final decision #4).
    /// The five-minute audible fallback is never stored into a schedule; the engine applies it at
    /// arming time, and only with `AudibleFallbackConsent` (see `AudibleFallbackRules`).
    public static func defaultPolicyForNewCommitment(isExistingInstall: Bool, status: WristDeliveryStatus) -> AudibleFallbackPolicy {
        .silentOnly
    }
}

// MARK: - Audible fallback consent (decision #4, final)

/// The person's explicit answer to the audible-fallback consent step in setup. Required before
/// the engine ever arms sound for someone who chose silent. Never inferred, never defaulted.
public struct AudibleFallbackConsent: Codable, Equatable, Sendable {
    public enum Decision: String, Codable, Sendable { case granted, declined }
    public enum Source: String, Codable, Sendable { case onboarding, settings, devHook }

    public var decision: Decision
    public var decidedAt: Date
    /// Version of the consent copy the person was shown (docs/validation/ALARM_ENGINE_VALIDATION.md).
    public var copyVersion: Int
    public var source: Source

    /// The copy version this build shows.
    public static let currentCopyVersion = 1
    /// A grant given on older copy than this is treated as never asked (re-ask after a material
    /// change to what the copy promises).
    public static let minimumCopyVersion = 1

    public init(decision: Decision, decidedAt: Date, copyVersion: Int = AudibleFallbackConsent.currentCopyVersion,
                source: Source) {
        self.decision = decision; self.decidedAt = decidedAt; self.copyVersion = copyVersion; self.source = source
    }

    /// Unreadable stored data is treated as never asked (so never as a grant).
    public static func decode(_ data: Data?) -> AudibleFallbackConsent? {
        data.flatMap { try? JSONDecoder().decode(AudibleFallbackConsent.self, from: $0) }
    }

    public static func state(of c: AudibleFallbackConsent?) -> AudibleFallbackConsentState {
        guard let c, c.copyVersion >= minimumCopyVersion else { return .notAsked }
        return c.decision == .granted ? .granted : .declined
    }
}

public enum AudibleFallbackConsentState: String, Equatable, Sendable { case notAsked, declined, granted }

/// What the engine arms for one commitment, and the safeguard that goes with it.
public struct AudibleFallbackDecision: Equatable, Sendable {
    /// The stored, person-chosen policy (never changed by the engine).
    public var stored: AudibleFallbackPolicy
    /// What is armed.
    public var armed: AudibleFallbackPolicy
    /// True when `armed` differs from `stored` because of the consented fallback.
    public var fallbackApplied: Bool
    public var safeguard: AudibleSafeguard
}

public enum AudibleFallbackRules {
    /// The fallback delay (decision #4: five minutes).
    public static let fallbackMinutes = AudibleFallbackPolicy.suggestedFallbackMinutes
    public static var fallbackPolicy: AudibleFallbackPolicy { .audibleAfter(minutes: fallbackMinutes) }

    /// The fallback applies only when ALL hold:
    ///  - the commitment is a wake-up (Desk Lock / Work Lock sessions are never made audible);
    ///  - its stored choice plays no sound with these settings (silent, or a delay ≥ duration);
    ///  - wrist delivery is not currently confirmed (never, or stale: expired / iOS updated);
    ///  - the person GRANTED consent on current-enough copy;
    ///  - the fallback actually reaches an audible alarm within the sequence.
    /// Otherwise the stored choice is armed unchanged: never silently make sound.
    public static func applies(kind: CommitmentKind, stored: AudibleFallbackPolicy, status: WristDeliveryStatus,
                               consent: AudibleFallbackConsent?, settings: SequenceSettings) -> Bool {
        guard kind == .wake, !status.isConfirmed, AudibleFallbackConsent.state(of: consent) == .granted else { return false }
        guard stored.firstAudibleOffset(settings: settings) == nil else { return false }
        return fallbackPolicy.firstAudibleOffset(settings: settings) != nil
    }

    public static func armedPolicy(kind: CommitmentKind = .wake, stored: AudibleFallbackPolicy, status: WristDeliveryStatus,
                                   consent: AudibleFallbackConsent?, settings: SequenceSettings) -> AudibleFallbackPolicy {
        applies(kind: kind, stored: stored, status: status, consent: consent, settings: settings) ? fallbackPolicy : stored
    }

    /// The schedule as armed (the engine plans from this; the stored schedule is unchanged).
    public static func armedSchedule(_ s: WakeSchedule, status: WristDeliveryStatus, consent: AudibleFallbackConsent?,
                                     settings: SequenceSettings) -> WakeSchedule {
        let stored = AudibleFallbackPolicy(s)
        guard applies(kind: s.kind, stored: stored, status: status, consent: consent, settings: settings) else { return s }
        return fallbackPolicy.applied(to: s)
    }

    /// Whether a silent choice is armed silent: after a confirmed wrist test, or without a grant.
    /// (With a grant and no current confirmation, the consented fallback adds sound after 5 min.)
    public static func silentIsHonoured(status: WristDeliveryStatus, consent: AudibleFallbackConsent?) -> Bool {
        status.isConfirmed || AudibleFallbackConsent.state(of: consent) != .granted
    }

    /// The full decision for one commitment: what is armed plus the safeguard.
    ///  - fallback applied: the safeguard is evaluated on the armed policy (info) and says so;
    ///  - no consent (never asked): the stored choice + the usual warning, and the consent step
    ///    is offered instead of suggesting a mode change;
    ///  - declined: the stored choice + the usual warning, without asking again.
    public static func decide(kind: CommitmentKind = .wake, stored: AudibleFallbackPolicy, status: WristDeliveryStatus,
                              consent: AudibleFallbackConsent?, settings: SequenceSettings,
                              audibleBundled: Bool) -> AudibleFallbackDecision {
        let applied = applies(kind: kind, stored: stored, status: status, consent: consent, settings: settings)
        let armed = applied ? fallbackPolicy : stored
        var g = AudibleSafeguardRules.evaluate(policy: armed, status: status, settings: settings, audibleBundled: audibleBundled)
        if applied {
            g.reasons.append(.audibleFallbackByConsent)
            g.level = max(g.level, .info)
        } else {
            g.actions.removeAll { if case .suggest = $0 { return true }; return false }
            let wouldHelp = kind == .wake && !status.isConfirmed && audibleBundled
                && stored.firstAudibleOffset(settings: settings) == nil
                && fallbackPolicy.firstAudibleOffset(settings: settings) != nil
            if wouldHelp && AudibleFallbackConsent.state(of: consent) == .notAsked { g.actions.append(.askFallbackConsent) }
        }
        return AudibleFallbackDecision(stored: stored, armed: armed, fallbackApplied: applied, safeguard: g)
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
