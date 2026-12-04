// Direction 2 · Plan tab root (Figma page 06: D2 · 2a Today edit 54:2398, 2b Tomorrow 54:2513,
// 2c Week 54:2662, 2d draw arc 54:2814, 2g conflict while dragging 54:4593). Replaces
// `PlanPlaceholderView` with the same initializer, so the shell swaps one line:
//
//     PlanRootView(sheet: $sheet, path: $planPath)
//
// Everything the placeholder offered stays reachable: every alarm (list + full existing editor),
// "Add alarm" (+), Sleep target and bedtime, Wind-down reminders, Settings (gear).
//
// Writes: a dial gesture is STAGED first ("Nothing changes until you choose"); Save applies one
// existing engine call (`upsert` / `setManualBedtime`) chosen by the pure `PlanEdit.outcome`.
// Commitments that are running or ringing have no handles (engine `isLocked`).
import SwiftUI

struct PlanRootView: View {
    @Binding var sheet: D2Sheet?
    @Binding var path: [D2Route]

    var body: some View {
        TimelineView(.everyMinute) { context in
            PlanScreen(now: context.date, sheet: $sheet, path: $path)
        }
    }
}

/// Sheets owned by the Plan tab.
enum PlanSheet: Identifiable {
    case create(PlanDraft, drawn: Bool)
    case edit(PlanCommitment, day: DayStamp)
    case skipRest(day: DayStamp, commitment: PlanCommitment?)
    /// Figma 2h (flags ON only).
    case nested(child: PlanCommitment, parent: PlanCommitment, siblings: [PlanCommitment])

    var id: String {
        switch self {
        case .create(let d, let drawn): return "create-\(d.startMinute)-\(d.durationMinutes)-\(drawn)"
        case .edit(let c, let day): return "edit-\(c.id)-\(day.year)-\(day.month)-\(day.day)"
        case .skipRest(let day, let c): return "skip-\(day.year)-\(day.month)-\(day.day)-\(c?.id ?? "rest")"
        case .nested(let child, let parent, _): return "nested-\(child.id)-\(parent.id)"
        }
    }
}

private struct PlanScreen: View {
    let now: Date
    @Binding var sheet: D2Sheet?
    @Binding var path: [D2Route]

    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var selection: PlanDaySelection = .today
    /// A day opened from the Week list.
    @State private var weekDay: DayStamp?
    @State private var selectedID: String?
    @State private var drag: DragState?
    @State private var drawing: Drawing?
    @State private var pending: PendingChange?
    @State private var conflict: ConflictContext?
    @State private var message: String?
    @State private var planSheet: PlanSheet?
    @State private var exceptions = PlanExceptionStore.load()

    private var cal: Calendar { .autoupdatingCurrent }
    private var style: D2Format.ClockStyle { D2EngineAdapter.clockStyle }

    struct DragState: Equatable {
        var original: PlanCommitment
        var handle: DialDrag.Handle
        var current: PlanCommitment
    }

    struct Drawing: Equatable {
        var start: Int
        var duration: Int
    }

    struct PendingChange: Equatable {
        var original: PlanCommitment
        var current: PlanCommitment
        var outcome: PlanEditOutcome
    }

    struct ConflictContext: Equatable {
        var conflict: PlanConflict
        var dragged: PlanCommitment
        var original: PlanCommitment
        var handle: DialDrag.Handle
        var isDraft: Bool
    }

    // MARK: Day

    private var day: DayStamp? {
        switch selection {
        case .today: return PlanBuilder.day(offset: 0, from: now, calendar: cal)
        case .tomorrow: return PlanBuilder.day(offset: 1, from: now, calendar: cal)
        case .week: return weekDay
        }
    }

    private var isToday: Bool { day == PlanBuilder.day(offset: 0, from: now, calendar: cal) }
    private var isTomorrow: Bool { day == PlanBuilder.day(offset: 1, from: now, calendar: cal) }

    private func commitments(_ day: DayStamp) -> [PlanCommitment] {
        D2EngineAdapter.planCommitments(engine, on: day, now: now)
    }

    private var prefersList: Bool {
        DialListModel.prefersList(isAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize, isVoiceOverRunning: voiceOver)
    }

    // MARK: Body

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s20) {
                header
                LISegmented(PlanDaySelection.allCases.map { (value: $0, title: $0.title) }, selection: $selection)
                if let day {
                    if selection == .week {
                        LITextButton("Week", icon: nil, tone: .secondary) { weekDay = nil; clearInteraction() }
                            .accessibilityLabel("Back to the week")
                    }
                    dayContent(day)
                } else {
                    weekList
                }
                moreLinks
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s32)
        }
        .scrollBounceBehavior(.basedOnSize)
        .scrollDisabled(drag != nil || drawing != nil)
        .toolbar(.hidden, for: .navigationBar)
        .liScreen()
        .onChange(of: selection) { _, _ in clearInteraction() }
        .sheet(item: $planSheet) { s in sheetView(s) }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: LI.Space.s8) {
            Text("Plan").liFont(.titleL).foregroundStyle(LI.Colors.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer(minLength: LI.Space.s8)
            LIIconButton(icon: .plus, accessibilityLabel: "New commitment") { openCreate() }
            LIIconButton(icon: .gear, accessibilityLabel: "Settings") { path.append(.settings) }
        }
        .padding(.top, LI.Space.s8)
    }

    // MARK: One day (2a / 2b)

    @ViewBuilder
    private func dayContent(_ day: DayStamp) -> some View {
        let cs = commitments(day)
        if prefersList {
            listFallback(cs, day: day)
        } else {
            PlanDialView(commitments: cs, nowMinute: isToday ? D2Format.minuteOfDay(now, calendar: cal) : nil,
                         selectedID: selectedID, preview: preview, previewConflicts: conflict != nil,
                         center: center(cs, day: day),
                         onSelect: { id in
                             guard drag == nil, pending == nil, conflict == nil else { return }
                             selectedID = id
                             message = nil
                         },
                         onHandleChanged: { c, h, m in handleChanged(c, h, m) },
                         onHandleEnded: { handleEnded(cs) },
                         onDrawChanged: { a, f in drawChanged(a, f) },
                         onDrawEnded: { drawEnded(cs) })
                .frame(maxWidth: .infinity)
                .sensoryFeedback(.selection, trigger: preview?.startMinute ?? -1)
                .sensoryFeedback(.selection, trigger: preview?.durationMinutes ?? -1)
            Text(drawing != nil ? "Long-press empty ring, then drag. Release to name it."
                 : "Drag a handle to move it. Long-press empty ring to add.")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .multilineTextAlignment(.center).frame(maxWidth: .infinity)
            if let d = drawing {
                infoCard(PlanDrawing.fitLine(start: d.start, duration: d.duration, among: cs, style: style), icon: .info)
            }
        }
        if let message { infoCard(message, icon: .warning, tone: .warning) }
        if let ctx = conflict { conflictPanel(ctx) }
        if let p = pending { pendingBar(p) }
        if let selected = cs.first(where: { $0.id == selectedID }), pending == nil, conflict == nil, !prefersList {
            selectionActions(selected, day: day)
        }
        if !prefersList { shortItems(cs, day: day) }
        if isTomorrow { tomorrowExtras(cs, day: day) }
        offList
    }

    private var preview: PlanCommitment? {
        if let d = drag { return d.current }
        if let p = pending { return p.current }
        if let c = conflict { return c.dragged }
        if let d = drawing {
            return PlanCommitment(id: "draft", type: .custom, title: "New", startMinute: d.start, durationMinutes: d.duration)
        }
        return nil
    }

    private func center(_ cs: [PlanCommitment], day: DayStamp) -> PlanDialCenter {
        if let d = drawing {
            return PlanDialCenter(eyebrow: "New · drawing",
                                  primary: "\(PlanTime.text(d.start, meridiem: false))–\(PlanTime.text(d.start + d.duration, meridiem: false))",
                                  detail: "\(D2Format.duration(minutes: d.duration))\(D2Format.separator)snaps to 5 min")
        }
        if let ctx = conflict {
            return PlanDialCenter(eyebrow: ctx.conflict.eyebrow, primary: D2Format.duration(minutes: ctx.conflict.overlapMinutes),
                                  detail: ctx.conflict.detail, tone: .warning)
        }
        if let c = preview ?? cs.first(where: { $0.id == selectedID }) {
            return PlanDialCenter(eyebrow: c.title + D2Format.separator + "selected", primary: PlanTime.range(c),
                                  detail: detailLine(c))
        }
        let date = cal.date(from: DateComponents(year: day.year, month: day.month, day: day.day)) ?? now
        let eyebrow = date.formatted(.dateTime.weekday(.wide).day())
        let counted = cs.filter { $0.type != .sleep }
        if let wake = counted.first(where: { $0.type == .wake }) {
            let n = counted.count
            return PlanDialCenter(eyebrow: eyebrow, primary: PlanTime.text(wake.startMinute),
                                  detail: "Wake\(D2Format.separator)\(n == 1 ? "1 commitment" : "\(n) commitments")", tone: .normal)
        }
        return PlanDialCenter(eyebrow: eyebrow, primary: counted.isEmpty ? "Free" : "\(counted.count)",
                              detail: counted.isEmpty ? "Nothing planned" : (counted.count == 1 ? "commitment" : "commitments"),
                              tone: .normal)
    }

    private func detailLine(_ c: PlanCommitment) -> String {
        switch c.type {
        case .wake, .deskLock, .workLock:
            var parts = [c.type.title, c.repeatDescription]
            if c.isLocked { parts.append("running") }
            return parts.joined(separator: D2Format.separator)
        case .sleep:
            return [D2Format.duration(minutes: c.durationMinutes),
                    c.followsRecommendedBedtime ? "Recommended bedtime" : "Your own bedtime"].joined(separator: D2Format.separator)
        case .focus, .creator, .custom:
            return [D2Format.duration(minutes: c.durationMinutes), c.strictness?.title, c.repeatDescription]
                .compactMap { $0 }.joined(separator: D2Format.separator)
        }
    }

    // MARK: Gestures → staged changes

    private func handleChanged(_ c: PlanCommitment, _ h: DialDrag.Handle, _ finger: Double) {
        guard pending == nil, conflict == nil else { return }
        if drag?.original.id != c.id || drag?.handle != h {
            drag = DragState(original: c, handle: h, current: c)
            selectedID = c.id
            message = nil
        }
        guard let d = drag else { return }
        var target = finger
        if h == .move && !d.original.type.isAlarmBacked { target -= Double(d.original.durationMinutes) / 2 }
        drag?.current = d.original.with(DialDrag.apply(d.original.dialItem, handle: h, toMinute: target))
    }

    private func handleEnded(_ cs: [PlanCommitment]) {
        guard let d = drag else { return }
        drag = nil
        let others = cs.filter { $0.id != d.original.id }
        if let first = PlanConflicts.check(dragged: d.current, among: others, style: style).first {
            conflict = ConflictContext(conflict: first, dragged: d.current, original: d.original, handle: d.handle, isDraft: false)
            return
        }
        stage(original: d.original, current: d.current, handle: d.handle)
    }

    private func stage(original: PlanCommitment, current: PlanCommitment, handle: DialDrag.Handle) {
        let outcome = PlanEdit.outcome(commitment: original, handle: handle, moved: current.dialItem,
                                       schedule: D2EngineAdapter.planSchedule(engine, for: original))
        switch outcome {
        case .unchanged:
            pending = nil
        case .refused(let r):
            pending = nil
            message = r.message
        case .save, .manualBedtime:
            pending = PendingChange(original: original, current: current, outcome: outcome)
        }
    }

    private func drawChanged(_ anchor: Double, _ finger: Double) {
        guard drag == nil, pending == nil, conflict == nil else { return }
        let a = PlanDrawing.arc(from: anchor, to: finger)
        drawing = Drawing(start: a.start, duration: a.duration)
        selectedID = nil
        message = nil
    }

    private func drawEnded(_ cs: [PlanCommitment]) {
        guard let d = drawing else { return }
        let sleepish = d.duration >= SleepTarget.minimumMinutes && d.duration <= SleepTarget.maximumMinutes
        let draft = PlanDraft(type: sleepish ? .sleep : .wake, startMinute: d.start, durationMinutes: d.duration)
        let probeType: PlanCommitmentType = sleepish ? .sleep
            : (D2EngineAdapter.planGate.creatorWindows && d.duration < DayDialModel.arcThresholdMinutes ? .creator : .custom)
        let probe = PlanCommitment(id: "draft", type: probeType, title: "New",
                                   startMinute: d.start, durationMinutes: d.duration)
        if sleepish == false, let first = PlanConflicts.check(dragged: probe, among: cs, style: style).first {
            conflict = ConflictContext(conflict: first, dragged: probe, original: probe, handle: .move, isDraft: true)
            drawing = nil
            return
        }
        drawing = nil
        planSheet = .create(draft, drawn: true)
    }

    private func clearInteraction() {
        drag = nil; drawing = nil; pending = nil; conflict = nil; message = nil; selectedID = nil
    }

    // MARK: Pending change bar

    private func pendingBar(_ p: PendingChange) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            Text(pendingText(p)).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(p.original.isOneOff ? "Applies to this one-off only."
                 : "Applies to every day it repeats: \(p.original.repeatDescription).")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            HStack(spacing: LI.Space.s12) {
                LIButton("Cancel", variant: .secondary) { pending = nil }
                LIButton("Save", icon: .check, variant: .primary) {
                    message = D2EngineAdapter.planApply(p.outcome, engine: engine)
                    pending = nil
                }
            }
        }
        .padding(LI.Space.s16)
        .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(LI.Colors.surface1))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
            .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
    }

    private func pendingText(_ p: PendingChange) -> String {
        switch p.outcome {
        case .manualBedtime(let bed, _):
            return "Bedtime \(PlanTime.text(bed.minutes)), your own. Wake stays at \(PlanTime.text(p.original.endMinute))."
        case .save(let s):
            if p.original.type == .sleep {
                return "Wake \(PlanTime.text(s.hour * 60 + s.minute)). Bedtime \(s.effectiveBedtimeMode == .manual ? "stays at \(PlanTime.text(p.original.startMinute))" : "follows your sleep target")."
            }
            return "Move \(p.original.title) from \(PlanTime.text(p.original.startMinute)) to \(PlanTime.text(s.hour * 60 + s.minute))."
        default:
            return ""
        }
    }

    // MARK: Conflict (2g)

    private func conflictPanel(_ ctx: ConflictContext) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            infoCard(ctx.conflict.explanation, icon: .warning, tone: .warning)
            ForEach(Array(ctx.conflict.resolutions.enumerated()), id: \.element.id) { i, r in
                LIButton(r.title, variant: i == 0 ? .secondary : .ghost) { choose(r, ctx) }
            }
            Text("Nothing changes until you choose.")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary).frame(maxWidth: .infinity)
            LITextButton("Cancel", tone: .secondary) { conflict = nil }
                .frame(maxWidth: .infinity)
        }
    }

    private func choose(_ r: PlanResolution, _ ctx: ConflictContext) {
        conflict = nil
        let cs = day.map { commitments($0) } ?? []
        if r.kind == .nestInside, let child = r.changed.first,
           let parent = cs.first(where: { $0.id == child.parentID }) {
            planSheet = .nested(child: child, parent: parent, siblings: cs.filter { $0.parentID == parent.id })
            return
        }
        if ctx.isDraft {
            let changedDraft = r.changed.first { $0.id == "draft" } ?? ctx.dragged
            let sleepish = changedDraft.type == .sleep
            planSheet = .create(PlanDraft(type: sleepish ? .sleep : .wake, startMinute: changedDraft.startMinute,
                                          durationMinutes: changedDraft.durationMinutes), drawn: true)
            // A resolution that moves a STORED commitment is staged like a drag.
            for other in r.changed where other.id != "draft" {
                if let orig = cs.first(where: { $0.id == other.id }) {
                    stage(original: orig, current: other, handle: Self.inferHandle(orig, other))
                }
            }
            return
        }
        for changed in r.changed {
            if changed.id == ctx.dragged.id {
                stage(original: ctx.original, current: changed, handle: Self.inferHandle(ctx.original, changed))
            } else if let orig = cs.first(where: { $0.id == changed.id }) {
                stage(original: orig, current: changed, handle: Self.inferHandle(orig, changed))
            }
        }
    }

    static func inferHandle(_ a: PlanCommitment, _ b: PlanCommitment) -> DialDrag.Handle {
        let startMoved = a.startMinute != b.startMinute, endMoved = a.endMinute != b.endMinute
        if startMoved && endMoved { return .move }
        return startMoved ? .start : .end
    }

    // MARK: Selection actions

    private func selectionActions(_ c: PlanCommitment, day: DayStamp) -> some View {
        HStack(spacing: LI.Space.s12) {
            LIButton(c.type == .sleep ? "Edit sleep" : "Edit", icon: PlanTime.icon(c.type), variant: .secondary) {
                planSheet = .edit(c, day: day)
            }
            if c.type != .sleep {
                LIButton("Skip or rest", variant: .ghost) { planSheet = .skipRest(day: day, commitment: c) }
            }
        }
    }

    // MARK: Lists

    @ViewBuilder
    private func shortItems(_ cs: [PlanCommitment], day: DayStamp) -> some View {
        let shorts = cs.filter { $0.dialItem.isShort || $0.parentID != nil }
        VStack(alignment: .leading, spacing: 0) {
            Text("Short items · under 30 min").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                .padding(.bottom, LI.Space.s4)
            if shorts.isEmpty {
                Text("Nothing short planned.").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .padding(.vertical, LI.Space.s12)
            }
            ForEach(shorts) { c in
                Button { planSheet = .edit(c, day: day) } label: {
                    LIShortItemRow(time: PlanTime.text(c.startMinute), title: c.title,
                                   detail: [c.type == .wake && c.title == c.type.title ? nil : c.type.title, c.repeatDescription]
                                       .compactMap { $0 }.joined(separator: D2Format.separator),
                                   trailing: c.isLocked ? "Running" : D2Format.duration(minutes: c.durationMinutes),
                                   isNext: c.id == selectedID)
                }
                .buttonStyle(.plain)
                .accessibilityHint("Opens the commitment.")
            }
            LITextButton("Add a short item", icon: .plus, tone: .primary) { openCreate() }
                .frame(minHeight: LI.Space.hit)
        }
    }

    @ViewBuilder
    private var offList: some View {
        let off = engine.schedules.filter { !$0.isEnabled }
        if !off.isEmpty {
            VStack(alignment: .leading, spacing: 0) {
                Text("Turned off").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    .padding(.bottom, LI.Space.s4)
                ForEach(off) { s in
                    let c = PlanBuilder.commitment(for: s, sequenceMinutes: engine.settings.durationMinutes, locked: false)
                    Button { planSheet = .edit(c, day: day ?? DayStamp(now, calendar: cal)) } label: {
                        LIShortItemRow(time: PlanTime.text(c.startMinute), title: c.title, detail: c.repeatDescription, trailing: "Off")
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the commitment.")
                }
            }
        }
    }

    private func tomorrowExtras(_ cs: [PlanCommitment], day: DayStamp) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s16) {
            if cs.contains(where: { !$0.isOneOff }) {
                Text("Changes to a repeating commitment apply to every day it repeats.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            }
            LIReadinessRow(model: TodayResolver.resolve(D2EngineAdapter.todayInputs(engine, now: now)).readiness) {
                sheet = .readiness
            }
            LIButton("Make tomorrow a rest day", icon: .moon, variant: .ghost) {
                planSheet = .skipRest(day: day, commitment: nil)
            }
        }
    }

    private func listFallback(_ cs: [PlanCommitment], day: DayStamp) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(PlanListModel.rows(cs, style: style)) { row in
                let c = cs.first { $0.id == row.id }
                Button { if let c { planSheet = .edit(c, day: day) } } label: {
                    LIShortItemRow(time: row.time, title: row.title, detail: row.detail, trailing: row.trailing)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityHint(row.isAdjustable ? "Swipe up or down to move it by 5 minutes. Double-tap to open." : "Double-tap to open.")
                .accessibilityAdjustableAction { direction in
                    guard let c, row.isAdjustable else { return }
                    let base = pending?.original.id == c.id ? (pending?.current ?? c) : c
                    let steps = direction == .increment ? 1 : -1
                    if let moved = PlanListModel.nudge(base, steps: steps) {
                        stage(original: c, current: moved, handle: .move)
                    }
                }
            }
            if cs.isEmpty {
                Text("Nothing planned.").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
            }
        }
    }

    // MARK: Week (2c)

    private var weekList: some View {
        VStack(spacing: 0) {
            ForEach(D2EngineAdapter.planWeekRows(engine, now: now, restDays: PlanFlags.oneDaySkips ? exceptions.restDays : [])) { row in
                Button { openWeekDay(row.day) } label: {
                    HStack(spacing: LI.Space.s16) {
                        PlanMiniDial(items: row.items)
                        VStack(alignment: .leading, spacing: LI.Space.s2) {
                            Text(row.title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                            Text(row.detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        }
                        Spacer(minLength: LI.Space.s8)
                        Image(systemName: LIIcon.chevron.systemName).font(.footnote.weight(.semibold))
                            .foregroundStyle(LI.Colors.textTertiary)
                    }
                    .padding(.vertical, LI.Space.s12)
                    .padding(.horizontal, row.isToday ? LI.Space.s8 : 0)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                        .fill(row.isToday ? LI.Colors.surface1 : Color.clear))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.accessibilityLabel)
                .accessibilityHint("Opens the day.")
                .accessibilityAddTraits(.isButton)
            }
        }
    }

    private func openWeekDay(_ d: DayStamp) {
        clearInteraction()
        if d == PlanBuilder.day(offset: 0, from: now, calendar: cal) { selection = .today }
        else if d == PlanBuilder.day(offset: 1, from: now, calendar: cal) { selection = .tomorrow }
        else { weekDay = d }
    }

    // MARK: Other links (kept from the phase-1 Plan)

    private var moreLinks: some View {
        VStack(spacing: LI.Space.s12) {
            // Sleep (WakeLock/D2/Sleep): sleep target, bedtime, wind-down reminders and bedtime
            // blocking, pushed on the Plan stack.
            LIButton("Sleep and wind down", icon: .moon, variant: .ghost) { path.append(.sleep(nil)) }
        }
    }

    // MARK: Helpers

    private func infoCard(_ text: String, icon: LIIcon, tone: PlanDialCenter.Tone = .normal) -> some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: icon.systemName)
                .foregroundStyle(tone == .warning ? LI.Colors.warning : LI.Colors.textSecondary)
                .accessibilityHidden(true)
            Text(text).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(LI.Space.s16)
        .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
            .fill(tone == .warning ? LI.Colors.warningMuted : LI.Colors.surface1))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
            .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }

    private func openCreate() {
        clearInteraction()
        // Default: the next half hour.
        let m = D2Format.minuteOfDay(now, calendar: cal)
        let start = DayDialModel.normalized((m / 30 + 1) * 30)
        planSheet = .create(PlanDraft(type: .wake, startMinute: start, durationMinutes: 30), drawn: false)
    }

    @ViewBuilder
    private func sheetView(_ s: PlanSheet) -> some View {
        switch s {
        case .create(let draft, let drawn):
            PlanCreateSheet(draft: draft, drawnOnDial: drawn, dayCommitments: day.map { commitments($0) } ?? [],
                            onClose: { planSheet = nil })
        case .edit(let c, let day):
            PlanCommitmentEditorSheet(commitment: c, day: day, now: now,
                                      openSkipRest: { planSheet = .skipRest(day: day, commitment: c) },
                                      onClose: { planSheet = nil },
                                      openAlarmSettings: { id in
                                          planSheet = nil
                                          path.append(.alarm(id))
                                      })
        case .skipRest(let day, let c):
            PlanSkipRestSheet(day: day, commitment: c, now: now, exceptions: $exceptions,
                              onClose: { planSheet = nil })
        case .nested(let child, let parent, let siblings):
            PlanNestedWindowSheet(child: child, parent: parent, siblings: siblings, onClose: { planSheet = nil })
        }
    }
}
