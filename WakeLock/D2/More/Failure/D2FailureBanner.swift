// Direction 2 · failure banners (D1 F1–F6 55:4138 … 55:4539, SE check 55:4823). One banner, one
// fix, driven by real state (MoreFailures, pure and tested):
//   F1 Alarms permission off · F2 Screen Time access removed · F3 Reminders only (pre-approval)
//   F4 Mac unreachable (started Desk Lock) · F5 Alarm not armed · F6 Time zone changed
//
// Presentation: inline, at the top of Today above the hero (the hero shrinks; no modal). Use
// `D2FailureBannerSlot` which reads the engine and shows the most urgent banner only. Colour is
// never the only signal: icon + words + position. Warning/critical colour only for F1/F2/F4/F5.
import SwiftUI

struct D2FailureBanner: View {
    let banner: MoreFailureBanner
    let perform: () -> Void
    var isWorking = false

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            HStack(alignment: .firstTextBaseline, spacing: LI.Space.s12) {
                Image(systemName: icon.systemName)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(tint)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    Text(banner.title)
                        .liFont(.headline)
                        .foregroundStyle(LI.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(banner.detail)
                        .liFont(.callout)
                        .foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(banner.accessibilityLabel)
            LIButton(banner.action.title, variant: banner.tone == .info ? .secondary : .primary,
                     isLoading: isWorking, fullWidth: true, action: perform)
        }
        .padding(LI.Space.s16)
        .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
            .strokeBorder(tint, lineWidth: LI.Stroke.hairline))
        .accessibilityElement(children: .contain)
    }

    private var icon: LIIcon {
        switch banner.kind {
        case .alarmsPermissionOff, .alarmNotArmed: return .alarm
        case .screenTimeRevoked, .remindersOnly: return .shield
        case .macUnreachable: return .desk
        case .timeZoneChanged: return .calendar
        }
    }

    private var tint: Color {
        switch banner.tone {
        case .critical: return LI.Colors.critical
        case .warning: return LI.Colors.warning
        case .info: return LI.Colors.borderStrong
        }
    }

    private var fill: Color {
        switch banner.tone {
        case .critical: return LI.Colors.criticalMuted
        case .warning: return LI.Colors.warningMuted
        case .info: return LI.Colors.surface1
        }
    }
}

/// Reads the engine and shows the most urgent failure (or nothing). Put it at the top of Today.
///  - `openReadiness`: push/present D2ReadinessListView (F3).
/// "Enter code" (F4) opens the D2 code sheet itself; "Keep local time" (F6) stores the
/// acknowledgement. On first run the current time zone is stored silently (no banner).
struct D2FailureBannerSlot: View {
    let now: Date
    let openReadiness: () -> Void
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    @AppStorage(MoreFailures.acknowledgedTimeZoneKey) private var acknowledgedZone = ""
    @State private var typingCode = false
    @State private var working = false

    var body: some View {
        let inputs = D2EngineAdapter.failureInputs(engine, now: now,
                                                   acknowledgedTimeZone: acknowledgedZone.isEmpty ? nil : acknowledgedZone)
        Group {
            if let banner = MoreFailures.banners(inputs).first {
                D2FailureBanner(banner: banner, perform: { act(banner.action) },
                                isWorking: working && banner.action == .armNow)
                    .transition(.opacity)
            }
        }
        .onAppear {
            if acknowledgedZone.isEmpty { acknowledgedZone = TimeZone.autoupdatingCurrent.identifier }
        }
        .sheet(isPresented: $typingCode) { D2DeskScannerSheet(startTyping: true) }
    }

    private func act(_ action: MoreFailureAction) {
        if action == .armNow {
            working = true
            Task {
                await engine.reconcile(reason: "D2 banner: Arm now")
                working = false
            }
            return
        }
        D2MoreActions.perform(action, engine: engine,
                              openReadiness: openReadiness,
                              enterDeskCode: { typingCode = true },
                              acknowledgeTimeZone: { acknowledgedZone = TimeZone.autoupdatingCurrent.identifier })
    }
}
