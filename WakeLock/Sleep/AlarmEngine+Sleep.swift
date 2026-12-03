// Sleep schedule, wind-down reminders, bedtime check-in and bedtime adherence.
//
// The sleep schedule is NOT a second alarm system: a wake-up schedule simply carries a planned
// bedtime. Its wake time goes through the same Planner / Reconciler / AlarmKit engine as every
// other commitment; the bedtime drives local wind-down notifications, bedtime adherence and the
// distraction-blocking window.
//
// WakeLock never turns Apple's Sleep Focus on or off (no public API) and never calls its own
// state "Sleep Focus". Bedtime is recorded as kept from a check-in in WakeLock (self-reported)
// or from Apple Health in-bed/asleep data — never from the phone being locked.
import Foundation
import UserNotifications
import ActivityKit

extension AlarmEngine {
    private static let windDownKey = "windDown.v1"
    private static let checkInsKey = "bedtimeCheckIns.v1"

    var windDown: WindDownSettings {
        get {
            UserDefaults.standard.data(forKey: Self.windDownKey).flatMap { try? JSONDecoder().decode(WindDownSettings.self, from: $0) }
                ?? WindDownSettings()
        }
    }

    func setWindDown(_ s: WindDownSettings) {
        UserDefaults.standard.set(try? JSONEncoder().encode(s), forKey: Self.windDownKey)
        objectWillChange.send()
        Task { await scheduleWindDown() }
    }

    var hasSleepSchedule: Bool { schedules.contains { $0.isEnabled && $0.kind == .wake && $0.bedtime != nil } }

    /// Next bedtime (for Home and the check-in button).
    func nextBedtime(now: Date = Date()) -> Bedtime? {
        SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-BedtimeVerifier.grace), to: now.addingTimeInterval(2 * 86_400),
                           calendar: calendar).first
    }

    /// The bedtime a check-in now would count for: from 1 h before it until 8 h after.
    func checkInTarget(now: Date = Date()) -> Bedtime? {
        SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-BedtimeVerifier.resolveAfter),
                           to: now.addingTimeInterval(BedtimeVerifier.earliestCheckIn), calendar: calendar)
            .last { $0.bedtime.addingTimeInterval(-BedtimeVerifier.earliestCheckIn) <= now }
    }

    // MARK: Wind-down notifications

    /// Replaces all pending wind-down notifications with the next 7 nights'. Called on every
    /// reconcile, so schedule, time-zone and daylight-saving changes are picked up.
    func scheduleWindDown() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("winddown-") }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let reminders = WindDown.reminders(for: schedules, settings: windDown, now: Date(), calendar: calendar)
        guard !reminders.isEmpty else { return }
        let status = await center.notificationSettings().authorizationStatus
        if status == .notDetermined { _ = try? await center.requestAuthorization(options: [.alert, .sound]) }
        for r in reminders {
            let content = UNMutableNotificationContent()
            content.title = r.title
            content.body = r.body
            content.sound = nil                      // wind-down is quiet; it is not an alarm
            content.interruptionLevel = .active
            content.categoryIdentifier = "winddown"
            let comps = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: r.date)
            let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
            try? await center.add(UNNotificationRequest(identifier: r.id, content: content, trigger: trigger))
        }
        log.log("Wind-down: \(reminders.count) reminders scheduled, first \(Self.dayTime(reminders[0].date, calendar: calendar))")
    }

    // MARK: Bedtime check-in and adherence

    private var checkIns: [String: Date] {
        get { (UserDefaults.standard.dictionary(forKey: Self.checkInsKey) as? [String: Date]) ?? [:] }
        set { UserDefaults.standard.set(newValue.filter { $0.value > Date().addingTimeInterval(-40 * 86_400) }, forKey: Self.checkInsKey) }
    }

    /// "I'm in bed": a self-reported check-in for the current bedtime.
    func checkInForBed() {
        let now = Date()
        guard let b = checkInTarget(now: now) else { banner = "No bedtime to check in for right now."; return }
        var c = checkIns
        if c[b.key] == nil { c[b.key] = now }
        checkIns = c
        log.log("Bedtime check-in for \(Self.dayTime(b.bedtime, calendar: calendar))")
        resolveBedtimes(now: now)
        BlockingManager.shared.enforce(reason: "check-in")
        banner = now <= b.bedtime.addingTimeInterval(BedtimeVerifier.grace) ? "Checked in. Good night." : "Checked in late. Recorded as a missed bedtime."
    }

    func hasCheckedIn(_ b: Bedtime) -> Bool { checkIns[b.key] != nil }

    /// Records outcomes for recent bedtimes: Health data first, then check-ins, else unverified
    /// once 8 h have passed.
    func resolveBedtimes(now: Date = Date()) {
        let beds = SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-3 * 86_400), to: now, calendar: calendar)
        let samples = HealthSleep.shared.cachedSamples
        let c = checkIns
        for b in beds {
            let h = HealthSleep.shared.isEnabled ? BedtimeVerifier.sleepStart(around: b.bedtime, samples: samples) : nil
            guard let (outcome, method, at) = BedtimeVerifier.outcome(bedtime: b.bedtime, checkIn: c[b.key], healthSleepStart: h, now: now)
            else { continue }
            recordBedtime(key: b.key, bedtime: b.bedtime, outcome: outcome, method: method, at: at)
        }
    }

    /// Called on foreground / reconcile.
    func refreshSleep() async {
        if HealthSleep.shared.isEnabled { await HealthSleep.shared.refresh() }
        resolveBedtimes()
        await scheduleWindDown()
        BlockingManager.shared.sync(schedules: schedules)
        await syncBedtimeActivity()
    }

    // MARK: Bedtime Live Activity

    static let bedtimeActivityKey = "bedtimeLiveActivity.v1"
    /// On unless turned off in Settings → Sleep.
    var bedtimeActivityEnabled: Bool {
        get { UserDefaults.standard.object(forKey: Self.bedtimeActivityKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: Self.bedtimeActivityKey); Task { await syncBedtimeActivity() } }
    }

    /// Shows the bedtime Live Activity from 90 min before bedtime until the wake-up, and ends any
    /// other. iOS only lets an app START one while it's open, so it appears the first time
    /// WakeLock is opened in that window (e.g. from a wind-down notification). Once started it
    /// counts down by itself and iOS removes it after the night.
    func syncBedtimeActivity(now: Date = Date()) async {
        let lead: TimeInterval = 90 * 60
        let tonight = bedtimeActivityEnabled
            ? SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-16 * 3600), to: now.addingTimeInterval(lead), calendar: calendar)
                .first { $0.bedtime.addingTimeInterval(-lead) <= now && now < $0.wake }
            : nil
        var hasCurrent = false
        for a in Activity<BedtimeActivityAttributes>.activities {
            if let t = tonight, a.attributes.key == t.key, a.activityState == .active || a.activityState == .stale {
                hasCurrent = true
                let state = BedtimeActivityAttributes.ContentState(bedtime: t.bedtime, wake: t.wake)
                if a.content.state != state {
                    await a.update(ActivityContent(state: state, staleDate: t.bedtime))
                }
            } else {
                await a.end(nil, dismissalPolicy: .immediate)
                log.log("Bedtime Live Activity ended")
            }
        }
        guard let t = tonight, !hasCurrent, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            let state = BedtimeActivityAttributes.ContentState(bedtime: t.bedtime, wake: t.wake)
            _ = try Activity.request(attributes: BedtimeActivityAttributes(key: t.key),
                                     content: ActivityContent(state: state, staleDate: t.bedtime, relevanceScore: 50),
                                     pushType: nil)
            log.log("Bedtime Live Activity started for \(Self.dayTime(t.bedtime, calendar: calendar))")
        } catch {
            log.log("Bedtime Live Activity could not start: \(error)")
        }
    }
}
