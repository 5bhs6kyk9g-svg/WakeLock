> **UPDATE (3 Dec 2026): the subscription rebuild is on branch `feature/subscriptions`** (from `design/signature`, payments OFF, no UI). See `docs/SUBSCRIPTIONS.md` there for the research (introductory-offer eligibility, exit-offer options), the chosen mechanism (three auto-renewable products in one group at the same level; the exit offer is a separate A$29.99/yr product with its own 3-day free trial, so no server is needed), the App Store Connect checklist and the test plan. `design/signature-store` (lifetime) stays unmerged and is superseded.
>
> ⚠️ Pricing note: without a server, the exit offer renews at **A$29.99/yr until cancelled**, not "A$29.99 for the first year, then A$49.99" as written below. See `SUBSCRIPTIONS.md` §2.

# ⚠️ FLAG: `design/signature-store` implements the WRONG pricing model (copied here for reference)

**Status (2 Dec 2026, owner decision):** WakeLock will be a **subscription** business. Everything on `design/signature-store` was built for a 3-day trial ($0 non-consumable) followed by a **one-time US$9.99 lifetime unlock**. That model is **cancelled**. **Do not merge or activate this branch.** Payments are still OFF (`Store.isEnabled = false`).

## Proposed pricing (pending owner approval, not final)
| Product | Type | Price | Trial |
|---|---|---|---|
| Annual (default) | Auto-renewable subscription | A$49.99/yr (≈A$0.96/wk) | 3-day free trial (introductory offer) |
| Monthly | Auto-renewable subscription | A$9.99/mo (≈A$2.31/wk) | none |
| Annual exit offer | Same annual product, introductory or promotional offer | A$29.99 first year (40% off), then A$49.99/yr | 3-day free trial |

Designs: Figma page "09 · Onboarding Redesign", section 6. The old lifetime paywall on page 08 is marked SUPERSEDED.

## Built on the lifetime assumption (must be replaced once pricing is approved)
- `WakeLock/WakeLock.storekit`: non-consumables `…lifetime` (9.99) and `…trial3d` ($0). Replace with one subscription group: annual + monthly, an introductory offer of 3 days free on annual, and the exit offer.
- `WakeLock/Store/Store.swift`: entitlement comes from a non-consumable plus a $0 trial transaction. It needs subscription status instead: `Product.SubscriptionInfo.status`, renewal state, grace and billing-retry periods, and `isEligibleForIntroOffer`.
- `Shared/Core/Entitlement.swift` and `Tests/…/EntitlementTests.swift`: the trial-day logic. With subscriptions, Apple runs the trial, so this simplifies to subscribed / expired / in grace period.
- `WakeLock/Store/PaywallView.swift`, plus the trial UI in `SettingsView.swift`, `HomeView.swift` and `OnboardingView.swift`: lifetime copy. To be rebuilt from Figma section 6 after approval.
- Docs (`MONETISATION.md`, `APP_STORE.md`, `APP_REVIEW_SUBMISSION.md`, `COMMERCIAL.md`, `RC_HANDOVER.md`): lifetime wording.

## Things that change with subscriptions (for the rebuild)
- **Guideline 3.1.2:** the paywall must show title, length, price and per-period price clearly, plus links to the EULA and Privacy Policy. The trial terms (what's charged and when) must be disclosed.
- **Trial abuse across reinstalls:** handled by Apple. Introductory-offer eligibility is per Apple Account and subscription group.
- **Trial-ending reminder:** a local notification the app schedules itself. Not built.
- **Privacy label:** still "Data Not Collected" if there's no analytics and no server.
- **Safety rule carries over:** a lapsed subscription only stops arming *new* mornings. It never blocks a running or armed morning, I'M UP, or Emergency disarm.
