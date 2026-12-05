// Direction 2 · Alarm: the Emergency hub (ARCHITECTURE A3). Figma: D1 S09a 54:5873 (current
// engine), S09a′ 69:3797 (wake-only), 09c 69:3860 (another commitment keeps its own exit); D2 4a
// "Emergency" entry and 4c 54:7516 (consequence sheet layout).
//
// Tap Emergency → this sheet opens on the consequence of the DEFAULT action → 3 s hold
// (LIHoldToConfirm(.emergency), the HoldToEnd machine) → the existing engine call → logged override.
//  - UIFlags.wakeOnlyEmergency ON:  default "Stop this wake alarm" = emergencyDisarm(scope: .currentWakeAlarm)
//    (only when a wake alarm really rings or runs), plus the separate, explicit
//    "Turn off future alarms" = emergencyDisarm(scope: .allFuture).
//  - OFF (today): "Emergency disarm" = emergencyDisarm(), exactly as v1.2, with honest copy.
//  - Desk Lock keeps its own Emergency override (existing OverrideSheet, 3 s hold since 5 Dec 2026); bedtime blocking
//    keeps its own emergency unlock (routed to the sleep area through `openBedtimeUnlock`).
// VoiceOver / Switch Control: the hold's named action opens a system confirmation with the consequence.
import SwiftUI

struct D2EmergencyHubView: View {
    /// Called once the engine call has returned (the sheet should close; the presenter shows the result).
    let onOutcome: (EmergencyResult) -> Void
    /// Routes to the bedtime blocking emergency unlock (sleep area). nil hides that exit.
    var openBedtimeUnlock: (() -> Void)?
    /// "Back to the alarm" / Cancel.
    let close: () -> Void

    @EnvironmentObject private var engine: AlarmEngine
    @State private var selected: EmergencyAction?
    @State private var resolved = false
    @State private var working = false
    @State private var showDeskOverride = false
    /// What the emergency hold's engine call did ("Ending…" until it returns).
    @State private var holdOutcome: HoldOutcome?

    init(onOutcome: @escaping (EmergencyResult) -> Void, openBedtimeUnlock: (() -> Void)? = nil, close: @escaping () -> Void) {
        self.onOutcome = onOutcome
        self.openBedtimeUnlock = openBedtimeUnlock
        self.close = close
    }

    private var state: EmergencyHubState {
        EmergencyHubResolver.resolve(D2AlarmAdapter.hubInputs(engine, now: Date()))
    }

    var body: some View {
        let s = state
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: LI.Space.s16) {
                    if let a = selected {
                        consequence(a, state: s)
                    } else {
                        hub(s)
                    }
                    if !s.otherExits.isEmpty {
                        otherExits(s.otherExits)
                    }
                }
                .padding(.horizontal, LI.Space.margin)
                .padding(.bottom, LI.Space.s24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) { footer(s) }
        .liSheetPresentation()
        .interactiveDismissDisabled(working)
        .onAppear {
            guard !resolved else { return }
            resolved = true
            selected = s.defaultAction
        }
        .sheet(isPresented: $showDeskOverride) { OverrideSheet() }
    }

    private var header: some View {
        HStack {
            Button("Cancel", action: close)
                .liFont(.body)
                .foregroundStyle(LI.Colors.textSecondary)
                .frame(minWidth: LI.Space.hit, minHeight: LI.Space.hit, alignment: .leading)
                .disabled(working)
            Spacer()
            Text("Emergency").liFont(.headline).foregroundStyle(LI.Colors.textPrimary).accessibilityAddTraits(.isHeader)
            Spacer()
            Color.clear.frame(width: LI.Space.hit, height: LI.Space.hit)
        }
        .padding(.horizontal, LI.Space.s16)
        .padding(.top, LI.Space.s12)
        .padding(.bottom, LI.Space.s8)
    }

    // MARK: Consequence (A3.2)

    @ViewBuilder
    private func consequence(_ a: EmergencyAction, state s: EmergencyHubState) -> some View {
        Text(a.consequence)
            .liFont(.body)
            .foregroundStyle(LI.Colors.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
        Text(s.safetyLine)
            .liFont(.callout)
            .foregroundStyle(LI.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        Text(a.recordLine)
            .liFont(.caption)
            .foregroundStyle(LI.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        LIHoldToConfirm(purpose: .emergency, label: a.holdLabel, confirmationMessage: a.accessibleConfirmation,
                        outcome: $holdOutcome,
                        successLabel: a.kind.pausesArming ? "Arming paused" : "Wake alarm stopped") {
            perform(a)
        }
        .disabled(working)
        .id(a.id)   // a fresh hold for each action
        if working {
            HStack(spacing: LI.Space.s8) {
                ProgressView().tint(LI.Colors.textSecondary)
                Text("Stopping alarms…").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        ForEach(s.actions.filter { $0.kind != a.kind }) { other in
            LIButton(other.kind == .stopWakeAlarm ? "Stop only this wake alarm instead" : "\(other.title) instead…",
                     variant: .ghost) { selected = other }
                .disabled(working)
                .accessibilityHint(other.summary)
        }
    }

    // MARK: Hub (no default action, e.g. nothing ringing with the flag ON)

    @ViewBuilder
    private func hub(_ s: EmergencyHubState) -> some View {
        Text(s.safetyLine)
            .liFont(.callout)
            .foregroundStyle(LI.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        if let note = s.note {
            D2Notice(tone: .info, title: nil, text: note)
        }
        ForEach(s.actions) { a in
            VStack(alignment: .leading, spacing: LI.Space.s8) {
                LIButton(a.title, icon: .emergency, variant: a.isDefault ? .destructive : .secondary) { selected = a }
                Text(a.summary).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Other restrictions keep their own exits

    private func otherExits(_ exits: [EmergencyOtherExit]) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            D2SectionLabel("Other commitments")
            ForEach(exits) { e in
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    LIButton(e.title, icon: e.kind == .deskOverride ? .desk : .moon, variant: .secondary) { open(e) }
                        .disabled(working || (e.kind == .bedtimeUnlock && openBedtimeUnlock == nil))
                    Text(e.detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.top, LI.Space.s8)
    }

    private func footer(_ s: EmergencyHubState) -> some View {
        LIButton(engine.isMorningRunning(now: Date()) ? "Back to the alarm" : "Close", variant: .ghost, action: close)
            .disabled(working)
            .padding(.horizontal, LI.Space.s20)
            .padding(.bottom, LI.Space.s8)
            .background(LI.Colors.surface1)
    }

    // MARK: Actions (existing engine APIs only)

    private func open(_ e: EmergencyOtherExit) {
        switch e.kind {
        case .deskOverride:
            showDeskOverride = true
        case .bedtimeUnlock:
            guard let openBedtimeUnlock else { return }
            close()
            openBedtimeUnlock()
        }
    }

    private func perform(_ a: EmergencyAction) {
        guard !working else { holdOutcome = .cancelled; return }
        // Belt and braces: the wake-only scope is never called with its flag OFF.
        if a.kind == .stopWakeAlarm && !UIFlags.wakeOnlyEmergency { holdOutcome = .cancelled; return }
        working = true
        Task { @MainActor in
            switch a.kind {
            case .emergencyDisarm:
                await engine.emergencyDisarm()                              // v1.2: .allFuture, unchanged
            case .turnOffFutureAlarms:
                await engine.emergencyDisarm(scope: .allFuture)
            case .stopWakeAlarm:
                await engine.emergencyDisarm(scope: .currentWakeAlarm)      // UIFlags.wakeOnlyEmergency only
            }
            working = false
            // Arming is always paused after .allFuture; the wake-only stop succeeded only if no
            // wake alarm is left ringing or running (the engine's banner carries any survivors).
            holdOutcome = a.kind.pausesArming || !D2AlarmAdapter.wakeAlarmStoppable(engine, now: Date()) ? .succeeded : .failed
            onOutcome(a.kind.pausesArming ? .paused : .wakeStopped)
        }
    }
}
