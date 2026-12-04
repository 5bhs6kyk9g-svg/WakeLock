// Direction 2 · Permissions & readiness (D1 S3 54:7041). Every dependency with its state
// (OK / Needs action / Revoked, or Not in use) and one fix, from MoreReadiness (pure, tested).
// No Apple Watch status row (not verifiable); the Watch checklist and the existing detailed
// Readiness sheet (pulses scheduled, Verify now, Silent Mode) stay one tap away.
//
// Presentation: pushed inside Settings (Settings › Readiness). It can also be presented as a
// sheet from Today's readiness row: wrap it in a NavigationStack (see README).
import SwiftUI

struct D2ReadinessListView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    @ObservedObject private var health = HealthSleep.shared
    @ObservedObject private var countdown = BedtimeActivityController.shared
    @Environment(\.dismiss) private var dismiss
    @State private var working: MoreReadinessItem.ID?
    @State private var showDetails = false
    @State private var showReminders = false
    @State private var showPair = false
    @State private var route: Route?

    enum Route: Hashable { case blocking, health, desk }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 15)) { context in
            let inputs = D2EngineAdapter.readinessInputs(engine, now: context.date)
            let items = MoreReadiness.items(inputs)
            MorePageScroll {
                Text(MoreReadiness.eyebrow(inputs))
                    .liFont(.labelCaps)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .padding(.horizontal, LI.Space.s4)
                    .accessibilityAddTraits(.isHeader)
                MoreGroup {
                    ForEach(Array(items.enumerated()), id: \.element.id) { i, item in
                        row(item, last: i == items.count - 1)
                    }
                }
                testAlarm
                MoreGroup {
                    NavigationLink { WatchNotReadyView() } label: {
                        MoreRow(title: "Apple Watch checklist", caption: "Paired, worn, alerts mirrored. Checked by you.")
                    }
                    .buttonStyle(.plain)
                    Button { showDetails = true } label: {
                        MoreRow(title: "Arming details", caption: "Pulses scheduled, Verify now, Silent Mode.", divider: false)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .morePage("Readiness")
        .navigationDestination(item: $route) { r in
            switch r {
            case .blocking: BlockingPreviewScreen()
            case .health: HealthScreen()
            case .desk: D2DeskSettingsView()
            }
        }
        .sheet(isPresented: $showDetails) { ReadinessView() }
        .sheet(isPresented: $showReminders) { RemindersSheet() }
        .sheet(isPresented: $showPair) { D2MacPairingSheet() }
        .task {
            await engine.refreshNotificationStatus()
            blocking.refreshAuthorization()
        }
    }

    // MARK: Rows

    @ViewBuilder
    private func row(_ item: MoreReadinessItem, last: Bool) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            HStack(alignment: .firstTextBaseline, spacing: LI.Space.s12) {
                Image(systemName: icon(item.id).systemName)
                    .font(.body)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .frame(width: 24)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    HStack(alignment: .firstTextBaseline, spacing: LI.Space.s8) {
                        Text(item.title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                        Spacer(minLength: LI.Space.s4)
                        LIStatusChip(item.state.label, tone: tone(item.state), icon: chipIcon(item.state))
                    }
                    Text(item.detail)
                        .liFont(.caption)
                        .foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(item.accessibilityLabel)
            if let fix = item.fix, item.state != .ok || fix == .openDesk {
                LIButton(working == item.id ? "Working…" : fix.title, variant: .secondary,
                         isLoading: working == item.id, fullWidth: false) { perform(fix, item: item.id) }
                    .padding(.leading, 36)
                    .accessibilityLabel("\(fix.title): \(item.title)")
            }
        }
        .padding(.horizontal, LI.Space.s16)
        .padding(.vertical, LI.Space.s12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .bottom) {
            if !last { Rectangle().fill(LI.Colors.borderSubtle).frame(height: 1).padding(.leading, LI.Space.s16) }
        }
    }

    private var testAlarm: some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            LIButton("Test alarm · 1 minute", icon: .alarm, variant: .secondary) {
                Task { await engine.runQuickTest() }
                dismiss()
            }
            .accessibilityHint("Arms 12 silent pulses starting in 15 seconds. End them with I'M UP.")
            MoreNote(text: "Apple Watch: the silent alarm reaches your wrist if your Watch is nearby and mirroring is on. WakeLock can't check this.")
        }
    }

    // MARK: Fixes

    private func perform(_ fix: MoreReadinessItem.Fix, item: MoreReadinessItem.ID) {
        switch fix {
        case .openBlocking: route = .blocking
        case .openHealth: route = .health
        case .openDesk: route = .desk
        case .openReminders: showReminders = true
        case .pairMac: showPair = true
        default:
            working = item
            Task {
                await D2MoreActions.perform(fix, engine: engine)
                working = nil
            }
        }
    }

    private func icon(_ id: MoreReadinessItem.ID) -> LIIcon {
        switch id {
        case .alarms: return .alarm
        case .notifications: return .info
        case .screenTime: return .shield
        case .health: return .moon
        case .liveActivities: return .timeline
        case .mac: return .desk
        }
    }

    private func tone(_ s: MoreReadinessItem.State) -> LIStatusChip.Tone {
        switch s {
        case .ok: return .success
        case .needsAction: return .warning
        case .revoked: return .critical
        case .notInUse: return .neutral
        }
    }

    private func chipIcon(_ s: MoreReadinessItem.State) -> LIIcon? {
        switch s {
        case .ok: return .check
        case .needsAction, .revoked: return .warning
        case .notInUse: return nil
        }
    }
}
