// Paywall for the lifetime unlock and the $0 "3-Day Trial" (Figma 08 · Monetisation:
// M1 Paywall · Trial available 36:7, M2 Paywall · Trial ended 36:67), and the onboarding trial page
// (M3 Onboarding · Start your trial 36:127). Payments are off (`Store.isEnabled`): nothing presents
// these views until the flag is turned on.
//
// App Review 3.1.1: before the trial starts the customer sees its duration (3 days), what stops
// afterwards (arming new mornings) and the downstream charge (the one-time `displayPrice`).
// Non-consumables never auto-charge, and the copy says so.
import StoreKit
import SwiftUI
import UIKit

struct PaywallView: View {
    @ObservedObject var store: Store
    var onClose: () -> Void

    /// Apple's standard licensed application end user licence agreement.
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize: CGFloat = 40
    @State private var pending: PendingAction?

    private enum PendingAction { case lifetime, trial, restore }

    var body: some View {
        ZStack(alignment: .topTrailing) {
            if store.state.isUnlocked {
                purchased
                    .transition(.opacity)
            } else {
                offer
            }
            CloseCircleButton(action: onClose)
                .padding(.trailing, 12)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .wlSheet()
        .animation(.easeInOut(duration: 0.25), value: store.state.isUnlocked)
        .task { await store.loadProducts() }
        .onChange(of: store.state.isUnlocked) { _, unlocked in
            if unlocked { UIAccessibility.post(notification: .screenChanged, argument: nil) }
        }
    }

    // MARK: - M1 / M2

    private var trialEnded: Bool { store.state == .expired }

    private var offer: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ShackleClockMark(size: 36)
                        .padding(.top, 64)
                    if trialEnded {
                        // M2: the trial has ended, no trial button.
                        Eyebrow(text: "Your \(Store.trialDays)-day trial has ended", color: .ember)
                            .padding(.top, 28)
                    } else if let label = store.trialLabel(at: Date()) {
                        Eyebrow(text: label)
                            .padding(.top, 28)
                    }
                    Text("Keep waking up. Not your partner.")
                        .font(.system(size: headlineSize, weight: .light))
                        .foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, trialEnded || store.trialLabel(at: Date()) != nil ? 10 : 28)
                    VStack(alignment: .leading, spacing: 18) {
                        FeatureLine(icon: "applewatch", title: "Silent on your wrist",
                                    detail: "Vibration only. Nobody else hears it.")
                        FeatureLine(icon: "arrow.triangle.2.circlepath", title: "Keeps going until you're up",
                                    detail: "Stopping one pulse doesn't end the morning.")
                        FeatureLine(icon: "checkmark", title: "One purchase, yours for life",
                                    detail: "No subscription. Shared with your family.")
                    }
                    .padding(.top, 32)
                    StoreMessages(store: store)
                        .padding(.top, 20)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, WL.margin)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            actions
                .padding(.horizontal, WL.buttonMargin)
                .padding(.bottom, 8)
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                guard let product = store.lifetimeProduct else { return }
                run(.lifetime) { _ = await store.purchase(product) }
            } label: {
                if pending == .lifetime {
                    ProgressView().tint(Color.bgBase)
                        .accessibilityLabel("Purchasing")
                } else {
                    Text(unlockTitle(price: store.lifetimeProduct?.displayPrice, loading: store.isLoadingProducts))
                }
            }
            .buttonStyle(WLButtonStyle(kind: .ember))
            .disabled(store.lifetimeProduct == nil || store.isPurchasing)
            .accessibilityHint(store.lifetimeProduct == nil
                               ? "Loading the price from the App Store"
                               : "One-time purchase. No subscription.")

            // M1 only: the trial hasn't started. Needs the lifetime price on screen first, because the
            // downstream charge must be shown before the trial starts (3.1.1).
            if store.state == .trialAvailable, let trial = store.trialProduct {
                Button {
                    run(.trial) { _ = await store.purchase(trial) }
                } label: {
                    if pending == .trial {
                        ProgressView().tint(Color.textPrimary)
                            .accessibilityLabel("Starting trial")
                    } else {
                        Text("Try free for \(Store.trialDays) days")
                    }
                }
                .buttonStyle(WLButtonStyle(kind: .secondary))
                .disabled(store.lifetimeProduct == nil || store.isPurchasing)
                .accessibilityHint("Free. Nothing is charged automatically when the trial ends.")
            }

            RestoreTextButton(busy: pending == .restore) {
                run(.restore) { await store.restore() }
            }
            .disabled(store.isPurchasing)

            Text(PaywallCopy.finePrint)
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            LegalLinks()
        }
    }

    // MARK: - Purchased

    private var purchased: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 40)
            ShackleClockMark(size: 48)
            Eyebrow(text: "Unlocked", color: .statusArmed)
                .padding(.top, 28)
            Text("Yours for life.")
                .font(.system(size: headlineSize, weight: .light))
                .foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
                .padding(.top, 10)
            Text("Thank you. WakeLock keeps arming your mornings. No subscription, nothing more to pay.")
                .font(.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            Spacer(minLength: 40)
            Button("Done", action: onClose)
                .buttonStyle(WLButtonStyle(kind: .ember))
                .padding(.bottom, 8)
        }
        .padding(.horizontal, WL.margin)
    }

    private func run(_ action: PendingAction, _ work: @escaping () async -> Void) {
        pending = action
        Task {
            await work()
            pending = nil
        }
    }
}

// MARK: - M3 · Onboarding trial page

/// The one page onboarding shows before Home when payments are on and no trial has started.
/// Carries the 3.1.1 disclosure with the real `displayPrice`.
struct TrialOfferView: View {
    @ObservedObject var store: Store
    /// Called for "Not now", and once a trial or the unlock is active (purchase, restore, approval).
    var onFinish: () -> Void

    @ScaledMetric(relativeTo: .largeTitle) private var headlineSize: CGFloat = 40
    @State private var pending: PendingAction?

    private enum PendingAction { case lifetime, trial, restore }

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Eyebrow(text: store.state == .expired ? "Your \(Store.trialDays)-day trial has ended" : "One last thing",
                            color: store.state == .expired ? .ember : .textTertiary)
                        .padding(.top, 96)
                    Text("Try WakeLock free for \(Store.trialDays) days.")
                        .font(.system(size: headlineSize, weight: .light))
                        .foregroundStyle(Color.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .padding(.top, 16)
                    Text(PaywallCopy.disclosure(price: store.lifetimeProduct?.displayPrice))
                        .font(.body)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                    Text("Alarms already set, I'M UP and Emergency disarm always keep working.")
                        .font(.footnote)
                        .foregroundStyle(Color.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 16)
                    StoreMessages(store: store)
                        .padding(.top, 20)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, WL.margin)
                .padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
            actions
                .padding(.horizontal, WL.buttonMargin)
                .padding(.top, 12)
                .padding(.bottom, 8)
        }
        .wlScreen()
        .task { await store.loadProducts() }
        .onChange(of: store.state) { _, state in
            // Trial started, unlocked, restored or approved (Ask to Buy): continue to Home.
            if state.allowsArmingNewMornings { onFinish() }
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            if store.state == .trialAvailable {
                Button {
                    guard let trial = store.trialProduct else { return }
                    run(.trial) { _ = await store.purchase(trial) }
                } label: {
                    if pending == .trial {
                        ProgressView().tint(Color.bgBase)
                            .accessibilityLabel("Starting trial")
                    } else {
                        Text("Start \(Store.trialDays)-day free trial")
                    }
                }
                .buttonStyle(WLButtonStyle(kind: .ember))
                // The price must be on screen before the trial can start (3.1.1).
                .disabled(store.trialProduct == nil || store.lifetimeProduct == nil || store.isPurchasing)
                .accessibilityHint("Free. Nothing is charged automatically.")
            }

            Button {
                guard let product = store.lifetimeProduct else { return }
                run(.lifetime) { _ = await store.purchase(product) }
            } label: {
                if pending == .lifetime {
                    ProgressView().tint(Color.textSecondary)
                        .accessibilityLabel("Purchasing")
                } else {
                    Text(unlockTitle(price: store.lifetimeProduct?.displayPrice, loading: store.isLoadingProducts))
                }
            }
            .buttonStyle(WLButtonStyle(kind: store.state == .trialAvailable ? .outline : .ember))
            .disabled(store.lifetimeProduct == nil || store.isPurchasing)
            .accessibilityHint("One-time purchase. No subscription.")

            HStack(spacing: 6) {
                Button("Not now", action: onFinish)
                    .accessibilityHint("Opens WakeLock without starting the trial")
                Text("·").accessibilityHidden(true)
                Button {
                    run(.restore) { await store.restore() }
                } label: {
                    Text(verbatim: pending == .restore ? "Restoring…" : "Restore purchase")
                }
                .disabled(store.isPurchasing)
            }
            .buttonStyle(.plain)
            .font(.subheadline)
            .foregroundStyle(Color.textSecondary)
            .frame(minHeight: 44)
        }
    }

    private func run(_ action: PendingAction, _ work: @escaping () async -> Void) {
        pending = action
        Task {
            await work()
            pending = nil
        }
    }
}

// MARK: - Shared pieces

enum PaywallCopy {
    /// Same value as `Store.trialDays`, read from the nonisolated core so this enum isn't main-actor bound.
    static let days = EntitlementState.defaultTrialDays

    /// M1/M2 fine print: duration, what stops, no automatic charge, what always works.
    static let finePrint = "\(PaywallCopy.days) days free, then a one-time purchase to keep arming new mornings. No subscription; nothing is charged automatically. Alarms already set, I'M UP and Emergency disarm always work."

    /// M3 disclosure with the real localized price.
    static func disclosure(price: String?) -> String {
        let purchase = price.map { "a one-time purchase of \($0)" } ?? "a one-time purchase"
        return "Everything is included during the trial. After \(PaywallCopy.days) days, \(purchase) keeps WakeLock arming new mornings. No subscription, and nothing is charged automatically."
    }
}

private func unlockTitle(price: String?, loading: Bool) -> String {
    if let price { return "Unlock for life · \(price)" }
    return loading ? "Loading price…" : "Unlock for life"
}

/// One feature line on the paywall: ember glyph, title, one-line detail.
private struct FeatureLine: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 14) {
            Image(systemName: icon)
                .font(.body.weight(.semibold))
                .foregroundStyle(Color.ember)
                .frame(width: 22)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(Color.textPrimary)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Error (with a retry when the products didn't load) and neutral notices from the Store.
private struct StoreMessages: View {
    @ObservedObject var store: Store

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let error = store.errorMessage {
                IconLine(icon: "exclamationmark.triangle", text: error, color: .statusWarning)
                    .accessibilityLabel("Error: \(error)")
                if store.lifetimeProduct == nil && !store.isLoadingProducts {
                    Button("Try again") {
                        store.errorMessage = nil
                        Task { await store.loadProducts() }
                    }
                    .buttonStyle(.plain)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.ember)
                    .frame(minHeight: 44)
                }
            }
            if let notice = store.notice {
                IconLine(icon: "info.circle", text: notice)
            }
        }
    }
}

private struct RestoreTextButton: View {
    var busy: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(busy ? "Restoring…" : "Restore purchase")
                .font(.subheadline)
                .foregroundStyle(Color.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityHint("Checks the App Store for a purchase on this Apple Account. May ask you to sign in.")
    }
}

private struct LegalLinks: View {
    var body: some View {
        HStack(spacing: 8) {
            Link("Terms", destination: PaywallView.termsURL)
                .accessibilityHint("Apple's standard licence agreement")
            Text("·").accessibilityHidden(true)
            Link("Privacy", destination: AppLinks.privacy)
        }
        .font(.caption)
        .foregroundStyle(Color.textTertiary)
        .frame(minHeight: 44)
    }
}

/// The round close button in the paywall's top-right corner (M1/M2).
private struct CloseCircleButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "xmark")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.textSecondary)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.bgElevated))
                .frame(width: 44, height: 44)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
    }
}
