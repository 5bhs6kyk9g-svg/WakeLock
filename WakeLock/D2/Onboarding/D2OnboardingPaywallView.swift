// Onboarding paywall (Figma PW-A 54:2958 as revised; PW-B 54:4845, PW-M 54:3036, PW-I 54:3110,
// PW-1 54:3184, SE 54:5050) and the one-time exit offer (PW-X 54:4994, flag `exitOffer`).
// Draws `OnboardingPaywallModel` (Shared/Core/D2/OnboardingPaywall.swift); every word that
// depends on prices, trial eligibility or availability comes from there and is unit-tested.
//
// Rules: billed price most prominent; trial words only when eligible; the charge date always
// shown; Close and "No thanks" state the consequence (alarm not armed) and ask before leaving;
// 44 pt targets for Close, Restore, Terms and Privacy; no countdowns, no scarcity.
import SwiftUI

struct D2OnboardingPaywallView: View {
    let model: OnboardingPaywallModel
    @Binding var selected: SubscriptionPlan
    let purchasing: Bool
    /// Subscriptions off (DEBUG walkthrough): reference prices, nothing purchasable.
    let preview: Bool
    let errorMessage: String?
    let notice: String?
    let onBuy: () -> Void
    let onRestore: () -> Void
    /// Called after the person confirmed the close consequence.
    let onCloseConfirmed: () -> Void

    @State private var confirmClose = false
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                LIIconButton(icon: .close, accessibilityLabel: "Close") { confirmClose = true }
                Spacer()
                LITextButton("Restore", tone: .secondary, action: onRestore)
                    .disabled(purchasing || preview)
            }
            .padding(.leading, -LI.Space.s12)
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                HStack(spacing: LI.Space.s8) {
                    Text("WakeLock").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    if preview { LIStatusChip("Preview · nothing can be bought", tone: .warning) }
                }
                Text(model.headline)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(LI.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: LI.Space.s8) {
                    ForEach(model.values) { v in valueRow(v) }
                }
                Text(model.withoutSubscription)
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(spacing: LI.Space.s12) {
                    ForEach(model.plans) { plan in planCard(plan) }
                }
                .padding(.horizontal, -LI.Space.s8)
                if let summary = model.chargeSummary {
                    Text(summary)
                        .liFont(.caption)
                        .foregroundStyle(LI.Colors.textSecondary)
                        .accessibilityLabel(model.timeline.map { "\($0.when): \($0.text)" }.joined(separator: " "))
                }
                if let errorMessage {
                    Text(errorMessage).liFont(.caption).foregroundStyle(LI.Colors.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if let notice {
                    Text(notice).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LIButton(model.copy?.callToAction ?? "Loading…", isLoading: purchasing, loadingTitle: "Confirming…",
                         action: onBuy)
                    .disabled(model.copy == nil || purchasing)
                if let legal = model.copy?.legal {
                    Text(legal)
                        .liFont(.caption)
                        .foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                HStack(spacing: LI.Space.s16) {
                    LITextButton("Restore purchases", tone: .secondary, action: onRestore)
                        .disabled(purchasing || preview)
                    LITextButton("Terms", tone: .secondary) {
                        if let u = URL(string: OnboardingPaywallModel.termsURL) { openURL(u) }
                    }
                    LITextButton("Privacy", tone: .secondary) { openURL(AppLinks.privacy) }
                }
            }
        }
        .alert(model.closeTitle, isPresented: $confirmClose) {
            Button(model.closeCancel, role: .cancel) {}
            Button(model.closeConfirm, action: onCloseConfirmed)
        } message: {
            Text(model.closeMessage)
        }
    }

    private func valueRow(_ v: OnboardingPaywallModel.ValueRow) -> some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: icon(for: v.id).systemName)
                .font(.callout)
                .foregroundStyle(v.availableNow ? LI.Colors.textPrimary : LI.Colors.textTertiary)
                .frame(width: 20)
                .padding(.top, 1)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: LI.Space.s2) {
                Text(v.title).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                Text(v.detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func icon(for id: String) -> LIIcon {
        switch id {
        case "alarm": return .alarm
        case "sleep": return .moon
        default: return .lock
        }
    }

    private func planCard(_ p: OnboardingPaywallModel.PlanOption) -> some View {
        let isSelected = p.plan == selected
        return Button { selected = p.plan } label: {
            HStack(alignment: .top, spacing: LI.Space.s16) {
                Image(systemName: isSelected ? "circle.inset.filled" : "circle")
                    .font(.title3)
                    .foregroundStyle(isSelected ? LI.Colors.textPrimary : LI.Colors.borderStrong)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    HStack(spacing: LI.Space.s8) {
                        Text(p.title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                        if let tag = p.tag {
                            Text(tag)
                                .font(.system(size: 10, weight: .semibold))
                                .tracking(1.2)
                                .foregroundStyle(LI.Colors.textSecondary)
                                .padding(.horizontal, 6).padding(.vertical, 2)
                                .overlay(RoundedRectangle(cornerRadius: LI.Radius.xs).strokeBorder(LI.Colors.borderStrong, lineWidth: 1))
                        }
                    }
                    Text(p.price)
                        .liFont(.countdownM)
                        .foregroundStyle(LI.Colors.textPrimary)
                        .minimumScaleFactor(0.7)
                        .lineLimit(1)
                    ForEach(p.lines, id: \.self) { line in
                        Text(line).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    if let badge = p.badge {
                        Text(badge).liFont(.caption).foregroundStyle(LI.Colors.textPrimary)
                    }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
            }
            .padding(LI.Space.s20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
                .fill(isSelected ? LI.Colors.surface2 : LI.Colors.surface1))
            .overlay(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
                .strokeBorder(isSelected ? LI.Colors.textPrimary : LI.Colors.borderSubtle, lineWidth: isSelected ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(p.accessibilityLabel)
        .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
    }
}

/// PW-X: shown at most once, on paywall dismissal, behind `D2OnboardingFlags.exitOffer` (OFF).
/// Price from StoreKit only. "No thanks" states the consequence first.
struct D2OnboardingExitOfferView: View {
    let model: OnboardingExitOfferModel
    let purchasing: Bool
    let onBuy: () -> Void
    let onNoThanksConfirmed: () -> Void
    @State private var confirm = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                Text("WakeLock").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    .padding(.top, LI.Space.s48)
                Text(model.headline)
                    .font(.system(size: 26, weight: .light))
                    .foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Text(model.priceLine).liFont(.countdownM).foregroundStyle(LI.Colors.textPrimary)
                Text(model.subordinateLine).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                Text(model.noThanksConsequence).liFont(.caption).foregroundStyle(LI.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                LIButton(model.callToAction, isLoading: purchasing, loadingTitle: "Confirming…", action: onBuy)
                LIButton(model.noThanks, variant: .ghost) { confirm = true }
                Text(model.legal).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, LI.Space.margin)
        }
        .liScreen()
        .alert("Continue without subscribing?", isPresented: $confirm) {
            Button("Stay", role: .cancel) {}
            Button("Continue, alarm not armed", action: onNoThanksConfirmed)
        } message: {
            Text(model.noThanksConsequence)
        }
    }
}

#if DEBUG
#Preview("Paywall · fast · preview prices") {
    let inputs = OnboardingPaywallInputs(
        path: .fast, wakeText: "4:00 AM", trialEligible: true,
        displayPrice: [.annual: "A$49.99", .monthly: "A$9.99"],
        weeklyPrice: [.annual: "A$0.96", .monthly: "A$2.31"],
        price: [.annual: SubscriptionPlan.annual.referencePriceAUD, .monthly: SubscriptionPlan.monthly.referencePriceAUD],
        distractions: .notYet, now: Date(), calendar: .autoupdatingCurrent)
    return ScrollView {
        D2OnboardingPaywallView(model: OnboardingPaywall.model(inputs), selected: .constant(.annual), purchasing: false,
                                preview: true, errorMessage: nil, notice: nil,
                                onBuy: {}, onRestore: {}, onCloseConfirmed: {})
            .padding(.horizontal, LI.Space.margin)
    }
    .liScreen()
}
#endif
