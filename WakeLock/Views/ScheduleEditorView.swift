import SwiftUI

struct ScheduleEditorView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    @State private var draft: WakeSchedule
    @State private var time: Date
    @State private var mode: RepeatMode
    @State private var confirmDelete = false
    @State private var useSleepSchedule: Bool
    @State private var bedClock: ClockTime
    @State private var pendingMode: AlarmMode?

    enum RepeatMode: String, CaseIterable, Identifiable {
        case once = "Once", daily = "Daily", weekdays = "Weekdays", weekends = "Weekends", custom = "Custom"
        var id: String { rawValue }

        init(_ days: Set<Weekday>) {
            switch days {
            case []: self = .once
            case Weekday.everyDay: self = .daily
            case Weekday.weekdays: self = .weekdays
            case Weekday.weekend: self = .weekends
            default: self = .custom
            }
        }
    }

    init(schedule: WakeSchedule, isNew: Bool) {
        self.isNew = isNew
        _draft = State(initialValue: schedule)
        _time = State(initialValue: WakeSchedule.referenceDate(hour: schedule.hour, minute: schedule.minute))
        _mode = State(initialValue: RepeatMode(schedule.days))
        _useSleepSchedule = State(initialValue: schedule.bedtime != nil)
        _bedClock = State(initialValue: schedule.bedtime ?? ClockTime(minutes: schedule.hour * 60 + schedule.minute - 8 * 60))
    }

    private var locked: Bool { !isNew && engine.isLocked(draft.id) }

    /// Wake time as a ClockTime, kept in sync with the date picker.
    private var wakeClock: Binding<ClockTime> {
        Binding(get: {
            let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
            return ClockTime(hour: c.hour ?? 0, minute: c.minute ?? 0)
        }, set: { time = WakeSchedule.referenceDate(hour: $0.hour, minute: $0.minute) })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Type", selection: $draft.kind) {
                        Label("Wake", systemImage: "sun.max.fill").tag(CommitmentKind.wake)
                        Label("Work Lock", systemImage: "laptopcomputer").tag(CommitmentKind.work)
                    }
                    .pickerStyle(.segmented)
                    .disabled(locked)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if draft.kind == .wake && useSleepSchedule {
                    Section {
                        SleepWheel(bedtime: $bedClock, wake: wakeClock)
                            .frame(maxWidth: 320)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                        SleepTimesCards(bedtime: bedClock, wake: wakeClock.wrappedValue)
                            .listRowSeparator(.hidden)
                    }
                } else {
                    Section {
                        DatePicker(draft.kind == .work ? "Start time" : "Wake time", selection: $time, displayedComponents: .hourAndMinute)
                            .datePickerStyle(.wheel)
                            .labelsHidden()
                            .frame(maxWidth: .infinity)
                    }
                }

                if draft.kind == .wake {
                    Section {
                        Toggle("Sleep schedule", isOn: $useSleepSchedule.animation())
                    } footer: {
                        Text(useSleepSchedule
                             ? "Drag the moon and sun to set bedtime and wake-up. Bedtime drives wind-down reminders, bedtime check-in and distraction blocking."
                             : "Add a planned bedtime to this wake-up.")
                    }
                }

                Section {
                    Picker("Repeat", selection: $mode) {
                        ForEach(RepeatMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())

                    if mode == .custom {
                        HStack(spacing: 6) {
                            ForEach(Weekday.mondayFirst) { day in
                                let on = draft.days.contains(day)
                                Button {
                                    if on { draft.days.remove(day) } else { draft.days.insert(day) }
                                } label: {
                                    Text(day.initial)
                                        .font(.subheadline.weight(.semibold))
                                        .frame(maxWidth: .infinity, minHeight: 40)
                                        .foregroundStyle(on ? Color.white : Color.primary)
                                        .background(Circle().fill(on ? Color.orange : Color(.tertiarySystemFill)))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel(day.shortName)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .padding(.vertical, 4)
                    }
                } header: {
                    Text("Repeat")
                } footer: {
                    Text(footer)
                }

                Section {
                    TextField(draft.kind == .work ? "Name, e.g. Morning deep work" : "Label (optional)", text: $draft.label)
                }

                Section {
                    Picker("Dismiss on", selection: $draft.endMode) {
                        Label("iPhone", systemImage: "iphone").tag(WakeSchedule.EndMode.wake)
                        Label("Mac", systemImage: "desktopcomputer").tag(WakeSchedule.EndMode.desk)
                    }
                    .pickerStyle(.segmented)
                    .disabled(locked)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                } header: {
                    Text("Dismiss on")
                } footer: {
                    Text(draft.isDesk
                         ? (engine.pairings.isEmpty
                            ? "Ends only at your Mac. No Mac is paired yet: pair one in Settings → Desk Lock."
                            : "Ends only when you scan or type the code on your Mac, or your Mac confirms you're there. Emergency override is always available.")
                         : "Ends when you press \(draft.kind == .work ? "I'M HERE" : "I'M UP") in WakeLock on your iPhone.")
                }

                Section {
                    Picker("Alarm", selection: Binding(get: { draft.alarmMode }, set: { m in
                        if m == .silent { draft.alarmMode = .silent } else { pendingMode = m }
                    })) {
                        Label("Silent", systemImage: "speaker.slash.fill").tag(AlarmMode.silent)
                        Label("Audible", systemImage: "speaker.wave.2.fill").tag(AlarmMode.audible)
                        Label("Escalation", systemImage: "speaker.wave.1.fill").tag(AlarmMode.escalate)
                    }
                    .pickerStyle(.segmented)
                    .disabled(locked)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                    if draft.alarmMode == .escalate {
                        // 04A: escalation delay as chips.
                        HStack(spacing: 8) {
                            ForEach(AlarmMode.escalationOptions.filter { $0 < engine.settings.durationMinutes || $0 == draft.escalateAfterMinutes }, id: \.self) { m in
                                let on = draft.escalateAfterMinutes == m
                                Button { draft.escalateAfterMinutes = m } label: {
                                    Text("\(m) min").font(.subheadline.weight(.semibold))
                                        .foregroundStyle(on ? Color.black : Color.primary)
                                        .frame(maxWidth: .infinity, minHeight: 38)
                                        .background(Capsule().fill(on ? WL.accent : WL.surface2))
                                }
                                .buttonStyle(.plain)
                                .accessibilityAddTraits(on ? .isSelected : [])
                            }
                        }
                        .disabled(locked)
                        .listRowBackground(Color.clear)
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 0, trailing: 0))
                        Label("Plays sound after \(draft.escalateAfterMinutes) min if not completed", systemImage: "speaker.wave.2.fill")
                            .font(.footnote).foregroundStyle(WL.accent)
                            .listRowBackground(Color.clear)
                            .listRowInsets(EdgeInsets(top: 4, leading: 4, bottom: 0, trailing: 0))
                    }
                } header: {
                    Text("Alarm")
                } footer: {
                    Text(alarmFooter)
                }

                if locked {
                    Section {
                        Label("This commitment is running. Its type, dismissal device and alarm can't change until it ends.",
                              systemImage: "lock.fill")
                            .font(.footnote).foregroundStyle(.secondary)
                    }
                }

                if !isNew {
                    Section {
                        Button("Delete Alarm", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(isNew ? "New Commitment" : "Edit Commitment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(mode == .custom && draft.days.isEmpty)
                }
            }
            .alert(item: $pendingMode) { m in
                Alert(title: Text(m == .audible ? "Play sound?" : "Escalate to sound?"),
                      message: Text(m == .audible
                                    ? "Every alarm in this sequence will play an audible tone through the iPhone speaker, and on Apple Watch if iOS mirrors it. Use it only where sound is OK."
                                    : "Starts silent. If you haven't completed it after \(draft.escalateAfterMinutes) min, the remaining alarms play an audible tone."),
                      primaryButton: .default(Text("Turn on sound")) { draft.alarmMode = m },
                      secondaryButton: .cancel(Text("Keep silent")))
            }
            .confirmationDialog("Delete this alarm?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) { engine.delete(draft.id); dismiss() }
            }
            .onChange(of: mode) { _, m in
                switch m {
                case .once: draft.days = []
                case .daily: draft.days = Weekday.everyDay
                case .weekdays: draft.days = Weekday.weekdays
                case .weekends: draft.days = Weekday.weekend
                case .custom: if draft.days.isEmpty || RepeatMode(draft.days) != .custom { draft.days = [] }
                }
            }
        }
    }

    private var alarmFooter: String {
        let d = engine.settings.durationMinutes
        switch draft.alarmMode {
        case .silent: return "Haptics only on Apple Watch and iPhone. No sound."
        case .audible: return "Plays an audible tone from the first alarm. You turned this on."
        case .escalate:
            return draft.escalateAfterMinutes >= d
                ? "Sequences last \(d) min, so it would never reach sound. Pick a shorter delay or lengthen the duration in Settings."
                : "Silent for \(draft.escalateAfterMinutes) min, then an audible tone until you complete it."
        }
    }

    private func clock(_ t: ClockTime) -> String {
        WakeSchedule.referenceDate(hour: t.hour, minute: t.minute).formatted(date: .omitted, time: .shortened)
    }

    private var footer: String {
        let s = engine.settings
        let base = "\(s.alarmCount) silent alarms, one every \(s.intervalSeconds) s for \(s.durationMinutes) min."
        switch mode {
        case .once:
            let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
            let day = WakeSchedule.nextOneOffDay(hour: c.hour ?? 0, minute: c.minute ?? 0, now: Date(), calendar: .autoupdatingCurrent)
            let isToday = day == DayStamp(Date(), calendar: .autoupdatingCurrent)
            return "Rings once, \(isToday ? "today" : "tomorrow"). " + base
        default:
            return base
        }
    }

    private func save() {
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
        draft.hour = c.hour ?? 0
        draft.minute = c.minute ?? 0
        draft.label = draft.label.trimmingCharacters(in: .whitespacesAndNewlines)
        draft.isEnabled = true          // saving an alarm means you want it to ring
        draft.bedtime = (draft.kind == .wake && useSleepSchedule) ? bedClock : nil
        engine.upsert(draft)
        dismiss()
    }
}

extension AlarmMode: @retroactive Identifiable {
    public var id: String { rawValue }
}
