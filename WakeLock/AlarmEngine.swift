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
    @Published private(set) var progress: ArmProgress?
    /// True while alarms are being cancelled or armed; Home shows an "Updating alarms" pill.
    @Published private(set) var updating = false
    @Published private(set) var lastReconcile: Date?
    @Published private(set) var lastReconcileSummary = ""
    @Published var banner: String?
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
    var deskProbe: Task<DeskLinkState, Never>?      // single in-flight Mac check, shared by callers
    var lastDeskSync: [DeskSession]? = nil         // sessions last sent to the Mac
    var codeFailures: [Date] = []
    @Published var pendingPairing: DeskPairing?

    private enum Key {
        static let schedules = "schedules.v1"
        static let settings = "settings.v1"
        static let sound = "sound.v1"
        static let paused = "paused.v1"
        static let capacity = "capacity.v1"
        static let capacityDate = "capacityDate.v1"
        static let pausedSince = "pausedSince.v1"
    }

    init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        ledgerURL = dir.appendingPathComponent("ledger.json")

        let d = UserDefaults.standard
        schedules = d.data(forKey: Key.schedules).flatMap { try? JSONDecoder().decode([WakeSchedule].self, from: $0) } ?? []
        settings = d.data(forKey: Key.settings).flatMap { try? JSONDecoder().decode(SequenceSettings.self, from: $0) } ?? SequenceSettings()
        sound = d.string(forKey: Key.sound).flatMap(SoundOption.init(rawValue:)) ?? .default
        paused = d.bool(forKey: Key.paused)
        // A learned iOS limit is re-probed after a day, so one bad reading can't shrink the
        // horizon for ever.
        if let when = d.object(forKey: Key.capacityDate) as? Date, Date().timeIntervalSince(when) < 86_400 {
            learnedCapacity = d.object(forKey: Key.capacity) as? Int
        } else {
            learnedCapacity = nil
        }
        ledger = (try? Data(contentsOf: ledgerURL)).flatMap { try? JSONDecoder().decode(Ledger.self, from: $0) } ?? Ledger()
        authorization = AlarmManager.shared.authorizationState
    }

    // MARK: - Lifecycle

    func start() {
        guard !started else { return }
        started = true
        let bundle = Bundle.main
        log.log("Launch: WakeLock \(bundle.shortVersion) (\(bundle.buildNumber)), iOS \(UIDevice.current.systemVersion), "
                + "\(schedules.count) schedules, ledger \(ledger.allIDs.count) alarms, low power \(ProcessInfo.processInfo.isLowPowerModeEnabled)")
        // v1.2.1: vibration spacing, length, arm-ahead and the silent sound are no longer editable
        // (SETTINGS_AUDIT.md step 2). Bring any older custom values back to the fixed ones.
        if settings != SequenceSettings() { updateSettings(SequenceSettings()) }
        if sound != .default { setSound(.default) }
        refreshSystem(reason: "launch")

        Task { [weak self] in
            guard let stream = self?.manager.alarmUpdates else { return }
            for await alarms in stream { self?.ingest(alarms, reason: "alarmUpdates") }
        }
        Task { [weak self] in
            guard let stream = self?.manager.authorizationUpdates else { return }
            for await state in stream {
                guard let self else { return }
                if state != self.authorization { self.log.log("Alarms permission → \(Self.name(state))") }
                self.authorization = state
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
        reloadDeskState()
        Task {
            await refreshNotificationStatus()
            await reconcile(reason: "foreground")
            await refreshSleep()          // also when Alarms permission is off
        }
    }

    func backgroundRefresh() async {
        log.log("Background refresh ran")
        await reconcile(reason: "background refresh")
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

    func upsert(_ schedule: WakeSchedule) {
        var s = schedule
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
            await requestNotificationsIfNeeded()
            await reconcile(reason: "schedule saved")
        }
    }

    func delete(_ id: UUID) {
        guard let s = schedules.first(where: { $0.id == id }) else { return }
        schedules.removeAll { $0.id == id }
        saveSchedules()
        log.log("Schedule deleted: \(describe(s))")
        Task { await reconcile(reason: "schedule deleted") }
    }

    func setEnabled(_ id: UUID, _ on: Bool) {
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
        guard new != settings else { return }
        settings = new
        learnedCapacity = nil           // re-learn the system limit for the new shape
        defaults.removeObject(forKey: Key.capacity)
        if let data = try? JSONEncoder().encode(new) { defaults.set(data, forKey: Key.settings) }
        log.log("Settings: every \(new.intervalSeconds) s for \(new.durationMinutes) min (\(new.alarmCount) alarms), arm ahead \(new.armAhead)")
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

    func health(_ occ: Occurrence, now: Date = Date()) -> OccurrenceHealth {
        Reconciler.health(of: occ, ledger: ledger, system: systemAlarms, now: now)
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
        let present = Set(systemAlarms.map(\.id))
        let alerting = Set(systemAlarms.filter(\.isAlerting).map(\.id))
        let live = ledger.occurrences.values.filter { matching($0) && $0.alarms.keys.contains(where: present.contains) }
        if let ringing = live.filter({ $0.alarms.keys.contains(where: alerting.contains) }).min(by: { $0.start < $1.start }) {
            return ringing
        }
        if let running = live.filter({ $0.start <= now && now <= $0.end.addingTimeInterval(30) }).min(by: { $0.start < $1.start }) {
            return running
        }
        return live.filter { now < $0.start && now >= $0.start.addingTimeInterval(-Self.earlyDismissWindow) }
            .min { $0.start < $1.start }
    }

    /// I'M UP is available whenever anything is ringing, or a sequence is running or imminent.
    func canEnd(now: Date) -> Bool { isRinging || activeOccurrence(now: now) != nil }

    var isRinging: Bool { systemAlarms.contains { $0.isAlerting } }
    var soundAvailable: Bool { sound.isBundled }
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
                           detail: "Nothing can ring. Settings → WakeLock → turn Alarms on."))
        }
        if !soundAvailable {
            w.append(.init(id: "sound", severity: .critical, title: "Silent sound missing",
                           detail: "WakeLock won't arm, to avoid a loud fallback. Reinstall the app."))
        }
        if hasSchedules, !paused, authorization == .authorized, progress == nil, let next = nextOccurrence(now: now) {
            let h = health(next, now: now)
            let when = Self.dayTime(next.start, calendar: calendar)
            if h.isMissing {
                w.append(.init(id: "missing", severity: .critical, title: "\(when) is not armed",
                               detail: "Tap Verify Alarms Now in Settings. If it stays red, see Diagnostics."))
            } else if !h.isComplete {
                w.append(.init(id: "partial", severity: .critical, title: "\(when) is only partly armed",
                               detail: "\(h.present) of \(h.expected) alarms are scheduled. Shorten the duration or lengthen the interval in Settings."))
            }
        }
        if let cap = learnedCapacity, hasSchedules {
            w.append(.init(id: "cap", severity: .caution, title: "iOS limit: \(cap) alarms",
                           detail: "WakeLock is arming fewer mornings ahead. Open it each morning (I'M UP does this) to keep them topped up."))
        }
        if paused && hasSchedules {
            w.append(.init(id: "paused", severity: .caution, title: "Arming is paused",
                           detail: "Emergency disarm is on. Tap Resume Arming to turn alarms back on."))
        }
        return w
    }

    // MARK: - Reconcile

    /// Brings AlarmKit in line with the schedules. Safe to call any time; calls are serialised.
    func reconcile(reason: String) async {
        if reconciling { reconcileAgain = true; return }
        reconciling = true
        updating = true
        defer { reconciling = false; updating = false }
        repeat {
            reconcileAgain = false
            await reconcileOnce(reason: reason)
        } while reconcileAgain
    }

    private func reconcileOnce(reason: String) async {
        let now = Date()
        authorization = manager.authorizationState
        disableFinishedOneOffs(now: now)
        ledger.pruneDismissed(now: now)
        planned = Planner.occurrences(for: schedules, settings: settings, now: now, calendar: calendar,
                                      days: max(8, settings.armAhead + 2))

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
        guard let system = readSystem() else { return }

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
        let budget = min(alarmBudget(now: now), learnedCapacity ?? .max)
        let plan = Reconciler.plan(desired: desired, ledger: ledger, system: system, now: now, budget: budget)
        horizon = plan.chosen
        beyondBudget = plan.beyondBudget

        // Cancel first, so capacity is free before scheduling. Off the main thread: cancelling
        // hundreds of alarms one by one froze the UI for seconds.
        await cancelMany(plan.cancel)
        recordMissedSessions(now: now, dropping: Array(plan.dropKeys))
        for key in plan.dropKeys { ledger.occurrences[key] = nil }
        if !plan.forget.isEmpty {
            for key in ledger.occurrences.keys {
                ledger.occurrences[key]?.alarms = ledger.occurrences[key]?.alarms.filter { !plan.forget.contains($0.key) } ?? [:]
            }
        }
        if !plan.cancel.isEmpty {
            for key in ledger.occurrences.keys {
                ledger.occurrences[key]?.alarms = ledger.occurrences[key]?.alarms.filter { !plan.cancel.contains($0.key) } ?? [:]
            }
        }
        saveLedger()

        let scheduled = await apply(plan.toSchedule, primaryKey: plan.chosen.first { $0.end > now }?.key)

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
        // Keep the paired Mac's session list current, so it shows its code when a session starts.
        let sessions = deskSessions
        if !pairings.isEmpty && sessions != lastDeskSync {
            lastDeskSync = sessions
            Task { _ = await probeMacs() }
        }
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
        let bgTask = UIApplication.shared.beginBackgroundTask(withName: "WakeLock arming") { [weak self] in
            self?.log.log("Arming: background time expired; continuing on next launch/foreground")
        }
        defer {
            progress = nil
            if bgTask != .invalid { UIApplication.shared.endBackgroundTask(bgTask) }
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
                        ledger.occurrences[occ.key] = nil
                        saveLedger()
                        log.log("Arming of \(Self.dayTime(occ.start, calendar: calendar)) aborted: ended or disarmed meanwhile")
                        break outer
                    }
                    armed.alarms[id] = date
                    scheduled += 1
                    // Redraw progress every 20 alarms, not every alarm (each redraw re-renders Home).
                    if scheduled % 20 == 0 || scheduled == total { progress?.done = scheduled }
                    if scheduled % 60 == 0 {
                        ledger.occurrences[occ.key] = armed
                        saveLedger()
                    }
                    // A newer edit arrived: stop here and re-plan now, instead of finishing an
                    // arming pass for a schedule that no longer exists. What's armed is kept.
                    if reconcileAgain {
                        ledger.occurrences[occ.key] = armed
                        saveLedger()
                        log.log("Arming interrupted by a newer change after \(scheduled) alarms; re-planning")
                        break outer
                    }
                } catch AlarmManager.AlarmError.maximumLimitReached {
                    if paused || ledger.isDismissed(occ) {
                        // Disarm/I'M UP raced this call; not a real limit.
                        for other in armed.alarms.keys { cancelQuietly(other) }
                        ledger.occurrences[occ.key] = nil
                        saveLedger()
                        break outer
                    }
                    let inSystem = readSystem()?.count ?? ledger.allIDs.count + armed.alarms.count
                    learnedCapacity = inSystem
                    defaults.set(inSystem, forKey: Key.capacity)
                    defaults.set(Date(), forKey: Key.capacityDate)
                    if occ.key == primaryKey {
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
        // iOS 26.1+ draws its own stop control and ignores `stopButton`; this initializer is the one
        // available on the 26.0 deployment target. Desk Lock alarms add an "At desk" button whose
        // intent asks the paired Mac (DeskCheckIntent). Each alarm carries its own sound, which is
        // how escalation works: the first alarms use the silent file, later ones the audible one.
        let desk = profile.deskLock
        let name = profile.kind == .work ? "Work Lock" : "WakeLock"
        let title = desk ? "\(name) \(index)/\(count) · scan your Mac to end" : "\(name) \(index)/\(count) · end it on iPhone"
        let alert = desk
            ? AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: title),
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"),
                secondaryButton: AlarmButton(text: "At desk", textColor: .white, systemImageName: "desktopcomputer"),
                secondaryButtonBehavior: .custom)
            : AlarmPresentation.Alert(
                title: LocalizedStringResource(stringLiteral: title),
                stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"))
        let attributes = AlarmAttributes<WakeMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: WakeMetadata(index: index, count: count),
            tintColor: .orange)
        return AlarmManager.AlarmConfiguration<WakeMetadata>(
            countdownDuration: nil,
            schedule: .fixed(fire),
            attributes: attributes,
            stopIntent: StopWakeAlarmIntent(alarmID: id.uuidString),
            secondaryIntent: desk ? DeskCheckIntent(alarmID: id.uuidString) : nil,
            sound: audible ? AudibleSound.alertSound : sound.alertSound)
    }

    /// Alarms needed for every sequence starting within the arm-ahead horizon (several
    /// commitments a day each need their own sequence).
    private func alarmBudget(now: Date) -> Int {
        let horizonEnd = now.addingTimeInterval(TimeInterval(max(settings.armAhead, 1)) * 86_400)
        let need = planned.filter { $0.start < horizonEnd }.reduce(0) { $0 + $1.count }
        return max(need, settings.horizonBudget)
    }

    // MARK: - Ending

    /// I'M UP: ends the ONE current (or imminent) iPhone-dismissed sequence, verifies it is gone,
    /// then tops up the next ones. Mac-dismissed (Desk Lock) sequences and every other
    /// commitment are untouched.
    @discardableResult
    func imUp() async -> Bool {
        refreshSystem(reason: "I'M UP check")
        let now = Date()
        if activeOccurrence(now: now, matching: { !$0.deskLock }) == nil, let desk = activeDesk {
            log.log("I'M UP refused: \(desk.isTest ? "desk quick test" : Self.dayTime(desk.start, calendar: calendar)) is Desk Lock")
            banner = "This session ends at your Mac. Scan the code on your Mac to end it."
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
        let now = Date()
        guard let system = readSystem() else { return false }
        let isOverride = outcome.0 == .override
        let byIPhone = outcome.1 == .iphone
        let target = activeOccurrence(now: now) { occ in
            if let k = expectKey, occ.key != k { return false }
            if isOverride { return true }
            return byIPhone ? !occ.deskLock : occ.deskLock
        }
        if !byIPhone && !isOverride && target == nil {
            log.log("Desk end refused: the active sequence is not the expected Desk Lock session")
            banner = "No Desk Lock session to end right now."
            return false
        }
        if isOverride && target == nil && expectKey != nil {
            banner = "That session has already ended."
            return false
        }
        // Every alarm WakeLock tracks for another commitment keeps ringing.
        let protected = ledger.allIDs.subtracting(target?.alarms.keys.map { $0 } ?? [])
        let span = TimeInterval(settings.durationMinutes * 60)
        // The window this press ends: the target sequence, or (if only untracked alarms are
        // ringing) the ringing alarms plus the next `duration` of untracked ones.
        let windowStart = target?.start ?? (system.filter { $0.isAlerting && !protected.contains($0.id) }.compactMap(\.fireDate).min() ?? now)
        let windowEnd = target?.end ?? now.addingTimeInterval(span)
        log.log("End (\(outcome.0.rawValue)/\(outcome.1?.rawValue ?? "-")). Ending \(target.map { $0.isTest ? "quick test" : Self.dayTime($0.start, calendar: calendar) + " " + $0.label } ?? "untracked ringing alarms"); "
                + "ringing now: \(system.filter(\.isAlerting).count)")

        let known = ledger.allIDs
        // Untracked alarms (e.g. left by a crash mid-arm) can only be ended by I'M UP or override.
        let orphanIDs = (byIPhone || isOverride) ? system.filter {
            !known.contains($0.id) && ($0.isAlerting || ($0.fireDate.map { $0 >= windowStart && $0 <= windowEnd.addingTimeInterval(60) } ?? false))
        }.map(\.id) : []
        let targets = Set(target?.alarms.keys.map { $0 } ?? []).union(orphanIDs)
        if targets.isEmpty && target == nil {
            banner = "Nothing to end right now."
            return false
        }

        for a in system where a.isAlerting && targets.contains(a.id) { try? manager.stop(id: a.id) }
        if let target {
            if target.isTest || target.scheduleIDs.isEmpty {
                // Tests and (legacy) sequences without schedule IDs: never write a window, since
                // an unscoped window would suppress every commitment overlapping it.
                ledger.dismissed[target.key] = target.end
            } else {
                ledger.dismiss(key: target.key, start: target.start, end: target.end, scheduleIDs: target.scheduleIDs)
            }
            ledger.occurrences[target.key] = nil
        }
        // Untracked alarms are cancelled outright; nothing tracked needs suppressing.
        saveLedger()
        // Record the end before the (slow, off-main) cancel, so nothing re-arms it meanwhile.
        await cancelMany(targets)

        // Verify, retry once.
        var left = (readSystem() ?? []).filter { targets.contains($0.id) }
        if !left.isEmpty {
            log.log("End: \(left.count) alarms still present, retrying")
            for a in left { try? manager.stop(id: a.id); cancelQuietly(a.id) }
            left = (readSystem() ?? []).filter { targets.contains($0.id) }
        }
        if let target { recordAttendance(target, outcome: outcome.0, method: outcome.1, at: now) }
        refreshSystem(reason: "end")
        if left.isEmpty {
            log.log("End verified: \(targets.count) alarms removed, none left from this sequence")
            banner = target?.isTest == true ? "Quick test ended."
                : isOverride ? "Overridden. Recorded as an override, not kept."
                : target?.deskLock == true ? "You're at your desk. Session started."
                : target?.kind == .work ? "You're here. Session started." : "Good morning. This morning's alarm is off."
        } else {
            log.log("End: \(left.count) alarms could NOT be removed")
            banner = "\(left.count) alarms could not be removed. Use Emergency disarm in Settings."
        }
        await reconcile(reason: "after end")
        return left.isEmpty
    }

    /// Cancels every WakeLock alarm (two sweeps) and pauses automatic arming until resumed.
    func emergencyDisarm() async {
        log.log("EMERGENCY DISARM")
        // Every commitment running, ringing or starting within the hour is recorded as overridden;
        // commitments that pass while arming is paused are recorded too (recordPausedCommitments).
        let now = Date()
        let alerting = Set(systemAlarms.filter(\.isAlerting).map(\.id))
        for occ in ledger.occurrences.values where !occ.isTest && (occ.isRunning(at: now) || occ.alarms.keys.contains(where: alerting.contains)
                                                                     || (occ.start > now && occ.start <= now.addingTimeInterval(Self.earlyDismissWindow))) {
            recordAttendance(occ, outcome: .override, method: nil, at: now)
        }
        defaults.set(now, forKey: Key.pausedSince)
        paused = true
        defaults.set(true, forKey: Key.paused)
        var cleared = 0
        for _ in 0..<2 {
            for a in readSystem() ?? [] {
                if a.isAlerting { try? manager.stop(id: a.id) }
                cancelQuietly(a.id)
                cleared += 1
            }
        }
        let dismissed = ledger.dismissed, windows = ledger.dismissedWindows
        ledger = Ledger()
        ledger.dismissed = dismissed
        ledger.dismissedWindows = windows
        saveLedger()
        refreshSystem(reason: "emergency")
        let left = systemAlarms.count
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: [Self.reminderID])
        log.log("Emergency disarm finished: cleared \(cleared), remaining \(left)")
        banner = left == 0 ? "All WakeLock alarms removed. Arming is paused."
            : "\(left) alarms remain. Settings → WakeLock → turn Alarms off, or delete the app."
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
        banner = lastReconcileSummary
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
        // A second tap must not start a duplicate test of the same kind while one is still on.
        if ledger.occurrences.values.contains(where: { $0.isTest && $0.deskLock == desk && $0.end > Date() && !$0.alarms.isEmpty }) {
            log.log("Quick test refused: a \(desk ? "Desk Lock " : "")test is already running")
            banner = "A test is already running. End it first."
            return
        }
        reconciling = true
        let start = Date().addingTimeInterval(startIn)
        let length: TimeInterval = (desk || audibleAfter != nil) ? 175 : 55
        let profile = SequenceProfile(kind: desk ? .work : .wake, deskLock: desk, mode: audibleAfter == nil ? .silent : .escalate)
        let occ = Occurrence(start: start, end: start.addingTimeInterval(length), intervalSeconds: 5, scheduleIDs: [], profile: profile)
        let firstAudible = audibleAfter.map { $0 / 5 + 1 }
        var armed = ArmedOccurrence(key: "test-" + occ.key, start: occ.start, end: occ.end, isTest: true,
                                    deskLock: desk, label: desk ? "Desk Lock test" : "",
                                    profile: profile)
        for (i, date) in occ.fireDates.enumerated() {
            let id = UUID()
            do {
                _ = try await manager.schedule(id: id, configuration: configuration(id: id, index: i + 1, count: occ.count, fire: date,
                                                                                               profile: armed.profile,
                                                                                               audible: firstAudible.map { i + 1 >= $0 } ?? false))
                armed.alarms[id] = date
                ledger.occurrences[armed.key] = armed
                saveLedger()
            } catch { log.log("Quick test schedule failed: \(error)"); break }
        }
        ledger.occurrences[armed.key] = armed
        saveLedger()
        refreshSystem(reason: "quick test")
        log.log("\(desk ? "Desk " : "")Quick test armed: \(armed.alarms.count)/\(occ.count), first at \(Self.clock(start))")
        banner = "\(desk ? "Desk Lock test" : "Quick test"): \(armed.alarms.count) alarms from \(Self.clock(start)), 5 s apart. "
            + (desk ? "Scan your Mac's code to end." : "Press I'M UP to end.")
        reconciling = false
        // Tell the paired Mac now, so it puts its code on screen when the test starts.
        if desk && !pairings.isEmpty { Task { _ = await probeMacs() } }
        if reconcileAgain {
            reconcileAgain = false
            await reconcile(reason: "deferred during quick test")
        }
    }

    /// While Emergency disarm has paused arming, every commitment that would have started is
    /// recorded as overridden, so disarming can't quietly keep a streak alive.
    private func recordPausedCommitments(until now: Date) {
        guard paused else { return }
        let since = (defaults.object(forKey: Key.pausedSince) as? Date) ?? now
        guard now > since else { return }
        let days = Int(now.timeIntervalSince(since) / 86_400) + 2
        let missed = Planner.occurrences(for: schedules, settings: settings, now: since, calendar: calendar, days: days)
            .filter { $0.start > since && $0.start <= now }
        let known = Set(attendance.map(\.sessionKey))
        for occ in missed where !known.contains(occ.key) && !ledger.isDismissed(occ) {
            let armed = ArmedOccurrence(key: occ.key, start: occ.start, end: occ.end, deskLock: occ.deskLock,
                                        label: sessionLabel(occ), scheduleIDs: occ.scheduleIDs, profile: occ.profile)
            recordAttendance(armed, outcome: .override, method: nil, at: occ.start)
        }
        defaults.set(now, forKey: Key.pausedSince)
    }

    // MARK: - AlarmKit state

    func readSystem() -> [SystemAlarm]? {
        do {
            return try manager.alarms.map { a in
                var fire: Date?
                if case .fixed(let d)? = a.schedule { fire = d }
                return SystemAlarm(id: a.id, fireDate: fire, isAlerting: a.state == .alerting)
            }
        } catch {
            log.log("Reading AlarmKit alarms failed: \(error)")
            return nil
        }
    }

    func refreshSystem(reason: String) {
        if let s = readSystem() { systemAlarms = s; logTransitions(s, reason: reason) }
    }

    private func ingest(_ alarms: [Alarm], reason: String) {
        let s = alarms.map { a -> SystemAlarm in
            var fire: Date?
            if case .fixed(let d)? = a.schedule { fire = d }
            return SystemAlarm(id: a.id, fireDate: fire, isAlerting: a.state == .alerting)
        }
        systemAlarms = s
        logTransitions(s, reason: reason)
    }

    /// Logs alarms that start ringing and alarms that disappear, so the Diagnostics log shows
    /// whether stopping one alarm affected any other.
    private func logTransitions(_ alarms: [SystemAlarm], reason: String) {
        let now = Date()
        var next: [UUID: Bool] = [:]
        for a in alarms { next[a.id] = a.isAlerting }
        for a in alarms where a.isAlerting && lastStates[a.id] != true {
            log.log("[\(reason)] RINGING \(label(a.id))")
        }
        for (id, wasAlerting) in lastStates where next[id] == nil {
            if wasAlerting {
                log.log("[\(reason)] stopped \(label(id))")
            } else if let fire = ledgerDate(id), fire > now.addingTimeInterval(5) {
                log.log("[\(reason)] removed before firing \(label(id))")
            }
        }
        lastStates = next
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
        return "untracked \(id.uuidString.prefix(8))"
    }

    /// Cancels many alarms off the main thread, so the UI stays responsive.
    func cancelMany<C: Collection & Sendable>(_ ids: C) async where C.Element == UUID {
        guard !ids.isEmpty else { return }
        await Task.detached(priority: .userInitiated) {
            let m = AlarmManager.shared
            for id in ids { try? m.cancel(id: id) }
        }.value
    }

    func cancelQuietly(_ id: UUID) {
        do { try manager.cancel(id: id) } catch {
            // Expected for alarms that already fired or were stopped.
        }
    }

    // MARK: - Reminders and background refresh

    private func requestNotificationsIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let s = await center.notificationSettings()
        if s.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert, .badge])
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
            : "Alarms permission is off. Settings → WakeLock → Alarms."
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
