// Read-only helpers the Signature UI derives from AlarmEngine's existing public state, plus the
// two permission prompts the onboarding needs. Nothing here changes how alarms are planned,
// scheduled, verified or ended: those stay in AlarmEngine / Shared/Core.
import SwiftUI
import AlarmKit
import UserNotifications

/// Where a running (or about to run) sequence is: "Pulse 49 of 360 · every 5 s".
struct PulseInfo {
    var index: Int
    var total: Int
    var interval: Int
    var nextIn: Int
    /// 0...1 through the sequence.
    var fraction: Double
}

extension AlarmEngine {
    /// True while a sequence is ringing, or running between pulses inside its window.
    /// (At 5 s spacing `isRinging` flickers between pulses; this doesn't.)
    func isMorningRunning(now: Date) -> Bool {
        if isRinging { return true }
        guard let active = activeOccurrence(now: now) else { return false }
        return now >= active.start
    }

    /// The hour before an alarm, when I'M UP is available but asks for confirmation.
    func isWakeWindowOpen(now: Date) -> Bool {
        guard !isMorningRunning(now: now), let active = activePhoneOccurrence(now: now) else { return false }
        return now < active.start
    }

    /// Position inside a sequence, computed from its start/end and the pulse spacing.
    func pulseInfo(for occ: ArmedOccurrence, now: Date) -> PulseInfo {
        let interval = max(occ.isTest ? 5 : settings.effectiveIntervalSeconds, 1)
        let span = max(occ.end.timeIntervalSince(occ.start), 0)
        let total = Int(span) / interval + 1
        let elapsed = now.timeIntervalSince(occ.start)
        let index = elapsed < 0 ? 0 : min(Int(elapsed) / interval + 1, total)
        let nextIn: Int
        if elapsed < 0 {
            nextIn = Int((-elapsed).rounded(.up))
        } else {
            nextIn = interval - (Int(elapsed) % interval)
        }
        let fraction = span > 0 ? min(max(elapsed / span, 0), 1) : 0
        return PulseInfo(index: index, total: total, interval: interval, nextIn: nextIn, fraction: fraction)
    }

    /// The schedule that produced an occurrence (first one, if several were merged).
    func schedule(for occ: Occurrence) -> WakeSchedule? {
        schedules.first { occ.scheduleIDs.contains($0.id) }
    }

    /// Same lookup for an armed (ledger) occurrence.
    func schedule(for occ: ArmedOccurrence) -> WakeSchedule? {
        schedules.first { occ.scheduleIDs.contains($0.id) }
    }

    /// Upcoming mornings iOS fully holds right now.
    func verifiedMornings(now: Date) -> [Occurrence] {
        horizon.filter { $0.end > now && health($0, now: now).isComplete }
    }

    var notificationsAllowed: Bool {
        notificationStatus == .authorized || notificationStatus == .provisional
    }

    /// Asks iOS for the Alarms permission (the system alert), then lets the engine re-check and
    /// arm. The engine's own authorization stream and reconcile pick up the answer.
    func requestAlarmsPermission() async {
        if authorization == .notDetermined {
            do {
                _ = try await AlarmManager.shared.requestAuthorization()
            } catch {
                DiagnosticLog.shared.log("requestAuthorization (onboarding) error: \(error)")
            }
        }
        await reconcile(reason: "permission requested")
    }

    /// Asks for the silent heads-up notifications, with the same options the engine uses.
    func requestNotificationPermission() async {
        let center = UNUserNotificationCenter.current()
        let current = await center.notificationSettings()
        if current.authorizationStatus == .notDetermined {
            _ = try? await center.requestAuthorization(options: [.alert])
        }
        await refreshNotificationStatus()
    }
}

// MARK: - Formatting shared by the screens

enum WakeText {
    static var calendar: Calendar { Calendar.autoupdatingCurrent }

    /// "TOMORROW · WED", "TODAY · WED", "FRI 12 DEC".
    static func dayEyebrow(_ d: Date) -> String {
        let weekday = d.formatted(.dateTime.weekday(.abbreviated))
        if calendar.isDateInToday(d) { return "Today · \(weekday)" }
        if calendar.isDateInTomorrow(d) { return "Tomorrow · \(weekday)" }
        return d.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }

    /// "Thu 6:30", "Today 6:30", "Tomorrow 6:30".
    static func dayTime(_ d: Date) -> String {
        let time = d.formatted(date: .omitted, time: .shortened)
        if calendar.isDateInToday(d) { return "Today \(time)" }
        if calendar.isDateInTomorrow(d) { return "Tomorrow \(time)" }
        return "\(d.formatted(.dateTime.weekday(.abbreviated))) \(time)"
    }

    /// "in 7 h 42 min", "in 38 min", "in 2 d 4 h".
    static func countdown(to d: Date, now: Date) -> String {
        let s = max(0, Int(d.timeIntervalSince(now)))
        let days = s / 86_400, h = (s % 86_400) / 3600, m = (s % 3600) / 60
        if days > 0 { return "in \(days) d \(h) h" }
        if h > 0 { return "in \(h) h \(m) min" }
        if m > 0 { return "in \(m) min" }
        return "in \(s) s"
    }

    /// "Wed, Thu, Fri"
    static func weekdays(_ dates: [Date]) -> String {
        dates.map { $0.formatted(.dateTime.weekday(.abbreviated)) }.joined(separator: ", ")
    }

    static func seconds(_ s: Int) -> String { s < 60 ? "\(s) s" : "\(s / 60) min" }

    static func mornings(_ n: Int) -> String { n == 1 ? "1 morning" : "\(n) mornings" }

    /// "Weekdays", "Once, tomorrow", …
    static func repeatText(_ s: WakeSchedule) -> String {
        guard s.isOneOff else { return s.repeatDescription }
        guard let d = s.oneOffDay,
              let date = calendar.date(from: DateComponents(year: d.year, month: d.month, day: d.day))
        else { return "Once" }
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInTomorrow(date) { return "Tomorrow" }
        return date.formatted(.dateTime.weekday(.abbreviated).day())
    }

    static func alarmsPermission(_ s: AlarmManager.AuthorizationState) -> String {
        switch s {
        case .authorized: return "Allowed"
        case .denied: return "Off"
        case .notDetermined: return "Not asked"
        @unknown default: return "Unknown"
        }
    }

    static func notifications(_ s: UNAuthorizationStatus) -> String {
        switch s {
        case .authorized, .provisional, .ephemeral: return "Allowed"
        case .denied: return "Off"
        case .notDetermined: return "Not asked"
        @unknown default: return "Unknown"
        }
    }
}
