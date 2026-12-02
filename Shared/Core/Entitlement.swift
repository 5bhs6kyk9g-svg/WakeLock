// Pure entitlement logic for the (prepared, not yet active) lifetime unlock and 3-day trial.
// No StoreKit here: WakeLock/Store/Store.swift reads the App Store and feeds the facts in,
// so the rules can be unit tested with `swift test`. See docs/MONETISATION.md.
import Foundation

/// What the customer may do with WakeLock right now.
public enum EntitlementState: Equatable, Hashable, Codable, Sendable {
    /// The lifetime unlock is owned (bought, restored or shared through Family Sharing).
    case unlocked
    /// The free trial is running. `daysLeft` is 1...trialDays (never 0 or negative while running);
    /// `endsAt` is the trial start plus `trialDays` calendar days (same wall-clock time, DST-safe).
    case trial(daysLeft: Int, endsAt: Date)
    /// No trial started yet and nothing bought.
    case trialAvailable
    /// The trial has ended and nothing was bought.
    case expired

    /// Default trial length in calendar days (the $0 "3-Day Trial" non-consumable).
    public static let defaultTrialDays = 3

    /// Resolves the state from verified App Store facts.
    /// - Parameters:
    ///   - lifetimeOwned: a verified, unrevoked lifetime transaction exists.
    ///   - trialStart: the earlier of `purchaseDate` and `originalPurchaseDate` of the verified,
    ///     unrevoked $0 trial transaction, if any (survives reinstall and other devices).
    ///   - now: the current time.
    ///   - trialDays: trial length in calendar days.
    ///   - calendar: the customer's calendar (time zone matters for DST).
    public static func resolve(lifetimeOwned: Bool,
                               trialStart: Date?,
                               now: Date,
                               trialDays: Int = EntitlementState.defaultTrialDays,
                               calendar: Calendar) -> EntitlementState {
        if lifetimeOwned { return .unlocked }
        guard let recorded = trialStart else { return .trialAvailable }
        let days = max(trialDays, 1)
        // Clock set backwards (or a start date "in the future"): treat it as day 0 of the trial,
        // never as more than `days` left and never as a negative count.
        let start = min(recorded, now)
        let endsAt = calendar.date(byAdding: .day, value: days, to: start)
            ?? start.addingTimeInterval(TimeInterval(days) * 86_400)
        guard now < endsAt else { return .expired }
        // Whole calendar days elapsed since the start (a 23 h or 25 h DST day still counts as one).
        let elapsed = calendar.dateComponents([.day], from: start, to: now).day ?? 0
        let daysLeft = min(max(days - elapsed, 1), days)
        return .trial(daysLeft: daysLeft, endsAt: endsAt)
    }

    /// The ONLY thing a locked state restricts: arming mornings that are not already armed.
    /// `.trialAvailable` is locked too: the guideline (App Review 3.1.1) requires the trial to be
    /// started explicitly after its terms are shown, so the paywall's "Try free for 3 days" is
    /// the way in. Alarms already armed are never touched; see `EntitlementGate`.
    public var allowsArmingNewMornings: Bool {
        switch self {
        case .unlocked, .trial: return true
        case .trialAvailable, .expired: return false
        }
    }

    public var isUnlocked: Bool { self == .unlocked }

    /// Days left in a running trial, otherwise nil.
    public var trialDaysLeft: Int? {
        if case .trial(let daysLeft, _) = self { return daysLeft }
        return nil
    }

    /// The unobtrusive remaining-trial label (Home footnote, Settings row): "Trial · 2 days left",
    /// "Trial · 1 day left", or "Trial · ends today" once `endsAt` falls on today's calendar date.
    /// nil when no trial is running. Resolve with the same `now` first so the count is current.
    public func trialLabel(now: Date, calendar: Calendar) -> String? {
        guard case .trial(let daysLeft, let endsAt) = self else { return nil }
        if endsAt <= now || calendar.isDate(endsAt, inSameDayAs: now) { return "Trial · ends today" }
        return daysLeft == 1 ? "Trial · 1 day left" : "Trial · \(daysLeft) days left"
    }
}

/// Every user action that touches alarms, and whether a given entitlement state allows it.
/// Written down as code so the safety rules can't drift: only `.armNewMorning` is ever gated.
/// Expiry (or a refund, or a trial never started) never stops a running or armed morning and
/// never blocks I'M UP, Emergency disarm, the test alarm or Settings. See docs/MONETISATION.md §3.
public enum GatedAction: CaseIterable, Sendable {
    /// Arming a morning that has no alarms in AlarmKit yet. The ONLY gated action.
    case armNewMorning
    /// A morning that is ringing or running right now: it always runs to the end (or to I'M UP).
    case keepRunningMorning
    /// Keeping (topping up, re-arming after a sound change) a morning that is already armed.
    case keepArmedMorning
    case imUp
    case emergencyDisarm
    case testAlarm
    case readSettings
    case editSettings
}

public enum EntitlementGate {
    /// Exhaustive on purpose: a new `GatedAction` must be classified here before it compiles.
    public static func allows(_ action: GatedAction, in state: EntitlementState) -> Bool {
        switch action {
        case .armNewMorning:
            return state.allowsArmingNewMornings
        case .keepRunningMorning, .keepArmedMorning, .imUp, .emergencyDisarm, .testAlarm,
             .readSettings, .editSettings:
            // Safety: never gated, in any state (unlocked, trial, trialAvailable, expired).
            return true
        }
    }
}
