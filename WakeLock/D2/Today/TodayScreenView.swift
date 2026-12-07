// Direction 2 Today, drawn from a resolved `TodayScreenModel` (Shared/Core/D2/TodayScreen.swift).
// No engine access here, so previews render it with SAMPLE data; `TodayView` feeds it live.
//
// Figma page 06: 1a 52:1088 · 1b 52:1211 · 1c 52:1336 · 1d 52:1468 · 1d-b 68:6194 · 1e 53:233 ·
// 1f 53:365 · 1g 53:428 · 1h 53:561 (ordered list) · 1i 53:635 (SE 375).
import SwiftUI

struct TodayScreenView: View {
    let input: TodayScreenInputs
    let model: TodayScreenModel
    let nav: NavState
    var routes: TodayRoutes = .preview
    /// Engine actions the view can't route (arm now, resume arming, iOS Settings).
    var perform: (TodayAction) -> Void = { _ in }
    /// The moon was released at a minute of the day (bedtime).
    var commitBedtime: (Int) -> Void = { _ in }
    /// The sun was released at a minute of the day (wake).
    var proposeWake: (Int) -> Void = { _ in }
    /// Previews: force the ordered list (1h) regardless of text size / VoiceOver.
    var forceList: Bool? = nil
    /// Shell-supplied pieces from other areas (nil in previews, so this view stays engine-free):
    /// the failure banner (More: `D2FailureBannerSlot`) above the dial, and the Desk Lock and
    /// tonight's sleep cards (More: `D2DeskTodayCard`, Sleep: `D2SleepTonightCard`) under it.
    var bannerSlot: AnyView? = nil
    var cardsSlot: AnyView? = nil
    /// Bedtime blocking is applied now: offer Emergency (its unlock lives in the hub).
    var bedtimeUnlockAvailable: Bool = false
    /// Settings › Guidance lines. Off hides calm guidance only; critical warnings always show.
    var guidanceEnabled: Bool = true

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var explaining = false
    @State private var nightCollapsed = false
    @State private var confirmFlexibleEnd = false

    private var usesList: Bool {
        forceList ?? DialListModel.prefersList(isAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize,
                                               isVoiceOverRunning: voiceOver)
    }

    private var showsEmergency: Bool {
        model.showsEmergency || nav.showsEmergency || bedtimeUnlockAvailable
    }

    /// Alarm problems, ringing and lights out without a confirmed test alarm are critical.
    private var showsGuidanceLine: Bool {
        let critical: Bool
        switch model.kind {
        case .alarmProblem, .ringing, .lightsOut(wristConfirmed: false): critical = true
        default: critical = false
        }
        return MoreSettings.showsGuidance(isCritical: critical, enabled: guidanceEnabled)
    }

    /// The other areas' cards: not at lights out (the night view stays minimal) or Locked In.
    private var showsCards: Bool { !model.kind.isNight && model.kind != .lockedIn }

    var body: some View {
        GeometryReader { geo in
            ScrollView {
                Group {
                    if usesList {
                        listLayout
                    } else {
                        dialLayout(dialSize: Self.dialSize(width: geo.size.width, height: geo.size.height))
                    }
                }
                .padding(.horizontal, LI.Space.margin)
                .padding(.bottom, LI.Space.s24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .toolbar(.hidden, for: .navigationBar)
        .background((model.kind.isNight ? LI.Colors.nightSurface : LI.Colors.bg).ignoresSafeArea())
        .alert("End focus now?", isPresented: $confirmFlexibleEnd) {
            Button("End", role: .destructive) { routes.endFocusEarly() }
            Button("Keep going", role: .cancel) {}
        } message: {
            Text("It is recorded as ended early.")
        }
    }

    /// 296 pt on a 393 × 852 phone; smaller on short screens (SE 375 × 667 ≈ 240 pt, 1i).
    static func dialSize(width: CGFloat, height: CGFloat) -> CGFloat {
        max(200, min(296, width - 2 * LI.Space.margin, height * 0.36))
    }

    // MARK: Dial layout (1a–1g, 1i)

    @ViewBuilder
    private func dialLayout(dialSize: CGFloat) -> some View {
        VStack(spacing: 0) {
            header
                .padding(.top, LI.Space.s16)
                .padding(.bottom, LI.Space.s12)

            if let bannerSlot {
                bannerSlot.padding(.bottom, LI.Space.s12)
            }

            LIDayDial(model: model.dial, nightOnly: model.dialNightOnly,
                      handles: model.showsTonightHandles
                        ? DialTonightHandles(onBedtimeEnd: commitBedtime, onWakeEnd: proposeWake) : nil,
                      onExplain: { withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { explaining = true } }) {
                dialCentre(size: dialSize)
            }
            .frame(width: dialSize, height: dialSize)
            .frame(maxWidth: .infinity)

            if !model.dialNightOnly {
                TodayDialLegend(entries: DialLegend.compact(DialLegend.entries(for: model.dial))) {
                    withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { explaining.toggle() }
                }
                .padding(.top, LI.Space.s8)
            }
            if explaining {
                TodayDialExplainer(entries: DialLegend.entries(for: model.dial),
                                   rows: DialLegend.explain(model.dial, style: input.today.clockStyle)) {
                    withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { explaining = false }
                }
                .padding(.top, LI.Space.s12)
                .transition(.opacity)
            }

            content
                .padding(.top, LI.Space.s20)
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: LI.Space.s8) {
            Text(model.header)
                .liFont(.labelCaps)
                .foregroundStyle(LI.Colors.textSecondary)
                .lineLimit(2)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: LI.Space.s8)
            if showsEmergency {
                LITextButton("Emergency", tone: .secondary, action: routes.openEmergency)
                    .accessibilityHint("Opens the emergency options.")
            } else if let trailing = model.headerTrailing {
                Text(trailing).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            }
            if model.kind != .lockedIn {
                LIIconButton(icon: .gear, accessibilityLabel: "Settings", action: routes.openSettings)
            }
        }
    }

    @ViewBuilder
    private func dialCentre(size: CGFloat) -> some View {
        let c = model.centre
        VStack(spacing: LI.Space.s4) {
            if let eyebrow = c.eyebrow {
                Text(eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.7)
            }
            switch c.style {
            case .ownerLine:
                Text(c.primary)
                    .liFont(.guidance)
                    .foregroundStyle(model.kind.isNight ? LI.Colors.night : LI.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(4)
                    .minimumScaleFactor(0.7)
            case .countdown, .value:
                Text(c.primary)
                    .liFont(.numeralsL)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
            case .timer:
                HStack(alignment: .firstTextBaseline, spacing: LI.Space.s4) {
                    Text(c.primary)
                        .liFont(.numeralsL)
                        .foregroundStyle(LI.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .contentTransition(.numericText())
                    if let t = c.target, D2Format.timerNeedsMinLabel(seconds: t.timeIntervalSince(input.today.now)) {
                        Text("min").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    }
                }
            }
            if let detail = c.detail {
                Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
        }
        .frame(maxWidth: size * 0.70)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.centreAccessibilityLabel)
        .accessibilityAddTraits(c.style == .timer ? .updatesFrequently : [])
    }

    // MARK: Content under the dial

    @ViewBuilder
    private var content: some View {
        VStack(spacing: LI.Space.s16) {
            if let below = model.below {
                VStack(spacing: LI.Space.s4) {
                    Text(below.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    Text(below.primary).liFont(.numeralsL).foregroundStyle(LI.Colors.night)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    if let d = below.detail {
                        Text(d).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    }
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }

            if !(model.kind.isNight && nightCollapsed) {
                if let headline = model.headline {
                    Text(headline).liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                }
                if !showsGuidanceLine {
                    // Settings › Guidance lines is off and nothing here is critical.
                    EmptyView()
                } else if model.kind == .morning {
                    // 1b: the owner line is in the dial centre; the habit stack goes here.
                    Text(model.guidance).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        .multilineTextAlignment(.center).frame(maxWidth: .infinity)
                } else if model.centre.style != .ownerLine {
                    // Lights out / ringing: the owner line (or the warning) is already in the centre.
                    LIGuidanceLine(text: model.guidance)
                }
                if let status = model.alarmStatus {
                    Label { Text(status) } icon: { Image(systemName: LIIcon.alarm.systemName) }
                        .liFont(.callout)
                        .foregroundStyle(LI.Colors.textPrimary)
                        .accessibilityElement(children: .combine)
                }
                if let sub = model.subline {
                    Text(sub).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity)
                }

                if !model.shortRows.isEmpty && !model.kind.isNight && model.kind != .lockedIn {
                    VStack(spacing: 0) {
                        ForEach(model.shortRows) { row in
                            LIShortItemRow(time: row.time, title: row.title, detail: row.detail,
                                           trailing: row.trailing, isNext: row.isNext)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(row.accessibilityLabel)
                        }
                    }
                }

                if model.showsPhilosophy {
                    LIDailyPhilosophySlot(date: input.today.now)
                }

                if model.kind == .lockedIn {
                    Text(model.readiness.text).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .accessibilityLabel(model.readiness.accessibilityLabel)
                    Text(TodayScreenResolver.lockedInRule).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                } else if !model.kind.isNight {
                    LIReadinessRow(model: model.readiness, action: routes.openReadiness)
                }

                if let action = model.action {
                    actionView(action)
                }

                if showsCards, let cardsSlot {
                    cardsSlot
                }
            }

            if model.showsDoneForTonight {
                LITextButton(nightCollapsed ? "Show details" : "Done for tonight", tone: .secondary) {
                    withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { nightCollapsed.toggle() }
                }
                .frame(maxWidth: .infinity)
            }

            classicHomeButton

            if model.kind == .lockedIn {
                HStack {
                    LITextButton("Emergency", tone: .secondary, action: routes.openEmergency)
                    Spacer()
                    TodayRevealTabsControl(action: routes.revealTabs)
                }
            }
        }
    }

    @ViewBuilder
    private func actionView(_ action: TodayAction) -> some View {
        switch action {
        case .holdToEndEarly:
            LIHoldToConfirm(purpose: .endEarly, label: action.title,
                            confirmationMessage: "Ends this focus block early. It is recorded as ended early.") {
                routes.endFocusEarly()
            }
        case .endFlexible:
            LIButton(action.title, icon: .close, variant: .secondary) { confirmFlexibleEnd = true }
        default:
            LIButton(action.title, icon: icon(action), variant: action.isPrimary ? .primary : .secondary) { run(action) }
        }
    }

    private func icon(_ a: TodayAction) -> LIIcon? {
        switch a {
        case .armNow, .resumeArming, .runTestAlarm, .allowAlarms: return .alarm
        case .openAlarmSettings: return .gear
        case .reviewTomorrow: return .calendar
        case .scanAtMac: return .desk
        case .lockIn: return .lock
        case .holdToEndEarly: return .hand
        case .endFlexible: return .close
        }
    }

    private func run(_ a: TodayAction) {
        switch a {
        case .runTestAlarm: routes.runTestAlarm()
        case .reviewTomorrow: routes.reviewTomorrow()
        case .scanAtMac: routes.openDeskProof()
        case .lockIn(let minutes): routes.lockIn(minutes)
        case .holdToEndEarly, .endFlexible: routes.endFocusEarly()
        case .armNow, .resumeArming, .openAlarmSettings, .allowAlarms: perform(a)
        }
    }

    // MARK: Ordered list (1h: accessibility text sizes / VoiceOver)

    private var listLayout: some View {
        let rows = TodayOrderedList.rows(input, model: model)
        return VStack(alignment: .leading, spacing: LI.Space.s16) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    Text("Today").liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    Text(subtitle).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                }
                Spacer(minLength: LI.Space.s8)
                LIIconButton(icon: .gear, accessibilityLabel: "Settings", action: routes.openSettings)
            }
            .padding(.top, LI.Space.s16)

            if let bannerSlot {
                bannerSlot
            }

            if showsEmergency {
                LITextButton("Emergency", tone: .critical, action: routes.openEmergency)
                    .accessibilityHint("Opens the emergency options.")
            }

            VStack(spacing: 0) {
                ForEach(rows) { row in
                    TodayListRowView(row: row, action: row.id == "tomorrow" ? routes.openReadiness : nil)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Today, in order")

            if let action = model.action {
                actionView(action)
            }
            if showsCards, let cardsSlot {
                cardsSlot
            }
            if model.showsPhilosophy {
                LIDailyPhilosophySlot(date: input.today.now)
            }
            classicHomeButton
        }
    }

    /// Keeps every v1.2 flow reachable until D2 rebuilds it (incl. the hour-before early I'M UP at
    /// lights out and the Desk pending panel). Not in Locked In (flagged).
    @ViewBuilder
    private var classicHomeButton: some View {
        if let open = routes.openClassicHome, model.kind != .lockedIn {
            LIButton("Classic Home", icon: .alarm, variant: .ghost, action: open)
                .accessibilityHint("Opens the previous Home screen with alarms, tonight's dial and I'M UP.")
        }
    }

    private var subtitle: String {
        let date = input.today.now.formatted(.dateTime.weekday(.wide).day().month(.wide))
        return [date, model.headerTrailing].compactMap { $0 }.joined(separator: D2Format.separator)
    }
}

// MARK: - Pieces

/// One numbered row of the 1h list. The current row has the ivory outline (the locked-in
/// accent, once per screen).
struct TodayListRowView: View {
    let row: TodayListRow
    var action: (() -> Void)?

    var body: some View {
        let content = VStack(alignment: .leading, spacing: LI.Space.s4) {
            Text("\(row.number). \(row.eyebrow)").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            Text(row.title).liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
            if let d = row.detail {
                Text(d).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, LI.Space.s12)
        .padding(.horizontal, row.isCurrent ? LI.Space.s12 : 0)
        .background {
            if row.isCurrent {
                RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                    .strokeBorder(LI.Colors.accent, lineWidth: LI.Stroke.control)
            }
        }
        .overlay(alignment: .bottom) {
            if !row.isCurrent { Rectangle().fill(LI.Colors.borderSubtle).frame(height: 1) }
        }

        Group {
            if let action {
                Button(action: action) { content }.buttonStyle(.plain)
                    .accessibilityHint("Opens readiness.")
            } else {
                content
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(row.accessibilityLabel)
        .accessibilityAddTraits(action == nil ? [] : .isButton)
    }
}

/// The compact legend line under the dial (REVIEW #13): "▬ Sleep · ━ 30 min+ · | Under 30 min",
/// with an info button that opens the full explanation (also on long-press of the dial).
struct TodayDialLegend: View {
    let entries: [DialLegendEntry]
    let onInfo: () -> Void

    var body: some View {
        Button(action: onInfo) {
            HStack(spacing: LI.Space.s12) {
                ForEach(entries) { e in
                    HStack(spacing: LI.Space.s4) {
                        TodayLegendMark(mark: e.mark)
                        Text(e.label)
                    }
                }
                Image(systemName: LIIcon.info.systemName).accessibilityHidden(true)
            }
            .liFont(.caption)
            .foregroundStyle(LI.Colors.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .frame(minHeight: LI.Space.hit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Dial key: " + entries.map(\.label).joined(separator: ", "))
        .accessibilityHint("Explains the dial.")
    }
}

struct TodayLegendMark: View {
    let mark: DialLegendEntry.Mark

    var body: some View {
        Group {
            switch mark {
            case .band:
                Capsule().fill(LI.Colors.night.opacity(0.8)).frame(width: 14, height: 6)
            case .thinArc:
                Capsule().fill(LI.Colors.night.opacity(0.55)).frame(width: 14, height: 3)
            case .arc:
                Capsule().fill(LI.Colors.surface3).overlay(Capsule().strokeBorder(LI.Colors.borderStrong, lineWidth: 1))
                    .frame(width: 14, height: 6)
            case .tick:
                Capsule().fill(LI.Colors.textPrimary).frame(width: 3, height: 10)
            case .notch:
                Capsule().fill(LI.Colors.textPrimary).frame(width: 2, height: 6)
            case .hand:
                Capsule().fill(LI.Colors.textPrimary).frame(width: 12, height: 2)
            case .kept:
                Capsule().fill(LI.Colors.accent).frame(width: 14, height: 6)
            case .missed:
                Capsule().strokeBorder(LI.Colors.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
                    .frame(width: 14, height: 6)
            }
        }
        .accessibilityHidden(true)
    }
}

/// The long-press explanation: what each mark means, then every arc and tick named.
struct TodayDialExplainer: View {
    let entries: [DialLegendEntry]
    let rows: [DialExplainRow]
    let onClose: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            HStack {
                Text("Reading the dial").liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                LIIconButton(icon: .close, accessibilityLabel: "Close", action: onClose)
            }
            ForEach(entries) { e in
                HStack(alignment: .firstTextBaseline, spacing: LI.Space.s8) {
                    TodayLegendMark(mark: e.mark).frame(width: 16)
                    Text(e.explanation).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
            if !rows.isEmpty {
                Divider().overlay(LI.Colors.borderSubtle)
                ForEach(rows) { r in
                    HStack(spacing: LI.Space.s8) {
                        TodayLegendMark(mark: r.mark).frame(width: 16)
                        Text(r.title).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                        Spacer(minLength: LI.Space.s8)
                        Text(r.detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .padding(LI.Space.s16)
        .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(LI.Colors.surface1))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
            .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
    }
}

/// 1f: "Plan · Progress / press 1 s" — the deliberate control that reveals the collapsed tab bar
/// in Locked In (NavPolicy `.collapsed`). VoiceOver: a named action (the confirmation is the
/// shell's job when it reveals the tabs).
struct TodayRevealTabsControl: View {
    let action: () -> Void
    @State private var pressing = false

    var body: some View {
        VStack(spacing: LI.Space.s2) {
            Text("Plan · Progress").liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
            Text("press 1 s").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)   // 6.2:1 on surface2 (textTertiary was below 4.5:1)
        }
        .padding(.horizontal, LI.Space.s20)
        .frame(minHeight: 56)
        .background(Capsule().fill(pressing ? LI.Colors.surface3 : LI.Colors.surface2))
        .overlay(Capsule().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
        .contentShape(Capsule())
        .onLongPressGesture(minimumDuration: 1, perform: action, onPressingChanged: { pressing = $0 })
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Plan and Progress")
        .accessibilityHint("Shows the tab bar during Locked In.")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: Text("Show Plan and Progress"), action)
    }
}
