// Progress inputs from the EXISTING engine (read-only). The evidence itself is
// `engine.attendance` (AttendanceStore, Application Support, this device only); streak rules are
// `Adherence` (unchanged). Nothing here writes, arms or ends anything.
import SwiftUI

extension D2EngineAdapter {
    /// What the plan contains, so empty states are honest, plus the next commitment for the footer.
    static func progressContext(_ engine: AlarmEngine, now: Date) -> ProgressContext {
        let enabled = engine.schedules.filter(\.isEnabled)
        return ProgressContext(
            hasWakeSchedules: enabled.contains { !$0.isDesk && $0.kind != .work },
            hasSleepSchedules: engine.tonight(now: now) != nil,
            hasDeskSchedules: enabled.contains { $0.isDesk || $0.kind == .work },
            healthEnabled: HealthSleep.shared.isEnabled,
            focusEnabled: UIFlags.focusCommitments,
            // No engine source for protected focus time in v1.2 (Day engine not built). The row
            // stays hidden even with the flag on until a real source exists.
            protectedFocusMinutes: nil,
            nextCommitment: engine.nextOccurrence(now: now)?.start)
    }
}
