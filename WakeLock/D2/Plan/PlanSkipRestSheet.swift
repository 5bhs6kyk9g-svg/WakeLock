// Direction 2 · Plan: "Skip or rest" (D1 frame 22, 55:4779, shared with D2; D2 · 2b "Make
// tomorrow a rest day"). Copy: GUIDANCE §5.17 ("A rest day is part of the plan"; never "a break
// from discipline").
//
// What works in v1.2 (audit in Shared/Core/D2/PlanExceptions.swift):
//  - Skipping a ONE-OFF alarm = turning it off with the existing `AlarmEngine.setEnabled(id, false)`.
//  - Skipping one day of a REPEATING alarm and rest days use the additive engine API approved on
//    5 Dec 2026 (`AlarmEngine.applyPlanException`, ARCHITECTURE §3.2). It stays behind
//    `PlanFlags.oneDaySkips` (= `UIFlags.oneDaySkips`, OFF) until the device tests pass; while OFF
//    those options are shown, explained and disabled: nothing pretends a repeating alarm was
//    skipped while it would still ring. The engine refuses a skip of a ringing / running
//    sequence or one starting within 60 s, and the refusal is shown here.
import SwiftUI

struct PlanSkipRestSheet: View {
    let day: DayStamp
    let commitment: PlanCommitment?
    let now: Date
    @Binding var exceptions: PlanExceptionLog
    let onClose: () -> Void

    @EnvironmentObject private var engine: AlarmEngine
    @State private var choice: Choice?
    @State private var refusal: String?

    enum Choice: Hashable { case skip, rest }

    private var cal: Calendar { .autoupdatingCurrent }
    private var style: D2Format.ClockStyle { D2EngineAdapter.clockStyle }

    private var dayDate: Date { cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? now }
    private var dayWord: String {
        if cal.isDate(dayDate, inSameDayAs: now) { return "today" }
        if cal.isDateInTomorrow(dayDate, relativeTo: now) { return "tomorrow" }
        return "on " + dayDate.formatted(.dateTime.weekday(.wide))
    }

    // MARK: Skip

    private enum SkipState: Equatable {
        case available(note: String, oneOff: Bool)
        case unavailable(reason: String)
    }

    private var skipState: SkipState? {
        guard let c = commitment else { return nil }
        if c.isLocked { return .unavailable(reason: "It's running. A skip is made before it starts.") }
        let start = cal.date(byAdding: .minute, value: c.startMinute, to: cal.startOfDay(for: dayDate)) ?? dayDate
        if PlanFlags.oneDaySkips, let id = c.scheduleID, exceptions.isSkipped(id.uuidString, on: day) {
            return .available(note: "Skipped. Undo it to arm this day again.", oneOff: false)
        }
        switch PlanSkipRules.v12Path(for: c) {
        case .turnOffOneOff:
            guard now < start else { return .unavailable(reason: "It has already started.") }
            return .available(note: "Turns this one-off alarm off. It won't ring and isn't counted as missed.", oneOff: true)
        case .needsEngineSupport:
            guard PlanFlags.oneDaySkips else {
                return .unavailable(reason: "Skipping one day of a repeating alarm isn't available yet. To stop it, turn it off in its editor and back on later.")
            }
            let verdict = PlanSkipRules.canSkip(strictness: c.strictness, start: start, now: now,
                                                skipsThisWeek: exceptions.skipsInWeek(containing: day, calendar: cal),
                                                calendar: cal, style: style)
            switch verdict {
            case .allowed(let note): return .available(note: note, oneOff: false)
            case .refused(let reason): return .unavailable(reason: reason)
            }
        case .notAvailable:
            return .unavailable(reason: "Not available in this version.")
        }
    }

    // MARK: Rest

    private var paused: [PlanCommitment] {
        PlanSkipRules.pausedByRestDay(D2EngineAdapter.planCommitments(engine, on: day, now: now))
    }

    private var restAvailable: Bool { PlanFlags.oneDaySkips }

    // MARK: Body

    var body: some View {
        LISheet("Skip or rest", subtitle: dayDate.formatted(.dateTime.weekday(.wide).day().month(.wide)), onClose: onClose) {
            VStack(alignment: .leading, spacing: LI.Space.s12) {
                if let c = commitment, let state = skipState {
                    switch state {
                    case .available(let note, _):
                        option(.skip, title: "Skip \(c.title) \(dayWord)", detail: note, enabled: true)
                    case .unavailable(let reason):
                        option(.skip, title: "Skip \(c.title) \(dayWord)", detail: reason, enabled: false)
                    }
                }
                option(.rest, title: "Rest day \(dayWord)", detail: restDetail, enabled: restAvailable)
                Text(restAvailable ? "Recorded as skipped or rest: neither kept nor missed, and streaks carry on. A rest day is part of the plan."
                     : "A rest day is part of the plan. Sleep and Wake stay on rest days.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let refusal {
                    Text(refusal)
                        .liFont(.caption).foregroundStyle(LI.Colors.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isStaticText)
                }
            }
        } footer: {
            LIButton(footerTitle, variant: .primary, action: apply)
                .disabled(choice == nil)
        }
        .onAppear {
            if case .available? = skipState { choice = .skip } else if restAvailable { choice = .rest }
        }
    }

    private var restDetail: String {
        let names = paused.map(\.title)
        let what = names.isEmpty ? "Desk, Focus and Creator pause." : "Pauses \(ListFormatter.localizedString(byJoining: names))."
        guard restAvailable else {
            return what + " Sleep and Wake stay. Rest days aren't available yet."
        }
        return what + " Sleep and Wake stay."
    }

    private var footerTitle: String {
        switch choice {
        case .skip?:
            if PlanFlags.oneDaySkips, let id = commitment?.scheduleID, exceptions.isSkipped(id.uuidString, on: day) {
                return "Undo skip"
            }
            return "Skip \(commitment?.title ?? "") \(dayWord)"
        case .rest?: return exceptions.isRestDay(day) ? "Undo rest day" : "Make it a rest day"
        case nil: return "Choose an option"
        }
    }

    private func option(_ value: Choice, title: String, detail: String, enabled: Bool) -> some View {
        let on = choice == value
        return Button { if enabled { choice = value } } label: {
            HStack(alignment: .top, spacing: LI.Space.s12) {
                Image(systemName: on ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(enabled ? LI.Colors.textPrimary : LI.Colors.textTertiary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: LI.Space.s2) {
                    Text(title).liFont(.headline).foregroundStyle(enabled ? LI.Colors.textPrimary : LI.Colors.textSecondary)
                    Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(LI.Space.s16)
            .frame(minHeight: LI.Space.hit)
            .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
            .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                .strokeBorder(on ? LI.Colors.accent : LI.Colors.borderSubtle, lineWidth: on ? LI.Stroke.control : LI.Stroke.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Saves through the engine (which re-arms). On a refusal the sheet stays open with the reason.
    private func save(_ change: PlanSkipLock.Change) -> Bool {
        if let reason = engine.applyPlanException(change) {
            refusal = reason
            return false
        }
        refusal = nil
        exceptions = PlanExceptionStore.load()
        return true
    }

    private func apply() {
        switch choice {
        case .skip?:
            guard let c = commitment, let id = c.scheduleID, case .available(_, let oneOff)? = skipState else { return }
            if oneOff {
                engine.setEnabled(id, false)          // existing, validated path
            } else if PlanFlags.oneDaySkips {
                let kind = PlanException.Kind.skip(commitmentID: id.uuidString)
                let change: PlanSkipLock.Change = exceptions.isSkipped(id.uuidString, on: day) ? .remove(kind, day) : .add(kind, day)
                guard save(change) else { return }
            }
        case .rest?:
            guard PlanFlags.oneDaySkips else { return }
            guard save(exceptions.isRestDay(day) ? .remove(.restDay, day) : .add(.restDay, day)) else { return }
        case nil:
            return
        }
        onClose()
    }
}
