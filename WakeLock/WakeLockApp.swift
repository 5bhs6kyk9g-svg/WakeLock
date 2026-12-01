import SwiftUI

@main
struct WakeLockApp: App {
    @StateObject private var engine = AlarmEngine()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(engine)
                .tint(Color.ember)
                .preferredColorScheme(.dark)
                .task { engine.start() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { engine.foregrounded() }
                }
        }
        .backgroundTask(.appRefresh(AlarmEngine.refreshTaskID)) {
            await engine.backgroundRefresh()
        }
    }
}

/// Onboarding once (people who already have alarms skip it), then Home.
struct RootView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @AppStorage("onboarded") private var onboarded = false

    var body: some View {
        Group {
            if onboarded {
                HomeView()
            } else {
                OnboardingView()
            }
        }
        .background(Color.bgBase.ignoresSafeArea())
        .onAppear {
            if !onboarded && !engine.schedules.isEmpty { onboarded = true }
        }
    }
}
