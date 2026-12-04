// A3 / B13 Test alarm (51:1443 / 53:2025) with the Watch question, the audible-fallback consent
// step (Alarm area, flagged), B14 Ready to arm (53:2060), the paywall glue (PW-A … PW-X) and
// A4 / B15 done (52:386 / 53:2129).
import SwiftUI
import StoreKit

extension D2OnboardingView {
    // MARK: A3 / B13 Test alarm

    /// The engine's quick test while it is armed or running.
    func testOccurrence(now: Date) -> ArmedOccurrence? {
        guard testPhase == .running, let a = engine.activeOccurrence(now: now), a.isTest else { return nil }
        return a
    }

    /// `.running` turns into `.ended(byHold: false)` once the test has finished on its own.
    func effectiveTestPhase(now: Date) -> OnboardingTestPhase {
        if testPhase == .running, testOccurrence(now: now) == nil,
           let armed = testArmedAt, now.timeIntervalSince(armed) > 3 {
            return .ended(byHold: false)
        }
        return testPhase
    }

    var testStep: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let occ = testOccurrence(now: now)
            let phase = effectiveTestPhase(now: now)
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                D2OBTitle(eyebrow: "Test alarm · about 1 min", title: testTitle(phase))
                if let occ {
                    let p = engine.pulseInfo(for: occ, now: now)
                    let left = now < occ.start ? occ.start.timeIntervalSince(now) : occ.end.timeIntervalSince(now)
                    HStack(alignment: .firstTextBaseline, spacing: LI.Space.s8) {
                        Text("\(max(0, Int(left.rounded(.up))))")
                            .liFont(.numeralsL)
                            .foregroundStyle(LI.Colors.textPrimary)
                        Text("s").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: now < occ.start ? "Starts in \(Int(left.rounded(.up))) seconds"
                                                                       : "\(Int(left.rounded(.up))) seconds left"))
                    Text(p.index > 0 ? "Pulse \(p.index) of \(p.total) · every \(p.interval) s" : "First pulse in \(p.nextIn) s")
                        .liFont(.callout)
                        .monospacedDigit()
                        .foregroundStyle(LI.Colors.textSecondary)
                    ProgressView(value: now < occ.start ? 0 : p.fraction)
                        .tint(LI.Colors.textPrimary)
                        .accessibilityHidden(true)
                    Text("Feel it on your wrist? End it the way you will each morning.")
                        .liFont(.callout)
                        .foregroundStyle(LI.Colors.textSecondary)
                } else {
                    Text(testDetail(phase))
                        .liFont(.body)
                        .foregroundStyle(phase == .failed ? LI.Colors.warning : LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if phase == .failed && engine.authorization != .authorized {
                        LITextButton("Open Settings", tone: .primary) { WL.openSystemSettings() }
                    }
                    if busy, let progress = engine.progress {
                        Text(verbatim: "Finishing your \(wakeText) alarm first · \(progress.done) of \(progress.total)")
                            .liFont(.caption)
                            .monospacedDigit()
                            .foregroundStyle(LI.Colors.textTertiary)
                    }
                }
                D2OBInfoLine(icon: .watch, text: OnboardingCopy.watchStopExplainer)
                    .padding(.top, LI.Space.s8)
                LITextButton("Check your Watch settings", icon: .watch, tone: .primary) { showWatchChecklist = true }
            }
        }
    }

    private func testTitle(_ phase: OnboardingTestPhase) -> String {
        switch phase {
        case .idle, .failed: return "Test it before you rely on it."
        case .running: return "Test alarm running."
        case .ended: return OnboardingCopy.wristQuestion
        case .confirmed: return "Your Watch felt it."
        }
    }

    private func testDetail(_ phase: OnboardingTestPhase) -> String {
        switch phase {
        case .idle:
            return "Wear your Watch. 12 silent pulses, 5 s apart, start 15 s after you tap Start. About 1 min in all."
        case .failed:
            return engine.authorization == .authorized
                ? "The test didn't start. Try again, or skip it and run one later from Settings."
                : "The test needs Alarms permission. Allow Alarms in Settings, then try again."
        case .running:
            return ""
        case .ended(let byHold):
            return (byHold ? "You ended it with I'M UP. " : "The test ended on its own. ")
                + "WakeLock can't see your Watch, so only you can say whether the pulses reached your wrist."
        case .confirmed:
            return "Recorded as confirmed by you, today. iOS updates can change this, so WakeLock asks again after 30 days."
        }
    }

    func startTest() {
        guard !busy else { return }
        busy = true
        Task {
            await engine.runQuickTest()
            let armed = engine.activeOccurrence(now: Date())?.isTest ?? false
            testPhase = armed ? .running : .failed
            testArmedAt = armed ? Date() : nil
            busy = false
        }
    }

    func endTest(fromButton: Bool) {
        guard !ending else { return }
        ending = true
        Task {
            let ok = await engine.imUp()
            ending = false
            if ok {
                if fromButton { testHaptic += 1 }
                testPhase = .ended(byHold: true)
            }
        }
    }

    /// "Yes, I felt it": the person's own statement (never inferred), dated (EngineValidation).
    func confirmWrist() {
        engine.confirmWristDelivery(source: .onboardingTest)
        testPhase = .confirmed
    }

    // MARK: Audible-fallback consent (DECISIONS #12; the Alarm area's view)

    @ViewBuilder
    var audibleConsentStep: some View {
        if let audibleConsent {
            audibleConsent { next() }
        }
    }

    // MARK: B14 Ready to arm

    var readinessStep: some View {
        let saved = savedArmed != nil
        let allowed = engine.authorization == .authorized
        return VStack(alignment: .leading, spacing: LI.Space.s16) {
            D2OBTitle(eyebrow: "Ready to arm", title: allowed ? "Here's what's ready." : "Alarms aren't allowed yet.")
            if saved {
                LIReadinessRow(model: readinessModel)
            }
            VStack(alignment: .leading, spacing: LI.Space.s12) {
                D2OBInfoLine(icon: allowed ? .check : .warning,
                             text: allowed ? "Alarms allowed." : "Alarms are off. Nothing can ring until you allow them in Settings › Apps › WakeLock.",
                             tone: allowed ? LI.Colors.textSecondary : LI.Colors.warning)
                if !saved {
                    D2OBInfoLine(icon: .alarm, text: "Your \(wakeText) alarm arms in the next step.")
                }
                D2OBInfoLine(icon: .watch, text: OnboardingCopy.placementLine(wristConfirmed: engine.wristStatus.isConfirmed))
                if features.blockingAvailable {
                    D2OBInfoLine(icon: .shield, text: blockingLine)
                } else {
                    D2OBInfoLine(icon: .shield, text: "Blocking is off. It needs Apple's approval for this app.")
                }
            }
            if !allowed {
                LITextButton("Open Settings", tone: .primary) { WL.openSystemSettings() }
            }
        }
    }

    private var blockingLine: String {
        switch D2EngineAdapter.blocking(engine) {
        case .on: return "Blocking on at bedtime."
        case .off: return "Blocking off. Choose apps in Settings › Distraction blocking to turn it on."
        case .needsApproval: return "Blocking needs Screen Time approval."
        case .notSetUp: return "Blocking isn't set up."
        }
    }

    var readinessModel: ReadinessRowModel {
        let now = Date()
        return ReadinessRowModel.make(alarm: D2EngineAdapter.alarm(engine, now: now),
                                      blocking: D2EngineAdapter.blocking(engine), mac: D2EngineAdapter.mac(engine),
                                      calendar: .autoupdatingCurrent, style: clockStyle)
    }

    // MARK: Paywall glue

    var paywallInputs: OnboardingPaywallInputs {
        let preview = !SubscriptionStore.isActive
        var display: [SubscriptionPlan: String] = [:]
        var weekly: [SubscriptionPlan: String] = [:]
        var prices: [SubscriptionPlan: Decimal] = [:]
        for plan in [SubscriptionPlan.annual, .monthly] {
            if let product = subscriptions.products[plan] {
                display[plan] = product.displayPrice
                prices[plan] = product.price
                weekly[plan] = PriceMath.weeklyEquivalent(of: product.price, per: plan.period).formatted(product.priceFormatStyle)
            } else if preview {
                // DEBUG preview only: the approved reference prices, nothing purchasable.
                display[plan] = "A$\(plan.referencePriceAUD)"
                prices[plan] = plan.referencePriceAUD
                weekly[plan] = "A$\(PriceMath.weeklyEquivalent(of: plan.referencePriceAUD, per: plan.period))"
            }
        }
        let trial = preview || (subscriptions.isEligibleForTrial
            && subscriptions.products[.annual]?.subscription?.introductoryOffer?.paymentMode == .freeTrial)
        return OnboardingPaywallInputs(path: path, wakeText: wakeText, selected: selectedPlan, trialEligible: trial,
                                       displayPrice: display, weeklyPrice: weekly, price: prices,
                                       distractions: distractions, alarmDurationMinutes: engine.settings.durationMinutes,
                                       now: Date(), calendar: .autoupdatingCurrent, locale: .autoupdatingCurrent)
    }

    var paywallStep: some View {
        D2OnboardingPaywallView(model: OnboardingPaywall.model(paywallInputs),
                                selected: $selectedPlan,
                                purchasing: subscriptions.isPurchasing,
                                preview: !SubscriptionStore.isActive,
                                errorMessage: subscriptions.errorMessage,
                                notice: subscriptions.notice,
                                onBuy: buy,
                                onRestore: restore,
                                onCloseConfirmed: closePaywall)
            .fullScreenCover(isPresented: $showExitOffer) {
                if let offer = exitOffer {
                    D2OnboardingExitOfferView(
                        model: OnboardingExitOfferModel.make(
                            price: offer.displayPrice,
                            weekly: PriceMath.weeklyEquivalent(of: offer.price, per: .year).formatted(offer.priceFormatStyle),
                            trialEligible: subscriptions.isEligibleForTrial, wakeText: wakeText),
                        purchasing: subscriptions.isPurchasing,
                        onBuy: {
                            Task {
                                let ok = await subscriptions.purchase(offer)
                                if ok || subscriptions.access.allowsArmingNewMornings {
                                    showExitOffer = false
                                    commit(armed: true)
                                    next()
                                }
                            }
                        },
                        onNoThanksConfirmed: {
                            showExitOffer = false
                            commit(armed: false)
                            next()
                        })
                }
            }
    }

    func buy() {
        guard SubscriptionStore.isActive else {
            // Preview: nothing is bought; the flow continues as if subscribed (DEBUG only).
            commit(armed: true)
            next()
            return
        }
        guard let product = subscriptions.products[selectedPlan] else { return }
        Task {
            let ok = await subscriptions.purchase(product)
            if ok || subscriptions.access.allowsArmingNewMornings {
                commit(armed: true)
                next()
            }
        }
    }

    func restore() {
        Task {
            await subscriptions.restore()
            if subscriptions.access.allowsArmingNewMornings {
                commit(armed: true)
                next()
            }
        }
    }

    /// After the consequence was confirmed: the one-time exit offer (flag `exitOffer`) or the
    /// alarm saved, not armed.
    func closePaywall() {
        if features.exitOffer, let offer = subscriptions.consumeExitOffer() {
            exitOffer = offer
            showExitOffer = true
            return
        }
        commit(armed: false)
        next()
    }

    // MARK: A4 / B15 Done

    var doneStep: some View {
        let now = Date()
        let next = engine.nextOccurrence(now: now)
        let health = next.map { engine.health($0, now: now) }
        let allowed = engine.authorization == .authorized
        let armed = savedArmed == true
        let ready = allowed && armed && (health?.isComplete ?? false)
        let title: String
        var message: String
        if !allowed {
            title = "Not armed yet."
            message = "Allow Alarms in Settings › Apps › WakeLock so WakeLock can wake you."
        } else if savedArmed == false {
            title = "Saved, not armed."
            message = OnboardingPaywall.closeConsequence(wakeText: wakeText)
        } else if savedArmed == nil {
            title = "No alarm yet."
            message = "Add one in Plan when you're ready."
        } else if ready, let next {
            title = "Locked in."
            message = "Your alarm is armed for \(WakeText.dayTime(next.start))."
        } else {
            title = "Almost there."
            message = engine.progress != nil ? "WakeLock is still scheduling your alarm." : "Check readiness from Today."
        }
        return VStack(alignment: .leading, spacing: LI.Space.s20) {
            D2OBTitle(eyebrow: path == .fast ? "Silent alarm" : "Today", title: title, detail: message)
            if !allowed {
                LITextButton("Open Settings", tone: .primary) { WL.openSystemSettings() }
            }
            if savedArmed != nil {
                LIReadinessRow(model: readinessModel)
            }
            D2OBInfoLine(icon: .watch, text: OnboardingCopy.placementLine(wristConfirmed: engine.wristStatus.isConfirmed))
            Text(ReliabilityCopy.rearm(armAhead: engine.settings.armAhead))
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            Rectangle().fill(LI.Colors.borderSubtle).frame(height: LI.Stroke.hairline).accessibilityHidden(true)
            // Daily philosophy intro (DECISIONS #6): ON by default, subtle, one switch.
            Toggle(isOn: $philosophyOn) {
                VStack(alignment: .leading, spacing: LI.Space.s2) {
                    Text("Daily philosophy").liFont(.headline)
                    Text("One short line on Today. Hide it any time with one tap.")
                        .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
            }
            .toggleStyle(LIToggleStyle())
            if philosophyOn, let entry = PhilosophyLibrary.entry(for: now, calendar: .autoupdatingCurrent) {
                LIDailyPhilosophy(entry: entry)
            }
        }
    }
}
