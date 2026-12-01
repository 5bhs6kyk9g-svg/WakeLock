import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: SequenceController

    @AppStorage("wakeHour") private var wakeHour = 6
    @AppStorage("wakeMinute") private var wakeMinute = 30
    @AppStorage("count") private var count = 30
    @AppStorage("spacingMinutes") private var spacingMinutes = 1
    @AppStorage("sound") private var soundRaw = SoundOption.silence.rawValue

    @State private var confirmEmergency = false
    @State private var confirmLoud = false

    private var sound: SoundOption { SoundOption(rawValue: soundRaw) ?? .silence }

    /// Next occurrence of the chosen hour:minute (today if still ahead, otherwise tomorrow).
    private var nextWake: Date {
        let cal = Calendar.current
        let today = cal.date(bySettingHour: wakeHour, minute: wakeMinute, second: 0, of: Date()) ?? Date()
        return today > Date().addingTimeInterval(30) ? today : (cal.date(byAdding: .day, value: 1, to: today) ?? today)
    }

    private var wakeBinding: Binding<Date> {
        Binding(
            get: { nextWake },
            set: { date in
                let c = Calendar.current.dateComponents([.hour, .minute], from: date)
                wakeHour = c.hour ?? 6
                wakeMinute = c.minute ?? 30
            })
    }

    private var scheduledCount: Int { controller.rows.filter { $0.state == "scheduled" }.count }
    private var alertingCount: Int { controller.rows.filter { $0.state == "alerting" }.count }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Alarms permission", value: controller.authorization)
                    LabeledContent("Scheduled", value: "\(scheduledCount)")
                    if alertingCount > 0 {
                        LabeledContent("Ringing now", value: "\(alertingCount)")
                    }
                    if !controller.message.isEmpty {
                        Text(controller.message).font(.footnote)
                    }
                    Button {
                        controller.endSequence()
                    } label: {
                        Text("I'M UP. End sequence")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                } header: {
                    Text("Status")
                }

                Section {
                    DatePicker("Wake time", selection: wakeBinding, displayedComponents: .hourAndMinute)
                    Stepper("Alarms: \(count)", value: $count, in: 1...SequenceController.maxCount)
                    Stepper("Every \(spacingMinutes) min", value: $spacingMinutes, in: 1...5)
                    Picker("Sound", selection: $soundRaw) {
                        ForEach(SoundOption.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    Button(controller.armed.isEmpty ? "Arm sequence" : "Re-arm sequence") {
                        if sound.isLoud { confirmLoud = true } else { armReal() }
                    }
                    .disabled(controller.busy)
                    Button("Quick test: 3 alarms from +1 min") {
                        Task {
                            await controller.arm(start: Date().addingTimeInterval(60), count: 3,
                                                 spacingSeconds: 60, sound: sound)
                        }
                    }
                    .disabled(controller.busy)
                } header: {
                    Text("Setup")
                } footer: {
                    Text("Next run: \(nextWake.formatted(date: .abbreviated, time: .shortened)). Last alarm ≈ \(nextWake.addingTimeInterval(TimeInterval((count - 1) * spacingMinutes * 60)).formatted(date: .omitted, time: .shortened)).")
                }

                if !controller.rows.isEmpty {
                    Section("Alarms") {
                        ForEach(controller.rows) { row in
                            HStack {
                                Text(row.index.map { "#\($0)" } ?? "?").monospacedDigit()
                                Text(row.fireDate.map { DiagnosticLog.clock($0) } ?? "untracked").monospacedDigit()
                                Spacer()
                                Text(row.state).foregroundStyle(row.state == "alerting" ? .red : .secondary)
                            }
                            .font(.footnote)
                        }
                    }
                }

                Section {
                    Button("Emergency disarm", role: .destructive) { confirmEmergency = true }
                } footer: {
                    Text("If this fails: Settings → WakeLock → turn off Alarms, or delete the app. Both remove every WakeLock alarm.")
                }

                Section {
                    NavigationLink("Diagnostics log") { LogView() }
                }
            }
            .navigationTitle("WakeLock")
            .confirmationDialog("Cancel every WakeLock alarm now?", isPresented: $confirmEmergency, titleVisibility: .visible) {
                Button("Disarm everything", role: .destructive) { controller.emergencyDisarm() }
            }
            .confirmationDialog("The system default sound is LOUD. Arm anyway?", isPresented: $confirmLoud, titleVisibility: .visible) {
                Button("Arm with loud sound", role: .destructive) { armReal() }
            }
        }
    }

    private func armReal() {
        let start = nextWake
        Task {
            await controller.arm(start: start, count: count, spacingSeconds: spacingMinutes * 60, sound: sound)
        }
    }
}

struct LogView: View {
    @State private var text = ""

    var body: some View {
        ScrollView {
            Text(text.isEmpty ? "(empty)" : text)
                .font(.system(.caption2, design: .monospaced))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding()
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
        // Newest first.
        text = DiagnosticLog.shared.read()
            .split(separator: "\n")
            .reversed()
            .joined(separator: "\n")
    }
}
