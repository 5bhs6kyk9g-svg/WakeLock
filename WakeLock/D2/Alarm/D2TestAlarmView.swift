// Direction 2 · Alarm: the test alarm and the wrist question (D1 S06b 68:7031).
//  - D2TestAlarmView: explains the test, then starts the EXISTING quick test (`runQuickTest()`:
//    12 silent pulses 5 s apart, starting in 15 s). The ringing takeover then appears; holding
//    I'M UP ends the test, and the takeover asks the question below.
//  - D2WristQuestionView: "It reached my Watch" → `confirmWristDelivery(source: .quickTest)`
//    (USER-CONFIRMED evidence: WakeLock can't observe Watch delivery and never claims it).
//    "It didn't" → troubleshooting; an earlier confirmation is CLEARED with
//    `clearWristConfirmation()` (owner decision, approved 5 Dec 2026), and the notice says what
//    that changes (`WristTestCopy.didNotNotice`): with a sound backup allowed earlier, alarms now
//    play sound after 5 minutes; without it they stay silent and the person is asked to test
//    again. Sound is never turned on here. The consent step is offered (never asked before) when
//    `UIFlags.audibleFallbackConsent` is ON.
import SwiftUI

struct D2TestAlarmView: View {
    let close: () -> Void
    @EnvironmentObject private var engine: AlarmEngine
    @State private var starting = false

    var body: some View {
        let next = engine.nextOccurrence(now: Date())?.start
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: LI.Space.s20) {
                    HStack(spacing: LI.Space.s8) {
                        Image(systemName: LIIcon.alarm.systemName).foregroundStyle(LI.Colors.textSecondary).accessibilityHidden(true)
                        Text(WristTestCopy.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    }
                    .padding(.top, LI.Space.s32)
                    Text(WristTestCopy.title).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(WristTestCopy.body(nextAlarm: next, calendar: D2AlarmAdapter.calendar, style: D2AlarmAdapter.style))
                        .liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    D2Notice(tone: .info, title: WristTestCopy.question, text: WristTestCopy.questionDetail)
                    Text(WristTestCopy.honesty).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(WristTestCopy.status(engine.wristStatus, calendar: D2AlarmAdapter.calendar))
                        .liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                }
                .padding(.horizontal, LI.Space.margin)
                .padding(.bottom, LI.Space.s24)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: LI.Space.s8) {
                LIButton(WristTestCopy.startTitle, icon: .watch, variant: .primary, isLoading: starting,
                         loadingTitle: "Arming test…") { start() }
                    .disabled(starting || engine.isMorningRunning(now: Date()))
                Text(WristTestCopy.startNote).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                LITextButton(WristTestCopy.close, action: close)
            }
            .padding(.horizontal, LI.Space.s20)
            .padding(.bottom, LI.Space.s8)
            .background(LI.Colors.surface1)
        }
        .liSheetPresentation()
    }

    private func start() {
        guard !starting else { return }
        starting = true
        Task { @MainActor in
            // The existing quick test (silent, 12 pulses). The shell's takeover takes over when it rings.
            await engine.runQuickTest()
            starting = false
        }
    }
}

struct D2WristQuestionView: View {
    /// Done / Close: back to Today.
    let onDone: () -> Void
    /// Opens the audible-fallback consent step (only offered when UIFlags.audibleFallbackConsent).
    var openConsent: (() -> Void)?

    @EnvironmentObject private var engine: AlarmEngine
    @State private var answer: Answer?
    @State private var confirmedCount = 0
    /// Captured when "It didn't" is tapped: whether a confirmation was cleared, and the consent then.
    @State private var clearedConfirmation = false
    @State private var consentAtAnswer: AudibleFallbackConsentState = .notAsked

    enum Answer { case reached, didNot }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s20) {
                Text("Test alarm · ended").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    .padding(.top, LI.Space.s32)
                Text(WristTestCopy.question).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(WristTestCopy.questionDetail).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                Text(WristTestCopy.honesty).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                switch answer {
                case .reached?:
                    D2Notice(tone: .info, title: "Confirmed by you", text: WristTestCopy.reachedResult)
                case .didNot?:
                    let notice = WristTestCopy.didNotNotice(clearedConfirmation: clearedConfirmation, consent: consentAtAnswer)
                    D2Notice(tone: .warning, title: notice.title, text: notice.text,
                             actionTitle: consentOffered ? "Add a sound backup" : nil,
                             action: consentOffered ? openConsent : nil)
                case nil:
                    EmptyView()
                }
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: LI.Space.s8) {
                if answer == nil {
                    LIButton(WristTestCopy.reached, variant: .primary) { reached() }
                    LIButton(WristTestCopy.didNot, icon: .warning, variant: .secondary) { didNot() }
                }
                LITextButton(answer == nil ? WristTestCopy.close : "Back to Today", action: onDone)
            }
            .padding(.horizontal, LI.Space.s20)
            .padding(.bottom, LI.Space.s8)
            .background(LI.Colors.bg)
        }
        .sensoryFeedback(.success, trigger: confirmedCount)
        .liScreen()
    }

    private var consentOffered: Bool {
        UIFlags.audibleFallbackConsent && openConsent != nil
            && AudibleFallbackConsent.state(of: engine.audibleFallbackConsent) == .notAsked
    }

    private func reached() {
        // The person's own statement; recorded as such (dated, iOS version, 30-day validity).
        engine.confirmWristDelivery(source: .quickTest)
        confirmedCount += 1
        answer = .reached
    }

    private func didNot() {
        consentAtAnswer = AudibleFallbackConsent.state(of: engine.audibleFallbackConsent)
        clearedConfirmation = engine.wristStatus.isConfirmed || engine.wristConfirmation != nil
        if clearedConfirmation { engine.clearWristConfirmation() }
        answer = .didNot
    }
}
