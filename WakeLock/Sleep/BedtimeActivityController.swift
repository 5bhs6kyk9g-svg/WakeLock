// Starts, schedules and ends the bedtime countdown Live Activity (Lock Screen + Dynamic Island).
// WHEN is decided by the pure rules in Shared/Core/BedtimeCountdown.swift; this file only talks
// to ActivityKit. Research, trade-offs and sources: docs/HOME_V12.md §2.
//
// - Called from `AlarmEngine.refreshSleep()`, which runs on every foreground and every reconcile
//   (schedule edits, target changes, I'M UP, background refresh). Starting only works in the
//   foreground (ActivityKit rule); ending works from the background too. Failures are logged and
//   never affect alarms.
// - It never touches AlarmKit, the alarm Live Activities (AlarmAttributes<WakeMetadata>) or the
//   pending-alarm budget.
import ActivityKit
import Foundation

@MainActor
final class BedtimeActivityController: ObservableObject {
    static let shared = BedtimeActivityController()
    private let enabledKey = "bedtimeCountdown.enabled.v1"

    /// Settings › Sleep › "Bedtime countdown" (default on).
    @Published private(set) var userEnabled: Bool

    private init() {
        userEnabled = UserDefaults.standard.object(forKey: enabledKey) as? Bool ?? true
    }

    /// Live Activities allowed for WakeLock (Settings › WakeLock › Live Activities).
    var systemAllowed: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

    func setEnabled(_ on: Bool) {
        userEnabled = on
        UserDefaults.standard.set(on, forKey: enabledKey)
    }

    /// The countdown currently on screen (or scheduled), if any.
    var current: Activity<BedtimeActivityAttributes>? { live.first }

    private var live: [Activity<BedtimeActivityAttributes>] {
        Activity<BedtimeActivityAttributes>.activities.filter { a in
            switch a.activityState {
            case .ended, .dismissed: return false
            default: return true            // active, stale, pending (scheduled, iOS 26)
            }
        }
    }

    /// Brings the activities in line with tonight's plan (see `BedtimeCountdown.decide`).
    func sync(plan: NightPlan?, windDown: WindDownSettings, morningActive: Bool, now: Date = Date(),
              log: (String) -> Void) async {
        let activities = live
        let existing = activities.map {
            BedtimeCountdown.Existing(id: $0.id, bedtime: $0.attributes.bedtime, isPending: $0.activityState == .pending)
        }
        let input = BedtimeCountdown.Input(plan: plan, now: now, enabled: userEnabled && systemAllowed,
                                           windDownEnabled: windDown.enabled && windDown.offsets.contains { $0 > 0 },
                                           windDownOffsetMinutes: windDown.windDownOffset,
                                           morningActive: morningActive, existing: existing)
        for action in BedtimeCountdown.decide(input) {
            switch action {
            case .end(let id):
                guard let a = activities.first(where: { $0.id == id }) else { continue }
                await a.end(nil, dismissalPolicy: .immediate)
                log("Bedtime countdown ended (\(id.prefix(8)))")
            case .startNow(let r):
                do {
                    _ = try Activity<BedtimeActivityAttributes>.request(attributes: attributes(r), content: content(r), pushType: nil)
                    log("Bedtime countdown started for \(r.bedtime.formatted(date: .omitted, time: .shortened))")
                } catch {
                    log("Bedtime countdown not started: \(error)")
                }
            case .schedule(let r, let at):
                do {
                    let alert = AlertConfiguration(
                        title: "Wind down",
                        body: "Bed at \(r.bedtime.formatted(date: .omitted, time: .shortened)). Phone stays outside the bedroom.",
                        sound: .default)
                    // iOS 26: the system starts it at `at` even if WakeLock isn't running.
                    _ = try Activity<BedtimeActivityAttributes>.request(attributes: attributes(r), content: content(r), pushType: nil,
                                                                        style: .standard, alertConfiguration: alert, start: at)
                    log("Bedtime countdown scheduled for \(at.formatted(date: .omitted, time: .shortened))")
                } catch {
                    log("Bedtime countdown not scheduled: \(error)")
                }
            }
        }
    }

    /// Ends every bedtime countdown (e.g. the setting was turned off).
    func endAll() async {
        for a in live { await a.end(nil, dismissalPolicy: .immediate) }
    }

    private func attributes(_ r: BedtimeCountdown.Request) -> BedtimeActivityAttributes {
        BedtimeActivityAttributes(bedtime: r.bedtime, wake: r.wake,
                                  sleepText: SleepPlan.compact(minutes: max(Int(r.wake.timeIntervalSince(r.bedtime) / 60), 0)))
    }

    private func content(_ r: BedtimeCountdown.Request) -> ActivityContent<BedtimeActivityAttributes.ContentState> {
        ActivityContent(state: .init(countdownFrom: r.countdownFrom, windDownStart: r.windDownStart),
                        staleDate: r.staleDate, relevanceScore: BedtimeCountdown.relevanceScore)
    }
}
