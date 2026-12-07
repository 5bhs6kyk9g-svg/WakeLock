# Lifetime Membership: decision memo

*Research only, 5 Dec 2026. No app code was written or changed. Subscriptions are still OFF (`SubscriptionStore.isEnabled = false`).*

**Source tags.** [DOC] means an Apple developer document, guideline or App Store Connect Help page, fetched on 5 Dec 2026. [STORE] means an App Store listing in the AU storefront, fetched on 5 Dec 2026. [3P-S] means a third-party claim seen only in a search-result extract, because the page itself (revenuecat.com, community.revenuecat.com, airbridge.io) is blocked from this session. [REPO] means existing config or docs in this repo. [OWNER] means a price the owner gave. **ASSUMPTION** marks an input to the scenario model. **INFERENCE** marks my own reasoning from the sources above, which is not stated by Apple.

## Executive summary

1. **What it is:** a one-time **non-consumable** "LOCK IN Lifetime" sold beside the existing group: Annual **A$49.99** (3-day trial, default), Monthly **A$9.99**, and the deferred exit offer at A$29.99. It is offered only inside Settings, never on the onboarding paywall (the Pattrn pattern).
2. **The hard fact:** buying a non-consumable does **not** cancel an active auto-renewing subscription, and Apple gives no cross-type proration or credit. Upgrade proration exists only *within* a subscription group [DOC]. No StoreKit API lets the app cancel a subscription; the user must turn off renewal themselves [3P-S, RevenueCat staff].
3. **So the design must stop silent double billing:** detect the renewing subscription before purchase, show a plain disclosure, and make "Turn off your annual renewal" a mandatory step that opens Apple's manage-subscriptions sheet. Then keep checking `willAutoRenew` and keep reminding.
4. **Economics:** at A$149.99 (3.0× annual), lifetime nets about **A$115.90** at 15% commission, against **A$66.86** in expected future annual proceeds (present value) from a subscriber who renews 70% of the time. It loses money only if lifetime buyers would have renewed **about 85% or more** of the time. The buyers most likely to take lifetime are the most loyal ones, which is the classic cannibalisation risk.
5. **Benchmarks in the AU storefront [STORE]:** Pattrn lifetime is 2.3–3.0× its yearly price, Structured 3.7–4.3×, Opal 4.6×, one sec 5.0×. Third-party guidance says 5–12× is common [3P-S].
6. **Guideline 4.10:** Lifetime must sell **LOCK IN's own system** (wake enforcement, commitments, strictness, record, Desk Lock). It must never sell "blocking" or Screen Time access. Lifetime must unlock exactly what Annual unlocks; the only extras are cosmetic.
7. **Safety rule unchanged:** no plan may change alarm reliability, I'M UP, Emergency disarm or emergency exits. Expiry only stops arming *new* mornings (`AccessGate`) [REPO].
8. **Cost reality:** there is no server, so the marginal cost per lifetime user is close to zero. The real liability is the *promise*: every future iOS, AlarmKit and Creator Browser change is owed to people who never pay again.
9. **Recommendation: don't build it for 1.0. Approve the design now and build it after the data gates in §3.5:** at least 6 months of live subscriptions, a measured trial-to-paid rate, and ideally the first annual renewal cohort. Then launch at **A$149.99** in Settings only, with Family Sharing **off**, and no "credit" product.
10. **If you want founder cash sooner:** run a time-boxed "Founding Lifetime" at A$149.99 for paying annual subscribers only, after 3 months live, with the full anti-double-billing flow. That is the earliest defensible option.

---

## 1. StoreKit 2 mechanics (verified vs inferred)

### 1.1 Product type
- **Lifetime must be a non-consumable.** A non-renewing subscription is time-limited, and an auto-renewable one renews. Both are wrong for "lifetime". Non-consumables sit **outside** subscription groups, so the group rules (one subscription per group, upgrade, downgrade, crossgrade) don't apply to them. *INFERENCE from [DOC] [App Store subscriptions](https://developer.apple.com/app-store/subscriptions/): "You can offer subscriptions … alongside other in-app purchase types"; group levels are defined only between subscriptions.*
- **Proration exists only for subscription upgrades** within a group: "They're immediately upgraded and receive a refund of the prorated amount of their original subscription." Downgrades and crossgrades have no refund [DOC, same page]. **Confirmed: there is no cross-type credit.** Buying lifetime gives nothing back for the annual period already paid.
- **No automatic cancellation. Confirmed by a third party, not by Apple.** RevenueCat staff: "Purchasing a non-consumable product will not automatically cancel an active subscription … the subscription will continue to bill until it is cancelled", and developers "can't programmatically cancel an iOS subscription" [3P-S, [RevenueCat community #1156](https://community.revenuecat.com/general-questions-7/what-happens-if-a-subscribed-user-purchases-lifetime-access-1156)]. Apple's docs describe no cancel API. The only documented user path is the manage-subscriptions sheet, which offers "options to view, upgrade, downgrade, or cancel" [DOC, [showManageSubscriptions(in:)](https://developer.apple.com/documentation/storekit/appstore/showmanagesubscriptions(in:))]. **Before building, confirm this in StoreKit testing and in sandbox** (test row L3 below).

### 1.2 Entitlement reads and restore
- `Transaction.currentEntitlements` emits "a transaction for each non-consumable" and the latest transaction for each auto-renewable subscription whose state is `subscribed` or `inGracePeriod`. "Products that the App Store has refunded or revoked don't appear" [DOC, [currentEntitlements](https://developer.apple.com/documentation/storekit/transaction/currententitlements)]. So one loop sees both the lifetime and any annual subscription.
- **Restore:** reinstalling or moving to a new device needs no action, because "the app automatically has all transactions available to it upon initial launch". Call `AppStore.sync()` "only in response to an explicit user action", because it shows an authentication prompt [DOC, [sync()](https://developer.apple.com/documentation/storekit/appstore/sync())]. Guideline 3.1.1: "make sure you have a restore mechanism for any restorable in-app purchases" [DOC, [Guidelines](https://developer.apple.com/app-store/review/guidelines/)]. The existing Restore button covers this [REPO].
- `Transaction.updates` must be listened to from launch. It delivers "Ask to Buy transactions, offer code redemptions, and purchases that customers make in the App Store", plus purchases made on other devices [DOC, [updates](https://developer.apple.com/documentation/storekit/transaction/updates)]. `SubscriptionStore` already does this [REPO].
- **Ask to Buy:** `purchase()` returns `.pending`. "If a pending purchase succeeds, StoreKit delivers the resulting Transaction in the transaction updates" [DOC, [PurchaseResult.pending](https://developer.apple.com/documentation/storekit/product/purchaseresult/pending)]. The existing "Waiting for approval" notice applies. The cancel-renewal step must run when the approved transaction arrives, not when the purchase is tapped. *INFERENCE.*

### 1.3 Refunds and revocation
- `revocationDate`: "The App Store revokes a transaction when it refunds the transaction, when it revokes the transaction from Family Sharing, or when the customer loses access through an organization or group" [DOC, [revocationDate](https://developer.apple.com/documentation/storekit/transaction/revocationdate)]. A refunded lifetime disappears from `currentEntitlements`. Access then falls back to whatever subscription state exists. Treat this the same way as the existing `.revoked` handling [REPO].
- `Transaction.beginRefundRequest(in:)` shows Apple's refund sheet, and "The App Store takes up to 48 hours to either approve or deny a refund" [DOC, [beginRefundRequest(in:)](https://developer.apple.com/documentation/storekit/transaction/beginrefundrequest(in:)-9k0pj)]. If a customer requests a refund of a subscription through the app, the system turns off auto-renew (`DID_CHANGE_RENEWAL_STATUS` / `AUTO_RENEW_DISABLED`) [DOC, [notificationType](https://developer.apple.com/documentation/appstoreservernotifications/notificationtype)]. **The developer can't issue a refund or credit itself. Apple decides.** *INFERENCE from the refund docs.*

### 1.4 Family Sharing
- Family Sharing applies to "auto-renewable subscriptions or non-consumables". "After you enable Family Sharing for an Apple In-App Purchase, you can't turn it off" [DOC, [Supporting Family Sharing](https://developer.apple.com/documentation/storekit/supporting-family-sharing-in-your-app)].
- **Recommendation: OFF for lifetime.** One A$149.99 purchase would otherwise cover up to six people (the purchaser plus "up to five family members") forever. This matches D-15, "Off at launch (off → on possible later)" [REPO ROADMAP].

### 1.5 Renewals, grace period, billing retry
- A subscription that keeps renewing after lifetime is bought charges the customer normally. Billing retry lasts "up to 60 days". A grace period of 3, 16 or 28 days keeps access while Apple retries. From iOS 16.4 a system sheet asks the user to update payment on launch, and apps can "delay or suppress this sheet" through StoreKit messages [DOC, [App Store subscriptions](https://developer.apple.com/app-store/subscriptions/)].
- **INFERENCE:** for a lifetime holder, a sub in billing retry is good news: it will expire by itself. Suppress the payment-update message for lifetime holders and show "Your annual renewal failed. You don't need it. Turn it off" instead.

### 1.6 Bought during the 3-day trial
- **INFERENCE (needs test L4):** the trial is a normal subscription with auto-renew on. Buying lifetime does not stop it, so **A$49.99 is charged when the trial ends** unless the user cancels. This is the highest-risk double-billing case: it happens within 72 h and is the most likely to produce refund requests and 1-star reviews. The existing trial reminder [REPO SUBSCRIPTIONS §4] must switch to lifetime-specific copy when a lifetime is owned.

### 1.7 Offers and whether any can give an "upgrade credit"
| Mechanism | Applies to lifetime? | Can it act as a credit? | Source |
|---|---|---|---|
| Introductory offer | No (subscriptions only). A lifetime purchase doesn't consume group trial eligibility (*INFERENCE*: non-consumables aren't in the group) | No | [DOC, Implementing introductory offers](https://developer.apple.com/documentation/storekit/implementing-introductory-offers-in-your-app) |
| Promotional offer | No (subscriptions only), and it needs a server signature | No | [REPO SUBSCRIPTIONS §2] |
| Win-back offer | No. It targets *churned* subscribers, and StoreKit "displays a win-back offer sheet" in-app by default | No. **Risk:** a lifetime holder whose annual lapsed may be shown a win-back sheet. Don't configure win-back offers, or suppress the `winBackOffer` message when lifetime is owned | [DOC, Supporting win-back offers](https://developer.apple.com/documentation/storekit/supporting-win-back-offers-in-your-app) |
| Offer codes for IAP | **Yes.** Non-consumables support "Paid Offer or Free Offer" at a "discounted price" (iOS 16.3+, max 6-month expiry, 10 active offers). Eligibility is purchase history only ("never purchased", "purchased in the last 30 days", "more than 30 days ago"), not "is an active subscriber" | Partly: a discounted lifetime code. But without a server you can't hand a unique code to just one subscriber, and a custom code leaks. Weak fit | [DOC, Create offer codes for IAP](https://developer.apple.com/help/app-store-connect/manage-in-app-purchases/create-offer-codes-for-in-app-purchases) |
| Second non-consumable at a lower price (shown only to subscribers) | Yes | Yes, as a flat discount. See §2.3 | INFERENCE |

**App Store Server Notifications** (`ONE_TIME_CHARGE` for non-consumable purchases, `DID_CHANGE_RENEWAL_STATUS`, `REFUND`, `REVOKE`) [DOC, notificationType] need a server. **They aren't needed**: everything above works on device, which keeps the no-server principle [REPO].

### 1.8 Entitlement precedence (for the later design; no code now)
`own lifetime (not revoked)` > `family-shared lifetime` (only if sharing is ever enabled) > `active / trial subscription` > `grace period` > `billing retry / expired / revoked / none`. **Lifetime and Annual unlock identical capabilities.** Precedence only decides which **label** and which **nag** Settings shows, never what works. `AccessGate` stays the only gate (arming new mornings) [REPO].

### 1.9 Guidelines 3.1.1, 3.1.2 and "membership"
- **3.1.2(b):** "should not be able to inadvertently subscribe to multiple variations of the same thing" [DOC]. Lifetime is not a subscription, but a renewing annual next to a lifetime unlock is the same harm in practice. The pre-purchase disclosure and the mandatory cancel step in §2 are the mitigation. *INFERENCE: this is the single biggest App Review and reputation risk of the feature.*
- **3.1.2(a):** "you should not take away the primary functionality existing users have already paid for" [DOC]. Once sold, lifetime commits you to keeping everything it covered. Define the scope precisely (§3.6).
- **3.1.2(c):** "clearly describe what the user will get for the price" [DOC].
- **"Membership":** Apple's own guideline uses "a platinum membership" as an example (3.1.2(a)) [DOC], so the word is acceptable. **INFERENCE:** label it "**LOCK IN Lifetime: one-time purchase, no renewal**". Never write "lifetime subscription": it is not a subscription, and the word implies renewal (2.3.1 / 3.1.2(a) accuracy).
- **2.3.1(a):** a product shown only in Settings, or only to subscribers, must be reachable for review. Say how to reach it in the Review Notes, as already done for the exit offer [REPO ROADMAP R4].
- **4.10:** "You may not monetize … Apple services and technologies, such as … Screen Time APIs" [DOC]. The existing analysis applies unchanged: sell WakeLock's own system, never "Pro blocking" [REPO `validation/family-controls:docs/validation/family-controls/APPLICATION.md` §2.3]. For lifetime this means:
  - the Lifetime card lists the same system benefits as Annual;
  - no lifetime-only blocking feature (extra shields, more blocked apps, longer locks);
  - no copy such as "unlock blocking forever".
  - How strictly 4.10 is enforced for self-control apps is still **[UNVERIFIED]**.

---

## 2. Duplicate-billing prevention

### 2.1 Flow (Settings → Membership → "Get Lifetime")
1. **Pre-check (on device):** read the group's `SubscriptionInfo.status`. Set `renewing = state ∈ {subscribed, inGracePeriod, inBillingRetryPeriod} && renewalInfo.willAutoRenew`. Also note `isFreeTrial`, `expirationDate`, `ownershipType` and the renewal price [REPO `SubscriptionFacts` already holds these].
2. **Disclosure sheet.** Shown before Apple's sheet whenever `renewing` is true. If the subscription is `.familyShared`, show variant D instead. The primary button continues to Apple's purchase sheet. The secondary button is "Not now".
3. **Purchase:** Apple's sheet. `.pending` (Ask to Buy) shows "Waiting for approval". The flow resumes from `Transaction.updates`.
4. **Mandatory step (full screen, can't be swiped away):** "One more step: turn off your annual renewal". The button opens `.manageSubscriptionsSheet`. "I'll do it later" is allowed, but it is a visible secondary button and the reminder stays on.
5. **Re-check** when the sheet closes, on every launch and on every `Transaction.updates` event. While `willAutoRenew` is still true and a lifetime is owned:
   - show a persistent Settings banner;
   - one local notification **3 days** before the renewal date, and another at **36 h**. This reuses the trial-reminder mechanism with its 36 h lead (D-16) [REPO].
   - Nothing more. No daily nagging.
6. **Done state:** "Annual renewal off. Your paid year runs until {date}; after that, Lifetime simply continues."

### 2.2 Edge cases
| Case | What the app can know | Handling |
|---|---|---|
| Subscription on a **different Apple Account** | Nothing. StoreKit only sees the current account. *INFERENCE* | FAQ line in the done state: "Subscribed with another Apple Account? Cancel it in that account's Settings." |
| Subscription is **family-shared** to this user | `ownershipType == .familyShared` | The purchaser pays, not this user. Variant D says buying is optional and that their family organiser can keep or cancel the subscription. No cancel step |
| Lifetime holder is the **family organiser** | Own sub, sharing on | Same flow. Warn that cancelling ends family members' access to the subscription |
| Sub in **grace period / billing retry** | `inGracePeriod` / `inBillingRetryPeriod` | Still renewing: show the cancel step. Suppress the payment-update prompt for lifetime holders (§1.5) |
| Bought **during the trial** | `isFreeTrial`, `expirationDate` | Variant B copy with the exact charge date. Strongest reminder (§1.6) |
| **Monthly** subscriber | period = month | Variant C. Overlap is at most one month |
| **Lifetime refunded** | `revocationDate`, gone from entitlements | Fall back to subscription state. If none, show the normal paywall. Armed mornings stay armed (`AccessGate`) |
| **Annual refunded**, lifetime kept | Sub `.revoked` | Nothing changes. Show Lifetime |
| User **re-subscribes** while holding lifetime | Sub renewing again | Don't show the paywall to lifetime holders. If it happens elsewhere, the banner returns |
| Lifetime bought on **another device** | Arrives via `updates` | Show the cancel step on the next launch |

### 2.3 Can a "credit" be approximated legitimately?
| Option | Guideline risk | Complexity | Verdict |
|---|---|---|---|
| **A. No credit, honest disclosure** (paid annual time is kept, not lost) | Lowest | Lowest | **Recommended** |
| **B. Second non-consumable "Lifetime (subscriber price)"**, e.g. A$129.99 vs A$149.99 public, shown only while a paid annual is active | Low to medium. Hidden product must be in Review Notes (2.3.1). Two products grant one entitlement. Restore must accept either. Being shown only to subscribers is a price difference, not deception, if the copy is truthful (*INFERENCE*) | Medium: two products, screenshots, review, test rows | Maybe later, as a deliberate *loyalty price*, not a "credit" |
| **C. Pro-rata by remaining term** (several products at descending prices, chosen by `expirationDate`) | Medium: many hidden products; copy like "credit for your remaining months" implies Apple refunds, which it doesn't | High | **Reject** |
| **D. Point users to Apple's refund sheet** for the annual | Medium: invites refunds Apple may deny; may look like gaming refunds | Low | **Reject** as a feature. Don't promise refunds |
| **E. Offer code** for a discounted lifetime | Low | Needs code distribution. Custom codes leak | Reject for now |

**Why A is fair:** the annual period the customer paid for keeps running. Nothing is double-charged as long as they turn off renewal. The only "loss" is that the overlap months were already paid for. Say this plainly instead of inventing a credit.

### 2.4 Disclosure copy (draft, plain English; price strings from `Product.displayPrice` at runtime)
**Lifetime card (any user):**
> **LOCK IN Lifetime — A$149.99, once.** One payment. No renewal. Everything in Membership, for as long as LOCK IN is available on the App Store, plus the Lifetime icon and member card. Restore any time on your Apple Account.

**Variant A, active annual renewing:**
> **You still have an annual subscription.** Buying Lifetime doesn't cancel it, and Apple doesn't refund or credit the time left. Your year stays active until **{12 Mar 2027}**, then renews at **A$49.99** unless you turn it off. After you buy, we'll take you to Apple's subscription settings so you can turn off renewal. It takes 10 seconds.
> [Continue to purchase] [Not now]

**Variant B, in free trial:**
> **Your free trial will turn into a paid year.** Buying Lifetime doesn't cancel the trial. Unless you turn it off, Apple will charge **A$49.99 on {8 Dec 2026}**. After you buy, we'll take you straight to turn it off.

**Variant C, monthly:** as A, with "renews at **A$9.99** on {date}".

**Variant D, family-shared subscription:**
> You get Membership through your family's subscription. You don't need to buy anything. If you buy Lifetime, your family organiser's subscription doesn't change.

**Mandatory step after purchase:**
> **Lifetime is yours. Now stop the annual charge.** Your annual subscription is still set to renew at A$49.99 on {date}. Tap below and choose **Cancel Subscription**. You keep everything either way.
> [Turn off annual renewal] (secondary: I'll do it later)

**Reminder notification (3 days and 36 h before):**
> "You own LOCK IN Lifetime, but your annual plan still renews on {date} for A$49.99. Turn it off in Settings → Membership."

---

## 3. Pricing exploration

### 3.1 Candidates (AUD, GST-inclusive storefront prices)
Net proceeds = price ÷ 1.1 (GST) × (1 − commission). These are estimates, using the same method as SUBSCRIPTIONS §5 [REPO]. Annual A$49.99 nets **A$38.63** at 15%.

| Lifetime | × Annual (A$49.99) | × Monthly (A$9.99) | Net @15% (Small Business Program) | Net @30% | Renewals a retained annual subscriber pays to match |
|---|---|---|---|---|---|
| A$99.99 | 2.0× | 10.0× | A$77.26 | A$63.63 | 2.0 |
| A$129.99 | 2.6× | 13.0× | A$100.45 | A$82.72 | 2.6 |
| **A$149.99** | **3.0×** | 15.0× | **A$115.90** | A$95.45 | 3.0 |
| A$199.99 | 4.0× | 20.0× | A$154.54 | A$127.27 | 4.0 |

**Commission trap:** without the Small Business Program, a lifetime sale pays 30%, but a subscription pays only 15% "after a year of paid service" [REPO SUBSCRIPTIONS §5]. The program's 15% covers "paid apps and Apple In-App Purchases" [DOC, [Small Business Program](https://developer.apple.com/app-store/small-business-program/)]. **Enrolment is a precondition** (it is already ROADMAP Phase 0, item 5).

### 3.2 Public benchmarks (AU storefront, 5 Dec 2026 [STORE])
Listings show "$" with no code; it is the AU store, so the amounts are presumed A$. Only the top 10 IAPs are listed, so some may be missing.

| App | Yearly | Lifetime | Lifetime ÷ yearly |
|---|---|---|---|
| Pattrn ([listing](https://apps.apple.com/au/app/-/id6740924171)) | $29.99, $59.99 | $69.99, $89.99 ("Pattrn Pro Lifetime $89.99") | 1.2–3.0× |
| Structured ([listing](https://apps.apple.com/au/app/id1499198946)) | $29.99–$34.99 | $129.99 | 3.7–4.3× |
| Opal ([listing](https://apps.apple.com/au/app/opal-screen-time-control/id1497465230)) | $129.99 | $599.99 | 4.6× |
| one sec ([listing](https://apps.apple.com/au/app/id1532875441)) | $29.99 | $149.99 (Family Lifetime $229.00) | 5.0× |
| Streaks ([listing](https://apps.apple.com/au/app/streaks/id963034692)) | none | Paid app $9.99 upfront, no IAP listed | n/a |

- **Owner's Pattrn data point [OWNER]:** US$29.99 annual, then a US$59.99 lifetime offer (2.0×). The US listing's top-10 IAPs show "Lifetime $44.99" and several yearly prices [STORE US]. **US$59.99 couldn't be confirmed** (the top-10 list may omit it, or the price may vary by offer).
- **Third-party guidance [3P-S]:** RevenueCat's lifetime guide says lifetime is "often priced at 5–12x the annual subscription, designed to sit just above your expected lifetime value" ([RevenueCat blog](https://www.revenuecat.com/blog/growth/lifetime-subscriptions)). RevenueCat SOSA 2025 says 35% of apps mix subscriptions with consumables or lifetime purchases. Its one-year retention blog gives a median annual-plan one-year retention of 28% (IQR 17–43%) ([blog](https://www.revenuecat.com/blog/growth/one-year-retention-rates-insights)). A second-hand figure gives a median yearly-plan 12-month retention of 44.1%. These conflict and **weren't opened**. They are shown here as context, not as model inputs.

### 3.3 Scenario model (all inputs are labelled assumptions)
- **ASSUMPTION 1:** the buyer is a **paid annual subscriber** whose current year is already paid (sunk). Lifetime replaces only *future* renewals.
- **ASSUMPTION 2:** the annual renewal probability *r* is constant each year: **50% / 70% / 85%** (low / mid / high). No WakeLock data exists. Lifetime buyers self-select toward high *r*.
- **ASSUMPTION 3:** 15% commission on both (Small Business Program). Discount rate **10%** a year. 10-year horizon. GST removed.
- Expected future renewals are r + r² + …, which is about **1.0 / 2.3 / 4.6** renewals.

| Lifetime | PV foregone renewals @ r=50% (A$32.18) | @ r=70% (A$66.86) | @ r=85% (A$121.37) | Undiscounted break-even year @ r=85% |
|---|---|---|---|---|
| A$99.99 (net A$77.26) | **+A$45.09** | +A$10.40 | **−A$44.10** | year 3 |
| A$129.99 (net A$100.45) | +A$68.27 | +A$33.58 | −A$20.92 | year 4 |
| **A$149.99 (net A$115.90)** | +A$83.72 | **+A$49.04** | −A$5.47 | year 5 |
| A$199.99 (net A$154.54) | +A$122.36 | +A$87.67 | **+A$33.17** | year 8 |

Cells show net gain per converting subscriber: lifetime net minus the PV of foregone renewals. The break-even year is the year in which the subscriber's *expected* cumulative renewal proceeds would pass lifetime. At r = 50% or 70% they never do, so lifetime always wins.

**Reading the table:**
- Lifetime only loses money when it converts subscribers who would have renewed at about 85% or more. At **A$149.99** the worst case is roughly break-even.
- At A$99.99 (Pattrn's 2× multiple) it loses clearly on loyal users.
- **Incremental buyers add on top:** churning subscribers and people who would never subscribe pay lifetime proceeds against zero foregone revenue.
- Keeping lifetime **off the onboarding paywall** removes the biggest cannibalisation path: new users who would have started the annual trial.
- **Cash:** lifetime is paid up front, which helps an indie fund the next phase (ROADMAP Phase 2/3). Treat it as a one-off, not as recurring revenue.
- **Not modelled:** monthly subscribers taking lifetime (A$7.72/mo net; 15 months to match at A$149.99), refunds, price changes and Family Sharing (assumed off).

### 3.4 Real costs
- **Ongoing work with no ongoing revenue:**
  - yearly major iOS releases;
  - AlarmKit behaviour changes (see `docs/ALARMKIT_COMPLIANCE.md`);
  - Family Controls API churn (one sec's developer reports iOS 26 DeviceActivity problems [REPO COMPETITORS]);
  - the Creator Browser, estimated at **~0.5 week/month** of maintenance as Instagram and TikTok change [REPO ROADMAP].
- With no server, the marginal cost per user is close to zero. The **cost is fixed and owed to every lifetime holder** whether or not anyone keeps paying.
- **Liability:** the promise. If you later add a server-backed feature (official APIs, sync, AI), you must have defined upfront whether lifetime includes it (3.1.2(a) "should not take away"). Shutting down or relaunching under a new bundle ID strands lifetime holders.
- **Support load:** "I was double charged" tickets go to Apple refunds, but the 1-star reviews land on you [REPO COMPETITORS: "Billing trust is a recurring complaint category"].

### 3.5 Recommendation (ruthless)
1. **Don't build lifetime for 1.0.** There are zero subscribers today, payments are OFF, there is no paywall UI and nothing is set up in App Store Connect [REPO AUDIT #20]. Lifetime pricing without retention data is a guess that is hard to undo. Every sale is permanent. Prices can only go up for future buyers.
2. **Gate on data:**
   - (a) **6 months** live with subscriptions;
   - (b) at least **300 trial starts** and a measured trial-to-paid rate (ROADMAP's own threshold) [REPO];
   - (c) monthly churn known.
   - Ideally wait for **(d)** the first annual renewal cohort (month 12–13). If it shows annual renewal **≥ 80%**, use **A$199.99** or skip lifetime. If **≤ 70%**, A$149.99 is clearly positive.
3. **Price: A$149.99 (3.0×)** as the default. It is in line with Structured and one sec in the AU store, above Pattrn, and roughly break-even even in the loyal-user case. Not A$99.99.
4. **Placement:** Settings only (the Pattrn pattern). Never on onboarding, never in the exit-offer flow, never as a 4 a.m. prompt.
5. **Optional earlier step:** a **Founding Lifetime** at A$149.99 for active paid annual subscribers only, time-boxed (e.g. 30 days, stated plainly, no countdown timer, per 5.6 [REPO R5]), after 3 months live. It buys the "back the app" cash RevenueCat describes [3P-S] while limiting cannibalisation to a known cohort.

### 3.6 Scope wording (needed before any sale)
"LOCK IN Lifetime includes every feature in LOCK IN Membership, now and in future versions of this app, on your Apple Account, for as long as the app is offered on the App Store. It doesn't include separately priced services that need our servers, if we ever offer any." **Get legal review** under the Australian Consumer Law before shipping. *Not verified here.*

---

## 4. Exclusive bonuses (cosmetic only; no core, discipline, safety or Screen Time gating)

**Hard rule:** alarm reliability, the audible fallback, I'M UP, Emergency disarm, every restriction's emergency exit, strictness levels, Desk Lock, blocking and the record behave **identically** on Annual, Monthly and Lifetime. The only thing ever gated is arming new mornings when there is no entitlement [REPO `AccessGate`].

| Perk | Annual | Lifetime | Feasibility / maintenance | Flag |
|---|---|---|---|---|
| Alternate app icons | 2 icons | + "Lifetime" mark icon | `setAlternateIconName`, declared in `CFBundleAlternateIcons`; check `supportsAlternateIcons` [DOC, [UIKit](https://developer.apple.com/documentation/uikit/uiapplication/setalternateiconname(_:completionhandler:))]. Each icon needs iOS 26 light, dark and tinted variants [REPO BRAND_LAUNCH] | Rebrand cost if the name changes (BRAND_NAMES) |
| Membership card in Settings | "Member since {originalPurchaseDate}" | Lifetime card | On device, from the transaction | None |
| "Founder" number (#0001…) | — | — | **Needs a server** to assign sequential numbers. Conflicts with no-server | Replace with "Founding member: joined before {date}", computed from `originalPurchaseDate` |
| Themes / accent colours | 1 extra | All | Every theme multiplies D2 UI QA (contrast, Watch, widgets, Live Activity) | Medium maintenance. Keep it to accent colours only |
| Extra philosophy collections | — | Bonus collection | Content only. Sources must stay verifiable [REPO PHILOSOPHY] | The default daily philosophy stays free |
| Custom alarm sounds | — | — | — | **Reject:** sound affects waking reliability. It must not differ by plan |
| More blocked apps, longer locks, "strict+" | — | — | — | **Reject: 4.10** (sells Screen Time capability) |
| TestFlight early access | — | Opt-in | Needs an email address, which breaks "Data Not Collected" if handled in-app | Offer it via a public TestFlight link only |

---

## 5. Settings → Membership: required states

All dates and prices come from StoreKit. Every state shows **Restore Purchases** plus links to Terms and Privacy [REPO SUBSCRIPTIONS §3].

| State | Headline | Details | Actions |
|---|---|---|---|
| Free trial | "Free trial: ends {date}" | "Then A$49.99/year unless cancelled 24 h before" (or "Renewal off: ends {date}") | Manage subscription. Lifetime row hidden during trial (*recommended*) |
| Monthly | "Monthly: renews {date}, A$9.99" | Next charge | Manage. "Get Lifetime" (variant C) |
| Annual | "Annual: renews {date}, A$49.99" | Member since | Manage. "Get Lifetime" (variant A) |
| Annual, renewal off | "Annual: ends {date}" | "You won't be charged again" | Manage (resubscribe). Lifetime |
| Lifetime | "LOCK IN Lifetime" | Card, member since, "One-time purchase. No renewal" | Icons. Restore |
| Lifetime + sub still renewing | "Lifetime ✓, but your annual still renews {date} (A$49.99)" | Warning style, persistent | **Turn off renewal** (manage sheet) |
| Billing issue (grace) | "Payment problem: access until {grace date}" | Apple is retrying | Update payment (Apple). For lifetime holders: "You don't need this subscription. Turn it off" |
| Billing retry, no grace | "Payment problem" | "New mornings can't be armed. Armed ones still ring." | Update payment. Restore |
| Expired / refunded | "Membership ended {date}" / "Refunded" | "Your alarms already set keep working" | Plans (normal paywall). Restore |
| Family-shared | "Membership from your family" | Organiser controls billing | Variant D info. Lifetime optional |

---

## 6. Open decisions for the owner

| # | Decision | Recommended answer |
|---|---|---|
| L1 | Build lifetime for 1.0? | **No.** Approve this design and revisit after the §3.5 data gates |
| L2 | Lifetime price | **A$149.99 (3.0×)**. A$199.99 if first-year annual renewal comes in ≥ 80% |
| L3 | Placement | **Settings only.** Never onboarding, never the exit offer |
| L4 | Offer lifetime during the free trial? | **No.** Show it only to paid, lapsed or monthly users. Removes the 72-hour double-charge case |
| L5 | Family Sharing on lifetime | **Off** (irreversible once on; matches D-15) |
| L6 | "Credit" for remaining annual time | **No credit.** Honest disclosure (option A). Consider a subscriber price (B) only as a later loyalty test |
| L7 | Founding Lifetime earlier (3 months live, paid annual subscribers, 30 days) | **Optional.** Yes only if cash is needed for Phase 2/3 |
| L8 | Scope wording (§3.6) | Adopt it, with legal review |
| L9 | Win-back offers once lifetime exists | Don't configure them, or suppress them for lifetime holders |
| L10 | Perks | Icons + member card + accent colours only. Founder number replaced by a date-based "Founding member" |
| L11 | Small Business Program | **Enrol before any lifetime sale** (otherwise lifetime pays 30% vs 15% on renewals) |

### Tests to add when built (sandbox and StoreKit testing)
- **L1:** buy lifetime with no subscription.
- **L2:** buy lifetime as an annual subscriber.
- **L3:** confirm the subscription keeps `willAutoRenew = true` after the lifetime purchase. This verifies §1.1.
- **L4:** buy during the trial; confirm the trial converts and is charged unless cancelled.
- **L5:** monthly subscriber.
- **L6:** Ask to Buy.
- **L7:** refund the lifetime; confirm the fall-back state.
- **L8:** refund the annual while lifetime is kept.
- **L9:** billing retry with lifetime owned (message suppression).
- **L10:** reinstall / new device; lifetime is present without a restore.
- **L11:** family-shared subscription user.
- **L12:** win-back sheet with a lapsed annual and lifetime owned.

---
*Not verified in this session:*
- Apple has no page stating "a non-consumable doesn't cancel a subscription". The claim rests on Apple's documented proration rules, the absence of a cancel API, and RevenueCat staff statements seen only in search extracts.
- RevenueCat, Airbridge and community pages were blocked; their numbers are search extracts.
- Pattrn's US$59.99 lifetime couldn't be confirmed.
- AU listing currencies are presumed A$.
- How 4.10 is enforced for self-control apps.
- Australian Consumer Law implications of "lifetime".

## 7. Owner decisions — 5 Dec 2026 (provisional)

| # | Decision |
|---|---|
| L1 | Membership architecture approved: monthly + annual (3-day trial) on onboarding; lifetime only as an in-app upgrade from Settings. |
| L2 | Transparent billing safeguards approved (pre-purchase disclosure, acknowledgement for active subscribers, dedicated "Cancel annual renewal" step, persistent Settings warning while a subscription still renews). |
| L3 | Remove all wording implying a physical card or invented scarcity. Member numbers, if used, are issued sequentially at purchase and never imply limited supply. |
| L4 | **A$149.99 is a provisional modelling price only**, not a final commitment. |
| L5 | Explore a Founding Lifetime offer about three months after launch, **subject to** engagement, retention and financial modelling. Any time limit must be genuine. |
| L6 | No invented scarcity, no artificial discounts or reference ("was") prices. |
| L7 | Purchasing is **not** to be implemented yet. |
| L8 | Lifetime visual identity: the everyday app stays monochrome; lifetime is a deliberate, visually extraordinary exception. Three card animation directions under exploration (blue/cyan liquid beneath dark glass — preferred, original design; liquid chrome; machined sweep), plus a blue-liquid lifetime icon and a swipeable benefits showcase. |
| L9 | Membership design work is secondary to the physical-device build and reliability testing. |
| L10 | (7 Dec 2026) Lifetime visual direction: **B Electric Blue** chosen as the lead concept (Figma page "Premium Visual Direction — Animated Membership Concepts"). Accepted risk: closest to the Pattrn reference — must be differentiated before shipping (own palette, layout, motion, card composition; no strikethrough/reference pricing). Wider-application moments (Today dial, hybrid everyday/premium treatments) still undecided. |
