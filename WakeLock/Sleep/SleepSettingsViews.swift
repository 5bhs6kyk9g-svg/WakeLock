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
                Button("Allow Screen Time access") { Task { await blocking.requestAuthorization() } }
            } else {
                Toggle("Block at bedtime", isOn: Binding(get: { blocking.enabled }, set: { blocking.setEnabled($0) }))
                Button {
                    picking = true
                } label: {
                    LabeledContent("Apps & categories",
                                   value: "\(blocking.selection.applicationTokens.count) apps, \(blocking.selection.categoryTokens.count) categories")
                }
                .familyActivityPicker(isPresented: $picking, selection: Binding(get: { blocking.selection }, set: { blocking.saveSelection($0) }))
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
    }
}
