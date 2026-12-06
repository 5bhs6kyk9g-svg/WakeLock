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

    /// DEBUG only: WL_PREVIEW_SCREEN=winddown|blocking|unlock|settings|editor opens that screen directly,
    /// for simulator screenshots. Release builds always open Home.
    @ViewBuilder private var root: some View {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["WL_PREVIEW_SCREEN"] {
        case "winddown": NavigationStack { WindDownView() }
        case "blocking": NavigationStack { BlockingView() }
        case "unlock": UnlockSheet(until: Date().addingTimeInterval(7 * 3600)) {}
        case "settings": SettingsView()
        case "editor": ScheduleEditorView(schedule: .newDefault(), isNew: true)
        case "editorsleep": ScheduleEditorView(schedule: { var s = WakeSchedule.newDefault(); s.hour = 4; s.minute = 30; s.bedtime = ClockTime(minutes: 20 * 60 + 10); return s }(), isNew: true)
        default: HomeView()
        }
        #else
        HomeView()
        #endif
    }

    var body: some Scene {
        WindowGroup {
            root
                .environmentObject(engine)
                .tint(WL.accent)
                .preferredColorScheme(.dark)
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
