// Direction 2 · Settings sub-pages (all pushed inside the Settings stack, tab bar stays hidden):
//  - Alarm defaults: Vibration (existing VibrationView sheet) + Mornings kept armed.
//  - Sleep defaults: Sleep target, Bedtime countdown, Sleep record, Apple Health, Sleep Focus.
//  - Help & privacy: Support, Privacy Policy.
//  - About (S1 "Version · Diagnostics"): version, Troubleshooting log (diagnostics behind About),
//    Show introduction again, "Direction 2 interface", and — DEBUG builds only — Device tests.
//  - Subscription (S2 54:6995), shown only when `SubscriptionStore.isActive`.
// Existing screens are reused as they are (Signature styling inside; restyling them is out of
// scope and would risk their behaviour).
import SwiftUI
import StoreKit

// MARK: - Alarm defaults

struct D2AlarmDefaultsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var showVibration = false

    var body: some View {
        let s = engine.settings
        MorePageScroll {
            MoreGroup("Every alarm") {
                Button { showVibration = true } label: {
                    MoreRow(title: "Vibration", value: "\(WakeText.seconds(s.effectiveIntervalSeconds)) · \(s.durationMinutes) min")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Interval and duration.")
                Menu {
                    Picker("Mornings kept armed", selection: armAheadBinding) {
                        ForEach(SequenceSettings.armAheadOptions, id: \.self) { n in
                            Text(WakeText.mornings(n)).tag(n)
                        }
                    }
                } label: {
                    MoreRow(title: "Mornings kept armed", value: WakeText.mornings(s.effectiveArmAhead),
                            trailingSymbol: "chevron.up.chevron.down", divider: false)
                }
                .accessibilityLabel("Mornings kept armed")
                .accessibilityValue(WakeText.mornings(s.effectiveArmAhead))
            }
            if s.effectiveArmAhead < s.armAhead {
                MoreNote(text: "\(s.durationMinutes)-minute sequences: WakeLock keeps \(WakeText.mornings(s.effectiveArmAhead)) ready so iOS never holds more than \(SequenceSettings.maxPendingAlarms) alarms. Opening WakeLock, I'M UP and background refresh arm the next.")
            }
            MoreNote(text: "Pulses every \(WakeText.seconds(s.effectiveIntervalSeconds)) for up to \(s.durationMinutes) min. If you don't hold I'M UP, the morning is recorded as missed.")
        }
        .morePage("Alarm")
        .sheet(isPresented: $showVibration) { VibrationView() }
    }

    private var armAheadBinding: Binding<Int> {
        Binding(get: { engine.settings.armAhead },
                set: { var s = engine.settings; s.armAhead = $0; engine.updateSettings(s) })
    }
}

// MARK: - Sleep defaults

struct D2SleepDefaultsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var health = HealthSleep.shared
    @ObservedObject private var countdown = BedtimeActivityController.shared
    @State private var showTarget = false
    @State private var showReminders = false

    var body: some View {
        MorePageScroll {
            MoreGroup("Sleep") {
                Button { showTarget = true } label: {
                    MoreRow(title: "Sleep target", value: SleepPlan.compact(minutes: engine.sleepTarget.minutes))
                }
                .buttonStyle(.plain)
                Button { showReminders = true } label: {
                    MoreRow(title: "Bedtime countdown",
                            value: countdown.userEnabled ? (countdown.systemAllowed ? "On" : "Live Activities off") : "Off")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Lock Screen and Dynamic Island countdown to bedtime.")
                NavigationLink { AdherenceView() } label: {
                    MoreRow(title: "Sleep record", value: streaks)
                }
                .buttonStyle(.plain)
                NavigationLink { HealthScreen() } label: {
                    MoreRow(title: "Apple Health", value: health.isEnabled ? "On" : "Off")
                }
                .buttonStyle(.plain)
                NavigationLink { SleepFocusHelp() } label: {
                    MoreRow(title: "Sleep Focus", divider: false)
                }
                .buttonStyle(.plain)
            }
            MoreNote(text: "Bedtime is a scheduled sleep opportunity. It shows as kept only when you check in or Apple Health confirms it.")
        }
        .morePage("Sleep")
        .sheet(isPresented: $showTarget) { SleepTargetSheet() }
        .sheet(isPresented: $showReminders) { RemindersSheet() }
    }

    private var streaks: String {
        let cal = Calendar.autoupdatingCurrent
        let today = DayStamp(Date(), calendar: cal)
        let bed = Adherence.streaks(engine.attendance, category: .bedtime, today: today, calendar: cal).current
        let wake = Adherence.streaks(engine.attendance, category: .wake, today: today, calendar: cal).current
        return "Bed \(bed) · wake \(wake)"
    }
}

// MARK: - Help & privacy

struct D2HelpPrivacyView: View {
    var body: some View {
        MorePageScroll {
            MoreGroup("Help") {
                Link(destination: AppLinks.support) {
                    MoreRow(title: "Support", trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the WakeLock support page in Safari.")
                Link(destination: AppLinks.privacy) {
                    MoreRow(title: "Privacy Policy", trailingSymbol: "arrow.up.right", divider: false)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the privacy policy in Safari.")
            }
            MoreNote(text: "Phone and emergency calls always work. WakeLock never blocks them.")
        }
        .morePage("Help & privacy")
    }
}

// MARK: - About (diagnostics behind About)

struct D2AboutView: View {
    @AppStorage("onboarded") private var onboarded = false
    @AppStorage(UIFlags.direction2Key) private var direction2 = UIFlags.direction2Default
    @AppStorage(D2AlarmSurfaces.classicTakeoverKey) private var classicTakeover = false

    var body: some View {
        MorePageScroll {
            VStack(alignment: .leading, spacing: LI.Space.s8) {
                Text("WakeLock").liFont(.wordmark).foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Version \(Bundle.main.shortVersion) (\(Bundle.main.buildNumber))")
                    .liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                Text("Silent alarms on your iPhone that your Apple Watch can mirror. The morning ends when you hold I'M UP on your iPhone for 5 seconds.")
                    .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, LI.Space.s4)

            MoreGroup("Diagnostics") {
                NavigationLink { DiagnosticsView() } label: {
                    MoreRow(title: "Troubleshooting log", caption: "A technical record for support.", divider: false)
                }
                .buttonStyle(.plain)
            }

            MoreGroup("Interface") {
                // Direction 2 (feature/d2-ui): switch between the new shell and the v1.2 Home
                // (UIFlags.direction2), for fallback and comparison.
                MoreToggleRow(title: "Direction 2 interface", caption: "Off shows the previous Home.", isOn: $direction2)
                if direction2 {
                    // D2AlarmSurfaces.useClassicTakeover: the v1.2 ringing Home inside the D2 shell.
                    MoreToggleRow(title: "Classic ringing screen",
                                  caption: "Shows the previous ringing screen when an alarm rings.",
                                  isOn: $classicTakeover)
                }
                Button { onboarded = false } label: {
                    MoreRow(title: "Show introduction again", showsChevron: false, divider: false)
                }
                .buttonStyle(.plain)
            }

            #if DEBUG
            // NAVIGATION §0 rule 4: device tests and the alarm budget only in DEBUG builds.
            MoreGroup("Developer (debug builds)") {
                NavigationLink { CommitmentTestsScreen() } label: {
                    MoreRow(title: "Device tests", caption: "Escalation, Desk Lock, overlap, alarm budget, engine hooks.",
                            divider: false)
                }
                .buttonStyle(.plain)
            }
            #endif

            MoreNote(text: "If WakeLock won't open, turn off Alarms for WakeLock in iOS Settings or delete the app.")
        }
        .morePage("About")
    }
}

// MARK: - Subscription (S2), only when SubscriptionStore.isActive

struct D2SubscriptionRowLabel: View {
    @EnvironmentObject private var store: SubscriptionStore

    var body: some View {
        MoreRow(title: "Subscription", value: MoreSettings.subscriptionValue(store.access, enabled: SubscriptionStore.isActive),
                divider: false)
    }
}

struct D2SubscriptionView: View {
    @EnvironmentObject private var store: SubscriptionStore
    @State private var manage = false

    var body: some View {
        MorePageScroll {
            MoreGroup("Your plan") {
                MoreRow(title: "Plan", value: MoreSettings.subscriptionValue(store.access, enabled: SubscriptionStore.isActive),
                        showsChevron: false)
                Button { manage = true } label: {
                    MoreRow(title: "Manage in App Store", trailingSymbol: "arrow.up.right")
                }
                .buttonStyle(.plain)
                Button { Task { await store.restore() } } label: {
                    MoreRow(title: store.isPurchasing ? "Restoring…" : "Restore purchases", showsChevron: false, divider: false)
                }
                .buttonStyle(.plain)
                .disabled(store.isPurchasing)
            }
            if let e = store.errorMessage { MoreNote(text: e, tone: .warning) }
            if let n = store.notice { MoreNote(text: n) }
            MoreNote(text: MoreSettings.alwaysFreeLine)
            MoreNote(text: MoreSettings.cancelLine)
        }
        .morePage("Subscription")
        .manageSubscriptionsSheet(isPresented: $manage)
        .task { await store.refresh() }
    }
}
