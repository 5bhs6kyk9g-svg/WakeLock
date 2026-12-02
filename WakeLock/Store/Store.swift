// StoreKit 2 layer for the one-time lifetime unlock and the $0 "3-Day Trial" (App Review 3.1.1).
// Prepared, NOT active: `Store.isEnabled` is false, so `state` is always `.unlocked` and nothing
// here touches StoreKit. WakeLockApp creates one Store for the environment, but every view that
// reads it (Home trial line, Settings lifetime rows, onboarding trial page) is guarded by
// `Store.isEnabled`, and the engine is not gated yet. See docs/MONETISATION.md.
import Foundation
import StoreKit

@MainActor
final class Store: ObservableObject {
    // Payments are prepared but OFF until the owner approves
    static let isEnabled = false

    enum Products {
        /// Non-consumable, US$9.99, Family Sharing on (see MONETISATION.md §6).
        static let lifetime = "com.wakelock.app74fca0.lifetime"
        /// Non-consumable, Price Tier 0 ($0), display name "3-Day Trial", Family Sharing off.
        /// Its verified transaction date is the trial start (survives reinstall; see MONETISATION.md §1).
        static let trial = "com.wakelock.app74fca0.trial3d"
        static let all: [String] = [lifetime, trial]
    }

    /// Trial length in calendar days. Non-consumables never auto-charge: nothing is billed when it ends.
    static let trialDays = EntitlementState.defaultTrialDays

    @Published private(set) var state: EntitlementState
    @Published private(set) var products: [String: Product] = [:]
    @Published private(set) var isLoadingProducts = false
    @Published private(set) var isPurchasing = false
    /// Something went wrong and the customer should know (shown on the paywall).
    @Published var errorMessage: String?
    /// Neutral information, e.g. "waiting for approval" (Ask to Buy) or "nothing to restore".
    @Published var notice: String?
    /// True once `state` comes from a fresh read of verified App Store transactions in this launch
    /// (as opposed to the offline cache or the initial guess).
    @Published private(set) var hasFreshResult = false

    /// Verified facts behind `state`; persisted so an offline launch shows the last known state.
    private struct Snapshot: Codable, Equatable {
        var lifetimeOwned: Bool
        var trialStart: Date?
    }

    private var snapshot: Snapshot?
    private let defaults: UserDefaults
    private let calendar: Calendar
    private static let cacheKey = "store.entitlementSnapshot.v1"
    // Read by the nonisolated deinit; only ever written once, in init, on the main actor.
    nonisolated(unsafe) private var updatesTask: Task<Void, Never>?

    init(defaults: UserDefaults = .standard, calendar: Calendar = .current) {
        self.defaults = defaults
        self.calendar = calendar
        guard Self.isEnabled else {
            state = .unlocked
            return
        }
        let cached = Self.loadCache(from: defaults)
        snapshot = cached
        if let cached {
            state = EntitlementState.resolve(lifetimeOwned: cached.lifetimeOwned, trialStart: cached.trialStart,
                                             now: Date(), trialDays: Self.trialDays, calendar: calendar)
        } else {
            state = .trialAvailable
        }
        // Start listening at launch (Transaction.updates docs): Ask to Buy approvals, purchases on
        // other devices, refunds and Family Sharing changes arrive here.
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handle(update: result)
            }
        }
        Task { [weak self] in
            await self?.refreshEntitlements()
        }
    }

    deinit {
        updatesTask?.cancel()
    }

    // MARK: - Gating (what the engine will read once activated)

    /// The single input the AlarmEngine will read before arming mornings that are not armed yet.
    /// Fails open: until this launch has a determination (fresh or cached), arming is allowed, so
    /// a slow or broken StoreKit can never stop a paying customer's alarms.
    var allowsArmingNewMornings: Bool {
        guard Self.isEnabled else { return true }
        guard hasFreshResult || snapshot != nil else { return true }
        return state.allowsArmingNewMornings
    }

    /// The state at `now`, resolved from the last verified facts (so a label shown under a
    /// TimelineView follows the clock without mutating `state` during a view update).
    func resolvedState(at now: Date) -> EntitlementState {
        guard Self.isEnabled else { return .unlocked }
        guard let snapshot else { return state }
        return EntitlementState.resolve(lifetimeOwned: snapshot.lifetimeOwned, trialStart: snapshot.trialStart,
                                        now: now, trialDays: Self.trialDays, calendar: calendar)
    }

    /// "Trial · 2 days left" / "Trial · ends today", or nil when no trial is running.
    func trialLabel(at now: Date) -> String? {
        resolvedState(at: now).trialLabel(now: now, calendar: calendar)
    }

    var lifetimeProduct: Product? { products[Products.lifetime] }
    var trialProduct: Product? { products[Products.trial] }

    // MARK: - Products

    func loadProducts() async {
        guard Self.isEnabled, !isLoadingProducts else { return }
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let list = try await Product.products(for: Products.all)
            products = Dictionary(list.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
            if products[Products.lifetime] == nil {
                errorMessage = "The App Store didn't return the unlock right now. Check your connection and try again."
            }
        } catch {
            errorMessage = "Couldn't reach the App Store. Check your connection and try again."
        }
    }

    // MARK: - Purchase

    /// Buys `product` (the lifetime unlock, or the $0 trial). Returns true when it was unlocked now.
    @discardableResult
    func purchase(_ product: Product) async -> Bool {
        guard Self.isEnabled, !isPurchasing else { return false }
        isPurchasing = true
        errorMessage = nil
        notice = nil
        defer { isPurchasing = false }
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    await refreshEntitlements()
                    return true
                case .unverified(_, _):
                    // Never grant on an unverified transaction. Left unfinished, so StoreKit
                    // re-delivers it through Transaction.updates if it verifies later.
                    errorMessage = "The App Store couldn't confirm this purchase, so nothing was unlocked. Try Restore purchase."
                    return false
                }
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

    // MARK: - Restore

    /// User-initiated only: `AppStore.sync()` may ask the customer to sign in.
    func restore() async {
        guard Self.isEnabled, !isPurchasing else { return }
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
        await refreshEntitlements()
        if errorMessage == nil, !state.isUnlocked {
            notice = "No lifetime unlock found for this Apple Account."
        }
    }

    // MARK: - Entitlements

    /// Re-reads verified, unrevoked transactions and recomputes `state`. A fresh result always
    /// replaces the cache, in both directions (a refund removes the unlock).
    func refreshEntitlements() async {
        guard Self.isEnabled else {
            state = .unlocked
            return
        }
        var lifetimeOwned = false
        var trialStart: Date?
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.revocationDate == nil else { continue }
            switch transaction.productID {
            case Products.lifetime:
                lifetimeOwned = true
            case Products.trial:
                // The earliest date on record: `purchaseDate` can be a restore date, so the
                // original purchase date stops a restore from restarting the trial.
                let start = min(transaction.purchaseDate, transaction.originalPurchaseDate)
                trialStart = min(trialStart ?? start, start)
            default:
                break
            }
        }
        let fresh = Snapshot(lifetimeOwned: lifetimeOwned, trialStart: trialStart)
        snapshot = fresh
        hasFreshResult = true
        Self.saveCache(fresh, to: defaults)
        recompute()
    }

    /// Recomputes `state` from the last verified facts (e.g. when the app becomes active, so the
    /// days-left count and the trial end follow the clock).
    func recompute(now: Date = Date()) {
        guard Self.isEnabled else {
            state = .unlocked
            return
        }
        guard let snapshot else { return }
        state = EntitlementState.resolve(lifetimeOwned: snapshot.lifetimeOwned, trialStart: snapshot.trialStart,
                                         now: now, trialDays: Self.trialDays, calendar: calendar)
    }

    private func handle(update result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            await transaction.finish()
            await refreshEntitlements()
        case .unverified(_, _):
            // Ignored: never grant on an unverified transaction.
            break
        }
    }

    // MARK: - Offline cache (display hint only, never proof of purchase)

    private static func loadCache(from defaults: UserDefaults) -> Snapshot? {
        guard let data = defaults.data(forKey: cacheKey) else { return nil }
        return try? JSONDecoder().decode(Snapshot.self, from: data)
    }

    private static func saveCache(_ snapshot: Snapshot, to defaults: UserDefaults) {
        if let data = try? JSONEncoder().encode(snapshot) {
            defaults.set(data, forKey: cacheKey)
        }
    }
}
