// Integrated Home, sleep parts (Figma "12 · Integrated Home (sleep dial)", page 83:6, approved by
// the owner 3 Dec 2026): tonight's dial (IH 01 Evening 84:6, Wind-down 84:306, edge cases
// 87:441 / 87:512 / 87:574 / 87:644 / 87:718), the alarm chips with badges and bedtime line
// (FEATURE_AUDIT L5, L6), the streak card, and the ringing "Last night" card (85:183).
//
// Owner changes applied on top of the Figma frames: no "I'm in bed" button anywhere (the phone is
// meant to stay outside the bedroom); wind-down is a notification plus a bedtime countdown Live
// Activity on the Lock Screen and in the Dynamic Island; bedtime is verified only from Apple
// Health ("Not verified" otherwise, never a broken streak).
//
// Times follow the device's 12/24-hour setting (`formatted(date:time:)`).
import SwiftUI

// MARK: - Text helpers

enum SleepText {
    /// "Mon–Fri nights" for a wake-up on Tue–Sat (each night is the evening before a wake day).
    static func nights(_ s: WakeSchedule) -> String {
        if s.isOneOff { return "The night before" }
        if s.days.count == 7 { return "Every night" }
        let nights = Set(s.days.compactMap { Weekday(rawValue: ($0.rawValue + 5) % 7 + 1) })
        return "\(rangeText(nights)) nights"
    }

    /// "Mon–Fri", "Sat, Sun", "Every day".
    static func rangeText(_ days: Set<Weekday>) -> String {
        if days.count == 7 { return "Every day" }
        let order = Weekday.mondayFirst.filter { days.contains($0) }
        let idx = order.map(\.mondayFirstIndex)
        if order.count >= 3, let f = idx.first, let l = idx.last, l - f == order.count - 1 {
            return "\(order.first!.shortName)–\(order.last!.shortName)"
        }
        return order.map(\.shortName).joined(separator: ", ")
    }

    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

    /// "in 1 h 05 min", "in 25 min".
    static func until(_ d: Date, now: Date) -> String {
        let m = max(Int(d.timeIntervalSince(now) / 60), 0)
        if m >= 60 { return "in \(m / 60) h \(String(format: "%02d", m % 60)) min" }
        return "in \(m) min"
    }
}

/// Big thin time with a small meridiem ("8:45 pm"), as in the Figma bedtime / wake columns.
struct SplitTime: View {
    let date: Date
    var size: CGFloat = 44
    var color: Color = .textPrimary
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    init(date: Date, size: CGFloat = 44, color: Color = .textPrimary) {
        self.date = date
        self.size = size
        self.color = color
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            Text(ClockFormat.digits(date))
                .font(.system(size: size * scale, weight: .thin))
                .monospacedDigit()
                .tracking(-0.9)
            if let m = ClockFormat.meridiem(date) {
                Text(m).font(.system(size: 18 * scale, weight: .thin))
            }
        }
        .foregroundStyle(color)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ClockFormat.short(date))
    }
}

// MARK: - Tonight (dial hero)

struct TonightSection: View {
    @EnvironmentObject private var engine: AlarmEngine
    let now: Date
    var openTarget: () -> Void
    var openReminders: () -> Void
    var addAlarm: () -> Void

    @State private var dragBed: ClockTime?

    var body: some View {
        let target = engine.sleepTarget.minutes
        if let plan = engine.tonight(now: now) {
            planned(plan, target: target)
        } else {
            noAlarmTomorrow(target: target)
        }
    }

    // MARK: Planned night

    @ViewBuilder
    private func planned(_ plan: NightPlan, target: Int) -> some View {
        let wd = engine.windDown
        let offset = wd.windDownOffset
        let phase = plan.phase(now: now, windDownOffsetMinutes: offset)
        let windDown = plan.windDownStart(offsetMinutes: offset)
        let schedule = engine.schedules.first { $0.id == plan.scheduleID }
        let wakeClock = schedule?.time ?? ClockTime(minutes: 0)
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: phase == .windingDown ? "Wind-down · bed at \(SleepText.time(plan.bedtime))"
                                                 : "Tonight · \(plan.bedtime.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))",
                    color: .textSecondary)
            SleepWheel(bedtime: Binding(get: { dragBed ?? plan.bedtimeClock }, set: { dragBed = $0 }),
                       wake: .constant(wakeClock),
                       editable: phase == .bedtimePassed ? [] : [.bed],
                       windDown: wd.enabled && wd.offsets.contains { $0 > 0 } ? clock(windDown) : nil,
                       now: clock(now),
                       markers: laterAlarms(after: plan),
                       bedtimePassed: phase == .bedtimePassed,
                       onDragEnded: { _ in commitDrag(plan: plan, schedule: schedule, target: target) }) {
                dialCenter(plan: plan, phase: phase, target: target)
            }
            .frame(maxWidth: 300)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .contentShape(Circle())
            .onTapGesture { openTarget() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Sleep dial. Bedtime \(SleepText.time(plan.bedtime)), wake \(SleepText.time(plan.wake)), \(SleepPlan.compact(minutes: plan.plannedSleepMinutes)) of sleep.")
            .accessibilityHint("Opens your sleep target.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAdjustableAction { dir in
                // VoiceOver: moves the bedtime by 5 min, like dragging the moon.
                guard phase != .bedtimePassed else { return }
                let current = dragBed ?? plan.bedtimeClock
                dragBed = ClockTime(minutes: current.minutes + (dir == .increment ? 5 : -5))
                commitDrag(plan: plan, schedule: schedule, target: target)
            }

            switch phase {
            case .beforeWindDown:
                columns(plan: plan, schedule: schedule, target: target).padding(.top, 20)
                reminderRow(windDown: windDown, enabled: wd.enabled && wd.offsets.contains { $0 > 0 })
                differentWakeNote(plan: plan)
                earliestAlarmNote(plan: plan, schedule: schedule)
            case .windingDown:
                windingDown(plan: plan).padding(.top, 20)
            case .bedtimePassed:
                bedtimePassed(plan: plan).padding(.top, 20)
            }
        }
    }

    @ViewBuilder
    private func dialCenter(plan: NightPlan, phase: NightPlan.Phase, target: Int) -> some View {
        VStack(spacing: 4) {
            switch phase {
            case .beforeWindDown:
                Eyebrow(text: "Target", color: .textSecondary)
                Text(SleepPlan.compact(minutes: target))
                    .font(.system(size: 44, weight: .thin)).monospacedDigit()
                    .foregroundStyle(Color.textPrimary)
                Text("Tap to adjust").font(.caption.weight(.medium)).foregroundStyle(Color.textTertiary)
            case .windingDown:
                Eyebrow(text: "Bed in", color: .ember)
                Text(SleepPlan.compact(minutes: max(Int(plan.bedtime.timeIntervalSince(now) / 60), 0)))
                    .font(.system(size: 40, weight: .thin)).monospacedDigit()
                    .foregroundStyle(Color.textPrimary)
                Text("\(SleepPlan.compact(minutes: plan.plannedSleepMinutes)) before \(SleepText.time(plan.wake))")
                    .font(.caption.weight(.medium)).foregroundStyle(Color.textTertiary)
            case .bedtimePassed:
                Eyebrow(text: "If you sleep now", color: .textSecondary)
                Text(SleepPlan.compact(minutes: max(Int(plan.wake.timeIntervalSince(now) / 60), 0)))
                    .font(.system(size: 40, weight: .thin)).monospacedDigit()
                    .foregroundStyle(Color.textPrimary)
                Text("until \(SleepText.time(plan.wake))").font(.caption.weight(.medium)).foregroundStyle(Color.textTertiary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .multilineTextAlignment(.center)
    }

    private func columns(plan: NightPlan, schedule: WakeSchedule?, target: Int) -> some View {
        let manual = plan.hasSleepSchedule && plan.mode == .manual
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: manual ? "Your bedtime" : "Recommended bedtime", color: .textSecondary)
                SplitTime(date: plan.bedtime)
                Text(manual ? "Your own · \(SleepPlan.compact(minutes: plan.plannedSleepMinutes)) of sleep"
                            : "from your \(SleepText.time(plan.wake)) alarm − \(SleepPlan.compact(minutes: target))")
                    .font(.footnote.weight(.medium)).foregroundStyle(Color.textTertiary)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 12)
            VStack(alignment: .trailing, spacing: 4) {
                Eyebrow(text: "Wake-up alarm", color: .textSecondary)
                SplitTime(date: plan.wake)
                Text("\(plan.wake.formatted(.dateTime.weekday(.abbreviated)))\(schedule.map { " · " + ($0.isOneOff ? WakeText.repeatText($0) : SleepText.rangeText($0.days)) } ?? "")")
                    .font(.footnote.weight(.medium)).foregroundStyle(Color.textTertiary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func reminderRow(windDown: Date, enabled: Bool) -> some View {
        Button(action: openReminders) {
            HStack(spacing: 10) {
                Image(systemName: "bell").foregroundStyle(Color.ember).frame(width: 18)
                Text("Wind-down").font(.body).foregroundStyle(Color.textPrimary)
                Spacer(minLength: 8)
                Text(enabled ? "\(SleepText.time(windDown)) · \(SleepText.until(windDown, now: now))" : "Off")
                    .font(.subheadline).monospacedDigit().foregroundStyle(Color.textSecondary)
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.textTertiary)
            }
            .frame(minHeight: 48)
            .overlay(alignment: .top) { Rectangle().fill(Color.lineHairline).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(Color.lineHairline).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.top, 14)
        .accessibilityHint("Wind-down and bedtime reminders.")
    }

    @ViewBuilder
    private func windingDown(plan: NightPlan) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Wind-down has started.").font(.title2).foregroundStyle(Color.textPrimary)
            Text("Phone stays outside the bedroom. Charge it by the door, then lights low.")
                .font(.subheadline).foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Image(systemName: "moon.fill").foregroundStyle(Color.ember)
                Text("Bed \(SleepText.until(plan.bedtime, now: now)) · countdown on your Lock Screen")
                    .font(.subheadline.weight(.medium)).foregroundStyle(Color.textPrimary)
                    .lineLimit(2).minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 16)
            .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
            .background(Capsule().fill(Color.bgElevated))
            .accessibilityElement(children: .combine)
            healthLine(plan: plan)
        }
    }

    @ViewBuilder
    private func bedtimePassed(plan: NightPlan) -> some View {
        let left = max(Int(plan.wake.timeIntervalSince(now) / 60), 0)
        VStack(alignment: .leading, spacing: 10) {
            Text("\(plan.mode == .manual ? "Bedtime" : "Recommended") \(SleepText.time(plan.bedtime)), it's \(SleepText.time(now)).")
                .font(.title3).foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text("Sleep now and you still get \(SleepPlan.compact(minutes: left)) before your \(SleepText.time(plan.wake)) alarm. Phone outside the bedroom, then lights out.")
                .font(.subheadline).foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(HealthSleep.shared.isEnabled
                 ? "Your Watch logs when you fall asleep. A late night counts as late; your wake-up streak is separate."
                 : "Without Apple Health tonight stays “Not verified”, which never breaks a streak.")
                .font(.footnote).foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func healthLine(plan: NightPlan) -> some View {
        let by = SleepText.time(plan.bedtime.addingTimeInterval(BedtimeVerifier.grace))
        return Text(HealthSleep.shared.isEnabled
                    ? "No check-in. Asleep by \(by) counts as on time, from Apple Health sleep data."
                    : "No check-in. Asleep by \(by) counts as on time, from Apple Health sleep data. Not connected: Not verified.")
            .font(.footnote).foregroundStyle(Color.textTertiary)
            .fixedSize(horizontal: false, vertical: true)
    }

    /// 87:441: tonight's wake time differs from other nights.
    @ViewBuilder
    private func differentWakeNote(plan: NightPlan) -> some View {
        let times = Set(engine.schedules.filter { $0.isEnabled && $0.kind == .wake }.map(\.time))
        if times.count > 1 {
            Text("The dial always shows the coming night. \(plan.wake.formatted(.dateTime.weekday(.wide))) wakes at \(SleepText.time(plan.wake)), so tonight's bedtime is \(SleepText.time(plan.bedtime))\(engine.windDown.enabled ? " and wind-down \(SleepText.time(plan.windDownStart(offsetMinutes: engine.windDown.windDownOffset)))" : "").")
                .font(.footnote).foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
    }

    /// 87:644: a later alarm (e.g. a Work Lock start) is a ring on the dial and doesn't move bedtime.
    @ViewBuilder
    private func earliestAlarmNote(plan: NightPlan, schedule: WakeSchedule?) -> some View {
        let later = laterSchedules(after: plan)
        if !later.isEmpty, let s = schedule {
            VStack(spacing: 0) {
                noteRow("\(s.kind == .work ? "Work start" : "Wake-up") · \(SleepText.rangeText(s.days))",
                        "\(SleepText.time(plan.wake)) · sets bedtime")
                ForEach(later) { o in
                    noteRow("\(o.kind == .work ? "Work start" : "Wake-up") · \(SleepText.rangeText(o.days))",
                            "\(ClockFormat.short(o.timeDate)) · doesn't move it")
                }
                Text("Bedtime always counts back from the earliest wake-up alarm the next morning. Later alarms show as rings on the dial.")
                    .font(.footnote).foregroundStyle(Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
            .padding(.top, 8)
        }
    }

    private func noteRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.subheadline).foregroundStyle(Color.textPrimary)
            Spacer(minLength: 8)
            Text(value).font(.footnote).foregroundStyle(Color.textSecondary)
        }
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.lineHairline).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    // MARK: No alarm tomorrow (87:512)

    @ViewBuilder
    private func noAlarmTomorrow(target: Int) -> some View {
        let nextPlan = nextLaterPlan()
        VStack(alignment: .leading, spacing: 0) {
            Eyebrow(text: "Tonight · \(now.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)))", color: .textSecondary)
            SleepWheel(bedtime: .constant(ClockTime(minutes: 0)), wake: .constant(ClockTime(minutes: 0)),
                       editable: [], inactive: true) {
                VStack(spacing: 4) {
                    Eyebrow(text: "Target", color: .textSecondary)
                    Text(SleepPlan.compact(minutes: target)).font(.system(size: 44, weight: .thin)).foregroundStyle(Color.textPrimary)
                    Text("kept for your next alarm").font(.caption.weight(.medium)).foregroundStyle(Color.textTertiary)
                }
                .lineLimit(1).minimumScaleFactor(0.6)
            }
            .frame(maxWidth: 300)
            .frame(maxWidth: .infinity)
            .padding(.top, 10)
            .onTapGesture { openTarget() }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("No alarm tomorrow. Target \(SleepPlan.compact(minutes: target)).")
            VStack(alignment: .leading, spacing: 10) {
                Text("No alarm tomorrow. Set one?").font(.title3).foregroundStyle(Color.textPrimary)
                Text("Bedtime and reminders appear as soon as a wake-up alarm is on. Your \(SleepPlan.compact(minutes: target)) target stays as it is.")
                    .font(.subheadline).foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Set an alarm", action: addAlarm)
                    .buttonStyle(WLButtonStyle(kind: .primary))
                    .padding(.top, 6)
                if let p = nextPlan {
                    Text("Next alarm: \(p.wake.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))) \(SleepText.time(p.wake)) → bed \(p.bedtime.formatted(.dateTime.weekday(.abbreviated))) \(SleepText.time(p.bedtime))")
                        .font(.footnote).foregroundStyle(Color.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            .padding(.top, 20)
        }
    }

    /// The first night with a wake-up within the next week (for "Next alarm: …").
    private func nextLaterPlan() -> NightPlan? {
        for d in 1...7 {
            if let p = engine.tonight(now: now.addingTimeInterval(Double(d) * 86_400)) { return p }
        }
        return nil
    }

    // MARK: Helpers

    private func clock(_ d: Date) -> ClockTime {
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: d)
        return ClockTime(hour: c.hour ?? 0, minute: c.minute ?? 0)
    }

    /// Enabled alarms (any kind) on the same morning, after tonight's wake-up.
    private func laterSchedules(after plan: NightPlan) -> [WakeSchedule] {
        let cal = Calendar.autoupdatingCurrent
        let day = cal.startOfDay(for: plan.wake)
        let weekday = Weekday(rawValue: cal.component(.weekday, from: day))
        let stamp = DayStamp(day, calendar: cal)
        return engine.schedules.filter { s in
            guard s.isEnabled, s.id != plan.scheduleID else { return false }
            let matches = s.isOneOff ? s.oneOffDay == stamp : (weekday.map { s.days.contains($0) } ?? false)
            guard matches, let start = Planner.startDate(hour: s.hour, minute: s.minute, on: day, calendar: cal) else { return false }
            return start > plan.wake
        }
        .sorted { $0.time < $1.time }
    }

    private func laterAlarms(after plan: NightPlan) -> [ClockTime] { laterSchedules(after: plan).map(\.time) }

    /// Moon released: in recommended mode the drag sets the TARGET (Figma 86:386: "bedtime 9:00 pm
    /// with a 4:45 am alarm sets your target to 7 h 45 min", snapped to the 15-min target steps);
    /// with "Set my own bedtime" it sets that wake-up's manual bedtime (5-min steps). Outside
    /// 6–10 h it springs back.
    private func commitDrag(plan: NightPlan, schedule: WakeSchedule?, target: Int) {
        guard let bed = dragBed, let s = schedule else { dragBed = nil; return }
        defer { dragBed = nil }
        let d = SleepPlan.drag(bedtime: bed, wake: s.time)
        guard d.isValid else {
            engine.banner = d.validity == .tooShort ? "Bedtime must leave at least 6 h of sleep." : "Bedtime can be at most 10 h before your alarm."
            return
        }
        if plan.hasSleepSchedule && plan.mode == .manual {
            engine.setManualBedtime(bed, for: s.id)
        } else {
            engine.setSleepTarget(minutes: d.snappedTargetMinutes)
            if !plan.hasSleepSchedule { engine.useRecommendedBedtime(for: s.id) }
        }
    }
}

// MARK: - Alarm chips with commitment badges and bedtime (L5, L6)

struct ScheduleChip: View {
    let schedule: WakeSchedule
    let targetMinutes: Int

    var body: some View {
        let s = schedule
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 2) {
                    Text(ClockFormat.digits(s.timeDate)).font(.body.weight(.medium)).monospacedDigit()
                    if let m = ClockFormat.meridiem(s.timeDate) { Text(m).font(.caption.weight(.medium)) }
                }
                .foregroundStyle(s.isEnabled ? Color.textPrimary : Color.textTertiary)
                Text(s.label.isEmpty ? WakeText.repeatText(s) : s.label)
                    .font(.footnote)
                    .foregroundStyle(s.isEnabled ? Color.textSecondary : Color.textQuaternary)
            }
            let badges = Self.badges(s)
            if !badges.isEmpty || s.effectiveBedtime(targetMinutes: targetMinutes) != nil {
                HStack(spacing: 6) {
                    ForEach(badges, id: \.self) { b in
                        Text(b).font(.caption2.weight(.semibold))
                            .foregroundStyle(s.isDesk ? Color.ember : Color.textSecondary)
                    }
                    if let bed = s.effectiveBedtime(targetMinutes: targetMinutes) {
                        Text("Bed \(bed.display) · \(SleepPlan.compact(minutes: SleepPlan.durationMinutes(bedtime: bed, wake: s.time)))")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(s.isEnabled ? Color.ember.opacity(0.9) : Color.textQuaternary)
                    }
                }
                .lineLimit(1)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(s.isEnabled ? Color.bgRaised : Color.clear))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(s.isEnabled ? Color.lineHairline : Color.lineStrong, lineWidth: 1))
        .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    /// "Work Lock", "Mac", "Sound", "Sound after 5 min" (silent iPhone wake-ups have none).
    static func badges(_ s: WakeSchedule) -> [String] {
        var out: [String] = []
        if s.kind == .work { out.append("Work Lock") }
        if s.isDesk { out.append("Mac") }
        switch s.alarmMode {
        case .silent: break
        case .audible: out.append("Sound")
        case .escalate: out.append("Sound after \(s.escalateAfterMinutes) min")
        }
        return out
    }

    static func accessibilityText(_ s: WakeSchedule, targetMinutes: Int) -> String {
        var parts = ["\(ClockFormat.short(s.timeDate))", WakeText.repeatText(s)]
        if !s.label.isEmpty { parts.append(s.label) }
        parts += badges(s)
        if let bed = s.effectiveBedtime(targetMinutes: targetMinutes) { parts.append("bedtime \(bed.display)") }
        return parts.joined(separator: ", ")
    }
}

// MARK: - Streak card (bed + wake streaks, this week's dots) → Adherence detail

struct StreakCard: View {
    @EnvironmentObject private var engine: AlarmEngine
    let now: Date

    var body: some View {
        let cal = Calendar.autoupdatingCurrent
        let today = DayStamp(now, calendar: cal)
        let bed = Adherence.streaks(engine.attendance, category: .bedtime, today: today, calendar: cal).current
        let wake = Adherence.streaks(engine.attendance, category: .wake, today: today, calendar: cal).current
        let week = WeekDots.days(now: now, calendar: cal)
        let sums = Adherence.summaries(engine.attendance, days: week, today: today, calendar: cal)
        HStack(alignment: .top, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: "Bed streak", color: .textSecondary)
                Text(bed == 1 ? "1 night" : "\(bed) nights").font(.body.weight(.medium)).foregroundStyle(Color.textPrimary)
            }
            VStack(alignment: .leading, spacing: 4) {
                Eyebrow(text: "Wake streak", color: .textSecondary)
                Text(wake == 1 ? "1 morning" : "\(wake) mornings").font(.body.weight(.medium)).foregroundStyle(Color.textPrimary)
            }
            Spacer(minLength: 4)
            WeekDots(summaries: sums, today: today, compact: true)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bgRaised))
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Bed streak \(bed) nights. Wake streak \(wake) mornings.")
        .accessibilityHint("Opens your sleep record.")
        .accessibilityAddTraits(.isButton)
    }
}

/// Monday-first week of moon (bedtime) and sun (wake) dots.
struct WeekDots: View {
    let summaries: [DaySummary]
    let today: DayStamp
    var compact = false

    static func days(now: Date, calendar: Calendar) -> [DayStamp] {
        let weekdayIndex = (calendar.component(.weekday, from: now) + 5) % 7      // Monday = 0
        guard let monday = calendar.date(byAdding: .day, value: -weekdayIndex, to: calendar.startOfDay(for: now)) else { return [] }
        return (0..<7).compactMap { calendar.date(byAdding: .day, value: $0, to: monday) }.map { DayStamp($0, calendar: calendar) }
    }

    var body: some View {
        let size: CGFloat = compact ? 8 : 12
        Grid(horizontalSpacing: compact ? 5 : 14, verticalSpacing: compact ? 6 : 12) {
            GridRow {
                Image(systemName: "moon.fill").font(.system(size: size + 1)).foregroundStyle(Color.textTertiary)
                ForEach(summaries) { d in DayDot(status: d.status(.bedtime), isToday: d.day == today, size: size) }
            }
            GridRow {
                Image(systemName: "sun.max.fill").font(.system(size: size + 1)).foregroundStyle(Color.textTertiary)
                ForEach(summaries) { d in DayDot(status: d.status(.wake), isToday: d.day == today, size: size) }
            }
            GridRow {
                Color.clear.frame(width: 1, height: 1)
                ForEach(Array(Weekday.mondayFirst.enumerated()), id: \.offset) { _, w in
                    Text(w.initial).font(.system(size: compact ? 8 : 11, weight: .semibold)).foregroundStyle(Color.textTertiary)
                }
            }
        }
        .accessibilityHidden(compact)
    }
}

/// Kept = ember dot, missed = amber ring, overridden = grey dot, unverified = grey ring,
/// tonight / pending = ember ring, nothing scheduled or upcoming = faint dot.
struct DayDot: View {
    let status: DayStatus
    var isToday = false
    var size: CGFloat = 8

    var body: some View {
        Group {
            switch status {
            case .success: Circle().fill(Color.ember)
            case .missed: Circle().strokeBorder(Color.statusWarning, lineWidth: 1.5)
            case .overridden: Circle().fill(Color.textTertiary)
            case .unverified: Circle().strokeBorder(Color.textSecondary, lineWidth: 1.2)
            case .rest, .skipped: Circle().strokeBorder(Color.lineStrong, style: StrokeStyle(lineWidth: 1, dash: [2, 2]))
            case .pending: Circle().strokeBorder(isToday ? Color.ember : Color.lineStrong, lineWidth: 1.5)
            case .unscheduled, .future: Circle().fill(Color.lineStrong)
            }
        }
        .frame(width: size, height: size)
        .accessibilityLabel(status.label)
    }
}

// MARK: - Ringing: "Last night" card (85:183)

struct LastNightCard: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var health = HealthSleep.shared
    let now: Date

    var body: some View {
        let result = summary
        let line = result.0
        let fraction = result.1
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(Color.bgElevated, lineWidth: 5)
                Circle().trim(from: 0, to: fraction)
                    .stroke(Color.ember, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text("Last night").font(.body.weight(.medium)).foregroundStyle(Color.textPrimary)
                Text(line).font(.footnote).foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bgRaised))
        .accessibilityElement(children: .combine)
    }

    /// From Apple Health only (no check-in); never claims a bedtime it can't see.
    private var summary: (String, CGFloat) {
        if let r = engine.lastNightBedtime(now: now) {
            switch (r.outcome, r.method) {
            case (.atDesk, .health?), (.missed, .health?):
                let at = r.endedAt.map { SleepText.time($0) } ?? SleepText.time(r.scheduledStart)
                let slept = r.endedAt.map { max(now.timeIntervalSince($0), 0) } ?? 0
                return ("Asleep by \(at) · from Apple Health", CGFloat(min(slept / Double(engine.sleepTarget.minutes * 60), 1)))
            case (.atDesk, .checkIn?), (.missed, .checkIn?):
                return ("Checked in \(r.endedAt.map { SleepText.time($0) } ?? "") · earlier version", 0.5)
            case (.override, _):
                return ("Bedtime blocking overridden", 0)
            default:
                break
            }
        }
        if health.isEnabled {
            if let b = engine.lastNightPlannedBedtime(now: now),
               let start = BedtimeVerifier.sleepStart(around: b.bedtime, samples: health.cachedSamples) {
                let slept = max(now.timeIntervalSince(start), 0)
                return ("Asleep by \(SleepText.time(start)) · from Apple Health",
                        CGFloat(min(slept / Double(engine.sleepTarget.minutes * 60), 1)))
            }
            return ("Waiting for Apple Health sleep data · Not verified yet", 0)
        }
        return ("Not verified · connect Apple Health in Settings › Sleep", 0)
    }
}
