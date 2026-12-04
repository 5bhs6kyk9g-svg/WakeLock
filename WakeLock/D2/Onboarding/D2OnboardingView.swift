// Direction 2 first-run setup (Figma page 05 section 51:1215 + page 06 6a 55:5018 / 6b 55:5100),
// replacing the v1.2 OnboardingView behind `UIFlags.direction2` WITHOUT losing what it does:
//  - AlarmKit authorization (real iOS prompt; denied → warning + Open Settings), notifications;
//    Screen Time and Health on the full path where the build supports them;
//  - the first alarm, a real schedule saved through `engine.upsert` (same rules as the editor);
//  - the engine's real quick test (`runQuickTest`), ended with the same "Hold to end · I'M UP"
//    pill as Home, then the Watch question ("Yes, I felt it" records the person's own
//    confirmation via `confirmWristDelivery(source: .onboardingTest)`);
//  - the Watch settings checklist (v1.2 page 06) as a sheet from the test step;
//  - every step skippable, with the consequence stated first;
//  - `@AppStorage("onboarded")` set at the end, exactly like v1.2.
// New: fast vs full path, the generated day on the dial, the contract, readiness, the paywall
// (only when `SubscriptionStore.isActive`; never sells another subscription to a subscriber),
// the audible-fallback consent step (flagged, provided by the Alarm area via a closure) and the
// daily philosophy intro (ON by default, one switch to turn it off).
//
// Pure logic: Shared/Core/D2/OnboardingFlow.swift, OnboardingPaywall.swift (tested).
import SwiftUI
import UIKit
import StoreKit

/// Presents the Alarm area's audible-fallback consent view (DECISIONS #12). The view records the
/// decision itself (`engine.recordAudibleFallbackConsent(granted:source: .onboarding)`) and calls
/// `onDone` once the person has answered (or chose to decide later).
typealias D2AudibleConsentProvider = (_ onDone: @escaping () -> Void) -> AnyView

/// Where the person lands when setup ends.
enum D2OnboardingExit: Equatable {
    case today
    /// A4 "Design the rest of my day".
    case plan
}

/// Onboarding switches. `exitOffer` reads `UIFlags.exitOffer` (OFF).
enum D2OnboardingFlags {
    /// PW-X exit offer, shown once on paywall dismissal. OFF: pricing deferred (DECISIONS #9).
    static var exitOffer: Bool { UIFlags.exitOffer }
    /// DEBUG only: launch with `-WakeLockD2PaywallPreview YES` to walk through the paywall with
    /// reference prices while subscriptions are off. Nothing can be bought in preview.
    static var paywallPreview: Bool {
        #if DEBUG
        return UserDefaults.standard.bool(forKey: "WakeLockD2PaywallPreview")
        #else
        return false
        #endif
    }
}

struct D2OnboardingView: View {
    @EnvironmentObject var engine: AlarmEngine
    @EnvironmentObject var subscriptions: SubscriptionStore
    @AppStorage("onboarded") var onboarded = false
    @AppStorage(PhilosophyLibrary.enabledKey) var philosophyOn = PhilosophyLibrary.defaultEnabled
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Environment(\.dynamicTypeSize) var dynamicTypeSize
    @Environment(\.openURL) var openURL

    /// Nil, or `UIFlags.audibleFallbackConsent` OFF → the consent step is skipped.
    var audibleConsent: D2AudibleConsentProvider?
    /// Called after `onboarded` is set (e.g. to switch the shell to the Plan tab).
    var onFinish: ((D2OnboardingExit) -> Void)?

    init(audibleConsent: D2AudibleConsentProvider? = nil, onFinish: ((D2OnboardingExit) -> Void)? = nil) {
        self.audibleConsent = audibleConsent
        self.onFinish = onFinish
    }

    // Flow
    @State var step: OnboardingStep = .welcome
    @State var path: OnboardingPath = .fast
    /// Features frozen when the path is chosen, so the step list can't shift under the person
    /// (e.g. the consent step disappearing once answered, or the paywall once subscribed).
    @State var frozen: OnboardingFeatures?
    @State var answers = OnboardingAnswers()
    @State var repeatMode: RepeatChoice = .weekdays
    @State var forward = true
    @State var busy = false
    @State var confirmSkip = false

    // Writes
    @State var wakeID: UUID?
    @State var deskID: UUID?
    /// The alarm was saved armed (false after a closed paywall, nil before any save).
    @State var savedArmed: Bool?
    @State var contractSigned = false

    // Test
    @State var testPhase: OnboardingTestPhase = .idle
    @State var testArmedAt: Date?
    @State var ending = false
    @State var confirmTestEnd = false
    @State var showWatchChecklist = false
    @State var testHaptic = 0

    // Paywall
    @State var selectedPlan: SubscriptionPlan = .annual
    @State var exitOffer: Product?
    @State var showExitOffer = false

    // Full path
    @State var pickingApps = false

    var features: OnboardingFeatures { frozen ?? liveFeatures }

    var liveFeatures: OnboardingFeatures {
        OnboardingFeatures(
            paywall: D2OnboardingFlags.paywallPreview
                || OnboardingPaywall.isShown(subscriptionsActive: SubscriptionStore.isActive, access: subscriptions.access),
            exitOffer: D2OnboardingFlags.exitOffer && SubscriptionStore.isActive,
            audibleConsent: UIFlags.audibleFallbackConsent && audibleConsent != nil && engine.audibleFallbackConsent == nil,
            focusCommitments: UIFlags.focusCommitments,
            creatorWindows: UIFlags.creatorWindows,
            blockingAvailable: BlockingManager.shared.isProvisioned,
            macPaired: !engine.pairings.isEmpty)
    }

    var clockStyle: D2Format.ClockStyle { D2EngineAdapter.clockStyle }
    var wakeText: String { D2Format.time(minuteOfDay: answers.wakeMinute, style: clockStyle) }
    var distractions: DistractionAvailability {
        DistractionAvailability.resolve(blockingAvailable: liveFeatures.blockingAvailable,
                                        focusCommitments: liveFeatures.focusCommitments)
    }

    var body: some View {
        VStack(spacing: 0) {
            if step != .paywall {
                D2OBTopBar(progress: OnboardingFlow.progress(of: step, path: path, features: features),
                           onBack: backAction, onSkip: skipAction)
            }
            ZStack {
                ScrollView {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, LI.Space.margin)
                        .padding(.top, LI.Space.s16)
                        .padding(.bottom, LI.Space.s24)
                }
                .scrollBounceBehavior(.basedOnSize)
                .id(step)
                .transition(transition)
            }
            .clipped()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
                .padding(.horizontal, LI.Space.margin)
                .padding(.top, LI.Space.s12)
                .padding(.bottom, LI.Space.s8)
                .background(LI.Colors.bg)
        }
        .liScreen()
        .overlay(alignment: .top) { BannerView() }
        .sensoryFeedback(.selection, trigger: step)
        .sensoryFeedback(.success, trigger: testHaptic)
        .alert("Skip setup?", isPresented: $confirmSkip) {
            Button("Keep setting up", role: .cancel) {}
            Button("Skip") { skipSetup() }
        } message: {
            Text(savedArmed == true ? "Your \(wakeText) alarm stays armed. You can change it in Plan." : OnboardingCopy.skipConsequence)
        }
        .sheet(isPresented: $showWatchChecklist) { watchChecklistSheet }
    }

    private var backAction: (() -> Void)? {
        guard OnboardingFlow.previous(before: step, path: path, features: features) != nil else { return nil }
        return { back() }
    }

    private var skipAction: (() -> Void)? {
        guard step != .done && step != .paywall else { return nil }
        return { confirmSkip = true }
    }

    private var transition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .opacity)
    }

    @ViewBuilder
    private var content: some View {
        switch step {
        case .welcome: welcomeStep
        case .choose: chooseStep
        case .goal: goalStep
        case .distraction: distractionStep
        case .wakeTime: wakeTimeStep
        case .sleepTarget: sleepTargetStep
        case .workStart: workStartStep
        case .answers: answersStep
        case .distractingApps: distractingAppsStep
        case .creator: creatorStep
        case .strictness: strictnessStep
        case .dayReveal: D2OnboardingDayReveal(answers: answers, path: path, features: features,
                                               alarmDurationMinutes: engine.settings.durationMinutes,
                                               style: clockStyle, adjust: { go($0) })
        case .contract: contractStep
        case .permissions: permissionsStep
        case .test: testStep
        case .audibleConsent: audibleConsentStep
        case .readiness: readinessStep
        case .paywall: paywallStep
        case .done: doneStep
        }
    }

    // MARK: Navigation

    func go(_ s: OnboardingStep) {
        let order = OnboardingFlow.steps(for: path, features: features)
        forward = (order.firstIndex(of: s) ?? 0) >= (order.firstIndex(of: step) ?? 0)
        withAnimation(LI.Motion.animation(LI.Motion.standard, reduceMotion: reduceMotion) ?? .easeOut(duration: 0.15)) {
            step = s
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    func next() {
        if let n = OnboardingFlow.next(after: step, path: path, features: features) { go(n) } else { finish(.today) }
    }

    func back() {
        if let p = OnboardingFlow.previous(before: step, path: path, features: features) { go(p) }
    }

    func choose(_ p: OnboardingPath) {
        path = p
        frozen = liveFeatures
        if p == .fast { answers.wakeDays = repeatMode.presetDays(current: answers.wakeDays) }
        next()
    }

    func finish(_ exit: D2OnboardingExit) {
        onboarded = true
        onFinish?(exit)
    }

    /// Skip: nothing more is saved. An alarm already saved stays as it is.
    func skipSetup() { finish(.today) }

    // MARK: Writes (existing engine APIs only)

    /// Applies `OnboardingCommit.plan`. Idempotent: going back and saving again edits the same
    /// schedules. Never touches alarms the person had before onboarding.
    func commit(armed: Bool) {
        let plan = OnboardingCommit.plan(path: path, answers: answers, features: features, armed: armed)
        if let minutes = plan.sleepTargetMinutes, minutes != engine.sleepTarget.minutes {
            engine.setSleepTarget(minutes: minutes)
        }
        if plan.enableWindDown && !engine.windDown.enabled {
            var w = engine.windDown
            w.enabled = true
            engine.setWindDown(w)
        }
        if plan.enableBedtimeBlocking && !BlockingManager.shared.enabled {
            BlockingManager.shared.setEnabled(true)
        }
        wakeID = save(plan.wake, id: wakeID, recommendedBedtime: path == .full)
        if let desk = plan.desk {
            deskID = save(desk, id: deskID, recommendedBedtime: false)
        } else if let id = deskID {
            engine.delete(id)
            deskID = nil
        }
        savedArmed = armed
    }

    private func save(_ a: OnboardingCommitPlan.Alarm, id: UUID?, recommendedBedtime: Bool) -> UUID {
        let id = id ?? UUID()
        var s = engine.schedules.first { $0.id == id }
            ?? WakeSchedule(id: id, hour: a.hour, minute: a.minute, days: [],
                            endMode: a.kind == .desk ? .desk : .wake)
        s.hour = a.hour
        s.minute = a.minute
        s.days = a.days
        s.isEnabled = a.isEnabled
        if !a.label.isEmpty { s.label = a.label }
        if recommendedBedtime { s.bedtimeMode = .recommended }
        // Onboarding has its own notifications step: don't ask again here (as v1.2).
        engine.upsert(s, askForNotifications: false)
        return id
    }

    /// Saves at the point `OnboardingCommit.timing` says, then moves on.
    func commitIfDue(at point: OnboardingCommit.Timing) {
        if OnboardingCommit.timing(path: path, paywall: features.paywall) == point { commit(armed: true) }
    }

    // MARK: Watch checklist (v1.2 onboarding page 06, kept)

    private var watchChecklistSheet: some View {
        LISheet("Set up your Watch",
                subtitle: "WakeLock can't see your Watch, so tick each one once you've checked it.",
                onClose: { showWatchChecklist = false }) {
            VStack(alignment: .leading, spacing: LI.Space.s12) {
                WatchChecklist()
                Text("Check them in the Watch app on your iPhone and on the Watch itself. Don't hide WakeLock or lock it with Face ID: iOS silently turns off alarms for hidden or locked apps.")
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, LI.Space.margin)
        } footer: {
            LIButton("Done") { showWatchChecklist = false }
        }
        .liSheetPresentation()
    }
}
