// Direction 2 · Plan: one commitment (D1 frame 20 "commitment editor" 55:4640, shared with D2 per
// board 55:4954). A summary of what it is and how it runs, with every change routed to the
// EXISTING editors and engine calls:
//   - "Edit time, repeat and alarm" → `ScheduleEditorView` (the full existing editor: time wheel,
//     repeat, label, type, dismissal device, alarm mode, escalation, bedtime, enable, delete);
//   - On / Off → `AlarmEngine.setEnabled`;
//   - Sleep: "Use recommended bedtime" → `useRecommendedBedtime`; target → `SleepTargetSheet`;
//   - "Skip or rest" → PlanSkipRestSheet.
// While a sequence runs (engine `isLocked`) the card says so; the existing editor keeps refusing
// dismissal / mode changes until it ends.
import SwiftUI

struct PlanCommitmentEditorSheet: View {
    let commitment: PlanCommitment
    let day: DayStamp
    let now: Date
    let openSkipRest: () -> Void
    let onClose: () -> Void
    /// Pushes the D2 alarm settings (sound, length, arming status) for this alarm. nil hides it.
    var openAlarmSettings: ((UUID) -> Void)? = nil

    @EnvironmentObject private var engine: AlarmEngine
    @State private var showScheduleEditor = false
    @State private var showSleepTarget = false

    /// The live schedule (it may have changed since the sheet opened).
    private var schedule: WakeSchedule? { D2EngineAdapter.planSchedule(engine, for: commitment) }
    private var locked: Bool { commitment.scheduleID.map { engine.isLocked($0, now: now) } ?? false }

    /// The live commitment, rebuilt from the schedule.
    private var live: PlanCommitment {
        guard let s = schedule else { return commitment }
        if commitment.type == .sleep {
            return PlanBuilder.sleepBand(for: [s], sleepTargetMinutes: engine.sleepTarget.minutes, lockedIDs: locked ? [s.id] : [])
                ?? commitment
        }
        return PlanBuilder.commitment(for: s, sequenceMinutes: engine.settings.durationMinutes, locked: locked)
    }

    var body: some View {
        let c = live
        LISheet(c.title, subtitle: c.type.title == c.title ? nil : c.type.title, onClose: onClose) {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                if locked {
                    statusCard("Running now", detail: "Its dismissal and alarm mode can change after it ends.")
                } else if schedule?.isEnabled == false {
                    statusCard("Turned off", detail: "It won't ring until you turn it back on.")
                }
                rows(c)
                if c.strictness != nil { looseningTable }
                actions(c)
            }
        } footer: {
            if c.type.isAlarmBacked, schedule != nil {
                LIButton("Edit time, repeat and alarm", icon: .alarm, variant: .primary) { showScheduleEditor = true }
            } else if c.type == .sleep, schedule != nil {
                LIButton("Edit wake-up and bedtime", icon: .moon, variant: .primary) { showScheduleEditor = true }
            }
        }
        .sheet(isPresented: $showScheduleEditor, onDismiss: {
            // Deleted in the existing editor: nothing left to show here.
            if schedule == nil { onClose() }
        }) {
            if let s = schedule { ScheduleEditorView(schedule: s, isNew: false) }
        }
        .sheet(isPresented: $showSleepTarget) { SleepTargetSheet() }
    }

    // MARK: Rows

    private func rows(_ c: PlanCommitment) -> some View {
        VStack(spacing: 0) {
            switch c.type {
            case .sleep:
                row("Bedtime", PlanTime.text(c.startMinute))
                row("Wake", PlanTime.text(c.endMinute))
                row("Sleep opportunity", D2Format.duration(minutes: c.durationMinutes))
                row("Bedtime set by", c.followsRecommendedBedtime ? "Your sleep target" : "You")
                row("Repeats", c.repeatDescription)
            case .wake, .deskLock, .workLock:
                row("Starts", PlanTime.text(c.startMinute))
                row("Runs", "up to \(engine.settings.durationMinutes) min, every \(engine.settings.effectiveIntervalSeconds) s")
                row("Repeats", c.repeatDescription)
                row("Ends with", endsWith(c.type))
                if let s = schedule { row("Sound", soundText(s)) }
                row("Exceptions", "None")
            case .focus, .creator, .custom:
                row("Starts", PlanTime.text(c.startMinute))
                row("Ends", PlanTime.text(c.endMinute))
                row("Repeats", c.repeatDescription)
                if let s = c.strictness { row("Strictness", s.title) }
                row("Exceptions", "None")
            }
        }
        .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
    }

    private func endsWith(_ t: PlanCommitmentType) -> String {
        switch t {
        case .deskLock: return engine.pairings.isEmpty ? "Your Mac · not paired" : "Your Mac · code or QR"
        case .workLock: return "I'M HERE on this iPhone"
        default: return "I'M UP on this iPhone"
        }
    }

    private func soundText(_ s: WakeSchedule) -> String {
        switch s.alarmMode {
        case .silent: return "Silent"
        case .audible: return "Audible"
        case .escalate: return "Silent, audible after \(s.escalateAfterMinutes) min"
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: LI.Space.s12) {
            Text(label).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
            Spacer(minLength: LI.Space.s8)
            Text(value).liFont(.callout).foregroundStyle(LI.Colors.textPrimary).multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, LI.Space.s16)
        .frame(minHeight: LI.Space.hit)
        .overlay(alignment: .bottom) { Rectangle().fill(LI.Colors.borderSubtle).frame(height: 1).padding(.leading, LI.Space.s16) }
        .accessibilityElement(children: .combine)
    }

    private func statusCard(_ title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: LIIcon.focus.systemName).foregroundStyle(LI.Colors.textPrimary).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: LI.Space.s2) {
                Text(title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(LI.Space.s16)
        .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.accentMuted))
        .accessibilityElement(children: .combine)
    }

    /// "LOOSENING WHILE ACTIVE" (window types only; flags ON).
    private var looseningTable: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text("Loosening while active").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            VStack(spacing: 0) {
                ForEach(PlanEditRules.looseningTable, id: \.0) { entry in row(entry.0.title, entry.1) }
            }
            .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
            Text("Tightening always applies now.").liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
        }
    }

    // MARK: Actions

    @ViewBuilder
    private func actions(_ c: PlanCommitment) -> some View {
        if let s = schedule {
            if c.type == .sleep {
                if !c.followsRecommendedBedtime {
                    LIButton("Use recommended bedtime", icon: .moon, variant: .secondary) {
                        engine.useRecommendedBedtime(for: s.id)
                    }
                }
                LIButton("Sleep target", icon: .moon, variant: .ghost) { showSleepTarget = true }
            } else {
                Toggle("On", isOn: Binding(get: { s.isEnabled }, set: { engine.setEnabled(s.id, $0) }))
                    .toggleStyle(LIToggleStyle())
                    .disabled(locked)
                LIButton("Skip or rest", icon: .calendar, variant: .ghost, action: openSkipRest)
                    .disabled(!s.isEnabled)
            }
            if let openAlarmSettings {
                LIButton("Sound and arming", icon: .alarm, variant: .ghost) { openAlarmSettings(s.id) }
                    .accessibilityHint("Opens this alarm's sound, length and arming status.")
            }
        }
    }
}
