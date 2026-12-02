// Add / Edit alarm sheet (Figma: Alarm 01 Add 16:2341, Alarm 02 Edit 16:2446).
// Time wheel, repeat chips with day chips, label, sequence (new) or enabled + delete (edit).
import SwiftUI

struct ScheduleEditorView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss

    let isNew: Bool
    /// The schedule as it was when the sheet opened, to detect unsaved changes.
    private let original: WakeSchedule
    @State private var draft: WakeSchedule
    @State private var time: Date
    @State private var mode: RepeatChoice
    @State private var enabled: Bool
    @State private var confirmDelete = false
    @State private var confirmDiscard = false
    @State private var showVibration = false
    @State private var saveCount = 0
    @FocusState private var labelFocused: Bool

    init(schedule: WakeSchedule, isNew: Bool) {
        self.isNew = isNew
        self.original = schedule
        _draft = State(initialValue: schedule)
        _time = State(initialValue: WakeSchedule.referenceDate(hour: schedule.hour, minute: schedule.minute))
        _mode = State(initialValue: RepeatChoice(days: schedule.days))
        _enabled = State(initialValue: isNew ? true : schedule.isEnabled)
    }

    private var isInvalid: Bool { mode == .custom && draft.days.isEmpty }

    /// True once anything differs from what the sheet opened with.
    private var hasChanges: Bool {
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
        if (c.hour ?? 0) != original.hour || (c.minute ?? 0) != original.minute { return true }
        if draft.label.trimmingCharacters(in: .whitespacesAndNewlines) != original.label { return true }
        let days: Set<Weekday> = mode == .once ? [] : draft.days
        if days != original.days { return true }
        if !isNew && enabled != original.isEnabled { return true }
        return false
    }

    private func cancel() {
        if hasChanges { confirmDiscard = true } else { dismiss() }
    }

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: isNew ? "New alarm" : "Edit alarm",
                        leading: (title: "Cancel", action: { cancel() }),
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

                    notes
                        .padding(.horizontal, WL.margin)
                        .padding(.top, 16)
                }
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .wlSheet()
        // Swipe-down can't silently throw edits away: with changes, it's blocked and Cancel asks.
        .interactiveDismissDisabled(hasChanges)
        .sheet(isPresented: $showVibration) { VibrationView() }
        .confirmationDialog("Discard your changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard changes", role: .destructive) { dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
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
                    SheetRow(title: "Vibration") {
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

    // MARK: Notes

    /// U6 (a back-to-back alarm merges with the one before) and U4 (Clock/Sleep alarms).
    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let before = mergesAfter {
                Text("Starts right after your \(ClockFormat.short(before.timeDate)) alarm, so they run as one sequence and one I'M UP ends both.")
                    .foregroundStyle(Color.statusWarning)
            }
            if isNew {
                Text("Vibration settings apply to every alarm.")
            }
            Text("Avoid a Clock or Sleep alarm in the same minute: iOS may show only one of them. For an audible backup, set it at least 2 minutes after this alarm.")
        }
        .font(.footnote)
        .foregroundStyle(Color.textTertiary)
        .fixedSize(horizontal: false, vertical: true)
    }

    /// Another enabled alarm on a shared day whose sequence ends no more than one interval
    /// before this one starts (same day, no midnight wrap), so the two merge into one sequence.
    private var mergesAfter: WakeSchedule? {
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
        let start = ((c.hour ?? 0) * 60 + (c.minute ?? 0)) * 60
        let days: Set<Weekday> = mode == .once ? [] : draft.days
        guard !days.isEmpty else { return nil }
        let span = engine.settings.durationMinutes * 60
        let gap = engine.settings.intervalSeconds
        return engine.schedules.first { other in
            guard other.id != draft.id, other.isEnabled, !other.days.isDisjoint(with: days) else { return false }
            let otherStart = (other.hour * 60 + other.minute) * 60
            return otherStart < start && start <= otherStart + span + gap
        }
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
