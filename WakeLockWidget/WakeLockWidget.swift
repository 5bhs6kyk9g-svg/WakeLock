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
        BedtimeLiveActivity()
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

// MARK: - Bedtime (Figma tokens: accent #FF9F0A, surface #1C1C1E)

struct BedtimeLiveActivity: Widget {
    private let accent = Color(red: 1, green: 0.624, blue: 0.039)

    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BedtimeActivityAttributes.self) { context in
            let s = context.state
            let asleep = context.isStale || Date() >= s.bedtime
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label(asleep ? "LIGHTS OUT" : "WIND DOWN", systemImage: asleep ? "moon.zzz.fill" : "moon.fill")
                        .font(.caption.weight(.semibold)).foregroundStyle(accent)
                    Spacer()
                    Text("WakeLock").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(asleep ? "Wake in" : "Bedtime in").font(.subheadline).foregroundStyle(.secondary)
                        Text(timerInterval: Date()...(asleep ? s.wake : s.bedtime), countsDown: true)
                            .font(.system(size: 34, weight: .light)).monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 4) {
                        Label(s.bedtime.formatted(date: .omitted, time: .shortened), systemImage: "moon.fill")
                        Label(s.wake.formatted(date: .omitted, time: .shortened), systemImage: "sun.max.fill")
                    }
                    .font(.subheadline.weight(.medium))
                }
                ProgressView(timerInterval: s.bedtime...s.wake, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(accent)
            }
            .padding(16)
            .activityBackgroundTint(Color.black.opacity(0.85))
            .activitySystemActionForegroundColor(accent)
        } dynamicIsland: { context in
            let s = context.state
            let asleep = context.isStale || Date() >= s.bedtime
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(s.bedtime.formatted(date: .omitted, time: .shortened), systemImage: "moon.fill").foregroundStyle(accent)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Label(s.wake.formatted(date: .omitted, time: .shortened), systemImage: "sun.max.fill").foregroundStyle(accent)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    HStack {
                        Text(asleep ? "Wake in" : "Bedtime in").foregroundStyle(.secondary)
                        Text(timerInterval: Date()...(asleep ? s.wake : s.bedtime), countsDown: true).monospacedDigit()
                    }
                }
            } compactLeading: {
                Image(systemName: asleep ? "moon.zzz.fill" : "moon.fill").foregroundStyle(accent)
            } compactTrailing: {
                Text(timerInterval: Date()...(asleep ? s.wake : s.bedtime), countsDown: true)
                    .monospacedDigit().frame(maxWidth: 56).foregroundStyle(accent)
            } minimal: {
                Image(systemName: "moon.fill").foregroundStyle(accent)
            }
        }
    }
}
