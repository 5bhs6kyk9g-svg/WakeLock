// Add / Edit alarm sheet (Figma: Alarm 01 Add 16:2341, Alarm 02 Edit 16:2446).
// Time wheel, repeat chips with day chips, label, sequence (new) or enabled + delete (edit).
import SwiftUI

struct ScheduleEditorView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    @State private var draft: WakeSchedule
    @State private var time: Date
    @State private var mode: RepeatChoice
    @State private var enabled: Bool
    @State private var confirmDelete = false
    @State private var showVibration = false
    @State private var saveCount = 0
    @FocusState private var labelFocused: Bool

    init(schedule: WakeSchedule, isNew: Bool) {
        self.isNew = isNew
        _draft = State(initialValue: schedule)
        _time = State(initialValue: WakeSchedule.referenceDate(hour: schedule.hour, minute: schedule.minute))
        _mode = State(initialValue: RepeatChoice(days: schedule.days))
        _enabled = State(initialValue: isNew ? true : schedule.isEnabled)
    }

    private var isInvalid: Bool { mode == .custom && draft.days.isEmpty }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: isNew ? "New alarm" : "Edit alarm",
                        leading: (title: "Cancel", action: { dismiss() }),
                        trailing: (title: "Save", action: { save() }),
                        trailingDisabled: isInvalid)
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    WakeTimeWheel(time: $time)
                        .padding(.horizontal, WL.margin)
                        .padding(.top, 8)

                    RepeatPicker(mode: $mode, days: $draft.days, time: time)
                        .padding(.horizontal, WL.margin)
                        .padding(.top, 16)

                    rows.padding(.top, 28)
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .wlSheet()
        .sheet(isPresented: $showVibration) { VibrationView() }
        .confirmationDialog("Delete this alarm?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete alarm", role: .destructive) {
                engine.delete(draft.id)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(ClockFormat.short(time)) · \(Weekday.describe(draft.days)) will stop waking you. Other alarms aren't affected.")
        }
        .sensoryFeedback(.success, trigger: saveCount)
    }

    // MARK: Rows

    private var rows: some View {
        SheetRowGroup {
            SheetRow(title: "Label") {
                HStack(spacing: 8) {
                    TextField("Alarm", text: $draft.label)
                        .font(.body)
                        .multilineTextAlignment(.trailing)
                        .foregroundStyle(Color.textSecondary)
                        .submitLabel(.done)
                        .focused($labelFocused)
                        .accessibilityLabel("Label")
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(Color.textTertiary)
                        .accessibilityHidden(true)
                }
            }
            .onTapGesture { labelFocused = true }

            if isNew {
                Button { showVibration = true } label: {
                    SheetRow(title: "Sequence") {
                        RowValue(text: "\(WakeText.seconds(engine.settings.intervalSeconds)) · \(engine.settings.durationMinutes) min")
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Vibration settings. They apply to every alarm.")
            } else {
                SheetRow(title: "Enabled") {
                    Toggle("Enabled", isOn: $enabled)
                        .labelsHidden()
                        .tint(Color.statusArmed)
                }
                .accessibilityElement(children: .combine)

                Button { confirmDelete = true } label: {
                    SheetRow(title: "Delete alarm", titleColor: .statusCritical) { EmptyView() }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Asks for confirmation.")
            }
        }
        .padding(.horizontal, WL.buttonMargin)
    }

    // MARK: Save

    private func save() {
        guard !isInvalid else { return }
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
        var s = draft
        s.hour = c.hour ?? 0
        s.minute = c.minute ?? 0
        s.label = s.label.trimmingCharacters(in: .whitespacesAndNewlines)
        // A one-off has no repeat days; the engine picks its day (today or tomorrow) on save.
        if mode == .once { s.days = [] }
        // New alarms are always on. When editing, the Enabled switch decides.
        s.isEnabled = enabled
        saveCount += 1
        engine.upsert(s)
        dismiss()
    }
}
