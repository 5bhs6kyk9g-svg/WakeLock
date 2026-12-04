// LI/Hold to Confirm (Figma 5:123): purpose × state.
//   End morning (I'M UP) 5 s · End early 3 s · Emergency 3 s (GLOSSARY "Holds").
// The fill grows left → right while the finger is down; a light haptic on press, a success
// haptic on completion; releasing early resets it and nothing happens. The rules are the pure,
// unit-tested `HoldToEnd` machine configured by `HoldPurpose` (Shared/Core/D2/HoldPurpose.swift).
//
// Accessibility: VoiceOver / Switch Control never hold. The element's default action and the
// named custom action (`HoldPurpose.accessibilityActionName`) open a system confirmation alert;
// only its confirm button calls `onComplete` (the EXISTING HoldToEndPill pattern). Never a pure
// gesture lock-out.
//
// Completion never claims success on its own: the pill reads "Ending…" (HoldPurpose.pendingLabel)
// until the caller reports what happened through the optional `outcome` binding (set to nil here
// when the hold completes; the caller sets .succeeded / .failed / .cancelled). Callers that pass no
// binding keep the old API and simply see "Ending…" until the pill resets.
//
// Not yet wired to the ringing alarm: the production I'M UP hold is still `HoldToEndPill` on the
// existing Home (ringing takeover). Phase "Alarm" swaps it for this component.
import SwiftUI

struct LIHoldToConfirm: View {
    let purpose: HoldPurpose
    /// Overrides the purpose's idle label ("Hold 3 s to lift restrictions").
    var label: String?
    /// Message of the accessible confirmation alert (the consequence, in one sentence).
    var confirmationMessage: String?
    /// What the caller's action did. nil while pending. Optional: omit to keep the old behaviour.
    var outcome: Binding<HoldOutcome?>?
    /// Overrides `purpose.completedLabel` once `.succeeded` is reported.
    var successLabel: String?
    let onComplete: () -> Void

    init(purpose: HoldPurpose, label: String? = nil, confirmationMessage: String? = nil,
         outcome: Binding<HoldOutcome?>? = nil, successLabel: String? = nil,
         onComplete: @escaping () -> Void) {
        self.purpose = purpose
        self.label = label
        self.confirmationMessage = confirmationMessage
        self.outcome = outcome
        self.successLabel = successLabel
        self.onComplete = onComplete
        _machine = State(initialValue: purpose.makeMachine())
    }

    @State private var machine: HoldToEnd
    @GestureState private var pressing = false
    @State private var startedCount = 0
    @State private var completedCount = 0
    @State private var confirmAccessible = false
    @State private var resetGeneration = 0
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .body) private var scaledHeight: CGFloat = 56
    private var height: CGFloat { min(max(scaledHeight, 56), 96) }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !machine.isHolding)) { context in
            let progress = machine.progress(at: context.date)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(machine.isCompleted ? LI.Colors.textPrimary : LI.Colors.surface2)
                    if !machine.isCompleted {
                        Rectangle()
                            .fill(fillColor)
                            .frame(width: geo.size.width * progress)
                    }
                    HStack(spacing: LI.Space.s12) {
                        Image(systemName: iconName)
                            .font(.body.weight(.semibold))
                            .frame(width: 24)
                            .accessibilityHidden(true)
                        Text(title(at: context.date))
                            .liFont(.headline)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: LI.Space.s8)
                        if !machine.isCompleted {
                            Text(secondsText(at: context.date))
                                .liFont(.callout)
                                .monospacedDigit()
                                .foregroundStyle(LI.Colors.textSecondary)
                                .accessibilityHidden(true)
                        }
                    }
                    .foregroundStyle(machine.isCompleted ? LI.Colors.textInverse : labelColor)
                    .padding(.horizontal, LI.Space.s20)
                }
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(borderColor, lineWidth: LI.Stroke.hairline))
            }
        }
        .frame(height: height)
        .contentShape(Capsule())
        .opacity(isEnabled || machine.isCompleted ? 1 : 0.5)
        .gesture(DragGesture(minimumDistance: 0).updating($pressing) { _, state, _ in state = true })
        .onChange(of: pressing) { _, down in
            let now = Date()
            if down {
                guard isEnabled else { return }
                if machine.press(at: now) == .started { startedCount += 1 }
            } else {
                handle(machine.release(at: now))
            }
        }
        .task(id: machine.isHolding) {
            guard machine.isHolding else { return }
            while !Task.isCancelled && machine.isHolding {
                try? await Task.sleep(for: .milliseconds(50))
                handle(machine.tick(at: Date()))
            }
        }
        .onChange(of: isEnabled) { _, on in machine.isEnabled = on }
        .onChange(of: outcome?.wrappedValue) { _, new in
            guard machine.isCompleted, let new else { return }
            // Cancelled: straight back to idle. Succeeded / failed: show it briefly, then reset.
            scheduleReset(after: new == .cancelled ? 0 : 1.5)
        }
        .sensoryFeedback(.impact(weight: .light), trigger: startedCount)
        .sensoryFeedback(.success, trigger: completedCount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label ?? purpose.label)
        .accessibilityHint(Text("Touch and hold for \(Int(purpose.seconds)) seconds, or use the \(purpose.accessibilityActionName) action."))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if isEnabled { confirmAccessible = true } }
        .accessibilityAction(named: Text(purpose.accessibilityActionName)) { if isEnabled { confirmAccessible = true } }
        .alert(purpose.confirmationTitle, isPresented: $confirmAccessible) {
            Button("Cancel", role: .cancel) {}
            Button(purpose.accessibilityActionName, role: purpose.isCritical ? .destructive : nil) {
                outcome?.wrappedValue = nil
                onComplete()
            }
        } message: {
            if let confirmationMessage { Text(confirmationMessage) }
        }
    }

    private func handle(_ event: HoldToEnd.Event) {
        guard event == .completed else { return }
        completedCount += 1
        outcome?.wrappedValue = nil
        onComplete()
        // Without an outcome binding: reset after 1.5 s as before. With one: reset once the caller
        // reports (onChange above); the long fallback only guards against a caller that never does.
        scheduleReset(after: outcome == nil ? 1.5 : 30)
    }

    private func scheduleReset(after seconds: Double) {
        resetGeneration += 1
        let generation = resetGeneration
        Task { @MainActor in
            if seconds > 0 { try? await Task.sleep(for: .seconds(seconds)) }
            guard generation == resetGeneration, machine.isCompleted else { return }
            withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { machine.reset() }
        }
    }

    private func title(at now: Date) -> String {
        if machine.isCompleted { return purpose.completionLabel(outcome: outcome?.wrappedValue, success: successLabel) }
        if machine.isHolding { return purpose.holdingLabel(secondsLeft: machine.secondsLeft(at: now)) }
        return label ?? purpose.label
    }

    private func secondsText(at now: Date) -> String {
        machine.isHolding ? "\(max(machine.secondsLeft(at: now), 1)) s" : "\(Int(purpose.seconds)) s"
    }

    private var iconName: String {
        if machine.isCompleted {
            switch outcome?.wrappedValue {
            case .succeeded: return LIIcon.check.systemName
            case .failed: return "exclamationmark.triangle.fill"
            case .cancelled, nil: return "hourglass"
            }
        }
        return purpose.isCritical ? LIIcon.emergency.systemName : LIIcon.hand.systemName
    }

    private var fillColor: Color { purpose.isCritical ? LI.Colors.critical.opacity(0.45) : LI.Colors.borderStrong }
    private var labelColor: Color { purpose.isCritical ? LI.Colors.critical : LI.Colors.textPrimary }
    private var borderColor: Color {
        if machine.isCompleted { return .clear }
        return purpose.isCritical ? LI.Colors.critical : LI.Colors.borderStrong
    }
}
