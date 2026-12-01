import SwiftUI

@main
struct WakeLockApp: App {
    @StateObject private var controller = SequenceController()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(controller)
                .task { controller.startObserving() }
                .onChange(of: scenePhase) { _, phase in
                    if phase == .active { controller.foregrounded() }
                }
        }
    }
}
