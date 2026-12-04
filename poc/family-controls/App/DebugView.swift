// Bare debug screen for device tests (docs/validation/family-controls/DEVICE_TESTS.md).
// Deliberately plain: no WakeLock design system, no production UI.
import SwiftUI
import FamilyControls
import UIKit

struct DebugView: View {
    @EnvironmentObject var m: PoCModel
    @State private var pickWork = false
    @State private var pickCreator = false
    @State private var showWeb = false

    var body: some View {
        NavigationStack {
            Form {
                Section("1 · Authorization (individual)") {
                    LabeledContent("Provisioned (App Group)", value: m.isProvisioned ? "yes" : "NO")
                    LabeledContent("Status", value: "\(m.status)")
                    Button("Request authorization (.individual)") { Task { await m.requestAuthorization() } }
                }
                Section("2 · Selections") {
                    Button("Work block: pick apps / categories / websites (\(m.work.applicationTokens.count)/\(m.work.categoryTokens.count)/\(m.work.webDomainTokens.count))") { pickWork = true }
                        .familyActivityPicker(isPresented: $pickWork, selection: $m.work)
                    Button("Creator window allows: pick Instagram + TikTok (\(m.creator.applicationTokens.count) apps, \(m.creator.webDomainTokens.count) sites)") { pickCreator = true }
                        .familyActivityPicker(isPresented: $pickCreator, selection: $m.creator)
                    Button("Save selections") { m.saveSelections() }
                }
                Section("3 · Schedule: work block with nested Creator window") {
                    Stepper("Starts in \(m.startInMinutes) min", value: $m.startInMinutes, in: 1...60)
                    Stepper("Work block \(m.workMinutes) min", value: $m.workMinutes, in: 15...480, step: 15)
                    Stepper("Creator opens after \(m.creatorOffsetMinutes) min", value: $m.creatorOffsetMinutes, in: 0...465, step: 5)
                    Stepper("Creator window \(m.creatorMinutes) min", value: $m.creatorMinutes, in: 5...60, step: 1)
                    Button("Start schedule") { m.startSchedule() }
                    Button("Recompute now (app-side fallback)") { m.recomputeNow() }
                    Button("Stop all + clear work store", role: .destructive) { m.stopAll() }
                    if let p = m.plan {
                        Text("Work \(t(p.workStart))–\(t(p.workEnd)) · Creator \(t(p.creatorStart))–\(t(p.creatorEnd))").font(.footnote)
                    }
                }
                Section("4 · Second commitment (union rule)") {
                    Toggle("'Other' store shields the Creator apps", isOn: Binding(get: { m.otherOn }, set: { m.setOther($0) }))
                }
                Section("5 · Web") {
                    Toggle("Web filter: instagram.com, tiktok.com (blockedByFilter)", isOn: Binding(get: { m.webFilterOn }, set: { m.setWebFilter($0) }))
                    Button("Open WKWebView probe") { showWeb = true }
                    Link("Open instagram.com in Safari", destination: URL(string: "https://www.instagram.com/")!)
                }
                Section("6 · Limits") {
                    Button("Probe activity limit (register up to 25)") { m.probeActivityLimit() }
                    Button("Remove dummy activities") { m.clearDummies(); m.reload() }
                    Button("Try a 14-min schedule") { m.probeMinimum(minutes: 14) }
                    Button("Try a 15-min schedule") { m.probeMinimum(minutes: 15) }
                    Text("Monitored: \(m.monitoredNames.joined(separator: ", "))").font(.caption2)
                }
                if !m.lastMessage.isEmpty {
                    Section("Last result") { Text(m.lastMessage).font(.footnote).textSelection(.enabled) }
                }
                Section("Log (app + extensions, newest last)") {
                    Button("Refresh") { m.reload() }
                    Button("Copy log") { UIPasteboard.general.string = m.log.joined(separator: "\n") }
                    Button("Clear log", role: .destructive) { m.clearLog() }
                    ForEach(Array(m.log.suffix(80).enumerated()), id: \.offset) { _, line in
                        Text(line).font(.caption2.monospaced())
                    }
                }
            }
            .navigationTitle("FC PoC")
            .sheet(isPresented: $showWeb) { WebViewProbe() }
        }
    }

    private func t(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }
}
