// DeviceActivity monitor extension: iOS runs it at each bedtime window boundary, even when
// WakeLock is not running, and applies / clears the bedtime shield. The app also enforces the
// same state whenever it runs (reported extension misfires: see BLOCKING.md).
import DeviceActivity
import Foundation

final class ActivityMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        BlockingShared.applyShield(reason: "interval start \(activity.rawValue)")
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        // Another (overlapping) bedtime window may still be active: keep the shield then.
        if BlockingShared.inWindow() {
            BlockingShared.applyShield(reason: "interval end \(activity.rawValue), another window active")
            return
        }
        BlockingShared.unlockedUntil = nil
        BlockingShared.clearShield(reason: "interval end \(activity.rawValue)")
    }
}
