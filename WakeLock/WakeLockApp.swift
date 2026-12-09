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
        StopIntentBridge.handler = { alarmID in
            await AlarmEngine.shared.handleStopIntent(alarmID: alarmID)
        }
        Self.applyObsidianAppearance()
    }

    /// v1.3 Obsidian: serif navigation titles and gold segmented controls everywhere.
    static func applyObsidianAppearance() {
        func serif(_ size: CGFloat, _ weight: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: size, weight: weight)
            return base.fontDescriptor.withDesign(.serif).map { UIFont(descriptor: $0, size: size) } ?? base
        }
        let ink = UIColor(WL.ink)
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.backgroundColor = UIColor(WL.bg)
        nav.titleTextAttributes = [.font: UIFont.systemFont(ofSize: 17, weight: .semibold), .foregroundColor: ink]
        nav.largeTitleTextAttributes = [.font: UIFont.systemFont(ofSize: 32, weight: .bold), .foregroundColor: ink]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav

        let seg = UISegmentedControl.appearance()
        seg.selectedSegmentTintColor = UIColor(WL.accent)
        seg.backgroundColor = UIColor(WL.surface2)
        seg.setTitleTextAttributes([.foregroundColor: UIColor.black, .font: UIFont.systemFont(ofSize: 13, weight: .semibold)], for: .selected)
        seg.setTitleTextAttributes([.foregroundColor: UIColor(WL.ink2), .font: UIFont.systemFont(ofSize: 13, weight: .medium)], for: .normal)
    }

    /// DEBUG only: WL_PREVIEW_SCREEN=winddown|blocking|unlock|settings|history|editor opens that screen directly,
    /// for simulator screenshots. Release builds always open Home.
    @ViewBuilder private var root: some View {
        #if DEBUG
        switch ProcessInfo.processInfo.environment["WL_PREVIEW_SCREEN"] {
        case "winddown": NavigationStack { WindDownView() }
        case "blocking": NavigationStack { BlockingView() }
        case "unlock": UnlockSheet(until: Date().addingTimeInterval(7 * 3600)) {}
        case "settings": SettingsView()
        case "history": NavigationStack { AdherenceView() }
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
