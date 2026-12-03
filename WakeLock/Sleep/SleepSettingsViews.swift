// Settings sections for wind-down, Apple Health, Sleep Focus guidance and distraction blocking.
// Functional placeholders until the Figma designs are approved.
import SwiftUI
import FamilyControls

struct WindDownSection: View {
    @EnvironmentObject private var engine: AlarmEngine
    var body: some View {
        let wd = engine.windDown
        Section {
            Toggle("Wind-down reminders", isOn: Binding(get: { wd.enabled }, set: { var w = wd; w.enabled = $0; engine.setWindDown(w) }))
            if wd.enabled {
                ForEach(Array(wd.offsets.enumerated()), id: \.offset) { i, off in
                    Picker("Reminder \(i + 1)", selection: Binding(get: { off }, set: { var w = wd; w.offsets[i] = $0; engine.setWindDown(w) })) {
                        ForEach(WindDownSettings.offsetOptions, id: \.self) { Text("\($0) min before").tag($0) }
                    }
                }
                Toggle("At bedtime", isOn: Binding(get: { wd.atBedtime }, set: { var w = wd; w.atBedtime = $0; engine.setWindDown(w) }))
            }
            Toggle("Bedtime Live Activity", isOn: Binding(get: { engine.bedtimeActivityEnabled },
                                                           set: { engine.bedtimeActivityEnabled = $0; engine.objectWillChange.send() }))
            NavigationLink("Sleep Focus") { SleepFocusHelp() }
            NavigationLink("Permissions") { PermissionsView(showsDone: false) }
        } header: {
            Text("Wind-down")
        } footer: {
            Text(engine.hasSleepSchedule
                 ? "Quiet notifications before each bedtime in your sleep schedule. The Live Activity shows a bedtime countdown on the Lock Screen from 90 min before; open WakeLock (e.g. tap a wind-down reminder) to start it."
                 : "Add a sleep schedule to a wake-up alarm (edit it → Sleep schedule) to get wind-down reminders.")
        }
    }
}

struct SleepFocusHelp: View {
    var body: some View {
        List {
            Section {
                Text("Apple doesn't let apps turn Focus modes on or off, so WakeLock can't switch on Sleep Focus by itself, and WakeLock's bedtime is not Sleep Focus.")
            }
            Section("Turn on Sleep Focus at bedtime") {
                Label("Option 1: Health → Browse → Sleep → Full Schedule, set the same times as WakeLock. iOS turns on Sleep Focus for you.", systemImage: "1.circle")
                Label("Option 2: Shortcuts → Automation → New → Time of Day (your bedtime) → action \"Set Focus: Sleep On\" → Run Immediately. Add a second one at wake-up to turn it off.", systemImage: "2.circle")
            }
            Section {
                Button("Open Shortcuts") { if let u = URL(string: "shortcuts://") { UIApplication.shared.open(u) } }
            }
        }
        .navigationTitle("Sleep Focus")
    }
}

struct HealthSection: View {
    @ObservedObject private var health = HealthSleep.shared
    var body: some View {
        Section {
            Toggle("Verify bedtime with Health", isOn: Binding(get: { health.isEnabled }, set: { on in Task { await health.setEnabled(on) } }))
                .disabled(!health.isAvailable && !health.isEnabled)
            if let e = health.lastError { Text(e).font(.caption).foregroundStyle(.red) }
        } header: {
            Text("Apple Health")
        } footer: {
            Text(health.isAvailable
                 ? "Reads in-bed and asleep times (from Apple Watch sleep tracking or Sleep Schedule) to check bedtime. No data means \"not verified\", never \"missed\"."
                 : "Needs the Health capability build (see BLOCKING.md). Until then bedtime uses your check-in.")
        }
    }
}

struct BlockingSection: View {
    @ObservedObject private var blocking = BlockingManager.shared
    @State private var picking = false
    @State private var unlockHold = false

    var body: some View {
        Section {
            if !blocking.isProvisioned {
                Label("Needs the Screen Time capability build. See BLOCKING.md.", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(.secondary)
            } else if !blocking.isAuthorized {
                Button("Allow Screen Time access") {
                    Task {
                        await blocking.requestAuthorization()
                        if blocking.isAuthorized && !blocking.hasSelection { picking = true }
                    }
                }
            } else {
                if !blocking.hasSelection {
                    Label("Pick the apps to block. Nothing is blocked until you do.", systemImage: "exclamationmark.circle.fill")
                        .font(.footnote).foregroundStyle(WL.accent)
                } else if !blocking.enabled {
                    Label("Block at bedtime is off, so nothing is blocked.", systemImage: "exclamationmark.circle.fill")
                        .font(.footnote).foregroundStyle(WL.accent)
                }
                Toggle("Block at bedtime", isOn: Binding(get: { blocking.enabled }, set: { blocking.setEnabled($0) }))
                Button {
                    picking = true
                } label: {
                    LabeledContent("Apps & categories",
                                   value: "\(blocking.selection.applicationTokens.count) apps, \(blocking.selection.categoryTokens.count) categories")
                }
                if blocking.enabled { LabeledContent("Bedtime windows scheduled", value: "\(blocking.monitored)") }
                if blocking.isShieldingNow {
                    Button("Emergency unlock (hold)", role: .destructive) {}
                        .simultaneousGesture(LongPressGesture(minimumDuration: 3).onEnded { _ in blocking.emergencyUnlock() })
                }
            }
            if let e = blocking.lastError { Text(e).font(.caption).foregroundStyle(.red) }
        } header: {
            Text("Distraction blocking")
        } footer: {
            Text("From bedtime until wake-up, the apps you pick open to a Screen Time shield. Only what you pick is blocked: Phone, emergency calls and anything you leave unselected stay open. Emergency unlock (hold 3 s) lifts it until wake-up and records the bedtime as overridden. You can always remove access in Settings → Screen Time.")
        }
        .onAppear { blocking.refreshAuthorization() }
        .familyActivityPicker(isPresented: $picking, selection: Binding(get: { blocking.selection }, set: { blocking.saveSelection($0) }))
    }
}

// MARK: - Permissions ("Set up WakeLock")

import ActivityKit
import UserNotifications

/// One place to grant everything WakeLock uses. Shown once after an update when something is
/// missing, and from Settings → Permissions. Live Activities have no request API, so that row
/// opens iOS Settings.
struct PermissionsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var phase
    @State private var notifications: UNAuthorizationStatus = .notDetermined
    @State private var liveActivities = ActivityAuthorizationInfo().areActivitiesEnabled
    @State private var picking = false
    var showsDone = true

    static let seenKey = "permissionsSheetSeen.v1.2.1"

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Set up WakeLock").font(.system(size: 30, weight: .bold)).padding(.top, 8)
                Text("Allow these so alarms, bedtime reminders and blocking work. You can change them later in Settings.")
                    .font(.subheadline).foregroundStyle(.secondary)

                row(icon: "alarm.fill", title: "Alarms", detail: "Silent wake-up sequences that ring through Focus.",
                    state: engine.authorization == .authorized ? .granted : (engine.authorization == .notDetermined ? .ask : .settings)) {
                    if engine.authorization == .notDetermined { Task { await engine.reconcile(reason: "permissions sheet") } } else { openSettings() }
                }
                row(icon: "bell.badge.fill", title: "Notifications", detail: "Quiet wind-down reminders before bedtime.",
                    state: notifications == .authorized || notifications == .provisional ? .granted : (notifications == .notDetermined ? .ask : .settings)) {
                    if notifications == .notDetermined {
                        Task {
                            _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
                            await refresh()
                            await engine.refreshSleep()
                        }
                    } else { openSettings() }
                }
                row(icon: "moon.circle.fill", title: "Live Activities", detail: "Bedtime countdown on the Lock Screen and Dynamic Island.",
                    state: liveActivities ? .granted : .settings) { openSettings() }
                row(icon: "hourglass", title: "Screen Time", detail: screenTimeDetail, state: screenTimeState) {
                    if blocking.isAuthorized {
                        picking = true
                    } else {
                        Task {
                            await blocking.requestAuthorization()
                            if blocking.isAuthorized && !blocking.hasSelection { picking = true }
                        }
                    }
                }
                .familyActivityPicker(isPresented: $picking, selection: Binding(get: { blocking.selection }, set: { blocking.saveSelection($0) }))
                if !blocking.isProvisioned {
                    Text("Screen Time needs a one-time setup on your Mac first: sign in to Xcode with your Apple ID and rebuild (see BLOCKING.md). Everything else works now.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                if let e = blocking.lastError, blocking.isProvisioned { Text(e).font(.footnote).foregroundStyle(WL.missed) }

                if showsDone {
                    Button { dismiss() } label: {
                        Text("Done").font(.headline).foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 54)
                            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WL.accent))
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.top, 8)
                }
            }
            .padding(20)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .task { await refresh() }
        .onChange(of: phase) { _, p in if p == .active { Task { await refresh() } } }
        .onDisappear { UserDefaults.standard.set(true, forKey: Self.seenKey) }
    }

    private enum RowState { case granted, ask, settings, choose, unavailable }

    private var screenTimeState: RowState {
        if !blocking.isProvisioned { return .unavailable }
        if !blocking.isAuthorized { return .ask }
        return blocking.hasSelection && blocking.enabled ? .granted : .choose
    }

    private var screenTimeDetail: String {
        guard blocking.isProvisioned, blocking.isAuthorized else { return "Blocks the apps you choose between bedtime and wake-up." }
        let s = blocking.selection
        if !blocking.hasSelection { return "Access allowed. Now pick the apps to block." }
        let picked = "\(s.applicationTokens.count) apps, \(s.categoryTokens.count) categories"
        return blocking.enabled ? "\(picked) blocked at bedtime." : "\(picked) picked, but Block at bedtime is off in Settings."
    }

    private func row(icon: String, title: String, detail: String, state: RowState, action: @escaping () -> Void) -> some View {
        HStack(spacing: 14) {
            Image(systemName: icon).font(.title3).foregroundStyle(WL.accent)
                .frame(width: 40, height: 40)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(WL.accent.opacity(0.15)))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline)
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            switch state {
            case .granted:
                Image(systemName: "checkmark.circle.fill").font(.title2).foregroundStyle(WL.success)
                    .accessibilityLabel("Allowed")
            case .ask, .settings, .choose:
                Button(state == .ask ? "Allow" : state == .choose ? "Choose apps" : "Settings", action: action)
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderedProminent).tint(WL.accent).buttonBorderShape(.capsule)
            case .unavailable:
                Text("Setup needed").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).fill(WL.surface))
    }

    private func refresh() async {
        notifications = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        liveActivities = ActivityAuthorizationInfo().areActivitiesEnabled
        blocking.refreshAuthorization()
    }

    private func openSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }

    /// Whether to show the sheet automatically: once per version, only if something is missing.
    static func shouldAutoShow(engine: AlarmEngine) async -> Bool {
        guard !UserDefaults.standard.bool(forKey: seenKey) else { return false }
        let n = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        let blocking = await BlockingManager.shared
        let screenTimeMissing = await blocking.needsSetup
        return await engine.authorization != .authorized || n == .notDetermined
            || !ActivityAuthorizationInfo().areActivitiesEnabled || screenTimeMissing
    }
}
