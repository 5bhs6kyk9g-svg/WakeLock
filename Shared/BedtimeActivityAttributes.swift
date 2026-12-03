// Compiled into BOTH the app and the widget extension.
//
// The bedtime countdown Live Activity (Lock Screen + Dynamic Island). Deliberately a separate
// ActivityAttributes type from AlarmKit's AlarmAttributes<WakeMetadata>: it is started, scheduled
// and ended only by BedtimeActivityController and never touches an alarm or the AlarmKit budget.
// Rules for when it exists: Shared/Core/BedtimeCountdown.swift. Research: docs/HOME_V12.md §2.
import ActivityKit
import Foundation

struct BedtimeActivityAttributes: ActivityAttributes {
    /// Nothing changes while it runs: the countdown is `Text(timerInterval:)`, drawn by the system.
    struct ContentState: Codable, Hashable {
        /// Where the countdown starts (the request time, or wind-down when scheduled).
        var countdownFrom: Date
        var windDownStart: Date
    }

    /// The bedtime counted down to (identity: one activity per bedtime).
    var bedtime: Date
    /// The wake-up alarm it belongs to.
    var wake: Date
    /// "8 h" (planned sleep, shown on the Lock Screen).
    var sleepText: String

    /// Opens WakeLock on Home (handled in WakeLockApp.onOpenURL).
    static let homeURL = URL(string: "wakelock://home")!
}
