// Integrated Home sheets (Figma page 83:6): Sleep target (86:386) and Reminders (86:478).
// Rules live in Shared/Core/SleepTarget.swift and Adherence.swift (WindDown); this file is UI.
//
// Owner decisions (3 Dec 2026): target 6–10 h in 15-min steps; one wind-down offset
// (15/30/45/60, default 30) plus a bedtime reminder toggle; no "I'm in bed" check-in; the
// bedtime countdown Live Activity can be switched off here.
import SwiftUI

// MARK: - Sleep target (86:386)

struct SleepTargetSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var minutes: Int = SleepTarget.defaultMinutes
    /// true = "Use recommended" for every wake-up; false = "Set my own bedtime".
    @State private var recommended = true
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Sleep target",
                        leading: (title: "Cancel", action: { dismiss() }),
                        trailing: (title: "Save", action: save))
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    stepper
                    band
                    recommendedCard
                    modePicker
                    nights
                    Text("Bedtimes are clock times: on a daylight-saving night the night is an hour longer or shorter. Dragging the moon on Home also sets this.")
                        .font(.footnote).foregroundStyle(Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.horizontal, WL.margin)
                .padding(.vertical, 20)
            }
        }
        .wlSheet()
        .presentationDetents([.large])
        .onAppear {
            guard !loaded else { return }
            loaded = true
            minutes = engine.sleepTarget.minutes
            let modes = engine.nightlyRows().compactMap { $0.schedule.effectiveBedtimeMode }
            recommended = !modes.contains(.manual)
        }
    }

    private var stepper: some View {
        VStack(spacing: 12) {
            HStack(spacing: 20) {
                stepButton("minus", enabled: minutes > SleepTarget.minimumMinutes) { minutes -= SleepTarget.stepMinutes }
                Text(SleepPlan.compact(minutes: minutes))
                    .font(.system(size: 56, weight: .thin)).monospacedDigit()
                    .foregroundStyle(Color.textPrimary)
                    .frame(maxWidth: .infinity)
                    .contentTransition(.numericText())
                stepButton("plus", enabled: minutes < SleepTarget.maximumMinutes) { minutes += SleepTarget.stepMinutes }
            }
            Slider(value: Binding(get: { Double(minutes) },
                                  set: { minutes = SleepTarget.snapped(Int($0)) }),
                   in: Double(SleepTarget.minimumMinutes)...Double(SleepTarget.maximumMinutes),
                   step: Double(SleepTarget.stepMinutes))
                .tint(Color.ember)
                .accessibilityLabel("Target sleep")
                .accessibilityValue(SleepPlan.describe(minutes: minutes))
            HStack {
                Text("6 h"); Spacer(); Text("10 h")
            }
            .font(.caption).foregroundStyle(Color.textTertiary)
            .accessibilityHidden(true)
        }
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.medium))
                .foregroundStyle(enabled ? Color.textPrimary : Color.textQuaternary)
                .frame(width: 52, height: 52)
                .background(Circle().fill(Color.bgElevated))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(symbol == "minus" ? "15 minutes less" : "15 minutes more")
    }

    private var band: some View {
        Text(SleepTarget.isHealthy(minutes)
             ? "Inside the 7–9 h most adults need."
             : (minutes < SleepTarget.healthyMinutes.lowerBound ? "Below the 7–9 h most adults need. Allowed, your call."
                                                                 : "Above the usual 7–9 h. Allowed, your call."))
            .font(.subheadline)
            .foregroundStyle(SleepTarget.isHealthy(minutes) ? Color.textSecondary : Color.statusWarning)
    }

    @ViewBuilder
    private var recommendedCard: some View {
        if let first = engine.nightlyRows().first {
            let bed = SleepPlan.recommendedBedtime(wake: first.schedule.time, targetMinutes: minutes)
            VStack(alignment: .leading, spacing: 6) {
                Eyebrow(text: "Recommended bedtime", color: .ember)
                Text(bed.display).font(.system(size: 34, weight: .thin)).foregroundStyle(Color.textPrimary)
                Text("\(first.schedule.time.display) alarm − \(SleepPlan.compact(minutes: minutes)) of sleep")
                    .font(.footnote).foregroundStyle(Color.textTertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bgRaised))
            .accessibilityElement(children: .combine)
        }
    }

    private var modePicker: some View {
        HStack(spacing: 8) {
            SegmentButton(title: "Use recommended", selected: recommended) { recommended = true }
            SegmentButton(title: "Set my own bedtime", selected: !recommended) { recommended = false }
        }
    }

    @ViewBuilder
    private var nights: some View {
        let rows = engine.nightlyRows()
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "Each night", color: .textSecondary)
                SheetRowGroup {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        let bed = bedtime(for: row)
                        SheetRow(title: SleepText.nights(row.schedule)) {
                            Text("\(row.schedule.time.display) alarm → bed \(bed.display)")
                                .font(.subheadline).monospacedDigit().foregroundStyle(Color.textSecondary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                }
                if !recommended {
                    Text("Your own bedtimes stay as they are. Drag the moon on Home or open an alarm to change one.")
                        .font(.footnote).foregroundStyle(Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    /// What each wake-up's bedtime will be after Save.
    private func bedtime(for row: (schedule: WakeSchedule, bedtime: ClockTime?)) -> ClockTime {
        if !recommended, row.schedule.effectiveBedtimeMode == .manual, let b = row.schedule.bedtime { return b }
        return SleepPlan.recommendedBedtime(wake: row.schedule.time, targetMinutes: minutes)
    }

    private func save() {
        engine.setSleepTarget(minutes: minutes)
        for row in engine.nightlyRows() {
            let s = row.schedule
            if recommended {
                if s.effectiveBedtimeMode != .recommended { engine.useRecommendedBedtime(for: s.id) }
            } else if s.effectiveBedtimeMode == nil {
                // "Set my own bedtime" on a wake-up without one: start from the recommendation.
                engine.setManualBedtime(SleepPlan.recommendedBedtime(wake: s.time, targetMinutes: minutes), for: s.id)
            } else if s.effectiveBedtimeMode == .recommended, let bed = s.effectiveBedtime(targetMinutes: minutes) {
                engine.setManualBedtime(bed, for: s.id)
            }
        }
        dismiss()
    }
}

// MARK: - Reminders (86:478)

struct RemindersSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var countdown = BedtimeActivityController.shared
    @Environment(\.dismiss) private var dismiss
    @State private var windDownOn = true
    @State private var offset = WindDownSettings.defaultBedtimeOffset
    @State private var bedtimeOn = true
    @State private var countdownOn = true
    @State private var loaded = false

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Reminders",
                        leading: (title: "Cancel", action: { dismiss() }),
                        trailing: (title: "Save", action: save))
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    SheetRowGroup {
                        SheetRow(title: "Wind-down") {
                            Toggle("", isOn: $windDownOn).labelsHidden().tint(Color.ember)
                                .accessibilityLabel("Wind-down reminder")
                        }
                        if windDownOn {
                            HStack(spacing: 8) {
                                ForEach(WindDownSettings.bedtimeOffsetOptions, id: \.self) { o in
                                    SegmentButton(title: "\(o) min", selected: offset == o,
                                                  accessibilityText: "\(o) minutes before bedtime") { offset = o }
                                }
                            }
                            .padding(.horizontal, 16).padding(.vertical, 10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.bgRaised)
                        }
                        SheetRow(title: "At bedtime") {
                            Toggle("", isOn: $bedtimeOn).labelsHidden().tint(Color.ember)
                                .accessibilityLabel("Bedtime reminder")
                        }
                        SheetRow(title: "Bedtime countdown") {
                            Toggle("", isOn: $countdownOn).labelsHidden().tint(Color.ember)
                                .accessibilityLabel("Bedtime countdown on the Lock Screen")
                        }
                    }
                    info
                    nights
                    preview
                }
                .padding(.horizontal, WL.margin)
                .padding(.vertical, 20)
            }
        }
        .wlSheet()
        .onAppear {
            guard !loaded else { return }
            loaded = true
            let wd = engine.windDown
            windDownOn = wd.enabled && wd.offsets.contains { $0 > 0 }
            offset = WindDownSettings.bedtimeOffsetOptions.contains(wd.windDownOffset) ? wd.windDownOffset : WindDownSettings.defaultBedtimeOffset
            bedtimeOn = wd.enabled && wd.atBedtime
            // Off by default before the first save is the old behaviour; show on as the proposal.
            if !wd.enabled { windDownOn = true; bedtimeOn = true }
            countdownOn = countdown.userEnabled
        }
    }

    private var info: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("No check-in", systemImage: "moon.zzz")
                .font(.subheadline.weight(.semibold)).foregroundStyle(Color.textPrimary)
            Text("Your phone stays outside the bedroom, so there's no “I'm in bed” button. Wind-down is a notification, and the countdown to bedtime sits on your Lock Screen and in the Dynamic Island. Whether you were on time comes from Apple Health sleep data; without it a night is “Not verified”, which never breaks a streak.")
                .font(.footnote).foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if !countdown.systemAllowed && countdownOn {
                Text("Live Activities are off for WakeLock in iOS Settings, so the countdown can't show.")
                    .font(.footnote).foregroundStyle(Color.statusWarning)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bgRaised))
    }

    @ViewBuilder
    private var nights: some View {
        let rows = engine.nightlyRows()
        let target = engine.sleepTarget.minutes
        if !rows.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "Each night", color: .textSecondary)
                SheetRowGroup {
                    ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                        let bed = row.bedtime ?? SleepPlan.recommendedBedtime(wake: row.schedule.time, targetMinutes: target)
                        SheetRow(title: SleepText.nights(row.schedule)) {
                            Text(windDownOn ? "\(ClockTime(minutes: bed.minutes - offset).display) → bed \(bed.display)" : "bed \(bed.display)")
                                .font(.subheadline).monospacedDigit().foregroundStyle(Color.textSecondary)
                                .lineLimit(1).minimumScaleFactor(0.7)
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var preview: some View {
        if windDownOn || bedtimeOn, let row = engine.nightlyRows().first {
            let target = engine.sleepTarget.minutes
            let bed = row.bedtime ?? SleepPlan.recommendedBedtime(wake: row.schedule.time, targetMinutes: target)
            let sleep = SleepPlan.compact(minutes: SleepPlan.durationMinutes(bedtime: bed, wake: row.schedule.time))
            VStack(alignment: .leading, spacing: 8) {
                Eyebrow(text: "Notification preview", color: .textSecondary)
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("WAKELOCK").font(.caption2.weight(.semibold)).foregroundStyle(Color.textTertiary)
                        Spacer()
                        Text(windDownOn ? ClockTime(minutes: bed.minutes - offset).display : bed.display)
                            .font(.caption2).foregroundStyle(Color.textTertiary)
                    }
                    Text(windDownOn ? (offset >= 20 ? "Wind down" : "Bedtime in \(offset) min") : "Bedtime")
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Color.textPrimary)
                    Text(windDownOn ? "Bed at \(bed.display) gives you \(sleep) before your \(row.schedule.time.display) alarm."
                                    : "Phone outside the bedroom, then lights out. Wake at \(row.schedule.time.display).")
                        .font(.footnote).foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(14)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.bgElevated))
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func save() {
        var wd = engine.windDown
        wd.enabled = windDownOn || bedtimeOn
        wd.offsets = windDownOn ? [offset] : []
        wd.atBedtime = bedtimeOn
        // Reminders need a bedtime: wake-ups without a sleep schedule get the recommended one.
        if wd.enabled {
            for row in engine.nightlyRows() where row.schedule.effectiveBedtimeMode == nil {
                engine.useRecommendedBedtime(for: row.schedule.id)
            }
        }
        countdown.setEnabled(countdownOn)
        engine.setWindDown(wd)      // also re-syncs the countdown
        dismiss()
    }
}
