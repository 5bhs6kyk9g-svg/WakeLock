// Compiled into BOTH the app and the widget extension.
import AlarmKit

/// Metadata attached to every WakeLock alarm so the Live Activity can label it.
struct WakeMetadata: AlarmMetadata {
    var index: Int      // 1-based position in the sequence
    var count: Int      // total alarms in the sequence
    // 9 Dec (COMMITMENTS_FIELD_FIXES.md issue 1): so the Live Activity can say "Work Lock" for a
    // work session instead of morning wording. Optional, so alarms armed by older builds (which
    // carry only index/count) still decode; they keep the old "WakeLock" wording.
    var work: Bool? = nil
    var desk: Bool? = nil
    var label: String? = nil

    var wording: CommitmentWording { CommitmentWording(isWork: work, endsAtMac: desk ?? false, label: label ?? "") }
}

import ActivityKit

/// Bedtime Live Activity (Lock Screen + Dynamic Island), started by the app from 90 min before a
/// sleep-schedule bedtime until the wake-up. Before bedtime it counts down to bedtime; after it
/// (the content goes stale at bedtime) it shows the night and counts down to the wake-up.
struct BedtimeActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var bedtime: Date
        var wake: Date
    }
    /// Identifies the night ("bed-<ts>"), so the app can tell whether the running activity is current.
    var key: String
}
