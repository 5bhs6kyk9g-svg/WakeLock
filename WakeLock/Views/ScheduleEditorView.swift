// Add / Edit alarm sheet (Figma: Alarm 01 Add, Alarm 02 Edit).
import SwiftUI

struct ScheduleEditorView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    @State private var draft: WakeSchedule
    @State private var time: Date
    @State private var mode: RepeatMode
    @State private var enabled: Bool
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
        _time = State(initialValue: WakeSchedule.referenceDate(hour: schedule.hour, minute: schedule.minute))
        _mode = State(initialValue: RepeatMode(schedule.days))
        _enabled = State(initialValue: isNew ? true : schedule.isEnabled)
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: isNew ? "New alarm" : "Edit alarm",
                        leading: (title: "Cancel", action: { dismiss() }),
                        trailing: (title: "Save", action: { save() }),
                        trailingDisabled: mode == .custom && draft.days.isEmpty)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    DatePicker("Wake time", selection: $time, displayedComponents: .hourAndMinute)
                        .datePickerStyle(.wheel)
                        .labelsHidden()
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, WL.margin)

                    repeatSection
                        .padding(.horizontal, WL.margin)
                        .padding(.top, 16)

                    rows.padding(.top, 28)
                }
                .padding(.bottom, 24)
            }
        }
        .wlSheet()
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

    // MARK: Repeat

    private var repeatSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Repeat")
            FlowLayout(spacing: 8) {
                ForEach(RepeatMode.allCases) { m in
                    Button { mode = m } label: {
                        SegmentChip(title: m.rawValue, selected: mode == m)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(mode == m ? .isSelected : [])
                }
            }
            if mode == .custom {
                HStack(spacing: 6) {
                    ForEach(Weekday.mondayFirst) { day in
                        let on = draft.days.contains(day)
                        Button {
                            if on { draft.days.remove(day) } else { draft.days.insert(day) }
                        } label: {
                            Text(day.initial)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(on ? Color.bgBase : Color.textSecondary)
                                .frame(maxWidth: .infinity, minHeight: 42)
                                .background(Circle().fill(on ? Color.textPrimary : Color.clear))
                                .overlay(Circle().strokeBorder(on ? Color.clear : Color.lineStrong, lineWidth: 1))
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(day.shortName)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
                .padding(.top, 4)
            }
            Text(repeatFooter)
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var repeatFooter: String {
        let s = engine.settings
        let pulses = "\(s.alarmCount) silent pulses, one every \(s.intervalSeconds) s for \(s.durationMinutes) min."
        switch mode {
        case .once:
            let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
            let day = WakeSchedule.nextOneOffDay(hour: c.hour ?? 0, minute: c.minute ?? 0, now: Date(), calendar: .autoupdatingCurrent)
            let isToday = day == DayStamp(Date(), calendar: .autoupdatingCurrent)
            return "Once: rings \(isToday ? "today" : "tomorrow"). " + pulses
        case .daily:
            return "Daily: every day. " + pulses
        case .weekdays:
            return "Weekdays: Monday to Friday. " + pulses
        case .weekends:
            return "Weekends: Saturday and Sunday. " + pulses
        case .custom:
            if draft.days.isEmpty { return "Custom: choose at least one day." }
            return "Custom: \(Weekday.describe(draft.days)). " + pulses
        }
    }

    // MARK: Rows

    private var rows: some View {
        VStack(spacing: 1) {
            HStack(spacing: 12) {
                Text("Label").font(.body).foregroundStyle(Color.textPrimary)
                TextField("Optional", text: $draft.label)
                    .multilineTextAlignment(.trailing)
                    .foregroundStyle(Color.textSecondary)
                    .submitLabel(.done)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Color.bgElevated)

            Toggle(isOn: $enabled) {
                Text("Enabled").font(.body).foregroundStyle(Color.textPrimary)
            }
            .tint(Color.statusArmed)
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .background(Color.bgElevated)

            if !isNew {
                Button { confirmDelete = true } label: {
                    HStack {
                        Text("Delete alarm").font(.body).foregroundStyle(Color.statusCritical)
                        Spacer()
                    }
                    .padding(.horizontal, 16)
                    .frame(minHeight: 52)
                    .background(Color.bgElevated)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .background(Color.lineHairline)
        .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        .padding(.horizontal, WL.buttonMargin)
    }

    private func save() {
        guard !(mode == .custom && draft.days.isEmpty) else { return }
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
        draft.hour = c.hour ?? 0
        draft.minute = c.minute ?? 0
        draft.label = draft.label.trimmingCharacters(in: .whitespacesAndNewlines)
        // New alarms are always on. When editing, the Enabled switch decides (it used to force on).
        draft.isEnabled = enabled
        engine.upsert(draft)
        dismiss()
    }
}
