// v1.2 commitments settings: Sleep (target, reminders, bedtime countdown, sleep record, Apple
// Health, Sleep Focus), Distraction blocking and Desk Lock groups in Settings, and the device
// tests under Settings › Advanced (FEATURE_AUDIT L10, L11; restored 3 Dec 2026).
//
// The Sleep target and Reminders sheets are the Figma "Integrated Home" designs
// (SleepSheets.swift). Blocking, Health and Desk Lock still host the commitments-branch sections
// (system Form) on the Signature tokens (true black, ember tint, dark only).
import SwiftUI

extension View {
    /// A system Form / List on the Signature background and tint (functional v1.2 screens).
    func wlForm() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(Color.bgBase.ignoresSafeArea())
            .tint(Color.ember)
            .preferredColorScheme(.dark)
    }
}

/// Settings › Sleep, Distraction blocking and Desk Lock groups (FEATURE_AUDIT L10, restored
/// 3 Dec 2026: no longer behind "Commitments · preview"). Device tests moved to Settings ›
/// Advanced (L11, `CommitmentTestsScreen`).
struct CommitmentSettingsGroups: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    @ObservedObject private var health = HealthSleep.shared
    @ObservedObject private var countdown = BedtimeActivityController.shared
    @State private var showTarget = false
    @State private var showReminders = false

    private var streaks: String {
        let cal = Calendar.autoupdatingCurrent
        let today = DayStamp(Date(), calendar: cal)
        let bed = Adherence.streaks(engine.attendance, category: .bedtime, today: today, calendar: cal).current
        let wake = Adherence.streaks(engine.attendance, category: .wake, today: today, calendar: cal).current
        return "Bed \(bed) · wake \(wake)"
    }

    private var remindersValue: String {
        let wd = engine.windDown
        guard wd.enabled else { return "Off" }
        if wd.offsets.contains(where: { $0 > 0 }) { return "\(wd.windDownOffset) min before" }
        return wd.atBedtime ? "At bedtime" : "Off"
    }

    var body: some View {
        SettingsGroup(title: "Sleep") {
            Button { showTarget = true } label: {
                SettingsRow(title: "Sleep target", value: SleepPlan.compact(minutes: engine.sleepTarget.minutes))
            }
            .buttonStyle(.plain)
            Button { showReminders = true } label: {
                SettingsRow(title: "Wind-down & reminders", value: remindersValue)
            }
            .buttonStyle(.plain)
            Button { showReminders = true } label: {
                SettingsRow(title: "Bedtime countdown",
                            value: countdown.userEnabled ? (countdown.systemAllowed ? "On" : "Live Activities off") : "Off")
            }
            .buttonStyle(.plain)
            .accessibilityHint("Lock Screen and Dynamic Island countdown to bedtime.")
            NavigationLink { AdherenceView() } label: {
                SettingsRow(title: "Sleep record", value: streaks)
            }
            .buttonStyle(.plain)
            NavigationLink { HealthScreen() } label: {
                SettingsRow(title: "Apple Health", value: health.isEnabled ? "On" : "Off")
            }
            .buttonStyle(.plain)
            NavigationLink { SleepFocusHelp() } label: {
                SettingsRow(title: "Sleep Focus")
            }
            .buttonStyle(.plain)
        }
        .sheet(isPresented: $showTarget) { SleepTargetSheet() }
        .sheet(isPresented: $showReminders) { RemindersSheet() }

        SettingsGroup(title: "Distraction blocking") {
            NavigationLink { BlockingPreviewScreen() } label: {
                SettingsRow(title: "Block apps at bedtime", value: blocking.isProvisioned ? (blocking.enabled ? "On" : "Off") : "Needs build")
            }
            .buttonStyle(.plain)
        }

        SettingsGroup(title: "Desk Lock") {
            NavigationLink { DeskPreviewScreen() } label: {
                SettingsRow(title: "Paired Macs", value: engine.pairings.isEmpty ? "Not paired" : "\(engine.pairings.count) Mac")
            }
            .buttonStyle(.plain)
        }
    }
}

struct HealthScreen: View {
    var body: some View {
        Form { HealthSection() }
            .navigationTitle("Apple Health")
            .wlForm()
    }
}

struct BlockingPreviewScreen: View {
    var body: some View {
        Form { BlockingSection() }
            .navigationTitle("Blocking")
            .wlForm()
    }
}

struct DeskPreviewScreen: View {
    var body: some View {
        Form { DeskSettingsSection() }
            .navigationTitle("Desk Lock")
            .wlForm()
    }
}

/// Ending a Desk Lock session from Home (the commitments-branch DeskEndPanel, in a sheet).
struct DeskSessionSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Desk Lock", trailing: (title: "Done", action: { dismiss() }))
            ScrollView {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    DeskEndPanel(now: context.date)
                }
                .padding(.horizontal, WL.buttonMargin)
                .padding(.top, 24)
            }
        }
        .wlSheet()
        .overlay(alignment: .top) { BannerView() }
    }
}

/// Device tests for the v1.2 features (TESTING.md / docs/V1_2_INTEGRATION.md).
struct CommitmentTestsScreen: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var confirmEscalation = false
    #if DEBUG
    @State private var probing = false
    @State private var confirmProbe = false
    @State private var confirmWakeStop = false
    #endif

    var body: some View {
        Form {
            Section {
                Button("Quick test (silent, about 1 min)") { Task { await engine.runQuickTest() } }
                Button("Escalation test (sound after 1 min)") { confirmEscalation = true }
                Button("Desk Lock test (end at your Mac)") { Task { await engine.runQuickTest(desk: true) } }
                Button("Overlap test (wake + Desk Lock)") {
                    Task {
                        await engine.runQuickTest(desk: true, startIn: 25)
                        await engine.runQuickTest(startIn: 15)
                    }
                }
            } header: {
                Text("Sequences")
            } footer: {
                Text("End the wake-up tests on Home; end the Desk Lock test with the code on your Mac.")
            }
            Section {
                let s = engine.settings
                LabeledContent("Spacing", value: s.isIntervalWidened
                               ? "\(s.effectiveIntervalSeconds) s (chosen \(s.intervalSeconds) s)" : "\(s.effectiveIntervalSeconds) s")
                LabeledContent("Pulses per sequence", value: "\(s.alarmCount) (cap \(AlarmLimits.maxAlarmsPerSequence))")
                LabeledContent("Mornings kept armed", value: s.effectiveArmAhead < s.armAhead
                               ? "\(s.effectiveArmAhead) (chosen \(s.armAhead))" : "\(s.effectiveArmAhead)")
                LabeledContent("Pending cap", value: "\(engine.budgetInfo?.cap ?? AlarmLimits.maxPendingAlarms)")
                if let b = engine.budgetInfo, b.reserved > 0 {
                    LabeledContent("Held by running sequence", value: "\(b.reserved)")
                }
                LabeledContent("In iOS now", value: "\(engine.systemAlarms.count)")
                if let cap = engine.learnedCapacity { LabeledContent("Learned iOS limit", value: "\(cap)") }
            } header: {
                Text("Alarm budget")
            }
            #if DEBUG
            // Validation branch (docs/validation/ALARM_ENGINE_VALIDATION.md): dev hooks only,
            // not production UI. Results go to the Troubleshooting log.
            Section {
                Button("Log AlarmKit schedule") { engine.logScheduleListing(reason: "manual") }
                // DEBUG-only device test (V1–V12) of the wake-only Emergency scope. It calls
                // emergencyDisarm(scope: .currentWakeAlarm) on purpose even while
                // UIFlags.wakeOnlyEmergency is OFF: it is not the production Emergency, and the
                // whole section is compiled out of release builds.
                Button("Debug test: wake-only Emergency scope") { confirmWakeStop = true }
                Button("Log wrist status + audible safeguards") { engine.logAudibleSafeguards() }
                Button("It reached my Watch (record confirmation)") {
                    engine.confirmWristDelivery(source: .devHook)
                    engine.logAudibleSafeguards()
                }
                Button("Clear Watch confirmation") { engine.clearWristConfirmation(); engine.logAudibleSafeguards() }
                Button("Audible fallback consent: grant") {
                    engine.recordAudibleFallbackConsent(granted: true, source: .devHook)
                    engine.logAudibleSafeguards()
                }
                Button("Audible fallback consent: decline") {
                    engine.recordAudibleFallbackConsent(granted: false, source: .devHook)
                    engine.logAudibleSafeguards()
                }
                Button("Audible fallback consent: clear (never asked)") {
                    engine.clearAudibleFallbackConsent()
                    engine.logAudibleSafeguards()
                }
            } header: {
                Text("Engine validation (debug builds)")
            } footer: {
                Text("Emergency preference: \(engine.emergencyScopePreference.rawValue) (Settings › Emergency disarm still removes everything). Watch: \(String(describing: engine.wristStatus)). Audible fallback consent: \(AudibleFallbackConsent.state(of: engine.audibleFallbackConsent).rawValue).")
            }
            Section {
                Button(probing ? "Probing…" : "Probe AlarmKit limit") { confirmProbe = true }
                    .disabled(probing)
            } header: {
                Text("Limit probe (debug builds)")
            } footer: {
                Text("Schedules silent alarms 30 days ahead until iOS refuses, records the count in the log, then removes them. Takes several minutes; keep WakeLock open. Refused if a sequence runs within 2 hours.")
            }
            #endif
        }
        .navigationTitle("Device tests")
        .wlForm()
        .confirmationDialog("This test plays an audible tone from 1 minute in until you end it.",
                            isPresented: $confirmEscalation, titleVisibility: .visible) {
            Button("Start escalation test") { Task { await engine.runQuickTest(audibleAfter: 60) } }
        }
        #if DEBUG
        .confirmationDialog("Debug test of the wake-only Emergency scope (not the production Emergency, which \(UIFlags.wakeOnlyEmergency ? "offers this scope" : "still removes every alarm")). Stops the wake alarm ringing now; upcoming alarms, Desk Lock and blocking are not changed.",
                            isPresented: $confirmWakeStop, titleVisibility: .visible) {
            Button("Run debug test: stop this wake alarm", role: .destructive) { Task { await engine.emergencyDisarm(scope: .currentWakeAlarm) } }
        }
        .confirmationDialog("Probe the AlarmKit limit now?", isPresented: $confirmProbe, titleVisibility: .visible) {
            Button("Start probe") {
                probing = true
                Task { _ = await engine.probeAlarmKitLimit(); probing = false }
            }
        }
        #endif
    }
}
