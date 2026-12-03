// v1.2 commitments: functional entry points for device testing (sleep schedule & wind-down,
// distraction blocking, Apple Health, Desk Lock, consistency, developer tests).
//
// VISUAL RULE: nothing here is a new design. These screens host the commitments-branch
// sections (system Form) on the Signature tokens (true black, ember tint, dark only) so they don't
// clash with the release-candidate UI. Final visuals await the owner's Figma approval
// (docs/V1_2_INTEGRATION.md). They are reached from Settings › Commitments.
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

/// Settings › Commitments group (rows built from the Signature SettingsRow).
struct CommitmentsSettingsGroup: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared

    private var streak: Int {
        let cal = Calendar.autoupdatingCurrent
        return Adherence.streaks(engine.attendance, category: nil, today: DayStamp(Date(), calendar: cal), calendar: cal).current
    }

    var body: some View {
        SettingsGroup(title: "Commitments · preview") {
            NavigationLink { SleepPreviewScreen() } label: {
                SettingsRow(title: "Sleep & wind-down", value: engine.hasSleepSchedule ? "On" : "No bedtime")
            }
            .buttonStyle(.plain)
            NavigationLink { BlockingPreviewScreen() } label: {
                SettingsRow(title: "Distraction blocking", value: blocking.isProvisioned ? (blocking.enabled ? "On" : "Off") : "Needs build")
            }
            .buttonStyle(.plain)
            NavigationLink { DeskPreviewScreen() } label: {
                SettingsRow(title: "Desk Lock", value: engine.pairings.isEmpty ? "Not paired" : "\(engine.pairings.count) Mac")
            }
            .buttonStyle(.plain)
            NavigationLink { AdherenceView() } label: {
                SettingsRow(title: "Consistency", value: "\(streak) day streak")
            }
            .buttonStyle(.plain)
            NavigationLink { CommitmentTestsScreen() } label: {
                SettingsRow(title: "Device tests")
            }
            .buttonStyle(.plain)
        }
    }
}

struct SleepPreviewScreen: View {
    var body: some View {
        Form {
            BedtimeCheckInSection()
            WindDownSection()
            HealthSection()
        }
        .navigationTitle("Sleep")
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

/// "I'm in bed" check-in for tonight's bedtime (was a Home card on the commitments branch).
struct BedtimeCheckInSection: View {
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        Section {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                row(now: context.date)
            }
        } header: {
            Text("Bedtime check-in")
        } footer: {
            Text("Counts for your consistency when you check in by bedtime plus 15 minutes, or Apple Health shows you in bed by then.")
        }
    }

    @ViewBuilder
    private func row(now: Date) -> some View {
        if let b = engine.checkInTarget(now: now) {
            if engine.hasCheckedIn(b) {
                Label("Checked in for \(ClockFormat.short(b.bedtime))", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(Color.statusArmed)
            } else if now < b.bedtime.addingTimeInterval(BedtimeVerifier.resolveAfter) {
                Button { engine.checkInForBed() } label: {
                    LabeledContent("I'm in bed", value: "Bedtime \(ClockFormat.short(b.bedtime))")
                }
            } else {
                Text("Tonight's bedtime has passed.").foregroundStyle(Color.textSecondary)
            }
        } else {
            Text("No bedtime to check in for right now.").foregroundStyle(Color.textSecondary)
        }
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
        .confirmationDialog("Probe the AlarmKit limit now?", isPresented: $confirmProbe, titleVisibility: .visible) {
            Button("Start probe") {
                probing = true
                Task { _ = await engine.probeAlarmKitLimit(); probing = false }
            }
        }
        #endif
    }
}
