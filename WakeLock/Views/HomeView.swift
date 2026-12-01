// Home (Figma 04 · Prototype A: Home 01–06, Morning 01–05).
// One screen whose hero, comb and bottom control follow the engine's state.
import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var editing: WakeSchedule?
    @State private var creating = false
    @State private var showSettings = false
    @State private var showReadiness = false
    @State private var showAlarmsDenied = false
    @State private var confirmEarly = false
    @State private var earlyStart: Date?
    @State private var ending = false
    @State private var success: WakeResult?

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                screen(HomeModel(engine: engine, now: context.date))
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
            .fullScreenCover(item: $success) { WakeUpSuccessView(result: $0) }
            .alert("End this morning early?", isPresented: $confirmEarly) {
                Button("Cancel", role: .cancel) {}
                Button("End early") { endMorning() }
            } message: {
                Text(earlyMessage)
            }
            .overlay(alignment: .top) { BannerView() }
        }
        .preferredColorScheme(.dark)
    }

    private var earlyMessage: String {
        guard let earlyStart else { return "This morning's pulses won't start today." }
        return "The \(ClockFormat.digits(earlyStart)) pulses won't start today. Later mornings stay armed."
    }

    // MARK: Layout

    @ViewBuilder
    private func screen(_ m: HomeModel) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                nav(m)
                hero(m).padding(.top, 56)
                sequence(m).padding(.top, 40)
                if let notice = m.notice {
                    noticeView(notice).padding(.top, 28)
                }
                if m.showChips {
                    chips.padding(.top, 36)
                }
            }
            .padding(.horizontal, WL.margin)
            .padding(.bottom, 24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { bottom(m) }
    }

    private func nav(_ m: HomeModel) -> some View {
        HStack {
            HeaderStatus(state: m.header)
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
            }
        }
        .frame(minHeight: 44)
        .padding(.top, 4)
    }

    private func hero(_ m: HomeModel) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Eyebrow(text: m.eyebrow)
            if let date = m.heroDate {
                HeroClock(date: date, dimmed: m.heroDimmed)
            } else {
                HeroText(text: "--:--", dimmed: true)
                    .accessibilityLabel("No time set")
            }
            Text(m.subline)
                .font(.subheadline)
                .foregroundStyle(m.sublineColor)
                .contentTransition(.numericText())
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    private func sequence(_ m: HomeModel) -> some View {
        VStack(spacing: 10) {
            CombView(style: m.comb)
            if let labels = m.labels {
                CombLabels(start: labels.start, caption: labels.caption, end: labels.end, captionColor: labels.color)
            }
        }
    }

    private func noticeView(_ notice: HomeModel.Notice) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            if let icon = notice.icon {
                Image(systemName: icon)
                    .font(.footnote)
                    .foregroundStyle(notice.tint)
            }
            Text(notice.text)
                .font(.subheadline)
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
                        Button("Delete", role: .destructive) { engine.delete(s.id) }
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
        VStack(spacing: 16) {
            if let pill = m.pill {
                Button { showReadiness = true } label: {
                    StatusPill(icon: pill.icon, text: pill.text, tint: pill.tint)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Readiness: \(pill.text)")
                .accessibilityHint("Shows what iOS is holding for your next alarm")
            }
            if let action = m.primary {
                Button(action.title) { perform(action) }
                    .buttonStyle(WLButtonStyle(kind: action.isSecondary ? .secondary : .primary))
            }
            if let mode = m.slide {
                VStack(spacing: 12) {
                    SlideToWake(mode: mode) { slideCompleted() }
                        .disabled(ending)
                    if m.showImUp {
                        ImUpTextButton(enabled: !ending) { slideCompleted() }
                        Text("Or double-tap the track")
                            .font(.caption)
                            .foregroundStyle(Color.textTertiary)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .padding(.horizontal, WL.buttonMargin)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(Color.bgBase)
    }

    // MARK: Actions

    private func perform(_ action: HomeModel.Action) {
        switch action {
        case .addAlarm:
            creating = true
        case .turnOn(let id, _):
            engine.setEnabled(id, true)
        case .allowAlarms:
            Task { await engine.requestAlarmsPermission() }
        case .openDenied:
            showAlarmsDenied = true
        case .resume:
            Task { await engine.resumeArming() }
        case .rearm:
            Task { await engine.verifyNow() }
        }
    }

    private func slideCompleted() {
        let now = Date()
        if engine.isWakeWindowOpen(now: now) {
            earlyStart = engine.activeOccurrence(now: now)?.start
            confirmEarly = true
        } else {
            endMorning()
        }
    }

    private func endMorning() {
        guard !ending else { return }
        ending = true
        let now = Date()
        let active = engine.activeOccurrence(now: now)
        let pulses = active.map { engine.pulseInfo(for: $0, now: now).index } ?? 0
        let early = active.map { now < $0.start } ?? false
        let isTest = active?.isTest ?? false
        let start = active?.start
        let end = active?.end
        Task {
            let ok = await engine.imUp()
            ending = false
            if ok && !isTest {
                success = WakeResult(endedAt: now, start: start, end: end, pulses: pulses, early: early)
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
    }

    enum Action {
        case addAlarm
        case turnOn(UUID, String)
        case allowAlarms
        case openDenied
        case resume
        case rearm

        var title: String {
            switch self {
            case .addAlarm: return "Add alarm"
            case .turnOn(_, let time): return "Turn on \(time)"
            case .allowAlarms: return "Allow Alarms"
            case .openDenied: return "Turn on Alarms"
            case .resume: return "Resume arming"
            case .rearm: return "Re-arm"
            }
        }

        var isSecondary: Bool {
            if case .rearm = self { return true }
            return false
        }
    }

    var header: HeaderState = .off
    var showGear = true
    var eyebrow = ""
    var heroDate: Date?
    var heroDimmed = false
    var subline = ""
    var sublineColor: Color = .textSecondary
    var comb: CombView.Style = .off
    var labels: Labels?
    var notice: Notice?
    var showChips = true
    var pill: Pill?
    var primary: Action?
    var slide: SlideToWake.Mode?
    var showImUp = false

    @MainActor
    init(engine: AlarmEngine, now: Date) {
        let running = engine.isMorningRunning(now: now)
        let active = engine.activeOccurrence(now: now)

        if running {
            header = .waking
            showGear = false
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
            return
        }

        let status = engine.status(now: now)
        let next = engine.nextOccurrence(now: now)
        let windowOpen = engine.isWakeWindowOpen(now: now)

        let duration = engine.settings.durationMinutes

        switch status {
        case .armed, .ringing:
            header = .locked
            comb = .armed
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                let h = engine.health(next, now: now)
                pill = Pill(icon: "checkmark.shield.fill", text: "Ready · \(h.present)/\(h.expected)", tint: .statusArmed)
            }

        case .arming(let p):
            header = .arming
            let fraction = Double(p.done) / Double(max(p.total, 1))
            comb = .arming(fraction)
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
            } else {
                eyebrow = "Arming"
            }
            let caption = "Scheduling pulses · \(p.done) of \(p.total)"
            if var l = labels { l.caption = caption; labels = l }
            pill = Pill(icon: "lock.rotation", text: "Arming · \(p.done)/\(p.total)", tint: .statusWarning)

        case .incomplete:
            header = .attention
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                let h = engine.health(next, now: now)
                comb = .partial(Double(h.present) / Double(max(h.expected, 1)))
                if var l = labels { l.caption = "\(h.present) of \(h.expected) scheduled"; l.color = .statusWarning; labels = l }
                pill = Pill(icon: "exclamationmark.triangle.fill", text: "Partial · \(h.present)/\(h.expected)", tint: .statusWarning)
            }
            notice = Notice(icon: "exclamationmark.triangle.fill", tint: .statusWarning,
                            text: "iOS accepted only part of the sequence. Pulses may stop early unless you re-arm.")
            primary = .rearm

        case .notArmed:
            header = .attention
            comb = .off
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                let h = engine.health(next, now: now)
                if var l = labels { l.caption = "0 of \(h.expected) scheduled"; l.color = .statusCritical; labels = l }
            }
            pill = Pill(icon: "xmark.octagon.fill", text: "Not armed", tint: .statusCritical)
            notice = Notice(icon: "exclamationmark.octagon.fill", tint: .statusCritical,
                            text: "iOS isn't holding the pulses for this morning. Re-arm to try again.")
            primary = .rearm

        case .needsPermission:
            header = .attention
            comb = .off
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                if var l = labels { l.caption = "Nothing scheduled"; labels = l }
            } else if let s = engine.enabledSchedules.first {
                showSchedule(s, eyebrow: "Next alarm", durationMinutes: duration)
            }
            let notAsked = engine.authorization == .notDetermined
            subline = notAsked ? "Won't pulse until you allow Alarms" : "Won't pulse: Alarms are off for WakeLock"
            sublineColor = .statusWarning
            notice = Notice(icon: "exclamationmark.triangle.fill", tint: .statusWarning,
                            text: "iOS only delivers the morning sequence if WakeLock is allowed to schedule alarms.")
            primary = notAsked ? .allowAlarms : .openDenied

        case .paused:
            header = .paused
            comb = .off
            if let next {
                showNext(next, now: now, windowOpen: windowOpen)
                if var l = labels { l.caption = "Sequence paused"; labels = l }
            } else if let s = engine.enabledSchedules.first {
                showSchedule(s, eyebrow: "Next alarm", durationMinutes: duration)
            }
            heroDimmed = true
            subline = "Arming is paused · nothing will pulse"
            primary = .resume

        case .noAlarms:
            header = .off
            comb = .off
            if engine.schedules.isEmpty {
                eyebrow = "No alarms"
                subline = "Set a time. Your wrist does the rest."
                showChips = false
                primary = .addAlarm
            } else if let first = engine.schedules.first, engine.enabledSchedules.isEmpty {
                showSchedule(first, eyebrow: "All alarms off", durationMinutes: duration)
                heroDimmed = true
                subline = "Nothing will pulse tomorrow"
                sublineColor = .textTertiary
                if var l = labels { l.caption = "Sequence off"; labels = l }
                primary = .turnOn(first.id, ClockFormat.short(first.timeDate))
            } else {
                eyebrow = "Nothing upcoming"
                subline = "No alarm is due in the next few days."
            }
        }

        // The slide sits under every armed-ish state: available in the hour before the alarm,
        // otherwise idle with the time it opens.
        if engine.canEnd(now: now) {
            slide = .available("Slide to wake early")
            showImUp = true
        } else if let next {
            switch status {
            case .armed, .arming, .incomplete, .notArmed, .ringing:
                let opens = next.start.addingTimeInterval(-AlarmEngine.earlyDismissWindow)
                slide = .locked("Slide to wake · opens \(ClockFormat.short(opens))")
            case .noAlarms, .needsPermission, .paused:
                break
            }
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
                    HeroText(text: "You're up.", size: 52)
                        .accessibilityAddTraits(.isHeader)
                    Text(summary)
                        .font(.subheadline)
                        .foregroundStyle(Color.textSecondary)
                }
                .padding(.top, 56)

                if let start = result.start, let end = result.end {
                    VStack(spacing: 10) {
                        CombView(style: .off)
                        CombLabels(start: ClockFormat.digits(start), caption: "Sequence ended", end: ClockFormat.digits(end))
                    }
                    .padding(.top, 40)
                }

                VStack(spacing: 0) {
                    if let next {
                        let h = engine.health(next, now: now)
                        CheckRow(status: h.isComplete ? .ok : .warn,
                                 title: "Next alarm",
                                 subtitle: engine.schedule(for: next).map { WakeText.repeatText($0) },
                                 value: WakeText.dayTime(next.start))
                    } else {
                        CheckRow(status: .pending, title: "Next alarm", subtitle: "None set", value: nil)
                    }
                    if verified.isEmpty {
                        CheckRow(status: next == nil ? .pending : .warn, title: "Locked in ahead",
                                 subtitle: next == nil ? "Nothing to arm" : "Not verified yet. Check Readiness on Home.",
                                 value: nil)
                    } else {
                        CheckRow(status: .ok, title: "Locked in ahead",
                                 subtitle: "\(WakeText.weekdays(verified.map(\.start))) verified",
                                 value: WakeText.mornings(verified.count))
                    }
                }
                .padding(.top, 32)
            }
            .padding(.horizontal, WL.margin)
        }
        .safeAreaInset(edge: .bottom) {
            Button("Done") { dismiss() }
                .buttonStyle(WLButtonStyle(kind: .secondary))
                .padding(.horizontal, WL.buttonMargin)
                .padding(.bottom, 8)
        }
        .wlScreen()
    }

    private var summary: String {
        let time = ClockFormat.short(result.endedAt)
        if result.early || result.pulses == 0 { return "Ended early at \(time), before the first pulse" }
        return "Up at \(time) after \(result.pulses) \(result.pulses == 1 ? "pulse" : "pulses")"
    }
}

// MARK: - Banner

struct BannerView: View {
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        if let text = engine.banner {
            Text(text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(Capsule().fill(Color.bgElevated))
                .overlay(Capsule().strokeBorder(Color.lineStrong, lineWidth: 1))
                .padding(.bottom, 12).padding(.horizontal, 20)
                .transition(.opacity)
                .task(id: text) {
                    try? await Task.sleep(for: .seconds(5))
                    withAnimation { engine.banner = nil }
                }
                .onTapGesture { withAnimation { engine.banner = nil } }
                .accessibilityAddTraits(.isStaticText)
        }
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
