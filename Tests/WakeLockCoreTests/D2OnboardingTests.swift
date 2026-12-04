import XCTest
@testable import WakeLockCore

/// Direction 2 onboarding + paywall pure logic (Shared/Core/D2/OnboardingFlow.swift,
/// OnboardingPaywall.swift). Sample day: Mon 7 Dec 2026, Sydney (trial ends Thu 10 Dec).
final class D2OnboardingTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    private func at(_ h: Int, _ m: Int, day: Int = 7) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m))!
    }

    private let allOff = OnboardingFeatures()
    private let allOn = OnboardingFeatures(paywall: true, exitOffer: true, audibleConsent: true, focusCommitments: true,
                                           creatorWindows: true, blockingAvailable: true, macPaired: true)

    // MARK: Steps

    func testFastPathIsSixScreensWithoutPaywall() {
        let s = OnboardingFlow.steps(for: .fast, features: allOff)
        XCTAssertEqual(s, [.welcome, .choose, .wakeTime, .permissions, .test, .done])
    }

    func testFastPathAddsConsentThenPaywallBeforeArmed() {
        let f = OnboardingFeatures(paywall: true, audibleConsent: true)
        XCTAssertEqual(OnboardingFlow.steps(for: .fast, features: f),
                       [.welcome, .choose, .wakeTime, .permissions, .test, .audibleConsent, .paywall, .done])
    }

    func testFullPathSkipsFlaggedQuestions() {
        let s = OnboardingFlow.steps(for: .full, features: allOff)
        XCTAssertFalse(s.contains(.strictness))
        XCTAssertFalse(s.contains(.creator))
        XCTAssertFalse(s.contains(.distractingApps))
        XCTAssertFalse(s.contains(.paywall))
        XCTAssertFalse(s.contains(.audibleConsent))
        XCTAssertEqual(s.last, .done)
        XCTAssertEqual(OnboardingFlow.questionCount(features: allOff), 5)
    }

    func testFullPathWithEverythingOnHasEightQuestionsAndOrder() {
        let s = OnboardingFlow.steps(for: .full, features: allOn)
        XCTAssertEqual(OnboardingFlow.questionCount(features: allOn), 8)
        XCTAssertEqual(s, [.welcome, .choose, .goal, .distraction, .wakeTime, .sleepTarget, .workStart, .answers,
                           .distractingApps, .creator, .strictness, .dayReveal, .contract, .permissions, .test,
                           .audibleConsent, .readiness, .paywall, .done])
    }

    func testNextAndPrevious() {
        XCTAssertEqual(OnboardingFlow.next(after: .choose, path: .fast, features: allOff), .wakeTime)
        XCTAssertEqual(OnboardingFlow.next(after: .choose, path: .full, features: allOff), .goal)
        XCTAssertNil(OnboardingFlow.next(after: .done, path: .fast, features: allOff))
        XCTAssertEqual(OnboardingFlow.previous(before: .wakeTime, path: .fast, features: allOff), .choose)
        XCTAssertNil(OnboardingFlow.previous(before: .welcome, path: .fast, features: allOff))
        // One-way: no Back from the paywall or the final screen.
        XCTAssertNil(OnboardingFlow.previous(before: .paywall, path: .fast, features: allOn))
        XCTAssertNil(OnboardingFlow.previous(before: .done, path: .full, features: allOn))
    }

    func testProgressCounter() {
        let f = OnboardingFeatures(paywall: true)
        XCTAssertEqual(OnboardingFlow.progress(of: .wakeTime, path: .fast, features: f)?.index, 1)
        XCTAssertEqual(OnboardingFlow.progress(of: .wakeTime, path: .fast, features: f)?.total, 4)   // Figma "1 of 4"
        XCTAssertEqual(OnboardingFlow.progress(of: .paywall, path: .fast, features: f)?.index, 4)
        XCTAssertNil(OnboardingFlow.progress(of: .welcome, path: .fast, features: f))
        XCTAssertNil(OnboardingFlow.progress(of: .done, path: .fast, features: f))
    }

    // MARK: Answers and arithmetic

    func testAnswersNormaliseAndBedtime() {
        let a = OnboardingAnswers(wakeMinute: 4 * 60, sleepTargetMinutes: 8 * 60 + 30)
        XCTAssertEqual(a.bedtimeMinute, 19 * 60 + 30)                   // 7:30 PM (GLOSSARY sample)
        XCTAssertEqual(OnboardingAnswers(sleepTargetMinutes: 20 * 60).sleepTargetMinutes, SleepTarget.maximumMinutes)
        XCTAssertEqual(OnboardingAnswers(wakeMinute: 1440 + 5).wakeMinute, 5)
    }

    func testTallyShowsTheWorking() {
        let t = DistractionTally(answers: OnboardingAnswers(distractionMinutesPerDay: 110, wakeDays: Weekday.weekdays))
        XCTAssertEqual(t.perWeekMinutes, 550)
        XCTAssertEqual(t.weekLine, "1h 50m × 5 = 9h 10m a week")
        XCTAssertEqual(t.yearLine, "476h 40m a year")                    // Figma B6
        let once = DistractionTally(answers: OnboardingAnswers(distractionMinutesPerDay: 60, wakeDays: []))
        XCTAssertEqual(once.daysPerWeek, 7)
        XCTAssertTrue(DistractionTally.footnote.contains("Not a forecast"))
    }

    // MARK: Honest copy

    func testDistractionCopyNeverPromisesBlockingThatIsNotThere() {
        let notYet = DistractionAvailability.resolve(blockingAvailable: false, focusCommitments: false)
        XCTAssertEqual(notYet, .notYet)
        XCTAssertFalse(notYet.availableNow)
        XCTAssertTrue(OnboardingCopy.welcomeDistractionLine(notYet).contains("when Apple approves"))
        XCTAssertTrue(OnboardingCopy.paywallDistractionRow(notYet).detail.contains("when Apple approves"))

        let reminders = DistractionAvailability.resolve(blockingAvailable: false, focusCommitments: true)
        XCTAssertEqual(OnboardingCopy.welcomeDistractionLine(reminders),
                       "Reduce distractions: focus reminders now, blocking when Apple approves.")

        for a in [notYet, reminders, .blocking(focusBlocks: false), .blocking(focusBlocks: true)] {
            let row = OnboardingCopy.paywallDistractionRow(a)
            let all = (row.title + " " + row.detail + " " + OnboardingCopy.welcomeDistractionLine(a)).lowercased()
            XCTAssertFalse(all.contains("eliminate"))
            XCTAssertFalse(all.contains("unlock"))
            XCTAssertFalse(all.contains("unbreakable"))
            XCTAssertFalse(all.contains("!"))
        }
    }

    func testPlacementOnlyWithConfirmedWrist() {
        XCTAssertTrue(OnboardingCopy.placementLine(wristConfirmed: true).contains("outside the bedroom"))
        XCTAssertEqual(OnboardingCopy.placementLine(wristConfirmed: false), TodayResolver.lightsOutUnconfirmedLine)
    }

    func testStrictnessRulesMatchGlossary() {
        XCTAssertTrue(OnboardingCopy.strictnessRule(.flexible).contains("confirm"))
        XCTAssertTrue(OnboardingCopy.strictnessRule(.committed).contains("reason"))
        XCTAssertTrue(OnboardingCopy.strictnessRule(.committed).contains("3 s"))
        XCTAssertEqual(OnboardingCopy.strictnessRule(.lockedIn), "No early end. Emergency only.")
        XCTAssertTrue(OnboardingCopy.strictnessEmergency.contains("hold 3 s"))
    }

    func testAlarmLineFollowsGlossary() {
        XCTAssertEqual(OnboardingCopy.alarmLine(wakeMinute: 240, durationMinutes: 15, intervalSeconds: 5, style: .twelveHour),
                       "Pulses every 5 s for up to 15 min (until 4:15). If you don't hold I'M UP, the morning is recorded as missed.")
    }

    func testDesignMyDayCountsQuestions() {
        XCTAssertEqual(OnboardingCopy.designMyDayDetail(questionCount: 8),
                       "Wake, sleep, work and distractions. Eight short questions, then a day you can edit.")
    }

    // MARK: Generated day

    func testGeneratedDayInventsNothing() {
        let a = OnboardingAnswers(wakeMinute: 240, sleepTargetMinutes: 510, workStartMinute: 250, deskLock: true)
        let full = OnboardingDay.items(answers: a, path: .full, features: allOff, alarmDurationMinutes: 15)
        // No paired Mac: no Desk Lock. No Focus while flagged off.
        XCTAssertEqual(full.map(\.kind), [.wake, .windDown, .sleep])
        XCTAssertFalse(full.contains { $0.kind == .focus || $0.kind == .creator || $0.kind == .desk })
        let paired = OnboardingDay.items(answers: a, path: .full, features: OnboardingFeatures(macPaired: true),
                                         alarmDurationMinutes: 15)
        XCTAssertEqual(paired.map(\.kind), [.wake, .desk, .windDown, .sleep])
        let sleep = paired.first { $0.kind == .sleep }!
        XCTAssertEqual(sleep.startMinute, 19 * 60 + 30)
        XCTAssertEqual(sleep.durationMinutes, 510)
        let fast = OnboardingDay.items(answers: a, path: .fast, features: allOn, alarmDurationMinutes: 15)
        XCTAssertEqual(fast.map(\.kind), [.wake])
    }

    func testDayRowsAndCentre() {
        let a = OnboardingAnswers(wakeMinute: 240, sleepTargetMinutes: 510, windDownReminders: false)
        let items = OnboardingDay.items(answers: a, path: .full, features: allOff, alarmDurationMinutes: 15)
        let rows = OnboardingDay.rows(items: items, style: .twelveHour)
        XCTAssertEqual(rows.map(\.time), ["4:00 AM", "7:30 PM–4:00 AM"])
        XCTAssertEqual(rows.first?.editStep, .wakeTime)
        XCTAssertEqual(rows.last?.editStep, .sleepTarget)
        XCTAssertTrue(rows.last!.detail.contains("8h 30m"))
        XCTAssertFalse(rows.contains { $0.title.lowercased() == "sleep" })    // "Sleep opportunity", never "sleep"
        XCTAssertEqual(OnboardingDay.centreLine(answers: a, path: .full, style: .twelveHour), "8h 30m in bed · up at 4:00 AM")
        XCTAssertEqual(OnboardingDay.centreLine(answers: a, path: .fast, style: .twelveHour), "Up at 4:00 AM")
    }

    // MARK: Commit

    func testCommitTiming() {
        XCTAssertEqual(OnboardingCommit.timing(path: .fast, paywall: false), .afterWakeTime)
        XCTAssertEqual(OnboardingCommit.timing(path: .full, paywall: false), .afterDayReveal)
        XCTAssertEqual(OnboardingCommit.timing(path: .fast, paywall: true), .afterPaywall)
        XCTAssertEqual(OnboardingCommit.timing(path: .full, paywall: true), .afterPaywall)
    }

    func testCommitPlan() {
        let a = OnboardingAnswers(wakeMinute: 4 * 60, wakeDays: Weekday.weekdays, sleepTargetMinutes: 510,
                                  workStartMinute: 4 * 60 + 10, deskLock: true, bedtimeBlocking: true)
        let fast = OnboardingCommit.plan(path: .fast, answers: a, features: allOn, armed: true)
        XCTAssertEqual(fast.wake.hour, 4)
        XCTAssertEqual(fast.wake.minute, 0)
        XCTAssertTrue(fast.wake.isEnabled)
        XCTAssertNil(fast.desk)
        XCTAssertNil(fast.sleepTargetMinutes)
        XCTAssertFalse(fast.enableWindDown)

        let noMac = OnboardingCommit.plan(path: .full, answers: a, features: OnboardingFeatures(blockingAvailable: false),
                                          armed: true)
        XCTAssertNil(noMac.desk)
        XCTAssertFalse(noMac.enableBedtimeBlocking)
        XCTAssertEqual(noMac.sleepTargetMinutes, 510)
        XCTAssertTrue(noMac.enableWindDown)

        let closed = OnboardingCommit.plan(path: .full, answers: a, features: allOn, armed: false)
        XCTAssertFalse(closed.wake.isEnabled)                     // saved, not armed
        XCTAssertEqual(closed.desk?.isEnabled, false)
        XCTAssertEqual(closed.desk?.minute, 10)
        XCTAssertTrue(closed.enableBedtimeBlocking)
    }

    func testTestPhase() {
        XCTAssertTrue(OnboardingTestPhase.ended(byHold: true).asksWristQuestion)
        XCTAssertTrue(OnboardingTestPhase.ended(byHold: false).asksWristQuestion)
        XCTAssertFalse(OnboardingTestPhase.confirmed.asksWristQuestion)
        XCTAssertFalse(OnboardingTestPhase.running.isSettled)
        XCTAssertTrue(OnboardingTestPhase.confirmed.isSettled)
    }

    // MARK: Paywall

    private func inputs(path: OnboardingPath = .fast, plan: SubscriptionPlan = .annual, eligible: Bool = true,
                        prices: Bool = true, distractions: DistractionAvailability = .notYet) -> OnboardingPaywallInputs {
        OnboardingPaywallInputs(
            path: path, wakeText: "4:00 AM", selected: plan, trialEligible: eligible,
            displayPrice: prices ? [.annual: "A$49.99", .monthly: "A$9.99"] : [:],
            weeklyPrice: prices ? [.annual: "A$0.96", .monthly: "A$2.31"] : [:],
            price: prices ? [.annual: Decimal(string: "49.99")!, .monthly: Decimal(string: "9.99")!] : [:],
            distractions: distractions, now: at(9, 0), calendar: cal)
    }

    func testPaywallHeadlinesFollowThePath() {
        XCTAssertEqual(OnboardingPaywall.model(inputs(path: .fast)).headline, "Keep your 4:00 AM.")
        XCTAssertEqual(OnboardingPaywall.model(inputs(path: .full)).headline, "Keep the day you just designed.")
    }

    func testPaywallSellsWakeLockNotScreenTime() {
        let m = OnboardingPaywall.model(inputs())
        XCTAssertEqual(m.values.map(\.title), ["Wake on time", "Protect your sleep schedule", "Reduce distractions"])
        let text = (m.values.map { $0.title + " " + $0.detail } + [m.headline, m.subhead]).joined(separator: " ").lowercased()
        XCTAssertFalse(text.contains("unlock"))
        XCTAssertFalse(text.contains("eliminate"))
        XCTAssertFalse(text.contains("screen time pro"))
        XCTAssertFalse(text.contains("!"))
        let d = m.values.first { $0.id == "distractions" }!
        XCTAssertFalse(d.availableNow)
        XCTAssertTrue(d.detail.contains("when Apple approves"))
        XCTAssertTrue(OnboardingPaywall.model(inputs(distractions: .blocking(focusBlocks: false)))
            .values.first { $0.id == "distractions" }!.availableNow)
    }

    func testTrialTimelineShowsChargeDate() {
        let m = OnboardingPaywall.model(inputs())
        XCTAssertEqual(m.timeline.map(\.when), ["Today", "Wed 9 Dec", "Thu 10 Dec"])
        XCTAssertEqual(m.timeline.first?.text, "Full access. Nothing charged.")
        XCTAssertTrue(m.timeline.last!.text.hasPrefix("A$49.99 charged, then every year"))
        XCTAssertEqual(m.copy?.callToAction, "Start 3-day free trial")
        XCTAssertEqual(m.plans.first?.price, "A$49.99 / year")
        XCTAssertEqual(m.plans.first?.tag, "3-DAY TRIAL")
        XCTAssertEqual(m.plans.first?.lines, ["3-day free trial, then A$49.99 a year", "About A$0.96 a week, billed yearly"])
        XCTAssertEqual(m.plans.last?.lines, ["No free trial · about A$2.31 a week"])
        XCTAssertEqual(m.plans.first?.badge, "Save 58% vs monthly")
        XCTAssertEqual(m.chargeSummary, "Nothing charged today · A$49.99 on Thu 10 Dec")     // Figma PW-A
    }

    func testIneligibleAndMonthlyHaveNoTrialWords() {
        for i in [inputs(eligible: false), inputs(plan: .monthly, eligible: false)] {
            let m = OnboardingPaywall.model(i)
            var parts: [String] = m.timeline.map(\.text)
            parts += [m.copy!.priceLine, m.copy!.callToAction, m.copy!.legal, m.chargeSummary ?? ""]
            for p in m.plans { parts += [p.price, p.tag ?? ""] + p.lines }
            let words = parts.joined(separator: " ").lowercased()
            XCTAssertFalse(words.contains("free"), words)
            XCTAssertFalse(words.contains("trial"), words)
            XCTAssertEqual(m.timeline.count, 1)
            XCTAssertEqual(m.timeline.first?.when, "Today")
        }
        // Monthly has no trial even when the person is eligible for the annual one.
        let monthly = OnboardingPaywall.model(inputs(plan: .monthly))
        XCTAssertEqual(monthly.timeline.count, 1)
        XCTAssertFalse(monthly.copy!.callToAction.lowercased().contains("trial"))
        XCTAssertEqual(monthly.chargeSummary, "A$9.99 charged today · then monthly")
        XCTAssertEqual(OnboardingPaywall.model(inputs(plan: .monthly)).timeline.first?.text,
                       "A$9.99 charged, then every month until you cancel.")
    }

    func testPaywallWithoutPricesDisablesBuying() {
        let m = OnboardingPaywall.model(inputs(prices: false))
        XCTAssertNil(m.copy)
        XCTAssertTrue(m.timeline.isEmpty)
        XCTAssertEqual(m.plans.first?.price, "Loading price…")
        XCTAssertNil(m.chargeSummary)
    }

    func testCloseStatesTheConsequence() {
        let m = OnboardingPaywall.model(inputs())
        XCTAssertTrue(m.closeMessage.contains("not armed"))
        XCTAssertTrue(m.closeMessage.contains("4:00 AM"))
        XCTAssertTrue(m.closeConfirm.contains("not armed"))
        XCTAssertEqual(m.withoutSubscription, "Without a subscription: test alarms only. If you close this, your 4:00 AM isn't armed.")
    }

    func testPaywallShownOnlyWhenActiveAndNotSubscribed() {
        XCTAssertFalse(OnboardingPaywall.isShown(subscriptionsActive: false, access: .none))
        XCTAssertTrue(OnboardingPaywall.isShown(subscriptionsActive: true, access: .none))
        XCTAssertTrue(OnboardingPaywall.isShown(subscriptionsActive: true, access: .expired))
        XCTAssertFalse(OnboardingPaywall.isShown(subscriptionsActive: true,
                                                 access: .trial(productID: "x", endsAt: at(9, 0, day: 10), willAutoRenew: true)))
        XCTAssertFalse(OnboardingPaywall.isShown(subscriptionsActive: true, access: .billingRetry))
    }

    func testExitOfferUsesStoreKitPriceAndStatesConsequence() {
        let m = OnboardingExitOfferModel.make(price: "A$29.99", weekly: "A$0.58", trialEligible: true, wakeText: "4:00 AM")
        XCTAssertEqual(m.priceLine, "3 days free, then A$29.99/year")
        XCTAssertFalse(m.priceLine.contains("first year"))
        XCTAssertFalse(m.headline.contains("%"))
        XCTAssertTrue(m.noThanksConsequence.contains("not armed"))
    }
}
