// D2 Sleep editor: "the dial is the editor for Sleep + Wake" (NAVIGATION §0.3, ARCHITECTURE).
// Figma page 06: D2 · 3a schedule (54:6406), 3b dragging wake (54:6538), 3c weekend (54:6652),
// 3d SE 375 pt (54:6778). Shared D1 frames (board 55:4954): S01 52:2288 (target stepper inline,
// recommended maths), S01b 52:2482 ("More": reminders, blocking), S02 54:1167 (live drag,
// consequence card), S03 54:1361 (weekends).
//
// Replaces, for the D2 shell, the v1.2 Home sleep dial (HomeSleepViews.TonightSection), the Sleep
// target sheet and the Reminders sheet (SleepSheets.swift) and the Settings sleep sections
// (SleepSettingsViews.swift). Those files are untouched: the v1.2 Home (UIFlags.direction2 OFF)
// still uses them.
//
// Function kept from v1.2 (nothing dropped):
//  - target 6–10 h in 15-min steps + the 7–9 h band note; recommended bedtime = wake − target;
//  - bedtime mode Recommended / My own bedtime (every wake-up), each night's bedtime;
//  - bedtime handle: recommended → sets the target; own → manual bedtime (v1.2 moon rules);
//  - wake handle (new in D2): keeps the sleep opportunity, review before save, never while the
//    alarm runs or is due within 60 s;
//  - wind-down (one choice 15/30/45/60) + bedtime reminder; bedtime countdown Live Activity;
//  - Apple Health (bedtime verified only from Health), "Last night" from Health only;
//  - bedtime blocking (Screen Time) with its emergency unlock (now LIHoldToConfirm(.emergency)
//    with a VoiceOver action), Sleep Focus help;
//  - no-alarm state with "Set an alarm"; later alarms shown on the dial and noted.
import SwiftUI

struct D2SleepScreen: View {
    /// nil = the group of tonight's wake-up.
    var initialGroup: SleepNightGroup?
    /// Shows "‹ Plan" (pushed). The screen pops itself with `dismiss`.
    var backTitle: String? = "Plan"
    /// Opens the existing alarm editor for a new alarm (D2Sheet.newSchedule).
    let addAlarm: () -> Void
    /// Opens the existing alarm editor for this wake-up (D2Sheet.editSchedule).
    let editAlarm: (WakeSchedule) -> Void
    /// Opens the sleep and wake record (D2Route.adherence); nil hides the link.
    var openRecord: (() -> Void)?

    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

    @State private var group: SleepNightGroup = .weekdays
    @State private var loaded = false
    @State private var dragBed: ClockTime?
    @State private var dragWake: ClockTime?
    /// A released (or stepped) wake change waiting for Save.
    @State private var pendingWake: ClockTime?
    @State private var ghost: (bed: ClockTime, wake: ClockTime)?
    @State private var showReminders = false
    @State private var showMore = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            ScrollView {
                VStack(alignment: .leading, spacing: LI.Space.s16) {
                    header
                    if let sel = SleepGroups.selection(engine.schedules, group: group) {
                        editor(sel, now: now)
                    } else {
                        empty
                    }
                }
                .padding(.horizontal, LI.Space.margin)
                .padding(.bottom, LI.Space.s32)
            }
            .scrollDisabled(dragBed != nil || dragWake != nil)
        }
        .toolbar(.hidden, for: .navigationBar)
        .liScreen()
        .sheet(isPresented: $showReminders) { D2SleepRemindersSheet() }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            group = initialGroup ?? SleepGroups.initialGroup(engine.schedules, tonightWake: engine.tonight()?.wake,
                                                             calendar: .autoupdatingCurrent)
        }
        .onChange(of: group) { _, _ in resetDrag() }
    }

    private var prefersList: Bool {
        DialListModel.prefersList(isAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize, isVoiceOverRunning: voiceOver)
    }

    // MARK: Header (‹ Plan · Sleep · Weekdays/Weekend)

    private var header: some View {
        VStack(alignment: .leading, spacing: LI.Space.s4) {
            if let backTitle {
                LITextButton("‹ \(backTitle)") { dismiss() }
                    .accessibilityLabel("Back to \(backTitle)")
            }
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .center) {
                    title
                    Spacer(minLength: LI.Space.s12)
                    segmented.frame(width: 190)
                }
                VStack(alignment: .leading, spacing: LI.Space.s12) {
                    title
                    segmented
                }
            }
        }
        .padding(.top, LI.Space.s8)
    }

    private var title: some View {
        Text("Sleep").liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
            .accessibilityAddTraits(.isHeader)
    }

    private var segmented: some View {
        LISegmented(SleepNightGroup.allCases.map { (value: $0, title: $0.title) }, selection: $group)
            .accessibilityLabel("Nights")
    }

    // MARK: Editor

    @ViewBuilder
    private func editor(_ sel: SleepGroupSelection, now: Date) -> some View {
        let schedule = sel.schedule
        let state = D2SleepActions.state(engine, schedule: schedule)
        let canWake = D2SleepActions.canEditWake(engine, scheduleID: schedule.id, now: now)
        let markers = D2SleepActions.markers(engine, for: schedule)
        let shownWake = dragWake ?? pendingWake
        let change = shownWake.map { SleepWakeDrag.change(schedule: schedule, state: state, newWake: $0, others: markers) }
        let shownBed = dragBed ?? change?.newBedtime ?? state.bedtime
        let shownWindDown = state.windDownStart.map { _ in ClockTime(minutes: shownBed.minutes - state.windDownOffsetMinutes) }
        let style = D2SleepActions.clockStyle

        if prefersList {
            D2SleepDialList(state: state, bedtime: shownBed, wake: change?.newWake ?? state.wake, windDown: shownWindDown,
                            canEditWake: canWake,
                            stepBedtime: { later in
                                let next = SleepBedtimeDrag.stepped(state, from: state.bedtime, later: later)
                                D2SleepActions.apply(SleepBedtimeDrag.commit(state, bedtime: next), scheduleID: schedule.id, engine: engine)
                            },
                            stepWake: { later in
                                let base = pendingWake ?? state.wake
                                pendingWake = ClockTime(minutes: base.minutes + (later ? 5 : -5))
                            })
        } else {
            D2SleepDial(bedtime: shownBed, wake: change?.newWake ?? state.wake, windDownStart: shownWindDown,
                        markers: markers.map { (start: $0.time, minutes: engine.settings.durationMinutes) },
                        ghost: ghost,
                        editable: canWake ? [.bed, .wake] : [.bed],
                        active: pendingWake != nil ? .wake : nil,
                        style: style,
                        centre: centre(state: state, change: change, style: style),
                        onDrag: { h, minute in
                            if ghost == nil { ghost = (bed: state.bedtime, wake: state.wake) }
                            switch h {
                            case .bed:
                                guard pendingWake == nil else { return }
                                dragBed = SleepBedtimeDrag.bedtime(atMinute: minute, wake: state.wake)
                            case .wake:
                                dragWake = SleepWakeDrag.wake(atMinute: minute)
                            }
                        },
                        onEnd: { h in
                            switch h {
                            case .bed:
                                if let b = dragBed {
                                    D2SleepActions.apply(SleepBedtimeDrag.commit(state, bedtime: b), scheduleID: schedule.id, engine: engine)
                                }
                                dragBed = nil
                                ghost = nil
                            case .wake:
                                pendingWake = (dragWake == state.wake) ? nil : dragWake
                                dragWake = nil
                                if pendingWake == nil { ghost = nil }
                            }
                        },
                        onStep: { h, later in
                            switch h {
                            case .bed:
                                let next = SleepBedtimeDrag.stepped(state, from: state.bedtime, later: later)
                                D2SleepActions.apply(SleepBedtimeDrag.commit(state, bedtime: next), scheduleID: schedule.id, engine: engine)
                            case .wake:
                                let base = pendingWake ?? state.wake
                                pendingWake = ClockTime(minutes: base.minutes + (later ? 5 : -5))
                            }
                        })
                .frame(maxWidth: 300)
                .frame(maxWidth: .infinity)
                .padding(.vertical, LI.Space.s4)
        }

        if !canWake {
            note("This alarm is running or about to ring. Change its wake time after it ends.")
        }

        if let change, change.isChange {
            D2SleepWakeReview(change: change, sharedDays: sel.sharedDays, isDragging: dragWake != nil,
                              save: {
                                  if D2SleepActions.save(change, engine: engine) { resetDrag() }
                              },
                              cancel: resetDrag)
        } else {
            tiles(bedtime: shownBed, wake: state.wake, windDown: shownWindDown)
            settingsGroup(schedule: schedule, state: state)
            groupNotes(sel, state: state)
            if !state.hasSleepSchedule {
                VStack(alignment: .leading, spacing: LI.Space.s8) {
                    note("This alarm has no bedtime yet, so reminders and blocking don't apply to its nights. The dial shows the recommended bedtime.")
                    LIButton("Use recommended bedtime", icon: .moon, variant: .secondary) {
                        engine.useRecommendedBedtime(for: schedule.id)
                    }
                }
            }
            D2LastNightRow(now: now, openRecord: openRecord)
            more(state: state)
        }
    }

    private func centre(state: SleepEditorState, change: SleepWakeChange?,
                        style: D2Format.ClockStyle) -> (eyebrow: String, value: String, detail: String) {
        if let b = dragBed {
            return SleepCopy.centreDraggingBedtime(bedtime: b, wake: state.wake,
                                                   mode: state.hasSleepSchedule ? state.mode : .recommended, style: style)
        }
        if let change, dragWake != nil { return SleepCopy.centreDraggingWake(change, style: style) }
        if let change, change.isChange {
            return (SleepCopy.opportunityEyebrow, D2Format.duration(minutes: change.opportunityMinutes),
                    "\(D2SleepActions.time(change.newBedtime)) → \(D2SleepActions.time(change.newWake))")
        }
        return SleepCopy.centre(state, style: style)
    }

    private func resetDrag() {
        dragBed = nil
        dragWake = nil
        pendingWake = nil
        ghost = nil
    }

    // MARK: Tiles (Wind down · Bedtime · Wake)

    private func tiles(bedtime: ClockTime, wake: ClockTime, windDown: ClockTime?) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: LI.Space.s8) { tileViews(bedtime: bedtime, wake: wake, windDown: windDown) }
            VStack(spacing: LI.Space.s8) { tileViews(bedtime: bedtime, wake: wake, windDown: windDown) }
        }
    }

    @ViewBuilder
    private func tileViews(bedtime: ClockTime, wake: ClockTime, windDown: ClockTime?) -> some View {
        Button { showReminders = true } label: {
            D2SleepTile(label: "Wind down", value: windDown.map { D2SleepActions.time($0) } ?? "Off")
        }
        .buttonStyle(.plain)
        .accessibilityHint("Wind-down and bedtime reminders.")
        D2SleepTile(label: "Bedtime", value: D2SleepActions.time(bedtime))
        D2SleepTile(label: "Wake", value: D2SleepActions.time(wake))
    }

    // MARK: Settings group (Sleep target · Wind down · Bedtime reminder · WakeLock)

    private func settingsGroup(schedule: WakeSchedule, state: SleepEditorState) -> some View {
        let choice = SleepReminderChoice(engine.windDown)
        let target = engine.sleepTarget.minutes
        return VStack(spacing: 0) {
            D2SleepRow {
                Text("Sleep target").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                Spacer(minLength: LI.Space.s8)
                Text(D2Format.duration(minutes: target)).liFont(.body).monospacedDigit()
                    .foregroundStyle(LI.Colors.textPrimary)
                D2StepButton(symbol: "minus", label: "15 minutes less",
                             enabled: target > SleepTarget.minimumMinutes) { D2SleepActions.stepTarget(engine, up: false) }
                D2StepButton(symbol: "plus", label: "15 minutes more",
                             enabled: target < SleepTarget.maximumMinutes) { D2SleepActions.stepTarget(engine, up: true) }
            }
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Sleep target")
            .accessibilityValue(D2Format.duration(minutes: target))
            .accessibilityAdjustableAction { dir in D2SleepActions.stepTarget(engine, up: dir == .increment) }
            D2SleepDivider()
            Button { showReminders = true } label: {
                D2SleepRow {
                    Text("Wind down").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                    Spacer(minLength: LI.Space.s8)
                    Text(choice.windDownOffset.map { "\($0) min" } ?? "Off").liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                    D2Chevron()
                }
            }
            .buttonStyle(.plain)
            D2SleepDivider()
            D2SleepRow {
                Toggle("Bedtime reminder", isOn: Binding(
                    get: { SleepReminderChoice(engine.windDown).atBedtime },
                    set: { on in
                        var c = SleepReminderChoice(engine.windDown)
                        c.atBedtime = on
                        D2SleepActions.setReminders(c, engine: engine)
                    }))
                    .toggleStyle(LIToggleStyle())
            }
            D2SleepDivider()
            Button { editAlarm(schedule) } label: {
                D2SleepRow {
                    Text("WakeLock").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                    Spacer(minLength: LI.Space.s8)
                    Text(SleepCopy.alarmSummary(schedule, sequenceMinutes: engine.settings.durationMinutes))
                        .liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                    D2Chevron()
                }
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Wake alarm, \(SleepCopy.alarmSummary(schedule, sequenceMinutes: engine.settings.durationMinutes))")
            .accessibilityHint("Opens the alarm.")
        }
        .d2SleepCard()
    }

    // MARK: Notes under the group

    @ViewBuilder
    private func groupNotes(_ sel: SleepGroupSelection, state: SleepEditorState) -> some View {
        let style = D2SleepActions.clockStyle
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            note("\(SleepCopy.nights(wakeDays: sel.schedule.days)).")
            if !sel.sharedDays.isEmpty {
                note("This alarm also rings on \(SleepCopy.range(sel.sharedDays)). Changes here apply to those mornings too.")
            }
            if state.hasSleepSchedule && state.mode == .manual {
                note("Your own bedtime. The target suggests \(D2Format.time(minuteOfDay: state.recommendedBedtime.minutes, style: style)).")
            } else {
                note(SleepCopy.recommendedMaths(wake: state.wake, targetMinutes: state.targetMinutes, style: style))
            }
            if !sel.others.isEmpty || !D2SleepActions.markers(engine, for: sel.schedule).isEmpty {
                note("Bedtime counts back from the earliest wake-up alarm of each morning. Later alarms show as marks on the dial and don't move it.")
            }
            note("Snaps to 5 min. Bedtimes are clock times: on a daylight-saving night the night is an hour longer or shorter.")
        }
    }

    private func note(_ text: String) -> some View {
        Text(text).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    // MARK: More (S01b)

    @ViewBuilder
    private func more(state: SleepEditorState) -> some View {
        Button {
            withAnimation(LI.Motion.quick) { showMore.toggle() }
        } label: {
            HStack {
                Text("More").liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                Spacer()
                Image(systemName: "chevron.down")
                    .rotationEffect(.degrees(showMore ? 180 : 0))
                    .foregroundStyle(LI.Colors.textSecondary)
                    .accessibilityHidden(true)
            }
            .frame(minHeight: LI.Space.hit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(showMore ? "Expanded" : "Collapsed")
        if showMore {
            D2SleepMoreSection()
        }
    }

    // MARK: No wake-up alarm

    private var empty: some View {
        let target = engine.sleepTarget.minutes
        return VStack(alignment: .leading, spacing: LI.Space.s16) {
            Text(group == .weekdays ? "No weekday wake-up alarm." : "No weekend wake-up alarm.")
                .liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
            Text("Bedtime and reminders appear as soon as a wake-up alarm is on. Your \(D2Format.duration(minutes: target)) target stays as it is.")
                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            LIButton("Set an alarm", icon: .alarm, variant: .primary, action: addAlarm)
            if let p = nextPlan() {
                note("Next alarm: \(p.wake.formatted(.dateTime.weekday(.abbreviated))) \(D2SleepActions.time(p.wake)) · bedtime \(p.bedtime.formatted(.dateTime.weekday(.abbreviated))) \(D2SleepActions.time(p.bedtime))")
            }
            more(state: SleepEditorState(schedule: WakeSchedule(hour: 0, minute: 0, days: []), targetMinutes: target,
                                         windDown: engine.windDown))
        }
        .padding(.top, LI.Space.s16)
    }

    private func nextPlan() -> NightPlan? {
        let now = Date()
        for d in 0...7 {
            if let p = engine.tonight(now: now.addingTimeInterval(Double(d) * 86_400)) { return p }
        }
        return nil
    }
}

// MARK: - Wake review (3b / S02)

/// "Wake 4:00 AM → 4:30 AM", "Bedtime", "Wind down", the consequence card, Save / Cancel.
struct D2SleepWakeReview: View {
    let change: SleepWakeChange
    let sharedDays: Set<Weekday>
    let isDragging: Bool
    let save: () -> Void
    let cancel: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s16) {
            VStack(spacing: LI.Space.s8) {
                row("Wake", change.oldWake, change.newWake)
                row("Bedtime", change.oldBedtime, change.newBedtime)
                if let o = change.oldWindDown, let n = change.newWindDown { row("Wind down", o, n) }
            }
            ForEach(change.conflicts) { c in
                HStack(alignment: .top, spacing: LI.Space.s12) {
                    Image(systemName: LIIcon.warning.systemName).foregroundStyle(LI.Colors.warning)
                        .accessibilityHidden(true)
                    Text("\(c.title) \(D2SleepActions.time(c.time)) is before your new wake time. It doesn't move by itself: change it in Plan.")
                        .liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(LI.Space.s16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.warningMuted))
                .accessibilityElement(children: .combine)
                .accessibilityLabel("Warning. \(c.title) \(D2SleepActions.time(c.time)) is before your new wake time. Change it in Plan.")
            }
            if !sharedDays.isEmpty {
                Text("This alarm also rings on \(SleepCopy.range(sharedDays)). Saving changes those mornings too.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if isDragging {
                Text("Release to review.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .frame(maxWidth: .infinity)
            } else {
                Text("The alarm re-arms for the new time when you save.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LIButton("Save wake time", icon: .check, variant: .primary, action: save)
                LIButton("Cancel", variant: .ghost, action: cancel)
            }
        }
    }

    private func row(_ label: String, _ old: ClockTime, _ new: ClockTime) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: LI.Space.s8) {
                Text(label).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                Spacer(minLength: LI.Space.s8)
                values(old, new)
            }
            VStack(alignment: .leading, spacing: LI.Space.s4) {
                Text(label).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                values(old, new)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(D2SleepActions.time(old)) to \(D2SleepActions.time(new))")
    }

    private func values(_ old: ClockTime, _ new: ClockTime) -> some View {
        HStack(spacing: LI.Space.s8) {
            if old != new {
                Text(D2SleepActions.time(old)).liFont(.body).monospacedDigit().strikethrough()
                    .foregroundStyle(LI.Colors.textTertiary)
                Image(systemName: "arrow.right").font(.caption).foregroundStyle(LI.Colors.textTertiary)
            }
            Text(D2SleepActions.time(new)).liFont(.headline).monospacedDigit().foregroundStyle(LI.Colors.textPrimary)
        }
    }
}

// MARK: - Ordered list (VoiceOver / accessibility text sizes)

/// The dial's accessible form: Wind down → Bedtime → Wake → Sleep opportunity, top to bottom,
/// with 44-pt "earlier / later" buttons and adjustable actions.
struct D2SleepDialList: View {
    let state: SleepEditorState
    let bedtime: ClockTime
    let wake: ClockTime
    let windDown: ClockTime?
    let canEditWake: Bool
    let stepBedtime: (Bool) -> Void
    let stepWake: (Bool) -> Void

    var body: some View {
        VStack(spacing: 0) {
            if let windDown {
                listRow("Wind down", D2SleepActions.time(windDown))
                D2SleepDivider()
            }
            stepRow("Bedtime", D2SleepActions.time(bedtime),
                    step: "\(SleepBedtimeDrag.stepMinutes(state)) min", enabled: true, action: stepBedtime)
            D2SleepDivider()
            stepRow("Wake", D2SleepActions.time(wake), step: "5 min", enabled: canEditWake, action: stepWake)
            D2SleepDivider()
            listRow(SleepCopy.opportunityEyebrow, D2Format.duration(minutes: SleepPlan.durationMinutes(bedtime: bedtime, wake: wake)))
        }
        .d2SleepCard()
    }

    private func listRow(_ title: String, _ value: String) -> some View {
        D2SleepRow {
            Text(title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
            Spacer(minLength: LI.Space.s8)
            Text(value).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
        }
        .accessibilityElement(children: .combine)
    }

    private func stepRow(_ title: String, _ value: String, step: String, enabled: Bool,
                         action: @escaping (Bool) -> Void) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            HStack {
                Text(title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                Spacer(minLength: LI.Space.s8)
                Text(value).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
            }
            HStack(spacing: LI.Space.s8) {
                LIButton("\(step) earlier", variant: .secondary) { action(false) }.disabled(!enabled)
                LIButton("\(step) later", variant: .secondary) { action(true) }.disabled(!enabled)
            }
            .accessibilityHidden(true)
        }
        .padding(.horizontal, LI.Space.s16)
        .padding(.vertical, LI.Space.s12)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityValue(value)
        .accessibilityHint(enabled ? "Swipe up or down to change by \(step)." : "Can't change now.")
        .accessibilityAdjustableAction { dir in if enabled { action(dir == .increment) } }
    }
}

// MARK: - Small building blocks

struct D2SleepTile: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s4) {
            Text(label).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary).lineLimit(1)
            Text(value).liFont(.headline).monospacedDigit().foregroundStyle(LI.Colors.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(LI.Space.s12)
        .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface1))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
            .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }
}

struct D2SleepRow<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        HStack(spacing: LI.Space.s8) { content }
            .padding(.horizontal, LI.Space.s16)
            .frame(minHeight: 48)
            .contentShape(Rectangle())
    }
}

struct D2SleepDivider: View {
    var body: some View {
        Rectangle().fill(LI.Colors.borderSubtle).frame(height: LI.Stroke.hairline)
            .padding(.leading, LI.Space.s16)
            .accessibilityHidden(true)
    }
}

struct D2Chevron: View {
    var body: some View {
        Image(systemName: LIIcon.chevron.systemName)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(LI.Colors.textSecondary)
            .accessibilityHidden(true)
    }
}

/// 28-pt round − / + inside a 44-pt target (Figma "Stepper − (44 pt)").
struct D2StepButton: View {
    let symbol: String
    let label: String
    let enabled: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(enabled ? LI.Colors.textPrimary : LI.Colors.textTertiary)
                .frame(width: 28, height: 28)
                .background(Circle().fill(LI.Colors.surface2))
                .overlay(Circle().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                .frame(width: LI.Space.hit, height: LI.Space.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }
}

extension View {
    /// Surface/1 grouped card with a hairline border (Figma "Settings group").
    func d2SleepCard() -> some View {
        self
            .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface1))
            .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
    }
}
