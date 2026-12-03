// Home (Figma 04 · Prototype A: Home 01–06, Morning 01–05).
// One screen whose hero, comb and bottom control follow the engine's state.
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var editing: WakeSchedule?
    @State private var creating = false
    @State private var showSettings = false
    @State private var showReadiness = false
    @State private var showAlarmsDenied = false
    @State private var confirmEarly = false
    @State private var earlyMessage = ""
    @State private var ending = false
    @State private var working = false
    @State private var success: WakeResult?
    @State private var buttonEndCount = 0
    @State private var failureCount = 0
    /// When I'M UP last failed: offers Emergency disarm right under the slide for a while.
    @State private var imUpFailedAt: Date?
    @State private var showDisarm = false
    @State private var showVibration = false
    @State private var pendingDelete: WakeSchedule?
    @State private var showDeskSession = false
    @AppStorage(WatchChecks.storageKey) private var watchChecks = ""

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                screen(HomeModel(engine: engine, now: context.date,
                                 watchReady: WatchChecks.allRequiredDone(watchChecks)))
            }
            .wlScreen()
            .navigationTitle("Home")
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(isPresented: $showSettings) { SettingsView() }
            .sheet(item: $editing) { ScheduleEditorView(schedule: $0, isNew: false) }
            .sheet(isPresented: $creating) { ScheduleEditorView(schedule: .newDefault(), isNew: true) }
            .sheet(isPresented: $showReadiness) { ReadinessView() }
            .sheet(isPresented: $showAlarmsDenied) {
                NavigationStack { AlarmsDeniedView() }.wlSheet()
            }
            .sheet(isPresented: $showDisarm) {
                EmergencyDisarmView {
                    showDisarm = false
                    imUpFailedAt = nil
                }
            }
            .sheet(isPresented: $showVibration) { VibrationView() }
            .fullScreenCover(item: $success) { WakeUpSuccessView(result: $0) }
            .alert("End this morning early?", isPresented: $confirmEarly) {
                Button("Cancel", role: .cancel) {}
                Button("End early") { endMorning(haptic: true) }
            } message: {
                Text(earlyMessage)
            }
            .confirmationDialog("Delete this alarm?", isPresented: deleteDialogShown,
                                titleVisibility: .visible, presenting: pendingDelete) { s in
                Button("Delete alarm", role: .destructive) {
                    engine.delete(s.id)
                    pendingDelete = nil
                }
                Button("Cancel", role: .cancel) { pendingDelete = nil }
            } message: { s in
                Text("\(ClockFormat.short(s.timeDate)) · \(Weekday.describe(s.days)) will stop waking you. Other alarms aren't affected.")
            }
            .sensoryFeedback(.success, trigger: buttonEndCount)
            .sensoryFeedback(.error, trigger: failureCount)
            // v1.2 Desk Lock (functional; visuals await Figma approval): ending a Mac-dismissed
            // session, the LAN presence poll, and confirming a pairing opened from a link.
            .sheet(isPresented: $showDeskSession) { DeskSessionSheet() }
            .task { await engine.deskPollLoop() }
            .alert("Pair with \(engine.pendingPairing?.macName ?? "this Mac")?",
                   isPresented: Binding(get: { engine.pendingPairing != nil }, set: { if !$0 { engine.pendingPairing = nil } })) {
                Button("Pair") { engine.confirmPendingPairing() }
                Button("Cancel", role: .cancel) { engine.pendingPairing = nil }
            } message: {
                Text("Its codes will be able to end your Desk Lock sessions. Only pair your own Mac.")
            }
        }
        .preferredColorScheme(.dark)
    }

    private var stateAnimation: Animation? {
        reduceMotion ? nil : .spring(response: 0.45, dampingFraction: 0.86)
    }

    // MARK: Layout

    @ViewBuilder
    private func screen(_ m: HomeModel) -> some View {
        GeometryReader { geo in
            // iPhone SE / mini class heights get tighter vertical rhythm.
            let compact = geo.size.height < 720
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    nav(m)
                    hero(m)
                        .padding(.top, heroTop(m, compact: compact))
                    sequence(m)
                        .padding(.top, compact ? 32 : 48)
                    if let notice = m.notice {
                        noticeView(notice)
                            .padding(.top, m.header == .waking ? 32 : 28)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                    if m.showChips {
                        chips
                            .padding(.top, compact ? 28 : 40)
                            .transition(.opacity)
                    }
                }
                .padding(.horizontal, WL.margin)
                .padding(.bottom, 24)
                .animation(stateAnimation, value: m.phase)
            }
            .scrollBounceBehavior(.basedOnSize)
            .safeAreaInset(edge: .bottom, spacing: 0) { bottom(m) }
        }
        .sensoryFeedback(trigger: m.header) { old, new in
            // Arming finished: the morning is locked in.
            let feedback: SensoryFeedback? = (old == .arming && new == .locked) ? SensoryFeedback.success : nil
            return feedback
        }
    }

    private func heroTop(_ m: HomeModel, compact: Bool) -> CGFloat {
        // Figma: eyebrow 84 pt under a 31 pt nav (64 pt when a notice must fit: Home 05, 06,
        // Morning 03). Our nav row is 48 pt (44 pt hit target), hence 67 / 47.
        let tall: CGFloat = m.notice == nil ? 67 : 47
        return compact ? tall / 2 : tall
    }

    private func nav(_ m: HomeModel) -> some View {
        HStack {
            HeaderStatus(state: m.header)
                .animation(stateAnimation, value: m.header)
            Spacer()
            if m.showGear {
                Button { showSettings = true } label: {
                    Image(systemName: "gearshape")
                        .font(.title3)
                        .foregroundStyle(Color.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
                .transition(.opacity)
            }
        }
        .frame(minHeight: 44)
        .padding(.top, 4)
    }

    private func hero(_ m: HomeModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: m.eyebrow)
            Group {
                if let date = m.heroDate {
                    HeroClock(date: date, dimmed: m.heroDimmed)
                } else {
                    HeroText(text: "--:--", size: 112, color: .textQuaternary)
                        .accessibilityLabel("No time set")
                }
            }
            .animation(stateAnimation, value: m.heroDate.map { ClockFormat.digits($0) } ?? "")
            Text(m.subline)
                .font(m.sublineLarge ? Font.body : Font.footnote.weight(.medium))
                .foregroundStyle(m.sublineColor)
                .contentTransition(.numericText())
                .animation(stateAnimation, value: m.subline)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, m.sublineLarge ? 4 : 2)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private func sequence(_ m: HomeModel) -> some View {
        VStack(spacing: 10) {
            CombView(style: m.comb)
            if let labels = m.labels {
                CombLabels(start: labels.start, caption: labels.caption, end: labels.end,
                           captionColor: labels.color, edgeColor: labels.edge)
                    .animation(stateAnimation, value: labels.caption)
            }
        }
    }

    private func noticeView(_ notice: HomeModel.Notice) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let icon = notice.icon {
                Image(systemName: icon)
                    .font(.footnote)
                    .foregroundStyle(notice.tint)
                    .frame(width: 18)
                    .accessibilityHidden(true)
            }
            Text(notice.text)
                .font(.footnote)
                .foregroundStyle(notice.icon == nil ? Color.textTertiary : Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(engine.schedules) { s in
                    Button { editing = s } label: {
                        AlarmChip(time: ClockFormat.digits(s.timeDate),
                                  detail: s.label.isEmpty ? WakeText.repeatText(s) : s.label,
                                  isOn: s.isEnabled)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button(s.isEnabled ? "Turn Off" : "Turn On") { engine.setEnabled(s.id, !s.isEnabled) }
                        Button("Edit") { editing = s }
                        Button("Delete", role: .destructive) { pendingDelete = s }
                    }
                    .accessibilityLabel("\(ClockFormat.short(s.timeDate)), \(WakeText.repeatText(s))\(s.label.isEmpty ? "" : ", \(s.label)")")
                    .accessibilityValue(s.isEnabled ? "On" : "Off")
                    .accessibilityHint("Opens the alarm. Touch and hold for more options.")
                    .accessibilityAction(named: Text(s.isEnabled ? "Turn off" : "Turn on")) {
                        engine.setEnabled(s.id, !s.isEnabled)
                    }
                }
                Button { creating = true } label: { AddChip() }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Add alarm")
            }
            .padding(.vertical, 1)
        }
        .scrollClipDisabled()
    }

    @ViewBuilder
    private func bottom(_ m: HomeModel) -> some View {
        VStack(spacing: 2) {
            if let pill = m.pill {
                Button { showReadiness = true } label: {
                    // 44 pt hit target around the 31 pt pill.
                    StatusPill(icon: pill.icon, text: pill.text, tint: pill.tint, animated: pill.animated)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Readiness: \(pill.text)")
                .accessibilityHint("Shows whether your next alarm is ready")
                .transition(.opacity)
            }
            if let line = m.coverage {
                // U1: how far ahead WakeLock is really armed, and the first gap.
                Text(line)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(m.coverageWarn ? Color.statusWarning : Color.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.bottom, 10)
                    .transition(.opacity)
            }
            bottomControls(m)
        }
        .padding(.horizontal, WL.buttonMargin)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(Color.bgBase)
        .animation(stateAnimation, value: m.phase)
    }

    @ViewBuilder
    private func bottomControls(_ m: HomeModel) -> some View {
        VStack(spacing: 16) {
            if let action = m.primary {
                VStack(spacing: 4) {
                    Button(working ? action.busyTitle : action.title) { perform(action) }
                        .buttonStyle(WLButtonStyle(kind: action.isSecondary ? .secondary : .primary))
                        .disabled(working)
                    if let link = m.secondary {
                        Button { perform(link) } label: {
                            Text(link.title)
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(Color.textSecondary)
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .bottom)))
            }
            if let mode = m.slide {
                VStack(spacing: 12) {
                    SlideToWake(mode: mode) { slideCompleted(fromButton: false) }
                        .disabled(ending)
                    if m.showImUp {
                        ImUpTextButton(enabled: !ending) { slideCompleted(fromButton: true) }
                        Text("Or double-tap the track")
                            .font(.caption.weight(.medium))
                            .foregroundStyle(Color.textTertiary)
                            .accessibilityHidden(true)
                        if showDisarmLink {
                            // I'M UP failed: the way out is right here, not three screens away.
                            Button { showDisarm = true } label: {
                                Text("Emergency disarm")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(Color.statusCritical)
                                    .frame(minWidth: 44, minHeight: 44)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityHint("Stops every WakeLock alarm and pauses arming.")
                        }
                    }
                }
                .transition(.opacity)
            }
        }
    }

    /// Shown for an hour after a failed I'M UP.
    private var showDisarmLink: Bool {
        guard let at = imUpFailedAt else { return false }
        return Date().timeIntervalSince(at) < 3600
    }

    private var deleteDialogShown: Binding<Bool> {
        Binding(get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } })
    }

    // MARK: Actions

    private func perform(_ action: HomeModel.Action) {
        switch action {
        case .addAlarm:
            creating = true
        case .turnOn(let id, _):
            engine.setEnabled(id, true)
        case .allowAlarms:
            run { await engine.requestAlarmsPermission() }
        case .openSettings:
            WL.openSystemSettings()
        case .openDenied:
            showAlarmsDenied = true
        case .resume:
            run { await engine.resumeArming() }
        case .rearm:
            run { await engine.verifyNow() }
        case .openVibration:
            showVibration = true
        case .endAtMac:
            showDeskSession = true
        }
    }

    /// Runs an engine call while the primary button shows its busy title.
    private func run(_ work: @escaping @MainActor () async -> Void) {
        guard !working else { return }
        working = true
        Task { @MainActor in
            await work()
            working = false
        }
    }

    private func slideCompleted(fromButton: Bool) {
        let now = Date()
        // The quick test ends without the "end this morning early?" question.
        if engine.isWakeWindowOpen(now: now), engine.activePhoneOccurrence(now: now)?.isTest != true {
            earlyMessage = Self.earlyMessage(engine: engine, now: now)
            confirmEarly = true
        } else {
            // While ringing, the slide has already given its success haptic; the button (and
            // a slide before the alarm) gets one only once I'M UP is confirmed.
            endMorning(haptic: fromButton || !engine.isMorningRunning(now: now))
        }
    }

    /// Morning 02 copy: "The 6:30 pulses won't start today. Tomorrow stays locked in."
    /// Only claims the next morning is locked in when iOS really holds all of it.
    static func earlyMessage(engine: AlarmEngine, now: Date) -> String {
        guard let active = engine.activePhoneOccurrence(now: now) else {
            return "This morning's pulses won't start today."
        }
        let first = "The \(ClockFormat.digits(active.start)) pulses won't start today."
        guard let after = engine.planned.first(where: { $0.start > active.end }) else {
            return first
        }
        let h = engine.health(after, now: now)
        guard h.isComplete else { return "\(first) Later mornings aren't affected." }
        let when = Calendar.autoupdatingCurrent.isDateInTomorrow(after.start) ? "Tomorrow" : WakeText.dayTime(after.start)
        return "\(first) \(when) stays locked in."
    }

    private func endMorning(haptic: Bool) {
        guard !ending else { return }
        ending = true
        let now = Date()
        // Captured before the press: "You're up" only for a morning that really existed (U9).
        let active = engine.activePhoneOccurrence(now: now)
        let pulses = active.map { engine.pulseInfo(for: $0, now: now).index } ?? 0
        let early = active.map { now < $0.start } ?? false
        let isTest = active?.isTest ?? false
        let start = active?.start
        let end = active?.end
        Task { @MainActor in
            // Returns as soon as the removal is verified; the next mornings are armed after.
            let ok = await engine.imUp()
            ending = false
            if ok {
                imUpFailedAt = nil
                if haptic { buttonEndCount += 1 }
                if active != nil && !isTest {
                    // The success screen says the same thing as the banner, so drop the banner.
                    engine.banner = nil
                    success = WakeResult(endedAt: Date(), start: start, end: end, pulses: pulses, early: early)
                }
            } else {
                failureCount += 1
                imUpFailedAt = Date()
            }
        }
    }
}

// MARK: - Home state

/// Everything the Home screen shows for one engine state at one instant.
struct HomeModel {
    struct Labels {
        var start: String
        var caption: String
        var end: String
        var color: Color = .textTertiary
        var edge: Color = .textSecondary
    }

    struct Notice {
        var icon: String?
        var tint: Color
        var text: String
    }

    struct Pill {
        var icon: String
        var text: String
        var tint: Color
        var animated = false
    }

    enum Action {
        case addAlarm
        case turnOn(UUID, String)
        case allowAlarms
        case openSettings
        case openDenied
        case resume
        case rearm
        case openVibration
        case endAtMac

        var title: String {
            switch self {
            case .addAlarm: return "Add alarm"
            case .turnOn(_, let what): return "Turn on \(what)"
            case .allowAlarms: return "Allow Alarms"
            case .openSettings: return "Open Settings"
            case .openDenied: return "How to turn Alarms on"
            case .resume: return "Resume arming"
            case .rearm: return "Re-arm"
            case .openVibration: return "Shorten duration"
            case .endAtMac: return "End at your Mac"
            }
        }

        var busyTitle: String {
            switch self {
            case .rearm: return "Re-arming…"
            case .resume: return "Resuming…"
            case .allowAlarms: return "Asking iOS…"
            case .addAlarm, .turnOn, .openSettings, .openDenied, .openVibration, .endAtMac: return title
            }
        }

        var isSecondary: Bool {
            switch self {
            case .rearm, .turnOn, .resume, .openVibration: return true
            case .addAlarm, .allowAlarms, .openSettings, .openDenied, .endAtMac: return false
            }
        }
    }

    var header: HeaderState = .off
    var showGear = true
    var eyebrow = ""
    var heroDate: Date?
    var heroDimmed = false
    var subline = ""
    var sublineLarge = false
    var sublineColor: Color = .textSecondary
    var comb: CombView.Style = .off
    var labels: Labels?
    var notice: Notice?
    var showChips = true
    var pill: Pill?
    /// U1: "Armed through Thu 6:30", plus the first gap if there is one.
    var coverage: String?
    var coverageWarn = false
    var primary: Action?
    var secondary: Action?
    var slide: SlideToWake.Mode?
    var showImUp = false

    /// Changes only when the layout changes (not every second), to drive state transitions.
    var phase: String {
        let slideKind: String
        switch slide {
        case .none: slideKind = "none"
        case .some(.locked): slideKind = "locked"
        case .some(.available): slideKind = "available"
        case .some(.ringing): slideKind = "ringing"
        }
        return [header.title, primary?.title ?? "-", secondary?.title ?? "-", slideKind,
                showChips ? "chips" : "-", notice?.text ?? "-", pill == nil ? "-" : "pill",
                coverage == nil ? "-" : "coverage"].joined(separator: "|")
    }

    /// `watchReady`: every required Watch checklist item is ticked (WakeLock can't see the Watch).
    @MainActor
    init(engine: AlarmEngine, now: Date, watchReady: Bool = true) {
        let running = engine.isMorningRunning(now: now)
        // Commitments are independent: the slide ends iPhone-dismissed sequences only; a Desk
        // Lock session ends at the Mac (primary "End at your Mac").
        let phone = engine.activePhoneOccurrence(now: now)
        let desk = engine.activeDesk
        let active = phone ?? desk

        // Morning 03 / 04: ringing or running between pulses. The gear stays, so Emergency
        // disarm is always reachable.
        if running {
            header = .waking
            showChips = false
            heroDate = now
            if let a = active {
                let p = engine.pulseInfo(for: a, now: now)
                let weekday = a.start.formatted(.dateTime.weekday(.abbreviated))
                eyebrow = a.isTest ? "Quick test · \(ClockFormat.digits(a.start))" : "\(weekday) · Alarm \(ClockFormat.digits(a.start))"
                subline = p.index > 0 ? "Pulse \(p.index) of \(p.total) · every \(p.interval) s" : "First pulse in \(p.nextIn) s"
                comb = .ringing(p.fraction)
                labels = Labels(start: ClockFormat.digits(a.start), caption: "Next pulse in \(p.nextIn) s",
                                end: ClockFormat.digits(a.end))
            } else {
                eyebrow = "Alarm"
                subline = "Pulses are ringing"
                comb = .ringing(0.5)
            }
            notice = Notice(icon: nil, tint: .textTertiary,
                            text: "Stopping a pulse on your Watch won't end the morning. Slide here when you're up.")
            slide = .ringing("Slide to end the alarm")
            showImUp = true
            if let desk, desk.start <= now.addingTimeInterval(AlarmEngine.earlyDismissWindow) {
                primary = .endAtMac
                if phone == nil && !engine.untrackedRinging {
                    notice = Notice(icon: "desktopcomputer", tint: .textTertiary,
                                    text: "This session ends at your Mac. Scan or type the code shown on your Mac.")
                    slide = nil
                    showImUp = false
                }
            }
            return
        }

        let status = engine.status(now: now)
        let next = engine.nextOccurrence(now: now)
        let windowOpen = engine.isWakeWindowOpen(now: now)
        let duration = engine.settings.durationMinutes

        switch status {
        case .armed:
            // Home 01 (and Morning 01 when the wake window is open). "Locked in" and "Ready"
            // only ever come from status == .armed (U8).
            header = .locked
            comb = .armed
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                if engine.systemReadFailed {
                    pill = Pill(icon: "exclamationmark.triangle.fill", text: "Not verified", tint: .statusWarning)
                } else if !watchReady {
                    pill = Pill(icon: "applewatch", text: "Check Watch", tint: .statusWarning)
                } else {
                    pill = Pill(icon: "checkmark.shield.fill", text: "Ready", tint: .statusArmed)
                }
            }

        case .ringing:
            // Normally caught above (running); kept for completeness.
            header = .waking
            comb = .ringing(0.5)
            if let next { showNext(next, now: now, windowOpen: windowOpen) }

        case .arming(let p):
            // Home 02.
            header = .arming
            let fraction = Double(p.done) / Double(max(p.total, 1))
            comb = .arming(fraction)
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
            } else {
                eyebrow = "Locking in"
                subline = "Scheduling pulses"
            }
            let caption = "Scheduling pulses · \(p.done) of \(p.total)"
            if var l = labels { l.caption = caption; labels = l } else { subline = caption }
            pill = Pill(icon: "waveform", text: "Checking…", tint: .textSecondary, animated: true)

        case .incomplete:
            // Home 06.
            header = .attention
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                let h = engine.health(next, now: now)
                comb = .partial(Double(h.present) / Double(max(h.expected, 1)))
                if var l = labels { l.caption = "\(h.present) of \(h.expected) scheduled"; l.color = .statusWarning; labels = l }
                pill = Pill(icon: "exclamationmark.triangle.fill", text: "Partial", tint: .statusWarning)
            }
            if engine.learnedCapacity != nil {
                // iOS's limit is the cause: Re-arm can't fix it, a shorter sequence can.
                notice = Notice(icon: "exclamationmark.triangle.fill", tint: .statusWarning,
                                text: "iOS can't hold the whole sequence. Shorten the duration in Settings › Vibration.")
                primary = .openVibration
            } else {
                notice = Notice(icon: "exclamationmark.triangle.fill", tint: .statusWarning,
                                text: "iOS accepted only part of the sequence. Pulses may stop early unless you re-arm.")
                primary = .rearm
            }

        case .notArmed:
            // Home 06 layout with nothing held.
            header = .attention
            comb = .off
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                let h = engine.health(next, now: now)
                if var l = labels { l.caption = "0 of \(h.expected) scheduled"; l.color = .statusCritical; labels = l }
            }
            pill = Pill(icon: "xmark.octagon.fill", text: "Not armed", tint: .statusCritical)
            let when = next.map { WakeText.dayTime($0.start) } ?? "your next alarm"
            notice = Notice(icon: "exclamationmark.octagon.fill", tint: .statusCritical,
                            text: "The pulses for \(when) aren't scheduled. Tap Re-arm to fix it.")
            primary = .rearm

        case .needsPermission:
            // Home 05.
            header = .attention
            comb = .off
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
            } else if let s = engine.enabledSchedules.first {
                showSchedule(s, eyebrow: "Next alarm", durationMinutes: duration)
            }
            dimLabels(caption: "Nothing scheduled")
            heroDimmed = true
            let notAsked = engine.authorization == .notDetermined
            subline = notAsked ? "Won't pulse until you allow Alarms" : "Won't pulse: Alarms are off for WakeLock"
            sublineColor = .statusCritical
            notice = Notice(icon: "exclamationmark.triangle.fill", tint: .statusCritical,
                            text: "iOS only delivers the morning sequence if WakeLock is allowed to schedule alarms.")
            if notAsked {
                primary = .allowAlarms
            } else {
                primary = .openSettings
                secondary = .openDenied
            }

        case .paused:
            // No frame: Home 04 layout with Resume arming.
            header = .paused
            comb = .off
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
            } else if let s = engine.enabledSchedules.first {
                showSchedule(s, eyebrow: "Next alarm", durationMinutes: duration)
            }
            dimLabels(caption: "Sequence paused")
            heroDimmed = true
            subline = "Arming is paused · nothing will pulse"
            sublineColor = .textTertiary
            notice = Notice(icon: "pause.circle", tint: .textTertiary,
                            text: "Emergency disarm removed every WakeLock alarm. Resume arming to lock your mornings in again.")
            primary = .resume

        case .noAlarms:
            header = .off
            comb = .off
            if engine.schedules.isEmpty {
                // Home 03.
                eyebrow = "No alarms"
                subline = "Set a time. Your wrist does the rest."
                sublineLarge = true
                showChips = false
                primary = .addAlarm
            } else if let first = engine.schedules.first, engine.enabledSchedules.isEmpty {
                // Home 04.
                showSchedule(first, eyebrow: "All alarms off", durationMinutes: duration)
                heroDimmed = true
                subline = "Nothing will pulse tomorrow"
                sublineColor = .textTertiary
                dimLabels(caption: "Sequence off")
                primary = .turnOn(first.id, "\(ClockFormat.short(first.timeDate)) \(WakeText.repeatText(first))")
            } else {
                eyebrow = "Nothing upcoming"
                subline = "No alarm is due in the next few days."
            }
        }

        // The slide sits under every armed-ish state: available in the hour before the alarm
        // (Morning 01, no pill), otherwise locked with the time it opens.
        if engine.canEnd(now: now) {
            slide = .available("Slide to wake early")
            showImUp = true
            if case .armed = status { pill = nil }
        } else if let next {
            switch status {
            case .armed, .arming, .incomplete, .notArmed, .ringing:
                let opens = next.start.addingTimeInterval(-AlarmEngine.earlyDismissWindow)
                slide = .locked("Slide to wake · opens \(ClockFormat.digits(opens))")
            case .noAlarms, .needsPermission, .paused:
                break
            }
        }

        // A Desk Lock session due within the hour can be completed early at the Mac.
        if desk != nil && primary == nil { primary = .endAtMac }

        // U1: from the engine's verified coverage, never from the schedules alone.
        switch status {
        case .armed, .incomplete, .notArmed:
            let c = engine.coverage(now: now)
            if c.armedCount > 0, let through = c.armedThrough {
                var line = "Armed through \(WakeText.dayTime(through))."
                if let gap = c.firstGap {
                    line += " Open WakeLock before \(WakeText.dayTime(gap.start)) to keep it going."
                    coverageWarn = true
                }
                coverage = line
            }
        case .arming, .ringing, .noAlarms, .needsPermission, .paused:
            break
        }
    }

    private mutating func showNext(_ occ: Occurrence, now: Date, windowOpen: Bool) {
        eyebrow = WakeText.dayEyebrow(occ.start)
        heroDate = occ.start
        let countdown = WakeText.countdown(to: occ.start, now: now)
        subline = windowOpen ? "\(countdown) · you can get up early" : countdown
        labels = Labels(start: ClockFormat.digits(occ.start), caption: "Silent pulses until you're up",
                        end: ClockFormat.digits(occ.end))
    }

    /// Hero for a schedule when there is no planned occurrence to show.
    private mutating func showSchedule(_ s: WakeSchedule, eyebrow e: String, durationMinutes: Int) {
        eyebrow = e
        heroDate = s.timeDate
        let end = s.timeDate.addingTimeInterval(TimeInterval(durationMinutes * 60))
        labels = Labels(start: ClockFormat.digits(s.timeDate), caption: "Nothing scheduled", end: ClockFormat.digits(end))
    }

    /// Off-state labels (Home 04 / 05): everything in the quaternary grey.
    private mutating func dimLabels(caption: String) {
        guard var l = labels else { return }
        l.caption = caption
        l.color = .textQuaternary
        l.edge = .textQuaternary
        labels = l
    }
}

/// What the "You're up" screen reports about the morning that just ended.
struct WakeResult: Identifiable {
    let id = UUID()
    let endedAt: Date
    let start: Date?
    let end: Date?
    let pulses: Int
    let early: Bool
}

// MARK: - You're up (Morning 05)

struct WakeUpSuccessView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false
    let result: WakeResult

    init(result: WakeResult) {
        self.result = result
    }

    var body: some View {
        let now = Date()
        let next = engine.nextOccurrence(now: now)
        let verified = engine.verifiedMornings(now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HeaderStatus(state: .up)
                    .frame(minHeight: 44, alignment: .leading)
                    .padding(.top, 4)

                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: "\(result.endedAt.formatted(.dateTime.weekday(.abbreviated))) · \(ClockFormat.digits(result.endedAt))")
                    HeroText(text: "You're up.", size: 48, weight: .light)
                        .accessibilityAddTraits(.isHeader)
                    Text(summary)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(Color.textSecondary)
                }
                .padding(.top, 67)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 12)

                if let start = result.start, let end = result.end {
                    VStack(spacing: 10) {
                        CombView(style: .off)
                        CombLabels(start: ClockFormat.digits(start), caption: "Sequence ended", end: ClockFormat.digits(end))
                    }
                    .padding(.top, 48)
                    .accessibilityElement(children: .combine)
                }

                VStack(spacing: 0) {
                    if let next {
                        let h = engine.health(next, now: now)
                        CheckRow(status: h.isComplete ? .ok : (engine.progress != nil ? .pending : .warn),
                                 title: "Next alarm",
                                 subtitle: engine.schedule(for: next).map { WakeText.repeatText($0) },
                                 value: WakeText.dayTime(next.start))
                    } else {
                        CheckRow(status: .pending, title: "Next alarm", subtitle: "None set", value: nil)
                    }
                    if verified.isEmpty, let p = engine.progress {
                        // I'M UP returned as soon as this morning ended; the next ones arm now.
                        CheckRow(status: .pending, title: "Locked in ahead", subtitle: "Scheduling the next mornings",
                                 value: "\(p.done)/\(p.total)")
                    } else if verified.isEmpty {
                        CheckRow(status: next == nil ? .pending : .warn, title: "Locked in ahead",
                                 subtitle: next == nil ? "Nothing to arm" : "Not locked in yet. Check Readiness on Home.",
                                 value: nil)
                    } else {
                        CheckRow(status: .ok, title: "Locked in ahead",
                                 subtitle: "\(WakeText.weekdays(verified.map(\.start))) locked in",
                                 value: WakeText.mornings(verified.count))
                    }
                }
                .padding(.top, 32)
                .opacity(appeared ? 1 : 0)
            }
            .padding(.horizontal, WL.margin)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom) {
            Button("Done") { dismiss() }
                .buttonStyle(WLButtonStyle(kind: .secondary))
                .padding(.horizontal, WL.buttonMargin)
                .padding(.bottom, 8)
        }
        .wlScreen()
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(response: 0.6, dampingFraction: 0.9)) { appeared = true }
        }
    }

    private var summary: String {
        let time = ClockFormat.digits(result.endedAt)
        if result.start == nil { return "Up at \(time). Ringing alarms ended." }
        if result.early || result.pulses == 0 { return "Ended early at \(time), before the first pulse" }
        return "Up at \(time) after \(result.pulses) \(result.pulses == 1 ? "pulse" : "pulses")"
    }
}

// MARK: - Banner

/// Engine message ("Good morning. This morning's alarm is off."). Tap to dismiss. It clears
/// itself after 5 s unless it carries a recovery step, which stays until tapped. Placed at the
/// top of the root view, and at the top of sheets that need it. VoiceOver announces it from the
/// engine, once.
struct BannerView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        ZStack {
            if let text = engine.banner {
                Text(text)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .background(Capsule().fill(Color.bgElevated))
                    .overlay(Capsule().strokeBorder(Color.lineStrong, lineWidth: 1))
                    .padding(.vertical, 12).padding(.horizontal, 20)
                    .transition(reduceMotion ? .opacity : .opacity.combined(with: .move(edge: .top)))
                    .task(id: text) {
                        guard !Self.carriesRecoveryStep(text) else { return }
                        try? await Task.sleep(for: .seconds(5))
                        if engine.banner == text { engine.banner = nil }
                    }
                    .onTapGesture { engine.banner = nil }
                    .accessibilityAddTraits(.isStaticText)
                    .accessibilityHint("Double-tap to dismiss")
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(response: 0.4, dampingFraction: 0.85), value: engine.banner)
    }

    /// Messages that tell the person what to do next (e.g. "Use Emergency disarm") must not
    /// vanish before they can act on them.
    static func carriesRecoveryStep(_ text: String) -> Bool {
        let markers = ["Emergency disarm", "Settings", "delete the app", "Try again", "See Readiness", "Reinstall", "Allow Alarms"]
        return markers.contains { text.contains($0) }
    }
}

// MARK: - Schedule helpers

extension WakeSchedule {
    static func newDefault() -> WakeSchedule {
        WakeSchedule(hour: 6, minute: 30, days: Weekday.weekdays)
    }

    var timeDate: Date { Self.referenceDate(hour: hour, minute: minute) }

    /// hour:minute on a fixed day with no daylight-saving transition, for display and pickers
    /// (using "today" could shift a time that doesn't exist today, e.g. 02:30 on spring-forward day).
    static func referenceDate(hour: Int, minute: Int) -> Date {
        Calendar.autoupdatingCurrent.date(from: DateComponents(year: 2001, month: 1, day: 15, hour: hour, minute: minute)) ?? Date()
    }
}
