// Pure entitlement logic for the (prepared, not yet active) lifetime unlock and 7-day trial.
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

    /// Resolves the state from verified App Store facts.
    /// - Parameters:
    ///   - lifetimeOwned: a verified, unrevoked lifetime transaction exists.
    ///   - trialStart: purchase date of the verified, unrevoked $0 trial transaction, if any.
    ///   - now: the current time.
    ///   - trialDays: trial length in calendar days.
    ///   - calendar: the customer's calendar (time zone matters for DST).
    public static func resolve(lifetimeOwned: Bool,
                               trialStart: Date?,
                               now: Date,
                               trialDays: Int = 7,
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
    /// started explicitly after its terms are shown, so the paywall's "Start 7-day free trial" is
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
}

/// Every user action that touches alarms, and whether a given entitlement state allows it.
/// Written down as code so the safety rules can't drift: only `.armNewMorning` is ever gated.
public enum GatedAction: CaseIterable, Sendable {
    /// Arming a morning that has no alarms in AlarmKit yet.
    case armNewMorning
    /// Keeping (topping up, re-arming after a sound change) a morning that is already armed.
    case keepArmedMorning
    case imUp
    case emergencyDisarm
    case testAlarm
    case readSettings
    case editSettings
}

public enum EntitlementGate {
    public static func allows(_ action: GatedAction, in state: EntitlementState) -> Bool {
        switch action {
        case .armNewMorning:
            return state.allowsArmingNewMornings
        case .keepArmedMorning, .imUp, .emergencyDisarm, .testAlarm, .readSettings, .editSettings:
            return true
        }
    }
}
