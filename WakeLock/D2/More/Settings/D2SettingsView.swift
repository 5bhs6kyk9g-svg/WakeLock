// Direction 2 · Settings (D1 S1 54:6893; D2 reuses it per the shared-screens board 55:4961).
// Exactly five groups (NAVIGATION §0 rule 4, MoreSettings.Group): Account & subscription ·
// Commitment defaults · Permissions & readiness · Emergency & safety · About & help.
//
// Presentation: PUSHED from the gear (D2Route.settings). NavPolicy gives `.pushed` + tab bar
// hidden (DECISIONS #5); a ringing alarm still takes over (the shell closes the push).
//
// Every function of the v1.2 SettingsView and the CommitmentsPreview groups is kept; the map is
// in WakeLock/D2/More/README.md. Device tests are DEBUG-only (NAVIGATION: "tests DEBUG only").
import SwiftUI

struct D2SettingsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    @Environment(\.dismiss) private var dismiss
    @AppStorage(PhilosophyLibrary.enabledKey) private var dailyPhilosophy = PhilosophyLibrary.defaultEnabled
    @AppStorage(MoreSettings.guidanceEnabledKey) private var guidanceLines = MoreSettings.guidanceDefault
    @State private var showReminders = false
    @State private var showDisarm = false
    @State private var resuming = false

    /// Pushed from the gear on any tab: `path.append(.settings)`; destination `D2SettingsView()`.
    init() {}

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            MorePageScroll {
                account
                commitmentDefaults
                permissions(now: context.date)
                safety(now: context.date)
                about
            }
        }
        .morePage("Settings")
        .sheet(isPresented: $showReminders) { RemindersSheet() }
        .sheet(isPresented: $showDisarm) {
            EmergencyDisarmView {
                showDisarm = false
                dismiss()
            }
        }
        .task { await engine.refreshNotificationStatus() }
    }

    // MARK: 1 · Account & subscription

    @ViewBuilder
    private var account: some View {
        MoreGroup(MoreSettings.Group.account.title) {
            if SubscriptionStore.isActive {
                NavigationLink { D2SubscriptionView() } label: {
                    D2SubscriptionRowLabel()
                }
                .buttonStyle(.plain)
            } else {
                MoreRow(title: "Subscription",
                        value: MoreSettings.subscriptionValue(.none, enabled: false),
                        showsChevron: false, divider: false)
            }
        }
    }

    // MARK: 2 · Commitment defaults

    private var commitmentDefaults: some View {
        MoreGroup(MoreSettings.Group.commitmentDefaults.title) {
            NavigationLink { D2AlarmDefaultsView() } label: {
                MoreRow(title: "Alarm", value: alarmValue, icon: .alarm)
            }
            .buttonStyle(.plain)
            NavigationLink { D2SleepDefaultsView() } label: {
                MoreRow(title: "Sleep", value: SleepPlan.compact(minutes: engine.sleepTarget.minutes), icon: .moon)
            }
            .buttonStyle(.plain)
            Button { showReminders = true } label: {
                MoreRow(title: "Wind down", value: windDownValue, icon: .calendar)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Wind-down reminder, bedtime reminder and the bedtime countdown.")
            NavigationLink { BlockingPreviewScreen() } label: {
                MoreRow(title: "Blocking", value: blockingValue, icon: .shield)
            }
            .buttonStyle(.plain)
            NavigationLink { D2DeskSettingsView() } label: {
                MoreRow(title: "Desk Lock", value: engine.pairings.isEmpty ? "Not paired" : engine.pairings.map(\.macName).joined(separator: ", "),
                        icon: .desk)
            }
            .buttonStyle(.plain)
            if UIFlags.focusCommitments {
                NavigationLink { D2StrictnessDefaultView() } label: {
                    MoreRow(title: "Strictness", value: D2StrictnessDefault.current.title, icon: .lock)
                }
                .buttonStyle(.plain)
            }
            MoreToggleRow(title: "Daily philosophy", caption: "One line on Today in free time", isOn: $dailyPhilosophy)
            MoreToggleRow(title: "Guidance lines", caption: "Warnings about alarms always show", isOn: $guidanceLines,
                          divider: false)
        }
    }

    // MARK: 3 · Permissions & readiness

    private func permissions(now: Date) -> some View {
        let summary = MoreReadiness.summary(MoreReadiness.items(D2EngineAdapter.readinessInputs(engine, now: now)))
        return MoreGroup(MoreSettings.Group.permissionsReadiness.title) {
            NavigationLink { D2ReadinessListView() } label: {
                MoreRow(title: "Readiness", value: summary.text, valueTone: summary.isProblem ? .warning : .normal)
            }
            .buttonStyle(.plain)
            Button {
                Task { await engine.runQuickTest() }
                dismiss()
            } label: {
                MoreRow(title: "Test alarm", value: "1 min", divider: false)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Arms 12 silent pulses starting in 15 seconds, then returns so you can end them with I'M UP.")
        }
    }

    // MARK: 4 · Emergency & safety

    private func safety(now: Date) -> some View {
        MoreGroup(MoreSettings.Group.emergencySafety.title) {
            Button { showDisarm = true } label: {
                MoreRow(title: "Emergency", caption: MoreSettings.emergencySubtitle, titleTone: .critical,
                        icon: .emergency)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Explains what happens, then asks you to hold to confirm.")
            if engine.paused {
                Button {
                    guard !resuming else { return }
                    resuming = true
                    Task { await engine.resumeArming(); resuming = false }
                } label: {
                    MoreRow(title: resuming ? "Resuming…" : "Resume arming", value: "Paused", valueTone: .warning,
                            divider: false)
                }
                .buttonStyle(.plain)
                .disabled(resuming)
                .accessibilityHint("Arming is paused by Emergency disarm. This arms your alarms again.")
            } else {
                MoreRow(title: "Resume arming", value: armingValue(now: now), showsChevron: false, divider: false)
                    .accessibilityHint("Arming isn't paused.")
            }
        }
    }

    // MARK: 5 · About & help

    private var about: some View {
        MoreGroup(MoreSettings.Group.aboutHelp.title) {
            NavigationLink { D2HelpPrivacyView() } label: {
                MoreRow(title: "Help & privacy")
            }
            .buttonStyle(.plain)
            NavigationLink { D2AboutView() } label: {
                MoreRow(title: "About", value: "Version · Diagnostics", divider: false)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Values

    private var alarmValue: String {
        let s = engine.settings
        return "\(WakeText.seconds(s.effectiveIntervalSeconds)) · \(s.durationMinutes) min"
    }

    private var windDownValue: String {
        let wd = engine.windDown
        guard wd.enabled else { return "Off" }
        if wd.offsets.contains(where: { $0 > 0 }) { return "\(wd.windDownOffset) min before" }
        return wd.atBedtime ? "At bedtime" : "Off"
    }

    private var blockingValue: String {
        let b = blocking
        guard b.isProvisioned else { return "Needs approval" }
        if b.enabled && !b.isAuthorized { return "Off · access removed" }
        return b.enabled ? "On" : "Off"
    }

    private func armingValue(now: Date) -> String {
        switch D2EngineAdapter.alarm(engine, now: now) {
        case .armed: return "Armed"
        case .unverified: return "Not verified"
        case .arming: return "Arming"
        case .notArmed: return "Not armed"
        case .paused: return "Paused"
        case .permissionDenied: return "Alarms off"
        case .permissionNotAsked: return "Not allowed"
        case .noAlarms: return "No alarm"
        }
    }
}

// MARK: - Strictness default (only with UIFlags.focusCommitments)

/// Default strictness for new focus commitments. Behind `UIFlags.focusCommitments` (OFF): there is
/// no focus commitment engine yet, so the value is only stored.
enum D2StrictnessDefault {
    static let key = "d2.defaultStrictness"
    static var current: Strictness {
        Strictness(rawValue: UserDefaults.standard.string(forKey: key) ?? "") ?? .committed
    }
}

struct D2StrictnessDefaultView: View {
    @AppStorage(D2StrictnessDefault.key) private var raw = Strictness.committed.rawValue

    var body: some View {
        MorePageScroll {
            MoreGroup("Default for new commitments") {
                ForEach(Array(Strictness.allCases.enumerated()), id: \.element) { i, s in
                    Button { raw = s.rawValue } label: {
                        MoreRow(title: s.title, caption: MoreFocusExit.explanation(for: s), showsChevron: false,
                                trailingSymbol: raw == s.rawValue ? LIIcon.check.systemName : nil,
                                divider: i < Strictness.allCases.count - 1)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(raw == s.rawValue ? .isSelected : [])
                }
            }
            MoreNote(text: "Emergency is available at every level. It is recorded as an override.")
        }
        .morePage("Strictness")
    }
}
