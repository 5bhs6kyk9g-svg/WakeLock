// Direction 2 ("dial-first") formatting rules, pure and Linux-testable.
// Copy rules are BINDING (docs/lock-in/GLOSSARY.md and GUIDANCE.md §1.2 on strategy/lock-in):
//  - Countdowns under 1 h read "25 min"; never a bare "25:00" next to a time of day.
//  - Prose durations read "1h 24m"; running session timers read "1:24:36" (or "24:59" with a
//    "min" label, only inside an active session).
//  - Times follow the device clock style (12 h or 24 h) with tabular numerals: "4:00 AM".
//  - Status fragments are joined with a middle dot: " · ".
import Foundation

public enum D2Format {
    /// The device's clock style. The app reads it from the locale (`ClockFormat.uses12Hour`);
    /// tests pass it explicitly.
    public enum ClockStyle: Equatable, Sendable {
        case twelveHour
        case twentyFourHour
    }

    /// The separator for status fragments ("Alarm 4:00 ✓ · Blocking on · Mac paired").
    public static let separator = " · "

    // MARK: Times

    /// "4:00 AM" / "6:45 PM" (12 h) or "04:00" / "18:45" (24 h). `meridiem: false` drops
    /// "AM"/"PM" ("Alarm 4:00 ✓" in the readiness row).
    public static func time(minuteOfDay: Int, style: ClockStyle, meridiem: Bool = true) -> String {
        let m = ((minuteOfDay % 1440) + 1440) % 1440
        let h = m / 60, mm = m % 60
        switch style {
        case .twentyFourHour:
            return String(format: "%02d:%02d", h, mm)
        case .twelveHour:
            let h12 = h % 12 == 0 ? 12 : h % 12
            let base = "\(h12):" + String(format: "%02d", mm)
            return meridiem ? base + (h < 12 ? " AM" : " PM") : base
        }
    }

    public static func time(_ date: Date, calendar: Calendar, style: ClockStyle, meridiem: Bool = true) -> String {
        time(minuteOfDay: minuteOfDay(date, calendar: calendar), style: style, meridiem: meridiem)
    }

    /// Minutes since local midnight (0..<1440) for a date in `calendar`'s time zone.
    public static func minuteOfDay(_ date: Date, calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    // MARK: Durations

    /// Countdown to a time of day, in words: "25 min" under an hour, "4h 15m" from an hour,
    /// "4h" on the hour. Rounded UP to the whole minute so it never reads "0 min" early.
    /// Zero or negative reads "now".
    public static func relative(seconds: TimeInterval) -> String {
        guard seconds > 0 else { return "now" }
        let minutes = Int((seconds / 60).rounded(.up))
        return duration(minutes: minutes)
    }

    /// "in 4h 15m" / "in 25 min" / "now".
    public static func inRelative(seconds: TimeInterval) -> String {
        let r = relative(seconds: seconds)
        return r == "now" ? r : "in " + r
    }

    /// A span in words: "25 min", "1h 24m", "8h 30m", "4h".
    public static func duration(minutes: Int) -> String {
        let m = max(minutes, 0)
        if m < 60 { return "\(m) min" }
        let h = m / 60, r = m % 60
        return r == 0 ? "\(h)h" : "\(h)h \(r)m"
    }

    /// A running session timer: "1:24:36" from an hour, "24:59" under one (show it with a
    /// "min" label). Only for an ACTIVE session, never next to a time of day.
    public static func timer(seconds: TimeInterval) -> String {
        let s = max(Int(seconds.rounded(.up)), 0)
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        if h > 0 { return "\(h):" + String(format: "%02d:%02d", m, sec) }
        return "\(m):" + String(format: "%02d", sec)
    }

    /// True when `timer(seconds:)` needs a "min" label beside it (under an hour).
    public static func timerNeedsMinLabel(seconds: TimeInterval) -> Bool { seconds < 3600 }
}
