// Live Activities: AlarmKit alarms (lock screen / Dynamic Island presentation) and the bedtime
// countdown (BedtimeCountdownLiveActivity.swift).
// AlarmKit renders alarm alerts through a Live Activity keyed on AlarmAttributes<Metadata>. The
// alerting UI itself (title, system Stop, our "Open" button) is drawn by the system; this view is
// used where the system shows the app's own presentation. Tapping it opens WakeLock straight to
// the ringing Home (widgetURL → wakelock://ringing), where the morning ends with "Hold to end".
import WidgetKit
import SwiftUI
import ActivityKit
import AlarmKit

@main
struct WakeLockWidgetBundle: WidgetBundle {
    var body: some Widget {
        WakeLockAlarmLiveActivity()
        BedtimeCountdownLiveActivity()
    }
}

/// wakelock://ringing: opens WakeLock on the ringing Home (handled in WakeLockApp.onOpenURL).
private let ringingURL = URL(string: "wakelock://ringing")!

struct WakeLockAlarmLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AlarmAttributes<WakeMetadata>.self) { context in
            HStack(spacing: 12) {
                Image(systemName: "alarm.fill")
                Text(title(context.attributes.metadata))
                    .font(.headline)
                Spacer()
            }
            .padding()
            .widgetURL(ringingURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(title(context.attributes.metadata))
                }
            } compactLeading: {
                Image(systemName: "alarm.fill")
            } compactTrailing: {
                Image(systemName: "iphone")
            } minimal: {
                Image(systemName: "alarm.fill")
            }
            .widgetURL(ringingURL)
        }
    }

    private func title(_ m: WakeMetadata?) -> String {
        // No "n of 360" counter: the user should only see what to do.
        "WakeLock · open WakeLock and hold to end"
    }
}
