// Today's sleep summary (NAVIGATION: "Today's sleep summary deep-links to the Sleep & Wake
// editor"; D1 S04 54:1555 "TONIGHT" rows). A compact card the Today screen can place under its
// hero: Wind down · Lights out · Wake, with the sleep opportunity, and one line for the phase.
// Tapping it opens the sleep editor. It never shows the lights-out owner line (that belongs to
// the Today hero and needs a confirmed wrist test, TodayResolver) and never says "slept".
//
// Also covers the v1.2 Home sleep-dial edge cases: no alarm tomorrow (87:512) with "Set an
// alarm" and the next alarm, and tonight's wake differing from other nights (87:441).
import SwiftUI

struct D2SleepTonightCard: View {
    @EnvironmentObject private var engine: AlarmEngine
    let now: Date
    /// Opens D2SleepScreen (push on the Plan or Today stack).
    let openEditor: () -> Void
    /// Opens the existing alarm editor for a new alarm.
    let addAlarm: () -> Void

    var body: some View {
        if let plan = engine.tonight(now: now) {
            Button(action: openEditor) { planned(plan) }
                .buttonStyle(.plain)
                .accessibilityHint("Opens Sleep.")
        } else {
            noAlarm
        }
    }

    private func planned(_ plan: NightPlan) -> some View {
        let wd = engine.windDown
        let windDownOn = wd.enabled && wd.offsets.contains { $0 > 0 }
        let windDown = plan.windDownStart(offsetMinutes: wd.windDownOffset)
        let phase = plan.phase(now: now, windDownOffsetMinutes: wd.windDownOffset)
        let t: (Date) -> String = { D2SleepActions.time($0) }
        return VStack(alignment: .leading, spacing: LI.Space.s12) {
            HStack {
                Text("Tonight").liFont(.labelCaps).foregroundStyle(LI.Colors.night)
                Spacer()
                D2Chevron()
            }
            VStack(spacing: 0) {
                if windDownOn {
                    LIShortItemRow(time: t(windDown), title: "Wind down",
                                   trailing: windDown > now ? D2Format.inRelative(seconds: windDown.timeIntervalSince(now)) : nil,
                                   isNext: phase == .beforeWindDown)
                }
                LIShortItemRow(time: t(plan.bedtime), title: "Lights out",
                               detail: "\(SleepCopy.opportunityEyebrow) \(D2Format.duration(minutes: plan.plannedSleepMinutes))",
                               trailing: plan.bedtime > now ? D2Format.inRelative(seconds: plan.bedtime.timeIntervalSince(now)) : nil,
                               isNext: phase == .windingDown || (!windDownOn && phase == .beforeWindDown))
                LIShortItemRow(time: t(plan.wake), title: "Wake",
                               trailing: plan.wake.formatted(.dateTime.weekday(.abbreviated)),
                               isNext: phase == .bedtimePassed)
            }
            Text(line(plan, phase: phase, windDown: windDownOn ? windDown : nil))
                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if differentWake(plan) {
                Text("\(plan.wake.formatted(.dateTime.weekday(.wide))) wakes at \(t(plan.wake)), so tonight's bedtime is \(t(plan.bedtime)).")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(LI.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .d2SleepCard()
        .accessibilityElement(children: .combine)
    }

    /// GUIDANCE §1.4: "Lights out at 10:30 PM. Sleep opportunity 7h 30m" (never "you went to bed").
    private func line(_ plan: NightPlan, phase: NightPlan.Phase, windDown: Date?) -> String {
        let t: (Date) -> String = { D2SleepActions.time($0) }
        switch phase {
        case .beforeWindDown:
            if let windDown { return "Wind down starts at \(t(windDown)). Tomorrow: wake \(t(plan.wake))." }
            return "Lights out at \(t(plan.bedtime)). Tomorrow: wake \(t(plan.wake))."
        case .windingDown:
            return "Lights out in \(D2Format.relative(seconds: plan.bedtime.timeIntervalSince(now))). Countdown on your Lock Screen."
        case .bedtimePassed:
            let left = max(Int(plan.wake.timeIntervalSince(now) / 60), 0)
            return "Lights out at \(t(plan.bedtime)). \(SleepCopy.opportunityEyebrow) \(D2Format.duration(minutes: left)) until \(t(plan.wake))."
        }
    }

    private func differentWake(_ plan: NightPlan) -> Bool {
        Set(engine.schedules.filter { $0.isEnabled && $0.kind == .wake }.map(\.time)).count > 1
    }

    private var noAlarm: some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            Text("Tonight").liFont(.labelCaps).foregroundStyle(LI.Colors.night)
            Text("No wake-up alarm tomorrow.").liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
            Text("Bedtime and reminders appear as soon as a wake-up alarm is on. Your \(D2Format.duration(minutes: engine.sleepTarget.minutes)) target stays as it is.")
                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            LIButton("Set an alarm", icon: .alarm, variant: .secondary, action: addAlarm)
            if let p = nextPlan() {
                Text("Next alarm: \(p.wake.formatted(.dateTime.weekday(.abbreviated))) \(D2SleepActions.time(p.wake))")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            }
            LIButton("Sleep settings", icon: .moon, variant: .ghost, action: openEditor)
        }
        .padding(LI.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .d2SleepCard()
    }

    private func nextPlan() -> NightPlan? {
        for d in 1...7 {
            if let p = engine.tonight(now: now.addingTimeInterval(Double(d) * 86_400)) { return p }
        }
        return nil
    }
}
