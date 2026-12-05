// Settings (Figma: Settings 01 Settings 18:2496, 02 Vibration 18:2580, 04–06 Emergency disarm
// 18:3089 / 18:3139 / 18:3189), plus About (troubleshooting log, privacy, support, replay intro).
import SwiftUI
import Combine
import AlarmKit
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WatchChecks.storageKey) private var watchChecks = ""
    @State private var showVibration = false
    @State private var showReadiness = false
    @State private var showDisarm = false
    @AppStorage(UIFlags.direction2Key) private var direction2 = UIFlags.direction2Default
    @AppStorage(PhilosophyLibrary.enabledKey) private var dailyPhilosophy = PhilosophyLibrary.defaultEnabled

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                sequence
                readiness
                setup
                // v1.2: Sleep, Distraction blocking, Desk Lock (L10).
                CommitmentSettingsGroups()
                safety
                if direction2 { interface }
                help
                advanced
                Text("If WakeLock won't open, turn off Alarms for WakeLock in iOS Settings or delete the app.")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, WL.buttonMargin)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .navigationTitle("Settings")
        .navigationBarTitleDisplayMode(.large)
        .toolbarBackground(Color.bgBase, for: .navigationBar)
        .wlScreen()
        .sheet(isPresented: $showVibration) { VibrationView() }
        .sheet(isPresented: $showReadiness) { ReadinessView() }
        .sheet(isPresented: $showDisarm) {
            EmergencyDisarmView {
                showDisarm = false
                dismiss()
            }
        }
        .task { await engine.refreshNotificationStatus() }
    }

    // MARK: Groups

    private var sequence: some View {
        let s = engine.settings
        return SettingsGroup(title: "Sequence") {
            Button { showVibration = true } label: {
                SettingsRow(title: "Vibration", value: "\(WakeText.seconds(s.effectiveIntervalSeconds)) · \(s.durationMinutes) min")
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
                SettingsRow(title: "Mornings kept armed", value: WakeText.mornings(s.effectiveArmAhead),
                            trailingSymbol: "chevron.up.chevron.down")
            }
            .accessibilityLabel("Mornings kept armed")
            .accessibilityValue(WakeText.mornings(s.effectiveArmAhead))
            if s.effectiveArmAhead < s.armAhead {
                Text("\(s.durationMinutes)-minute sequences: WakeLock keeps \(WakeText.mornings(s.effectiveArmAhead)) ready so iOS never holds more than \(SequenceSettings.maxPendingAlarms) alarms. Opening WakeLock, I'M UP and background refresh arm the next.")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.bgRaised)
            }
        }
    }

    private var readiness: some View {
        SettingsGroup(title: "Readiness") {
            Button { showReadiness = true } label: {
                SettingsRow(title: "Readiness", value: readinessText.text, valueColor: readinessText.color)
            }
            .buttonStyle(.plain)
            Button {
                Task { await engine.runQuickTest() }
                dismiss()
            } label: {
                SettingsRow(title: "Test alarm", value: "about 1 min")
            }
            .buttonStyle(.plain)
            .accessibilityHint("Arms 12 silent pulses starting in 15 seconds, then returns to Home so you can end them with I'M UP.")
        }
    }

    private var setup: some View {
        let watchDone = WatchChecks.allRequiredDone(watchChecks)
        return SettingsGroup(title: "Setup") {
            Button {
                if engine.authorization == .notDetermined {
                    Task { await engine.requestAlarmsPermission() }
                } else {
                    WL.openSystemSettings()
                }
            } label: {
                SettingsRow(title: "Alarms", value: WakeText.alarmsPermission(engine.authorization),
                            valueColor: engine.authorization == .denied ? .statusCritical : .textSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(verbatim: engine.authorization == .notDetermined ? "Asks iOS for permission." : "Opens WakeLock in the Settings app."))
            Button {
                if engine.notificationStatus == .notDetermined {
                    Task { await engine.requestNotificationPermission() }
                } else {
                    WL.openSystemSettings()
                }
            } label: {
                SettingsRow(title: "Notifications", value: WakeText.notifications(engine.notificationStatus),
                            valueColor: engine.notificationStatus == .denied ? .statusWarning : .textSecondary)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(verbatim: engine.notificationStatus == .notDetermined ? "Asks iOS for permission." : "Opens WakeLock in the Settings app."))
            NavigationLink { WatchNotReadyView() } label: {
                SettingsRow(title: "Apple Watch setup", value: watchDone ? "Checked" : "Check",
                            valueColor: watchDone ? .textSecondary : .statusWarning)
            }
            .buttonStyle(.plain)
        }
    }

    private var safety: some View {
        SettingsGroup {
            if engine.paused {
                Button { Task { await engine.resumeArming() } } label: {
                    SettingsRow(title: "Resume arming", titleColor: .ember, showsChevron: false)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Arming is paused by Emergency disarm. This arms your alarms again.")
            }
            Button { showDisarm = true } label: {
                SettingsRow(title: "Emergency disarm", titleColor: .statusCritical, showsChevron: false)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Explains what happens, then asks you to hold to confirm.")
            NavigationLink { AboutView() } label: {
                SettingsRow(title: "About WakeLock", value: Bundle.main.shortVersion)
            }
            .buttonStyle(.plain)
        }
    }

    /// L11: developer / device tests (TESTING.md C1, C2 …: Settings › Advanced › Device tests).
    private var advanced: some View {
        SettingsGroup(title: "Advanced") {
            NavigationLink { CommitmentTestsScreen() } label: {
                SettingsRow(title: "Device tests")
            }
            .buttonStyle(.plain)
            // Direction 2 (feature/d2-ui): switch between the new Today / Plan / Progress shell and
            // the v1.2 Home for fallback and comparison (UIFlags.direction2).
            SettingsToggleRow(title: "Direction 2 interface", isOn: $direction2)
        }
    }

    /// Owner decision #6: daily philosophy is ON by default, one tap hides it on Today, and this
    /// turns it back on. Only the Direction 2 Today shows it.
    private var interface: some View {
        SettingsGroup(title: "Today") {
            SettingsToggleRow(title: "Daily philosophy", isOn: $dailyPhilosophy)
        }
    }

    private var help: some View {
        SettingsGroup(title: "Help") {
            AppLinkRows()
        }
    }

    // MARK: Helpers

    private var readinessText: (text: String, color: Color) {
        let now = Date()
        if let p = engine.progress { return ("Arming · \(p.done)/\(p.total)", Color.statusWarning) }
        if engine.paused { return ("Paused", Color.textSecondary) }
        guard engine.authorization == .authorized else { return ("Not ready", Color.statusCritical) }
        guard let next = engine.nextOccurrence(now: now) else { return ("No alarm", Color.textSecondary) }
        let h = engine.health(next, now: now)
        if h.isComplete { return ("Ready", Color.textSecondary) }
        return (h.isMissing ? "Not armed" : "Partly armed", h.isMissing ? Color.statusCritical : Color.statusWarning)
    }

    private var armAheadBinding: Binding<Int> {
        Binding(get: { engine.settings.armAhead },
                set: { var s = engine.settings; s.armAhead = $0; engine.updateSettings(s) })
    }
}

/// A settings row with a switch (same look as `SettingsRow`).
struct SettingsToggleRow: View {
    let title: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) {
            Text(title).font(.body).foregroundStyle(Color.textPrimary)
        }
        .tint(Color.statusArmed)
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Color.bgRaised)
    }
}

// MARK: - Settings 02 · Vibration

struct VibrationView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var interval = 5
    @State private var duration = 15
    @State private var armAhead = 2
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Vibration",
                        leading: (title: "Cancel", action: { dismiss() }),
                        trailing: (title: "Done", action: { save() }))
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    preview.padding(.top, 16)
                    intervalPicker.padding(.top, 32)
                    durationPicker.padding(.top, 32)
                    notes.padding(.top, 28)
                }
                .padding(.horizontal, WL.margin)
                .padding(.bottom, 24)
            }
        }
        .wlSheet()
        .onAppear {
            guard !loaded else { return }
            interval = engine.settings.intervalSeconds
            duration = engine.settings.durationMinutes
            armAhead = engine.settings.armAhead
            loaded = true
        }
        .sensoryFeedback(.selection, trigger: interval)
        .sensoryFeedback(.selection, trigger: duration)
    }

    private var draft: SequenceSettings {
        SequenceSettings(intervalSeconds: interval, durationMinutes: duration, armAhead: armAhead)
    }

    /// Pulses in the first two minutes (or the whole sequence, if shorter), at the spacing
    /// actually used (widened automatically for long durations).
    private var previewPulses: Int { max(min(120, duration * 60) / max(draft.effectiveIntervalSeconds, 1), 1) }

    private var preview: some View {
        VStack(alignment: .leading, spacing: 10) {
            Eyebrow(text: "Preview · first 2 min")
            CombView(style: .armed, tickCount: previewPulses + 1, height: 34)
            CombLabels(start: "0:00", caption: "\(previewPulses) pulses in 2 min", end: "2:00")
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview: \(previewPulses) pulses in the first 2 minutes")
    }

    private var intervalPicker: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Interval")
            FlowLayout(spacing: 8) {
                ForEach(SequenceSettings.intervalOptions, id: \.self) { option in
                    SegmentButton(title: WakeText.seconds(option), selected: option == interval,
                                  accessibilityText: "Every \(WakeText.seconds(option))") {
                        interval = option
                    }
                }
            }
        }
    }

    private var durationPicker: some View {
        let options = SequenceSettings.durationOptions
        let index = Binding<Double>(
            get: { Double(options.firstIndex(of: duration) ?? options.count - 1) },
            set: { duration = options[min(max(Int($0.rounded()), 0), options.count - 1)] })
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Eyebrow(text: "Duration")
                Spacer()
                Text("\(duration) min")
                    .font(.headline)
                    .monospacedDigit()
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityHidden(true)
            }
            Slider(value: index, in: 0...Double(max(options.count - 1, 1)), step: 1)
                .tint(Color.textPrimary)
                .accessibilityLabel("Duration")
                .accessibilityValue("\(duration) minutes")
            HStack {
                Text("\(options.first ?? 5) min")
                Spacer()
                Text("\(options.last ?? 30) min")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(Color.textTertiary)
            .accessibilityHidden(true)
        }
    }

    private var notes: some View {
        let ends: String
        if let next = engine.nextOccurrence(now: Date()) {
            ends = "Ends at \(ClockFormat.short(next.start.addingTimeInterval(TimeInterval(duration * 60)))) unless you're up sooner."
        } else {
            ends = "Ends \(duration) min after your alarm unless you're up sooner."
        }
        return VStack(alignment: .leading, spacing: 8) {
            Text("\(draft.alarmCount) pulses. \(ends)")
                .font(.subheadline)
                .foregroundStyle(Color.textSecondary)
            if draft.isIntervalWidened {
                // Budget model (AlarmLimits): one sequence never exceeds the per-sequence cap.
                Text("At \(duration) min, pulses come every \(WakeText.seconds(draft.effectiveIntervalSeconds)) instead of \(WakeText.seconds(interval)), so one morning stays within \(SequenceSettings.maxAlarmsPerSequence) alarms.")
                    .font(.footnote)
                    .foregroundStyle(Color.statusWarning)
            }
            if draft.effectiveArmAhead < armAhead {
                Text("WakeLock keeps \(WakeText.mornings(draft.effectiveArmAhead)) ready at this length (at most \(SequenceSettings.maxPendingAlarms) alarms in iOS); the next is armed when you open WakeLock, press I'M UP, or in the background.")
                    .font(.footnote)
                    .foregroundStyle(Color.statusWarning)
            }
            if draft.effectiveIntervalSeconds == SequenceSettings.minimumInterval {
                Text("At \(interval) s the pulses stack on Apple Watch into one continuous vibration, so stopping one there doesn't end the morning.")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
            } else {
                Text("Longer gaps are gentler, but each pulse you stop on the Watch buys \(WakeText.seconds(interval)) of quiet.")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
            }
            Text("Tip: turn on Prominent Haptic on your Watch for stronger pulses.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
            Text("These settings apply to every alarm. WakeLock keeps \(WakeText.mornings(draft.effectiveArmAhead)) ready ahead; opening the app refreshes them.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    private func save() {
        var s = engine.settings
        s.intervalSeconds = interval
        s.durationMinutes = duration
        s.armAhead = armAhead
        engine.updateSettings(s)
        dismiss()
    }
}

// MARK: - Settings 04–06 · Emergency disarm

struct EmergencyDisarmView: View {
    let onBackHome: () -> Void
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var disarmedAt: Date?
    @State private var cleared = 0
    @State private var working = false

    /// Three seconds (Figma, DESIGN.md): long enough not to happen by accident, short enough for
    /// a real emergency. The helper text under the button says "Hold for 3 seconds".
    private let holdSeconds: Double = HoldPurpose.emergency.seconds

    init(onBackHome: @escaping () -> Void) {
        self.onBackHome = onBackHome
    }

    var body: some View {
        ZStack {
            if let at = disarmedAt {
                disarmed(at: at)
                    .transition(.opacity)
            } else {
                confirm
                    .transition(.opacity)
            }
        }
        .wlSheet()
        .interactiveDismissDisabled(working)
        .overlay(alignment: .top) { BannerView() }
    }

    private var armedMornings: Int { engine.horizon.filter { $0.end > Date() }.count }

    private var confirm: some View {
        let next = engine.nextOccurrence(now: Date())
        let mornings = armedMornings
        let scope = mornings > 0
            ? "removes the pulses scheduled for the next \(WakeText.mornings(mornings))"
            : "removes every WakeLock alarm"
        return ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GlyphCircle(icon: "hand.raised.fill", tint: .statusCritical, filled: true)
                    .padding(.top, 40)
                ScreenTitle(text: "Emergency disarm").padding(.top, 16)
                Text("This \(scope) and pauses arming. WakeLock won't wake you until you resume arming.")
                    .font(.body)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                VStack(alignment: .leading, spacing: 12) {
                    IconLine(icon: "xmark", text: next.map { "Nothing pulses \(WakeText.dayTime($0.start))" } ?? "Nothing pulses until you resume")
                    IconLine(icon: "checkmark", text: "Your alarms are kept, just not armed")
                    IconLine(icon: "arrow.triangle.2.circlepath", text: "Resume arming to lock in again")
                }
                .padding(.top, 20)
            }
            .padding(.horizontal, WL.margin)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                HoldToConfirm(title: "Hold to disarm", duration: holdSeconds, confirmationTitle: "Emergency disarm?",
                              confirmationMessage: "Removes every WakeLock alarm and pauses arming until you resume.") { disarm() }
                    .disabled(working)
                Button("Keep my alarms") { dismiss() }
                    .buttonStyle(WLButtonStyle(kind: .outline))
                    .disabled(working)
            }
            .padding(.horizontal, WL.buttonMargin)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(Color.bgBase)
        }
    }

    private func disarmed(at: Date) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HeaderStatus(state: .off)
                    .frame(minHeight: 44, alignment: .leading)
                    .padding(.top, 12)
                GlyphCircle(icon: "lock.open", tint: .textSecondary)
                    .padding(.top, 72)
                HeroText(text: "Disarmed.", size: 48, weight: .light)
                    .padding(.top, 16)
                    .accessibilityAddTraits(.isHeader)
                Text("No WakeLock alarm will ring and nothing is scheduled. Your alarms are saved; arming stays paused until you resume it.")
                    .font(.body)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                Text("Disarmed at \(ClockFormat.short(at)) · \(WakeText.mornings(cleared)) cleared")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
                    .padding(.top, 16)
            }
            .padding(.horizontal, WL.margin)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 12) {
                Button { resume() } label: {
                    if working {
                        ProgressView().tint(Color.textPrimary)
                    } else {
                        Text("Resume arming")
                    }
                }
                .buttonStyle(WLButtonStyle(kind: .outline))
                .disabled(working)
                .accessibilityHint("Arms your alarms again and returns to Home.")
                Button("Back to Home") { onBackHome() }
                    .buttonStyle(WLButtonStyle(kind: .secondary))
                    .disabled(working)
            }
            .padding(.horizontal, WL.buttonMargin)
            .padding(.top, 12)
            .padding(.bottom, 8)
            .background(Color.bgBase)
        }
    }

    private func disarm() {
        guard !working else { return }
        working = true
        let mornings = armedMornings
        Task {
            await engine.emergencyDisarm()
            cleared = mornings
            working = false
            withAnimation(reduceMotion ? nil : Animation.easeOut(duration: 0.35)) { disarmedAt = Date() }
        }
    }

    private func resume() {
        guard !working else { return }
        working = true
        Task {
            await engine.resumeArming()
            working = false
            onBackHome()
        }
    }
}

// MARK: - About & Advanced

struct AboutView: View {
    @AppStorage("onboarded") private var onboarded = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: "lock").foregroundStyle(Color.ember)
                        Text("WAKELOCK").font(.subheadline.weight(.semibold)).tracking(3)
                            .foregroundStyle(Color.textPrimary)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("WakeLock")
                    Text("Version \(Bundle.main.shortVersion) (\(Bundle.main.buildNumber))")
                        .font(.footnote)
                        .foregroundStyle(Color.textTertiary)
                    Text("Wake up. Not your partner. Silent pulses on your Apple Watch; the morning ends when you hold I'M UP on your iPhone for 5 seconds.")
                        .font(.subheadline)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 6)
                }
                .padding(.horizontal, 4)

                SettingsGroup(title: "Help") {
                    AppLinkRows()
                }

                SettingsGroup(title: "Advanced") {
                    NavigationLink { DiagnosticsView() } label: {
                        SettingsRow(title: "Troubleshooting log")
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("A technical record for support.")
                }

                SettingsGroup {
                    Button { onboarded = false } label: {
                        SettingsRow(title: "Show introduction again", showsChevron: false)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, WL.buttonMargin)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .navigationTitle("About")
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(Color.bgBase, for: .navigationBar)
        .wlScreen()
    }
}

/// Support and Privacy Policy rows (App Review 5.1.1(i)), in Settings and in About.
struct AppLinkRows: View {
    var body: some View {
        Link(destination: AppLinks.support) {
            SettingsRow(title: "Support", trailingSymbol: "arrow.up.right")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the WakeLock support page in Safari.")
        Link(destination: AppLinks.privacy) {
            SettingsRow(title: "Privacy Policy", trailingSymbol: "arrow.up.right")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Opens the privacy policy in Safari.")
    }
}

/// The troubleshooting log (About › Advanced): state and the on-device log, for support.
struct DiagnosticsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var text = ""

    var body: some View {
        List {
            Section {
                Text("A technical record for support. It never leaves your iPhone unless you share it.")
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
            }
            .listRowBackground(Color.bgRaised)
            Section("State") {
                LabeledContent("Alarms in iOS", value: "\(engine.systemAlarms.count)")
                LabeledContent("Tracked by WakeLock", value: "\(engine.ledger.allIDs.count)")
                LabeledContent("Armed mornings", value: "\(engine.horizon.filter { $0.end > Date() }.count)")
                LabeledContent("iOS alarm limit", value: engine.learnedCapacity.map { "\($0) (learned)" } ?? "not reached")
                LabeledContent("Last check", value: engine.lastReconcile?.formatted(date: .omitted, time: .standard) ?? "–")
                Text(engine.lastReconcileSummary).font(.footnote).foregroundStyle(.secondary)
                LabeledContent("Time zone", value: TimeZone.current.identifier)
                LabeledContent("Low Power Mode", value: ProcessInfo.processInfo.isLowPowerModeEnabled ? "on" : "off")
                LabeledContent("Version", value: "\(Bundle.main.shortVersion) (\(Bundle.main.buildNumber))")
            }
            .listRowBackground(Color.bgRaised)
            Section("Log") {
                Text(text.isEmpty ? "(empty)" : text)
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
            }
            .listRowBackground(Color.bgRaised)
        }
        .scrollContentBackground(.hidden)
        .background(Color.bgBase.ignoresSafeArea())
        .preferredColorScheme(.dark)
        .navigationTitle("Troubleshooting log")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: DiagnosticLog.shared.url)
                Button("Clear") { DiagnosticLog.shared.clear(); reload() }
            }
        }
        .onAppear(perform: reload)
        // A ringing morning logs every few seconds: re-read at most twice a second.
        .onReceive(NotificationCenter.default.publisher(for: .wakeLockLogChanged)
            .debounce(for: .milliseconds(500), scheduler: RunLoop.main)) { _ in reload() }
    }

    private func reload() {
        // Newest first, last ~400 lines, so the view stays fast with large logs.
        let lines = DiagnosticLog.shared.read().split(separator: "\n", omittingEmptySubsequences: true)
        text = lines.suffix(400).reversed().joined(separator: "\n")
    }
}
