// The pinned bottom actions for every step. Each exit that leaves something undone says so on the
// screen above it (or in a confirmation) before it happens.
import SwiftUI

extension D2OnboardingView {
    @ViewBuilder
    var footer: some View {
        switch step {
        case .welcome:
            LIButton("Begin") { next() }
        case .choose, .audibleConsent, .paywall:
            EmptyView()
        case .goal, .distraction, .sleepTarget, .workStart, .answers, .distractingApps, .creator, .strictness:
            LIButton("Continue") { next() }
        case .wakeTime:
            VStack(spacing: LI.Space.s4) {
                LIButton("Continue") { continueFromWakeTime() }
                    .disabled(wakeInvalid)
                if wakeInvalid {
                    Text("Choose at least one day.")
                        .liFont(.caption)
                        .foregroundStyle(LI.Colors.textSecondary)
                }
            }
        case .dayReveal:
            VStack(spacing: LI.Space.s8) {
                LIButton("Lock in this day", icon: .lock) {
                    commitIfDue(at: .afterDayReveal)
                    next()
                }
                LIButton("Change a time", variant: .ghost) { go(.wakeTime) }
            }
        case .contract:
            VStack(spacing: LI.Space.s8) {
                LIButton("Sign and commit") { next() }
                    .disabled(!contractSigned)
                LIButton("Continue without signing", variant: .ghost) { next() }
            }
        case .permissions:
            if engine.authorization == .notDetermined {
                LIButton("Allow Alarms", isLoading: busy, loadingTitle: "Waiting for iOS…") {
                    allowAlarms(thenContinue: true)
                }
            } else {
                LIButton("Continue") { next() }
                    .disabled(busy)
            }
        case .test:
            testFooter
        case .readiness:
            LIButton("Continue") { next() }
        case .done:
            VStack(spacing: LI.Space.s8) {
                LIButton("Go to Today") { finish(.today) }
                if path == .fast {
                    LIButton("Design the rest of my day", variant: .ghost) { finish(.plan) }
                }
            }
        }
    }

    private var testFooter: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let phase = effectiveTestPhase(now: context.date)
            VStack(spacing: LI.Space.s8) {
                switch phase {
                case .running:
                    if testOccurrence(now: context.date) != nil {
                        HoldToEndPill(mode: .ringing("Hold to end · I'M UP"),
                                      onComplete: { endTest(fromButton: true) },
                                      onAccessibleEnd: { confirmTestEnd = true })
                            .disabled(ending)
                    } else {
                        // Armed moments ago; the occurrence appears on the next refresh.
                        LIButton("Starting…", isLoading: true, loadingTitle: "Starting…") {}
                    }
                case .ended:
                    LIButton(OnboardingCopy.wristYes) { confirmWrist() }
                    LIButton(OnboardingCopy.wristRunAgain, variant: .secondary) { startTest() }
                        .disabled(busy)
                    LIButton(OnboardingCopy.wristNotNow, variant: .ghost) { next() }
                case .confirmed:
                    LIButton("Continue") { next() }
                case .idle, .failed:
                    LIButton(phase == .failed ? "Try again" : "Start test", isLoading: busy, loadingTitle: "Arming test…") {
                        startTest()
                    }
                    LIButton("Skip test", variant: .ghost) { next() }
                        .disabled(busy)
                }
            }
        }
        .alert("End the test alarm?", isPresented: $confirmTestEnd) {
            Button("Keep it running", role: .cancel) {}
            Button("End test") { endTest(fromButton: false) }
        } message: {
            Text("Each morning you'll end the real alarm the same way.")
        }
    }
}
