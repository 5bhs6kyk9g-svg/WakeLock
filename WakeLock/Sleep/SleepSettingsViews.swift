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

// MARK: - Figma 05 / 06 screens (moved here so the project file needn't change)

// MARK: - Shared pieces

/// Small rounded-square icon used on the leading edge of a card row (Figma: 32pt, accent at 25%).
struct IconTile: View {
    let system: String
    var tint: Color = WL.accent
    var body: some View {
        Image(systemName: system)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: 32, height: 32)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(tint.opacity(0.22)))
    }
}

/// Uppercase group label above a card, like the iOS grouped list header.
struct GroupLabel: View {
    let text: String
    var body: some View {
        Text(text.uppercased()).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            .padding(.leading, 4).padding(.top, 10)
    }
}

/// Footnote under a card.
struct GroupNote: View {
    let text: String
    var body: some View { Text(text).font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4) }
}

/// A rounded card holding rows separated by inset dividers.
struct RowCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        VStack(spacing: 0) { content }
            .background(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).fill(WL.surface))
    }
}

struct RowDivider: View {
    var inset: CGFloat = 16
    var body: some View { Divider().padding(.leading, inset) }
}

/// Screen scaffold: grouped background, large title, scrolling column.
struct SleepScreen<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                content
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 40)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(Color(.systemGroupedBackground).ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.large)
        .tint(WL.accent)
    }
}

private func timeText(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

extension AlarmEngine {
    /// The next bedtime window from any wake-up's sleep schedule (or the one running now).
    func sleepWindow(now: Date = Date()) -> Bedtime? {
        SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-12 * 3600), to: now.addingTimeInterval(8 * 86_400), calendar: calendar)
            .first { $0.wake > now }
    }

    /// "Every night", "Weekdays", "Mon, Wed" … for the wake-ups that carry a sleep schedule.
    var sleepDaysText: String {
        let days = Set(schedules.filter { $0.isEnabled && $0.bedtime != nil }.flatMap { $0.days })
        if days.count == 7 { return "every night" }
        let weekdays: Set<Weekday> = [.monday, .tuesday, .wednesday, .thursday, .friday]
        if days == weekdays { return "weeknights" }
        return Weekday.mondayFirst.filter { days.contains($0) }.map(\.shortName).joined(separator: ", ")
    }
}

// MARK: - 05 Wind-down

struct WindDownView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var health = HealthSleep.shared

    var body: some View {
        let wd = engine.windDown
        let bed = engine.sleepWindow()
        SleepScreen(title: "Wind-down") {
            // Bedtime summary card
            RowCard {
                HStack(spacing: 14) {
                    Image(systemName: "moon.fill").font(.system(size: 22, weight: .semibold)).foregroundStyle(WL.accent)
                        .frame(width: 52, height: 52)
                        .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(WL.accent.opacity(0.22)))
                    VStack(alignment: .leading, spacing: 3) {
                        if let b = bed {
                            Text("Bedtime \(timeText(b.bedtime))").font(.title3.weight(.semibold))
                            Text("\(engine.sleepDaysText.capitalizedFirst) · \(SleepPlan.describe(minutes: Int(b.wake.timeIntervalSince(b.bedtime) / 60))) until \(timeText(b.wake))")
                                .font(.subheadline).foregroundStyle(.secondary)
                        } else {
                            Text("No sleep schedule").font(.title3.weight(.semibold))
                            Text("Edit a wake-up alarm → Sleep schedule").font(.subheadline).foregroundStyle(.secondary)
                        }
                    }
                    Spacer(minLength: 0)
                }
                .padding(16)
            }
            .padding(.top, 4)

            // Reminders
            GroupLabel(text: "Reminders")
            RowCard {
                toggleRow("Wind-down reminders", isOn: wd.enabled) { var w = wd; w.enabled = $0; engine.setWindDown(w) }
                if wd.enabled {
                    ForEach(Array(wd.offsets.enumerated()), id: \.offset) { i, off in
                        RowDivider()
                        HStack {
                            Menu {
                                ForEach(WindDownSettings.offsetOptions, id: \.self) { o in
                                    Button("\(o) min before") { var w = wd; w.offsets[i] = o; engine.setWindDown(w) }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text("\(off) min before").foregroundStyle(Color.primary)
                                    Image(systemName: "chevron.up.chevron.down").font(.caption2).foregroundStyle(.tertiary)
                                }
                            }
                            Spacer()
                            if let b = bed { Text(timeText(b.bedtime.addingTimeInterval(-Double(off * 60)))).foregroundStyle(.secondary) }
                            Button { var w = wd; w.offsets.remove(at: i); engine.setWindDown(w) } label: {
                                Image(systemName: "minus.circle.fill").font(.title3).foregroundStyle(.secondary)
                            }
                            .buttonStyle(.plain).accessibilityLabel("Remove reminder")
                        }
                        .padding(.horizontal, 16).frame(minHeight: 54)
                    }
                    RowDivider()
                    toggleRow("At bedtime", trailing: bed.map { timeText($0.bedtime) }, isOn: wd.atBedtime) { var w = wd; w.atBedtime = $0; engine.setWindDown(w) }
                    if wd.offsets.count < 3 {
                        RowDivider()
                        Menu {
                            ForEach(WindDownSettings.offsetOptions.filter { !wd.offsets.contains($0) }, id: \.self) { o in
                                Button("\(o) min before") { var w = wd; w.offsets.append(o); w.offsets.sort(by: >); engine.setWindDown(w) }
                            }
                        } label: {
                            Text("Add reminder").foregroundStyle(WL.accent).frame(maxWidth: .infinity, minHeight: 50, alignment: .leading)
                        }
                        .padding(.horizontal, 16)
                    }
                }
            }
            GroupNote(text: "Quiet notifications. No sound.")

            // Lock Screen
            GroupLabel(text: "Lock Screen")
            RowCard {
                toggleRow("Bedtime countdown", icon: "moon.circle.fill", isOn: engine.bedtimeActivityEnabled) {
                    engine.bedtimeActivityEnabled = $0; engine.objectWillChange.send()
                }
            }
            GroupNote(text: "A Live Activity from 90 min before bedtime until wake-up. Open WakeLock once in that window (tapping a reminder works) to start it.")

            // Sleep Focus
            GroupLabel(text: "Sleep Focus")
            RowCard {
                NavigationLink { SleepFocusHelp() } label: {
                    HStack(spacing: 12) {
                        IconTile(system: "square.stack.3d.up.fill")
                        Text("Turn on Sleep Focus with a Shortcut").foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 64)
                }
                .buttonStyle(.plain)
            }
            GroupNote(text: "WakeLock can't switch Focus on itself.\(bed.map { " A Shortcuts automation at \(timeText($0.bedtime)) can." } ?? "")")

            // Bedtime verification
            GroupLabel(text: "Bedtime check")
            RowCard {
                toggleRow("Verify with Apple Health", icon: "heart.fill", isOn: health.isEnabled) { on in Task { await health.setEnabled(on) } }
                    .disabled(!health.isAvailable && !health.isEnabled)
            }
            if let e = health.lastError { GroupNote(text: e).foregroundStyle(WL.missed) }
            GroupNote(text: bed.map { "In bed by \(timeText($0.bedtime.addingTimeInterval(BedtimeVerifier.grace))) counts toward Bedtime consistency. No Health data means \"not verified\", never \"missed\"." }
                      ?? "Counts toward Bedtime consistency once you have a sleep schedule.")
        }
    }

    private func toggleRow(_ title: String, icon: String? = nil, trailing: String? = nil, isOn: Bool, set: @escaping (Bool) -> Void) -> some View {
        HStack(spacing: 12) {
            if let icon { IconTile(system: icon) }
            Text(title)
            Spacer()
            if let trailing { Text(trailing).foregroundStyle(.secondary) }
            Toggle(title, isOn: Binding(get: { isOn }, set: set)).labelsHidden().tint(WL.success)
        }
        .padding(.horizontal, 16).frame(minHeight: 54)
    }
}

// MARK: - 06A Blocking

struct BlockingView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    @State private var picking = false
    @State private var unlocking = false

    var body: some View {
        let bed = engine.sleepWindow()
        SleepScreen(title: "Blocking") {
            if !blocking.isProvisioned {
                RowCard {
                    Label("This build doesn't include Screen Time. See BLOCKING.md.", systemImage: "exclamationmark.triangle")
                        .font(.subheadline).foregroundStyle(.secondary).padding(16)
                }
            } else if !blocking.isAuthorized {
                RowCard {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 12) {
                            IconTile(system: "hourglass")
                            Text("Allow Screen Time access so WakeLock can block the apps you pick at bedtime.")
                                .font(.subheadline)
                        }
                        Button {
                            Task {
                                await blocking.requestAuthorization()
                                if blocking.isAuthorized && !blocking.hasSelection { picking = true }
                            }
                        } label: {
                            Text("Allow Screen Time").font(.headline).foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WL.accent))
                        }
                        .buttonStyle(PressableStyle())
                    }
                    .padding(16)
                }
                .padding(.top, 4)
            } else {
                // Master toggle
                RowCard {
                    HStack(spacing: 12) {
                        IconTile(system: "shield.fill")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Block distractions")
                            Text(blocking.isShieldingNow ? "Blocking now · until \(bed.map { timeText($0.wake) } ?? "wake-up")" : "Bedtime → Wake")
                                .font(.subheadline).foregroundStyle(blocking.isShieldingNow ? WL.accent : .secondary)
                        }
                        Spacer()
                        Toggle("Block distractions", isOn: Binding(get: { blocking.enabled }, set: { blocking.setEnabled($0) }))
                            .labelsHidden().tint(WL.success)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 64)
                }
                .padding(.top, 4)
                if !blocking.hasSelection {
                    Label("Pick the apps to block. Nothing is blocked until you do.", systemImage: "exclamationmark.circle.fill")
                        .font(.footnote).foregroundStyle(WL.accent).padding(.horizontal, 4)
                }

                // Blocked
                GroupLabel(text: "Blocked")
                RowCard {
                    Button { picking = true } label: {
                        VStack(alignment: .leading, spacing: 12) {
                            HStack(spacing: 12) {
                                IconTile(system: "square.grid.2x2.fill", tint: .secondary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Apps & categories").foregroundStyle(Color.primary)
                                    Text(selectionSummary).font(.subheadline).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                            }
                            if blocking.hasSelection { tokenStrip }
                        }
                        .padding(16)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                GroupNote(text: "Opens Apple's app picker. WakeLock never sees which apps you choose. Tip: the Social category doesn't include TikTok or YouTube, so tick those apps too.")

                // Schedule
                GroupLabel(text: "Schedule")
                RowCard {
                    HStack(spacing: 12) {
                        IconTile(system: "bed.double.fill", tint: .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Bedtime → Wake")
                            Text(bed.map { "\(timeText($0.bedtime)) – \(timeText($0.wake)) · \(engine.sleepDaysText)" } ?? "Add a sleep schedule to a wake-up")
                                .font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.horizontal, 16).frame(minHeight: 64)
                }

                // Emergency unlock
                GroupLabel(text: "Emergency unlock")
                RowCard {
                    Button { unlocking = true } label: {
                        HStack(spacing: 12) {
                            IconTile(system: "smallcircle.filled.circle", tint: .secondary)
                            Text("Hold to unlock").foregroundStyle(blocking.isShieldingNow ? Color.primary : Color.secondary)
                            Spacer()
                            Text("until wake-up").foregroundStyle(.secondary)
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                        }
                        .padding(.horizontal, 16).frame(minHeight: 56)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!blocking.isShieldingNow)
                }
                GroupNote(text: blocking.isShieldingNow ? "Hold 3 s. Every unlock is recorded as an override." : "Available while blocking is on. Hold 3 s; every unlock is recorded as an override.")
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: "checkmark").foregroundStyle(WL.success)
                    Text("Phone, Messages and emergency calls are never blocked unless you pick them.")
                }
                .font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4).padding(.top, 10)
            }
            if let e = blocking.lastError { GroupNote(text: e).foregroundStyle(WL.missed) }
        }
        .familyActivityPicker(isPresented: $picking, selection: Binding(get: { blocking.selection }, set: { blocking.saveSelection($0) }))
        .sheet(isPresented: $unlocking) {
            UnlockSheet(until: bed?.wake) { blocking.emergencyUnlock() }
                .presentationDetents([.medium])
                .presentationDragIndicator(.visible)
        }
        .onAppear { blocking.refreshAuthorization() }
    }

    private var selectionSummary: String {
        let s = blocking.selection
        guard blocking.hasSelection else { return "Nothing picked yet" }
        var parts: [String] = []
        if !s.categoryTokens.isEmpty { parts.append("\(s.categoryTokens.count) \(s.categoryTokens.count == 1 ? "category" : "categories")") }
        if !s.applicationTokens.isEmpty { parts.append("\(s.applicationTokens.count) \(s.applicationTokens.count == 1 ? "app" : "apps")") }
        if !s.webDomainTokens.isEmpty { parts.append("\(s.webDomainTokens.count) sites") }
        return parts.joined(separator: " · ")
    }

    /// Apple's privacy-preserving app icons (Label(token)) for the first few picks, then "+N".
    private var tokenStrip: some View {
        let apps = Array(blocking.selection.applicationTokens)
        let cats = Array(blocking.selection.categoryTokens)
        let shown = 6
        return HStack(spacing: 8) {
            ForEach(Array(cats.prefix(shown).enumerated()), id: \.offset) { _, t in
                Label(t).labelStyle(.iconOnly).frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            ForEach(Array(apps.prefix(max(0, shown - cats.count)).enumerated()), id: \.offset) { _, t in
                Label(t).labelStyle(.iconOnly).frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }
            let extra = apps.count + cats.count - shown
            if extra > 0 { Text("+\(extra)").font(.subheadline).foregroundStyle(.secondary) }
        }
        .padding(.leading, 44)
    }
}

// MARK: - 06B Hold-to-unlock sheet

struct UnlockSheet: View {
    let until: Date?
    let unlock: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var progress: CGFloat = 0
    @State private var done = false

    var body: some View {
        VStack(spacing: 14) {
            Text("Unlock until \(until.map { $0.formatted(date: .omitted, time: .shortened) } ?? "wake-up")?")
                .font(.title2.weight(.bold)).padding(.top, 24)
            Text("This is recorded as an override on tonight's Bedtime.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            ZStack {
                Circle().stroke(WL.surface2, lineWidth: 9)
                Circle().trim(from: 0, to: progress)
                    .stroke(WL.overridden, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Circle().fill(WL.surface2).padding(16)
                VStack(spacing: 2) {
                    Text(done ? "UNLOCKED" : "HOLD").font(.headline.weight(.bold))
                    Text(done ? "until wake-up" : "3 s").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            .frame(width: 150, height: 150)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: 3, maximumDistance: 40) {
                done = true
                UINotificationFeedbackGenerator().notificationOccurred(.warning)
                unlock()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { dismiss() }
            } onPressingChanged: { pressing in
                guard !done else { return }
                if pressing { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
                withAnimation(pressing ? .linear(duration: 3) : .easeOut(duration: 0.25)) { progress = pressing ? 1 : 0 }
            }
            .accessibilityLabel("Hold for 3 seconds to unlock")
            .padding(.vertical, 6)

            Button { dismiss() } label: {
                Text("Stay blocked").font(.headline).foregroundStyle(WL.accent)
                    .frame(maxWidth: .infinity, minHeight: 50)
                    .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(WL.surface2))
            }
            .buttonStyle(PressableStyle())
        }
        .padding(.horizontal, 24).padding(.bottom, 16)
    }
}

private extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }
}
