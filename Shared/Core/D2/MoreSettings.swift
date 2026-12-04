// Direction 2 · Settings (D1 S1 54:6893, S2 54:6995; shared screens board 55:4961). Pure and
// Linux-testable: the five groups, the guidance-line setting and the subscription row value.
// Source: NAVIGATION.md §0 rule 4 ("Settings stops being a junk drawer"), DECISIONS #5 (Settings
// hides the tab bar) and #6 (daily philosophy ON by default).
import Foundation

public enum MoreSettings {
    /// Exactly five groups, in this order (Figma S1). Nothing else sits at the top level.
    public enum Group: String, CaseIterable, Sendable {
        case account
        case commitmentDefaults
        case permissionsReadiness
        case emergencySafety
        case aboutHelp

        public var title: String {
            switch self {
            case .account: return "Account & subscription"
            case .commitmentDefaults: return "Commitment defaults"
            case .permissionsReadiness: return "Permissions & readiness"
            case .emergencySafety: return "Emergency & safety"
            case .aboutHelp: return "About & help"
            }
        }
    }

    // MARK: Guidance lines

    /// UserDefaults key for "Guidance lines" (Settings › Commitment defaults). Default ON.
    public static let guidanceEnabledKey = "d2.guidanceLines.enabled"
    public static let guidanceDefault = true

    /// Whether a guidance line shows. Turning guidance off hides the calm environment-design
    /// lines only: critical warnings (alarm not armed, Alarms permission off, Blocking off,
    /// lights out without a confirmed test alarm) always show (Figma S1 "Warnings about alarms
    /// always show").
    public static func showsGuidance(isCritical: Bool, enabled: Bool) -> Bool {
        isCritical || enabled
    }

    // MARK: Subscription row

    /// The value on Settings › Subscription. `enabled` is `SubscriptionStore.isActive`; while
    /// payments are off the row says so instead of inventing a plan.
    public static func subscriptionValue(_ access: SubscriptionAccess, enabled: Bool) -> String {
        guard enabled else { return "Not offered yet" }
        switch access {
        case .active(let productID, _, _), .trial(let productID, _, _):
            let trial: Bool
            if case .trial = access { trial = true } else { trial = false }
            let plan = SubscriptionPlan.allCases.first { $0.productID == productID }
            let name = plan.map { $0.period == .month ? "Monthly" : "Annual" } ?? "Active"
            return trial ? "\(name) · trial" : name
        case .gracePeriod: return "Billing issue"
        case .billingRetry: return "Billing issue"
        case .expired: return "Expired"
        case .revoked: return "Ended"
        case .none: return "None"
        }
    }

    /// The one rule shown on the subscription page, in plain words (Figma S2).
    public static let alwaysFreeLine = "Always free, with or without a subscription: running and armed mornings, I'M UP, Emergency, Test alarm and Settings."
    public static let cancelLine = "Cancel any time in Settings › Apple Account › Subscriptions. Access continues to the end of the period."

    // MARK: Emergency & safety

    /// Subtitle of Settings › Emergency. States what the EXISTING production disarm does
    /// (`emergencyDisarm()` = `.allFuture`): every WakeLock alarm stops and arming pauses.
    /// Blocking and Desk Lock keep their own exits, so it never says "locks".
    public static let emergencySubtitle = "Stops every WakeLock alarm and pauses arming. Recorded."
}
