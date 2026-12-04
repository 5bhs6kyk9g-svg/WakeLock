// Phase 1 placeholder screens for the Direction 2 tabs. They are deliberately plain: they prove
// the shell, the tokens, the components and the pure Today resolver against real engine data,
// and keep every existing function reachable. Later phases replace them:
//   Today  → D2 · 1a–1i (the day dial: WakeLock/D2/Today/)
//   Plan   → D2 · 2a–2h (editing on the dial: WakeLock/D2/Plan/)
//   Progress → D2 · 5a–5c (WakeLock/D2/Progress/)
// See docs/D2_IMPLEMENTATION.md.
import SwiftUI

// MARK: - Shared header

struct D2Header: View {
    let eyebrow: String
    var title: String?
    var trailingText: String?
    let openSettings: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: LI.Space.s8) {
            VStack(alignment: .leading, spacing: LI.Space.s4) {
                Text(eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                if let title {
                    Text(title).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                }
            }
            Spacer(minLength: LI.Space.s8)
            if let trailingText {
                Text(trailingText).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            }
            LIIconButton(icon: .gear, accessibilityLabel: "Settings", action: openSettings)
        }
    }
}

// MARK: - Today

struct TodayPlaceholderView: View {
    let now: Date
    let nav: NavState
    @Binding var sheet: D2Sheet?
    @Binding var path: [D2Route]
    let openClassicHome: () -> Void
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @State private var working = false

    var body: some View {
        let inputs = D2EngineAdapter.todayInputs(engine, now: now)
        let state = TodayResolver.resolve(inputs)
        let rows = DialListModel.rows(items: inputs.items, now: now, calendar: inputs.calendar, style: inputs.clockStyle)
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                D2Header(eyebrow: now.formatted(.dateTime.weekday(.wide).day().month(.wide)),
                         openSettings: { path.append(.settings) })
                hero(state)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, LI.Space.s16)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.xl, style: .continuous)
                        .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                LIGuidanceLine(text: state.guidance,
                               actionTitle: actionTitle(state.action),
                               actionIcon: actionIcon(state.action),
                               action: state.action.map { a in { perform(a) } })
                if !rows.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(rows) { row in
                            LIShortItemRow(time: row.time, title: row.title, trailing: row.trailing,
                                           isNext: row.id == state.next?.id)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(row.accessibilityLabel)
                        }
                    }
                }
                LIDailyPhilosophySlot(date: now)
                LIReadinessRow(model: state.readiness) { sheet = .readiness }
                if state.showsEmergency || nav.showsEmergency {
                    LITextButton("Emergency", icon: .emergency, tone: .critical) { sheet = .emergencyHub }
                        .frame(maxWidth: .infinity)
                }
                LIButton("Classic Home", icon: .alarm, variant: .ghost, action: openClassicHome)
                    .accessibilityHint("Opens the previous Home screen with alarms, tonight's dial and I'M UP.")
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .toolbar(.hidden, for: .navigationBar)
        .liScreen()
    }

    @ViewBuilder
    private func hero(_ state: TodayState) -> some View {
        VStack(spacing: LI.Space.s8) {
            Text(state.hero.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                .multilineTextAlignment(.center)
            HStack(alignment: .firstTextBaseline, spacing: LI.Space.s4) {
                Text(state.hero.primary)
                    .liFont(.numeralsL)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if state.hero.isTimer && state.hero.primary.split(separator: ":").count == 2 {
                    Text("min").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
            }
            if let detail = state.hero.detail {
                Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary).multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, LI.Space.s16)
        .accessibilityElement(children: .combine)
    }

    private func actionTitle(_ a: GuidanceAction?) -> String? {
        switch a {
        case .armNow?: return "Arm now"
        case .resumeArming?: return "Resume arming"
        case .openAlarmSettings?: return "Open iOS Settings"
        case .runTestAlarm?: return "Run test alarm"
        case .reviewTomorrow?: return "Review tomorrow"
        case nil: return nil
        }
    }

    private func actionIcon(_ a: GuidanceAction?) -> LIIcon? {
        switch a {
        case .armNow?, .resumeArming?: return .alarm
        case .openAlarmSettings?: return .gear
        case .runTestAlarm?: return .watch
        case .reviewTomorrow?: return .moon
        case nil: return nil
        }
    }

    private func perform(_ a: GuidanceAction) {
        switch a {
        case .armNow:
            // The engine's own reconcile arms what's missing (same as opening the app).
            Task { await engine.reconcile(reason: "D2 Today: Arm now") }
        case .resumeArming:
            Task { await engine.resumeArming() }
        case .openAlarmSettings:
            WL.openSystemSettings()
        case .runTestAlarm:
            // Settings › Test alarm (the existing quick test and its Watch checklist).
            path.append(.settings)
        case .reviewTomorrow:
            sheet = .readiness
        }
    }
}

// MARK: - Plan

struct PlanPlaceholderView: View {
    @Binding var sheet: D2Sheet?
    @Binding var path: [D2Route]
    @EnvironmentObject private var engine: AlarmEngine
    @State private var day: PlanDay = .today

    enum PlanDay: Hashable { case today, tomorrow, week }
    private static let days: [(value: PlanDay, title: String)] = [(.today, "Today"), (.tomorrow, "Tomorrow"), (.week, "Week")]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                D2Header(eyebrow: "Commitments", title: "Plan", openSettings: { path.append(.settings) })
                LISegmented(Self.days, selection: $day)
                VStack(alignment: .leading, spacing: LI.Space.s8) {
                    Text("Alarms").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    if engine.schedules.isEmpty {
                        Text("No alarms yet.").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    }
                    ForEach(engine.schedules.sorted { $0.time < $1.time }) { s in
                        Button { sheet = .editSchedule(s) } label: {
                            LIShortItemRow(time: D2Format.time(minuteOfDay: s.time.minutes, style: D2EngineAdapter.clockStyle),
                                           title: s.label.isEmpty ? (s.isDesk ? "Desk Lock" : "Wake") : s.label,
                                           detail: s.repeatDescription,
                                           trailing: s.isEnabled ? nil : "Off")
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Edit")
                    }
                }
                LIButton("Add alarm", icon: .plus, variant: .secondary) { sheet = .newSchedule }
                VStack(spacing: LI.Space.s12) {
                    LIButton("Sleep target and bedtime", icon: .moon, variant: .ghost) { sheet = .sleepTarget }
                    LIButton("Wind-down reminders", icon: .calendar, variant: .ghost) { sheet = .reminders }
                }
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
        }
        .toolbar(.hidden, for: .navigationBar)
        .liScreen()
    }
}

// MARK: - Progress

struct ProgressPlaceholderView: View {
    let now: Date
    @Binding var path: [D2Route]
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                D2Header(eyebrow: "Evidence", title: "Progress", openSettings: { path.append(.settings) })
                Button { path.append(.adherence) } label: { StreakCard(now: now) }
                    .buttonStyle(.plain)
                    .accessibilityHint("Opens the sleep and wake record.")
                if !engine.pairings.isEmpty || engine.schedules.contains(where: \.isDesk) {
                    LIButton("Desk Lock attendance", icon: .desk, variant: .secondary) { path.append(.attendance) }
                }
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
        }
        .toolbar(.hidden, for: .navigationBar)
        .liScreen()
    }
}

// MARK: - Emergency hub (phase 1)

/// One "Emergency" entry (ARCHITECTURE A3.1) routed to the EXISTING exits. Phase "Alarm" replaces
/// this with the scoped consequence sheet + LIHoldToConfirm(.emergency) once the wake-only scope
/// (UIFlags.wakeOnlyEmergency) passes its device tests.
struct D2EmergencyHubSheet: View {
    let stopAlarms: () -> Void
    let openSettings: () -> Void
    let close: () -> Void

    var body: some View {
        LISheet("Emergency", subtitle: "Phone and emergency calls always work. You don't need this to call for help.",
                onClose: close) {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                Text("Emergency disarm stops every WakeLock alarm and pauses arming until you tap Resume. It is recorded as an emergency.")
                    .liFont(.callout)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LIButton("Emergency disarm", icon: .emergency, variant: .destructive, action: stopAlarms)
                Text("Bedtime blocking has its own emergency unlock in Settings › Distraction blocking.")
                    .liFont(.callout)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LIButton("Open Settings", icon: .gear, variant: .secondary, action: openSettings)
            }
        }
    }
}
