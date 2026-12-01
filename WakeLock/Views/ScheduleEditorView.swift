import SwiftUI

struct ScheduleEditorView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    @State private var draft: WakeSchedule
    @State private var time: Date
    @State private var mode: RepeatMode
    @State private var confirmDelete = false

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
        _time = State(initialValue: Calendar.autoupdatingCurrent.date(
            bySettingHour: schedule.hour, minute: schedule.minute, second: 0, of: Date()) ?? Date())
        _mode = State(initialValue: RepeatMode(schedule.days))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Wake time", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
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
                    TextField("Label (optional)", text: $draft.label)
                }

                if !isNew {
                    Section {
                        Button("Delete Alarm", role: .destructive) { confirmDelete = true }
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .navigationTitle(isNew ? "Add Alarm" : "Edit Alarm")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(mode == .custom && draft.days.isEmpty)
                }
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
        if isNew { draft.isEnabled = true }
        engine.upsert(draft)
        dismiss()
    }
}
