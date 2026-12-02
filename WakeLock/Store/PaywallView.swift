// Minimal paywall for the lifetime unlock and the $0 "7-Day Trial".
// DESIGN APPROVAL NEEDED: layout and copy are a first pass in the Signature design system and
// have not been reviewed. Not wired into navigation: payments are off (`Store.isEnabled`).
import StoreKit
import SwiftUI

struct PaywallView: View {
    @ObservedObject var store: Store
    var onClose: () -> Void

    /// Apple's standard licensed application end user licence agreement.
    static let termsURL = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "", leading: (title: "Close", action: onClose))
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    benefits
                    honestNote
                    messages
                }
                .padding(.horizontal, WL.margin)
                .padding(.top, 24)
                .padding(.bottom, 16)
            }
            actions
                .padding(.horizontal, WL.buttonMargin)
                .padding(.bottom, 12)
        }
        .wlSheet()
        .task { await store.loadProducts() }
    }

    // MARK: - Sections

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow(text: statusLine, color: .ember)
            Text("Keep waking up. Not your partner.")
                .font(.largeTitle.weight(.bold))
                .foregroundStyle(Color.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
        }
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 14) {
            IconLine(icon: "applewatch.radiowaves.left.and.right",
                     text: "Silent pulses on your wrist, every morning you set.", color: .textPrimary)
            IconLine(icon: "lock.fill",
                     text: "Keeps going until you get up and press I'M UP.", color: .textPrimary)
            IconLine(icon: "infinity",
                     text: "One payment. No subscription, no account, no tracking.", color: .textPrimary)
        }
    }

    private var honestNote: some View {
        Text("Alarms already set keep working. I'M UP and Emergency disarm always work.")
            .font(.footnote)
            .foregroundStyle(Color.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private var messages: some View {
        if let error = store.errorMessage {
            IconLine(icon: "exclamationmark.triangle", text: error, color: .statusWarning)
                .accessibilityLabel("Error: \(error)")
        }
        if let notice = store.notice {
            IconLine(icon: "info.circle", text: notice)
        }
    }

    private var actions: some View {
        VStack(spacing: 12) {
            Button {
                if let product = store.lifetimeProduct {
                    Task { await store.purchase(product) }
                }
            } label: {
                if store.isPurchasing {
                    ProgressView().tint(Color.bgBase)
                        .accessibilityLabel("Purchasing")
                } else {
                    Text(unlockTitle)
                }
            }
            .buttonStyle(WLButtonStyle(kind: .primary))
            .disabled(store.lifetimeProduct == nil || store.isPurchasing)
            .accessibilityHint(store.lifetimeProduct == nil ? "Loading the price from the App Store" : "One-time purchase")

            if case .trialAvailable = store.state, let trial = store.trialProduct {
                VStack(spacing: 6) {
                    Button {
                        Task { await store.purchase(trial) }
                    } label: {
                        Text("Start 7-day free trial")
                    }
                    .buttonStyle(WLButtonStyle(kind: .secondary))
                    .disabled(store.isPurchasing)
                    // App Review 3.1.1: duration, what stops and what it costs, before the trial starts.
                    Text(trialTerms)
                        .font(.caption)
                        .foregroundStyle(Color.textTertiary)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            Button {
                Task { await store.restore() }
            } label: {
                Text("Restore purchase")
            }
            .buttonStyle(WLButtonStyle(kind: .outline))
            .disabled(store.isPurchasing)

            HStack(spacing: 24) {
                Link("Terms", destination: Self.termsURL)
                Link("Privacy", destination: AppLinks.privacy)
            }
            .font(.footnote)
            .foregroundStyle(Color.textTertiary)
            .frame(minHeight: 44)
        }
    }

    // MARK: - Copy

    private var price: String? { store.lifetimeProduct?.displayPrice }

    private var unlockTitle: String {
        if let price { return "Unlock for life · \(price)" }
        return store.isLoadingProducts ? "Loading price…" : "Unlock for life"
    }

    private var trialTerms: String {
        let cost = price.map { "the one-time unlock (\($0))" } ?? "the one-time unlock"
        return "7 days free, nothing charged. After that, new mornings need \(cost). Mornings already set keep working."
    }

    private var statusLine: String {
        switch store.state {
        case .unlocked: return "Unlocked"
        case .trial(let daysLeft, _): return daysLeft == 1 ? "Trial · last day" : "Trial · \(daysLeft) days left"
        case .trialAvailable: return "7 days free"
        case .expired: return "Trial ended"
        }
    }
}
