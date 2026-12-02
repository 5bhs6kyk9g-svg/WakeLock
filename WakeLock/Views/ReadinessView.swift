// Readiness (Figma: Settings 03) and the guidance screens it links to
// (Errors 01 Alarms denied, 02 Watch not ready, 03 Silent Mode off).
import SwiftUI
import AlarmKit
import UserNotifications

struct ReadinessView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var verifying = false
    @State private var verifiedCount = 0
    @AppStorage(WatchChecks.storageKey) private var watchChecks = ""
    @ScaledMetric(relativeTo: .largeTitle) private var bigNumber: CGFloat = 48

    private var ticked: Set<String> { WatchChecks.parse(watchChecks) }
    private var watchDone: Bool { WatchChecks.allRequiredDone(watchChecks) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    summary
                    checks.padding(.top, 20)
                    actions.padding(.top, 20)
                }
                .padding(.horizontal, WL.margin)
                .padding(.bottom, 24)
            }
            .background(Color.bgRaised.ignoresSafeArea())
            .navigationTitle("Readiness")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(Color.bgRaised, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.foregroundStyle(Color.textPrimary)
                }
            }
            .overlay(alignment: .bottom) { BannerView() }
            .task { await engine.refreshNotificationStatus() }
        }
        .wlSheet()
    }

    // MARK: Summary

    @ViewBuilder
    private var summary: some View {
        let now = Date()
        VStack(alignment: .leading, spacing: 6) {
            if let next = engine.nextOccurrence(now: now) {
                let h = engine.health(next, now: now)
                Eyebrow(text: "\(WakeText.dayEyebrow(next.start)) \(ClockFormat.digits(next.start))")
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(h.present)")
                        .font(.system(size: bigNumber, weight: .light))
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .monospacedDigit()
                        .foregroundStyle(h.isComplete ? Color.textPrimary : Color.statusWarning)
                    Text("of \(h.expected) pulses held by iOS")
                        .font(.subheadline)
                        .foregroundStyle(Color.textSecondary)
                }
                .accessibilityElement(children: .combine)
            } else {
                Eyebrow(text: "No upcoming alarm")
                Text("Nothing to verify yet")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(Color.textPrimary)
            }
            Text(lastVerified)
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
        }
        .padding(.top, 8)
    }

    private var lastVerified: String {
        guard let d = engine.lastReconcile else { return "Not verified yet" }
        return "Last verified \(ClockFormat.short(d))"
    }

    // MARK: Checks

    @ViewBuilder
    private var checks: some View {
        let now = Date()
        VStack(spacing: 0) {
            alarmsRow
            pulsesRow(now: now)
            notificationsRow
            NavigationLink { WatchNotReadyView() } label: {
                CheckRow(status: watchDone ? .ok : .pending, title: "Apple Watch",
                         subtitle: watchDone ? "Paired, wrist detection, Silent Mode (your check)" : "Charged, on your wrist, connected",
                         value: watchDone ? "Checked" : "Check", showsChevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("WakeLock can't see your Watch. Opens a checklist.")
            NavigationLink { SilentModeView() } label: {
                CheckRow(status: ticked.contains("silent") ? .ok : .pending, title: "Silent Mode",
                         subtitle: "No sound with pulses",
                         value: ticked.contains("silent") ? "Checked" : "Check", showsChevron: true)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Shows how to turn on Silent Mode on your Watch.")
            NavigationLink { WatchNotReadyView() } label: {
                CheckRow(status: ticked.contains("haptic") ? .ok : .pending, title: "Prominent Haptic",
                         subtitle: "Recommended for deep sleepers",
                         value: ticked.contains("haptic") ? "Checked" : "Optional", showsChevron: true)
            }
            .buttonStyle(.plain)
            ForEach(otherWarnings(now: now)) { w in
                CheckRow(status: w.severity == .critical ? .fail : .warn, title: w.title, subtitle: w.detail, value: nil)
            }
        }
    }

    @ViewBuilder
    private var alarmsRow: some View {
        switch engine.authorization {
        case .authorized:
            CheckRow(status: .ok, title: "Alarms permission", subtitle: "Allowed in iOS Settings", value: "On")
        case .denied:
            NavigationLink { AlarmsDeniedView() } label: {
                CheckRow(status: .fail, title: "Alarms permission", subtitle: "Turned off in iOS Settings",
                         value: "Off", showsChevron: true)
            }
            .buttonStyle(.plain)
        default:
            Button { Task { await engine.requestAlarmsPermission() } } label: {
                CheckRow(status: .pending, title: "Alarms permission", subtitle: "Not asked yet. Tap to allow.",
                         value: "Allow", showsChevron: true)
            }
            .buttonStyle(.plain)
        }
    }

    @ViewBuilder
    private func pulsesRow(now: Date) -> some View {
        if let p = engine.progress {
            CheckRow(status: .pending, title: "Pulses scheduled", subtitle: "Arming now", value: "\(p.done)/\(p.total)")
        } else if engine.paused {
            CheckRow(status: .warn, title: "Pulses scheduled", subtitle: "Arming is paused (Emergency disarm)", value: "Paused")
        } else if let next = engine.nextOccurrence(now: now) {
            let h = engine.health(next, now: now)
            let verified = engine.verifiedMornings(now: now)
            if h.isComplete {
                CheckRow(status: .ok, title: "Pulses scheduled",
                         subtitle: verified.isEmpty ? "Next morning held" : "\(WakeText.weekdays(verified.map(\.start))) mornings",
                         value: "\(h.present)/\(h.expected)")
            } else {
                CheckRow(status: h.isMissing ? .fail : .warn, title: "Pulses scheduled",
                         subtitle: h.isMissing ? "Not held by iOS. Verify now." : "Only part is held. Verify now to re-arm.",
                         value: "\(h.present)/\(h.expected)")
            }
        } else {
            CheckRow(status: .pending, title: "Pulses scheduled", subtitle: "No upcoming alarm", value: nil)
        }
    }

    @ViewBuilder
    private var notificationsRow: some View {
        switch engine.notificationStatus {
        case .authorized, .provisional, .ephemeral:
            CheckRow(status: .ok, title: "Notifications", subtitle: "Silent heads-ups", value: "On")
        case .denied:
            Button { WL.openSystemSettings() } label: {
                CheckRow(status: .warn, title: "Notifications", subtitle: "Off. You won't get silent heads-ups.",
                         value: "Off", showsChevron: true)
            }
            .buttonStyle(.plain)
        default:
            Button { Task { await engine.requestNotificationPermission() } } label: {
                CheckRow(status: .pending, title: "Notifications", subtitle: "Silent heads-ups. Tap to allow.",
                         value: "Allow", showsChevron: true)
            }
            .buttonStyle(.plain)
        }
    }

    /// Engine warnings the rows above don't already cover (missing sound, iOS limit, paused…).
    private func otherWarnings(now: Date) -> [EngineWarning] {
        let covered: Set<String> = ["perm", "missing", "partial", "paused"]
        return engine.warnings(now: now).filter { !covered.contains($0.id) }
    }

    // MARK: Actions

    private var actions: some View {
        VStack(spacing: 14) {
            Button {
                verifying = true
                Task {
                    await engine.verifyNow()
                    verifying = false
                    verifiedCount += 1
                }
            } label: {
                if verifying {
                    ProgressView().tint(Color.textPrimary)
                } else {
                    Text("Verify now")
                }
            }
            .buttonStyle(WLButtonStyle(kind: .secondary))
            .disabled(verifying)
            .sensoryFeedback(.success, trigger: verifiedCount)
            .accessibilityHint("Asks iOS which alarms it holds and re-arms anything missing.")

            NavigationLink { DiagnosticsView() } label: {
                Text("Diagnostics")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
                    .frame(minHeight: 44)
            }
            .buttonStyle(.plain)
        }
    }
}

// MARK: - Shared layout for guidance screens

/// Glyph, title, body, content, and up to two footer buttons (Figma Error 01–03 layout).
struct GuidanceScreen<Content: View, Footer: View>: View {
    let glyph: String
    var tint: Color = .statusWarning
    let title: String
    let message: String
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                GlyphCircle(icon: glyph, tint: tint, filled: true)
                    .padding(.top, 24)
                ScreenTitle(text: title).padding(.top, 16)
                Text(message)
                    .font(.body)
                    .foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 16)
                content.padding(.top, 24)
            }
            .padding(.horizontal, WL.margin)
            .padding(.bottom, 24)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 8) { footer }
                .padding(.horizontal, WL.buttonMargin)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(Color.bgBase)
        }
        .background(Color.bgBase.ignoresSafeArea())
        .toolbarBackground(Color.bgBase, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Error 01 · Alarms denied

struct AlarmsDeniedView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let on = engine.authorization == .authorized
        GuidanceScreen(glyph: on ? "bell" : "bell.slash", tint: on ? .statusArmed : .statusCritical,
                       title: on ? "Alarms are on" : "Alarms are off for WakeLock",
                       message: on
                           ? "WakeLock can schedule the morning sequence again. It re-arms on its own."
                           : "iOS won't deliver the morning sequence without Alarms permission. Nothing is scheduled for tomorrow.") {
            VStack(spacing: 0) {
                StepLine(number: 1, text: "Open Settings")
                StepLine(number: 2, text: "Apps › WakeLock")
                StepLine(number: 3, text: "Turn on Alarms")
            }
            .opacity(on ? 0.4 : 1)
        } footer: {
            if on {
                Button("Done") { dismiss() }
                    .buttonStyle(WLButtonStyle(kind: .primary))
            } else {
                Button("Open Settings") { WL.openSystemSettings() }
                    .buttonStyle(WLButtonStyle(kind: .primary))
                    .accessibilityHint("Opens WakeLock in the Settings app.")
                Button("Not now") { dismiss() }
                    .buttonStyle(WLButtonStyle(kind: .outline))
            }
        }
        .sensoryFeedback(.success, trigger: on)
    }
}

// MARK: - Error 02 · Watch not ready

/// Manual checklist for the Watch. WakeLock can't read the Watch's settings, so the person ticks
/// each item themselves; the ticks are remembered on this iPhone only.
struct WatchChecklist: View {
    struct Item: Identifiable {
        let id: String
        let title: String
        let detail: String
        var isOptional = false
    }

    static let items: [Item] = [
        Item(id: "paired", title: "Apple Watch paired",
             detail: "Charged, on your wrist and connected to this iPhone"),
        Item(id: "wrist", title: "Wrist detection",
             detail: "Pulses only reach a Watch you're wearing. Watch app › Passcode"),
        Item(id: "silent", title: "Silent Mode",
             detail: "Turn on in Control Center on your Watch so pulses make no sound"),
        Item(id: "haptic", title: "Prominent Haptic",
             detail: "Recommended. Watch app › Sounds & Haptics", isOptional: true),
    ]

    @AppStorage(WatchChecks.storageKey) private var stored = ""

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Self.items) { item in
                let done = WatchChecks.parse(stored).contains(item.id)
                Button { toggle(item.id) } label: {
                    CheckRow(status: done ? .ok : (item.isOptional ? .pending : .warn),
                             title: item.title, subtitle: item.detail,
                             value: done ? "Done" : (item.isOptional ? "Optional" : "Check"))
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text(verbatim: done ? "Marked as done. Double-tap to unmark." : "Double-tap when you've checked this on your Watch."))
            }
        }
        .sensoryFeedback(.selection, trigger: stored)
    }

    private func toggle(_ id: String) {
        var s = WatchChecks.parse(stored)
        if s.contains(id) { s.remove(id) } else { s.insert(id) }
        stored = WatchChecks.encode(s)
    }
}

struct WatchNotReadyView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @AppStorage(WatchChecks.storageKey) private var stored = ""
    @State private var scheduling = false

    var body: some View {
        let ready = WatchChecks.allRequiredDone(stored)
        GuidanceScreen(glyph: "applewatch", tint: ready ? .statusArmed : .statusWarning,
                       title: ready ? "Your Watch is set up" : "Is your Watch ready?",
                       message: "The pulses happen on your wrist. WakeLock can't see your Watch, so check these yourself before bed, or nothing will wake you.") {
            WatchChecklist()
        } footer: {
            Button("Open Watch app") { SystemLinks.openWatchApp() }
                .buttonStyle(WLButtonStyle(kind: .primary))
                .accessibilityHint("Opens the Watch app on this iPhone.")
            Button("Remind me at \(WatchReminder.timeText)") {
                scheduling = true
                Task {
                    let message = await WatchReminder.schedule(engine: engine)
                    scheduling = false
                    withAnimation { engine.banner = message }
                }
            }
            .buttonStyle(WLButtonStyle(kind: .outline))
            .disabled(scheduling)
            .accessibilityHint("Sends one silent notification tonight.")
        }
        .overlay(alignment: .bottom) { BannerView() }
    }
}

// MARK: - Error 03 · Silent Mode

struct SilentModeView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(WatchChecks.storageKey) private var stored = ""

    var body: some View {
        GuidanceScreen(glyph: "bell.slash", tint: .statusWarning,
                       title: "Turn on Silent Mode on your Watch",
                       message: "With Silent Mode off, your Watch can chime with every pulse and may wake your partner. WakeLock can't check this for you.") {
            VStack(spacing: 0) {
                StepLine(number: 1, text: "Press the side button on your Watch")
                StepLine(number: 2, text: "Open Control Center")
                StepLine(number: 3, text: "Tap the bell so it's crossed out")
            }
        } footer: {
            Button("It's on") {
                var s = WatchChecks.parse(stored)
                s.insert("silent")
                stored = WatchChecks.encode(s)
                dismiss()
            }
            .buttonStyle(WLButtonStyle(kind: .primary))
            .accessibilityHint("Marks Silent Mode as checked in your Watch checklist.")
            Button("Not now") { dismiss() }
                .buttonStyle(WLButtonStyle(kind: .outline))
        }
    }
}
