import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var controller: SequenceController

    @AppStorage("wakeHour") private var wakeHour = 6
    @AppStorage("wakeMinute") private var wakeMinute = 30
    @AppStorage("count") private var count = 30
    @AppStorage("spacingSeconds") private var spacingSeconds = 15
    @AppStorage("sound") private var soundRaw = SoundOption.silence.rawValue

    @State private var confirmEmergency = false
    @State private var pendingLoudArm: (() -> Void)?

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

    /// Quick test: 12 alarms 5 s apart (about 1 min), to see how very short gaps behave.
    private let quickCount = 12
    private let quickSpacing = SequenceController.minimumSpacingSeconds

    private static func duration(_ seconds: Int) -> String {
        let m = seconds / 60, s = seconds % 60
        return m == 0 ? "\(s) s" : (s == 0 ? "\(m) min" : "\(m) min \(s) s")
    }

    /// Time from the first alarm to the last.
    private var coverage: Int { (count - 1) * spacingSeconds }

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
                    Stepper("Alarms: \(count)") {
                        // 1 up to 10, then 5 up to 60, then 30 up to the cap.
                        let step = count < 10 ? 1 : (count < 60 ? 5 : 30)
                        count = min(count + step, SequenceController.maxCount)
                    } onDecrement: {
                        let step = count <= 10 ? 1 : (count <= 60 ? 5 : 30)
                        count = max(count - step, 1)
                    }
                    Picker("Gap", selection: $spacingSeconds) {
                        ForEach(SequenceController.spacingOptions, id: \.self) { Text(Self.duration($0)).tag($0) }
                    }
                    Picker("Sound", selection: $soundRaw) {
                        ForEach(SoundOption.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    Button(controller.armed.isEmpty ? "Arm sequence" : "Re-arm sequence") {
                        guardLoud(armReal)
                    }
                    .disabled(controller.busy)
                    Button("Quick test: \(quickCount) alarms, +15 s, \(quickSpacing) s apart") {
                        guardLoud(armQuickTest)
                    }
                    .disabled(controller.busy)
                } header: {
                    Text("Setup")
                } footer: {
                    Text("\(count) alarms × \(Self.duration(spacingSeconds)) = buzzing for ≈ \(Self.duration(coverage)). Next run: \(nextWake.formatted(date: .abbreviated, time: .shortened)), last alarm ≈ \(nextWake.addingTimeInterval(TimeInterval(coverage)).formatted(date: .omitted, time: .shortened)).")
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
            .confirmationDialog("The system default sound is LOUD. Arm anyway?",
                                isPresented: Binding(get: { pendingLoudArm != nil },
                                                     set: { if !$0 { pendingLoudArm = nil } }),
                                titleVisibility: .visible) {
                Button("Arm with loud sound", role: .destructive) {
                    let action = pendingLoudArm
                    pendingLoudArm = nil
                    action?()
                }
            }
        }
    }

    /// Runs `action` directly for silent sounds; asks for confirmation for the loud default.
    private func guardLoud(_ action: @escaping () -> Void) {
        if sound.isLoud { pendingLoudArm = action } else { action() }
    }

    private func armQuickTest() {
        let chosen = sound
        Task {
            await controller.arm(start: Date().addingTimeInterval(15), count: quickCount,
                                 spacingSeconds: quickSpacing, sound: chosen)
        }
    }

    private func armReal() {
        let start = nextWake
        let chosen = sound
        Task {
            await controller.arm(start: start, count: count, spacingSeconds: spacingSeconds, sound: chosen)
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
