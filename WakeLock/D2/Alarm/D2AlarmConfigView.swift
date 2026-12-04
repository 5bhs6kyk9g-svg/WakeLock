// Direction 2 · Alarm: alarm configuration (D1 S05 54:4155 "what will happen", S05b 54:4231
// duration / mornings ahead / sound / ends by / test / readiness) and the verifiable arming
// detail (S06 54:4344).
//
// Existing APIs only:
//  - duration (5–90 min, default 15) and mornings armed ahead → `engine.updateSettings(_:)`
//    (global SequenceSettings; spacing widens automatically, explained from `AlarmSpacingModel`).
//    Arm-ahead behaviour is unchanged: the engine still decides `effectiveArmAhead`.
//  - sound (Silent only / Audible after N min / Audible always) → the schedule's existing
//    `alarmMode` + `escalateAfterMinutes` (AudibleFallbackPolicy.applied(to:)) → `engine.upsert(_:)`.
//    Louder needs an explicit confirmation (as the existing editor's "Turn on sound"). A running
//    commitment can't change its sound (`engine.isLocked`; upsert refuses it too).
//  - safeguards → `engine.audibleSafeguards()` (merged AudibleFallbackRules, advisory only).
//  - arming status → `status(now:)` + `health(_:)` + `lastReconcile` (read back from iOS); Verify now →
//    `engine.verifyNow()`. Test alarm → D2TestAlarmView (`runQuickTest()`).
//  - time, repeat, label, ends-by and bedtime stay in the existing ScheduleEditorView ("Edit alarm").
import SwiftUI

struct D2AlarmConfigView: View {
    let scheduleID: UUID

    init(scheduleID: UUID) { self.scheduleID = scheduleID }

    @EnvironmentObject private var engine: AlarmEngine
    @State private var pendingPolicy: AudibleFallbackPolicy?
    @State private var showTest = false
    @State private var showConsent = false
    @State private var showReadiness = false
    @State private var showDetail = false
    @State private var editing: WakeSchedule?

    private var schedule: WakeSchedule? { engine.schedules.first { $0.id == scheduleID } }

    var body: some View {
        Group {
            if let s = schedule {
                content(s)
            } else {
                Text("This alarm was deleted.").liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .liScreen()
        .navigationTitle(schedule.map { $0.label.isEmpty ? ($0.kind == .work ? "Work" : "Wake") : $0.label } ?? "Alarm")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showTest) { D2TestAlarmView { showTest = false } }
        .sheet(isPresented: $showConsent) { D2AudibleConsentView(source: .settings) { showConsent = false } }
        .sheet(isPresented: $showReadiness) { ReadinessView() }
        .sheet(isPresented: $showDetail) {
            D2AlarmArmedDetailView(scheduleID: scheduleID, runTest: { showDetail = false; showTest = true },
                                   close: { showDetail = false })
        }
        .sheet(item: $editing) { ScheduleEditorView(schedule: $0, isNew: false) }
        .alert(pendingPolicy.map(AlarmSoundOptions.confirmationTitle) ?? "",
               isPresented: Binding(get: { pendingPolicy != nil }, set: { if !$0 { pendingPolicy = nil } })) {
            Button(AlarmSoundOptions.confirmTitle) {
                if let p = pendingPolicy { save(p) }
                pendingPolicy = nil
            }
            Button(AlarmSoundOptions.keepSilentTitle, role: .cancel) { pendingPolicy = nil }
        } message: {
            Text(pendingPolicy.map(AlarmSoundOptions.confirmationMessage) ?? "")
        }
    }

    // MARK: Layout

    private func content(_ s: WakeSchedule) -> some View {
        let now = Date()
        let status = D2AlarmAdapter.armingStatus(engine, scheduleID: s.id, now: now)
        let locked = engine.isLocked(s.id)
        return ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                summaryCard(s, status: status)
                whatWillHappen(s)
                duration
                armAhead
                if s.kind == .wake && !s.isDesk {
                    sound(s, locked: locked)
                } else {
                    soundReadOnly(s)
                }
                endsBy(s)
                VStack(spacing: 0) {
                    D2NavRow(title: "Test alarm", detail: "\(WristTestCopy.pulses) pulses · about 1 minute",
                             value: engine.wristStatus.isConfirmed ? "Confirmed by you" : nil) { showTest = true }
                    Divider().overlay(LI.Colors.borderSubtle)
                    D2NavRow(title: "Readiness", detail: "Permission · pulses · notifications") { showReadiness = true }
                }
                LIButton("Edit alarm", icon: .calendar, variant: .ghost) { editing = s }
                    .accessibilityHint("Time, repeat days, label, how it ends and bedtime.")
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s32)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func summaryCard(_ s: WakeSchedule, status: AlarmArmingStatus) -> some View {
        Button { showDetail = true } label: {
            D2Card {
                HStack(alignment: .center, spacing: LI.Space.s12) {
                    Image(systemName: LIIcon.alarm.systemName).foregroundStyle(LI.Colors.textSecondary).accessibilityHidden(true)
                    Text(D2Format.time(minuteOfDay: s.time.minutes, style: D2AlarmAdapter.style) + D2Format.separator + WakeText.repeatText(s))
                        .liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                    Spacer(minLength: LI.Space.s8)
                    LIStatusChip(status.chip, tone: status.tone.chipTone, icon: status.tone == .lockedIn ? .alarm : nil)
                }
                Text(status.title).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                if let d = status.detail { Text(d).liFont(.caption).foregroundStyle(LI.Colors.textTertiary) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows what iOS holds for this alarm.")
    }

    private func whatWillHappen(_ s: WakeSchedule) -> some View {
        let settings = engine.settings
        let time = D2Format.time(minuteOfDay: s.time.minutes, style: D2AlarmAdapter.style)
        let every = AlarmCopy.interval(seconds: settings.effectiveIntervalSeconds)
        let policy = AudibleFallbackPolicy(s)
        let soundWord = policy == .silentOnly ? "silent pulses" : "pulses"
        let steps: [(String, String)] = [
            ("\(time) · \(soundWord)",
             "Every \(every) for up to \(D2Format.duration(minutes: settings.durationMinutes)). Silent alarm on your wrist if your Watch is nearby."
                + (policy == .silentOnly ? "" : " " + AlarmSoundOptions.explanation(policy, settings: settings))),
            ("Stop silences one pulse", "The next arrives \(every) later. There is no snooze."),
            s.isDesk ? ("Confirm on your Mac", "The session ends only with your paired Mac.")
                : ("Hold \(s.kind == .work ? "I'M HERE" : "I'M UP") for 5 s", "The morning ends only in WakeLock on your iPhone."),
            ("Phone outside the bedroom", "So ending it means getting up."),
        ]
        return VStack(alignment: .leading, spacing: LI.Space.s12) {
            D2SectionLabel("What will happen")
            D2Card {
                ForEach(steps.indices, id: \.self) { i in
                    HStack(alignment: .top, spacing: LI.Space.s12) {
                        Text("\(i + 1)").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                            .frame(width: 24, height: 24)
                            .background(Circle().fill(LI.Colors.surface2))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: LI.Space.s2) {
                            Text(steps[i].0).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                            Text(steps[i].1).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel("Step \(i + 1). \(steps[i].0). \(steps[i].1)")
                }
            }
            Text(AlarmCopy.alarmCopy(intervalSeconds: settings.effectiveIntervalSeconds, durationMinutes: settings.durationMinutes,
                                     endsAt: nextStart(s).map { $0.addingTimeInterval(TimeInterval(settings.durationMinutes * 60)) },
                                     calendar: D2AlarmAdapter.calendar, style: D2AlarmAdapter.style))
                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func nextStart(_ s: WakeSchedule) -> Date? {
        D2AlarmAdapter.nextOccurrence(engine, scheduleID: s.id, now: Date())?.start
    }

    // MARK: Duration (global)

    private var duration: some View {
        let settings = engine.settings
        let model = AlarmSpacingModel(settings)
        let columns = [GridItem(.adaptive(minimum: 72), spacing: LI.Space.s8)]
        return VStack(alignment: .leading, spacing: LI.Space.s12) {
            D2SectionLabel("Duration")
            LazyVGrid(columns: columns, alignment: .leading, spacing: LI.Space.s8) {
                ForEach(AlarmSpacingModel.durationOptions, id: \.self) { m in
                    durationChip(m, selected: m == settings.durationMinutes)
                }
            }
            Text(model.pulsesLine + (model.widenLine.map { " " + $0 } ?? ""))
                .liFont(.caption).foregroundStyle(model.widenLine == nil ? LI.Colors.textSecondary : LI.Colors.warning)
                .fixedSize(horizontal: false, vertical: true)
            Text(AlarmSpacingModel.widenRule).liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Applies to every alarm.").liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
        }
    }

    private func durationChip(_ minutes: Int, selected: Bool) -> some View {
        Button {
            var s = engine.settings
            s.durationMinutes = minutes
            engine.updateSettings(s)
        } label: {
            Text(D2Format.duration(minutes: minutes))
                .liFont(.callout)
                .fontWeight(selected ? .semibold : .regular)
                .foregroundStyle(selected ? LI.Colors.textInverse : LI.Colors.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(maxWidth: .infinity, minHeight: LI.Space.hit)
                .background(RoundedRectangle(cornerRadius: LI.Radius.sm, style: .continuous)
                    .fill(selected ? LI.Colors.accent : LI.Colors.surface1))
                .overlay(RoundedRectangle(cornerRadius: LI.Radius.sm, style: .continuous)
                    .strokeBorder(selected ? Color.clear : LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(minutes) minutes")
        .accessibilityAddTraits(selected ? [.isSelected] : [])
    }

    // MARK: Mornings armed ahead (global)

    private var armAhead: some View {
        let settings = engine.settings
        let options = SequenceSettings.armAheadOptions.map { (value: $0, title: "\($0)") }
        let binding = Binding<Int>(get: { engine.settings.armAhead }, set: { n in
            var s = engine.settings
            s.armAhead = n
            engine.updateSettings(s)
        })
        return VStack(alignment: .leading, spacing: LI.Space.s12) {
            D2SectionLabel("Mornings armed ahead")
            LISegmented(options, selection: binding)
                .accessibilityLabel("Mornings armed ahead")
            Text(AlarmSpacingModel(settings).armAheadLine).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Sound (per alarm)

    private func sound(_ s: WakeSchedule, locked: Bool) -> some View {
        let settings = engine.settings
        let policy = AudibleFallbackPolicy(s)
        let choices = AlarmSoundOptions.Choice.allCases.map { (value: $0, title: $0.title) }
        let choiceBinding = Binding<AlarmSoundOptions.Choice>(get: { AlarmSoundOptions.choice(of: policy) }, set: { c in
            request(AlarmSoundOptions.policy(for: c, current: policy, durationMinutes: settings.durationMinutes), from: policy)
        })
        let afterCurrent: Int? = { if case .audibleAfter(let m) = policy { return m }; return nil }()
        let afterOptions = AlarmSoundOptions.afterOptions(durationMinutes: settings.durationMinutes, current: afterCurrent)
        let afterBinding = Binding<Int>(get: { afterCurrent ?? AudibleFallbackPolicy.suggestedFallbackMinutes }, set: { m in
            request(.audibleAfter(minutes: m), from: policy)
        })
        let lines = D2AlarmAdapter.safeguard(engine, scheduleID: s.id).map {
            AlarmSafeguardCopy.lines($0, settings: settings, consentStepEnabled: UIFlags.audibleFallbackConsent)
        } ?? []
        return VStack(alignment: .leading, spacing: LI.Space.s12) {
            D2SectionLabel("Sound")
            LISegmented(choices, selection: choiceBinding)
                .disabled(locked)
            if afterCurrent != nil, !afterOptions.isEmpty {
                LISegmented(afterOptions.prefix(4).map { (value: $0, title: "\($0) min") }, selection: afterBinding)
                    .disabled(locked)
                    .accessibilityLabel("Sound after")
            }
            Text(locked ? "This alarm is running. Its sound can change after it ends."
                 : AlarmSoundOptions.explanation(policy, settings: settings))
                .liFont(.caption)
                .foregroundStyle(locked ? LI.Colors.warning : LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(lines) { line in
                D2Notice(tone: line.tone == .critical ? .critical : (line.tone == .caution ? .warning : .info),
                         title: nil, text: line.text,
                         actionTitle: actionTitle(line.action), action: action(line.action))
            }
            if UIFlags.audibleFallbackConsent {
                D2NavRow(title: "Sound backup",
                         detail: "If your Watch doesn't wake you",
                         value: AudibleConsentCopy.stateLine(AudibleFallbackConsent.state(of: engine.audibleFallbackConsent))) {
                    showConsent = true
                }
            }
        }
    }

    private func soundReadOnly(_ s: WakeSchedule) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            D2SectionLabel("Sound")
            Text(AlarmSoundOptions.title(AudibleFallbackPolicy(s))).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
            Text("Desk Lock and work sessions never get the sound backup. Change their sound in Edit alarm.")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func endsBy(_ s: WakeSchedule) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            D2SectionLabel("Morning ends by")
            Text(s.isDesk ? "Mac (Desk Lock)" : "Hold on iPhone").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
            Text("Change it in Edit alarm.").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }

    private func actionTitle(_ a: AlarmSafeguardLine.Action?) -> String? {
        switch a {
        case .runTestAlarm?: return "Run a test alarm"
        case .askConsent?: return "Choose a sound backup"
        case .reinstall?, nil: return nil
        }
    }

    private func action(_ a: AlarmSafeguardLine.Action?) -> (() -> Void)? {
        switch a {
        case .runTestAlarm?: return { showTest = true }
        case .askConsent?: return UIFlags.audibleFallbackConsent ? { showConsent = true } : nil
        case .reinstall?, nil: return nil
        }
    }

    /// Louder → explicit confirmation first; quieter → saved at once.
    private func request(_ new: AudibleFallbackPolicy, from old: AudibleFallbackPolicy) {
        guard new != old else { return }
        if AlarmSoundOptions.needsConfirmation(from: old, to: new, settings: engine.settings) {
            pendingPolicy = new
        } else {
            save(new)
        }
    }

    private func save(_ p: AudibleFallbackPolicy) {
        guard let s = schedule, !engine.isLocked(s.id) else { return }
        engine.upsert(p.applied(to: s))
    }
}

// MARK: - Armed detail (S06)

struct D2AlarmArmedDetailView: View {
    let scheduleID: UUID?
    let runTest: () -> Void
    let close: () -> Void

    @EnvironmentObject private var engine: AlarmEngine
    @State private var verifying = false

    var body: some View {
        let now = Date()
        let status = D2AlarmAdapter.armingStatus(engine, scheduleID: scheduleID, now: now)
        let occ = D2AlarmAdapter.nextOccurrence(engine, scheduleID: scheduleID, now: now)
        let health = occ.map { engine.health($0, now: now) }
        let style = D2AlarmAdapter.style, cal = D2AlarmAdapter.calendar
        let mornings = engine.verifiedMornings(now: now).filter { o in scheduleID.map { o.scheduleIDs.contains($0) } ?? true }
        LISheet("WakeLock", onClose: close) {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                LIStatusChip(status.chip, tone: status.tone.chipTone, icon: status.tone == .lockedIn ? .alarm : nil)
                Text(status.title).liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
                if let d = status.detail { Text(d).liFont(.caption).foregroundStyle(LI.Colors.textSecondary) }
                D2Card {
                    if let h = health {
                        row("Pulses scheduled", "\(h.present) of \(h.expected) · every \(AlarmCopy.interval(seconds: engine.settings.effectiveIntervalSeconds))")
                    }
                    if let o = occ {
                        row("Window", D2Format.time(o.start, calendar: cal, style: style) + "–" + D2Format.time(o.end, calendar: cal, style: style))
                    }
                    row("Mornings armed", mornings.isEmpty ? "None verified yet"
                        : mornings.map { AlarmCopy.weekdayShort($0.start, calendar: cal) + " \(cal.component(.day, from: $0.start))" }
                            .joined(separator: D2Format.separator))
                    row("Ends by", (occ?.profile.deskLock ?? false) ? "Your paired Mac" : "Hold I'M UP · iPhone")
                }
                D2SectionLabel("What WakeLock can't confirm")
                D2Notice(tone: .info, title: nil,
                         text: "Wrist delivery depends on iPhone to Watch mirroring and can't be confirmed by WakeLock. Before bed: Watch on, mirroring allowed. Phone outside only after a test you confirmed.")
                Text(WristTestCopy.status(engine.wristStatus, calendar: cal)).liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
            }
        } footer: {
            VStack(spacing: LI.Space.s8) {
                LIButton("Run a test alarm", icon: .watch, variant: .secondary, action: runTest)
                LIButton("Verify now", variant: .ghost, isLoading: verifying, loadingTitle: "Checking…") { verify() }
                    .disabled(verifying)
            }
        }
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
            Spacer(minLength: LI.Space.s8)
            Text(value).liFont(.callout).foregroundStyle(LI.Colors.textSecondary).multilineTextAlignment(.trailing)
        }
        .frame(minHeight: LI.Space.hit)
        .accessibilityElement(children: .combine)
    }

    private func verify() {
        guard !verifying else { return }
        verifying = true
        Task { @MainActor in
            await engine.verifyNow()
            verifying = false
        }
    }
}
