# WakeLock subscriptions: research, mechanism, setup and test plan

Branch: `feature/subscriptions` (from `design/signature`). **Payments are OFF.** `SubscriptionStore.isEnabled = false`, so the store makes no StoreKit calls, no view reads it, and the alarm engine is not gated. There is **no new UI**: the paywall waits for the approved Figma designs.

**Owner decision (2 Dec 2026):** subscriptions only. The lifetime model is cancelled.

| Plan | Product ID | Price (AU) | Trial | Shown |
|---|---|---|---|---|
| Annual (default, first) | `com.wakelock.app74fca0.sub.annual` | A$49.99/yr (A$0.96/wk) | 3 days free (introductory offer) | always |
| Monthly | `com.wakelock.app74fca0.sub.monthly` | A$9.99/mo (A$2.31/wk) | none | always |
| Annual exit offer | `com.wakelock.app74fca0.sub.annual.offer` | A$29.99/yr (A$0.58/wk) | 3 days free (its own introductory offer) | once, when the paywall is dismissed |

Research date: 3 Dec 2026. Sources are Apple primary sources. Each was fetched on that date.

---

## 1. Introductory offers (the 3-day free trial)

- **One per product per storefront.** You can have "one current and one future introductory offer per storefront" for each subscription. A 3-day free trial is an allowed duration for a 1-year (and a 1-month) subscription. An offer can't be edited after creation; you delete it and create a new one. [ASC Help: Set up introductory offers](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions)
- **One per Apple Account per subscription group.** "Each person is only eligible to redeem one introductory offer per subscription group." For example, someone who used a free trial and then switches to another product in the same group with a free trial gets no second trial. (Same page. Also [Auto-renewable subscriptions overview](https://developer.apple.com/app-store/subscriptions/).)
  - New subscribers are always eligible. Lapsed subscribers who never used an introductory offer in the group are eligible. **Existing subscribers are never eligible**, including on upgrade, downgrade or crossgrade. [Implementing introductory offers](https://developer.apple.com/documentation/storekit/implementing-introductory-offers-in-your-app)
  - Reinstalls, new devices and deleting app data don't reset this. Apple enforces it on the Apple Account. No app-side trial bookkeeping is needed. This replaces the $0 "3-Day Trial" non-consumable from the lifetime branch.
- **Checking eligibility:** `await product.subscription?.isEligibleForIntroOffer` (instance property), or `Product.SubscriptionInfo.isEligibleForIntroOffer(for: groupID)` (static). These return eligibility "for an introductory offer within the provided subscription group". Apple warns that the value "may be `true` even if you haven't set up an introductory offer", so the app also checks that `product.subscription?.introductoryOffer?.paymentMode == .freeTrial`. [isEligibleForIntroOffer(for:)](https://developer.apple.com/documentation/storekit/product/subscriptioninfo/iseligibleforintrooffer(for:))
- **How the paywall renders for ineligible users:** no "free", no "trial", no "3 days". The billed price is the headline ("A$49.99/year") and the button reads "Subscribe for A$49.99/year". The purchase sheet charges immediately, so promising a trial would be a false price claim (Guideline 2.3.1(a)) and bait-and-switch (3.1.2(a)). `SubscriptionStore.isEligibleForTrial` starts `false`, so the trial wording appears only once StoreKit has confirmed eligibility. `PaywallCopy.make(…, trialEligible:)` enforces this, and a unit test asserts that ineligible copy never contains "free" or "trial".
- **2025–26 change (WWDC25, "What's new in StoreKit"):** a new purchase option, `introductoryOfferEligibility(compactJWS:)`, lets *your server* override eligibility. It needs a server-signed JWS, so it isn't used here. [WWDC25 session 241](https://developer.apple.com/videos/play/wwdc2025/241/)

## 2. Exit-offer options

| | (a) Separate A$29.99 annual product with its own 3-day free intro offer | (b) Promotional offer on the A$49.99 product | (c) Offer codes | (d) Win-back offers |
|---|---|---|---|---|
| Server needed | **No** | **Yes.** It needs a signature made with your In-App Purchase private key. Since WWDC25 that's a compact JWS (`promotionalOffer(_:compactJWS:)`, back-deployed to iOS 15). Before that it was an ECDSA signature. Apple: "A signature is a unique string that your server generates using … your private key." Putting the key in the app would expose it. | No | No |
| New customers eligible | **Yes**, if they haven't used an intro offer in the group (the normal case for someone dismissing the first paywall) | **No.** "The App Store deems all customers with an existing or expired subscription in the app eligible." It's for current or lapsed subscribers, so a brand-new customer can't redeem it. | Yes. "New subscribers" is a per-offer eligibility setting. | **No.** Lapsed subscribers only (minimum paid duration, time since lapse). |
| Customer experience | Normal Apple purchase sheet, with trial and price shown by Apple | Normal sheet | The customer has to type a code (or open a redemption URL, which leaves the app) | Apple's sheet or the App Store |
| Fits "shown once on dismissal" | Yes | No (new users are ineligible) | Poorly. A public custom code leaks, and one-time codes have to be handed out. | No |
| Renewal price | A$29.99/yr until cancelled (see below) | Offer period, then A$49.99 | Offer period, then the base price | Offer period, then the base price |
| App Review risk | Low if disclosed and reachable (see below) | Low, but impossible here | Low | n/a |

Sources: [ASC Help: promotional offers](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-promotional-offers-for-auto-renewable-subscriptions) ("for existing and previously subscribed customers"), [Implementing promotional offers](https://developer.apple.com/documentation/storekit/implementing-promotional-offers-in-your-app), [promotionalOffer(_:compactJWS:)](https://developer.apple.com/documentation/storekit/product/purchaseoption/promotionaloffer(_:compactjws:)), [WWDC25 session 241](https://developer.apple.com/videos/play/wwdc2025/241/), [ASC Help: offer codes](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-offer-codes) (new/existing/expired eligibility; one-time-use codes in batches of 500–25,000 with a required expiry of up to 6 months; custom codes; up to 1M codes per quarter; in-app redemption with `offerCodeRedemption` / `presentOfferCodeRedeemSheet`), [ASC Help: win-back offers](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-win-back-offers).

No 2025–26 change makes promotional offers redeemable by never-subscribed customers. WWDC25 changed *how* they're signed (JWS), not *who* can redeem them.

### Option (a) details
- **Does it renew at A$29.99 forever?** Yes, until the customer cancels or you change the price. "First year A$29.99, then A$49.99" can't be built without a server. The product's only intro offer is already the 3-day trial (one intro offer per product per storefront), and a pay-up-front first year would need a promotional offer. ⚠️ `docs/COMMERCIAL.md` and `RC_HANDOVER.md` say "A$29.99 for the first year". With option (a) the honest wording is **"A$29.99/year"**. The owner must accept this or add a server later.
- **Migrating the price later:** raising the offer product's price notifies subscribers, and some increases need their consent. Anyone who doesn't consent expires at the end of their period. You can keep existing subscribers at their price while raising it for new ones. A decrease applies to everyone automatically. Alternatively, move people to `sub.annual` as a crossgrade (same level, same duration, so it takes effect immediately) with their consent. [Managing prices](https://developer.apple.com/app-store/subscriptions/)
- **Group, levels and switching:** put all three products in **one group** at **one level** ("You can add more than one subscription to each level if the offerings are equal"). They unlock exactly the same thing. Rules ([source](https://developer.apple.com/app-store/subscriptions/)):
  - Upgrade (to a higher level): immediate, with a prorated refund. *Not used. Everything is one level.*
  - Downgrade (to a lower level): at the next renewal. *Not used.*
  - Crossgrade (same level): immediate if both have the same duration (annual ↔ annual offer). If durations differ (monthly ↔ annual), it takes effect at the next renewal date.
  - Customers can hold only one subscription in a group. That satisfies 3.1.2(b) ("should not be able to inadvertently subscribe to multiple variations of the same thing"). The app also never shows the paywall or the exit offer to someone who already holds a subscription (`SubscriptionAccess.holdsSubscription`).
  - Intro eligibility is shared across the group. Someone who used the annual trial and later subscribes to the offer product gets **no** second trial. The copy follows `isEligibleForIntroOffer`.
- **App Review: hidden product shown only on dismissal.** No guideline forbids an IAP that is only merchandised in a specific flow. The risks are:
  - **2.3.1(a):** features must be "described with specificity in the Notes for Review … and accessible for review". The Review Notes must say how to reach the offer (text below). The reviewer must be able to see it, so reset the "shown once" flag for review builds, or explain that it appears on the first dismissal of a fresh install.
  - **3.1.2(a):** bait-and-switch is prohibited. The exit offer must state its own renewal price (A$29.99/year), not a "first year" price that silently becomes A$49.99.
  - **5.6:** don't "trick them into making unwanted purchases". Show it once, with a clear close button, no countdown timer and no fake scarcity. Never show it again after a purchase or to anyone who already subscribed.
  - Each IAP needs a review screenshot in App Store Connect and must be submitted with an app version. Submit all three together.
  - **3.1.2(a) "ongoing value":** "you must provide ongoing value to the customer". An alarm app with no server needs to justify a subscription with ongoing updates and improvements. That's a judgement risk to mention in the Review Notes. The guideline lists "apps that offer consistent, substantive updates" as appropriate.
- **Family Sharing:** set per subscription, and **can't be turned off once on** ([source](https://developer.apple.com/app-store/subscriptions/)). Recommendation: **on, for all three**. The product is pitched at couples ("Wake up. Not your partner."), it matches the earlier lifetime decision, and a family member's access arrives as `ownershipType == .familyShared`, which the store treats like an own purchase. The cost is fewer second purchases in a household. The owner decides. If in doubt, leave it **off** at launch, because off → on is possible later but on → off is not.

## 3. Recommendation: option (a), no server

**Three auto-renewable subscriptions in one group, all at level 1:** annual A$49.99 with a 3-day free intro offer, monthly A$9.99 with no offer, and annual offer A$29.99 with a 3-day free intro offer. The exit offer is the third product, offered once (persisted flag `subs.exitOfferShown.v1`) after the main paywall is dismissed without a purchase. It goes only to customers who have never had a transaction in the group, have nothing in flight, and when the product loaded. It is honest because it renews at the price it shows.

### Paywall disclosure copy (3.1.2(a)/(c), Schedule 2; billed amount most prominent)
Apple requires the subscription name and duration, what's included, the full renewal price "clearly and prominently", a restore option, and links to the Terms of Use and Privacy Policy. "The amount that will be billed must be the most prominent pricing element"; weekly breakdowns are "subordinate". For a free trial, "clearly indicate how long the free trial lasts and the price billed once the free trial is over." ([source](https://developer.apple.com/app-store/subscriptions/))

The strings are generated by `PaywallCopy.make` from live `Product.displayPrice` values and unit-tested:

**Annual, trial-eligible**
- Price (prominent): **3 days free, then A$49.99/year**
- Subordinate: A$0.96/week, billed A$49.99 every year
- Button: **Start 3-day free trial**
- Fine print: Free for 3 days, then A$49.99 per year. Payment is charged to your Apple Account when the trial ends unless you cancel at least 24 hours before it ends. The subscription renews automatically at A$49.99 every year unless cancelled at least 24 hours before the end of the current period. Manage or cancel any time in Settings → Apple Account → Subscriptions.

**Annual, not eligible**
- **A$49.99/year** · A$0.96/week, billed A$49.99 every year · Button: **Subscribe for A$49.99/year**
- Fine print: A$49.99 per year, charged to your Apple Account when you confirm. The subscription renews automatically at A$49.99 every year unless cancelled at least 24 hours before the end of the current period. Manage or cancel any time in Settings → Apple Account → Subscriptions.

**Monthly (never a trial)**
- **A$9.99/month** · A$2.31/week, billed A$9.99 every month · Button: **Subscribe for A$9.99/month**
- Fine print: A$9.99 per month, charged to your Apple Account when you confirm. The subscription renews automatically at A$9.99 every month unless cancelled at least 24 hours before the end of the current period. Manage or cancel any time in Settings → Apple Account → Subscriptions.

**Exit offer (trial-eligible; ineligible falls back as above with A$29.99)**
- **3 days free, then A$29.99/year** · A$0.58/week, billed A$29.99 every year · Button: **Start 3-day free trial**
- Fine print: as for annual, with A$29.99. An optional "40% less than A$49.99" line must be subordinate, and it must not say "first year".

Every paywall shows the links **Terms of Use (EULA) · Privacy Policy · Restore Purchases**. Use Apple's standard EULA (`https://www.apple.com/legal/internet-services/itunes/dev/stdeula/`) or your own. Add the EULA link to the App Store description, since App Store metadata must also link the Terms of Use and Privacy Policy.

## 4. Trial reminder (no server)

- **Feasible on device.** During a free trial, the verified `Transaction` has `offer?.type == .introductory` and `offer?.paymentMode == .freeTrial` (iOS 17.2+, so fine for iOS 26). `expirationDate` is the end of the trial. `RenewalInfo.willAutoRenew` (from `Product.SubscriptionInfo.status`) tells whether a charge will follow, and `autoRenewPreference` names the product it renews into, which gives the price for the text. [Transaction.offer](https://developer.apple.com/documentation/storekit/transaction/offer), [RenewalInfo](https://developer.apple.com/documentation/storekit/product/subscriptioninfo/renewalinfo)
- **Implementation:** `SubscriptionStore.updateTrialReminder()` runs after every refresh, which includes every `Transaction.updates` event. It removes the old request, then schedules one `UNTimeIntervalNotificationTrigger` at `expirationDate − 24 h` (`TrialReminder.fireDate`). It schedules nothing if the trial was already cancelled (`willAutoRenew == false`), if less than 24 h + 5 min remain, or if notification permission isn't already granted. It **never prompts**; onboarding already asks for `.alert`. Cancelling in Settings arrives as a renewal-status change the next time the app refreshes. If the app isn't opened, a stale reminder can still fire after a cancellation. The text ("Not for you? Cancel any time…") stays true in that case.
- **Not AlarmKit.** AlarmKit is for alarms and timers that break through Silent and Focus (see `docs/ALARMKIT_COMPLIANCE.md`). Using it for a billing reminder would misuse the framework and annoy the user. A standard local notification is the right tool.
- ⚠️ **Timing:** Apple's standard terms say auto-renew must be off "at least 24 hours before the end of the current period". A reminder at exactly T−24 h is at the edge of that window. Consider `leadTime = 36 h` (one constant: `TrialReminder.defaultLeadTime`). It is 24 h now, per the owner's spec.

## 5. Australia

- **GST:** App Store customer prices in Australia are shown as the total the customer pays. Australian Consumer Law requires GST-inclusive display, and Apple's AUD price points are GST-inclusive. Apple accounts for GST on these sales, and Australian developers must give Apple an ABN and GST registration evidence ([ASC Help: Provide tax information](https://developer.apple.com/help/app-store-connect/manage-tax-information/provide-tax-information/); the Paid Applications Agreement Exhibit C §1.2.2 "GST requirements for developers on the Australia storefront" was updated 31 Oct 2023 per [Apple news](https://developer.apple.com/news/?id=2s2oe3qf)). Proceeds are calculated on the price net of GST. **Verify** this in App Store Connect → Subscription → Price, which shows price and proceeds per storefront, and with an accountant.
- **Price points:** App Store Connect has up to 800 price points per currency, plus 100 higher ones on request ([ASC Help: Set a price](https://developer.apple.com/help/app-store-connect/manage-app-pricing/set-a-price/)). A$9.99 and A$29.99 are price points in live use on the AU store. A$49.99 is expected in the AUD list. **Confirm all three in the price picker** before saving. If the base country is Australia, Apple generates the other 174 storefronts. The `.storekit` file tests one storefront at a time (AUS). A USD storefront isn't needed.
- **Small Business Program:** 15% commission for developers with up to US$1M in proceeds in the prior calendar year, and for new developers. **You have to enrol; it isn't automatic.** [Small Business Program](https://developer.apple.com/app-store/small-business-program/). Without the program, subscriptions are 30% in the first year and 15% after a year of paid service. Rough proceeds at 15% after GST: annual ≈ A$38.63, offer ≈ A$23.17, monthly ≈ A$7.72. These are estimates.

---

## 6. What's implemented (this branch)

| File | What |
|---|---|
| `Shared/Core/Subscription.swift` | Pure logic, also in the SPM target: `SubscriptionPlan` (IDs, periods, trial days), `PriceMath.weeklyEquivalent` / `percentOff`, `SubscriptionFacts` → `SubscriptionAccess.resolve` (decision table, offline fail-open), `GatedAction` / `AccessGate` (only *arming a new morning* is ever gated, never a running or armed morning, I'M UP, Emergency disarm, the test alarm or Settings), `ExitOfferGate`, `TrialReminder`, `PaywallCopy` |
| `WakeLock/Store/SubscriptionStore.swift` | StoreKit 2: `Product.products`, `purchase` (verified only; `.pending` for Ask to Buy), `restore` (`AppStore.sync`, user-initiated), `Transaction.updates` listener from launch, `refresh` (group `SubscriptionInfo.status` + `Transaction.currentEntitlements` + `Transaction.all` + `isEligibleForIntroOffer`), offline cache, `consumeExitOffer()` (persisted once-only flag), `updateTrialReminder()`. `isEnabled = false`. |
| `WakeLock/WakeLock.storekit` | One group "WakeLock" with the three subscriptions at level 1, a 3-day free intro offer on the annual and offer products, AUS storefront, en_AU, Family Sharing on (change it to match the ASC decision), billing grace period on |
| `WakeLock/WakeLockApp.swift` | Owns an inert `SubscriptionStore` and passes it as an environment object. Nothing reads it. |
| `Tests/WakeLockCoreTests/SubscriptionTests.swift` | Weekly maths (0.96 / 2.31 / 0.58), the decision table, offline fail-open, best-status pick, never-gated safety actions, exit-offer gating, reminder dates, disclosure strings |

The entitlement rules carried over from `design/signature-store`: fail open until there is a determination, never grant on unverified transactions, a fresh read replaces the cache in both directions (so refunds remove access), and expiry only stops arming *new* mornings.

**Decision table** (`SubscriptionAccess.resolve`):

| StoreKit state | Access | Arm new mornings |
|---|---|---|
| no transaction in the group | `.none` | no (paywall) |
| subscribed, intro free trial | `.trial(endsAt, willAutoRenew)` | yes |
| subscribed (own or family-shared) | `.active` | yes |
| in grace period (before `gracePeriodExpirationDate`) | `.gracePeriod` | yes |
| billing retry (or grace period over) | `.billingRetry` | no; the paywall must not sell a second subscription, so show "update payment in Settings" |
| expired | `.expired` | no |
| revoked / `revocationDate` set (refund, family removed) | `.revoked` | no |
| cached (offline) subscribed past expiry with auto-renew on | `.active` (fail open) | yes |

**Debug hook (DEBUG builds only, non-visual):** in Xcode → Scheme → Run → Arguments, add `-WakeLockSubscriptionsDebug YES`. Optionally add `-WakeLockSubscriptionsDebugBuy annual` (or `monthly`, `annualOffer`) to open Apple's purchase sheet at launch. State is logged under subsystem `WakeLock`, category `subs`, in the Xcode console or Console.app. Set Scheme → Run → Options → **StoreKit Configuration** to `WakeLock.storekit`. Release builds compile the hook out.

Not done (waits for Figma approval): paywall UI, the exit-offer sheet, Settings "Manage subscription" (`.manageSubscriptionsSheet`), and gating `AlarmEngine` (one call: `subscriptions.allowsArmingNewMornings` before arming a morning that isn't armed yet).

## 7. App Store Connect setup checklist (manual, owner)

Nothing here has been created. Do it only after approving pricing.
1. Agreements, Tax and Banking: Paid Apps Agreement active, bank account, tax forms (ABN + GST registration). Enrol in the **Small Business Program**.
2. App → Subscriptions → create group **"WakeLock"** (group display name localized en-AU / en-US).
3. Create three auto-renewable subscriptions, **all Level 1**:
   - `com.wakelock.app74fca0.sub.annual`, reference "Annual", duration 1 year, display name "WakeLock Annual", description "Full WakeLock, billed yearly."
   - `com.wakelock.app74fca0.sub.monthly`, "Monthly", 1 month, "WakeLock Monthly".
   - `com.wakelock.app74fca0.sub.annual.offer`, "Annual (offer)", 1 year, "WakeLock Annual". The display name is what Apple's sheet shows, so keep it honest. Optionally "WakeLock Annual – Special Price".
4. Prices: base country **Australia**: A$49.99, A$9.99, A$29.99. Check the generated storefronts.
5. Introductory offers: annual → **Free, 3 days**, all storefronts, new subscribers. Offer product → **Free, 3 days**. Monthly → none.
6. Family Sharing: decide (see §2). It's irreversible once on.
7. Billing Grace Period: **on** (App → Subscriptions → Billing Grace Period, e.g. 16 days for annual). The code already handles `.inGracePeriod`.
8. Review information for each subscription: screenshot of the paywall (or of the exit-offer screen for the offer product), plus review notes (below).
9. App Privacy: still "Data Not Collected" (no server, no analytics). Purchases are handled by Apple.
10. App Store description: add the subscription terms and the Terms of Use (EULA) and Privacy Policy links.
11. Sandbox testers (Users and Access → Sandbox) for device tests. Optional: App Store Server Notifications aren't needed (no server).
12. Submit all three subscriptions with the app version that ships the paywall.

### Review Notes text (paste into App Review Information)
> WakeLock offers three auto-renewable subscriptions in one group (all the same level, same features): WakeLock Annual (A$49.99/year, 3-day free trial for new subscribers), WakeLock Monthly (A$9.99/month, no trial) and WakeLock Annual at a special price (A$29.99/year, 3-day free trial for new subscribers). The paywall appears after onboarding and shows Annual and Monthly. The A$29.99 plan is shown once, only to people who have never subscribed, when they close the paywall without subscribing ("×" in the top corner). To see it, use a fresh install with a new sandbox account, finish onboarding and close the paywall. It renews at A$29.99/year until cancelled, as stated on screen. Restore Purchases, the Terms of Use and the Privacy Policy are linked on every paywall. Without a subscription, alarms that are already set keep working and can always be stopped; only setting up new wake-ups requires a subscription. The subscription funds ongoing development of the AlarmKit-based wake system (new sounds, Watch improvements, reliability updates).

## 8. Test plan (owner's Mac: Xcode StoreKit testing, then sandbox on device)

Setup: Scheme → Run → Options → StoreKit Configuration = `WakeLock.storekit`, plus the debug launch argument above (until the paywall UI exists). Use Debug → StoreKit → **Manage Transactions** to inspect, refund, expire and approve. In the `.storekit` editor: Editor → *Subscription Renewal Rate* (e.g. 1 day = 1 second), *Enable Ask to Buy*, *Enable Billing Grace Period*, *Fail Transactions*.

| # | Case | Steps | Expected |
|---|---|---|---|
| 1 | Trial start | Fresh state, buy annual | Apple's sheet says 3 days free, then A$49.99/yr. Access `.trial`, `willAutoRenew` true. A reminder is scheduled at end − 24 h (check `getPendingNotificationRequests` or the log). |
| 2 | Trial converts | Speed up the renewal rate | `.active` after the trial ends, and the reminder is removed |
| 3 | Ineligible user | After #1 expires (or after a refund), delete and reinstall, then load products | `isEligibleForTrial == false`. Copy shows "A$49.99/year" and contains no "free" or "trial". Apple's sheet shows no trial. |
| 4 | Exit offer | Fresh state, call `consumeExitOffer()` (the paywall-dismiss hook) | Returns the A$29.99 product once. A second call returns nil. Relaunching still returns nil. Never shown after any subscription exists. |
| 5 | Exit offer purchase | Buy `annualOffer` | 3 days free, then A$29.99/yr |
| 6 | Monthly | Buy monthly | No trial, charged A$9.99, `.active` |
| 7 | Crossgrade | While on monthly, buy annual | Takes effect at the next renewal (different duration), and a second subscription is never created |
| 8 | Cancel | Manage Transactions → cancel auto-renew during the trial | `trial(willAutoRenew: false)`, the reminder is removed, access continues until the end, then `.expired`, and arming new mornings stops while armed mornings stay intact |
| 9 | Refund | Manage Transactions → Refund | `Transaction.updates` fires, then `.revoked`, and new mornings are gated |
| 10 | Billing retry / grace | Enable billing issues (± grace period), renew | `.gracePeriod` (access) then `.billingRetry` (no new mornings) |
| 11 | Restore | Delete the app, reinstall, Restore | `AppStore.sync`, access back. With nothing to restore: "No WakeLock subscription found…" |
| 12 | Family Sharing | Sandbox family (device) | Member gets `.active` with `isFamilyShared`. Removing the member makes it `.revoked`. |
| 13 | Ask to Buy | Enable Ask to Buy, buy | `.pending` notice. Approve in Manage Transactions, the update arrives and access is granted. Decline means nothing changes. |
| 14 | Offline | Subscribe, go to airplane mode, relaunch | The cached state is used, arming is allowed (fail open), and nothing crashes. Products fail to load and show the error text. |
| 15 | Disabled build | Run without the debug argument | No StoreKit calls (no log lines), app behaviour identical to `design/signature` |
| 16 | Unit tests | `swift test` at the repo root | `SubscriptionTests` pass along with the existing Planner/Reconciler tests |

## 9. Activation steps (after Figma approval)
1. Build the paywall and exit-offer views from Figma section 6, using `SubscriptionStore.copy(for:)` for all price text, `isEligibleForTrial`, `consumeExitOffer()` on dismiss, `restore()`, and the EULA/Privacy links.
2. Gate `AlarmEngine` only where a *new* morning is armed (`allowsArmingNewMornings`). Add a test that already-armed and running mornings are untouched.
3. Add a Settings row: subscription status and `.manageSubscriptionsSheet(isPresented:)`.
4. Finish the App Store Connect checklist (§7). Run test plan rows 1–16 locally and in sandbox on device.
5. Flip `SubscriptionStore.isEnabled = true`. Update the privacy label review, App Store description and `APP_REVIEW_SUBMISSION.md`.

## 10. Open risks
- **"First year" wording:** with no server the offer renews at A$29.99 indefinitely. The owner must accept this (§2a).
- **3.1.2(a) ongoing value** for a server-less alarm app is a judgement call by App Review.
- **Reminder at T−24 h** sits on the cancellation cut-off; 36 h is safer (§4).
- **A$49.99 price point** must be confirmed in App Store Connect. GST and proceeds should be confirmed with an accountant.
- **The exit-offer flag is per install** (UserDefaults). A reinstall could show it again, but only to someone who has never subscribed, and Apple still limits the trial to one per Apple Account.
- **Not compiled here:** the code is syntax-checked only (tree-sitter on Linux). The first Xcode build on the Mac may surface type errors in `SubscriptionStore.swift`. The StoreKit APIs used are documented for iOS 15–17.2, and the deployment target is iOS 26.1.
