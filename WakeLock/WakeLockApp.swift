import SwiftUI

@main
struct WakeLockApp: App {
    @StateObject private var engine = AlarmEngine.shared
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
            HomeView()
                .environmentObject(engine)
                .tint(.orange)
                .task { engine.start() }
                .onOpenURL { engine.handle(url: $0) }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { engine.foregrounded() }
                }
        }
        .backgroundTask(.appRefresh(AlarmEngine.refreshTaskID)) {
            await engine.backgroundRefresh()
        }
    }
}
