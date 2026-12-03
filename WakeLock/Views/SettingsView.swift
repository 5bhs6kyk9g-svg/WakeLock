import SwiftUI
import AlarmKit
import UserNotifications

struct SettingsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDisarm = false
    @State private var confirmEscalationTest = false
    @State private var overlapStarting = false

    var body: some View {
        NavigationStack {
            Form {
                vibration
                upcoming
                sleep
                DeskSettingsSection()
                permissions
                safety
                advanced
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .overlay(alignment: .bottom) { BannerView() }
            .task { await engine.refreshNotificationStatus() }
        }
    }

    // MARK: Sections

    /// Figma 05 / 06A: wind-down and blocking each get their own screen.
    private var sleep: some View {
        Section {
            NavigationLink { WindDownView() } label: {
                hubRow("moon.fill", "Wind-down",
                       engine.windDown.enabled ? "Reminders on" + (engine.bedtimeActivityEnabled ? " · countdown" : "") : "Reminders off")
            }
            NavigationLink { BlockingView() } label: {
                hubRow("shield.fill", "Blocking", blockingSubtitle)
            }
            NavigationLink { PermissionsView(showsDone: false) } label: {
                hubRow("checkmark.shield.fill", "Permissions", "Alarms, notifications, Live Activities, Screen Time")
            }
        } header: {
            Text("Sleep")
        }
    }

    private var blockingSubtitle: String {
        let b = BlockingManager.shared
        if !b.isProvisioned { return "Not in this build" }
        if !b.isAuthorized { return "Needs Screen Time access" }
        if !b.hasSelection { return "No apps picked" }
        return b.isShieldingNow ? "Blocking now" : (b.enabled ? "On at bedtime" : "Off")
    }

    private func hubRow(_ icon: String, _ title: String, _ subtitle: String) -> some View {
        HStack(spacing: 12) {
            IconTile(system: icon)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .padding(.vertical, 2)
    }

    private var vibration: some View {
        Section {
            Picker("Every", selection: settingBinding(\.intervalSeconds)) {
                ForEach(SequenceSettings.intervalOptions, id: \.self) { Text(Self.seconds($0)).tag($0) }
            }
            Picker("For", selection: settingBinding(\.durationMinutes)) {
                ForEach(SequenceSettings.durationOptions, id: \.self) { Text("\($0) minutes").tag($0) }
            }
        } header: {
            Text("Vibration")
        } footer: {
            Text("\(engine.settings.alarmCount) silent alarms per wake-up. At 5 seconds they stack on Apple Watch into one continuous vibration, so stopping them there or on the lock screen doesn't end it. Only I'M UP does.")
        }
    }

    private var upcoming: some View {
        Section {
            let now = Date()
            let future = engine.horizon.filter { $0.end > now }
            if future.isEmpty && engine.beyondBudget.isEmpty {
                Text("Nothing scheduled").foregroundStyle(.secondary)
            }
            ForEach(future) { occ in
                let h = engine.health(occ, now: now)
                HStack {
                    Text(AlarmEngine.dayTime(occ.start, calendar: .autoupdatingCurrent))
                    Spacer()
                    if h.isComplete {
                        Label("\(h.present)", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
                    } else {
                        Label("\(h.present)/\(h.expected)", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
                    }
                }
                .font(.subheadline.monospacedDigit())
            }
            ForEach(engine.beyondBudget.prefix(3)) { occ in
                HStack {
                    Text(AlarmEngine.dayTime(occ.start, calendar: .autoupdatingCurrent))
                    Spacer()
                    Text("arms later").foregroundStyle(.secondary)
                }
                .font(.subheadline)
            }
            Picker("Keep armed ahead", selection: settingBinding(\.armAhead)) {
                ForEach(SequenceSettings.armAheadOptions, id: \.self) { Text($0 == 1 ? "1 morning" : "\($0) mornings").tag($0) }
            }
        } header: {
            Text("Upcoming")
        } footer: {
            Text("WakeLock keeps the next mornings fully armed in iOS. Every I'M UP tops them up, so you don't need to open it in the evening. If something isn't armed, you'll get a silent reminder the evening before.")
        }
    }

    private var permissions: some View {
        Section("Permissions") {
            HStack {
                Label("Alarms", systemImage: "alarm")
                Spacer()
                permissionText(engine.authorization == .authorized, AlarmEngine.name(engine.authorization))
            }
            HStack {
                Label("Reminders", systemImage: "bell.badge")
                Spacer()
                let ok = engine.notificationStatus == .authorized || engine.notificationStatus == .provisional
                permissionText(ok, ok ? "allowed" : (engine.notificationStatus == .denied ? "off" : "not asked yet"))
            }
            if engine.authorization != .authorized || engine.notificationStatus == .denied {
                Button("Open iOS Settings") {
                    if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                }
            }
        }
    }

    private var safety: some View {
        Section {
            if engine.paused {
                Button("Resume Arming") { Task { await engine.resumeArming() } }
            }
            Button("Emergency Disarm", role: .destructive) { confirmDisarm = true }
                .confirmationDialog("Remove every WakeLock alarm and pause arming?", isPresented: $confirmDisarm,
                                    titleVisibility: .visible) {
                    Button("Disarm Everything", role: .destructive) { Task { await engine.emergencyDisarm() } }
                }
        } header: {
            Text("Safety")
        } footer: {
            Text("If WakeLock ever won't open: Settings → WakeLock → turn off Alarms, or delete the app. Both remove every WakeLock alarm.")
        }
    }

    private var advanced: some View {
        Section("Advanced") {
            NavigationLink {
                SoundPicker()
            } label: {
                LabeledContent("Silent sound", value: engine.sound.label)
            }
            Button("Run Quick Test") { Task { await engine.runQuickTest() } }
            Button("Run Escalation Test (sound after 1 min)") { confirmEscalationTest = true }
                .confirmationDialog("This test plays an audible tone from 1 minute in until you press I'M UP.",
                                    isPresented: $confirmEscalationTest, titleVisibility: .visible) {
                    Button("Start escalation test") { Task { await engine.runQuickTest(audibleAfter: 60) } }
                }
            Button("Run Overlap Test (wake + Desk Lock)") {
                guard !overlapStarting else { return }
                overlapStarting = true
                Task {
                    defer { overlapStarting = false }
                    await engine.runQuickTest(desk: true, startIn: 25)
                    await engine.runQuickTest(startIn: 15)
                }
            }
            Button("Verify Alarms Now") { Task { await engine.verifyNow() } }
            NavigationLink("Diagnostics") { DiagnosticsView() }
        }
    }

    // MARK: Helpers

    private func settingBinding(_ path: WritableKeyPath<SequenceSettings, Int>) -> Binding<Int> {
        Binding(get: { engine.settings[keyPath: path] },
                set: { var s = engine.settings; s[keyPath: path] = $0; engine.updateSettings(s) })
    }

    private func permissionText(_ ok: Bool, _ text: String) -> some View {
        Text(text).foregroundStyle(ok ? Color.secondary : Color.red)
    }

    static func seconds(_ s: Int) -> String { s < 60 ? "\(s) seconds" : "\(s / 60) minute" }
}

private struct SoundPicker: View {
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        Form {
            Section {
                ForEach(SoundOption.allCases) { s in
                    Button {
                        engine.setSound(s)
                    } label: {
                        HStack {
                            Text(s.label).foregroundStyle(Color.primary)
                            Spacer()
                            if s == engine.sound { Image(systemName: "checkmark").foregroundStyle(.orange) }
                        }
                    }
                    .disabled(!s.isBundled)
                }
            } footer: {
                Text("Every option is silent or near-silent. There is no audible option, and WakeLock refuses to arm if the file is missing rather than fall back to the loud system sound. “Silent (recommended)” is the one verified on your iPhone and Watch.")
            }
        }
        .navigationTitle("Silent Sound")
    }
}

struct DiagnosticsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var text = ""

    var body: some View {
        List {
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
            Section("Log") {
                Text(text.isEmpty ? "(empty)" : text)
                    .font(.system(.caption2, design: .monospaced))
                    .textSelection(.enabled)
            }
        }
        .navigationTitle("Diagnostics")
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: DiagnosticLog.shared.url)
                Button("Clear") { DiagnosticLog.shared.clear(); reload() }
            }
        }
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .wakeLockLogChanged)) { _ in reload() }
    }

    private func reload() {
        // Newest first, last ~400 lines, so the view stays fast with large logs.
        let lines = DiagnosticLog.shared.read().split(separator: "\n", omittingEmptySubsequences: true)
        text = lines.suffix(400).reversed().joined(separator: "\n")
    }
}
