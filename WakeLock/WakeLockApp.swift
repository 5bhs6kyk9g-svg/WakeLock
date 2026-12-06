import SwiftUI

@main
struct WakeLockApp: App {
    @StateObject private var engine = AlarmEngine.shared
    /// Subscriptions are OFF (`SubscriptionStore.isEnabled == false`): this store never touches
    /// StoreKit, no view reads it and the engine is not gated. See docs/SUBSCRIPTIONS.md.
    @StateObject private var subscriptions = SubscriptionStore()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        // Lets the "At desk" alarm button (DeskCheckIntent) reach the engine, including when iOS
        // launches the app in the background just to run the intent.
        DeskIntentBridge.handler = { alarmID in
            await AlarmEngine.shared.handleDeskIntent(alarmID: alarmID)
        }
        // Post-dismissal diagnostics (fix/dismissal-lifecycle): a system Stop on a pulse of a
        // session already ended is logged and that session is re-swept. Nothing else changes.
        StopIntentBridge.handler = { alarmID in
            await AlarmEngine.shared.handleStopIntent(alarmID: alarmID)
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(engine)
                .environmentObject(subscriptions)
                .tint(Color.ember)
                .preferredColorScheme(.dark)
                .task { engine.start() }
                .onOpenURL { url in
                    // Live Activity taps (alarm → ringing Home, bedtime countdown → Home).
                    if !AppRouter.shared.handle(url) { engine.handle(url: url) }
                }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        engine.foregrounded()
                        if SubscriptionStore.isActive { subscriptions.recompute() }
                    }
                }
        }
        .backgroundTask(.appRefresh(AlarmEngine.refreshTaskID)) {
            await engine.backgroundRefresh()
        }
    }
}

/// Onboarding once (people who already have alarms skip it), then Home (or the Direction 2
/// shell when `UIFlags.direction2` is on). Dark only, on true black.
struct RootView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @AppStorage("onboarded") private var onboarded = false
    /// Direction 2 root (default ON on feature/d2-ui); OFF = the v1.2 Home exactly as before.
    @AppStorage(UIFlags.direction2Key) private var direction2 = UIFlags.direction2Default
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // A real morning ringing during a replayed introduction shows Home, so I'M UP is there.
        let realRinging = engine.isRinging && engine.activeOccurrence(now: Date())?.isTest != true
        ZStack {
            if onboarded || realRinging {
                if direction2 {
                    // Direction 2 shell (UIFlags.direction2). It shows this same Home full screen
                    // while a sequence rings, and keeps it reachable as "Classic Home".
                    D2RootView()
                        .transition(.opacity)
                } else {
                    HomeView()
                        // Onboarding has its own banner; Home's sits on top of everything at the root.
                        .overlay(alignment: .top) { BannerView() }
                        .transition(.opacity)
                }
            } else if direction2 {
                // Direction 2 onboarding (WakeLock/D2/Onboarding). It sets `onboarded` itself.
                D2OnboardingView(
                    audibleConsent: UIFlags.audibleFallbackConsent
                        ? { done in AnyView(D2AudibleConsentView(source: .onboarding, onDone: done)) }
                        : nil,
                    onFinish: { exit in
                        if exit == .plan { UserDefaults.standard.set("plan", forKey: D2RootView.pendingTabKey) }
                    })
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: onboarded)
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: direction2)
        .background(Color.bgBase.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            if !onboarded && !engine.schedules.isEmpty { onboarded = true }
        }
    }
}
