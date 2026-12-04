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

/// Onboarding once (people who already have alarms skip it), then Home. Dark only, on true black.
struct RootView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // A real morning ringing during a replayed introduction shows Home, so I'M UP is there.
        let realRinging = engine.isRinging && engine.activeOccurrence(now: Date())?.isTest != true
        ZStack {
            if onboarded || realRinging {
                HomeView()
                    // Onboarding has its own banner; Home's sits on top of everything at the root.
                    .overlay(alignment: .top) { BannerView() }
                    .transition(.opacity)
            } else {
                OnboardingView()
                    .transition(.opacity)
            }
        }
        .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: onboarded)
        .background(Color.bgBase.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .onAppear {
            if !onboarded && !engine.schedules.isEmpty { onboarded = true }
        }
    }
}
