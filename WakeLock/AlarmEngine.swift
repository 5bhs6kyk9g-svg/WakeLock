// WakeLock engine: keeps AlarmKit holding exactly the silent alarm sequences the schedules ask for.
//
// Design rules (see RELIABILITY.md for sources and what is device-verified):
//  - Every alarm is a separate AlarmKit `.fixed(date)` alarm with its own UUID. Stopping one on the
//    Watch or lock screen only stops that one; at 5 s spacing the next arrives seconds later.
//  - AlarmKit's recurring schedule only has minute resolution, so recurring sequences are kept as a
//    rolling horizon of the next N mornings. Every I'M UP, app launch/foreground, schedule edit,
//    time-zone change and background refresh tops it up (Reconciler in Shared/Core).
//  - Nothing at wake-up time depends on WakeLock running: all alarms are already in AlarmKit.
//  - Only I'M UP (or Emergency disarm) inside this app on the iPhone ends a sequence.
//    Desk Lock sequences instead end only with proof from the paired Mac (AlarmEngine+Desk.swift)
//    or the emergency override; I'M UP refuses them.
//  - Silent only: alarms are never scheduled unless the silent sound file is in the bundle.
import Foundation
import UIKit
import SwiftUI
import AlarmKit
import AppIntents   // LiveActivityIntent in secondaryIntent(desk:alarmID:)
import ActivityKit
import UserNotifications
import BackgroundTasks

struct ArmProgress: Equatable {
    var done: Int
    var total: Int
}

struct EngineWarning: Identifiable, Hashable {
    enum Severity { case critical, caution }
    let id: String
    let severity: Severity
    let title: String
    let detail: String
}

enum HomeStatus: Equatable {
    case noAlarms
    case needsPermission
    case paused
    case arming(ArmProgress)
    case ringing
    case armed
    case incomplete
    case notArmed
}

@MainActor
final class AlarmEngine: ObservableObject {
    static let refreshTaskID = "wakelock.refresh"
    static let reminderID = "wakelock.reminder"
    /// I'M UP can end a sequence from this long before it starts ("already awake").
    static let earlyDismissWindow: TimeInterval = 3600

    @Published private(set) var schedules: [WakeSchedule]
    @Published private(set) var settings: SequenceSettings
    @Published private(set) var sound: SoundOption
    @Published private(set) var paused: Bool
    @Published private(set) var learnedCapacity: Int?
    @Published private(set) var authorization: AlarmManager.AuthorizationState
    @Published private(set) var notificationStatus: UNAuthorizationStatus = .notDetermined
    @Published private(set) var ledger: Ledger
    @Published private(set) var systemAlarms: [SystemAlarm] = []
    @Published private(set) var planned: [Occurrence] = []
    @Published private(set) var horizon: [Occurrence] = []
    @Published private(set) var beyondBudget: [Occurrence] = []
    /// The alarm budget of the last reconcile (caps, reserved by running sequences, horizon).
    @Published private(set) var budgetInfo: AlarmBudget?
    @Published private(set) var progress: ArmProgress?
    @Published private(set) var lastReconcile: Date?
    @Published private(set) var lastReconcileSummary = ""
    /// One-line message for the banner. VoiceOver announces it once, here at the source (not
    /// once per mounted BannerView).
    @Published var banner: String? {
        didSet {
            if let banner, banner != oldValue { AccessibilityNotification.Announcement(banner).post() }
        }
    }
    // Desk Lock (AlarmEngine+Desk.swift)
    @Published var pairings: [DeskPairing] = DeskKeychain.load()
    @Published var attendance: [AttendanceRecord] = AttendanceStore.load() ?? []
    @Published var deskLink: DeskLinkState = .idle

    let manager = AlarmManager.shared
    let log = DiagnosticLog.shared
    private let defaults = UserDefaults.standard
    private let ledgerURL: URL
    var calendar: Calendar { Calendar.autoupdatingCurrent }
    var reconciling = false
    var reconcileAgain = false
    private var pendingRearm = false
    private var started = false
    private var lastStates: [UUID: Bool] = [:]     // id → isAlerting
    /// When I'M UP last ended something (repeat presses within a few seconds are ignored).
    private var lastImUp: Date?
    /// UIKit background task that keeps an arming pass alive if the app is backgrounded.
    private var armingTask: UIBackgroundTaskIdentifier = .invalid
    /// Background tasks keeping post-dismissal sweeps alive briefly (fix/dismissal-lifecycle).
    private var sweepTasks: [String: UIBackgroundTaskIdentifier] = [:]
    /// One token per sweep loop: a restart for the same key supersedes the earlier loop (m4).
    private var sweepTokens = SweepTokens()
    /// Background task held from the start of an end (I'M UP / Desk / override) until its
    /// retries finish; the sweep task is begun before it ends, so there is no gap.
    private var dismissalTask: UIBackgroundTaskIdentifier = .invalid
    /// An end's retries/verification are still running: another I'M UP is a repeat (m2).
    private var endInProgress = false
    /// Pulses WakeLock saw ringing and then gone (stopped normally): a later I'M UP does not
    /// issue stop/cancel calls for them (M2). They are still tombstoned. In memory only.
    private var recentlyStopped: Set<UUID> = []
    /// Guard diagnostics written once per pulse and state (m6).
    private var guardLog = LogOnce()
    /// True when the last attempt to read AlarmKit's alarm list failed, so `systemAlarms` may be
    /// stale. Status is then not trusted (see `warnings`).
    @Published private(set) var systemReadFailed = false
    /// False if the ledger file exists but couldn't be read at launch (e.g. the process was
    /// started in the background after a restart, before the first unlock, when protected files
    /// and UserDefaults read as empty). Nothing is cancelled or armed until it has been re-read,
    /// so an empty in-memory copy can never be mistaken for "no schedules, all alarms orphans".
    private var stateLoaded = true
    var deskProbe: Task<DeskLinkState, Never>?      // single in-flight Mac check, shared by callers
    var codeFailures: [Date] = []
    @Published var pendingPairing: DeskPairing?
    /// Validation branch (DECISIONS #3): the stored Emergency scope preference. Existing installs
    /// are pinned to `.allFuture` (unchanged behaviour); production UI still calls
    /// `emergencyDisarm()`, which is `.allFuture`, until the redesign is approved.
    @Published private(set) var emergencyScopePreference: EmergencyScope = .allFuture
    /// Validation branch (DECISIONS #4): the person's own "It reached my Watch" confirmation.
    @Published private(set) var wristConfirmation: WristDeliveryConfirmation?
    /// Validation branch (DECISIONS #4, final): the person's answer to the audible-fallback
    /// consent step. nil = never asked: the engine arms the stored choice unchanged.
    @Published private(set) var audibleFallbackConsent: AudibleFallbackConsent?

    private enum Key {
        static let schedules = "schedules.v1"
        static let settings = "settings.v1"
        static let mvpDefaults = "settings.mvpDefaults.v1"
        static let sound = "sound.v1"
        static let paused = "paused.v1"
        static let capacity = "capacity.v1"
        static let capacityDate = "capacityDate.v1"
        static let pausedSince = "pausedSince.v1"
        static let emergencyScope = "emergency.scope.v1"
        static let wristConfirmation = "wrist.confirmation.v1"
        static let audibleFallbackConsent = "audible.fallback.consent.v1"
    }

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent("ledger.json")
        ledgerURL = url

        let d = UserDefaults.standard
        schedules = d.data(forKey: Key.schedules).flatMap { try? JSONDecoder().decode([WakeSchedule].self, from: $0) } ?? []
        settings = d.data(forKey: Key.settings).flatMap { try? JSONDecoder().decode(SequenceSettings.self, from: $0) } ?? SequenceSettings()
        // Only silence.caf ships now. Mornings armed earlier with a removed test sound would
        // name a file that is no longer in the bundle, so re-arm future mornings once.
        let storedSound = AlarmSoundPolicy.resolveStored(d.string(forKey: Key.sound))
        sound = SoundOption(rawValue: storedSound.file) ?? .default
        if storedSound.needsRearm {
            pendingRearm = true
            d.set(SoundOption.silence.rawValue, forKey: Key.sound)
        }
        paused = d.bool(forKey: Key.paused)
        // A learned iOS limit is re-probed after a day, so one bad reading can't shrink the
        // horizon for ever.
        if let when = d.object(forKey: Key.capacityDate) as? Date, Date().timeIntervalSince(when) < 86_400 {
            learnedCapacity = d.object(forKey: Key.capacity) as? Int
        } else {
            learnedCapacity = nil
        }
        let ledgerData = try? Data(contentsOf: url)
        ledger = ledgerData.flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
        authorization = AlarmManager.shared.authorizationState
        stateLoaded = ledgerData != nil || !FileManager.default.fileExists(atPath: url.path)
        // The prototype only saved settings after a change. An existing install with no saved
        // settings was running the prototype defaults, so it migrates (guarded: never while a
        // morning is running or about to start) instead of silently decoding the new default.
        if d.data(forKey: Key.settings) == nil,
           d.data(forKey: Key.schedules) != nil || ledgerData != nil {
            settings = SequenceSettings.legacyDefaults
        }
        migrateToMVPDefaults(d)
        // Validation branch: pin the Emergency scope once (existing installs keep `.allFuture`).
        // Only while saved state is readable, so a pre-unlock launch can't look like a new install.
        let existingInstall = d.data(forKey: Key.schedules) != nil || ledgerData != nil || d.bool(forKey: "onboarded")
        let scope = EmergencyScopePreference.resolve(stored: d.string(forKey: Key.emergencyScope), isExistingInstall: existingInstall)
        emergencyScopePreference = scope.scope
        if scope.needsWrite && stateLoaded { d.set(scope.scope.rawValue, forKey: Key.emergencyScope) }
        wristConfirmation = WristDeliveryConfirmation.decode(d.data(forKey: Key.wristConfirmation))
        audibleFallbackConsent = AudibleFallbackConsent.decode(d.data(forKey: Key.audibleFallbackConsent))
    }

    /// One-time move from the prototype defaults (5 s × 30 min, 3 mornings ahead) to the MVP
    /// defaults (5 s × 15 min, 2 mornings ahead: 360 pending; 30 min optional, ≤ 720). Only applies if the user never
    /// changed the defaults, and never while a morning is running or about to start (changing
    /// the shape mid-sequence would re-key it); in that case it is retried on a later launch.
    /// Also clamps settings saved outside the offered options (e.g. 7 mornings from a v1.1
    /// test build) to the nearest offered value, so what Settings shows is what rings.
    private func migrateToMVPDefaults(_ d: UserDefaults) {
        guard stateLoaded else { return }
        let now = Date()
        // Rules in Shared/Core/EngineRules.swift (SettingsMigration), unit-tested.
        if SettingsMigration.isMorningInProgress(ledger, now: now) { return }
        let s = SettingsMigration.migrated(settings, mvpDefaultsDone: d.bool(forKey: Key.mvpDefaults))
        if s != settings {
            let old = settings
            settings = s
            if let data = try? JSONEncoder().encode(s) { d.set(data, forKey: Key.settings) }
            learnedCapacity = nil
            if let minutes = SettingsMigration.bannerMinutes(old: old, new: s) {
                banner = "Mornings now last \(minutes) minutes. Change it in Settings › Vibration."
            }
        }
        d.set(true, forKey: Key.mvpDefaults)
    }

    /// Re-reads saved state if it was unreadable at launch. Returns false while it still is.
    private func ensureStateLoaded() -> Bool {
        if stateLoaded { return true }
        guard let data = try? Data(contentsOf: ledgerURL) else { return false }
        ledger = (try? JSONDecoder().decode(Ledger.self, from: data)) ?? Ledger()
        schedules = defaults.data(forKey: Key.schedules).flatMap { try? JSONDecoder().decode([WakeSchedule].self, from: $0) } ?? schedules
        settings = defaults.data(forKey: Key.settings).flatMap { try? JSONDecoder().decode(SequenceSettings.self, from: $0) } ?? settings
        sound = defaults.string(forKey: Key.sound).flatMap(SoundOption.init(rawValue:)) ?? sound
        paused = defaults.bool(forKey: Key.paused)
        stateLoaded = true
        log.log("Saved state read late (was unreadable at launch): \(schedules.count) schedules, ledger \(ledger.allIDs.count) alarms")
        return true
    }

    // MARK: - Lifecycle

    func start() {
        guard !started else { return }
        started = true
        let bundle = Bundle.main
        log.log("Launch: WakeLock \(bundle.shortVersion) (\(bundle.buildNumber)), iOS \(UIDevice.current.systemVersion), "
                + "\(schedules.count) schedules, ledger \(ledger.allIDs.count) alarms, low power \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
        refreshSystem(reason: "launch")

        Task { [weak self] in
            guard let stream = self?.manager.alarmUpdates else { return }
            for await alarms in stream { self?.ingest(alarms, reason: "alarmUpdates") }
        }
        Task { [weak self] in
            guard let stream = self?.manager.authorizationUpdates else { return }
            for await state in stream {
                guard let self else { return }
                let changed = state != self.authorization
                if changed { self.log.log("Alarms permission → \(Self.name(state))") }
                self.authorization = state
                // Re-check at once: refreshes status, warnings and the reminder notification
                // (e.g. "Alarms permission is off") instead of waiting for the next foreground.
                if changed { await self.reconcile(reason: "permission changed") }
            }
        }
        observe(.NSSystemTimeZoneDidChange, reason: "time zone changed")
        observe(UIApplication.significantTimeChangeNotification, reason: "significant time change")
        observe(.NSProcessInfoPowerStateDidChange, reason: nil) { [weak self] in
            self?.log.log("Low Power Mode → \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
        }
        Task { await reconcile(reason: "launch") }
    }

    func foregrounded() {
        // Tombstone sweep FIRST (guard on a fresh read): catches pulses of a dismissed session
        // that survived while the app was suspended, before anything else runs.
        sweepTombstones(reason: "foreground")
        reloadDeskState()
        Task {
            await refreshNotificationStatus()
            await reconcile(reason: "foreground")
            await refreshSleep()          // also when Alarms permission is off
        }
    }

    func backgroundRefresh() async {
        log.log("Background refresh ran")
        sweepTombstones(reason: "background refresh")      // guard first (M1), then reconcile (step 0)
        await reconcile(reason: "background refresh")
    }

    /// Reads AlarmKit and runs the post-dismissal guard on it (launch, foreground, background
    /// refresh): any surviving pulse of a dismissed session is stopped and cancelled at once.
    func sweepTombstones(reason: String) {
        guard ensureStateLoaded(), !ledger.tombstones.isEmpty else { return }
        refreshSystem(reason: reason)
    }

    private func observe(_ name: Notification.Name, reason: String?, also: (() -> Void)? = nil) {
        Task { [weak self] in
            for await _ in NotificationCenter.default.notifications(named: name) {
                guard let self else { return }
                also?()
                if let reason {
                    self.log.log("Event: \(reason) (zone \(TimeZone.current.identifier))")
                    await self.reconcile(reason: reason)
                }
            }
        }
    }

    // MARK: - Editing

    /// True while a sequence from this schedule is running or ringing: its dismissal device,
    /// kind and alarm mode can't change until it ends (the running sequence would continue
    /// anyway; see Reconciler), so a commitment can't be escaped by editing it.
    func isLocked(_ scheduleID: UUID, now: Date = Date()) -> Bool {
        let alerting = Set(systemAlarms.filter(\.isAlerting).map(\.id))
        return ledger.occurrences.values.contains {
            !$0.isTest && $0.scheduleIDs.contains(scheduleID)
                && ($0.isRunning(at: now) || $0.alarms.keys.contains(where: alerting.contains))
        }
    }

    /// `askForNotifications: false` skips the notifications prompt (onboarding has its own step).
    func upsert(_ schedule: WakeSchedule, askForNotifications: Bool = true) {
        _ = ensureStateLoaded()   // never save over the real list with a not-yet-readable empty one
        // Sleep target: recommended vs manual bedtime (bedtime only; not part of any alarm key).
        var s = sleepAdjusted(schedule)
        if let old = schedules.first(where: { $0.id == s.id }), isLocked(s.id),
           old.endMode != s.endMode || old.kind != s.kind || old.alarmMode != s.alarmMode || old.escalateAfterMinutes != s.escalateAfterMinutes {
            s.endMode = old.endMode; s.kind = old.kind; s.alarmMode = old.alarmMode; s.escalateAfterMinutes = old.escalateAfterMinutes
            log.log("Edit of running commitment: dismissal/mode change refused until it ends")
            banner = "This commitment is running. Its dismissal and alarm mode can change after it ends."
        }
        if s.isOneOff {
            // Keep the existing day when only the label changed, so re-saving a one-off that
            // already rang this morning doesn't move it to tomorrow.
            let old = schedules.first { $0.id == s.id }
            let unchanged = old.map { $0.isOneOff && $0.isEnabled && $0.hour == s.hour && $0.minute == s.minute } ?? false
            if !(unchanged && s.oneOffDay != nil) {
                s.oneOffDay = WakeSchedule.nextOneOffDay(hour: s.hour, minute: s.minute, now: Date(), calendar: calendar)
            }
        }
        if let i = schedules.firstIndex(where: { $0.id == s.id }) { schedules[i] = s } else { schedules.append(s) }
        schedules.sort { ($0.hour, $0.minute) < ($1.hour, $1.minute) }
        saveSchedules()
        log.log("Schedule saved: \(describe(s))")
        Task {
            if askForNotifications { await requestNotificationsIfNeeded() }
            await reconcile(reason: "schedule saved")
        }
    }

    func delete(_ id: UUID) {
        _ = ensureStateLoaded()
        guard let s = schedules.first(where: { $0.id == id }) else { return }
        schedules.removeAll { $0.id == id }
        saveSchedules()
        log.log("Schedule deleted: \(describe(s))")
        Task { await reconcile(reason: "schedule deleted") }
    }

    func setEnabled(_ id: UUID, _ on: Bool) {
        _ = ensureStateLoaded()
        guard let i = schedules.firstIndex(where: { $0.id == id }) else { return }
        schedules[i].isEnabled = on
        if on, schedules[i].isOneOff {
            schedules[i].oneOffDay = WakeSchedule.nextOneOffDay(hour: schedules[i].hour, minute: schedules[i].minute,
                                                                 now: Date(), calendar: calendar)
        }
        saveSchedules()
        log.log("Schedule \(on ? "on" : "off"): \(describe(schedules[i]))")
        Task { await reconcile(reason: on ? "schedule on" : "schedule off") }
    }

    func updateSettings(_ new: SequenceSettings) {
        _ = ensureStateLoaded()
        guard new != settings else { return }
        settings = new
        learnedCapacity = nil           // re-learn the system limit for the new shape
        defaults.removeObject(forKey: Key.capacity)
        if let data = try? JSONEncoder().encode(new) { defaults.set(data, forKey: Key.settings) }
        log.log("Settings: every \(new.intervalSeconds) s (effective \(new.effectiveIntervalSeconds) s) for \(new.durationMinutes) min "
                + "(\(new.alarmCount) alarms), arm ahead \(new.armAhead) (effective \(new.effectiveArmAhead))")
        Task { await reconcile(reason: "settings changed") }
    }

    func setSound(_ s: SoundOption) {
        guard s != sound else { return }
        sound = s
        defaults.set(s.rawValue, forKey: Key.sound)
        log.log("Sound → \(s.rawValue). Re-arming future mornings with it.")
        // Existing alarms keep their old sound; the next reconcile pass (serialised after any
        // pass already running) replaces every future morning.
        pendingRearm = true
        Task { await reconcile(reason: "sound changed") }
    }

    // MARK: - Status for the UI

    /// How completely `occ` is armed, verified against what AlarmKit holds. Without the Alarms
    /// permission nothing can ring, so nothing counts as present (never "armed" while denied).
    func health(_ occ: Occurrence, now: Date = Date()) -> OccurrenceHealth {
        Reconciler.health(of: occ, ledger: ledger, system: trustedSystem, now: now)
    }

    /// AlarmKit's alarms as far as they can ring: empty unless the Alarms permission is granted.
    private var trustedSystem: [SystemAlarm] { authorization == .authorized ? systemAlarms : [] }

    /// How far ahead WakeLock is really armed: the unbroken run of fully armed mornings and the
    /// first one that isn't (it needs WakeLock to run before it). Nothing counts while paused.
    func coverage(now: Date) -> Coverage {
        guard !paused else { return Coverage(firstGap: nextOccurrence(now: now)) }
        return Reconciler.coverage(desired: planned, ledger: ledger, system: trustedSystem, now: now)
    }

    /// The next morning that will (or should) ring, ignoring mornings already ended with I'M UP.
    func nextOccurrence(now: Date) -> Occurrence? {
        planned.first { $0.start > now && !ledger.isDismissed($0) }
    }

    /// The one sequence an action would end right now among those `matching` (e.g. iPhone- or
    /// Mac-dismissed): the one ringing, else the one running, else the next one starting within
    /// the hour. Never more than one. Commitments are independent, so I'M UP looks only at
    /// iPhone-dismissed sequences and Mac proof only at Desk Lock ones.
    func activeOccurrence(now: Date, matching: (ArmedOccurrence) -> Bool = { _ in true }) -> ArmedOccurrence? {
        Reconciler.endTarget(ledger: ledger, system: systemAlarms, now: now, earlyWindow: Self.earlyDismissWindow,
                             matching: matching)
    }

    /// The iPhone-dismissed sequence I'M UP would end right now (Desk Lock ones end at the Mac).
    func activePhoneOccurrence(now: Date) -> ArmedOccurrence? {
        activeOccurrence(now: now, matching: { !$0.deskLock })
    }

    /// Untracked alarms (e.g. left by a crash mid-arm) are ringing: only I'M UP ends those.
    var untrackedRinging: Bool {
        let known = ledger.allIDs
        return systemAlarms.contains { $0.isAlerting && !known.contains($0.id) }
    }

    /// I'M UP is available while an iPhone-dismissed sequence is ringing, running or imminent,
    /// or untracked alarms ring. A Desk Lock session alone doesn't offer it (it ends at the Mac).
    func canEnd(now: Date) -> Bool { untrackedRinging || activePhoneOccurrence(now: now) != nil }

    var isRinging: Bool { systemAlarms.contains { $0.isAlerting } }
    var soundAvailable: Bool { AlarmSoundPolicy.mayArm(silentBundled: sound.isBundled) }
    var enabledSchedules: [WakeSchedule] { schedules.filter(\.isEnabled) }

    func status(now: Date) -> HomeStatus {
        if let p = progress { return .arming(p) }
        if isRinging { return .ringing }
        if enabledSchedules.isEmpty && activeOccurrence(now: now) == nil { return .noAlarms }
        if authorization != .authorized { return .needsPermission }
        if paused { return .paused }
        guard let next = nextOccurrence(now: now) else { return .noAlarms }
        let h = health(next, now: now)
        if h.isComplete { return .armed }
        return h.present > 0 ? .incomplete : .notArmed
    }

    func warnings(now: Date) -> [EngineWarning] {
        var w: [EngineWarning] = []
        let hasSchedules = !enabledSchedules.isEmpty
        if hasSchedules && authorization == .denied {
            w.append(.init(id: "perm", severity: .critical, title: "Alarms are turned off for WakeLock",
                           detail: "Nothing can ring. Turn on Alarms in Settings › Apps › WakeLock."))
        }
        if !soundAvailable {
            w.append(.init(id: "sound", severity: .critical, title: "Silent sound missing",
                           detail: "WakeLock won't arm without it. Reinstall the app."))
        }
        if hasSchedules && systemReadFailed {
            w.append(.init(id: "unverified", severity: .caution, title: "Couldn't check iOS alarms",
                           detail: "The status shown may be out of date. Tap Verify now in Readiness."))
        }
        if hasSchedules, !paused, authorization == .authorized, progress == nil, let next = nextOccurrence(now: now) {
            let h = health(next, now: now)
            let when = Self.dayTime(next.start, calendar: calendar)
            if h.isMissing {
                w.append(.init(id: "missing", severity: .critical, title: "\(when) is not armed",
                               detail: "Tap Verify now in Readiness. If it stays red, see the Troubleshooting log in About."))
            } else if !h.isComplete {
                w.append(.init(id: "partial", severity: .critical, title: "\(when) is only partly armed",
                               detail: "\(h.present) of \(h.expected) alarms are scheduled. Shorten the duration or lengthen the interval in Settings."))
            } else if let gap = coverage(now: now).firstGap, gap.start.timeIntervalSince(now) < 24 * 3600 {
                // The next morning is fine, but a later one within a day isn't armed yet.
                w.append(.init(id: "gap", severity: .caution,
                               title: "\(Self.dayTime(gap.start, calendar: calendar)) isn't armed yet",
                               detail: "Open WakeLock before then so it can arm it."))
            }
        }
        if let cap = learnedCapacity, hasSchedules {
            w.append(.init(id: "cap", severity: .caution, title: "Fewer mornings kept ready",
                           detail: "iOS limits how many alarms an app can set (\(cap) here). Open WakeLock each morning (I'M UP does this) to keep them ready."))
        }
        if paused && hasSchedules {
            w.append(.init(id: "paused", severity: .caution, title: "Arming is paused",
                           detail: "Emergency disarm is on. Resume arming in Settings."))
        }
        return w
    }

    // MARK: - Reconcile

    /// Brings AlarmKit in line with the schedules. Safe to call any time; calls are serialised.
    func reconcile(reason: String) async {
        if reconciling { reconcileAgain = true; return }
        reconciling = true
        defer { reconciling = false }
        repeat {
            reconcileAgain = false
            await reconcileOnce(reason: reason)
        } while reconcileAgain
    }

    private func reconcileOnce(reason: String) async {
        let now = Date()
        guard ensureStateLoaded() else {
            lastReconcileSummary = "Not checked: saved data not readable yet (unlock the iPhone)"
            log.log("Reconcile (\(reason)): skipped, saved state not readable yet (not unlocked since restart?)")
            return
        }
        authorization = manager.authorizationState
        expireLearnedCapacity(now: now)
        disableFinishedOneOffs(now: now)
        ledger.pruneDismissed(now: now)
        // DECISIONS #4: the consented five-minute fallback is applied here, at arming time, never
        // stored into a schedule (armedSchedules returns the stored schedules without consent).
        // D2 one-day skips / rest days (ARCHITECTURE §3.2, `UIFlags.oneDaySkips`, OFF): fully
        // skipped occurrences leave the plan, so the Reconciler cancels their alarms and re-arms
        // them if the skip is removed. Ringing / running / imminent tracked sequences are
        // protected. With the flag OFF the log is empty and `apply` returns the planner output.
        planned = PlanSkipFilter.apply(Planner.occurrences(for: armedSchedules, settings: settings, now: now, calendar: calendar,
                                                           days: max(8, settings.armAhead + 2)),
                                       log: planExceptions, schedules: schedules, calendar: calendar,
                                       protecting: PlanSkipLock.protectedKeys(ledger: ledger,
                                                                              alerting: Set(systemAlarms.filter(\.isAlerting).map(\.id)),
                                                                              now: now))

        if authorization == .notDetermined, !enabledSchedules.isEmpty {
            do { authorization = try await manager.requestAuthorization() } catch {
                log.log("requestAuthorization error: \(error)")
            }
        }
        guard authorization == .authorized else {
            lastReconcileSummary = "Not armed: Alarms permission \(Self.name(authorization))"
            log.log("Reconcile (\(reason)): skipped, permission \(Self.name(authorization))")
            await updateReminder(now: now)
            return
        }
        guard soundAvailable else {
            log.log("Reconcile (\(reason)): REFUSED, sound \(sound.rawValue) not in bundle (no audible fallback)")
            return
        }

        // Read AlarmKit first: if it can't be read, nothing is cancelled (a sound change stays
        // pending), so a failed read can never leave future mornings cleared and not re-armed.
        guard let system = readSystem() else { return }
        if pendingRearm {
            pendingRearm = false
            let cutoff = now.addingTimeInterval(Reconciler.defaultLead)
            var n = 0
            for (key, occ) in ledger.occurrences where occ.start > cutoff && !occ.isTest {
                occ.alarms.keys.forEach(cancelQuietly)
                ledger.occurrences[key] = nil
                n += 1
            }
            saveLedger()
            log.log("Re-arm: cleared \(n) future mornings to apply the new sound")
        }

        // Sequences armed by v1.0/v1.1 have no schedule IDs: adopt them from the plan (same key),
        // so edit locking, the no-twin rule and scoped dismissals apply to them too.
        var adopted = 0
        for occ in planned where ledger.occurrences[occ.key]?.scheduleIDs.isEmpty == true && ledger.occurrences[occ.key]?.isTest == false {
            ledger.occurrences[occ.key]?.scheduleIDs = occ.scheduleIDs
            ledger.occurrences[occ.key]?.profile = occ.profile
            adopted += 1
        }
        if adopted > 0 { saveLedger(); log.log("Upgrade: adopted schedule IDs for \(adopted) armed sequence(s)") }

        if paused { recordPausedCommitments(until: now) }
        let desired = paused ? [] : planned
        // Honest budget (Shared/Core AlarmBudget): per-sequence and total pending caps, running
        // sequences' remaining alarms count against the total, next sequence first.
        let b = AlarmBudget.compute(desired: desired.filter { !ledger.isDismissed($0) }, settings: settings, now: now,
                                    learnedCapacity: learnedCapacity)
        budgetInfo = b
        let plan = Reconciler.plan(desired: desired, ledger: ledger, system: system, now: now, budget: b.budget,
                                   forceFirstFuture: b.reserved == 0)
        horizon = plan.chosen
        beyondBudget = plan.beyondBudget

        // Dismissed sessions first (fix/dismissal-lifecycle, Reconciler step 0): any of their
        // pulses still in AlarmKit is stopped and cancelled, ringing or imminent included.
        if !plan.tombstoned.isEmpty {
            for id in plan.stop { try? manager.stop(id: id) }
            log.log("Reconcile (\(reason)): \(plan.tombstoned.count) pulse(s) of dismissed session(s) still in iOS "
                    + "(\(plan.stop.count) alerting): stopped and cancelled")
        }
        if !plan.skippedDismissed.isEmpty && reason != "foreground" {
            log.log("Reconcile (\(reason)): not re-arming \(plan.skippedDismissed.count) ended session(s) (tombstone/dismissed)")
        }
        // Cancel first, so capacity is free before scheduling.
        for id in plan.cancel { cancelQuietly(id) }
        recordMissedSessions(now: now, dropping: Array(plan.dropKeys))
        // Dropped sequences' departed IDs stay attributable for a day (`Ledger.retired`, m1).
        ledger.drop(plan.dropKeys)
        recordPlannedExceptions(now: now)
        // IDs AlarmKit no longer lists leave `alarms` (as before) but are remembered as departed,
        // so ending the morning can still stop/cancel them if they were only hidden.
        ledger.forget(plan.forget)
        if !plan.cancel.isEmpty {
            for key in ledger.occurrences.keys {
                ledger.occurrences[key]?.alarms = ledger.occurrences[key]?.alarms.filter { !plan.cancel.contains($0.key) } ?? [:]
            }
        }
        saveLedger()

        // The next morning that hasn't started: kept even if only partly armed at the iOS limit.
        let primaryCutoff = now.addingTimeInterval(Reconciler.defaultLead)
        let scheduled = await apply(plan.toSchedule, primaryKey: plan.chosen.first { $0.start > primaryCutoff }?.key)

        refreshSystem(reason: "verify")
        let verify = horizon.filter { $0.start > Date() }.map { health($0) }
        let complete = verify.filter(\.isComplete).count
        lastReconcile = Date()
        let nextText = verify.first.map { "\(Self.dayTime($0.start, calendar: calendar)) \($0.present)/\($0.expected)" } ?? "none"
        lastReconcileSummary = "\(complete)/\(verify.count) mornings fully armed · next \(nextText) · \(systemAlarms.count) alarms in iOS"
        if !plan.isNoOp || reason != "foreground" {
            log.log("Reconcile (\(reason)): cancelled \(plan.cancel.count), scheduled \(scheduled), "
                    + "dropped \(plan.dropKeys.count), beyond budget \(plan.beyondBudget.count). \(lastReconcileSummary)")
        }
        await updateReminder(now: Date())
        await refreshSleep()
        submitBackgroundRefresh()
    }

    /// Schedules missing alarms. Returns how many were scheduled. The ledger is saved every few
    /// alarms, so if iOS suspends or kills the app mid-arm, everything already in AlarmKit is
    /// still tracked (and can be ended with I'M UP). Runs as a background task so locking the
    /// phone right after an edit doesn't cut it short.
    private func apply(_ requests: [ScheduleRequest], primaryKey: String?) async -> Int {
        let total = requests.reduce(0) { $0 + $1.missing.count }
        guard total > 0 else { return 0 }
        progress = ArmProgress(done: 0, total: total)
        endArmingTask()
        // UIKit requires the expiration handler to end the task, otherwise iOS terminates the
        // app. Ending it just lets iOS suspend us; the ledger is saved every 20 alarms and the
        // next launch/foreground finishes the job.
        armingTask = UIApplication.shared.beginBackgroundTask(withName: "WakeLock arming") { [weak self] in
            MainActor.assumeIsolated {
                self?.log.log("Arming: background time expired; continuing on next launch/foreground")
                self?.endArmingTask()
            }
        }
        defer {
            progress = nil
            endArmingTask()
        }

        var scheduled = 0
        var failures = 0
        outer: for req in requests {
            let occ = req.occurrence
            var armed = ledger.occurrences[occ.key]
                ?? ArmedOccurrence(key: occ.key, start: occ.start, end: occ.end, deskLock: occ.deskLock, label: sessionLabel(occ),
                                   scheduleIDs: occ.scheduleIDs, profile: occ.profile)
            let indexByDate = Dictionary(occ.fireDates.enumerated().map { (Reconciler.secondKey($1), $0 + 1) },
                                         uniquingKeysWith: { a, _ in a })
            for date in req.missing {
                // Silent only: re-checked before every alarm, so a sound change mid-pass can
                // never hand AlarmKit a file that isn't in the bundle (it would fall back to loud).
                guard soundAvailable else {
                    ledger.occurrences[occ.key] = armed
                    saveLedger()
                    log.log("Arming stopped: sound \(sound.rawValue) not in bundle (no audible fallback)")
                    break outer
                }
                let index = indexByDate[Reconciler.secondKey(date)] ?? 0
                let id = UUID()
                do {
                    _ = try await manager.schedule(id: id, configuration: configuration(id: id, index: index, count: occ.count, fire: date,
                                                                                               profile: occ.profile, audible: occ.isAudible(index: index)))
                    // I'M UP or Emergency disarm may have run while we were awaiting: never
                    // resurrect a morning that was just ended or disarmed.
                    if paused || ledger.isDismissed(occ) {
                        cancelQuietly(id)
                        for other in armed.alarms.keys { cancelQuietly(other) }
                        if ledger.isDismissed(occ) {
                            ledger.tombstoneLateArmed(occ, ids: armed.alarms.merging([id: date]) { a, _ in a }, now: Date())
                        }
                        ledger.occurrences[occ.key] = nil
                        saveLedger()
                        log.log("Arming of \(Self.dayTime(occ.start, calendar: calendar)) aborted: ended or disarmed meanwhile")
                        break outer
                    }
                    armed.alarms[id] = date
                    scheduled += 1
                    progress?.done += 1
                    if scheduled % 20 == 0 {
                        ledger.occurrences[occ.key] = armed
                        saveLedger()
                    }
                } catch AlarmManager.AlarmError.maximumLimitReached {
                    if paused || ledger.isDismissed(occ) {
                        // Disarm/I'M UP raced this call; not a real limit.
                        for other in armed.alarms.keys { cancelQuietly(other) }
                        if ledger.isDismissed(occ) { ledger.tombstoneLateArmed(occ, ids: armed.alarms, now: Date()) }
                        ledger.occurrences[occ.key] = nil
                        saveLedger()
                        break outer
                    }
                    let inSystem = readSystem()?.count ?? ledger.allIDs.count + armed.alarms.count
                    learnedCapacity = inSystem
                    defaults.set(inSystem, forKey: Key.capacity)
                    defaults.set(Date(), forKey: Key.capacityDate)
                    // Never roll back a sequence that is running or about to ring.
                    let imminent = occ.start <= Date().addingTimeInterval(Reconciler.defaultLead)
                    if occ.key == primaryKey || imminent {
                        ledger.occurrences[occ.key] = armed
                        log.log("iOS alarm limit reached at \(inSystem) alarms. Next morning PARTIAL: \(armed.alarms.count)/\(occ.count)")
                    } else {
                        for id in armed.alarms.keys { cancelQuietly(id) }
                        ledger.occurrences[occ.key] = nil
                        log.log("iOS alarm limit reached at \(inSystem) alarms. Rolled back \(Self.dayTime(occ.start, calendar: calendar)); arming fewer mornings ahead")
                    }
                    saveLedger()
                    break outer
                } catch {
                    failures += 1
                    log.log("schedule \(Self.clock(date)) FAILED: \(error)")
                    if failures >= 5 {
                        ledger.occurrences[occ.key] = armed
                        saveLedger()
                        log.log("Too many scheduling errors; stopping this pass")
                        break outer
                    }
                }
            }
            ledger.occurrences[occ.key] = armed
            saveLedger()
        }
        return scheduled
    }

    private func configuration(id: UUID, index: Int, count: Int, fire: Date, profile: SequenceProfile,
                               audible: Bool) -> AlarmManager.AlarmConfiguration<WakeMetadata> {
        // iOS 26.1+ draws its own Stop control (it stops this one alarm only). The secondary
        // button never ends a sequence by itself:
        //  - iPhone-dismissed sequences: "Open" just brings WakeLock to the front
        //    (OpenWakeLockIntent stops only the alerting alarm); the morning ends with I'M UP.
        //  - Desk Lock sequences: "At desk" asks the paired Mac (DeskCheckIntent); only a signed
        //    "present" answer ends the sequence.
        // Each alarm carries its own sound, which is how escalation works: the first alarms use
        // the silent file, later ones the audible one (explicit opt-in per commitment).
        let desk = profile.deskLock
        let name = profile.kind == .work ? "Work Lock" : "WakeLock"
        let title = desk ? "\(name) · scan your Mac to end" : "\(name) · open WakeLock and hold to end"
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: title),
            secondaryButton: desk
                ? AlarmButton(text: "At desk", textColor: .white, systemImageName: "desktopcomputer")
                : AlarmButton(text: "Open", textColor: .white, systemImageName: "iphone"),
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes<WakeMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: WakeMetadata(index: index, count: count),
            tintColor: .orange)
        return AlarmManager.AlarmConfiguration<WakeMetadata>(
            countdownDuration: nil,
            schedule: .fixed(fire),
            attributes: attributes,
            stopIntent: StopWakeAlarmIntent(alarmID: id.uuidString),
            secondaryIntent: secondaryIntent(desk: desk, alarmID: id.uuidString),
            sound: audible ? AudibleSound.alertSound : sound.alertSound)
    }

    private func secondaryIntent(desk: Bool, alarmID: String) -> (any LiveActivityIntent)? {
        if desk { return DeskCheckIntent(alarmID: alarmID) }
        return OpenWakeLockIntent(alarmID: alarmID)
    }

    // MARK: - Ending

    /// I'M UP: ends the ONE current (or imminent) iPhone-dismissed sequence, verifies it is gone,
    /// then tops up the next ones. Mac-dismissed (Desk Lock) sequences and every other
    /// commitment are untouched.
    @discardableResult
    func imUp() async -> Bool {
        beginDismissalTask()      // before anything else: the app may be backgrounded right after the hold
        refreshSystem(reason: "I'M UP check")
        let now = Date()
        if activeOccurrence(now: now, matching: { !$0.deskLock }) == nil, let desk = activeDesk {
            log.log("I'M UP refused: \(desk.isTest ? "desk quick test" : Self.dayTime(desk.start, calendar: calendar)) is Desk Lock")
            banner = "This session ends at your Mac. Scan the code on your Mac to end it."
            if !endInProgress { endDismissalTask() }
            return false
        }
        return await endActive(attendance: (.atDesk, .iphone))
    }

    /// Ends one active sequence (see `activeOccurrence`). Used by I'M UP, Desk Lock proof and the
    /// emergency override:
    ///  - I'M UP (method .iphone) only ends an iPhone-dismissed sequence.
    ///  - Mac proof (code / QR / LAN / intent) only ends a Desk Lock sequence, and only the one
    ///    `expectKey` names, if given.
    ///  - The override (outcome .override) ends the sequence `expectKey` names, else any active one.
    /// Only the target's alarms are stopped; other commitments ringing at the same time continue.
    @discardableResult
    func endActive(attendance outcome: (AttendanceRecord.Outcome, AttendanceRecord.Method?), expectKey: String? = nil) async -> Bool {
        // No `await` anywhere before the stop/cancel pass: if iOS suspends the app right after
        // the hold, the dismissal is persisted and every listed pulse already cancelled.
        beginDismissalTask()
        let now = Date()
        _ = ensureStateLoaded()
        // If AlarmKit can't be read, act on the last known state rather than doing nothing, and
        // pick the target from the fresh read when there is one.
        let system = readSystem() ?? systemAlarms
        systemAlarms = system
        let isOverride = outcome.0 == .override
        let byIPhone = outcome.1 == .iphone
        // Pulses of an already-dismissed session ringing are the guard's job: they don't make a
        // second press a new one (m2).
        let anyRinging = PostDismissalGuard.anyLiveRinging(ledger: ledger, system: system)
        // A second I'M UP tap right after one that ended something (nothing ringing any more), or
        // while that end is still retrying, is the same press: it must not go on to end a
        // separate backup alarm due within the hour.
        if byIPhone && !isOverride && Reconciler.isRepeatPress(lastEnded: lastImUp, now: now, anyRinging: anyRinging,
                                                               inProgress: endInProgress) {
            log.log("I'M UP pressed again within \(Int(Reconciler.repeatPressWindow)) s"
                    + (endInProgress ? " while the first is still verifying" : "") + "; ignored (already ended)")
            if !endInProgress { endDismissalTask() }
            return true
        }
        let matching: (ArmedOccurrence) -> Bool = { occ in
            if let k = expectKey, occ.key != k { return false }
            if isOverride { return true }
            return byIPhone ? !occ.deskLock : occ.deskLock
        }
        let span = TimeInterval(settings.durationMinutes * 60)
        // Untracked ringing alarms (e.g. left by a crash mid-arm) can only be ended by I'M UP or
        // the override. Their window is recorded only for the iPhone-dismissed commitments it
        // overlaps, so it can never suppress a Desk Lock / work session.
        let includeUntracked = byIPhone || isOverride
        let guessStart = min(system.filter(\.isAlerting).compactMap(\.fireDate).min() ?? now, now)
        let guessEnd = now.addingTimeInterval(span)
        let scope = planned.filter { !$0.deskLock && $0.start <= guessEnd && $0.end >= guessStart }
            .flatMap(\.scheduleIDs)
        // Pure decision (Shared/Core, unit-tested).
        let end = Reconciler.endPlan(ledger: ledger, system: system, now: now,
                                     earlyWindow: Self.earlyDismissWindow, span: span,
                                     matching: matching, includeUntracked: includeUntracked,
                                     untrackedScope: Array(Set(scope)), recentlyStopped: recentlyStopped)
        let target = end.target
        if !byIPhone && !isOverride && target == nil {
            log.log("Desk end refused: the active sequence is not the expected Desk Lock session")
            banner = "No Desk Lock session to end right now."
            if !endInProgress { endDismissalTask() }
            return false
        }
        if isOverride && target == nil && expectKey != nil {
            banner = "That session has already ended."
            if !endInProgress { endDismissalTask() }
            return false
        }
        if end.isNoOp {
            // Nothing ringing and nothing due within the hour: record nothing, so a stray press
            // can never suppress a later morning.
            log.log("End pressed with nothing ringing or due; nothing to end")
            if !endInProgress { endDismissalTask() }
            return true
        }
        // A sequence reconcile already dropped (finished), found through a surfacing hidden
        // pulse (m1): its outcome is already recorded, so attendance is not rewritten.
        let alreadyFinished = target.map { ledger.occurrences[$0.key] == nil } ?? false
        log.log("End (\(outcome.0.rawValue)/\(outcome.1?.rawValue ?? "-")). Ending \(target.map { $0.isTest ? "quick test" : Self.dayTime($0.start, calendar: calendar) + " " + $0.label + (alreadyFinished ? " (already finished; late pulse)" : "") } ?? "untracked ringing alarms"); "
                + "stopping \(end.stop.count) ringing")

        // fix/dismissal-lifecycle: the dismissal (key, window and a session-wide tombstone of
        // every pulse ID) is PERSISTED FIRST, then stop/cancel are issued. If the process is
        // suspended or killed mid-way, the next reconcile still finishes the job and never re-arms.
        let reasonTag = isOverride ? "override" : byIPhone ? "imup" : "desk"
        let dismissal = DismissalPlan.make(end: end, ledger: ledger, system: system, now: now,
                                           reason: target?.isTest == true ? "test" : reasonTag)
        ledger = dismissal.ledgerAfter
        saveLedger()
        // Provisional, before any suspension point: a repeat press is treated as a repeat (m2).
        if byIPhone { lastImUp = now }
        endInProgress = true
        let targets = dismissal.cancel
        log.log("Dismissal start (\(reasonTag)): \(dismissal.tombstone?.key ?? "-"), stop \(end.stop.count) alerting + "
                + "\(end.stopDue.count) due/hidden, cancel \(targets.count), tombstoned only \(end.tombstoneOnly.count) "
                + "(tombstone persisted first)")
        // One synchronous pass, no await: ringing ones stop first, then every pulse is cancelled
        // (listed ones first, earliest first), then due/hidden ones also get stop().
        var cancelErrors = 0
        for id in end.stop { try? manager.stop(id: id) }
        for id in dismissal.cancelOrder where !cancelLogged(id) { cancelErrors += 1 }
        for id in end.stopDue { try? manager.stop(id: id) }

        // First verification, at once. A failed read is not proof of success: fall back to what
        // was there. Retries (with backoff) run after the feedback, inside the background task.
        let left = DismissalVerify.remaining(of: targets, in: readSystem() ?? system)
        if let target, !alreadyFinished { recordAttendance(target, outcome: outcome.0, method: outcome.1, at: now) }
        refreshSystem(reason: "end")
        if left.isEmpty {
            log.log("End verified: \(targets.count) alarms removed, none left from this sequence")
        } else {
            log.log("End: \(left.count) alarms still present after the first pass; retrying in the background")
        }
        // The dismissal is persisted and enforced (tombstone: guard, sweeps, reconcile), so the
        // hold gets its result now; a failure after every retry replaces the banner below.
        if let target {
            banner = target.isTest ? "Quick test ended."
                : isOverride ? "Overridden. Recorded as an override, not kept."
                : target.deskLock ? "You're at your desk. Session started."
                : target.kind == .work ? "You're here. Session started." : "Good morning. This morning's alarm is off."
        } else {
            banner = "Ringing alarms stopped."
        }
        // Sweeps begin their own background task BEFORE the dismissal task ends: no gap.
        if let key = dismissal.tombstone?.key { startPostDismissalSweeps(key: key) }
        Task { @MainActor in
            await self.finishDismissal(targets: targets, left: left, cancelErrors: cancelErrors)
            self.endInProgress = false
            self.endDismissalTask()
            // Topping up the next mornings runs after (reconcile is serialised).
            await self.reconcile(reason: "after end")
        }
        return true
    }

    /// Retries (0.25/0.5/1/2 s backoff) and the final verification of a dismissal, run after the
    /// hold's feedback (M2). Only the dismissal's own (tombstoned) pulses are touched.
    private func finishDismissal(targets: Set<UUID>, left initial: [SystemAlarm], cancelErrors: Int, label: String = "Dismissal") async {
        var left = initial
        var attempts = 1
        for delay in DismissalVerify.retryDelays where !left.isEmpty {
            log.log("\(label): \(left.count) alarms still present, retry \(attempts) in \(delay) s")
            try? await Task.sleep(for: .milliseconds(Int(delay * 1000)))
            for a in left { try? manager.stop(id: a.id); _ = cancelLogged(a.id) }
            attempts += 1
            left = DismissalVerify.remaining(of: targets, in: readSystem() ?? left)
        }
        log.log("\(label) end: " + DismissalVerify.summary(requested: targets.count, cancelErrors: cancelErrors,
                                                          left: left.count, attempts: attempts))
        if !left.isEmpty {
            log.log("\(label): \(left.count) alarms could NOT be removed")
            banner = "Some alarms couldn't be stopped. Use Emergency disarm to stop everything."
        }
    }

    /// Keeps the app running through an end's stop/cancel pass and first verification, if it is
    /// backgrounded right after the hold. Handed over to the sweep task, then ended.
    private func beginDismissalTask() {
        guard dismissalTask == .invalid else { return }
        dismissalTask = UIApplication.shared.beginBackgroundTask(withName: "WakeLock dismissal") { [weak self] in
            MainActor.assumeIsolated { self?.endDismissalTask() }
        }
    }

    private func endDismissalTask() {
        guard dismissalTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(dismissalTask)
        dismissalTask = .invalid
    }

    /// Cancels every WakeLock alarm (two sweeps) and pauses automatic arming until resumed.
    /// `scope: .currentWakeAlarm` (validation branch, dev hook only) instead stops only the wake
    /// alarm in progress and keeps everything else (`emergencyStopCurrentWakeAlarm`). The default
    /// stays `.allFuture`, so every existing call site behaves exactly as before.
    func emergencyDisarm(scope: EmergencyScope = .allFuture) async {
        if scope == .currentWakeAlarm { await emergencyStopCurrentWakeAlarm(); return }
        log.log("EMERGENCY DISARM")
        // Every commitment running, ringing or starting within the hour is recorded as overridden;
        // commitments that pass while arming is paused are recorded too (recordPausedCommitments).
        let now = Date()
        let alerting = Set(systemAlarms.filter(\.isAlerting).map(\.id))
        let overriddenOccs = EmergencyDisarmRules.overridden(in: ledger, alerting: alerting, now: now, earlyWindow: Self.earlyDismissWindow)
        for occ in overriddenOccs {
            recordAttendance(occ, outcome: .override, method: nil, at: now)
        }
        // fix/dismissal-lifecycle: tombstone what was ringing/running/due, persisted before the sweeps.
        // Only sessions already running or ringing: one due later in the hour must still re-arm on
        // Resume exactly as before (tombstones never change re-arm rules, only stop/cancel IDs).
        let started = overriddenOccs.filter { $0.start <= now || $0.alarms.keys.contains(where: alerting.contains) }
        ledger = DismissalPlan.tombstoning(started, in: ledger, now: now, reason: "emergency")
        saveLedger()
        // m3: their departed (unlisted, maybe hidden) pulses, bounded as I'M UP: recent ones are
        // cancelled, due ones stopped too. The rest are tombstoned only.
        let departed = DismissalPlan.departedCalls(started, listed: Set(systemAlarms.map(\.id)), now: now,
                                                   recentlyStopped: recentlyStopped)
        defaults.set(now, forKey: Key.pausedSince)
        paused = true
        defaults.set(true, forKey: Key.paused)
        var cleared = Set<UUID>()
        for _ in 0..<2 {
            // If AlarmKit can't be read, still cancel everything WakeLock knows about (ledger +
            // last known list) rather than nothing.
            let read = readSystem()
            for id in EmergencyDisarmRules.toStop(read: read, lastKnown: systemAlarms) { try? manager.stop(id: id) }
            let ids = EmergencyDisarmRules.toCancel(read: read, lastKnown: systemAlarms, ledgerIDs: ledger.allIDs)
            for id in ids {
                cancelQuietly(id)
                cleared.insert(id)
            }
            for id in departed.cancel { cancelQuietly(id) }
            for id in departed.stop { try? manager.stop(id: id) }
        }
        if !departed.cancel.isEmpty {
            log.log("Emergency disarm: \(departed.cancel.count) departed pulse(s) of stopped sessions cancelled "
                    + "(\(departed.stop.count) due: stopped too)")
        }
        ledger = EmergencyDisarmRules.ledgerAfterDisarm(ledger)   // keeps tombstones
        saveLedger()
        refreshSystem(reason: "emergency")
        for occ in started { startPostDismissalSweeps(key: occ.key) }
        let left = systemAlarms.count
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        log.log("Emergency disarm finished: cleared \(cleared.count), remaining \(left)")
        banner = left == 0 ? "All WakeLock alarms removed. Arming is paused."
            : "\(left) alarms remain. Try again. If that fails, turn off Alarms for WakeLock in iOS Settings or delete the app."
    }

    // MARK: - Validation branch: Emergency "current wake alarm only" (DECISIONS #3, final)

    /// Stops the wake alarm ringing or running now (with any wake sequence overlapping it:
    /// merged mornings end together), records it as overridden and ended, verifies removal
    /// (retrying once), and leaves everything else alone: future alarms, a wake alarm that hasn't
    /// started yet, and other commitments (Desk Lock / Work Lock keep ringing and end through
    /// their own exits; bedtime blocking is not touched). Arming is NOT paused; a reconcile then
    /// tops up the horizon. Rules: Shared/Core/EngineValidation.swift (EmergencyScopeRules).
    func emergencyStopCurrentWakeAlarm() async {
        log.log("EMERGENCY STOP (current wake alarm only)")
        let now = Date()
        _ = ensureStateLoaded()
        let read = readSystem()
        let system = read ?? systemAlarms
        let span = TimeInterval(settings.durationMinutes * 60)
        let guessStart = min(system.filter(\.isAlerting).compactMap(\.fireDate).min() ?? now, now)
        // Untracked ringing alarms: only WAKE schedules' windows may be recorded as ended.
        let untrackedScope = Array(Set(planned.filter { $0.profile.kind == .wake && $0.start <= now.addingTimeInterval(span)
                                                        && $0.end >= guessStart }.flatMap(\.scheduleIDs)))
        let plan = EmergencyScopeRules.plan(scope: .currentWakeAlarm, ledger: ledger, read: read, lastKnown: systemAlarms, now: now,
                                            earlyWindow: Self.earlyDismissWindow, span: span, untrackedScope: untrackedScope)
        if !plan.otherCommitmentsKept.isEmpty {
            log.log("Emergency stop: left \(plan.otherCommitmentsKept.count) other commitment(s) running (Desk/Work Lock): "
                    + plan.otherCommitmentsKept.sorted().joined(separator: ", "))
        }
        if !plan.upcomingWakeKept.isEmpty {
            log.log("Emergency stop: \(plan.upcomingWakeKept.count) wake alarm(s) due within the hour have not started and stay armed")
        }
        if plan.isNoOp {
            log.log("Emergency stop: no wake alarm ringing or running; nothing changed")
            logScheduleListing(reason: "emergency stop (no-op)")
            banner = plan.otherCommitmentsKept.isEmpty
                ? "No wake alarm is ringing. Your upcoming alarms stay armed."
                : "No wake alarm is ringing. Desk Lock ends at your Mac or with its Emergency override."
            return
        }
        for occ in plan.overridden { recordAttendance(occ, outcome: .override, method: nil, at: now) }
        // fix/dismissal-lifecycle: persist the ended state + tombstones BEFORE stop/cancel.
        let endedOccs = plan.endedKeys.compactMap { ledger.occurrences[$0] }
        var after = plan.ledgerAfter
        after.tombstones = DismissalPlan.tombstoning(endedOccs, in: ledger, now: now, reason: "emergency-wake").tombstones
        ledger = after
        saveLedger()
        // m3: same bounded logic as I'M UP: departed pulses due recently are cancelled and (if
        // due) stopped, and they are part of the verification.
        let departed = DismissalPlan.departedCalls(endedOccs, listed: Set(system.map(\.id)), now: now,
                                                   recentlyStopped: recentlyStopped)
        for id in plan.stop { try? manager.stop(id: id) }
        var cancelErrors = 0
        for id in plan.cancel.union(departed.cancel) where !cancelLogged(id) { cancelErrors += 1 }
        for id in departed.stop.subtracting(plan.stop) { try? manager.stop(id: id) }
        // Verify at once, retry immediately once; backoff retries continue after the feedback.
        let touched = plan.cancel.union(plan.stop).union(departed.cancel)
        var left = DismissalVerify.remaining(of: touched, in: readSystem() ?? system)
        if !left.isEmpty {
            log.log("Emergency stop: \(left.count) alarms still present, retrying")
            for a in left { try? manager.stop(id: a.id); cancelQuietly(a.id) }
            left = DismissalVerify.remaining(of: touched, in: readSystem() ?? left)
        }
        if !left.isEmpty {
            Task { @MainActor in
                await self.finishDismissal(targets: touched, left: left, cancelErrors: cancelErrors, label: "Emergency stop")
            }
        }
        refreshSystem(reason: "emergency stop")
        log.log("Emergency stop finished: ended \(plan.endedKeys.count) wake sequence(s), cancelled \(plan.cancel.count), "
                + "stopped \(plan.stop.count), still present \(left.count), kept \(plan.preservedKeys.count) sequence(s), "
                + "other commitments untouched \(plan.otherCommitmentsKept.count)")
        banner = left.isEmpty ? "This wake alarm is off. Your other alarms stay armed."
            : "\(left.count) alarms remain. Use Emergency disarm to remove everything."
        for occ in endedOccs where !occ.isTest { startPostDismissalSweeps(key: occ.key) }
        await reconcile(reason: "after emergency stop")
        logScheduleListing(reason: "after emergency stop")
    }

    /// Diagnostics: one log line per sequence AlarmKit holds (present/tracked, alerting, audible),
    /// plus untracked and totals. Device-test evidence for "tomorrow is still armed".
    func logScheduleListing(reason: String) {
        let system = readSystem() ?? systemAlarms
        let sum = ScheduleListing.summarize(ledger: ledger, system: system, intervalSeconds: settings.effectiveIntervalSeconds)
        log.log("Schedule listing (\(reason)): \(sum.totalInSystem) alarms in iOS, \(sum.totalAudible) audible, "
                + "\(sum.untracked) untracked, paused \(paused), scope pref \(emergencyScopePreference.rawValue)")
        for r in sum.rows {
            log.log("  \(r.isTest ? "test " : "")\(Self.dayTime(r.start, calendar: calendar)) → \(Self.clock(r.end)) "
                    + "[\(r.profile.keySuffix.isEmpty ? "silent wake" : r.profile.keySuffix)] \(r.present)/\(r.tracked) in iOS, "
                    + "\(r.alerting) ringing, \(r.audible) audible")
        }
    }

    // MARK: - Validation branch: wrist delivery confirmation (DECISIONS #4)

    var wristStatus: WristDeliveryStatus {
        WristDeliveryConfirmation.status(of: wristConfirmation, now: Date(), iosVersion: UIDevice.current.systemVersion)
    }

    /// Records the person's own statement that a test alarm reached their Watch. Never called
    /// automatically: AlarmKit gives no delivery signal for the Watch.
    func confirmWristDelivery(source: WristDeliveryConfirmation.Source) {
        let c = WristDeliveryConfirmation(confirmedAt: Date(), iosVersion: UIDevice.current.systemVersion,
                                          appBuild: Bundle.main.buildNumber, source: source)
        wristConfirmation = c
        if let data = try? JSONEncoder().encode(c) { defaults.set(data, forKey: Key.wristConfirmation) }
        log.log("Wrist delivery CONFIRMED by user (\(source.rawValue)), iOS \(c.iosVersion); valid \(WristDeliveryConfirmation.validDays) days")
        // A consented fallback no longer applies: re-arm future mornings with the stored choice.
        Task { await self.reconcile(reason: "wrist confirmation") }
    }

    func clearWristConfirmation() {
        wristConfirmation = nil
        defaults.removeObject(forKey: Key.wristConfirmation)
        log.log("Wrist delivery confirmation cleared")
        Task { await self.reconcile(reason: "wrist confirmation cleared") }
    }

    /// Records the person's answer to the audible-fallback consent step (DECISIONS #4). Only ever
    /// called from that step (DEBUG hook on this branch); never defaulted. Re-arms future mornings.
    func recordAudibleFallbackConsent(granted: Bool, source: AudibleFallbackConsent.Source) {
        let c = AudibleFallbackConsent(decision: granted ? .granted : .declined, decidedAt: Date(), source: source)
        audibleFallbackConsent = c
        if let data = try? JSONEncoder().encode(c) { defaults.set(data, forKey: Key.audibleFallbackConsent) }
        log.log("Audible fallback consent \(c.decision.rawValue) (\(source.rawValue)), copy v\(c.copyVersion)")
        Task { await self.reconcile(reason: "audible fallback consent") }
    }

    func clearAudibleFallbackConsent() {
        audibleFallbackConsent = nil
        defaults.removeObject(forKey: Key.audibleFallbackConsent)
        log.log("Audible fallback consent cleared (never asked)")
        Task { await self.reconcile(reason: "audible fallback consent cleared") }
    }

    /// The schedules as armed: the stored ones, with the consented five-minute fallback applied
    /// to silent wake-ups while wrist delivery is unconfirmed (AudibleFallbackRules). Without a
    /// grant this is exactly `schedules`.
    var armedSchedules: [WakeSchedule] {
        let status = wristStatus
        return schedules.map {
            AudibleFallbackRules.armedSchedule($0, status: status, consent: audibleFallbackConsent, settings: settings)
        }
    }

    /// Per enabled commitment: what is armed and the advisory safeguard (never changes a stored choice).
    func audibleSafeguards() -> [(schedule: WakeSchedule, decision: AudibleFallbackDecision)] {
        let status = wristStatus
        return enabledSchedules.map { s in
            (s, AudibleFallbackRules.decide(kind: s.kind, stored: AudibleFallbackPolicy(s), status: status,
                                            consent: audibleFallbackConsent, settings: settings,
                                            audibleBundled: AudibleSound.isBundled))
        }
    }

    /// Diagnostics: logs the wrist status, the consent and each commitment's armed policy and safeguard.
    func logAudibleSafeguards() {
        log.log("Wrist delivery: \(wristStatus); audible fallback consent: \(AudibleFallbackConsent.state(of: audibleFallbackConsent).rawValue)")
        for (s, d) in audibleSafeguards() {
            let g = d.safeguard
            log.log("  \(describe(s)): stored \(d.stored), armed \(d.armed)\(d.fallbackApplied ? " (fallback by consent)" : "") → "
                    + "\(g.level) \(g.reasons.map(\.rawValue)) "
                    + "first audible at \(d.armed.firstAudibleOffset(settings: settings).map { "\(Int($0)) s" } ?? "never")")
        }
    }

    func resumeArming() async {
        recordPausedCommitments(until: Date())
        defaults.removeObject(forKey: Key.pausedSince)
        paused = false
        defaults.set(false, forKey: Key.paused)
        log.log("Arming resumed")
        await reconcile(reason: "resume")
    }

    /// Manual verification from Settings: re-learn the limit and re-check everything.
    func verifyNow() async {
        learnedCapacity = nil
        defaults.removeObject(forKey: Key.capacity)
        await reconcile(reason: "verify now")
        banner = verifySummary(now: Date())
    }

    /// Plain-language result of Verify now / Re-arm (the technical summary stays in the log).
    private func verifySummary(now: Date) -> String {
        guard authorization == .authorized else { return "Alarms are off for WakeLock. Turn them on in Settings › Apps › WakeLock." }
        if paused { return "Arming is paused. Resume arming in Settings." }
        guard let next = nextOccurrence(now: now) else { return "Checked. No alarm coming up." }
        let when = Self.dayTime(next.start, calendar: calendar)
        let h = health(next, now: now)
        if h.isComplete { return "Checked. \(when) is locked in." }
        if h.isMissing { return "Checked. \(when) isn't armed. See Readiness." }
        return "Checked. \(when) is only partly armed. See Readiness."
    }

    /// Quick test: 12 alarms 5 s apart starting in 15 s. End it with I'M UP.
    /// `audibleAfter`: escalation test, audible from this many seconds in (explicit opt-in in
    /// Settings). `startIn`: seconds until the first alarm.
    func runQuickTest(desk: Bool = false, audibleAfter: Int? = nil, startIn: TimeInterval = 15) async {
        if authorization == .notDetermined {
            authorization = (try? await manager.requestAuthorization()) ?? manager.authorizationState
        }
        guard authorization == .authorized else { banner = "Allow Alarms first."; return }
        guard soundAvailable else { banner = "Silent sound missing; not arming."; return }
        // Serialise with reconcile so a concurrent pass can't mistake test alarms for orphans.
        while reconciling { try? await Task.sleep(for: .milliseconds(200)) }
        reconciling = true
        let start = Date().addingTimeInterval(startIn)
        let length: TimeInterval = (desk || audibleAfter != nil) ? 175 : 55
        let profile = SequenceProfile(kind: desk ? .work : .wake, deskLock: desk, mode: audibleAfter == nil ? .silent : .escalate)
        let occ = Occurrence(start: start, end: start.addingTimeInterval(length), intervalSeconds: 5, scheduleIDs: [], profile: profile)
        let firstAudible = audibleAfter.map { $0 / 5 + 1 }
        var armed = ArmedOccurrence(key: "test-" + occ.key, start: occ.start, end: occ.end, isTest: true,
                                    deskLock: desk, label: desk ? "Desk Lock test" : "",
                                    profile: profile)
        var ended = false
        let wasPaused = paused   // a Quick test still works while arming is paused
        for (i, date) in occ.fireDates.enumerated() {
            let id = UUID()
            do {
                _ = try await manager.schedule(id: id, configuration: configuration(id: id, index: i + 1, count: occ.count, fire: date,
                                                                                   profile: armed.profile,
                                                                                   audible: firstAudible.map { i + 1 >= $0 } ?? false))
                // I'M UP (which removes the test from the ledger) or Emergency disarm may have
                // run while we were awaiting: never resurrect a test that was just ended.
                if (paused && !wasPaused) || (!armed.alarms.isEmpty && ledger.occurrences[armed.key] == nil) {
                    cancelQuietly(id)
                    armed.alarms.keys.forEach(cancelQuietly)
                    ledger.occurrences[armed.key] = nil
                    saveLedger()
                    ended = true
                    log.log("Quick test arming aborted: ended or disarmed meanwhile")
                    break
                }
                armed.alarms[id] = date
                ledger.occurrences[armed.key] = armed
                saveLedger()
            } catch { log.log("Quick test schedule failed: \(error)"); break }
        }
        if !ended {
            ledger.occurrences[armed.key] = armed
            saveLedger()
        }
        refreshSystem(reason: "quick test")
        if ended {
            banner = "Quick test ended."
        } else if desk {
            log.log("Desk Quick test armed: \(armed.alarms.count)/\(occ.count), first at \(Self.clock(start))")
            banner = "Desk Lock test armed: \(armed.alarms.count) pulses from \(Self.clock(start)). Scan your Mac's code to end."
        } else {
            log.log("Quick test armed: \(armed.alarms.count)/\(occ.count), first at \(Self.clock(start))")
            banner = audibleAfter == nil
                ? "Quick test armed: \(armed.alarms.count) silent pulses start in about \(Int(startIn)) s. Hold I'M UP to end them."
                : "Escalation test armed: silent first, audible after \(audibleAfter ?? 0) s. Hold I'M UP to end it."
        }
        reconciling = false
        if reconcileAgain {
            reconcileAgain = false
            await reconcile(reason: "deferred during quick test")
        }
    }

    #if DEBUG
    /// Saves (or removes, with nil) a test record in the ledger. For the DEBUG-only AlarmKit
    /// limit probe (Dev/AlarmEngine+LimitProbe.swift); the ledger stays private(set).
    func storeTestRecord(_ armed: ArmedOccurrence?, key: String) {
        ledger.occurrences[key] = armed
        saveLedger()
    }
    #endif

    /// While Emergency disarm has paused arming, every commitment that would have started is
    /// recorded as overridden, so disarming can't quietly keep a streak alive.
    private func recordPausedCommitments(until now: Date) {
        guard paused else { return }
        let since = (defaults.object(forKey: Key.pausedSince) as? Date) ?? now
        guard now > since else { return }
        let days = Int(now.timeIntervalSince(since) / 86_400) + 2
        // A planned skip / rest day is not an override (it is recorded as neutral instead).
        let missed = PlanSkipFilter.apply(Planner.occurrences(for: armedSchedules, settings: settings, now: since,
                                                              calendar: calendar, days: days),
                                          log: planExceptions, schedules: schedules, calendar: calendar)
            .filter { $0.start > since && $0.start <= now }
        let known = Set(attendance.map(\.sessionKey))
        for occ in missed where !known.contains(occ.key) && !ledger.isDismissed(occ) {
            let armed = ArmedOccurrence(key: occ.key, start: occ.start, end: occ.end, deskLock: occ.deskLock,
                                        label: sessionLabel(occ), scheduleIDs: occ.scheduleIDs, profile: occ.profile)
            recordAttendance(armed, outcome: .override, method: nil, at: occ.start)
        }
        defaults.set(now, forKey: Key.pausedSince)
    }

    // MARK: - One-day skips and rest days (D2, ARCHITECTURE §3.2; `UIFlags.oneDaySkips`, OFF)

    /// The skip / rest-day log the engine plans with. Always empty while the flag is OFF, so
    /// every path is exactly v1.2. An install upgrading from v1.2 has no log (empty).
    var planExceptions: PlanExceptionLog {
        UIFlags.oneDaySkips ? PlanExceptionStore.load() : PlanExceptionLog()
    }

    /// Adds or removes a one-day skip or a rest day, then re-arms. Returns why it was refused
    /// (nothing saved), or nil when saved. Refused while the flag is OFF, and for a sequence that
    /// is ringing, running or starts within the 60-s lead (`PlanSkipLock`).
    @discardableResult
    func applyPlanException(_ change: PlanSkipLock.Change) -> String? {
        guard UIFlags.oneDaySkips else { return "Skipping one day isn't available in this version." }
        guard ensureStateLoaded() else { return "Not saved: unlock your iPhone and try again." }
        let now = Date()
        let raw = Planner.occurrences(for: armedSchedules, settings: settings, now: now, calendar: calendar,
                                      days: max(8, settings.armAhead + 2))
        if let reason = PlanSkipLock.refusal(change, planned: raw, ledger: ledger,
                                             alerting: Set(systemAlarms.filter(\.isAlerting).map(\.id)),
                                             schedules: schedules, calendar: calendar, now: now) {
            log.log("Plan exception refused (\(change.day)): \(reason)")
            return reason
        }
        PlanExceptionStore.save(PlanSkipLock.applying(change, to: PlanExceptionStore.load(), now: now))
        log.log("Plan exception saved: \(change)")
        Task { await reconcile(reason: "plan exception") }
        return nil
    }

    /// Writes neutral "skipped" / "rest" records for skipped sequences whose start has passed
    /// (look-back 7 days). Sequences still tracked in the ledger, or already recorded, are left
    /// to their own kept / missed / overridden record.
    private func recordPlannedExceptions(now: Date) {
        let exceptions = planExceptions
        guard !exceptions.entries.isEmpty else { return }
        let since = now.addingTimeInterval(-7 * 86_400)
        let past = Planner.occurrences(for: armedSchedules, settings: settings, now: since, calendar: calendar, days: 9)
        let known = Set(attendance.map(\.sessionKey)).union(ledger.occurrences.keys)
        let records = PlanSkipFilter.plannedRecords(occurrences: past, log: exceptions, schedules: schedules, calendar: calendar,
                                                    now: now, knownKeys: known, label: { sessionLabel($0) })
        guard !records.isEmpty else { return }
        attendance = (attendance + records).sorted { $0.scheduledStart > $1.scheduledStart }
        AttendanceStore.save(attendance)
        log.log("\(records.count) planned skip / rest-day record(s) saved (neutral)")
    }

    // MARK: - AlarmKit state

    func readSystem() -> [SystemAlarm]? {
        do {
            let alarms: [SystemAlarm] = try manager.alarms.map { a in
                var fire: Date?
                if case .fixed(let d)? = a.schedule { fire = d }
                return SystemAlarm(id: a.id, fireDate: fire, isAlerting: a.state == .alerting)
            }
            if systemReadFailed { systemReadFailed = false }
            return alarms
        } catch {
            log.log("Reading AlarmKit alarms failed: \(error)")
            systemReadFailed = true
            return nil
        }
    }

    func refreshSystem(reason: String) {
        if let s = readSystem() { systemAlarms = s; logTransitions(s, reason: reason); guardDismissed(s, reason: reason) }
    }

    private func ingest(_ alarms: [Alarm], reason: String) {
        let s = alarms.map { a -> SystemAlarm in
            var fire: Date?
            if case .fixed(let d)? = a.schedule { fire = d }
            return SystemAlarm(id: a.id, fireDate: fire, isAlerting: a.state == .alerting)
        }
        systemAlarms = s
        logTransitions(s, reason: reason)
        guardDismissed(s, reason: reason)
    }

    /// Logs alarms that start ringing and alarms that disappear, so the Diagnostics log shows
    /// whether stopping one alarm affected any other.
    private func logTransitions(_ alarms: [SystemAlarm], reason: String) {
        let now = Date()
        var next: [UUID: Bool] = [:]
        for a in alarms { next[a.id] = a.isAlerting }
        for a in alarms where a.isAlerting && lastStates[a.id] != true {
            // Delivery delay: observed time minus scheduled fire date (an upper bound: it is when
            // WakeLock observed the change, not when iOS presented it).
            let fire = a.fireDate ?? ledgerDate(a.id) ?? ledger.tombstone(for: a.id)?.ids[a.id]
            log.log("[\(reason)] RINGING \(label(a.id))" + AlertTiming.describe(fireDate: fire, observedAt: now, clock: Self.clock))
        }
        // Tracked alarms that vanish before firing are logged individually up to a few, then as
        // one summary line: a mass removal (720 alarms) would otherwise cost 720 file writes.
        var removedEarly = 0
        for (id, wasAlerting) in lastStates where next[id] == nil {
            if wasAlerting {
                noteStopped(id)
                log.log("[\(reason)] stopped \(label(id))")
            } else if let fire = ledgerDate(id), fire > now.addingTimeInterval(5) {
                removedEarly += 1
                if removedEarly <= 5 { log.log("[\(reason)] removed before firing \(label(id))") }
            }
        }
        if removedEarly > 5 {
            log.log("[\(reason)] … \(removedEarly) tracked alarms in total removed before firing")
        }
        lastStates = next
    }

    /// A pulse seen ringing and then gone (stopped normally): no stop/cancel call for it at a
    /// later I'M UP (M2). Bounded (a day of pulses at most is useful).
    private func noteStopped(_ id: UUID) {
        if recentlyStopped.count > 5000 { recentlyStopped.removeAll() }
        recentlyStopped.insert(id)
    }

    private func ledgerDate(_ id: UUID) -> Date? {
        for occ in ledger.occurrences.values { if let d = occ.alarms[id] { return d } }
        return nil
    }

    private func label(_ id: UUID) -> String {
        if let key = ledger.occurrenceKey(for: id), let occ = ledger.occurrences[key], let d = occ.alarms[id] {
            let sorted = occ.alarms.values.sorted()
            let n = (sorted.firstIndex(of: d) ?? 0) + 1
            return "#\(n) \(Self.clock(d))\(occ.isTest ? " (test)" : "")"
        }
        if let t = ledger.tombstone(for: id), let d = t.ids[id] {
            return "#\(t.pulseNumber(of: id) ?? 0) \(Self.clock(d)) (DISMISSED session \(Self.clock(t.start)))"
        }
        return "untracked \(id.uuidString.prefix(8))"
    }

    func cancelQuietly(_ id: UUID) {
        do { try manager.cancel(id: id) } catch {
            // Expected for alarms that already fired or were stopped.
        }
    }

    /// Like `cancelQuietly`, but reports whether AlarmKit accepted the cancel (dismissal counts).
    @discardableResult
    func cancelLogged(_ id: UUID) -> Bool {
        do { try manager.cancel(id: id); return true } catch { return false }
    }

    // MARK: - Post-dismissal guard (fix/dismissal-lifecycle, Shared/Core/DismissalLifecycle.swift)

    /// Any pulse of a dismissed (tombstoned) session seen in AlarmKit is stopped (if alerting)
    /// and cancelled at once, and logged. Only tombstoned IDs are ever touched.
    func guardDismissed(_ system: [SystemAlarm], reason: String) {
        guard DismissalLifecycleFlags.postDismissalGuard, !ledger.tombstones.isEmpty else { return }
        let now = Date()
        for h in PostDismissalGuard.hits(ledger: ledger, system: system, now: now) {
            if h.isAlerting { try? manager.stop(id: h.id) }
            let ok = cancelLogged(h.id)
            let when = h.fireDate.map { Self.clock($0) } ?? "?"
            // m6: one line per pulse and state; the stop/cancel above still run on every read.
            guard guardLog.first("\(h.id)-\(h.isAlerting ? "a" : "p")-\(ok)") else { continue }
            if h.isAlerting {
                log.log("[\(reason)] POST-DISMISSAL ALERT: pulse #\(h.pulse ?? 0) due \(when) of \(h.sessionKey) rang "
                        + "\(Int(h.secondsSinceDismissal)) s after dismissal (+\(Int((h.lateness ?? 0).rounded())) s late); "
                        + "stopped, cancel \(ok ? "ok" : "error")")
            } else {
                log.log("[\(reason)] Post-dismissal leftover: pulse #\(h.pulse ?? 0) due \(when) of \(h.sessionKey) still in iOS "
                        + "\(Int(h.secondsSinceDismissal)) s after dismissal; cancel \(ok ? "ok" : "error")")
            }
        }
        let untracked = PostDismissalGuard.untrackedInWindow(ledger: ledger, system: system, now: now)
        if !untracked.isEmpty {
            if DismissalLifecycleFlags.guardUntrackedInWindow {
                for id in untracked { try? manager.stop(id: id); cancelQuietly(id) }
            }
            let fresh = untracked.filter { guardLog.first("u-\($0)") }
            if !fresh.isEmpty {
                log.log("[\(reason)] \(fresh.count) untracked alarm(s) alerting inside a dismissed window "
                        + (DismissalLifecycleFlags.guardUntrackedInWindow ? "(stopped)" : "(left alone: flag off)"))
            }
        }
    }

    /// Re-reads AlarmKit at `DismissalVerify.sweepOffsets` after a dismissal (while the process
    /// lives) and re-cancels that session's tombstoned IDs; the guard runs on every read. A
    /// UIKit background task keeps the first ~30 s alive if the app is backgrounded. Starting
    /// again for the same key (e.g. from the Stop intent) supersedes the earlier loop (m4).
    func startPostDismissalSweeps(key: String) {
        guard DismissalLifecycleFlags.postDismissalGuard else { return }
        let token = sweepTokens.begin(key)
        let task = UIApplication.shared.beginBackgroundTask(withName: "WakeLock dismissal sweep") { [weak self] in
            MainActor.assumeIsolated { self?.endSweepTask(key, token: token) }
        }
        // The new task is begun before the earlier loop's is ended: no gap.
        if let old = sweepTasks.updateValue(task, forKey: key), old != .invalid { UIApplication.shared.endBackgroundTask(old) }
        let began = Date()
        Task { @MainActor [weak self] in
            var elapsed: TimeInterval = 0
            for offset in DismissalVerify.sweepOffsets {
                try? await Task.sleep(for: .milliseconds(Int((offset - elapsed) * 1000)))
                elapsed = offset
                guard let self, self.sweepTokens.isCurrent(key, token), let t = self.ledger.tombstones[key],
                      PostDismissalGuard.sweepActive(t, now: Date(), since: began) else { break }
                if offset > 30 { self.endSweepTask(key, token: token) }     // best effort after the first ~30 s
                guard let s = self.readSystem() else { continue }
                self.systemAlarms = s
                self.logTransitions(s, reason: "sweep +\(Int(offset)) s")
                self.guardDismissed(s, reason: "sweep +\(Int(offset)) s")
            }
            self?.endSweepTask(key, token: token)
            self?.sweepTokens.finish(key, token)
        }
    }

    /// Ends the sweep background task of `key`, only if `token`'s loop still owns it.
    private func endSweepTask(_ key: String, token: Int) {
        guard sweepTokens.isCurrent(key, token), let id = sweepTasks.removeValue(forKey: key), id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
    }

    /// The system Stop control ran StopWakeAlarmIntent for `alarmID` in the app process. Logs it,
    /// and if the pulse belongs to a dismissed session, logs a post-dismissal alert and restarts
    /// that session's sweeps with a fresh background task (M1): hidden siblings surfacing next
    /// are caught even after the first sweeps' task ended and the app was suspended.
    /// A Stop on a pulse of a session still running ends ONLY that pulse (unchanged behaviour).
    func handleStopIntent(alarmID: String) {
        guard let id = UUID(uuidString: alarmID) else { return }
        _ = ensureStateLoaded()
        if let t = ledger.tombstone(for: id) {
            let due = t.ids[id].map { Self.clock($0) } ?? "?"
            log.log("POST-DISMISSAL ALERT stopped by hand: pulse #\(t.pulseNumber(of: id) ?? 0) due \(due) of \(t.key), "
                    + "\(Int(Date().timeIntervalSince(t.dismissedAt))) s after dismissal; re-sweeping")
            refreshSystem(reason: "stop intent (dismissed session)")
            startPostDismissalSweeps(key: t.key)
        } else {
            noteStopped(id)
        }
    }

    private func endArmingTask() {
        guard armingTask != .invalid else { return }
        UIApplication.shared.endBackgroundTask(armingTask)
        armingTask = .invalid
    }

    /// A learned iOS limit expires after a day even in a long-lived process, so one bad reading
    /// can't shrink the horizon for ever (init only checks it at launch).
    private func expireLearnedCapacity(now: Date) {
        guard learnedCapacity != nil else { return }
        let when = defaults.object(forKey: Key.capacityDate) as? Date
        if when.map({ now.timeIntervalSince($0) >= 86_400 }) ?? true {
            learnedCapacity = nil
            defaults.removeObject(forKey: Key.capacity)
            log.log("Learned iOS alarm limit expired; re-probing")
        }
    }

    // MARK: - Reminders and background refresh

    private func requestNotificationsIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let s = await center.notificationSettings()
        if s.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert])
        }
        await refreshNotificationStatus()
    }

    func refreshNotificationStatus() async {
        notificationStatus = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
    }

    /// One silent reminder, the evening before the first wanted morning that is not fully armed.
    /// Rescheduled on every reconcile, so normally it moves forward each time I'M UP tops up.
    private func updateReminder(now: Date) async {
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        guard !paused, !enabledSchedules.isEmpty else { return }
        let status = await center.notificationSettings().authorizationStatus
        notificationStatus = status
        guard status == .authorized || status == .provisional else { return }
        guard let target = planned.first(where: {
            $0.start > now && !ledger.isDismissed($0) && !health($0, now: now).isComplete
        }) else { return }
        let fireAt = max(target.start.addingTimeInterval(-10 * 3600), now.addingTimeInterval(60))
        let content = UNMutableNotificationContent()
        content.title = "WakeLock isn't armed for \(Self.dayTime(target.start, calendar: calendar))"
        content.body = authorization == .authorized
            ? "Open WakeLock so it can arm your next wake-ups."
            : "Alarms permission is off. Turn it on in Settings › Apps › WakeLock."
        content.sound = nil
        content.interruptionLevel = .active
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: fireAt.timeIntervalSince(now), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: Self.reminderID, content: content, trigger: trigger))
    }

    private func submitBackgroundRefresh() {
        let req = BGAppRefreshTaskRequest(identifier: Self.refreshTaskID)
        req.earliestBeginDate = Date().addingTimeInterval(3 * 3600)
        do { try BGTaskScheduler.shared.submit(req) } catch {
            // Fails in the simulator and when Background App Refresh is off; foreground and
            // I'M UP still keep the horizon topped up.
        }
    }

    // MARK: - Persistence

    private func saveSchedules() {
        if let data = try? JSONEncoder().encode(schedules) { defaults.set(data, forKey: Key.schedules) }
    }

    func saveLedger() {
        if let data = try? JSONEncoder().encode(ledger) {
            try? data.write(to: ledgerURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }

    private func disableFinishedOneOffs(now: Date) {
        var changed = false
        for i in schedules.indices where schedules[i].isOneOff && schedules[i].isEnabled {
            guard let day = schedules[i].oneOffDay else { continue }
            let still = Planner.occurrences(for: [schedules[i]], settings: settings, now: now, calendar: calendar, days: 400)
            if still.isEmpty && day <= DayStamp(now, calendar: calendar) {
                schedules[i].isEnabled = false
                changed = true
                log.log("One-off finished, switched off: \(describe(schedules[i]))")
            }
        }
        if changed { saveSchedules() }
    }

    // MARK: - Formatting

    private func describe(_ s: WakeSchedule) -> String {
        String(format: "%02d:%02d %@%@", s.hour, s.minute, s.repeatDescription, s.label.isEmpty ? "" : " “\(s.label)”")
    }

    static func name(_ s: AlarmManager.AuthorizationState) -> String {
        switch s {
        case .authorized: return "allowed"
        case .denied: return "denied"
        case .notDetermined: return "not asked yet"
        @unknown default: return "unknown"
        }
    }

    static func clock(_ d: Date) -> String { d.formatted(.dateTime.hour().minute().second()) }

    static func dayTime(_ d: Date, calendar: Calendar) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(d) { return "Today \(time)" }
        if calendar.isDateInTomorrow(d) { return "Tomorrow \(time)" }
        return "\(d.formatted(.dateTime.weekday(.abbreviated))) \(time)"
    }
}

extension Bundle {
    var shortVersion: String { infoDictionary?["CFBundleShortVersionString"] as? String ?? "?" }
    var buildNumber: String { infoDictionary?["CFBundleVersion"] as? String ?? "?" }
}
