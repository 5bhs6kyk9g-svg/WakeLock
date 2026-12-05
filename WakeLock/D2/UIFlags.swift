// Feature flags for the Direction 2 ("dial-first") UI. See docs/D2_IMPLEMENTATION.md.
//
// `direction2` chooses the root: ON (default on feature/d2-ui) shows the new Today / Plan /
// Progress shell; OFF shows the existing v1.2 Home exactly as before. It is a per-device
// UserDefaults switch (Settings › Advanced › "Direction 2 interface") so the old Home stays one
// tap away for fallback and side-by-side comparison.
//
// Everything below `direction2` is a later-phase surface that is NOT technically validated yet.
// Each stays OFF (compile-time constants) until its own device tests pass; nothing behind a flag
// may be presented as operational.
import Foundation

enum UIFlags {
    /// UserDefaults key for the Direction 2 root.
    static let direction2Key = "ui.direction2.enabled"
    /// Default for this branch. Set to false to ship the old Home by default.
    static let direction2Default = true

    static var direction2: Bool {
        UserDefaults.standard.object(forKey: direction2Key) as? Bool ?? direction2Default
    }

    // MARK: Later phases: OFF until validated

    /// Desk Lock takeover "Minimise" → pinned bar on Today (ARCHITECTURE A1). Needs the Desk
    /// presence loop to run with the takeover minimised; device test pending.
    static let deskMinimise = false
    /// Focus / Deep Work commitments with Screen Time restrictions and Locked In immersive mode.
    /// Needs the Day engine + Family Controls distribution entitlement (validation/family-controls).
    static let focusCommitments = false
    /// Creator windows (Phase 1 timed un-shield) and the Creator Browser (poc/creator-browser).
    static let creatorWindows = false
    /// Audible-fallback consent step in onboarding (DECISIONS #12). The engine logic is merged from
    /// validation/alarm-engine; the consent UI and copy need owner approval + device tests V1–V12.
    static let audibleFallbackConsent = false
    /// Emergency "stop the current wake alarm only" from the ringing screen (DECISIONS #11).
    /// Engine path exists (`emergencyDisarm(scope: .currentWakeAlarm)`); production still uses
    /// `.allFuture` until device tests pass.
    static let wakeOnlyEmergency = false
    /// Onboarding paywall's one-time exit offer (PW-X). Pricing undecided; also needs the paywall
    /// (subscriptions) to be on.
    static let exitOffer = false
    /// Plan: skip one day of a REPEATING alarm, and rest days. Owner APPROVED the additive engine
    /// change (ARCHITECTURE §3.2) on 5 Dec 2026, subject to engine testing. It is implemented: the
    /// engine reads `PlanExceptionStore` through `PlanSkipFilter` only while this is ON
    /// (`AlarmEngine.planExceptions`), so OFF is exactly v1.2. Stays OFF until the device tests in
    /// docs/D2_IMPLEMENTATION.md §9 (S1–S10) pass. See WakeLock/D2/Plan/README.md.
    static let oneDaySkips = false
    /// Onboarding reveal + paywall. Subscriptions stay OFF (`SubscriptionStore.isEnabled == false`).
    @MainActor static var paywall: Bool { SubscriptionStore.isEnabled }
}
