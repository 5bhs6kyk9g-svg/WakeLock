// Components used by onboarding, the alarm editor, settings and readiness.
// Shared primitives live in DesignSystem.swift (not changed here); flow-specific variants,
// with distinct names, live in this file.
import SwiftUI
import UIKit
import UserNotifications

// MARK: - Repeat mode

/// How an alarm repeats, as offered by the Segment chips (Figma 11:786).
enum RepeatChoice: String, CaseIterable, Identifiable {
    case once = "Once", daily = "Daily", weekdays = "Weekdays", weekends = "Weekends", custom = "Custom"
    var id: String { rawValue }

    /// The mode a saved set of days reads as.
    init(days: Set<Weekday>) {
        if days.isEmpty {
            self = .once
        } else if days == Weekday.everyDay {
            self = .daily
        } else if days == Weekday.weekdays {
            self = .weekdays
        } else if days == Weekday.weekend {
            self = .weekends
        } else {
            self = .custom
        }
    }

    /// Days a preset stands for. Custom keeps whatever is selected.
    func presetDays(current: Set<Weekday>) -> Set<Weekday> {
        switch self {
        case .once: return []
        case .daily: return Weekday.everyDay
        case .weekdays: return Weekday.weekdays
        case .weekends: return Weekday.weekend
        case .custom: return current
        }
    }
}

/// A Segment chip as a button with a 44 pt hit area (the chip itself stays 36 pt, as designed).
struct SegmentButton: View {
    let title: String
    let selected: Bool
    var accessibilityText: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            SegmentChip(title: title, selected: selected)
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: accessibilityText ?? title))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Seven round day chips, Monday first (Figma Alarm 01/02). Always visible; tapping one
/// switches the repeat mode to Custom.
struct DayChips: View {
    let selected: Set<Weekday>
    let toggle: (Weekday) -> Void

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Weekday.mondayFirst) { day in
                let on = selected.contains(day)
                Button { toggle(day) } label: {
                    Text(day.initial)
                        .font(.body.weight(.medium))
                        .foregroundStyle(on ? Color.bgBase : Color.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(Circle().fill(on ? Color.textPrimary : Color.clear))
                        .overlay(Circle().strokeBorder(on ? Color.clear : Color.lineStrong, lineWidth: 1))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(dayName(day))
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityHint(Text(verbatim: on ? "Double-tap to remove this day." : "Double-tap to add this day."))
            }
        }
    }

    private func dayName(_ day: Weekday) -> String {
        let symbols = Calendar.autoupdatingCurrent.weekdaySymbols
        let i = day.rawValue - 1
        return symbols.indices.contains(i) ? symbols[i] : day.shortName
    }
}

/// Repeat chips + day chips + the one-line description underneath, shared by the editor and
/// onboarding's first alarm. `days` is the source of truth; `mode` remembers the chip chosen.
struct RepeatPicker: View {
    @Binding var mode: RepeatChoice
    @Binding var days: Set<Weekday>
    /// Wake time, for "Once: rings today/tomorrow".
    let time: Date
    var showsDays = true
    @State private var taps = 0

    init(mode: Binding<RepeatChoice>, days: Binding<Set<Weekday>>, time: Date, showsDays: Bool = true) {
        _mode = mode
        _days = days
        self.time = time
        self.showsDays = showsDays
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: "Repeat")
            FlowLayout(spacing: 8) {
                ForEach(RepeatChoice.allCases) { m in
                    SegmentButton(title: m.rawValue, selected: mode == m) { select(m) }
                }
            }
            if showsDays {
                DayChips(selected: days) { day in
                    var d = days
                    if d.contains(day) { d.remove(day) } else { d.insert(day) }
                    days = d
                    mode = .custom
                    taps += 1
                }
                .padding(.top, 4)
            }
            Text(footer)
                .font(.footnote)
                .foregroundStyle(isInvalid ? Color.statusWarning : Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(footer)
        }
        .sensoryFeedback(.selection, trigger: taps)
    }

    var isInvalid: Bool { mode == .custom && days.isEmpty }

    private func select(_ m: RepeatChoice) {
        mode = m
        days = m.presetDays(current: days)
        taps += 1
    }

    private var footer: String {
        switch mode {
        case .once:
            let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: time)
            let day = WakeSchedule.nextOneOffDay(hour: c.hour ?? 0, minute: c.minute ?? 0,
                                                 now: Date(), calendar: .autoupdatingCurrent)
            let isToday = day == DayStamp(Date(), calendar: .autoupdatingCurrent)
            return "Once: rings \(isToday ? "today" : "tomorrow"), then switches off."
        case .daily:
            return "Daily: every day."
        case .weekdays:
            return "Weekdays: Monday to Friday."
        case .weekends:
            return "Weekends: Saturday and Sunday."
        case .custom:
            if days.isEmpty { return "Custom: choose at least one day." }
            return "Custom: \(days.sorted().map(\.shortName).joined(separator: ", "))."
        }
    }
}

/// The native wheel, framed like the Time wheel component (Figma 11:787): centred, full width.
struct WakeTimeWheel: View {
    @Binding var time: Date

    var body: some View {
        DatePicker("Wake time", selection: $time, displayedComponents: .hourAndMinute)
            .datePickerStyle(.wheel)
            .labelsHidden()
            .frame(maxWidth: .infinity)
            .accessibilityLabel("Wake time")
    }
}

// MARK: - Grouped rows on a sheet

/// A row on a sheet (bg/elevated), as in the editor's Label / Sequence / Enabled rows.
struct SheetRow<Trailing: View>: View {
    let title: String
    var titleColor: Color = .textPrimary
    @ViewBuilder let trailing: Trailing

    var body: some View {
        HStack(spacing: 12) {
            Text(title).font(.body).foregroundStyle(titleColor)
            Spacer(minLength: 8)
            trailing
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Color.bgElevated)
        .contentShape(Rectangle())
    }
}

/// Rows separated by hairlines with rounded corners, inset by the button margin.
struct SheetRowGroup<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 1) { content }
            .background(Color.lineHairline)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }
}

/// Trailing value + chevron for a sheet row.
struct RowValue: View {
    let text: String
    var showsChevron = true

    var body: some View {
        HStack(spacing: 8) {
            Text(text).font(.body).foregroundStyle(Color.textSecondary).monospacedDigit().lineLimit(1)
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.textTertiary)
                    .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Onboarding chrome

/// "How it works" step: number, icon, title and body (Figma Onboarding 02).
struct HowStepRow: View {
    let number: String
    let icon: String
    let title: String
    let message: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Text(number)
                .font(.footnote.monospacedDigit().weight(.medium))
                .foregroundStyle(Color.textTertiary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: icon)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.ember)
                        .accessibilityHidden(true)
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(message)
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 20)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.lineHairline).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(number). \(title). \(message)")
    }
}

/// Small text button in the onboarding top bar and in content ("Skip", "Open Settings").
struct QuietTextButton: View {
    let title: String
    var color: Color = .textSecondary
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.footnote.weight(.medium))
                .foregroundStyle(color)
                .frame(minWidth: 44, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Watch checklist storage

/// The Watch checklist ticks (manual: iOS gives apps no way to read the Watch's settings).
/// Stored on this iPhone only, as a comma-separated list under "watchChecklist".
enum WatchChecks {
    static let storageKey = "watchChecklist"
    static let required = ["paired", "wrist", "mirror", "silent"]

    static func parse(_ stored: String) -> Set<String> {
        Set(stored.split(separator: ",").map(String.init))
    }

    static func encode(_ s: Set<String>) -> String { s.sorted().joined(separator: ",") }

    static func allRequiredDone(_ stored: String) -> Bool {
        let s = parse(stored)
        return required.allSatisfy { s.contains($0) }
    }
}

// MARK: - Bedtime reminder

/// A one-off silent reminder to get the Watch ready (Figma Error 02 "Remind me at 22:00").
/// It uses its own identifier, so it never touches the engine's own reminder.
enum WatchReminder {
    static let id = "wakelock.watchReminder"
    static let hour = 22

    static var timeText: String {
        ClockFormat.short(WakeSchedule.referenceDate(hour: hour, minute: 0))
    }

    /// Schedules the next 22:00. Returns a line for the banner.
    @MainActor
    static func schedule(engine: AlarmEngine) async -> String {
        await engine.requestNotificationPermission()
        guard engine.notificationsAllowed else {
            return "Turn on notifications for WakeLock to get reminders."
        }
        let content = UNMutableNotificationContent()
        content.title = "Get your Watch ready"
        content.body = "Charge it, put it on and turn on Silent Mode before you sleep."
        var when = DateComponents()
        when.hour = hour
        when.minute = 0
        let trigger = UNCalendarNotificationTrigger(dateMatching: when, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)
        do {
            try await UNUserNotificationCenter.current().add(request)
            return "We'll remind you at \(timeText)."
        } catch {
            return "Couldn't set the reminder."
        }
    }
}

// MARK: - Honest limits (RELIABILITY_AUDIT_RC §4, U2/U3/U5)

enum ReliabilityCopy {
    /// U2: what keeps future mornings armed, and what doesn't.
    static func rearm(armAhead: Int) -> String {
        let ahead = armAhead == 1 ? "your next alarm" : "your next \(armAhead) alarms"
        let gap = armAhead == 1 ? "between one alarm and the next" : "for \(armAhead) alarms in a row"
        let first = "WakeLock arms \(ahead) at a time. Pressing I'M UP each morning arms the next ones. "
        let second = "If you don't open WakeLock \(gap), later alarms won't ring. "
        return first + second + "Force-quitting WakeLock or Low Power Mode stops background top-ups."
    }

    /// U3: the Watch and app settings WakeLock can't check.
    static let watch = "On your Watch: keep it charged, worn and near your iPhone, with iPhone alerts mirrored to it. "
        + "Don't hide WakeLock or lock it with Face ID: iOS silently turns off alarms for hidden or locked apps."

    /// U5: time-zone changes.
    static let timeZone = "Changed time zone? Open WakeLock once so it re-arms for the new local time. "
        + "Until then, armed mornings ring at the old time."
}
