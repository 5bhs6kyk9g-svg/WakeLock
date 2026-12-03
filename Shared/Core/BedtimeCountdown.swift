// Bedtime countdown Live Activity (Lock Screen + Dynamic Island): WHEN to start, schedule, keep or
// end it. Pure decision logic, unit-tested in BedtimeCountdownTests. The ActivityKit calls live in
// WakeLock/Sleep/BedtimeActivityController.swift; the views in the widget extension.
//
// Why these rules (research and sources: docs/HOME_V12.md §2):
//  - WakeLock has no server, so push-to-start is out. ActivityKit starts an activity only while
//    the app is in the foreground (or from a user-run LiveActivityIntent).
//  - iOS 26 can SCHEDULE a Live Activity from the foreground: `Activity.request(..., start:)` with
//    an AlertConfiguration. The system starts it at that date even if WakeLock isn't running. We
//    use it for wind-down: the activity appears at bedtime − wind-down offset.
//  - An activity can be active for at most 8 h; the system then ends it. The countdown runs from
//    `Text(timerInterval:)`, so it needs no updates at all; `staleDate` = bedtime.
//  - It must never sit on top of a morning: it is ended whenever a morning rings or runs, once
//    bedtime has passed, and it is only started within `immediateLead` (4 h) of bedtime, so even
//    a forgotten one is gone by the system's 8 h limit long before most wake-ups (see
//    `systemEndsBy`). It is a separate ActivityAttributes type from AlarmKit's
//    AlarmAttributes<WakeMetadata>, never touches the AlarmKit alarm budget, and has the lowest
//    relevance score so an alarm's activity wins the Dynamic Island.
import Foundation

public enum BedtimeCountdown {
    /// Start straight away when WakeLock is opened within this time before bedtime.
    public static let immediateLead: TimeInterval = 4 * 3600
    /// iOS ends any Live Activity after 8 h (ActivityKit docs).
    public static let systemMaxActive: TimeInterval = 8 * 3600
    /// Lowest of WakeLock's activities: an alarm's Live Activity takes the Dynamic Island.
    public static let relevanceScore: Double = 1

    /// One of WakeLock's bedtime activities as ActivityKit reports it.
    public struct Existing: Equatable, Sendable {
        public var id: String
        /// The bedtime it counts down to (from its attributes).
        public var bedtime: Date
        /// Scheduled (iOS 26 `start:`) and not started yet.
        public var isPending: Bool
        public init(id: String, bedtime: Date, isPending: Bool) {
            self.id = id; self.bedtime = bedtime; self.isPending = isPending
        }
    }

    /// What the countdown shows; also its identity (one activity per bedtime).
    public struct Request: Equatable, Sendable {
        public var bedtime: Date
        public var wake: Date
        /// Where the countdown starts on screen (`Text(timerInterval: countdownFrom...bedtime)`).
        public var countdownFrom: Date
        public var windDownStart: Date
        public var staleDate: Date { bedtime }
        public init(bedtime: Date, wake: Date, countdownFrom: Date, windDownStart: Date) {
            self.bedtime = bedtime; self.wake = wake; self.countdownFrom = countdownFrom; self.windDownStart = windDownStart
        }
    }

    public enum Action: Equatable, Sendable {
        case end(id: String)
        case startNow(Request)
        /// iOS 26 scheduled start, with an alert (the system requires one): the wind-down moment.
        case schedule(Request, at: Date)
    }

    public struct Input: Sendable {
        public var plan: NightPlan?
        public var now: Date
        /// The person's "Bedtime countdown" setting AND Live Activities allowed for WakeLock.
        public var enabled: Bool
        /// Wind-down reminders on: only then may iOS start (and alert) the activity by itself.
        public var windDownEnabled: Bool
        public var windDownOffsetMinutes: Int
        /// A morning (any commitment) is ringing or running, or I'M UP is due within the hour.
        public var morningActive: Bool
        public var existing: [Existing]
        /// `Activity.request(..., start:)` is available (iOS 26; always true on WakeLock's target).
        public var canSchedule: Bool

        public init(plan: NightPlan?, now: Date, enabled: Bool, windDownEnabled: Bool, windDownOffsetMinutes: Int,
                    morningActive: Bool, existing: [Existing], canSchedule: Bool = true) {
            self.plan = plan; self.now = now; self.enabled = enabled; self.windDownEnabled = windDownEnabled
            self.windDownOffsetMinutes = windDownOffsetMinutes; self.morningActive = morningActive
            self.existing = existing; self.canSchedule = canSchedule
        }
    }

    /// The actions that bring WakeLock's bedtime activities in line with tonight's plan.
    /// Idempotent: running it again after the actions were applied returns [].
    public static func decide(_ input: Input) -> [Action] {
        let endAll = input.existing.map { Action.end(id: $0.id) }
        guard input.enabled, !input.morningActive, let plan = input.plan, plan.hasSleepSchedule,
              input.now < plan.bedtime, plan.wake > plan.bedtime else { return endAll }

        // Keep the first activity for tonight's bedtime; end duplicates and stale ones (a changed
        // wake time, target or bedtime gives a new bedtime).
        var actions: [Action] = []
        var kept = false
        for e in input.existing {
            if !kept && abs(e.bedtime.timeIntervalSince(plan.bedtime)) < 1 {
                kept = true
            } else {
                actions.append(.end(id: e.id))
            }
        }
        if kept { return actions }

        let windDown = plan.windDownStart(offsetMinutes: input.windDownOffsetMinutes)
        if input.now >= plan.bedtime.addingTimeInterval(-immediateLead) {
            let from = min(input.now, windDown)
            actions.append(.startNow(Request(bedtime: plan.bedtime, wake: plan.wake, countdownFrom: from, windDownStart: windDown)))
        } else if input.canSchedule && input.windDownEnabled && windDown > input.now {
            actions.append(.schedule(Request(bedtime: plan.bedtime, wake: plan.wake, countdownFrom: windDown,
                                             windDownStart: windDown), at: windDown))
        }
        return actions
    }

    /// Latest moment iOS removes an activity started (or scheduled) for this request from the
    /// Dynamic Island if WakeLock never ends it: start + 8 h.
    public static func systemEndsBy(_ action: Action, now: Date) -> Date? {
        switch action {
        case .end: return nil
        case .startNow: return now.addingTimeInterval(systemMaxActive)
        case .schedule(_, let at): return at.addingTimeInterval(systemMaxActive)
        }
    }
}
