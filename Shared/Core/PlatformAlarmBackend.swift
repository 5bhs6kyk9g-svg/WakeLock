// The boundary between WakeLock's platform-independent core and a platform's alarm system.
//
// Everything in Shared/Core (Planner, Reconciler, Adherence, SleepPlan, WindDown, DeskLock
// crypto/protocol) is pure Foundation and unit-tested on a Mac. A platform engine only has to
// turn a plan into real alarms. iOS does this with AlarmKit in WakeLock/AlarmEngine.swift; a
// future Android (AlarmManager + foreground service) or Wear OS engine would implement the same
// contract natively (Kotlin) and port or share these rules. See ARCHITECTURE.md.
//
// Not adopted by the iOS engine yet (deliberately: no refactor of the working AlarmKit engine
// before release). It documents the contract the iOS engine already follows.
import Foundation

/// What a platform alarm system must provide for the Reconciler to drive it.
public protocol PlatformAlarmBackend {
    /// Alarms the platform currently holds for this app (Reconciler input).
    func currentAlarms() throws -> [SystemAlarm]
    /// Schedules one alarm at `fire`. `audible` selects the audible sound (escalation); every
    /// other alarm must be silent/haptic. Throws a capacity error when the platform refuses.
    func schedule(id: UUID, fire: Date, title: String, audible: Bool, macDismissal: Bool) async throws
    /// Removes a scheduled alarm (no-op if gone).
    func cancel(id: UUID)
    /// Silences a ringing alarm without affecting any other alarm.
    func stop(id: UUID)
}
