// D2 sleep settings (Figma S01b 52:2482 "More", 3a "Wind down" row): the Reminders sheet,
// bedtime mode and each night's bedtime, the bedtime countdown Live Activity, Apple Health,
// bedtime blocking (Screen Time) with its emergency unlock, Sleep Focus help and "Last night".
// LI versions of the v1.2 RemindersSheet / SleepTargetSheet parts and SleepSettingsViews.swift
// (HealthSection, BlockingSection, SleepFocusHelp) with the same behaviour.
import SwiftUI
import FamilyControls

// MARK: - Reminders sheet (one wind-down choice + bedtime + countdown)

struct D2SleepRemindersSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var countdown = BedtimeActivityController.shared
    @Environment(\.dismiss) private var dismiss
    @State private var offset: Int?
    @State private var atBedtime = false
    @State private var countdownOn = true
    @State private var loaded = false

    var body: some View {
        LISheet("Reminders", subtitle: "Wind down and bedtime", onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                VStack(alignment: .leading, spacing: LI.Space.s8) {
                    Text("Wind down").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    VStack(spacing: 0) {
                        option(nil, title: "Off")
                        ForEach(WindDownSettings.bedtimeOffsetOptions, id: \.self) { o in
                            D2SleepDivider()
                            option(o, title: "\(o) min before bedtime")
                        }
                    }
                    .d2SleepCard()
                }
                VStack(spacing: 0) {
                    D2SleepRow {
                        Toggle("At bedtime", isOn: $atBedtime).toggleStyle(LIToggleStyle())
                    }
                    D2SleepDivider()
                    D2SleepRow {
                        Toggle("Bedtime countdown", isOn: $countdownOn).toggleStyle(LIToggleStyle())
                            .accessibilityHint("Countdown to bedtime on the Lock Screen and in the Dynamic Island.")
                    }
                }
                .d2SleepCard()
                info
                nights
                preview
            }
        } footer: {
            LIButton("Save", icon: .check, variant: .primary, action: save)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let c = SleepReminderChoice(engine.windDown)
            offset = c.windDownOffset
            atBedtime = c.atBedtime
            // Never saved yet: propose both on (v1.2 sheet behaviour). Nothing changes until Save.
            if !engine.windDown.enabled {
                offset = WindDownSettings.defaultBedtimeOffset
                atBedtime = true
            }
            countdownOn = countdown.userEnabled
        }
    }

    private var choice: SleepReminderChoice { SleepReminderChoice(windDownOffset: offset, atBedtime: atBedtime) }

    private func option(_ value: Int?, title: String) -> some View {
        Button { offset = value } label: {
            D2SleepRow {
                Text(title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                Spacer(minLength: LI.Space.s8)
                if offset == value {
                    Image(systemName: LIIcon.check.systemName).foregroundStyle(LI.Colors.textPrimary)
                        .accessibilityHidden(true)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(offset == value ? [.isSelected] : [])
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text("No check-in").liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
            Text("Your phone stays outside the bedroom, so there's no “I'm in bed” button. Wind down is a notification, and the countdown to bedtime sits on your Lock Screen and in the Dynamic Island. Whether you were on time comes from Apple Health sleep data. Without it a night is “Not verified”, which never breaks a streak.")
                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !countdown.systemAllowed && countdownOn {
                Text("Live Activities are off for WakeLock in iOS Settings, so the countdown can't show.")
                    .liFont(.callout).foregroundStyle(LI.Colors.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(LI.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .d2SleepCard()
    }

    @ViewBuilder
    private var nights: some View {
        let rows = engine.nightlyRows()
        let target = engine.sleepTarget.minutes
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: LI.Space.s8) {
                Text("Each night").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        if i > 0 { D2SleepDivider() }
                        let bed = row.bedtime ?? SleepPlan.recommendedBedtime(wake: row.schedule.time, targetMinutes: target)
                        D2SleepRow {
                            Text(SleepCopy.nights(wakeDays: row.schedule.days)).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                            Spacer(minLength: LI.Space.s8)
                            Text(offset.map { "\(D2SleepActions.time(ClockTime(minutes: bed.minutes - $0))) → \(D2SleepActions.time(bed))" }
                                 ?? "Bedtime \(D2SleepActions.time(bed))")
                                .liFont(.callout).monospacedDigit().foregroundStyle(LI.Colors.textSecondary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .d2SleepCard()
            }
        }
    }

    /// The first notification exactly as the engine will schedule it (WindDown.reminders).
    @ViewBuilder
    private var preview: some View {
        let settings = choice.applied(to: engine.windDown)
        let all = WindDown.reminders(for: previewSchedules, settings: settings, now: Date(), calendar: .autoupdatingCurrent,
                                     targetMinutes: engine.sleepTarget.minutes)
        if let r = all.first {
            VStack(alignment: .leading, spacing: LI.Space.s8) {
                Text("Notification preview").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    HStack {
                        Text("WAKELOCK").liFont(.labelCaps).foregroundStyle(LI.Colors.textTertiary)
                        Spacer()
                        Text(D2SleepActions.time(r.date)).liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                    }
                    Text(r.title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                    Text(r.body).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(LI.Space.s16)
                .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(LI.Colors.surface2))
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Saving gives wake-ups without a bedtime the recommended one; preview them that way.
    private var previewSchedules: [WakeSchedule] {
        let target = engine.sleepTarget.minutes
        return engine.schedules.map { s in
            guard choice.needsSleepSchedules, s.isEnabled, s.kind == .wake, s.effectiveBedtimeMode == nil else { return s }
            return s.withRecommendedBedtime(targetMinutes: target)
        }
    }

    private func save() {
        BedtimeActivityController.shared.setEnabled(countdownOn)
        D2SleepActions.setReminders(choice, engine: engine)     // setWindDown re-syncs the countdown
        dismiss()
    }
}

// MARK: - More (S01b)

struct D2SleepMoreSection: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var countdown = BedtimeActivityController.shared

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            bedtimeMode
            VStack(spacing: 0) {
                D2SleepRow {
                    Toggle("Bedtime countdown", isOn: Binding(get: { countdown.userEnabled },
                                                               set: { D2SleepActions.setCountdown($0, engine: engine) }))
                        .toggleStyle(LIToggleStyle())
                        .accessibilityHint("Countdown to bedtime on the Lock Screen and in the Dynamic Island.")
                }
            }
            .d2SleepCard()
            D2BedtimeBlockingSection()
            D2SleepHealthSection()
            NavigationLink {
                D2SleepFocusHelpView()
            } label: {
                D2SleepRow {
                    Text("Sleep Focus").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                    Spacer(minLength: LI.Space.s8)
                    Text("How to turn it on").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    D2Chevron()
                }
                .d2SleepCard()
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private var bedtimeMode: some View {
        let recommended = D2SleepActions.usesRecommended(engine)
        let rows = engine.nightlyRows()
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text("Bedtime").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            LISegmented([(value: true, title: "Recommended"), (value: false, title: "My own bedtime")],
                        selection: Binding(get: { recommended },
                                           set: { D2SleepActions.setUsesRecommended($0, engine: engine) }))
            Text(recommended
                 ? "Every night's bedtime follows wake − target and moves when either changes."
                 : "Your own bedtimes stay as they are. Drag the moon to change one.")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !rows.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                        if i > 0 { D2SleepDivider() }
                        D2SleepRow {
                            Text(SleepCopy.nights(wakeDays: row.schedule.days)).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                            Spacer(minLength: LI.Space.s8)
                            Text(row.bedtime.map { "\(D2SleepActions.time(row.schedule.time)) alarm · bedtime \(D2SleepActions.time($0))" }
                                 ?? "\(D2SleepActions.time(row.schedule.time)) alarm · no bedtime")
                                .liFont(.callout).monospacedDigit().foregroundStyle(LI.Colors.textSecondary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .d2SleepCard()
            }
        }
    }
}

// MARK: - Bedtime blocking (Screen Time)

/// Same behaviour as the v1.2 Settings "Distraction blocking" section. GLOSSARY: "Blocking",
/// never "Shields". The emergency unlock is `D2BedtimeUnlockView` (LIHoldToConfirm(.emergency)).
struct D2BedtimeBlockingSection: View {
    @ObservedObject private var blocking = BlockingManager.shared
    @State private var picking = false

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text("Bedtime blocking").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            VStack(spacing: 0) {
                if !blocking.isProvisioned {
                    D2SleepRow {
                        Image(systemName: LIIcon.warning.systemName).foregroundStyle(LI.Colors.textSecondary)
                            .accessibilityHidden(true)
                        Text("Needs the Screen Time capability build. See BLOCKING.md.")
                            .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                } else if !blocking.isAuthorized {
                    LIButton("Allow Screen Time access", icon: .shield, variant: .secondary) {
                        Task { await blocking.requestAuthorization() }
                    }
                    .padding(LI.Space.s12)
                } else {
                    D2SleepRow {
                        Toggle("Block at bedtime", isOn: Binding(get: { blocking.enabled }, set: { blocking.setEnabled($0) }))
                            .toggleStyle(LIToggleStyle())
                    }
                    D2SleepDivider()
                    Button { picking = true } label: {
                        D2SleepRow {
                            Text("Apps to lock").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                            Spacer(minLength: LI.Space.s8)
                            Text("\(blocking.selection.applicationTokens.count) apps, \(blocking.selection.categoryTokens.count) categories")
                                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                            D2Chevron()
                        }
                    }
                    .buttonStyle(.plain)
                    .familyActivityPicker(isPresented: $picking,
                                          selection: Binding(get: { blocking.selection }, set: { blocking.saveSelection($0) }))
                    if blocking.enabled {
                        D2SleepDivider()
                        D2SleepRow {
                            Text("Bedtime windows scheduled").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                            Spacer(minLength: LI.Space.s8)
                            Text("\(blocking.monitored)").liFont(.body).monospacedDigit().foregroundStyle(LI.Colors.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .d2SleepCard()
            if blocking.isShieldingNow {
                D2BedtimeUnlockView()
                    .padding(LI.Space.s16)
                    .d2SleepCard()
            }
            if let e = blocking.lastError {
                Text(e).liFont(.caption).foregroundStyle(LI.Colors.critical)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text("From bedtime until wake, the apps you pick are locked behind a Screen Time screen. Only what you pick is locked: Phone, emergency calls and anything you leave unselected stay open. Emergency unlock (hold 3 s) lifts blocking until wake and records the bedtime as overridden. You can always remove access in Settings › Screen Time.")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .onAppear { blocking.refreshAuthorization() }
    }
}

// MARK: - Apple Health

struct D2SleepHealthSection: View {
    @ObservedObject private var health = HealthSleep.shared

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text("Apple Health").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            D2SleepRow {
                Toggle("Verify bedtime with Health",
                       isOn: Binding(get: { health.isEnabled }, set: { on in Task { await health.setEnabled(on) } }))
                    .toggleStyle(LIToggleStyle())
                    .disabled(!health.isAvailable && !health.isEnabled)
            }
            .d2SleepCard()
            if let e = health.lastError {
                Text(e).liFont(.caption).foregroundStyle(LI.Colors.critical)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(health.isAvailable
                 ? "Reads in-bed and asleep times (from Apple Watch sleep tracking or Sleep Schedule) to check bedtime. No data means “Not verified”, never “missed”."
                 : "Needs the Health capability build (see BLOCKING.md). Until then bedtimes are “Not verified” (never “missed”). There's no check-in: your phone stays outside the bedroom.")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Sleep Focus help

struct D2SleepFocusHelpView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                LITextButton("‹ Sleep") { dismiss() }
                    .accessibilityLabel("Back to Sleep")
                Text("Sleep Focus").liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text("Apple doesn't let apps turn Focus modes on or off, so WakeLock can't switch on Sleep Focus by itself, and WakeLock's bedtime is not Sleep Focus.")
                    .liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("Turn on Sleep Focus at bedtime").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                VStack(alignment: .leading, spacing: LI.Space.s12) {
                    step(1, "Health › Browse › Sleep › Full Schedule: set the same times as WakeLock. iOS turns on Sleep Focus for you.")
                    step(2, "Shortcuts › Automation › New › Time of Day (your bedtime) › action “Set Focus: Sleep On” › Run Immediately. Add a second one at wake to turn it off.")
                }
                .padding(LI.Space.s16)
                .d2SleepCard()
                LIButton("Open Shortcuts", icon: .chevron, variant: .secondary) {
                    if let u = URL(string: "shortcuts://") { UIApplication.shared.open(u) }
                }
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.vertical, LI.Space.s16)
        }
        .toolbar(.hidden, for: .navigationBar)
        .liScreen()
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: "\(n).circle").foregroundStyle(LI.Colors.textSecondary).accessibilityHidden(true)
            Text(text).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Option \(n). \(text)")
    }
}

// MARK: - Last night (Apple Health only)

/// What is known about last night's bedtime. Only Apple Health observes sleep; without it the
/// night is "Not verified" (never "missed"). Same rules as the v1.2 ringing "Last night" card.
struct D2LastNightRow: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var health = HealthSleep.shared
    let now: Date
    var openRecord: (() -> Void)?

    var body: some View {
        let line = summary
        let content = D2SleepRow {
            VStack(alignment: .leading, spacing: LI.Space.s2) {
                Text("Last night").liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                Text(line).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, LI.Space.s8)
            Spacer(minLength: LI.Space.s8)
            if openRecord != nil { D2Chevron() }
        }
        .d2SleepCard()
        if let openRecord {
            Button(action: openRecord) { content }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityHint("Opens the sleep and wake record.")
        } else {
            content.accessibilityElement(children: .combine)
        }
    }

    private var summary: String {
        let sep = D2Format.separator
        if let r = engine.lastNightBedtime(now: now) {
            switch (r.outcome, r.method) {
            case (.atDesk, .health?), (.missed, .health?):
                let at = r.endedAt ?? r.scheduledStart
                return "Asleep by \(D2SleepActions.time(at))\(sep)from Apple Health"
            case (.atDesk, .checkIn?), (.missed, .checkIn?):
                return "Checked in \(r.endedAt.map { D2SleepActions.time($0) } ?? "")\(sep)earlier version"
            case (.override, _):
                return "Bedtime blocking overridden"
            default:
                break
            }
        }
        if health.isEnabled {
            if let b = engine.lastNightPlannedBedtime(now: now),
               let start = BedtimeVerifier.sleepStart(around: b.bedtime, samples: health.cachedSamples) {
                return "Asleep by \(D2SleepActions.time(start))\(sep)from Apple Health"
            }
            return "Waiting for Apple Health sleep data\(sep)Not verified yet"
        }
        return "Not verified\(sep)connect Apple Health under More"
    }
}
