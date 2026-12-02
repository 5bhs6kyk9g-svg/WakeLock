import SwiftUI

@main
struct WakeLockApp: App {
    @StateObject private var engine = AlarmEngine()
    /// Payments are OFF (`Store.isEnabled == false`): this Store never touches StoreKit, its state is
    /// always `.unlocked`, and every view that reads it is guarded by the flag. The engine is not
    /// gated (docs/MONETISATION.md §4 stays unapplied).
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(engine)
                .environmentObject(store)
                .tint(Color.ember)
                .preferredColorScheme(.dark)
                .task { engine.start() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active {
                        engine.foregrounded()
                        if Store.isEnabled { store.recompute() }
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
