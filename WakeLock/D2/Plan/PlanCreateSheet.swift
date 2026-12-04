// Direction 2 · Plan: create a commitment (Figma D2 · 2e "Create · sheet" 54:4414, 2f "Create ·
// confirm" 54:4514, 2i "Create sheet · SE 375" 54:4797; the D1 create flow it shares).
//
// Types offered come from `PlanFeatureGate` (UIFlags): with the flags OFF only what works in v1.2
// (Wake, Desk Lock, Work Lock, Sleep). Focus / Creator / Custom appear only with
// `UIFlags.focusCommitments` / `UIFlags.creatorWindows` ON, and then as a PREVIEW that can't be
// committed (no executor yet).
//
// Commit writes ONE `WakeSchedule` through the existing `AlarmEngine.upsert` (which arms it via
// reconcile). "More alarm options" opens the EXISTING alarm editor (`ScheduleEditorView`) with
// the draft, for alarm mode, escalation, labels and everything else it offers.
import SwiftUI

struct PlanCreateSheet: View {
    let drawnOnDial: Bool
    /// The day's commitments (for the confirm dial and the conflict line).
    let dayCommitments: [PlanCommitment]
    let onClose: () -> Void

    @EnvironmentObject private var engine: AlarmEngine
    @State private var draft: PlanDraft
    @State private var repeatPick: RepeatPick
    @State private var customDays: Set<Weekday>
    @State private var confirming = false
    @State private var showAlarmEditor = false
    @State private var editorSchedule: WakeSchedule?

    enum RepeatPick: Hashable { case once, weekdays, daily, custom }

    init(draft: PlanDraft, drawnOnDial: Bool, dayCommitments: [PlanCommitment], onClose: @escaping () -> Void) {
        self.drawnOnDial = drawnOnDial
        self.dayCommitments = dayCommitments
        self.onClose = onClose
        _draft = State(initialValue: draft)
        switch draft.repeatRule {
        case .once: _repeatPick = State(initialValue: .once)
        case .weekdays: _repeatPick = State(initialValue: .weekdays)
        case .daily: _repeatPick = State(initialValue: .daily)
        case .custom: _repeatPick = State(initialValue: .custom)
        }
        _customDays = State(initialValue: draft.repeatRule.days)
    }

    private var gate: PlanFeatureGate { D2EngineAdapter.planGate }
    private var style: D2Format.ClockStyle { D2EngineAdapter.clockStyle }

    private var resolvedDraft: PlanDraft {
        var d = draft
        switch repeatPick {
        case .once: d.repeatRule = .once
        case .weekdays: d.repeatRule = .weekdays
        case .daily: d.repeatRule = .daily
        case .custom: d.repeatRule = .custom(customDays)
        }
        return d
    }

    private var issues: [PlanDraft.Issue] { resolvedDraft.issues(gate: gate) }
    /// Issues that stop "Continue" (a preview type may still be reviewed).
    private var blocking: [PlanDraft.Issue] { issues.filter { $0 != .notEnforcedYet } }
    private var canCommit: Bool { issues.isEmpty && resolvedDraft.makeSchedule() != nil }

    var body: some View {
        Group {
            if confirming { confirmStep } else { detailsStep }
        }
        .sheet(isPresented: $showAlarmEditor, onDismiss: {
            // The existing editor saved it (it's in the engine now): the flow is done.
            if let id = editorSchedule?.id, engine.schedules.contains(where: { $0.id == id }) { onClose() }
        }) {
            if let s = editorSchedule { ScheduleEditorView(schedule: s, isNew: true) }
        }
    }

    // MARK: Step 1 · details (2e)

    private var detailsStep: some View {
        LISheet("New commitment", onClose: onClose) {
            VStack(alignment: .leading, spacing: LI.Space.s20) {
                TextField(draft.type.title, text: $draft.name)
                    .liFont(.body)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .padding(.horizontal, LI.Space.s16)
                    .frame(minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
                    .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                        .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                    .accessibilityLabel("Name")
                    .submitLabel(.done)

                if drawnOnDial {
                    Text(drawnLine).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                }

                section("Type") { typeChips }
                section(draft.type == .sleep ? "Bedtime and wake" : (draft.type.isAlarmBacked ? "Time" : "Start and end")) { timePickers }
                section("Repeat") {
                    LISegmented([(value: RepeatPick.once, title: "Once"), (value: RepeatPick.weekdays, title: "Weekdays"),
                                 (value: RepeatPick.daily, title: "Daily"), (value: RepeatPick.custom, title: "Custom")],
                                selection: $repeatPick)
                    if repeatPick == .custom { dayChips }
                }
                if !draft.type.functionsInV12 {
                    section("Strictness") {
                        LISegmented(Strictness.allCases.map { (value: $0, title: $0.title) }, selection: $draft.strictness)
                        Text(strictnessLine(draft.strictness))
                            .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if draft.type.isAlarmBacked {
                    Text(alarmLine).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if draft.type == .deskLock && engine.pairings.isEmpty {
                    note("No Mac is paired yet. Pair one in Settings before this session starts.", icon: .warning)
                }
                ForEach(issues, id: \.message) { i in
                    note(i.message, icon: i == .notEnforcedYet ? .info : .warning)
                }
            }
        } footer: {
            LIButton("Continue", variant: .primary) { confirming = true }
                .disabled(!blocking.isEmpty)
        }
    }

    private var drawnLine: String {
        let d = resolvedDraft
        return "\(PlanTime.text(d.startMinute, meridiem: false))–\(PlanTime.text(d.endMinute))\(D2Format.separator)\(D2Format.duration(minutes: d.durationMinutes))\(D2Format.separator)drawn on the dial"
    }

    private var alarmLine: String {
        let s = engine.settings
        return "Pulses every \(s.effectiveIntervalSeconds) s for up to \(s.durationMinutes) min. Alarm sound, escalation and spacing are under More alarm options and Settings."
    }

    private var typeChips: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: LI.Space.s8) { chips }
            VStack(alignment: .leading, spacing: LI.Space.s8) { chips }
        }
    }

    @ViewBuilder
    private var chips: some View {
        ForEach(gate.creatableTypes, id: \.self) { t in
            let on = draft.type == t
            Button {
                draft.type = t
                if t == .sleep, !(SleepTarget.minimumMinutes...SleepTarget.maximumMinutes).contains(draft.durationMinutes) {
                    draft.durationMinutes = engine.sleepTarget.minutes
                }
            } label: {
                HStack(spacing: LI.Space.s4) {
                    Image(systemName: PlanTime.icon(t).systemName).font(.footnote)
                    Text(t.functionsInV12 ? t.title : "\(t.title) · preview").liFont(.callout)
                }
                .foregroundStyle(on ? LI.Colors.textInverse : LI.Colors.textPrimary)
                .padding(.horizontal, LI.Space.s16)
                .frame(minHeight: LI.Space.hit)
                .background(Capsule().fill(on ? LI.Colors.accent : LI.Colors.surface2))
                .overlay(Capsule().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
        }
    }

    @ViewBuilder
    private var timePickers: some View {
        if draft.type.isAlarmBacked {
            DatePicker("Time", selection: minuteBinding(\.startMinute), displayedComponents: .hourAndMinute)
                .liFont(.body).tint(LI.Colors.accent)
        } else {
            DatePicker(draft.type == .sleep ? "Bedtime" : "Start", selection: startBinding, displayedComponents: .hourAndMinute)
                .liFont(.body).tint(LI.Colors.accent)
            DatePicker(draft.type == .sleep ? "Wake" : "End", selection: endBinding, displayedComponents: .hourAndMinute)
                .liFont(.body).tint(LI.Colors.accent)
        }
    }

    private func minuteBinding(_ kp: WritableKeyPath<PlanDraft, Int>) -> Binding<Date> {
        Binding(get: { PlanTime.date(minute: draft[keyPath: kp]) },
                set: { draft[keyPath: kp] = DayDialModel.snap(minute: Double(PlanTime.minute($0)), step: 1) })
    }

    /// Moving the start keeps the end where it is.
    private var startBinding: Binding<Date> {
        Binding(get: { PlanTime.date(minute: draft.startMinute) },
                set: { d in
                    let end = draft.endMinute
                    draft.startMinute = PlanTime.minute(d)
                    draft.durationMinutes = max(DayDialModel.normalized(end - draft.startMinute), DialDrag.minimumDurationMinutes)
                })
    }

    private var endBinding: Binding<Date> {
        Binding(get: { PlanTime.date(minute: draft.endMinute) },
                set: { d in
                    draft.durationMinutes = max(DayDialModel.normalized(PlanTime.minute(d) - draft.startMinute), DialDrag.minimumDurationMinutes)
                })
    }

    private var dayChips: some View {
        HStack(spacing: LI.Space.s4) {
            ForEach(Weekday.mondayFirst) { d in
                let on = customDays.contains(d)
                Button {
                    if on { customDays.remove(d) } else { customDays.insert(d) }
                } label: {
                    Text(d.initial).liFont(.callout)
                        .foregroundStyle(on ? LI.Colors.textInverse : LI.Colors.textPrimary)
                        .frame(maxWidth: .infinity, minHeight: LI.Space.hit)
                        .background(Circle().fill(on ? LI.Colors.accent : LI.Colors.surface2))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(d.shortName)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private func strictnessLine(_ s: Strictness) -> String {
        // GLOSSARY "Strictness — ending early" (binding).
        switch s {
        case .flexible: return "End early: tap End and confirm. Changes apply now. Emergency always available."
        case .committed: return "End early: hold 3 s and give a reason. Changes apply from the next occurrence. Emergency always available."
        case .lockedIn: return "No early end. Emergency only. Changes apply from tomorrow."
        }
    }

    // MARK: Step 2 · confirm (2f)

    private var confirmStep: some View {
        let d = resolvedDraft
        let probe = d.asCommitment
        let conflicts = d.type.functionsInV12 && d.type != .sleep ? []
            : PlanConflicts.check(dragged: probe, among: dayCommitments, style: style)
        let summary = d.summary(style: style, sequenceMinutes: engine.settings.durationMinutes,
                                intervalSeconds: engine.settings.effectiveIntervalSeconds, conflicts: conflicts)
        return VStack(spacing: 0) {
            HStack {
                LITextButton("Back", tone: .primary) { confirming = false }
                Spacer()
                Text("Confirm").liFont(.headline).foregroundStyle(LI.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                Spacer()
                LIIconButton(icon: .close, accessibilityLabel: "Close", action: onClose)
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.top, LI.Space.s16)
            ScrollView {
                VStack(alignment: .leading, spacing: LI.Space.s20) {
                    PlanDialView(commitments: dayCommitments + [PlanCommitment(id: "draft", type: d.type, title: probe.title,
                                                                                startMinute: d.startMinute,
                                                                                durationMinutes: d.type.isAlarmBacked ? DialDrag.minimumDurationMinutes : d.durationMinutes)],
                                 nowMinute: nil, selectedID: "draft", preview: nil, previewConflicts: false,
                                 center: PlanDialCenter(eyebrow: summary.eyebrow, primary: summary.time, detail: summary.detail))
                        .frame(maxWidth: .infinity)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: LI.Space.s8) {
                        ForEach(Array(summary.lines.enumerated()), id: \.offset) { i, line in
                            Text(line).liFont(i == 0 ? .headline : .callout)
                                .foregroundStyle(i == 0 ? LI.Colors.textPrimary : LI.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .padding(LI.Space.s16)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
                    .accessibilityElement(children: .combine)
                    if d.type.isAlarmBacked {
                        LIButton("More alarm options", icon: .alarm, variant: .ghost) {
                            editorSchedule = d.makeSchedule()
                            showAlarmEditor = editorSchedule != nil
                        }
                    }
                }
                .padding(.horizontal, LI.Space.margin)
                .padding(.vertical, LI.Space.s16)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: LI.Space.s8) {
                LIButton(canCommit ? "Commit" : "Preview only", icon: .lock, variant: .primary) { commit(d) }
                    .disabled(!canCommit)
                Text(summary.footnote).liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
            }
            .padding(.horizontal, LI.Space.s20)
            .padding(.bottom, LI.Space.s8)
        }
        .liSheetPresentation()
    }

    private func commit(_ d: PlanDraft) {
        guard canCommit, let s = d.makeSchedule() else { return }
        engine.upsert(s)
        onClose()
    }

    // MARK: Bits

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text(title).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary).accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func note(_ text: String, icon: LIIcon) -> some View {
        HStack(alignment: .top, spacing: LI.Space.s8) {
            Image(systemName: icon.systemName).foregroundStyle(icon == .warning ? LI.Colors.warning : LI.Colors.textSecondary)
                .accessibilityHidden(true)
            Text(text).liFont(.caption).foregroundStyle(LI.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}
