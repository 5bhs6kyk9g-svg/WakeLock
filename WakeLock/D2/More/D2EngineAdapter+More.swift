// Read-only adapter for the "more" area (Settings, readiness, failure banners, Desk Lock): turns
// AlarmEngine / BlockingManager / HealthSleep / BedtimeActivityController state into the pure
// inputs in Shared/Core/D2/More*.swift. Nothing here arms, ends or changes anything; the actions
// (`D2MoreActions`) call the EXISTING engine entry points only.
import SwiftUI
import AlarmKit
import UserNotifications

extension D2EngineAdapter {
    static func alarmPermission(_ engine: AlarmEngine) -> MorePermission {
        if engine.authorization == .authorized { return .allowed }
        if engine.authorization == .denied { return .denied }
        return .notAsked
    }

    static func notificationPermission(_ engine: AlarmEngine) -> MorePermission {
        switch engine.notificationStatus {
        case .authorized, .provisional, .ephemeral: return .allowed
        case .denied: return .denied
        case .notDetermined: return .notAsked
        @unknown default: return .notAsked
        }
    }

    static func usesDesk(_ engine: AlarmEngine) -> Bool {
        engine.schedules.contains { $0.isEnabled && $0.isDesk }
    }

    static func readinessInputs(_ engine: AlarmEngine, now: Date) -> MoreReadinessInputs {
        let b = BlockingManager.shared
        let h = HealthSleep.shared
        let c = BedtimeActivityController.shared
        return MoreReadinessInputs(alarmPermission: alarmPermission(engine), alarm: alarm(engine, now: now),
                                   notifications: notificationPermission(engine),
                                   blockingProvisioned: b.isProvisioned, blockingEnabled: b.enabled,
                                   blockingAuthorized: b.isAuthorized, blockingHasSelection: b.hasSelection,
                                   healthAvailable: h.isAvailable, healthEnabled: h.isEnabled,
                                   healthError: h.lastError != nil,
                                   liveActivityOn: c.userEnabled, liveActivitiesAllowed: c.systemAllowed,
                                   macNames: engine.pairings.map(\.macName), usesDesk: usesDesk(engine),
                                   calendar: .autoupdatingCurrent, clockStyle: clockStyle)
    }

    static func failureInputs(_ engine: AlarmEngine, now: Date, acknowledgedTimeZone: String?) -> MoreFailureInputs {
        let b = BlockingManager.shared
        var unreachable = false
        if case .unreachable = engine.deskLink { unreachable = true }
        return MoreFailureInputs(alarmPermission: alarmPermission(engine),
                                 hasEnabledSchedules: !engine.enabledSchedules.isEmpty,
                                 alarm: alarm(engine, now: now),
                                 blockingProvisioned: b.isProvisioned, blockingEnabled: b.enabled,
                                 blockingAuthorized: b.isAuthorized,
                                 lockingFeaturesOn: UIFlags.focusCommitments || UIFlags.creatorWindows,
                                 deskSessionStarted: engine.startedDesk != nil,
                                 macUnreachable: unreachable && !engine.pairings.isEmpty,
                                 macName: engine.pairings.first?.macName,
                                 acknowledgedTimeZone: acknowledgedTimeZone,
                                 currentTimeZone: TimeZone.autoupdatingCurrent.identifier,
                                 calendar: .autoupdatingCurrent, clockStyle: clockStyle)
    }

    static func deskLink(_ engine: AlarmEngine) -> MoreDesk.Link {
        switch engine.deskLink {
        case .idle: return .idle
        case .checking: return .checking
        case .present(let n): return .present(n)
        case .notPresent(let why): return .notPresent(why)
        case .unreachable: return .unreachable
        }
    }

    /// True when the ringing takeover should be the D2 Desk Lock screen (D2DeskSessionView)
    /// instead of the existing Home: a Mac-dismissed Desk Lock session has started and nothing
    /// iPhone-dismissed (a wake alarm, a Work Lock "I'M HERE", untracked alarms) is ringing or
    /// running. A wake alarm always pre-empts (NavPolicy ladder rank 1).
    static func deskTakeoverApplies(_ engine: AlarmEngine, now: Date) -> Bool {
        guard engine.startedDesk != nil else { return false }
        return engine.activePhoneOccurrence(now: now) == nil && !engine.untrackedRinging
    }
}

/// The one fix behind each readiness row and failure banner, mapped to EXISTING calls.
@MainActor
enum D2MoreActions {
    static func perform(_ fix: MoreReadinessItem.Fix, engine: AlarmEngine) async {
        switch fix {
        case .allowAlarms: await engine.requestAlarmsPermission()
        case .allowNotifications: await engine.requestNotificationPermission()
        case .openSystemSettings: WL.openSystemSettings()
        case .armNow: await engine.reconcile(reason: "D2 readiness: Arm now")
        case .resumeArming: await engine.resumeArming()
        case .restoreScreenTime: await BlockingManager.shared.requestAuthorization()
        case .openBlocking, .openHealth, .openReminders, .pairMac, .openDesk:
            break   // navigation: handled by the view
        }
    }

    /// Performs a banner's fix. Navigation fixes call back into the presenting view.
    static func perform(_ action: MoreFailureAction, engine: AlarmEngine,
                        openReadiness: () -> Void, enterDeskCode: () -> Void, acknowledgeTimeZone: () -> Void) {
        switch action {
        case .openSystemSettings: WL.openSystemSettings()
        case .allowAlarms: Task { await engine.requestAlarmsPermission() }
        case .restoreScreenTime: Task { await BlockingManager.shared.requestAuthorization() }
        case .armNow: Task { await engine.reconcile(reason: "D2 banner: Arm now") }
        case .openReadiness: openReadiness()
        case .enterDeskCode: enterDeskCode()
        case .acknowledgeTimeZone: acknowledgeTimeZone()
        }
    }
}
