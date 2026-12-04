// Pure subscription logic for the (prepared, NOT active) auto-renewable subscriptions:
// plans and prices, the entitlement decision table, the one-time exit-offer gate, the
// trial-ending reminder date and the paywall disclosure copy (App Review 3.1.2).
// No StoreKit here: WakeLock/Store/SubscriptionStore.swift reads the App Store and feeds the
// facts in, so every rule can be unit tested with `swift test`. See docs/SUBSCRIPTIONS.md.
import Foundation

// MARK: - Plans

/// The three auto-renewable subscriptions. All three live in ONE subscription group at the SAME
/// level (equal access), so a customer can only ever hold one of them (Guideline 3.1.2(b)).
public enum SubscriptionPlan: String, CaseIterable, Codable, Sendable {
    /// A$49.99 per year, 3-day free trial (introductory offer). The default, shown first.
    case annual
    /// A$9.99 per month, no trial.
    case monthly
    /// A$29.99 per year, 3-day free trial (its own introductory offer). Shown at most once,
    /// when the paywall is dismissed without buying. Renews at A$29.99 until cancelled.
    case annualOffer

    /// Bundle ID prefix (Config/Signing.xcconfig `WAKELOCK_BUNDLE_ID`).
    public static let bundlePrefix = "com.wakelock.app74fca0"

    public var productID: String {
        switch self {
        case .annual: return "\(Self.bundlePrefix).sub.annual"
        case .monthly: return "\(Self.bundlePrefix).sub.monthly"
        case .annualOffer: return "\(Self.bundlePrefix).sub.annual.offer"
        }
    }

    public static var allProductIDs: [String] { allCases.map(\.productID) }

    public init?(productID: String) {
        guard let plan = Self.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = plan
    }

    public enum Period: String, Codable, Sendable {
        case year, month
        /// Billing periods per year (a year is counted as 52 weeks).
        var perYear: Decimal { self == .year ? 1 : 12 }
    }

    public var period: Period { self == .monthly ? .month : .year }

    /// Free-trial days of the introductory offer configured in App Store Connect (0 = none).
    /// Only shown when StoreKit says the customer is eligible (`isEligibleForIntroOffer`).
    public var trialDays: Int { self == .monthly ? 0 : 3 }

    /// The approved Australian price (owner decision, 2 Dec 2026). The app always DISPLAYS
    /// `Product.displayPrice` from StoreKit; this is only for tests and docs.
    public var referencePriceAUD: Decimal {
        switch self {
        case .annual: return Decimal(string: "49.99")!
        case .monthly: return Decimal(string: "9.99")!
        case .annualOffer: return Decimal(string: "29.99")!
        }
    }

    /// Name used in copy ("WakeLock Annual"). Matches the App Store Connect display names.
    public var displayName: String {
        switch self {
        case .annual: return "WakeLock Annual"
        case .monthly: return "WakeLock Monthly"
        case .annualOffer: return "WakeLock Annual (offer)"
        }
    }
}

// MARK: - Weekly equivalent (a SUBORDINATE line; the billed amount stays most prominent)

public enum PriceMath {
    /// The per-week equivalent of `price` billed every `period`, rounded half-up to 2 decimals.
    /// 49.99/yr → 0.96, 9.99/mo → 2.31 (9.99 × 12 / 52), 29.99/yr → 0.58.
    public static func weeklyEquivalent(of price: Decimal, per period: SubscriptionPlan.Period) -> Decimal {
        var raw = price * period.perYear / 52
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 2, .plain)
        return rounded
    }

    /// Percentage saved by `price` versus `reference` (both per the same period), rounded down.
    /// 29.99 vs 49.99 → 40.
    public static func percentOff(price: Decimal, reference: Decimal) -> Int {
        guard reference > 0, price < reference else { return 0 }
        var raw = (reference - price) / reference * 100
        var rounded = Decimal()
        NSDecimalRound(&rounded, &raw, 0, .down)
        return NSDecimalNumber(decimal: rounded).intValue
    }
}

// MARK: - Facts from StoreKit (input)

/// Verified facts about the customer's subscription in the WakeLock group, copied out of
/// `Product.SubscriptionInfo.Status`, its `Transaction` and its `RenewalInfo`. Codable so the
/// last verified facts can be cached for an offline launch (display hint only).
public struct SubscriptionFacts: Codable, Equatable, Sendable {
    /// Mirrors `Product.SubscriptionInfo.RenewalState`.
    public enum Status: String, Codable, Sendable {
        case subscribed, inGracePeriod, inBillingRetry, expired, revoked
    }

    public var productID: String
    public var status: Status
    /// `Transaction.expirationDate`: end of the current period (for a free trial, the trial end).
    public var expirationDate: Date?
    /// `RenewalInfo.gracePeriodExpirationDate` (only while in the billing grace period).
    public var gracePeriodExpirationDate: Date?
    /// `Transaction.offer?.type == .introductory && offer?.paymentMode == .freeTrial`.
    public var isFreeTrial: Bool
    /// `RenewalInfo.willAutoRenew`.
    public var willAutoRenew: Bool
    /// `RenewalInfo.autoRenewPreference`: the product the next renewal will be.
    public var renewalProductID: String?
    /// `Transaction.ownershipType == .familyShared`.
    public var isFamilyShared: Bool
    /// `Transaction.revocationDate` (refund or Family Sharing removed).
    public var revocationDate: Date?

    public init(productID: String, status: Status, expirationDate: Date? = nil,
                gracePeriodExpirationDate: Date? = nil, isFreeTrial: Bool = false,
                willAutoRenew: Bool = true, renewalProductID: String? = nil,
                isFamilyShared: Bool = false, revocationDate: Date? = nil) {
        self.productID = productID
        self.status = status
        self.expirationDate = expirationDate
        self.gracePeriodExpirationDate = gracePeriodExpirationDate
        self.isFreeTrial = isFreeTrial
        self.willAutoRenew = willAutoRenew
        self.renewalProductID = renewalProductID
        self.isFamilyShared = isFamilyShared
        self.revocationDate = revocationDate
    }

    /// Lower is better: which status wins when the group returns several (e.g. own purchase
    /// plus a Family Sharing one).
    var rank: Int {
        if revocationDate != nil { return 5 }
        switch status {
        case .subscribed: return 0
        case .inGracePeriod: return 1
        case .inBillingRetry: return 2
        case .expired: return 3
        case .revoked: return 4
        }
    }

    /// The status that decides access out of everything StoreKit returned for the group.
    /// Ties go to the later expiration date.
    public static func best(of all: [SubscriptionFacts]) -> SubscriptionFacts? {
        all.min { a, b in
            if a.rank != b.rank { return a.rank < b.rank }
            return (a.expirationDate ?? .distantPast) > (b.expirationDate ?? .distantPast)
        }
    }
}

// MARK: - Access (output): the entitlement decision table

public enum SubscriptionAccess: Equatable, Codable, Sendable {
    /// Paying (or family-shared) and inside the current period.
    case active(productID: String, willAutoRenew: Bool, until: Date?)
    /// In the free trial of an introductory offer. `willAutoRenew == false` means the customer
    /// already cancelled: access continues until `endsAt`, and nothing is charged.
    case trial(productID: String, endsAt: Date, willAutoRenew: Bool)
    /// Billing failed, Apple is retrying, and the grace period (enabled in App Store Connect)
    /// still gives full access until `until`.
    case gracePeriod(until: Date)
    /// Billing failed and the grace period is over (or not enabled). Apple keeps retrying.
    case billingRetry
    /// Expired (cancelled, or billing retry gave up).
    case expired
    /// Refunded, or Family Sharing access removed.
    case revoked
    /// Never subscribed in this group.
    case none

    /// Resolves access from the best verified status.
    /// - Parameter isFresh: false when `facts` come from the offline cache. Then a period that
    ///   ended while the device was offline, on a subscription that was set to renew, is assumed
    ///   renewed (fail open): a slow or absent App Store must never lock out a paying customer.
    public static func resolve(_ facts: SubscriptionFacts?, now: Date, isFresh: Bool = true) -> SubscriptionAccess {
        guard let f = facts else { return .none }
        if f.revocationDate != nil || f.status == .revoked { return .revoked }
        switch f.status {
        case .subscribed:
            if let end = f.expirationDate, end <= now {
                // Fresh facts never say "subscribed" past the end; a stale cache can.
                if !isFresh && f.willAutoRenew {
                    return .active(productID: f.productID, willAutoRenew: true, until: nil)
                }
                return .expired
            }
            if f.isFreeTrial, let end = f.expirationDate {
                return .trial(productID: f.productID, endsAt: end, willAutoRenew: f.willAutoRenew)
            }
            return .active(productID: f.productID, willAutoRenew: f.willAutoRenew, until: f.expirationDate)
        case .inGracePeriod:
            if let until = f.gracePeriodExpirationDate, until > now { return .gracePeriod(until: until) }
            return .billingRetry
        case .inBillingRetry:
            return .billingRetry
        case .expired:
            return .expired
        case .revoked:
            return .revoked
        }
    }

    /// The ONLY thing a locked state restricts: arming mornings that are not armed yet.
    public var allowsArmingNewMornings: Bool {
        switch self {
        case .active, .trial, .gracePeriod: return true
        case .billingRetry, .expired, .revoked, .none: return false
        }
    }

    /// Active, trial, grace or billing retry: the customer holds a subscription in the group,
    /// so the paywall must not sell another one (3.1.2(b)) and the exit offer never shows.
    public var holdsSubscription: Bool {
        switch self {
        case .active, .trial, .gracePeriod, .billingRetry: return true
        case .expired, .revoked, .none: return false
        }
    }
}

/// Every user action that touches alarms, and whether an access state allows it. Written down
/// as code so the safety rules can't drift: only `.armNewMorning` is ever gated. A lapsed,
/// refunded or never-started subscription never stops a running or armed morning and never
/// blocks I'M UP, Emergency disarm, the test alarm or Settings.
public enum GatedAction: CaseIterable, Sendable {
    /// Arming a morning that has no alarms in AlarmKit yet. The ONLY gated action.
    case armNewMorning
    case keepRunningMorning
    case keepArmedMorning
    case imUp
    case emergencyDisarm
    case testAlarm
    case readSettings
    case editSettings
}

public enum AccessGate {
    /// Exhaustive on purpose: a new `GatedAction` must be classified here before it compiles.
    public static func allows(_ action: GatedAction, in access: SubscriptionAccess) -> Bool {
        switch action {
        case .armNewMorning:
            return access.allowsArmingNewMornings
        case .keepRunningMorning, .keepArmedMorning, .imUp, .emergencyDisarm, .testAlarm,
             .readSettings, .editSettings:
            return true
        }
    }
}

// MARK: - Exit offer gate (shown once, on paywall dismissal)

public enum ExitOfferGate {
    public struct Context: Equatable, Sendable {
        /// Persisted flag: the exit offer was already shown on this install.
        public var alreadyShown: Bool
        public var access: SubscriptionAccess
        /// Any verified transaction in the group ever (Transaction.all), including expired ones.
        /// The offer is for NEW customers only.
        public var hasEverSubscribed: Bool
        /// The A$29.99 product was returned by StoreKit (it is approved and on sale).
        public var offerProductAvailable: Bool
        /// A purchase is running or waiting for Ask to Buy approval.
        public var purchaseInFlight: Bool
        /// The screen being dismissed IS the exit offer (never chain a second offer).
        public var dismissingExitOffer: Bool

        public init(alreadyShown: Bool, access: SubscriptionAccess, hasEverSubscribed: Bool,
                    offerProductAvailable: Bool, purchaseInFlight: Bool = false,
                    dismissingExitOffer: Bool = false) {
            self.alreadyShown = alreadyShown
            self.access = access
            self.hasEverSubscribed = hasEverSubscribed
            self.offerProductAvailable = offerProductAvailable
            self.purchaseInFlight = purchaseInFlight
            self.dismissingExitOffer = dismissingExitOffer
        }
    }

    public static func shouldShow(_ c: Context) -> Bool {
        !c.alreadyShown
            && !c.dismissingExitOffer
            && !c.purchaseInFlight
            && c.offerProductAvailable
            && !c.hasEverSubscribed
            && !c.access.holdsSubscription
    }
}

// MARK: - Trial-ending reminder (local notification, no server)

public enum TrialReminder {
    /// Owner decision: remind 24 hours before the trial ends.
    public static let defaultLeadTime: TimeInterval = 24 * 3600
    /// Don't schedule a reminder that would fire within this long (or in the past).
    public static let minimumNotice: TimeInterval = 5 * 60
    public static let notificationID = "subs.trialEndingReminder"

    /// When to fire, or nil when no reminder should be scheduled (not in a trial, already
    /// cancelled so nothing will be charged, or too late).
    public static func fireDate(for access: SubscriptionAccess, now: Date,
                                leadTime: TimeInterval = defaultLeadTime) -> Date? {
        guard case .trial(_, let endsAt, let willAutoRenew) = access, willAutoRenew else { return nil }
        let fire = endsAt.addingTimeInterval(-leadTime)
        guard fire.timeIntervalSince(now) >= minimumNotice else { return nil }
        return fire
    }

    public static let title = "Your free trial ends tomorrow"

    /// `price` is `Product.displayPrice` of the product it renews to (e.g. "A$49.99").
    public static func body(price: String, period: SubscriptionPlan.Period) -> String {
        "Your WakeLock trial ends in 24 hours. Then it renews at \(price)/\(period.rawValue). "
            + "Not for you? Cancel any time in Settings → Apple Account → Subscriptions."
    }
}

// MARK: - Paywall disclosure copy (Guideline 3.1.2, Schedule 2 of the DPLA)

/// The words around each plan's buy button. The billed amount (`priceLine`) must be the most
/// prominent pricing element; the weekly equivalent is subordinate. Trial wording appears ONLY
/// when StoreKit reports `isEligibleForIntroOffer == true` for the group.
public struct PaywallCopy: Equatable, Sendable {
    public var priceLine: String
    public var subordinateLine: String
    public var callToAction: String
    public var legal: String

    public static let legalLinks = "Terms of Use (EULA) · Privacy Policy · Restore Purchases"

    /// - Parameters:
    ///   - price: `Product.displayPrice` (localized, e.g. "A$49.99").
    ///   - weekly: the weekly equivalent formatted with `Product.priceFormatStyle` (e.g. "A$0.96").
    ///   - trialEligible: `Product.SubscriptionInfo.isEligibleForIntroOffer` and an intro offer exists.
    public static func make(plan: SubscriptionPlan, price: String, weekly: String,
                            trialEligible: Bool) -> PaywallCopy {
        let unit = plan.period.rawValue
        let every = plan.period == .year ? "every year" : "every month"
        let trial = trialEligible && plan.trialDays > 0
        let days = plan.trialDays
        if trial {
            return PaywallCopy(
                priceLine: "\(days) days free, then \(price)/\(unit)",
                subordinateLine: "\(weekly)/week, billed \(price) \(every)",
                callToAction: "Start \(days)-day free trial",
                legal: "Free for \(days) days, then \(price) per \(unit). Payment is charged to your Apple Account "
                    + "when the trial ends unless you cancel at least 24 hours before it ends. The subscription "
                    + "renews automatically at \(price) \(every) unless cancelled at least 24 hours before the end "
                    + "of the current period. Manage or cancel any time in Settings → Apple Account → Subscriptions.")
        }
        return PaywallCopy(
            priceLine: "\(price)/\(unit)",
            subordinateLine: "\(weekly)/week, billed \(price) \(every)",
            callToAction: "Subscribe for \(price)/\(unit)",
            legal: "\(price) per \(unit), charged to your Apple Account when you confirm. The subscription renews "
                + "automatically at \(price) \(every) unless cancelled at least 24 hours before the end of the "
                + "current period. Manage or cancel any time in Settings → Apple Account → Subscriptions.")
    }
}
