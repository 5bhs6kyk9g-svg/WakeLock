// Direction 2 · Alarm: entry points for the shell (see WakeLock/D2/Alarm/README.md).
//
//   D2AlarmTakeoverView(onBackToToday:openBedtimeUnlock:openReadiness:)  full-screen takeover (NavState .takeover)
//   D2EmergencyHubView(onOutcome:openBedtimeUnlock:close:)               sheet (Today / Lights out "Emergency")
//   D2AlarmPausedView(onBack:)                                           sheet or push after an Emergency disarm
//   D2TestAlarmView(close:)                                              sheet ("Run test alarm")
//   D2AudibleConsentView(source:onDone:)                                 sheet / onboarding step (flag-gated)
//   D2AlarmConfigView(scheduleID:)                                       push (Plan › an alarm)
//   D2AlarmArmedDetailView(scheduleID:runTest:close:)                    sheet (status chip / readiness)
import Foundation

enum D2AlarmSurfaces {
    /// Per-device fallback to the EXISTING ringing Home inside the D2 shell (UserDefaults, default
    /// OFF). With `UIFlags.direction2` OFF the app root is the v1.2 HomeView anyway; this only keeps
    /// the classic ringing screen one switch away while the D2 takeover is device-tested.
    static let classicTakeoverKey = "d2.alarm.classicTakeover"

    static var useClassicTakeover: Bool { UserDefaults.standard.bool(forKey: classicTakeoverKey) }
}
