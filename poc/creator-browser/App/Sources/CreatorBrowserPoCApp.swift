import SwiftUI

/// Standalone proof-of-concept app. Not part of WakeLock; shares no code or
/// bundle id with it. See poc/creator-browser/README.md.
@main
struct CreatorBrowserPoCApp: App {
    @StateObject private var model = AppModel()

    var body: some Scene {
        WindowGroup {
            HomeScreen()
                .environmentObject(model)
        }
    }
}
