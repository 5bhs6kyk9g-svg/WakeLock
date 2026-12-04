// Family Controls proof of concept: a bare debug app. NOT production UI and not part of the
// WakeLock app. Development signing only (Family Controls (Development)).
import SwiftUI

@main
struct FCPoCApp: App {
    @Environment(\.scenePhase) private var phase
    @StateObject private var model = PoCModel()

    var body: some Scene {
        WindowGroup {
            DebugView().environmentObject(model)
        }
        .onChange(of: phase) { _, p in
            if p == .active { model.foreground() }
        }
    }
}
