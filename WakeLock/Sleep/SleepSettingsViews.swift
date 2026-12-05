// Settings sections for Apple Health, Sleep Focus guidance and distraction blocking (system
// Forms on the Signature tokens).
import SwiftUI
import FamilyControls

// Wind-down and bedtime reminders are set in the Reminders sheet (SleepSheets.swift): one
// offset (15/30/45/60 min) plus "At bedtime" (owner decision, 3 Dec 2026). The old multi-offset
// WindDownSection and its "I'm in bed" text are gone.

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
        .wlForm()
    }
}

struct HealthSection: View {
    @ObservedObject private var health = HealthSleep.shared
    var body: some View {
        Section {
            Toggle("Verify bedtime with Health", isOn: Binding(get: { health.isEnabled }, set: { on in Task { await health.setEnabled(on) } }))
                .disabled(!health.isAvailable && !health.isEnabled)
            if let e = health.lastError { Text(e).font(.caption).foregroundStyle(Color.statusCritical) }
        } header: {
            Text("Apple Health")
        } footer: {
            Text(health.isAvailable
                 ? "Reads in-bed and asleep times (from Apple Watch sleep tracking or Sleep Schedule) to check bedtime. No data means \"not verified\", never \"missed\"."
                 : "Needs the Health capability build (see BLOCKING.md). Until then bedtimes are \"not verified\" (never \"missed\"). There's no check-in: your phone stays outside the bedroom.")
        }
    }
}

struct BlockingSection: View {
    @ObservedObject private var blocking = BlockingManager.shared
    @State private var picking = false
    @State private var unlockHold = false
    /// VoiceOver / Switch Control path to the same unlock (they can't perform the 3-s hold).
    @State private var confirmUnlock = false

    var body: some View {
        Section {
            if !blocking.isProvisioned {
                Label("Needs the Screen Time capability build. See BLOCKING.md.", systemImage: "exclamationmark.triangle")
                    .font(.footnote).foregroundStyle(Color.textSecondary)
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
                        .simultaneousGesture(LongPressGesture(minimumDuration: HoldPurpose.emergency.seconds).onEnded { _ in blocking.emergencyUnlock() })
                        .accessibilityHint("Hold for 3 seconds. With VoiceOver, use the Unlock action.")
                        .accessibilityAction(named: "Unlock") { confirmUnlock = true }
                        .alert("Unlock blocked apps?", isPresented: $confirmUnlock) {
                            Button("Unlock", role: .destructive) { blocking.emergencyUnlock() }
                            Button("Cancel", role: .cancel) {}
                        } message: {
                            Text("Lifts blocking until wake-up. It is recorded as an override.")
                        }
                }
            }
            if let e = blocking.lastError { Text(e).font(.caption).foregroundStyle(Color.statusCritical) }
        } header: {
            Text("Distraction blocking")
        } footer: {
            Text("From bedtime until wake-up, the apps you pick open to a Screen Time shield. Only what you pick is blocked: Phone, emergency calls and anything you leave unselected stay open. Emergency unlock (hold 3 s) lifts it until wake-up and records the bedtime as overridden. You can always remove access in Settings → Screen Time.")
        }
        .onAppear { blocking.refreshAuthorization() }
    }
}
