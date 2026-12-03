// "Hold to end · I'M UP" (owner change, 3 Dec 2026): replaces Slide to wake. A continuous 5 s
// press fills the pill; letting go early resets it and nothing ends. A success haptic plays at
// completion. The hold rules are the pure state machine `HoldToEnd` (Shared/Core/HoldToEnd.swift).
//
// Accessibility: VoiceOver and Switch Control users don't hold. The pill's default action and the
// custom action "End morning" call `onAccessibleEnd`, and the screen asks for an explicit
// confirmation (an alert) before ending, so the morning can't be ended by one stray double-tap.
//
// Visually distinct from Emergency disarm (HoldToConfirm: red, 3 s, behind the gear).
import SwiftUI

struct HoldToEndPill: View {
    enum Mode: Equatable {
        /// Not available yet; the caption says when it opens.
        case locked(String)
        /// Available before the alarm (ends early; the screen confirms after the hold).
        case available(String)
        /// The alarm is ringing or running: completing ends the morning.
        case ringing(String)
    }

    let mode: Mode
    /// "I'M UP" or, for a Work Lock session, "I'M HERE".
    var word = "I'M UP"
    var required: TimeInterval = HoldToEnd.defaultRequired
    let onComplete: () -> Void
    /// VoiceOver / Switch Control path: the screen shows a confirmation, then ends.
    let onAccessibleEnd: () -> Void

    init(mode: Mode, word: String = "I'M UP", required: TimeInterval = HoldToEnd.defaultRequired,
         onComplete: @escaping () -> Void, onAccessibleEnd: @escaping () -> Void) {
        self.mode = mode
        self.word = word
        self.required = required
        self.onComplete = onComplete
        self.onAccessibleEnd = onAccessibleEnd
        _machine = State(initialValue: HoldToEnd(required: required))
    }

    @State private var machine = HoldToEnd()
    @GestureState private var pressing = false
    @State private var completedCount = 0
    @State private var startedCount = 0
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .subheadline) private var scaledHeight: CGFloat = 72
    private var height: CGFloat { min(max(scaledHeight, 72), 104) }

    private var available: Bool {
        if case .locked = mode { return false }
        return true
    }

    private var isRinging: Bool {
        if case .ringing = mode { return true }
        return false
    }

    private var caption: String {
        switch mode {
        case .locked(let s), .available(let s), .ringing(let s): return s
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !machine.isHolding)) { context in
            let progress = machine.progress(at: context.date)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(available ? Color.bgElevated : Color.bgRaised)
                    Capsule()
                        .fill(Color.ember)
                        .frame(width: progress > 0 ? max(geo.size.width * progress, height) : 0)
                    Capsule().strokeBorder(available ? Color.lineStrong : Color.lineHairline, lineWidth: 1)
                    HStack(spacing: 12) {
                        Image(systemName: icon)
                            .font(.title3.weight(.medium))
                            .foregroundStyle(iconColor(progress))
                            .frame(width: 28)
                            .contentTransition(.symbolEffect(.replace))
                        Text(label(at: context.date))
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(textColor(progress))
                            .lineLimit(2)
                            .minimumScaleFactor(0.6)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, 24)
                }
            }
        }
        .frame(height: height)
        .contentShape(Capsule())
        .opacity(isEnabled || machine.isCompleted ? 1 : 0.5)
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($pressing) { _, state, _ in state = true }
        )
        .onChange(of: pressing) { _, down in
            let now = Date()
            if down {
                guard available, isEnabled else { return }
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
        .onChange(of: mode) { _, _ in
            if !machine.isCompleted { machine.reset() }
        }
        .onChange(of: isEnabled) { _, on in
            machine.isEnabled = on
        }
        .sensoryFeedback(.impact(weight: .light), trigger: startedCount)
        .sensoryFeedback(.success, trigger: completedCount)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(available ? "\(word). Hold to end" : caption)
        .accessibilityValue(Text(available ? String() : String("Not available yet")))
        .accessibilityHint(Text(available ? String("Touch and hold for 5 seconds, or use the End morning action.") : String()))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard available, isEnabled else { return }
            onAccessibleEnd()
        }
        .accessibilityAction(named: Text("End morning")) {
            guard available, isEnabled else { return }
            onAccessibleEnd()
        }
    }

    private func handle(_ event: HoldToEnd.Event) {
        switch event {
        case .completed:
            // Only while ringing is completion itself the end (haptic now). Before the alarm the
            // screen still confirms "End early?", and that path plays its haptic on success.
            if isRinging { completedCount += 1 }
            onComplete()
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1.5))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.25)) { machine.reset() }
            }
        case .cancelled, .none, .started:
            // Early release: progress is already back to zero; nothing ends.
            break
        }
    }

    private var icon: String {
        if machine.isCompleted { return "checkmark" }
        return available ? "hand.tap.fill" : "lock"
    }

    private func label(at now: Date) -> String {
        if machine.isCompleted { return isRinging ? "You're up" : "Confirm to end early" }
        if machine.isHolding { return "Keep holding · \(max(machine.secondsLeft(at: now), 1))" }
        return caption
    }

    private func textColor(_ progress: Double) -> Color {
        if !available { return .textQuaternary }
        return progress > 0.45 ? .bgBase : .textPrimary
    }

    private func iconColor(_ progress: Double) -> Color {
        if !available { return .textTertiary }
        return progress > 0.05 ? .bgBase : .ember
    }
}
