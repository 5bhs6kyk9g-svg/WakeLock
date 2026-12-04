// Direction 2 · Alarm: the ringing takeover (Figma D2 4a 54:7395; D1 S07 54:5419, S08 54:5645)
// and what follows it in the same full-screen surface (S08b after I'M UP, S06b wrist question,
// S09b paused, wake-only stopped). Tabs are hidden: the shell presents this as its takeover.
//
// Behaviour is the EXISTING ringing Home's, moved onto LI components (no engine change):
//  - "Hold to end · I'M UP" is LIHoldToConfirm(.endMorning): the pure HoldToEnd machine, 5 s,
//    continuous press, early release resets. Completion runs the same `holdCompleted` logic as
//    HomeView (an "End this morning early?" confirmation in the hour before; otherwise I'M UP),
//    and the same `endMorning` (engine.imUp(), result captured before the press, U9).
//  - VoiceOver / Switch Control: the hold's "End morning" action → system confirmation → same path.
//  - Work Lock reads "I'M HERE". A Desk Lock session shows the existing DeskEndPanel (scan / code /
//    its own Emergency override); when only Desk Lock rings there is no hold.
//  - Emergency is visible at all times (A3) and opens D2EmergencyHubView (scope per
//    UIFlags.wakeOnlyEmergency). After a failed I'M UP a critical notice points to it.
//  - The Desk Lock presence poll and pairing confirmation run here, as on HomeView.
// Engine APIs called: isMorningRunning, activePhoneOccurrence, activeDesk, untrackedRinging,
// isWakeWindowOpen, pulseInfo (via AlarmPulse, same arithmetic), imUp(), deskPollLoop(),
// confirmPendingPairing(), lastNightBedtime(now:), HomeView.earlyMessage(engine:now:) (existing copy).
import SwiftUI

struct D2AlarmTakeoverView: View {
    /// "Back to Today": the shell releases its takeover latch. Only offered once nothing rings.
    let onBackToToday: () -> Void
    /// Routes to the bedtime blocking emergency unlock (sleep area). nil hides that exit.
    var openBedtimeUnlock: (() -> Void)?
    /// Opens the existing Readiness sheet / screen.
    var openReadiness: (() -> Void)?

    /// Tells the shell while I'M UP is ending or a result screen is up, so a Desk Lock session
    /// that overlaps the wake alarm doesn't replace this view before the result is shown (m5).
    var onHoldingResult: ((Bool) -> Void)?

    init(onBackToToday: @escaping () -> Void, openBedtimeUnlock: (() -> Void)? = nil, openReadiness: (() -> Void)? = nil,
         onHoldingResult: ((Bool) -> Void)? = nil) {
        self.onBackToToday = onBackToToday
        self.openBedtimeUnlock = openBedtimeUnlock
        self.openReadiness = openReadiness
        self.onHoldingResult = onHoldingResult
    }

    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    enum Post: Equatable {
        case after(D2WakeResult)
        case wristQuestion
        case paused
        case wakeStopped(wasTest: Bool)
    }

    private struct RunKey: Equatable {
        var running: Bool
        var isTest: Bool
    }

    @State private var post: Post?
    @State private var lastWasTest = false
    @State private var ending = false
    @State private var imUpFailedAt: Date?
    @State private var failureCount = 0
    @State private var confirmEarly = false
    @State private var earlyMessage = ""
    @State private var showEmergency = false
    @State private var showConsent = false
    /// What the last I'M UP hold did (LIHoldToConfirm shows "Ending…" until this is set).
    @State private var holdOutcome: HoldOutcome?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let running = engine.isMorningRunning(now: now)
            let isTest = running && (engine.activePhoneOccurrence(now: now)?.isTest ?? false)
            // Wake and Desk Lock overlap: once I'M UP has ended the phone alarm, only the Desk
            // session runs. Show the wake result first; its button continues to the Desk session.
            let phoneDone = engine.activePhoneOccurrence(now: now) == nil && !engine.untrackedRinging
            let showRinging = ending || (running && !(post != nil && phoneDone))
            ZStack {
                if showRinging {
                    ringing(now: now)
                        .transition(.opacity)
                } else if let post {
                    postView(post)
                        .transition(.opacity)
                } else {
                    D2AlarmEndedView(onDone: onBackToToday)
                        .transition(.opacity)
                }
            }
            .animation(LI.Motion.animation(LI.Motion.standard, reduceMotion: reduceMotion), value: showRinging)
            .onChange(of: RunKey(running: running, isTest: isTest), initial: true) { old, new in
                if new.running && !old.running {
                    // A new sequence started: nothing should cover it (Emergency stays reachable).
                    post = nil
                    showConsent = false
                    imUpFailedAt = nil
                }
                if new.running { lastWasTest = new.isTest }
                if old.running && !new.running && lastWasTest && post == nil {
                    // A test ended (I'M UP, ran out, or stopped elsewhere): ask the wrist question.
                    post = .wristQuestion
                }
            }
        }
        .liScreen()
        .preferredColorScheme(.dark)
        // v1.2 Desk Lock: the LAN presence poll and pairing confirmation (as on HomeView; the shell
        // suspends its own loop while the takeover is shown).
        .task { await engine.deskPollLoop() }
        .alert("Pair with \(engine.pendingPairing?.macName ?? "this Mac")?",
               isPresented: Binding(get: { engine.pendingPairing != nil }, set: { if !$0 { engine.pendingPairing = nil } })) {
            Button("Pair") { engine.confirmPendingPairing() }
            Button("Cancel", role: .cancel) { engine.pendingPairing = nil }
        } message: {
            Text("Its codes will be able to end your Desk Lock sessions. Only pair your own Mac.")
        }
        .alert("End this morning early?", isPresented: $confirmEarly) {
            Button("Cancel", role: .cancel) { holdOutcome = .cancelled }
            Button("End early") { endMorning() }
        } message: {
            Text(earlyMessage)
        }
        .sheet(isPresented: $showEmergency) {
            D2EmergencyHubView(onOutcome: { result in
                showEmergency = false
                imUpFailedAt = nil
                switch result {
                case .paused: post = .paused
                case .wakeStopped: post = .wakeStopped(wasTest: lastWasTest)
                }
            }, openBedtimeUnlock: openBedtimeUnlock, close: { showEmergency = false })
        }
        .sheet(isPresented: $showConsent) {
            D2AudibleConsentView(source: .settings) { showConsent = false }
        }
        .sensoryFeedback(.error, trigger: failureCount)
        .onChange(of: ending || post != nil, initial: true) { _, holding in onHoldingResult?(holding) }
    }

    /// The result screens' button: "Continue to Desk Lock" when the shell will show the Desk
    /// session next, otherwise "Back to Today".
    private var doneTitle: String {
        D2EngineAdapter.deskTakeoverApplies(engine, now: Date()) ? "Continue to Desk Lock" : "Back to Today"
    }

    // MARK: Ringing (4a / S07 / S08)

    @ViewBuilder
    private func ringing(now: Date) -> some View {
        let s = AlarmRingingResolver.resolve(D2AlarmAdapter.ringingInputs(engine, now: now))
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s20) {
                topRow(s)
                VStack(alignment: .leading, spacing: LI.Space.s8) {
                    Text(s.clock)
                        .liFont(.numeralsXL)
                        .foregroundStyle(LI.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                    Text(s.statusLine).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                }
                .accessibilityElement(children: .combine)
                .accessibilityLabel("\(s.clock). \(s.statusLine)")
                if let pulse = s.pulse {
                    VStack(alignment: .leading, spacing: LI.Space.s8) {
                        D2PulseComb(fraction: pulse.fraction)
                        HStack {
                            Text(s.startLabel ?? "").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                            Spacer()
                            Text(s.nextPulseLine ?? "").liFont(.caption).foregroundStyle(LI.Colors.textPrimary).monospacedDigit()
                            Spacer()
                            Text(s.endLabel ?? "").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        }
                        .accessibilityHidden(true)
                        if let line = s.pulseLine {
                            Text(line).liFont(.caption).foregroundStyle(LI.Colors.textSecondary).monospacedDigit()
                        }
                    }
                }
                VStack(alignment: .leading, spacing: LI.Space.s8) {
                    Text(s.headline).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                    Text(s.detail).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text(s.sequenceCopy).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let at = imUpFailedAt, Date().timeIntervalSince(at) < 3600, s.holdWord != nil {
                    D2Notice(tone: .critical, title: "\(s.holdWord ?? "I'M UP") didn't end it",
                             text: "Hold again. If it still rings, use Emergency.",
                             actionTitle: "Emergency", action: { showEmergency = true })
                }
                if s.allowsLastNight { lastNight(now: now) }
                if let notice = s.deskNotice {
                    D2Notice(tone: .info, title: nil, text: notice)
                }
                if s.showsDeskPanel {
                    // Existing Desk Lock end panel: scan / type the Mac code, or its own Emergency override.
                    DeskEndPanel(now: now)
                }
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) { holdArea(s) }
    }

    private func topRow(_ s: AlarmRingingState) -> some View {
        HStack(alignment: .center, spacing: LI.Space.s8) {
            Text(s.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                .lineLimit(2)
            Spacer(minLength: LI.Space.s8)
            LITextButton("Emergency", icon: .emergency, tone: .critical) { showEmergency = true }
                .accessibilityHint("Shows what Emergency stops, then asks you to hold for 3 seconds.")
        }
        .frame(minHeight: LI.Space.hit)
        .padding(.top, LI.Space.s8)
    }

    @ViewBuilder
    private func holdArea(_ s: AlarmRingingState) -> some View {
        VStack(spacing: LI.Space.s8) {
            if let label = s.holdLabel {
                LIHoldToConfirm(purpose: .endMorning, label: label,
                                confirmationMessage: "This ends this morning's pulses. Later mornings stay locked in.",
                                outcome: $holdOutcome) {
                    holdCompleted()
                }
                .disabled(ending)
                Text(AlarmCopy.holdCaption).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            if let next = s.nextLine {
                Text(next).liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(.horizontal, LI.Space.s20)
        .padding(.top, LI.Space.s12)
        .padding(.bottom, LI.Space.s8)
        .frame(maxWidth: .infinity)
        .background(LI.Colors.bg)
    }

    /// "Last night · from Health": Apple Health only, never a guess (as LastNightCard).
    @ViewBuilder
    private func lastNight(now: Date) -> some View {
        if let r = engine.lastNightBedtime(now: now), r.method == .health,
           r.outcome == .atDesk || r.outcome == .missed, let asleep = r.endedAt {
            D2Card {
                Text("Last night · from Health").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                Text("Asleep by \(D2Format.time(asleep, calendar: D2AlarmAdapter.calendar, style: D2AlarmAdapter.style))")
                    .liFont(.body).foregroundStyle(LI.Colors.textPrimary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: After

    @ViewBuilder
    private func postView(_ p: Post) -> some View {
        switch p {
        case .after(let result):
            D2AfterImUpView(result: result, onDone: finish, openReadiness: openReadiness, doneTitle: doneTitle)
        case .wristQuestion:
            D2WristQuestionView(onDone: finish,
                                openConsent: UIFlags.audibleFallbackConsent ? { showConsent = true } : nil)
        case .paused:
            D2AlarmPausedView(onBack: finish)
        case .wakeStopped(let wasTest):
            D2WakeStoppedView(wasTest: wasTest, onDone: finish, openReadiness: openReadiness, doneTitle: doneTitle)
        }
    }

    private func finish() {
        post = nil
        lastWasTest = false
        onBackToToday()
    }

    // MARK: Ending (same logic as HomeView.holdCompleted / endMorning)

    private func holdCompleted() {
        let now = Date()
        // The quick test ends without the "end this morning early?" question.
        if engine.isWakeWindowOpen(now: now), engine.activePhoneOccurrence(now: now)?.isTest != true {
            earlyMessage = HomeView.earlyMessage(engine: engine, now: now)
            confirmEarly = true
        } else {
            endMorning()
        }
    }

    private func endMorning() {
        guard !ending else { holdOutcome = .cancelled; return }
        ending = true
        let now = Date()
        // Captured before the press: "You're up" only for a morning that really existed (U9).
        let active = engine.activePhoneOccurrence(now: now)
        let pulses = active.map { engine.pulseInfo(for: $0, now: now).index } ?? 0
        let early = active.map { now < $0.start } ?? false
        let isTest = active?.isTest ?? false
        let start = active?.start
        Task { @MainActor in
            // Returns as soon as the removal is verified; the next mornings are armed after.
            let ok = await engine.imUp()
            if ok {
                imUpFailedAt = nil
                if active != nil && !isTest {
                    engine.banner = nil
                    post = .after(D2WakeResult(endedAt: Date(), start: start, pulses: pulses, early: early))
                } else if isTest {
                    lastWasTest = true
                    post = .wristQuestion
                }
            } else {
                failureCount += 1
                imUpFailedAt = Date()
            }
            holdOutcome = ok ? .succeeded : .failed
            ending = false
        }
    }
}
