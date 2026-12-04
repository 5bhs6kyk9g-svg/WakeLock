// Direction 2 Today tab root (replaces TodayPlaceholderView). Reads the engine through
// D2EngineAdapter (+Today), resolves the screen with the pure TodayScreenResolver and draws it
// with TodayScreenView. Navigation goes through `TodayRoutes` (supplied by the shell).
//
// Present as the Today tab's NavigationStack root:
//     NavigationStack(path: $todayPath) {
//         TodayView(now: now, nav: nav,
//                   routes: .shell(sheet: $sheet, path: $todayPath,
//                                  openClassicHome: { showClassicHome = true }))
//             .navigationDestination(for: D2Route.self, destination: destination)
//     }
// `now` comes from the shell's 1 s TimelineView; `nav` is `NavPolicy.resolve(...)` for this tick.
import SwiftUI

struct TodayView: View {
    let now: Date
    let nav: NavState
    var routes: TodayRoutes

    @EnvironmentObject private var engine: AlarmEngine
    @AppStorage(PhilosophyLibrary.enabledKey) private var philosophyEnabled = PhilosophyLibrary.defaultEnabled
    /// Settings › Commitment defaults › Guidance lines (More area). Critical warnings always show.
    @AppStorage(MoreSettings.guidanceEnabledKey) private var guidanceEnabled = MoreSettings.guidanceDefault
    /// Bedtime blocking state, so Emergency appears while blocking is applied (its unlock is in the hub).
    @ObservedObject private var blocking = BlockingManager.shared

    /// Today's flags: later-phase states only when their flags are on (all OFF in v1.2).
    private var flags: TodayFeatureFlags {
        TodayFeatureFlags(focusCommitments: UIFlags.focusCommitments,
                          creatorWindows: UIFlags.creatorWindows,
                          dailyPhilosophy: philosophyEnabled)
    }

    var body: some View {
        let input = D2EngineAdapter.todayScreenInputs(engine, now: now, flags: flags)
        let model = TodayScreenResolver.resolve(input)
        TodayScreenView(input: input, model: model, nav: nav, routes: routes,
                        perform: perform,
                        commitBedtime: { minute in
                            _ = D2EngineAdapter.commitBedtime(engine, minuteOfDay: minute, now: Date())
                        },
                        proposeWake: { minute in
                            if let s = D2EngineAdapter.proposedWake(engine, minuteOfDay: minute, now: Date()) {
                                routes.reviewWakeChange(s)
                            }
                        },
                        bannerSlot: AnyView(D2FailureBannerSlot(now: now, openReadiness: routes.openReadiness)),
                        cardsSlot: AnyView(VStack(spacing: LI.Space.s16) {
                            D2DeskTodayCard(now: now)
                            D2SleepTonightCard(now: now, openEditor: routes.openSleep, addAlarm: routes.addAlarm)
                        }),
                        bedtimeUnlockAvailable: D2BedtimeUnlock.isAvailable,
                        guidanceEnabled: guidanceEnabled)
    }

    /// Engine actions (the same calls the phase-1 Today used).
    private func perform(_ a: TodayAction) {
        switch a {
        case .armNow:
            // The engine's own reconcile arms what's missing (same as opening the app).
            Task { await engine.reconcile(reason: "D2 Today: Arm now") }
        case .resumeArming:
            Task { await engine.resumeArming() }
        case .openAlarmSettings:
            WL.openSystemSettings()
        case .allowAlarms:
            // Never asked yet: the system prompt (existing engine API), then it re-checks and arms.
            Task { await engine.requestAlarmsPermission() }
        default:
            break
        }
    }
}
