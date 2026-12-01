// Compiled into BOTH the app and the widget extension.
import AlarmKit

/// Metadata attached to every WakeLock alarm so the Live Activity can label it.
struct WakeMetadata: AlarmMetadata {
    var index: Int      // 1-based position in the sequence
    var count: Int      // total alarms in the sequence
}
