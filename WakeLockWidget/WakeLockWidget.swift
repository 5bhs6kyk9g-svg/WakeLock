// Minimal Live Activity for AlarmKit alarms (lock screen / Dynamic Island presentation).
// AlarmKit renders alarm alerts through a Live Activity keyed on AlarmAttributes<Metadata>.
import WidgetKit
import SwiftUI
import ActivityKit
import AlarmKit

@main
struct WakeLockWidgetBundle: WidgetBundle {
    var body: some Widget {
        WakeLockAlarmLiveActivity()
    }
}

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
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) {
                    Text(title(context.attributes.metadata))
                }
            } compactLeading: {
                Image(systemName: "alarm.fill")
            } compactTrailing: {
                Text(short(context.attributes.metadata))
            } minimal: {
                Image(systemName: "alarm.fill")
            }
        }
    }

    private func title(_ m: WakeMetadata?) -> String {
        guard let m else { return "WakeLock · open it on iPhone to stop" }
        return "WakeLock \(m.index)/\(m.count) · open it on iPhone to stop"
    }

    private func short(_ m: WakeMetadata?) -> String {
        guard let m else { return "WL" }
        return "\(m.index)/\(m.count)"
    }
}
