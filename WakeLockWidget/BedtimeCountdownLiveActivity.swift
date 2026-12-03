// Bedtime countdown Live Activity: Lock Screen + Dynamic Island (owner change, 3 Dec 2026).
// Started / scheduled / ended by the app (BedtimeActivityController); rules in
// Shared/Core/BedtimeCountdown.swift. The countdown is `Text(timerInterval:)`, which the system
// redraws by itself, so the activity never needs an update. At bedtime it goes stale (staleDate)
// and shows a calm "Bedtime" line: no red, no shaming.
import ActivityKit
import SwiftUI
import WidgetKit

private enum BedtimeStyle {
    // Signature tokens (WakeLock/Views/DesignSystem.swift isn't compiled into the widget).
    static let ember = Color(red: 1, green: 0x6B / 255, blue: 0x1A / 255)
    static let primary = Color(red: 0xF5 / 255, green: 0xF5 / 255, blue: 0xF7 / 255)
    static let secondary = Color(red: 0x9A / 255, green: 0x9A / 255, blue: 0xA1 / 255)
    static let background = Color.black
}

struct BedtimeCountdownLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BedtimeActivityAttributes.self) { context in
            BedtimeLockScreenView(attributes: context.attributes, state: context.state, isStale: context.isStale)
                .activityBackgroundTint(BedtimeStyle.background)
                .activitySystemActionForegroundColor(BedtimeStyle.ember)
                .widgetURL(BedtimeActivityAttributes.homeURL)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label {
                        Text("Bed \(time(context.attributes.bedtime))")
                    } icon: {
                        Image(systemName: "moon.fill").foregroundStyle(BedtimeStyle.ember)
                    }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(BedtimeStyle.primary)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    countdown(context, font: .title2.weight(.light))
                        .multilineTextAlignment(.trailing)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Text(context.isStale ? "Bedtime. Phone outside the bedroom, lights out."
                                         : "Phone stays outside the bedroom · alarm \(time(context.attributes.wake))")
                        .font(.caption)
                        .foregroundStyle(BedtimeStyle.secondary)
                        .lineLimit(2)
                }
            } compactLeading: {
                Image(systemName: "moon.fill")
                    .foregroundStyle(BedtimeStyle.ember)
                    .accessibilityLabel("Bedtime countdown")
            } compactTrailing: {
                countdown(context, font: .caption.weight(.semibold))
                    .frame(maxWidth: 56)
            } minimal: {
                Image(systemName: "moon.fill")
                    .foregroundStyle(BedtimeStyle.ember)
                    .accessibilityLabel("Bedtime \(time(context.attributes.bedtime))")
            }
            .widgetURL(BedtimeActivityAttributes.homeURL)
            .keylineTint(BedtimeStyle.ember)
        }
    }

    @ViewBuilder
    private func countdown(_ context: ActivityViewContext<BedtimeActivityAttributes>, font: Font) -> some View {
        if context.isStale || context.attributes.bedtime <= Date() {
            Text("Bed").font(font).foregroundStyle(BedtimeStyle.ember)
        } else {
            let from = min(context.state.countdownFrom, context.attributes.bedtime)
            Text(timerInterval: from...context.attributes.bedtime, countsDown: true, showsHours: true)
                .font(font)
                .monospacedDigit()
                .foregroundStyle(BedtimeStyle.ember)
        }
    }
}

private func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

private struct BedtimeLockScreenView: View {
    let attributes: BedtimeActivityAttributes
    let state: BedtimeActivityAttributes.ContentState
    let isStale: Bool

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            Image(systemName: "moon.fill")
                .font(.title3)
                .foregroundStyle(BedtimeStyle.ember)
                .frame(width: 28)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(isStale ? "BEDTIME" : "BED IN")
                    .font(.caption2.weight(.semibold))
                    .tracking(1.3)
                    .foregroundStyle(BedtimeStyle.ember)
                if isStale || attributes.bedtime <= Date() {
                    Text("Lights out")
                        .font(.title.weight(.light))
                        .foregroundStyle(BedtimeStyle.primary)
                } else {
                    Text(timerInterval: min(state.countdownFrom, attributes.bedtime)...attributes.bedtime,
                         countsDown: true, showsHours: true)
                        .font(.system(size: 34, weight: .thin))
                        .monospacedDigit()
                        .foregroundStyle(BedtimeStyle.primary)
                }
                Text("Bed \(time(attributes.bedtime)) · \(attributes.sleepText) before your \(time(attributes.wake)) alarm")
                    .font(.footnote)
                    .foregroundStyle(BedtimeStyle.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Text("Phone stays outside the bedroom.")
                    .font(.caption)
                    .foregroundStyle(BedtimeStyle.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
    }
}
