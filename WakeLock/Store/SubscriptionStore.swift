// StoreKit 2 layer for the WakeLock auto-renewable subscriptions (annual A$49.99 with a 3-day
// free trial, monthly A$9.99, and the one-time A$29.99 annual exit offer with a 3-day free trial).
// Prepared, NOT active: `SubscriptionStore.isEnabled` is false, so `access` is always treated as
// unlocked and nothing here touches StoreKit. No view reads it yet (the paywall waits for the
// approved Figma designs) and the engine is not gated. See docs/SUBSCRIPTIONS.md.
//
// No server: everything below uses on-device StoreKit 2 APIs only (Transaction.currentEntitlements,
// Transaction.updates, Product.SubscriptionInfo.status, isEligibleForIntroOffer, AppStore.sync).
import Foundation
import StoreKit
import UserNotifications
import os

@MainActor
final class SubscriptionStore: ObservableObject {
    /// Payments are prepared but OFF until the owner approves.
    static let isEnabled = false

    /// Non-visual debug hook (DEBUG builds only): launch with `-WakeLockSubscriptionsDebug YES`
    /// to turn the store on against WakeLock.storekit, and optionally
    /// `-WakeLockSubscriptionsDebugBuy annual|monthly|annualOffer` to open Apple's own purchase
    /// sheet at launch. State is written to the console (subsystem "WakeLock", category "subs").
    static var isActive: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "WakeLockSubscriptionsDebug") { return true }
        #endif
        return isEnabled
    }

    @Published private(set) var access: SubscriptionAccess = .none
    @Published private(set) var products: [SubscriptionPlan: Product] = [:]
    /// `isEligibleForIntroOffer` for the group (one introductory offer per Apple Account per group).
    /// Starts false: the paywall must never promise "3 days free" before StoreKit confirms it.
    @Published private(set) var isEligibleForTrial = false
    /// Any verified transaction in the group, ever (the exit offer is for new customers only).
    @Published private(set) var hasEverSubscribed = false
    @Published private(set) var isLoadingProducts = false
    @Published private(set) var isPurchasing = false
    /// True once `access` comes from a fresh read of StoreKit in this launch.
    @Published private(set) var hasFreshResult = false
    @Published var errorMessage: String?
    @Published var notice: String?

    private var facts: SubscriptionFacts?
    private let defaults: UserDefaults
    private let log = Logger(subsystem: "WakeLock", category: "subs")
    private static let cacheKey = "subs.facts.v1"
    private static let exitOfferShownKey = "subs.exitOfferShown.v1"
    nonisolated(unsafe) private var updatesTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        guard Self.isActive else { return }
        if let data = defaults.data(forKey: Self.cacheKey),
           let cached = try? JSONDecoder().decode(SubscriptionFacts.self, from: data) {
            facts = cached
            access = SubscriptionAccess.resolve(cached, now: Date(), isFresh: false)
        }
        // Listen from launch (Transaction.updates docs): renewals, Ask to Buy approvals, purchases on
        // other devices, offer-code redemptions, refunds and Family Sharing changes arrive here.
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handle(update: result)
            }
        }
        Task { [weak self] in
            guard let self else { return }
            await self.loadProducts()
            await self.refresh()
            #if DEBUG
            if let raw = UserDefaults.standard.string(forKey: "WakeLockSubscriptionsDebugBuy"),
               let plan = SubscriptionPlan(rawValue: raw), let product = self.products[plan] {
                await self.purchase(product)
            }
            #endif
        }
    }

    deinit { updatesTask?.cancel() }

    // MARK: - Gating (what the engine will read once activated)

    /// Fails open: until this launch has a determination (fresh or cached), arming is allowed.
    var allowsArmingNewMornings: Bool {
        guard Self.isActive else { return true }
        guard hasFreshResult || facts != nil else { return true }
        return AccessGate.allows(.armNewMorning, in: access)
    }

    func allows(_ action: GatedAction) -> Bool {
        action == .armNewMorning ? allowsArmingNewMornings : true
    }

    // MARK: - Products

    func loadProducts() async {
        guard Self.isActive, !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let list = try await Product.products(for: SubscriptionPlan.allProductIDs)
            var map: [SubscriptionPlan: Product] = [:]
            for product in list { if let plan = SubscriptionPlan(productID: product.id) { map[plan] = product } }
            products = map
            if map[.annual] == nil || map[.monthly] == nil {
                errorMessage = "The App Store didn't return the subscriptions right now. Check your connection and try again."
            }
        } catch {
            errorMessage = "Couldn't reach the App Store. Check your connection and try again."
        }
    }

    /// Disclosure copy for `plan` from live StoreKit prices (nil until the product loads).
    func copy(for plan: SubscriptionPlan) -> PaywallCopy? {
        guard let product = products[plan] else { return nil }
        let weekly = PriceMath.weeklyEquivalent(of: product.price, per: plan.period)
        let trial = isEligibleForTrial && product.subscription?.introductoryOffer?.paymentMode == .freeTrial
        return PaywallCopy.make(plan: plan, price: product.displayPrice,
                                weekly: weekly.formatted(product.priceFormatStyle), trialEligible: trial)
    }

    // MARK: - Purchase / restore

    @discardableResult
    func purchase(_ product: Product) async -> Bool {
        guard Self.isActive, !isPurchasing else { return false }
        isPurchasing = true
        errorMessage = nil
        notice = nil
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(.verified(let transaction)):
                await transaction.finish()
                await refresh()
                return true
            case .success(.unverified(_, let error)):
                // Never grant on an unverified transaction; left unfinished so StoreKit re-delivers it.
                log.error("unverified purchase: \(String(describing: error), privacy: .public)")
                errorMessage = "The App Store couldn't confirm this purchase, so nothing changed. Try Restore Purchases."
                return false
            case .userCancelled:
                return false
            case .pending:
                notice = "Waiting for approval. WakeLock unlocks by itself once it's approved."
                return false
            @unknown default:
                return false
            }
        } catch {
            errorMessage = "The purchase didn't go through. You weren't charged. Try again in a moment."
            return false
        }
    }

    /// User-initiated only: `AppStore.sync()` may ask the customer to sign in.
    func restore() async {
        guard Self.isActive, !isPurchasing else { return }
        isPurchasing = true
        errorMessage = nil
        notice = nil
        defer { isPurchasing = false }
        do {
            try await AppStore.sync()
        } catch StoreKitError.userCancelled {
            return
        } catch {
            errorMessage = "Couldn't reach the App Store to restore. Check your connection and try again."
        }
        await refresh()
        if errorMessage == nil, !access.holdsSubscription {
            notice = "No WakeLock subscription found for this Apple Account."
        }
    }

    // MARK: - Exit offer (once, when the paywall is dismissed without buying)

    var exitOfferAlreadyShown: Bool { defaults.bool(forKey: Self.exitOfferShownKey) }

    /// Call when the main paywall is dismissed. Returns the A$29.99 product to present once, and
    /// records that it was shown (persisted, so it never appears twice on this install).
    func consumeExitOffer(dismissingExitOffer: Bool = false) -> Product? {
        guard Self.isActive else { return nil }
        let context = ExitOfferGate.Context(alreadyShown: exitOfferAlreadyShown, access: access,
                                            hasEverSubscribed: hasEverSubscribed,
                                            offerProductAvailable: products[.annualOffer] != nil,
                                            purchaseInFlight: isPurchasing,
                                            dismissingExitOffer: dismissingExitOffer)
        guard ExitOfferGate.shouldShow(context), let product = products[.annualOffer] else { return nil }
        defaults.set(true, forKey: Self.exitOfferShownKey)
        return product
    }

    // MARK: - Entitlements

    /// Re-reads verified StoreKit state and recomputes `access`. A fresh result always replaces the
    /// cache, in both directions (a refund or expiry removes access).
    func refresh() async {
        guard Self.isActive else { return }
        var all: [SubscriptionFacts] = []
        // 1. Subscription status for the whole group (any product in the group returns all statuses,
        //    including Family Sharing ones). Gives renewal state, grace period and billing retry.
        if let info = products.values.first?.subscription,
           let statuses = try? await info.status {
            for status in statuses {
                guard case .verified(let transaction) = status.transaction,
                      SubscriptionPlan(productID: transaction.productID) != nil else { continue }
                let renewal: Product.SubscriptionInfo.RenewalInfo?
                if case .verified(let r) = status.renewalInfo { renewal = r } else { renewal = nil }
                all.append(Self.makeFacts(transaction: transaction, state: status.state, renewal: renewal))
            }
        }
        // 2. Current entitlements: the authoritative "has access now" list (active or grace period,
        //    revoked ones excluded). Also covers launches where products failed to load.
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result,
                  SubscriptionPlan(productID: transaction.productID) != nil,
                  transaction.revocationDate == nil,
                  !all.contains(where: { $0.productID == transaction.productID && $0.status != .expired })
            else { continue }
            all.append(Self.makeFacts(transaction: transaction, state: .subscribed, renewal: nil))
        }
        // 3. Ever subscribed in the group (new-customer test for the exit offer).
        var ever = !all.isEmpty
        if !ever {
            for await result in Transaction.all {
                if case .verified(let t) = result, SubscriptionPlan(productID: t.productID) != nil { ever = true; break }
            }
        }
        hasEverSubscribed = ever
        // 4. Introductory offer eligibility (per Apple Account, per subscription group).
        if let info = products[.annual]?.subscription {
            isEligibleForTrial = await info.isEligibleForIntroOffer
        }
        let best = SubscriptionFacts.best(of: all)
        facts = best
        hasFreshResult = true
        if let best, let data = try? JSONEncoder().encode(best) {
            defaults.set(data, forKey: Self.cacheKey)
        } else {
            defaults.removeObject(forKey: Self.cacheKey)
        }
        access = SubscriptionAccess.resolve(best, now: Date())
        log.info("access=\(String(describing: self.access), privacy: .public) trialEligible=\(self.isEligibleForTrial) ever=\(ever)")
        await updateTrialReminder()
    }

    /// Re-evaluates the cached facts against the clock (e.g. when the app becomes active).
    func recompute(now: Date = Date()) {
        guard Self.isActive else { return }
        access = SubscriptionAccess.resolve(facts, now: now, isFresh: hasFreshResult)
    }

    private static func makeFacts(transaction: Transaction, state: Product.SubscriptionInfo.RenewalState,
                              renewal: Product.SubscriptionInfo.RenewalInfo?) -> SubscriptionFacts {
        let status: SubscriptionFacts.Status
        switch state {
        case .subscribed: status = .subscribed
        case .inGracePeriod: status = .inGracePeriod
        case .inBillingRetryPeriod: status = .inBillingRetry
        case .revoked: status = .revoked
        default: status = .expired
        }
        let isTrial = transaction.offer?.type == .introductory && transaction.offer?.paymentMode == .freeTrial
        return SubscriptionFacts(productID: transaction.productID,
                                 status: status,
                                 expirationDate: transaction.expirationDate,
                                 gracePeriodExpirationDate: renewal?.gracePeriodExpirationDate,
                                 isFreeTrial: isTrial,
                                 willAutoRenew: renewal?.willAutoRenew ?? true,
                                 renewalProductID: renewal?.autoRenewPreference,
                                 isFamilyShared: transaction.ownershipType == .familyShared,
                                 revocationDate: transaction.revocationDate)
    }

    private func handle(update result: VerificationResult<Transaction>) async {
        if case .verified(let transaction) = result {
            await transaction.finish()
        }
        // Unverified updates are never granted; refresh still re-reads the verified state.
        await refresh()
    }

    // MARK: - Trial-ending reminder (local notification, 24 h before the trial ends)

    /// Schedules (or removes) the reminder from the current access. Never asks for permission:
    /// it only uses notification authorization the app already has (onboarding asks for .alert).
    func updateTrialReminder(now: Date = Date()) async {
        guard Self.isActive else { return }
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: [TrialReminder.notificationID])
        guard let fire = TrialReminder.fireDate(for: access, now: now) else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }
        // The plan it renews into (autoRenewPreference) decides the price in the text.
        let renewID = facts?.renewalProductID ?? facts?.productID
        guard let id = renewID, let plan = SubscriptionPlan(productID: id), let product = products[plan] else { return }
        let content = UNMutableNotificationContent()
        content.title = TrialReminder.title
        content.body = TrialReminder.body(price: product.displayPrice, period: plan.period)
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(fire.timeIntervalSince(now), 1), repeats: false)
        do {
            try await center.add(UNNotificationRequest(identifier: TrialReminder.notificationID,
                                                       content: content, trigger: trigger))
        } catch {
            log.error("trial reminder not scheduled: \(String(describing: error), privacy: .public)")
        }
    }
}
