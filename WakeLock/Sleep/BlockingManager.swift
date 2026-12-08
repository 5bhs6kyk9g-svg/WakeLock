// Bedtime distraction blocking in the app: authorization, the app picker selection, the
// DeviceActivity schedule (bedtime → wake for each night), emergency unlock, and enforcement
// whenever the app runs (a fallback for reported DeviceActivity extension misfires).
import Foundation
import SwiftUI
import FamilyControls
import ManagedSettings
import DeviceActivity

@MainActor
final class BlockingManager: ObservableObject {
    static let shared = BlockingManager()

    @Published private(set) var authorization: AuthorizationStatus = AuthorizationCenter.shared.authorizationStatus
    @Published var selection: FamilyActivitySelection = BlockingShared.selection
    @Published private(set) var enabled: Bool = BlockingShared.enabled
    @Published private(set) var lastError: String?
    @Published private(set) var monitored: Int = 0
    private let center = DeviceActivityCenter()
    private static let prefix = "wakelock.bed."
    /// DeviceActivity monitors at most ~20 activities per app (reported; Apple doesn't document it).
    private static let maxActivities = 14

    var isProvisioned: Bool { BlockingShared.isProvisioned }
    var isAuthorized: Bool { authorization == .approved }
    var hasSelection: Bool {
        !(selection.applicationTokens.isEmpty && selection.categoryTokens.isEmpty && selection.webDomainTokens.isEmpty)
    }

    func refreshAuthorization() {
        let before = authorization
        authorization = AuthorizationCenter.shared.authorizationStatus
        if before == .approved && authorization != .approved {
            // Revoked in Settings → Screen Time: iOS removes our shields; stop scheduling.
            AlarmEngine.shared.log.log("Blocking: Screen Time authorization was revoked")
        }
    }

    func requestAuthorization() async {
        guard isProvisioned else { lastError = "This build doesn't have the Family Controls capability. See BLOCKING.md."; return }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            lastError = nil
        } catch {
            lastError = "Screen Time permission: \(error.localizedDescription)"
        }
        refreshAuthorization()
    }

    /// Saves the picked apps. The first non-empty pick also switches "Block at bedtime" on
    /// (granting access and picking apps is the whole setup); later picks leave the toggle alone.
    func saveSelection(_ s: FamilyActivitySelection) {
        selection = s
        BlockingShared.selection = s
        if hasSelection && !BlockingShared.enabledWasSet {
            enabled = true
            BlockingShared.enabled = true
            AlarmEngine.shared.log.log("Blocking: first app pick, Block at bedtime turned on")
        }
        AlarmEngine.shared.log.log("Blocking: selection saved, \(s.applicationTokens.count) apps, \(s.categoryTokens.count) categories, \(s.webDomainTokens.count) sites")
        sync(schedules: AlarmEngine.shared.schedules)
    }

    /// Setup is complete only when access is granted, apps are picked and blocking is on.
    var needsSetup: Bool { isProvisioned && (!isAuthorized || !hasSelection || !enabled) }

    func setEnabled(_ on: Bool) {
        AlarmEngine.shared.log.log("Blocking: Block at bedtime \(on ? "ON" : "OFF")")
        enabled = on
        BlockingShared.enabled = on
        sync(schedules: AlarmEngine.shared.schedules)
    }

    /// Re-registers the bedtime windows for the coming week and applies the right state now.
    /// Called on every reconcile / foreground and whenever a setting changes.
    func sync(schedules: [WakeSchedule]) {
        refreshAuthorization()
        let cal = Calendar.autoupdatingCurrent
        let existing = center.activities.filter { $0.rawValue.hasPrefix(Self.prefix) }
        guard isProvisioned, isAuthorized, enabled, hasSelection else {
            if !existing.isEmpty { center.stopMonitoring(existing) }
            if isProvisioned { BlockingShared.clearShield(reason: "blocking off") }
            monitored = 0
            return
        }
        // One weekly-repeating activity per bedtime window shape (weekday + times).
        let beds = SleepPlan.bedtimes(for: schedules, from: Date().addingTimeInterval(-86_400),
                                      to: Date().addingTimeInterval(7 * 86_400), calendar: cal)
        BlockingShared.windows = beds.map { [$0.bedtime, $0.wake] }
        var wanted: [String: DeviceActivitySchedule] = [:]
        for b in beds {
            // Recurring bedtimes repeat weekly (weekday + time); a one-off is pinned to its date.
            let fields: Set<Calendar.Component> = b.isOneOff ? [.year, .month, .day, .hour, .minute] : [.weekday, .hour, .minute]
            let s = cal.dateComponents(fields, from: b.bedtime)
            let e = cal.dateComponents(fields, from: b.wake)
            let tag = b.isOneOff ? String(format: "once%04d%02d%02d", s.year!, s.month!, s.day!) : "w\(s.weekday!)"
            let name = Self.prefix + tag + String(format: "-%02d%02d-%02d%02d", s.hour!, s.minute!, e.hour!, e.minute!)
            wanted[name] = DeviceActivitySchedule(intervalStart: s, intervalEnd: e, repeats: !b.isOneOff)
        }
        let names = Array(wanted.keys.sorted().prefix(Self.maxActivities))
        let wantedNames = Set(names.map { DeviceActivityName($0) })
        let stale = existing.filter { !wantedNames.contains($0) }
        if !stale.isEmpty { center.stopMonitoring(stale) }
        for n in names where !existing.contains(DeviceActivityName(n)) {
            do { try center.startMonitoring(DeviceActivityName(n), during: wanted[n]!) } catch {
                lastError = "Couldn't schedule a bedtime window: \(error.localizedDescription)"
                AlarmEngine.shared.log.log("Blocking: startMonitoring \(n) failed: \(error)")
            }
        }
        if monitored != names.count {
            AlarmEngine.shared.log.log("Blocking: \(names.count) bedtime windows monitored")
        }
        monitored = names.count
        enforce(reason: "sync")
    }

    /// Applies or clears the shield to match the current bedtime window (app-side fallback).
    func enforce(reason: String) {
        guard isProvisioned else { return }
        guard isAuthorized, enabled, hasSelection,
              SleepPlan.activeWindow(for: AlarmEngine.shared.schedules, now: Date(), calendar: .autoupdatingCurrent) != nil
                || BlockingShared.focusActive()
        else { BlockingShared.clearShield(reason: reason); return }
        BlockingShared.applyShield(reason: reason)
    }

    var isShieldingNow: Bool {
        isProvisioned && isAuthorized && enabled && hasSelection && !BlockingShared.isUnlocked()
            && (SleepPlan.activeWindow(for: AlarmEngine.shared.schedules, now: Date(), calendar: .autoupdatingCurrent) != nil
                || BlockingShared.focusActive())
    }

    /// Ready to shield (access granted, apps picked, blocking on).
    var canShield: Bool { isProvisioned && isAuthorized && enabled && hasSelection }

    // MARK: Lock in now (focus session)

    /// Not under `prefix`, so `sync` never treats it as a stale bedtime window.
    private static let focusActivity = DeviceActivityName("wakelock.focus")

    /// Shields the picked apps now and registers a one-off DeviceActivity window so the monitor
    /// extension lifts the shield at `end` even if WakeLock isn't running.
    func startFocus(until end: Date) {
        guard isProvisioned else { return }
        BlockingShared.focusWindow = [Date(), end]
        center.stopMonitoring([Self.focusActivity])
        guard canShield else { return }
        let cal = Calendar.autoupdatingCurrent
        let f: Set<Calendar.Component> = [.year, .month, .day, .hour, .minute, .second]
        do {
            try center.startMonitoring(Self.focusActivity,
                                       during: DeviceActivitySchedule(intervalStart: cal.dateComponents(f, from: Date()),
                                                                      intervalEnd: cal.dateComponents(f, from: end), repeats: false))
        } catch {
            AlarmEngine.shared.log.log("Blocking: focus startMonitoring failed: \(error)")
        }
        BlockingShared.applyShield(reason: "focus start")
        objectWillChange.send()
    }

    func endFocus(reason: String) {
        guard isProvisioned else { return }
        BlockingShared.focusWindow = nil
        center.stopMonitoring([Self.focusActivity])
        enforce(reason: reason)
        objectWillChange.send()
    }

    /// Emergency unlock: lifts the shield until this bedtime window ends, and records the
    /// bedtime as overridden.
    func emergencyUnlock() {
        let engine = AlarmEngine.shared
        guard let w = SleepPlan.activeWindow(for: engine.schedules, now: Date(), calendar: .autoupdatingCurrent) else { return }
        BlockingShared.unlockedUntil = w.wake
        BlockingShared.clearShield(reason: "emergency unlock")
        engine.recordBedtime(key: w.key, bedtime: w.bedtime, outcome: .override, method: nil, at: Date())
        engine.log.log("Blocking: EMERGENCY UNLOCK until \(AlarmEngine.dayTime(w.wake, calendar: engine.calendar))")
        objectWillChange.send()
    }
}
