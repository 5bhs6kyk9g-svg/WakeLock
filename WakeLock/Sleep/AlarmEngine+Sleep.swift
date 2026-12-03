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

extension AlarmEngine {
    private static let windDownKey = "windDown.v1"
    private static let checkInsKey = "bedtimeCheckIns.v1"
    private static let sleepTargetKey = "sleepTarget.v1"
    private static let bedtimeModesMigratedKey = "bedtimeModes.migrated.v1"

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

    // MARK: Target sleep and recommended bedtime (rules in Shared/Core/SleepTarget.swift)

    /// Target sleep duration (default 8 h, 6–10 h in 15-min steps).
    var sleepTarget: SleepTarget {
        UserDefaults.standard.data(forKey: Self.sleepTargetKey).flatMap { try? JSONDecoder().decode(SleepTarget.self, from: $0) }
            ?? SleepTarget()
    }

    /// Saves a new target, moves every recommended-mode bedtime to wake − target and reschedules
    /// the wind-down reminders. Manual bedtimes are not changed. No alarm is re-armed (bedtime
    /// is not part of any alarm's key or profile).
    func setSleepTarget(minutes: Int) {
        let target = SleepTarget(minutes: minutes)
        UserDefaults.standard.set(try? JSONEncoder().encode(target), forKey: Self.sleepTargetKey)
        objectWillChange.send()
        log.log("Sleep target → \(SleepPlan.describe(minutes: target.minutes))")
        applySleepFields(SleepPlan.syncingRecommended(schedules, targetMinutes: target.minutes))
        // Also when Alarms permission is off (reconcile then stops before refreshSleep).
        Task { await scheduleWindDown() }
    }

    /// Hook called by `upsert` before saving: decides recommended vs manual bedtime for the edit
    /// and recalculates a recommended bedtime for the (possibly new) wake time.
    func sleepAdjusted(_ edited: WakeSchedule) -> WakeSchedule {
        SleepPlan.normalizedEdit(edited, previous: schedules.first { $0.id == edited.id }, targetMinutes: sleepTarget.minutes)
    }

    /// Tonight's plan: bedtime from the earliest wake-up of the next morning (for Home, pending
    /// the Figma design).
    func tonight(now: Date = Date()) -> NightPlan? {
        SleepPlan.nextNight(for: schedules, now: now, calendar: calendar, targetMinutes: sleepTarget.minutes)
    }

    /// One-time upgrade to bedtime modes (see `SleepPlan.migratedBedtimeModes`). "Sleep feature
    /// enabled" = wind-down reminders on. Skipped while no schedules are loaded (e.g. before the
    /// first unlock after a restart) so it isn't marked done against an empty list.
    func migrateBedtimeModesIfNeeded() {
        let d = UserDefaults.standard
        guard !d.bool(forKey: Self.bedtimeModesMigratedKey), !schedules.isEmpty else { return }
        d.set(true, forKey: Self.bedtimeModesMigratedKey)
        let migrated = SleepPlan.migratedBedtimeModes(schedules, sleepFeatureEnabled: windDown.enabled,
                                                      targetMinutes: sleepTarget.minutes)
        let changed = applySleepFields(migrated)
        log.log("Bedtime modes migrated: \(changed) schedules updated (wind-down \(windDown.enabled ? "on" : "off"))")
    }

    /// Saves schedules whose bedtime fields changed, through the normal `upsert` path.
    @discardableResult
    private func applySleepFields(_ updated: [WakeSchedule]) -> Int {
        var n = 0
        for s in updated {
            guard let old = schedules.first(where: { $0.id == s.id }),
                  old.bedtime != s.bedtime || old.bedtimeMode != s.bedtimeMode else { continue }
            upsert(s, askForNotifications: false)
            n += 1
        }
        return n
    }

    var hasSleepSchedule: Bool { schedules.contains { $0.isEnabled && $0.kind == .wake && $0.bedtime != nil } }

    /// Next bedtime (for Home and the check-in button).
    func nextBedtime(now: Date = Date()) -> Bedtime? {
        SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-BedtimeVerifier.grace), to: now.addingTimeInterval(2 * 86_400),
                           calendar: calendar, targetMinutes: sleepTarget.minutes).first
    }

    /// The bedtime a check-in now would count for: from 1 h before it until 8 h after.
    func checkInTarget(now: Date = Date()) -> Bedtime? {
        SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-BedtimeVerifier.resolveAfter),
                           to: now.addingTimeInterval(BedtimeVerifier.earliestCheckIn), calendar: calendar,
                           targetMinutes: sleepTarget.minutes)
            .last { $0.bedtime.addingTimeInterval(-BedtimeVerifier.earliestCheckIn) <= now }
    }

    // MARK: Wind-down notifications

    /// Replaces all pending wind-down notifications with the next 7 nights'. Called on every
    /// reconcile, so schedule, time-zone and daylight-saving changes are picked up.
    func scheduleWindDown() async {
        let center = UNUserNotificationCenter.current()
        let pending = await center.pendingNotificationRequests().map(\.identifier).filter { $0.hasPrefix("winddown-") }
        center.removePendingNotificationRequests(withIdentifiers: pending)
        let reminders = WindDown.reminders(for: schedules, settings: windDown, now: Date(), calendar: calendar,
                                           targetMinutes: sleepTarget.minutes)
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
        // Adherence uses the effective bedtime (recommended or manual).
        let beds = SleepPlan.bedtimes(for: schedules, from: now.addingTimeInterval(-3 * 86_400), to: now, calendar: calendar,
                                      targetMinutes: sleepTarget.minutes)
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
        migrateBedtimeModesIfNeeded()
        if HealthSleep.shared.isEnabled { await HealthSleep.shared.refresh() }
        resolveBedtimes()
        await scheduleWindDown()
        BlockingManager.shared.sync(schedules: schedules)
    }
}
