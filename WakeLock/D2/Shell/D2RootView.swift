// Direction 2 app shell (behind `UIFlags.direction2`): Today · Plan · Progress tabs, Settings as
// a pushed destination that hides the tab bar, and the navigation policy of ARCHITECTURE A1
// (`NavPolicy`, Shared/Core/D2/NavState.swift).
//
// Safety and existing behaviour:
//  - Ringing / running sequences (wake, Desk Lock, Work Lock, quick tests) take over the screen
//    (no tabs, every sheet and push closed): `D2AlarmTakeoverView` (WakeLock/D2/Alarm) with the
//    5-s I'M UP hold, I'M HERE, Emergency and the After-I'M-UP screens; a Desk-Lock-only session
//    shows `D2DeskSessionView` (WakeLock/D2/More/Desk). The per-device switch
//    `D2AlarmSurfaces.useClassicTakeover` (Settings › About › Interface) shows the EXISTING v1.2
//    ringing Home instead. The takeover stays latched until the person taps "Back to Today" after
//    the sequence has stopped, so the I'M UP flow is never torn down mid-way.
//  - Deep links (`wakelock://ringing|home`, AppRouter) close every sheet and push and land on
//    Today (or the takeover), except Emergency sheets (hub, v1.2 disarm, bedtime unlock) and
//    Classic Home, which stay open as on v1.2 HomeView ("it's the way out"). Entering the
//    takeover still closes everything: it has its own Emergency.
//  - The Desk Lock presence loop and the pairing confirmation run here while the takeover isn't
//    shown (the existing Home runs its own while it is).
//  - The existing Home stays reachable: "Classic Home" on Today, and the Settings switch.
import SwiftUI

/// Pushed destinations. Only `.settings` hides the tab bar (DECISIONS #5).
enum D2Route: Hashable {
    case settings
    case adherence
    case attendance
    /// Sleep + wake editor (WakeLock/D2/Sleep). nil = the default night group.
    case sleep(SleepNightGroup?)
    /// One alarm's sound, length and arming status (WakeLock/D2/Alarm).
    case alarm(UUID)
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
    /// The D2 test alarm (quick test + "Did it reach your Watch?").
    case testAlarm
    /// Audible-fallback consent (only offered while `UIFlags.audibleFallbackConsent` is ON).
    case audibleConsent
    /// After an Emergency disarm: "Resume arming".
    case alarmPaused
    /// Arming detail for one alarm (nil = the next one).
    case armedDetail(UUID?)
    /// Bedtime blocking's emergency unlock (3-s hold, VoiceOver action).
    case bedtimeUnlock

    var id: String {
        switch self {
        case .editSchedule(let s): return "edit-\(s.id)"
        case .newSchedule: return "new"
        case .sleepTarget: return "sleepTarget"
        case .reminders: return "reminders"
        case .readiness: return "readiness"
        case .emergencyHub: return "emergencyHub"
        case .emergencyDisarm: return "emergencyDisarm"
        case .testAlarm: return "testAlarm"
        case .audibleConsent: return "audibleConsent"
        case .alarmPaused: return "alarmPaused"
        case .armedDetail(let id): return "armedDetail-\(id?.uuidString ?? "next")"
        case .bedtimeUnlock: return "bedtimeUnlock"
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
    /// The takeover is a Desk Lock session (latched; More area's `D2DeskSessionView`).
    @State private var deskTakeover = false
    /// Bedtime unlock requested from the takeover's Emergency hub (presented over the takeover).
    @State private var takeoverBedtimeUnlock = false
    /// The alarm takeover is ending I'M UP or showing its result: a Desk Lock session that
    /// overlaps doesn't replace it until the person continues (review m5).
    @State private var alarmResultShowing = false
    /// One-shot tab request written by D2 onboarding ("Design the rest of my day" → Plan).
    static let pendingTabKey = "d2.pendingTab"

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
            // A Desk Lock session can start while the takeover is already latched (after I'M UP).
            .onChange(of: D2EngineAdapter.deskTakeoverApplies(engine, now: now)) { _, applies in
                if applies && (takeoverLatched || nav.presentation == .takeover) { deskTakeover = true }
            }
        }
        .liScreen()
        .overlay(alignment: .top) { BannerView() }
        .onChange(of: router.homeRequest) { _, _ in handleHomeRequest() }
        .onAppear { applyPendingTab() }
    }

    /// D2 onboarding's `.plan` exit: open Plan once, then forget it.
    private func applyPendingTab() {
        let defaults = UserDefaults.standard
        guard let raw = defaults.string(forKey: Self.pendingTabKey) else { return }
        defaults.removeObject(forKey: Self.pendingTabKey)
        if raw == "plan", !takeoverLatched { tab = .plan }
    }

    // MARK: Takeover

    @ViewBuilder
    private func takeover(now: Date) -> some View {
        if D2AlarmSurfaces.useClassicTakeover {
            // Per-device fallback: the EXISTING v1.2 ringing Home, unchanged.
            let running = engine.isMorningRunning(now: now)
            HomeView()
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    if !running {
                        LIButton("Back to Today", icon: .sun, variant: .secondary) { leaveTakeover() }
                            .padding(.horizontal, LI.Space.s20)
                            .padding(.vertical, LI.Space.s8)
                            .background(LI.Colors.bg)
                    }
                }
        } else if deskTakeover && !alarmResultShowing && engine.activePhoneOccurrence(now: now) == nil && !engine.untrackedRinging {
            // Desk Lock only (no phone alarm ringing): the D2 Desk session. It runs the Desk
            // presence loop itself. Minimise stays off (`UIFlags.deskMinimise`).
            D2DeskSessionView(onMinimise: nil, onDone: { leaveTakeover() })
        } else {
            D2AlarmTakeoverView(onBackToToday: { backFromAlarm() },
                                openBedtimeUnlock: {
                                    // The hub closes itself first; present the unlock over the
                                    // takeover once that dismissal has finished.
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { takeoverBedtimeUnlock = true }
                                },
                                openReadiness: nil,
                                onHoldingResult: { alarmResultShowing = $0 })
                .sheet(isPresented: $takeoverBedtimeUnlock) {
                    D2BedtimeUnlockSheet { takeoverBedtimeUnlock = false }
                }
        }
    }

    private func enterTakeover() {
        closeEverything()
        takeoverLatched = true
        deskTakeover = D2EngineAdapter.deskTakeoverApplies(engine, now: Date())
    }

    /// The alarm takeover's result screens: on to the Desk session if one is running now
    /// ("Continue to Desk Lock"; it has its own exits and Back to Today), else back to Today.
    private func backFromAlarm() {
        alarmResultShowing = false
        if D2EngineAdapter.deskTakeoverApplies(engine, now: Date()) {
            deskTakeover = true
            takeoverLatched = true
        } else {
            leaveTakeover()
        }
    }

    private func leaveTakeover() {
        alarmResultShowing = false
        deskTakeover = false
        takeoverBedtimeUnlock = false
        takeoverLatched = false
        tab = .today
    }

    /// v1.2 parity (HomeView keeps Emergency disarm open on `homeRequest`): a deep link or Live
    /// Activity tap never closes an Emergency sheet mid-hold, nor Classic Home (HomeView handles
    /// the request itself and keeps its own Emergency disarm open).
    private func handleHomeRequest() {
        let keepSheet = sheet.map(Self.isEmergencySheet) ?? false
        if !keepSheet { sheet = nil }
        todayPath = []
        planPath = []
        progressPath = []
        tab = .today
    }

    static func isEmergencySheet(_ s: D2Sheet) -> Bool {
        switch s {
        case .emergencyHub, .emergencyDisarm, .bedtimeUnlock: return true
        default: return false
        }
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
                    TodayView(now: now, nav: nav,
                              routes: .shell(sheet: $sheet, path: $todayPath,
                                             openClassicHome: { showClassicHome = true }))
                        .navigationDestination(for: D2Route.self, destination: destination)
                }
            case .plan:
                NavigationStack(path: $planPath) {
                    PlanRootView(sheet: $sheet, path: $planPath)
                        .navigationDestination(for: D2Route.self, destination: destination)
                }
            case .progress:
                NavigationStack(path: $progressPath) {
                    D2ProgressView(now: now, path: $progressPath)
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
                // The cover hides the shell's banner overlay: engine banners (e.g. a failed I'M UP
                // pointing to Emergency disarm) must be visible here too.
                .overlay(alignment: .top) { BannerView() }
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
        case .settings: D2SettingsView()
        case .adherence: AdherenceView()
        case .attendance: AttendanceView()
        case .sleep(let group):
            D2SleepScreen(initialGroup: group, backTitle: tab == .plan ? "Plan" : "Today",
                          addAlarm: { sheet = .newSchedule },
                          editAlarm: { sheet = .editSchedule($0) },
                          openRecord: { appendToCurrentPath(.adherence) })
        case .alarm(let id): D2AlarmConfigView(scheduleID: id)
        }
    }

    @ViewBuilder
    private func sheetView(_ s: D2Sheet) -> some View {
        switch s {
        case .editSchedule(let schedule): ScheduleEditorView(schedule: schedule, isNew: false)
        case .newSchedule: ScheduleEditorView(schedule: .newDefault(), isNew: true)
        case .sleepTarget: SleepTargetSheet()
        case .reminders: RemindersSheet()
        case .readiness: NavigationStack { D2ReadinessListView() }
        // The v1.2 disarm screen, kept as a fallback route.
        case .emergencyDisarm: EmergencyDisarmView { sheet = nil }
        case .emergencyHub:
            D2EmergencyHubView(onOutcome: { r in sheet = (r == .paused) ? .alarmPaused : nil },
                               openBedtimeUnlock: { sheet = .bedtimeUnlock },
                               close: { sheet = nil })
        case .alarmPaused: D2AlarmPausedView(onBack: { sheet = nil })
        case .testAlarm: D2TestAlarmView { sheet = nil }
        case .audibleConsent: D2AudibleConsentView(source: .settings) { sheet = nil }
        case .armedDetail(let id):
            D2AlarmArmedDetailView(scheduleID: id, runTest: { sheet = .testAlarm }, close: { sheet = nil })
        case .bedtimeUnlock: D2BedtimeUnlockSheet { sheet = nil }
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
