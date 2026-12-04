import CreatorBrowserKit
import SwiftUI

/// Shows how the current page was classified and a log of route decisions.
/// By design it cannot show URLs, usernames, thread ids or page content: the
/// controller never keeps them (see `RouteLogEntry`).
struct DebugScreen: View {
    @ObservedObject var controller: BrowserController
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Now") {
                    LabeledContent("Platform", value: controller.displayName)
                    LabeledContent("Category", value: controller.current?.category.rawValue ?? "–")
                    LabeledContent("Action", value: controller.current?.action.rawValue ?? "–")
                    LabeledContent("Rule", value: controller.current?.ruleID ?? "–")
                }

                Section("Configuration") {
                    LabeledContent("Rules version", value: controller.rulesVersion)
                    LabeledContent("Browser mode", value: controller.userAgentMode.title)
                    Text(controller.contentRuleStatus).font(.footnote)
                }

                Section("Signals") {
                    LabeledContent("Screen Time blocked", value: screenTimeText)
                    LabeledContent("Last navigation error", value: controller.lastNavigationError ?? "none")
                }

                let counts = controller.log.redirectCounts
                if !counts.isEmpty {
                    Section("Redirects this session") {
                        ForEach(counts.sorted { $0.key.rawValue < $1.key.rawValue }, id: \.key) { item in
                            LabeledContent(item.key.rawValue, value: "\(item.value)")
                        }
                    }
                }

                Section("Log (newest first, no content)") {
                    ForEach(controller.log.entries.reversed()) { entry in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(entry.summary).font(.caption.monospaced())
                            Text(entry.date, format: .dateTime.hour().minute().second())
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle("Debug")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Clear log") { controller.clearLog() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var screenTimeText: String {
        switch controller.screenTimeBlocked {
        case true?: return "yes"
        case false?: return "no"
        case nil: return "n/a (needs iOS 26)"
        }
    }
}
