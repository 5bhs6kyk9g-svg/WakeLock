// Direction 2 app shell (behind `UIFlags.direction2`): Today · Plan · Progress tabs, Settings as
// a pushed destination that hides the tab bar, and the navigation policy of ARCHITECTURE A1
// (`NavPolicy`, Shared/Core/D2/NavState.swift).
//
// Safety and existing behaviour (phase 1):
//  - Ringing / running sequences (wake, Desk Lock, Work Lock, quick tests) show the EXISTING
//    v1.2 Home full screen: "Hold to end · I'M UP", "I'M HERE", the Desk end panel, Emergency
//    disarm, the After-I'M-UP screen. The takeover stays latched until the person taps "Back to
//    Today" after the sequence has stopped, so the I'M UP flow is never torn down mid-way.
//  - Deep links (`wakelock://ringing|home`, AppRouter) close every sheet and push and land on
//    Today (or the takeover).
//  - The Desk Lock presence loop and the pairing confirmation run here while the takeover isn't
//    shown (the existing Home runs its own while it is).
//  - The existing Home stays reachable: "Classic Home" on Today, and the Settings switch.
import SwiftUI

/// Pushed destinations. Only `.settings` hides the tab bar (DECISIONS #5).
enum D2Route: Hashable {
    case settings
    case adherence
    case attendance
}

/// Sheets the shell presents (existing editors reused as-is in phase 1).
enum D2Sheet: Identifiable {
    case editSchedule(WakeSchedule)
    case newSchedule
    case sleepTarget
    case reminders
    case readiness
    case emergencyHub
    case emergencyDisarm

    var id: String {
        switch self {
        case .editSchedule(let s): return "edit-\(s.id)"
        case .newSchedule: return "new"
        case .sleepTarget: return "sleepTarget"
        case .reminders: return "reminders"
        case .readiness: return "readiness"
        case .emergencyHub: return "emergencyHub"
        case .emergencyDisarm: return "emergencyDisarm"
        }
    }
}

struct D2RootView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var router = AppRouter.shared
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var tab: D2Tab = .today
    @State private var todayPath: [D2Route] = []
    @State private var planPath: [D2Route] = []
    @State private var progressPath: [D2Route] = []
    @State private var sheet: D2Sheet?
    @State private var showClassicHome = false
    /// Latched when a sequence starts ringing; released by "Back to Today" once it has stopped.
    @State private var takeoverLatched = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let nav = NavPolicy.resolve(D2EngineAdapter.navInputs(engine, now: now, inSettings: currentPath.contains(.settings)))
            let inTakeover = takeoverLatched || nav.presentation == .takeover
            ZStack {
                if inTakeover {
                    takeover(now: now)
                        .transition(.opacity)
                } else {
                    tabs(nav: nav, now: now)
                        .transition(.opacity)
                }
            }
            .animation(LI.Motion.animation(.easeInOut(duration: 0.3), reduceMotion: reduceMotion), value: inTakeover)
            .onChange(of: nav.presentation == .takeover, initial: true) { _, isTakeover in
                if isTakeover { enterTakeover() }
            }
        }
        .liScreen()
        .overlay(alignment: .top) { BannerView() }
        .onChange(of: router.homeRequest) { _, _ in closeEverything() }
    }

    // MARK: Takeover (existing ringing Home)

    @ViewBuilder
    private func takeover(now: Date) -> some View {
        let running = engine.isMorningRunning(now: now)
        HomeView()
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !running {
                    LIButton("Back to Today", icon: .sun, variant: .secondary) {
                        takeoverLatched = false
                        tab = .today
                    }
                    .padding(.horizontal, LI.Space.s20)
                    .padding(.vertical, LI.Space.s8)
                    .background(LI.Colors.bg)
                }
            }
    }

    private func enterTakeover() {
        closeEverything()
        takeoverLatched = true
    }

    private func closeEverything() {
        sheet = nil
        showClassicHome = false
        todayPath = []
        planPath = []
        progressPath = []
        tab = .today
    }

    // MARK: Tabs

    private var currentPath: [D2Route] {
        switch tab {
        case .today: return todayPath
        case .plan: return planPath
        case .progress: return progressPath
        }
    }

    @ViewBuilder
    private func tabs(nav: NavState, now: Date) -> some View {
        ZStack {
            switch tab {
            case .today:
                NavigationStack(path: $todayPath) {
                    TodayPlaceholderView(now: now, nav: nav, sheet: $sheet, path: $todayPath,
                                         openClassicHome: { showClassicHome = true })
                        .navigationDestination(for: D2Route.self, destination: destination)
                }
            case .plan:
                NavigationStack(path: $planPath) {
                    PlanPlaceholderView(sheet: $sheet, path: $planPath)
                        .navigationDestination(for: D2Route.self, destination: destination)
                }
            case .progress:
                NavigationStack(path: $progressPath) {
                    ProgressPlaceholderView(now: now, path: $progressPath)
                        .navigationDestination(for: D2Route.self, destination: destination)
                }
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if nav.tabsInteractive {
                LITabBar(selection: $tab, dimmed: nav.tabBar == .dimmed)
                    .padding(.bottom, LI.Space.s4)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .sheet(item: $sheet) { s in sheetView(s) }
        .fullScreenCover(isPresented: $showClassicHome) {
            HomeView()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    LIButton("Back to Today", icon: .sun, variant: .secondary) { showClassicHome = false }
                        .padding(.horizontal, LI.Space.s20)
                        .padding(.vertical, LI.Space.s8)
                        .background(LI.Colors.bg)
                }
        }
        // Desk Lock presence poll + pairing confirmation (the existing Home runs its own copy
        // while it is on screen, so this one only runs with the tabs).
        .task(id: showClassicHome) {
            guard !showClassicHome else { return }
            await engine.deskPollLoop()
        }
        .alert("Pair with \(engine.pendingPairing?.macName ?? "this Mac")?",
               isPresented: Binding(get: { engine.pendingPairing != nil && !showClassicHome },
                                    set: { if !$0 { engine.pendingPairing = nil } })) {
            Button("Pair") { engine.confirmPendingPairing() }
            Button("Cancel", role: .cancel) { engine.pendingPairing = nil }
        } message: {
            Text("Its codes will be able to end your Desk Lock sessions. Only pair your own Mac.")
        }
    }

    @ViewBuilder
    private func destination(_ route: D2Route) -> some View {
        switch route {
        case .settings: SettingsView()
        case .adherence: AdherenceView()
        case .attendance: AttendanceView()
        }
    }

    @ViewBuilder
    private func sheetView(_ s: D2Sheet) -> some View {
        switch s {
        case .editSchedule(let schedule): ScheduleEditorView(schedule: schedule, isNew: false)
        case .newSchedule: ScheduleEditorView(schedule: .newDefault(), isNew: true)
        case .sleepTarget: SleepTargetSheet()
        case .reminders: RemindersSheet()
        case .readiness: ReadinessView()
        case .emergencyDisarm: EmergencyDisarmView { sheet = nil }
        case .emergencyHub:
            D2EmergencyHubSheet(
                stopAlarms: { sheet = .emergencyDisarm },
                openSettings: {
                    sheet = nil
                    appendToCurrentPath(.settings)
                },
                close: { sheet = nil })
        }
    }

    private func appendToCurrentPath(_ route: D2Route) {
        switch tab {
        case .today: todayPath.append(route)
        case .plan: planPath.append(route)
        case .progress: progressPath.append(route)
        }
    }
}
