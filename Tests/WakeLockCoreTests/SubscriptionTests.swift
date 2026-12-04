import XCTest
@testable import WakeLockCore

final class SubscriptionTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_796_000_000)
    func d(_ hours: Double) -> Date { now.addingTimeInterval(hours * 3600) }
    let annualID = SubscriptionPlan.annual.productID
    let monthlyID = SubscriptionPlan.monthly.productID
    let offerID = SubscriptionPlan.annualOffer.productID

    // MARK: Plans

    func testProductIDsUseTheBundleID() {
        XCTAssertEqual(annualID, "com.wakelock.app74fca0.sub.annual")
        XCTAssertEqual(monthlyID, "com.wakelock.app74fca0.sub.monthly")
        XCTAssertEqual(offerID, "com.wakelock.app74fca0.sub.annual.offer")
        XCTAssertEqual(Set(SubscriptionPlan.allProductIDs).count, 3)
        for plan in SubscriptionPlan.allCases { XCTAssertEqual(SubscriptionPlan(productID: plan.productID), plan) }
        XCTAssertNil(SubscriptionPlan(productID: "com.wakelock.app74fca0.lifetime"))
    }

    func testTrialsAndPeriods() {
        XCTAssertEqual(SubscriptionPlan.annual.trialDays, 3)
        XCTAssertEqual(SubscriptionPlan.annualOffer.trialDays, 3)
        XCTAssertEqual(SubscriptionPlan.monthly.trialDays, 0)
        XCTAssertEqual(SubscriptionPlan.annual.period, .year)
        XCTAssertEqual(SubscriptionPlan.annualOffer.period, .year)
        XCTAssertEqual(SubscriptionPlan.monthly.period, .month)
    }

    // MARK: Weekly-equivalent maths

    func testWeeklyEquivalents() {
        func weekly(_ plan: SubscriptionPlan) -> Decimal {
            PriceMath.weeklyEquivalent(of: plan.referencePriceAUD, per: plan.period)
        }
        XCTAssertEqual(weekly(.annual), Decimal(string: "0.96"))       // 49.99 / 52 = 0.9613
        XCTAssertEqual(weekly(.monthly), Decimal(string: "2.31"))      // 9.99 × 12 / 52 = 2.3054
        XCTAssertEqual(weekly(.annualOffer), Decimal(string: "0.58"))  // 29.99 / 52 = 0.5767
    }

    func testWeeklyRoundsHalfUp() {
        XCTAssertEqual(PriceMath.weeklyEquivalent(of: Decimal(string: "0.26")!, per: .year), Decimal(string: "0.01")) // 0.005
        XCTAssertEqual(PriceMath.weeklyEquivalent(of: 52, per: .year), 1)
        XCTAssertEqual(PriceMath.weeklyEquivalent(of: 0, per: .month), 0)
    }

    func testPercentOff() {
        XCTAssertEqual(PriceMath.percentOff(price: SubscriptionPlan.annualOffer.referencePriceAUD,
                                            reference: SubscriptionPlan.annual.referencePriceAUD), 40)
        XCTAssertEqual(PriceMath.percentOff(price: 50, reference: 49), 0)
        XCTAssertEqual(PriceMath.percentOff(price: 1, reference: 0), 0)
    }

    // MARK: Entitlement decision table

    func access(_ f: SubscriptionFacts?, fresh: Bool = true) -> SubscriptionAccess {
        SubscriptionAccess.resolve(f, now: now, isFresh: fresh)
    }

    func testDecisionTable() {
        typealias F = SubscriptionFacts
        let rows: [(SubscriptionFacts?, SubscriptionAccess, Bool)] = [
            (nil, .none, false),
            (F(productID: annualID, status: .subscribed, expirationDate: d(24 * 300)),
             .active(productID: annualID, willAutoRenew: true, until: d(24 * 300)), true),
            (F(productID: monthlyID, status: .subscribed, expirationDate: d(24), willAutoRenew: false),
             .active(productID: monthlyID, willAutoRenew: false, until: d(24)), true),
            (F(productID: annualID, status: .subscribed, expirationDate: d(48), isFreeTrial: true),
             .trial(productID: annualID, endsAt: d(48), willAutoRenew: true), true),
            (F(productID: offerID, status: .subscribed, expirationDate: d(48), isFreeTrial: true, willAutoRenew: false),
             .trial(productID: offerID, endsAt: d(48), willAutoRenew: false), true),
            (F(productID: annualID, status: .inGracePeriod, expirationDate: d(-1), gracePeriodExpirationDate: d(24 * 15)),
             .gracePeriod(until: d(24 * 15)), true),
            (F(productID: annualID, status: .inGracePeriod, expirationDate: d(-48), gracePeriodExpirationDate: d(-1)),
             .billingRetry, false),
            (F(productID: annualID, status: .inBillingRetry, expirationDate: d(-1)), .billingRetry, false),
            (F(productID: annualID, status: .expired, expirationDate: d(-1), willAutoRenew: false), .expired, false),
            (F(productID: annualID, status: .revoked, revocationDate: d(-1)), .revoked, false),
            // A refund wins even if the status still says subscribed.
            (F(productID: annualID, status: .subscribed, expirationDate: d(24), revocationDate: d(-1)), .revoked, false),
            // Fresh facts past the end are expired.
            (F(productID: annualID, status: .subscribed, expirationDate: d(-1)), .expired, false),
            // Family Sharing grants access like an own purchase.
            (F(productID: annualID, status: .subscribed, expirationDate: d(24), isFamilyShared: true),
             .active(productID: annualID, willAutoRenew: true, until: d(24)), true),
        ]
        for (i, row) in rows.enumerated() {
            let a = access(row.0)
            XCTAssertEqual(a, row.1, "row \(i)")
            XCTAssertEqual(a.allowsArmingNewMornings, row.2, "row \(i)")
        }
    }

    func testOfflineCacheFailsOpenOnlyForRenewingSubscriptions() {
        let renewing = SubscriptionFacts(productID: annualID, status: .subscribed, expirationDate: d(-2))
        XCTAssertEqual(access(renewing, fresh: false), .active(productID: annualID, willAutoRenew: true, until: nil))
        XCTAssertEqual(access(renewing, fresh: true), .expired)
        let cancelled = SubscriptionFacts(productID: annualID, status: .subscribed, expirationDate: d(-2), willAutoRenew: false)
        XCTAssertEqual(access(cancelled, fresh: false), .expired)
    }

    func testBestStatusPrefersAccess() {
        let expired = SubscriptionFacts(productID: monthlyID, status: .expired, expirationDate: d(-100))
        let shared = SubscriptionFacts(productID: annualID, status: .subscribed, expirationDate: d(100), isFamilyShared: true)
        let retry = SubscriptionFacts(productID: annualID, status: .inBillingRetry, expirationDate: d(-1))
        XCTAssertEqual(SubscriptionFacts.best(of: [expired, retry, shared]), shared)
        XCTAssertEqual(SubscriptionFacts.best(of: [expired, retry]), retry)
        XCTAssertNil(SubscriptionFacts.best(of: []))
        let older = SubscriptionFacts(productID: monthlyID, status: .expired, expirationDate: d(-200))
        XCTAssertEqual(SubscriptionFacts.best(of: [older, expired]), expired)
    }

    func testSafetyActionsAreNeverGated() {
        let states: [SubscriptionAccess] = [.none, .expired, .revoked, .billingRetry, .gracePeriod(until: d(1)),
                                            .trial(productID: annualID, endsAt: d(1), willAutoRenew: true),
                                            .active(productID: annualID, willAutoRenew: true, until: nil)]
        for state in states {
            for action in GatedAction.allCases where action != .armNewMorning {
                XCTAssertTrue(AccessGate.allows(action, in: state), "\(action) in \(state)")
            }
            XCTAssertEqual(AccessGate.allows(.armNewMorning, in: state), state.allowsArmingNewMornings)
        }
    }

    // MARK: Exit offer gating

    func ctx(shown: Bool = false, access: SubscriptionAccess = .none, ever: Bool = false, available: Bool = true,
             inFlight: Bool = false, dismissingOffer: Bool = false) -> ExitOfferGate.Context {
        .init(alreadyShown: shown, access: access, hasEverSubscribed: ever, offerProductAvailable: available,
              purchaseInFlight: inFlight, dismissingExitOffer: dismissingOffer)
    }

    func testExitOfferShownOnceToNewCustomers() {
        XCTAssertTrue(ExitOfferGate.shouldShow(ctx()))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(shown: true)))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(ever: true)))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(available: false)))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(inFlight: true)))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(dismissingOffer: true)))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(access: .trial(productID: annualID, endsAt: d(48), willAutoRenew: true))))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(access: .active(productID: monthlyID, willAutoRenew: true, until: nil))))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(access: .billingRetry)))
        XCTAssertFalse(ExitOfferGate.shouldShow(ctx(access: .gracePeriod(until: d(1)))))
    }

    // MARK: Trial reminder

    func testTrialReminderFires24HoursBeforeTheEnd() {
        let trial = SubscriptionAccess.trial(productID: annualID, endsAt: d(72), willAutoRenew: true)
        XCTAssertEqual(TrialReminder.fireDate(for: trial, now: now), d(48))
        XCTAssertEqual(TrialReminder.fireDate(for: trial, now: now, leadTime: 36 * 3600), d(36))
    }

    func testTrialReminderSkipped() {
        // Already cancelled: nothing will be charged.
        XCTAssertNil(TrialReminder.fireDate(for: .trial(productID: annualID, endsAt: d(72), willAutoRenew: false), now: now))
        // Less than 24 h (+5 min) left.
        XCTAssertNil(TrialReminder.fireDate(for: .trial(productID: annualID, endsAt: d(24), willAutoRenew: true), now: now))
        XCTAssertNotNil(TrialReminder.fireDate(for: .trial(productID: annualID, endsAt: d(24.1), willAutoRenew: true), now: now))
        // Not in a trial.
        XCTAssertNil(TrialReminder.fireDate(for: .active(productID: annualID, willAutoRenew: true, until: d(72)), now: now))
        XCTAssertNil(TrialReminder.fireDate(for: .none, now: now))
    }

    func testTrialReminderText() {
        XCTAssertEqual(TrialReminder.body(price: "A$49.99", period: .year),
                       "Your WakeLock trial ends in 24 hours. Then it renews at A$49.99/year. "
                       + "Not for you? Cancel any time in Settings → Apple Account → Subscriptions.")
    }

    // MARK: Disclosure copy

    func testAnnualWithTrial() {
        let c = PaywallCopy.make(plan: .annual, price: "A$49.99", weekly: "A$0.96", trialEligible: true)
        XCTAssertEqual(c.priceLine, "3 days free, then A$49.99/year")
        XCTAssertEqual(c.subordinateLine, "A$0.96/week, billed A$49.99 every year")
        XCTAssertEqual(c.callToAction, "Start 3-day free trial")
        XCTAssertEqual(c.legal, "Free for 3 days, then A$49.99 per year. Payment is charged to your Apple Account when the "
                       + "trial ends unless you cancel at least 24 hours before it ends. The subscription renews "
                       + "automatically at A$49.99 every year unless cancelled at least 24 hours before the end of the "
                       + "current period. Manage or cancel any time in Settings → Apple Account → Subscriptions.")
    }

    func testIneligibleCustomerNeverSeesTrialWording() {
        for plan in SubscriptionPlan.allCases {
            let c = PaywallCopy.make(plan: plan, price: "A$1", weekly: "A$0.01", trialEligible: false)
            for text in [c.priceLine, c.subordinateLine, c.callToAction, c.legal] {
                XCTAssertFalse(text.localizedCaseInsensitiveContains("free"), "\(plan): \(text)")
                XCTAssertFalse(text.localizedCaseInsensitiveContains("trial"), "\(plan): \(text)")
            }
        }
        let annual = PaywallCopy.make(plan: .annual, price: "A$49.99", weekly: "A$0.96", trialEligible: false)
        XCTAssertEqual(annual.priceLine, "A$49.99/year")
        XCTAssertEqual(annual.callToAction, "Subscribe for A$49.99/year")
    }

    func testMonthlyNeverHasATrial() {
        let c = PaywallCopy.make(plan: .monthly, price: "A$9.99", weekly: "A$2.31", trialEligible: true)
        XCTAssertEqual(c.priceLine, "A$9.99/month")
        XCTAssertEqual(c.subordinateLine, "A$2.31/week, billed A$9.99 every month")
        XCTAssertEqual(c.callToAction, "Subscribe for A$9.99/month")
        XCTAssertEqual(c.legal, "A$9.99 per month, charged to your Apple Account when you confirm. The subscription renews "
                       + "automatically at A$9.99 every month unless cancelled at least 24 hours before the end of the "
                       + "current period. Manage or cancel any time in Settings → Apple Account → Subscriptions.")
    }

    func testExitOfferCopyDisclosesTheRenewalPrice() {
        let c = PaywallCopy.make(plan: .annualOffer, price: "A$29.99", weekly: "A$0.58", trialEligible: true)
        XCTAssertEqual(c.priceLine, "3 days free, then A$29.99/year")
        XCTAssertEqual(c.subordinateLine, "A$0.58/week, billed A$29.99 every year")
        XCTAssertTrue(c.legal.contains("renews automatically at A$29.99 every year"))
        XCTAssertEqual(PaywallCopy.legalLinks, "Terms of Use (EULA) · Privacy Policy · Restore Purchases")
    }
}
