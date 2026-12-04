// Direction 2 onboarding paywall (Figma PW-A 54:2958, PW-B 54:4845, PW-M 54:3036, PW-I 54:3110,
// PW-X 54:4994, PW-1 54:3184, SE 54:5050), revised after the customer review. Pure, tested.
//
// Owner decisions (DECISIONS #2, #9): no free tier; annual A$49.99 with a 3-day free trial
// (default), monthly A$9.99; the exit offer's pricing is DEFERRED (its screen stays behind the
// separate `exitOffer` flag, default OFF, and shows StoreKit's own price, never a hard-coded one).
//
// Rules this model enforces:
//  - It sells WakeLock's own system, not Screen Time access (Guideline 4.10;
//    docs/validation/family-controls/APPLICATION.md §2.3). Blocking is only described as
//    available when it is; otherwise "when Apple approves" (REVIEW #2).
//  - The billed price is the most prominent price; the weekly figure is subordinate; trial words
//    only when StoreKit says the person is eligible (PaywallCopy, Subscription.swift).
//  - A charge-date timeline ("Today · nothing charged" → "Thu 10 Dec · A$49.99") on every
//    variant (REVIEW #10, "Show the charge date on PW-A too").
//  - Every exit states its consequence first: the alarm is not armed (REVIEW #10, F5).
//  - No countdowns, no fake scarcity, no "% off" on the exit offer.
import Foundation

public struct OnboardingPaywallInputs: Equatable, Sendable {
    public var path: OnboardingPath
    /// "6:30 AM": the person's first alarm.
    public var wakeText: String
    public var selected: SubscriptionPlan
    /// StoreKit `isEligibleForIntroOffer` (and the product has a free-trial intro offer).
    public var trialEligible: Bool
    /// `Product.displayPrice` per plan (nil until StoreKit returns the product).
    public var displayPrice: [SubscriptionPlan: String]
    /// The weekly equivalent per plan, formatted with the product's price format.
    public var weeklyPrice: [SubscriptionPlan: String]
    /// `Product.price` per plan, for the savings line.
    public var price: [SubscriptionPlan: Decimal]
    public var distractions: DistractionAvailability
    /// The wake sequence length, for the alarm row ("for up to 15 min").
    public var alarmDurationMinutes: Int
    public var now: Date
    public var calendar: Calendar
    public var locale: Locale

    public init(path: OnboardingPath, wakeText: String, selected: SubscriptionPlan = .annual, trialEligible: Bool,
                displayPrice: [SubscriptionPlan: String], weeklyPrice: [SubscriptionPlan: String] = [:],
                price: [SubscriptionPlan: Decimal] = [:], distractions: DistractionAvailability,
                alarmDurationMinutes: Int = 15, now: Date, calendar: Calendar, locale: Locale = Locale(identifier: "en_AU")) {
        self.path = path
        self.wakeText = wakeText
        self.selected = selected
        self.trialEligible = trialEligible
        self.displayPrice = displayPrice
        self.weeklyPrice = weeklyPrice
        self.price = price
        self.distractions = distractions
        self.alarmDurationMinutes = alarmDurationMinutes
        self.now = now
        self.calendar = calendar
        self.locale = locale
    }
}

public struct OnboardingPaywallModel: Equatable, Sendable {
    public struct ValueRow: Equatable, Sendable, Identifiable {
        public var id: String
        public var title: String
        public var detail: String
        /// False = not available yet (drawn muted, with "Later").
        public var availableNow: Bool
    }

    public struct TimelineStep: Equatable, Sendable, Identifiable {
        public var id: String
        /// "Today", "Wed 9 Dec", "Thu 10 Dec".
        public var when: String
        public var text: String
    }

    /// LI/Plan Card (11:742): big billed price, then the trial / weekly lines (Figma PW-A).
    public struct PlanOption: Equatable, Sendable, Identifiable {
        public var id: SubscriptionPlan { plan }
        public var plan: SubscriptionPlan
        public var title: String
        /// "3-DAY TRIAL" tag (annual, eligible only).
        public var tag: String?
        /// The billed price, most prominent: "A$49.99 / year". "Loading price…" until StoreKit answers.
        public var price: String
        /// "3-day free trial, then A$49.99 a year" (eligible) / "No free trial · about A$2.31 a week".
        public var lines: [String]
        /// "Save 58% vs monthly" (annual only, factual; REVIEW "Paywall details").
        public var badge: String?
        public var accessibilityLabel: String {
            ([title, price] + lines + [badge].compactMap { $0 }).joined(separator: ". ")
        }
    }

    public var eyebrow: String
    public var headline: String
    public var subhead: String
    public var values: [ValueRow]
    public var plans: [PlanOption]
    public var timeline: [TimelineStep]
    /// One line under the plans (Figma PW-A): "Nothing charged today · A$49.99 on Thu 10 Dec".
    public var chargeSummary: String?
    /// Copy for the selected plan (nil until its product loads: the buy button stays disabled).
    public var copy: PaywallCopy?
    /// What closing leaves (there is no free tier).
    public var withoutSubscription: String
    /// The close confirmation (title, message, the two buttons).
    public var closeTitle: String
    public var closeMessage: String
    public var closeConfirm: String
    public var closeCancel: String

    public static let termsURL = "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/"
}

public enum OnboardingPaywall {
    public static func model(_ i: OnboardingPaywallInputs) -> OnboardingPaywallModel {
        let headline = i.path == .fast ? "Keep your \(i.wakeText)." : "Keep the day you just designed."
        let subhead = i.path == .fast
            ? "WakeLock arms your alarm and keeps it armed, every morning you chose."
            : "WakeLock arms your mornings, plans your nights and keeps your record."
        // WakeLock's own system first (Guideline 4.10); blocking only as available (REVIEW #2).
        let d = OnboardingCopy.paywallDistractionRow(i.distractions)
        let values: [OnboardingPaywallModel.ValueRow] = [
            .init(id: "alarm", title: "Wake on time",
                  detail: "Silent pulses for up to \(i.alarmDurationMinutes) min, until you hold I'M UP.", availableNow: true),
            .init(id: "sleep", title: "Protect your sleep schedule",
                  detail: "Bedtime and wind down follow your wake time.", availableNow: true),
            .init(id: "distractions", title: d.title, detail: d.detail, availableNow: i.distractions.availableNow),
        ]

        let plans = [SubscriptionPlan.annual, .monthly].map { plan -> OnboardingPaywallModel.PlanOption in
            let title = plan == .annual ? "Annual" : "Monthly"
            let trial = i.trialEligible && plan.trialDays > 0
            guard let price = i.displayPrice[plan] else {
                return .init(plan: plan, title: title, tag: nil, price: "Loading price…", lines: [], badge: nil)
            }
            let unit = plan.period.rawValue
            let weekly = i.weeklyPrice[plan]
            var lines: [String] = []
            if plan == .annual {
                if trial { lines.append("\(plan.trialDays)-day free trial, then \(price) a \(unit)") }
                if let weekly { lines.append("About \(weekly) a week, billed yearly") }
            } else if let weekly {
                lines.append(i.trialEligible ? "No free trial · about \(weekly) a week" : "About \(weekly) a week, billed monthly")
            }
            return .init(plan: plan, title: title, tag: trial ? "\(plan.trialDays)-DAY TRIAL" : nil,
                         price: "\(price) / \(unit)", lines: lines,
                         badge: plan == .annual ? savingsBadge(i) : nil)
        }

        let copy = i.displayPrice[i.selected].map {
            PaywallCopy.make(plan: i.selected, price: $0, weekly: i.weeklyPrice[i.selected] ?? "",
                             trialEligible: i.trialEligible)
        }

        return OnboardingPaywallModel(
            eyebrow: "WAKELOCK",
            headline: headline,
            subhead: subhead,
            values: values,
            plans: plans,
            timeline: timeline(i),
            chargeSummary: chargeSummary(i),
            copy: copy,
            withoutSubscription: "Without a subscription: test alarms only. If you close this, your \(i.wakeText) isn't armed.",
            closeTitle: "Close without subscribing?",
            closeMessage: closeConsequence(wakeText: i.wakeText),
            closeConfirm: "Close, alarm not armed",
            closeCancel: "Stay")
    }

    /// The consequence of closing, said before the exit (paywall close, exit-offer "No thanks").
    public static func closeConsequence(wakeText: String) -> String {
        "Your \(wakeText) alarm is saved but not armed, so it won't ring. Test alarms still work."
    }

    /// "Nothing charged today · A$49.99 on Thu 10 Dec" (trial) / "A$9.99 charged today, then monthly".
    public static func chargeSummary(_ i: OnboardingPaywallInputs) -> String? {
        guard let price = i.displayPrice[i.selected] else { return nil }
        let trial = i.trialEligible && i.selected.trialDays > 0
        guard trial else {
            return "\(price) charged today\(D2Format.separator)then \(i.selected.period == .year ? "yearly" : "monthly")"
        }
        let end = i.calendar.date(byAdding: .day, value: i.selected.trialDays, to: i.now) ?? i.now
        return "Nothing charged today\(D2Format.separator)\(price) on \(dayLabel(end, i))"
    }

    /// "Save 58% vs monthly": annual vs 12 × monthly, rounded down. Nil without both prices.
    static func savingsBadge(_ i: OnboardingPaywallInputs) -> String? {
        guard let annual = i.price[.annual], let monthly = i.price[.monthly] else { return nil }
        let pct = PriceMath.percentOff(price: annual, reference: monthly * 12)
        return pct > 0 ? "Save \(pct)% vs monthly" : nil
    }

    /// The charge-date timeline for the selected plan.
    public static func timeline(_ i: OnboardingPaywallInputs) -> [OnboardingPaywallModel.TimelineStep] {
        guard let price = i.displayPrice[i.selected] else { return [] }
        let unit = i.selected.period.rawValue
        let trial = i.trialEligible && i.selected.trialDays > 0
        guard trial else {
            return [.init(id: "today", when: "Today",
                          text: "\(price) charged, then every \(unit) until you cancel.")]
        }
        let days = i.selected.trialDays
        let end = i.calendar.date(byAdding: .day, value: days, to: i.now) ?? i.now
        let reminder = i.calendar.date(byAdding: .day, value: -1, to: end) ?? i.now
        return [
            .init(id: "today", when: "Today", text: "Full access. Nothing charged."),
            .init(id: "reminder", when: dayLabel(reminder, i), text: "A reminder the day before, if notifications are on."),
            .init(id: "charge", when: dayLabel(end, i),
                  text: "\(price) charged, then every \(unit). Cancel before this to pay nothing."),
        ]
    }

    /// "Thu 10 Dec".
    public static func dayLabel(_ date: Date, _ i: OnboardingPaywallInputs) -> String {
        let f = DateFormatter()
        f.calendar = i.calendar
        f.timeZone = i.calendar.timeZone
        f.locale = i.locale
        f.dateFormat = "EEE d MMM"
        return f.string(from: date)
    }

    /// Whether the onboarding paywall is part of the flow at all. Subscriptions OFF
    /// (`SubscriptionStore.isActive == false`) → skipped (dev preview only). A person who already
    /// holds a subscription in the group is never sold another (3.1.2(b)).
    public static func isShown(subscriptionsActive: Bool, access: SubscriptionAccess) -> Bool {
        subscriptionsActive && !access.holdsSubscription
    }
}

// MARK: - Exit offer (PW-X; flag `exitOffer`, default OFF — pricing deferred)

public struct OnboardingExitOfferModel: Equatable, Sendable {
    public var headline: String
    public var priceLine: String
    public var subordinateLine: String
    public var callToAction: String
    public var legal: String
    public var noThanks: String
    public var noThanksConsequence: String

    /// `price` is StoreKit's `displayPrice` for the offer product (never hard-coded: the owner
    /// has not set the exit-offer price yet). Copy says "/year", never "first year" (ROADMAP R16).
    public static func make(price: String, weekly: String, trialEligible: Bool, wakeText: String) -> OnboardingExitOfferModel {
        let c = PaywallCopy.make(plan: .annualOffer, price: price, weekly: weekly, trialEligible: trialEligible)
        return OnboardingExitOfferModel(
            headline: "One more option, shown once.",
            priceLine: c.priceLine,
            subordinateLine: c.subordinateLine,
            callToAction: c.callToAction,
            legal: c.legal,
            noThanks: "No thanks",
            noThanksConsequence: OnboardingPaywall.closeConsequence(wakeText: wakeText))
    }
}
