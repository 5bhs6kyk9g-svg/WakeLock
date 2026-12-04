// OB-00 Welcome (51:1227), OB-01 Choose your start (51:1275), A1 / B3 Wake time (51:1318) and
// A2 / B12 Permissions (51:1393 / 53:1954).
import SwiftUI
import AlarmKit
import FamilyControls

extension D2OnboardingView {
    // MARK: OB-00 Welcome

    var welcomeStep: some View {
        VStack(alignment: .leading, spacing: 0) {
            D2OBWordmark()
                .padding(.top, LI.Space.s24)
            D2OBWelcomeDisplay(text: "Make discipline the default.")
                .padding(.top, LI.Space.s48)
            Text("Willpower runs out. Your environment doesn't. WakeLock arranges your phone, your desk and your bedroom so the right action is the easy one.")
                .liFont(.body)
                .foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, LI.Space.s16)
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                welcomeLine(.alarm, "The alarm gets you out of the bedroom.")
                welcomeLine(.desk, "Desk Lock gets you to your desk.")
                welcomeLine(.lock, OnboardingCopy.welcomeDistractionLine(distractions))
            }
            .padding(.top, LI.Space.s24)
            Rectangle().fill(LI.Colors.borderSubtle).frame(height: LI.Stroke.hairline)
                .padding(.top, LI.Space.s24)
                .accessibilityHidden(true)
            // The philosophy, once (PHILOSOPHY.md WJ-03, verbatim).
            if let james = PhilosophyLibrary.all.first(where: { $0.id == "WJ-03" }) {
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    Text(james.displayText)
                        .liFont(.editorialS)
                        .foregroundStyle(LI.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(james.attribution)
                        .liFont(.caption)
                        .foregroundStyle(LI.Colors.textTertiary)
                }
                .padding(.top, LI.Space.s20)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(james.accessibilityLabel)
            }
        }
    }

    private func welcomeLine(_ icon: LIIcon, _ text: String) -> some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: icon.systemName)
                .font(.callout)
                .foregroundStyle(LI.Colors.textSecondary)
                .frame(width: 20)
                .padding(.top, 1)
                .accessibilityHidden(true)
            Text(text)
                .liFont(.callout)
                .foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: OB-01 Choose your start

    var chooseStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(eyebrow: "How do you want to start", title: "Start with the alarm, or design the whole day.")
            VStack(spacing: LI.Space.s12) {
                D2OBOptionCard(icon: .alarm, title: "Just the silent alarm",
                               detail: "Set a wake time, test it, arm it. Add the rest whenever you like.") {
                    choose(.fast)
                }
                D2OBOptionCard(icon: .timeline, title: "Design my day",
                               detail: OnboardingCopy.designMyDayDetail(questionCount: OnboardingFlow.questionCount(features: liveFeatures))) {
                    choose(.full)
                }
            }
            Text("Either way, nothing is blocked until you have seen it and agreed to it.")
                .liFont(.callout)
                .foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("You can change your answers later in Plan.")
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
        }
    }

    // MARK: A1 / B3 Wake time

    var wakeTimeStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s16) {
            D2OBTitle(eyebrow: path == .fast ? "Silent alarm" : "Wake", title: "When do you want to be up?")
            WakeTimeWheel(time: wakeDateBinding)
                .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(LI.Colors.surface1))
            Text("Repeat")
                .liFont(.labelCaps)
                .foregroundStyle(LI.Colors.textSecondary)
                .padding(.top, LI.Space.s8)
            RepeatPicker(mode: $repeatMode, days: $answers.wakeDays, time: wakeDateBinding.wrappedValue)
            D2OBInfoLine(text: OnboardingCopy.alarmLine(wakeMinute: answers.wakeMinute,
                                                        durationMinutes: engine.settings.durationMinutes,
                                                        intervalSeconds: engine.settings.intervalSeconds,
                                                        style: clockStyle)
                         + " Silent: on this iPhone, and on your Watch if it's nearby.")
                .padding(.top, LI.Space.s8)
            let others = engine.schedules.filter { $0.id != wakeID && $0.id != deskID }.count
            if others > 0 {
                Text("You already have \(others == 1 ? "1 alarm" : "\(others) alarms"); this adds another.")
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textTertiary)
            }
        }
    }

    var wakeInvalid: Bool { repeatMode == .custom && answers.wakeDays.isEmpty }

    /// The wheel edits a Date; the answers keep minutes since midnight.
    var wakeDateBinding: Binding<Date> {
        Binding(get: { WakeSchedule.referenceDate(hour: answers.wakeMinute / 60, minute: answers.wakeMinute % 60) },
                set: { d in
                    let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: d)
                    answers.wakeMinute = (c.hour ?? 6) * 60 + (c.minute ?? 30)
                })
    }

    /// Continue on the wake time: keeps `.once` as no days, then saves if this path saves here.
    func continueFromWakeTime() {
        guard !wakeInvalid else { return }
        if repeatMode == .once { answers.wakeDays = [] }
        commitIfDue(at: .afterWakeTime)
        next()
    }

    // MARK: A2 / B12 Permissions

    var permissionsStep: some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            D2OBTitle(eyebrow: "Permissions",
                      title: path == .fast ? "Two permissions, so the alarm can do its job." : "Permissions, with their limits.")
                .padding(.bottom, LI.Space.s12)
            D2OBPermissionRow(icon: .alarm, title: "Alarms",
                              detail: "Required. Lets iOS run your wake alarm even when WakeLock is closed, and through Sleep Focus.",
                              state: alarmsStatus) {
                if engine.authorization == .denied { WL.openSystemSettings() } else { allowAlarms(thenContinue: false) }
            }
            D2OBPermissionRow(icon: .info, title: "Notifications",
                              detail: "Silent heads-ups: wind down, and a note if tomorrow's alarm isn't armed. No marketing.",
                              state: notificationsStatus) {
                if engine.notificationStatus == .denied { WL.openSystemSettings() } else { allowNotifications() }
            }
            if path == .full {
                if features.blockingAvailable {
                    D2OBPermissionRow(icon: .shield, title: "Screen Time",
                                      detail: "Lets bedtime pause the apps you choose. You can remove it in Settings › Screen Time; blocking stops if you do.",
                                      state: screenTimeStatus) {
                        if BlockingManager.shared.authorization == .denied { WL.openSystemSettings() } else { allowScreenTime() }
                    }
                }
                if HealthSleep.shared.isAvailable {
                    D2OBPermissionRow(icon: .moon, title: "Health (optional)",
                                      detail: "Reads sleep data to check bedtimes. Read-only. Without it, bedtimes stay unverified.",
                                      state: HealthSleep.shared.isEnabled ? .allowed : .optional) {
                        Task { await HealthSleep.shared.setEnabled(true) }
                    }
                }
            }
            if engine.authorization == .denied {
                D2OBInfoLine(icon: .warning,
                             text: "Alarms are off for WakeLock. Nothing can ring until you turn them on in Settings › Apps › WakeLock.",
                             tone: LI.Colors.warning)
                    .padding(.top, LI.Space.s8)
            }
            Text(path == .fast
                 ? "Screen Time and Health are only asked for if you design your day. You can change any of these in Settings."
                 : "You can change any of these in Settings.")
                .liFont(.callout)
                .foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, LI.Space.s8)
        }
        .task { await engine.refreshNotificationStatus() }
    }

    private var alarmsStatus: D2OBPermissionRow.Status {
        switch engine.authorization {
        case .authorized: return .allowed
        case .denied: return .denied
        default: return .ask
        }
    }

    private var notificationsStatus: D2OBPermissionRow.Status {
        switch engine.notificationStatus {
        case .notDetermined: return .ask
        case .denied: return .denied
        default: return engine.notificationsAllowed ? .allowed : .denied
        }
    }

    private var screenTimeStatus: D2OBPermissionRow.Status {
        switch BlockingManager.shared.authorization {
        case .approved: return .allowed
        case .denied: return .denied
        default: return .ask
        }
    }

    func allowAlarms(thenContinue: Bool) {
        guard engine.authorization == .notDetermined else { if thenContinue { next() }; return }
        busy = true
        Task {
            await engine.requestAlarmsPermission()
            busy = false
            // Denied: stay so the warning and Open Settings are seen (as v1.2).
            if thenContinue && (engine.authorization == .authorized || AlarmManager.shared.authorizationState == .authorized) { next() }
        }
    }

    func allowNotifications() {
        guard engine.notificationStatus == .notDetermined else { return }
        busy = true
        Task {
            await engine.requestNotificationPermission()
            busy = false
        }
    }

    func allowScreenTime() {
        busy = true
        Task {
            await BlockingManager.shared.requestAuthorization()
            busy = false
        }
    }
}

/// "Make discipline the default." at 44 pt Light, scaled with Dynamic Type.
struct D2OBWelcomeDisplay: View {
    let text: String
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 44
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Text(text)
            .font(.system(size: size, weight: .light))
            .tracking(0.4)
            .foregroundStyle(LI.Colors.textPrimary)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
            .minimumScaleFactor(0.6)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}
