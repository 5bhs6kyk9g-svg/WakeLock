import SwiftUI

@main
struct WakeLockApp: App {
    @StateObject private var engine = AlarmEngine()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            HomeView()
                .environmentObject(engine)
                .tint(.orange)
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
