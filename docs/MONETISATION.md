> ⚠️ **SUPERSEDED, see `docs/MONETISATION_FLAG.md`.** This document describes the cancelled lifetime model.

# WakeLock: Monetisation (prepared, OFF)

*Prepared 2 Dec 2026; trial changed to **3 days** on 2 Dec 2026 (owner-approved). Status: **code prepared, payments OFF** (`Store.isEnabled = false`). The owner has approved preparing this, not turning it on. `WakeLockApp` creates one `Store` for the environment, but with the flag off it never touches StoreKit, its state is always `.unlocked`, and every view that reads it (Home trial line, Settings lifetime rows, onboarding trial page) is guarded by `Store.isEnabled`, so the app behaves exactly like the RC. The engine is **not** gated (§4 stays unapplied).*

**[F]** = sourced fact (quote + URL). **[J]** = our judgement.

| File | What it is |
|---|---|
| `Shared/Core/Entitlement.swift` | Pure rules: `EntitlementState.resolve(...)`, `allowsArmingNewMornings`, `EntitlementGate`. In the app target **and** the `WakeLockCore` SwiftPM target (Package.swift already compiles all of `Shared/Core`). |
| `Tests/WakeLockCoreTests/EntitlementTests.swift` | 14 tests (`swift test` on a Mac): 0/1/2/3-day boundaries, DST both ways, clock set backwards, the trial label, the safety gate. |
| `WakeLock/Store/Store.swift` | StoreKit 2: products, purchase, restore, `Transaction.updates`, entitlement refresh, offline cache, feature flag, `resolvedState(at:)` / `trialLabel(at:)`. |
| `WakeLock/Store/PaywallView.swift` | `PaywallView` (Figma 08 · Monetisation M1 Trial available 36:7, M2 Trial ended 36:67) and `TrialOfferView` (M3 Onboarding · Start your trial 36:127). |
| `WakeLock/Views/HomeView.swift`, `SettingsView.swift`, `OnboardingView.swift` | M4 Home trial footnote, M5 Settings "WakeLock Lifetime" + "Restore purchase" rows, M3 onboarding page. All behind `Store.isEnabled`. |
| `WakeLock/WakeLock.storekit` | Local StoreKit testing configuration. In the project navigator, not in any target. |

Business model (approved): free download, a **3-day free trial**, then a one-time **US$9.99 lifetime unlock** (non-consumable). No subscription, no backend, no accounts, no analytics. **Nothing is ever charged automatically:** both products are non-consumables, which are one-off purchases the customer confirms with the App Store sheet. When the trial ends nothing is billed; the customer simply sees the unlock offer.

| Product | ID | Type | Price | Display name | Family Sharing |
|---|---|---|---|---|---|
| Trial | `com.wakelock.app74fca0.trial3d` | Non-consumable | $0 (Price Tier 0) | 3-Day Trial | **Off** |
| Lifetime | `com.wakelock.app74fca0.lifetime` | Non-consumable | US$9.99 | WakeLock Lifetime | **On** |

---

## 1. Trial design: decision and research

### Recommendation: (a) a $0 non-consumable "3-Day Trial" IAP

1. Use a $0 non-consumable named **"3-Day Trial"**: the mechanism App Review 3.1.1 names for non-subscription apps. The guideline fixes no length ("XX-day Trial"), so 3 days is valid.
2. Its verified `Transaction` date is the trial start. It survives deleting the app and follows the Apple Account to other devices, with no server.
3. Tell customers **"3 days free"**. Mornings can be shown as context ("you've woken with WakeLock 4 times"), never as the meter.
4. A strictly morning-counted trial would need state that only the device holds. Without a backend it can be reset, isn't shared across devices, and doesn't match the guideline's "time-based" wording.
5. During the trial **everything** is available. When the trial ends, only **arming new mornings** stops. Mornings already armed, I'M UP, Emergency disarm, the test alarm and Settings keep working.

### What Apple says

- **App Review Guidelines 3.1.1** [F] (https://developer.apple.com/app-store/review/guidelines/#in-app-purchase):
  > "Non-subscription apps may offer a free time-based trial period before presenting a full unlock option by setting up a Non-Consumable IAP item at Price Tier 0 that follows the naming convention: "XX-day Trial." Prior to the start of the trial, your app must clearly identify its duration, the content or services that will no longer be accessible when the trial ends, and any downstream charges the user would need to pay for full functionality."

  Also in 3.1.1:
  > "Apps may not use their own mechanisms to unlock content or functionality, such as license keys, augmented reality markers, QR codes, cryptocurrencies and cryptocurrency wallets, etc."

  > "...you should make sure you have a restore mechanism for any restorable in-app purchases."
- **`Transaction.currentEntitlements`** [F] (https://developer.apple.com/documentation/storekit/transaction/currententitlements): emits "A transaction for each non-consumable Apple In-App Purchase", and "Products that the App Store has refunded or revoked don't appear in the current entitlements."
- **`Transaction.purchaseDate`** [F] (https://developer.apple.com/documentation/storekit/transaction/purchasedate): "The date that the App Store charged the user's account for a purchased or restored product..." Because "restored" is in that sentence, `Store` uses the **earlier of `purchaseDate` and `originalPurchaseDate`** ("The date of purchase for the original transaction", https://developer.apple.com/documentation/storekit/transaction/originalpurchasedate). A restore then can't restart the trial. [J]
- **`AppStore.sync()`** [F] (https://developer.apple.com/documentation/storekit/appstore/sync()): "Calling sync() displays a system prompt that asks users to authenticate with their App Store credentials. Call this function only in response to an explicit user action..." and "When users reinstall your app or download it on a new device, the app automatically has all transactions available to it upon initial launch."
- **`Transaction.updates`** [F] (https://developer.apple.com/documentation/storekit/transaction/updates): "This sequence receives transactions that occur outside of the app, such as Ask to Buy transactions, offer code redemptions, and purchases that customers make in the App Store. It also emits transactions that customers complete in your app on another device." And: "Create a Task to iterate through the transactions from the listener as soon as your app launches."
- **`AppTransaction.originalPurchaseDate`** [F] (https://developer.apple.com/documentation/storekit/apptransaction/originalpurchasedate): "The date the customer originally purchased the app from the App Store... remains the same, even if the customer deletes and reinstalls the app. In the sandbox testing environment, the original purchase date is always 2013-08-01..."
- **`Transaction.revocationDate`** [F] (https://developer.apple.com/documentation/storekit/transaction/revocationdate): "The App Store revokes a transaction when it refunds the transaction, when it revokes the transaction from Family Sharing, or when the customer loses access through an organization or group."

### The three options compared

| | (a) $0 "3-Day Trial" IAP **(recommended)** | (b) Count mornings in Keychain | (c) `AppTransaction.originalPurchaseDate` + 3 days |
|---|---|---|---|
| Guideline fit | Exactly the sanctioned mechanism (3.1.1) | Not the named mechanism; a "morning" meter isn't "time-based" [J] | Not the named mechanism. An implicit trial with no explicit start, so it's hard to meet "Prior to the start of the trial, your app must clearly identify..." [J] |
| Survives deleting the app | Yes (App Store record) | Usually today (Keychain items have historically outlived deletion), but Apple doesn't promise this [J] | Yes |
| Other devices / new phone | Yes (same Apple Account) | No (Keychain sync needs iCloud Keychain and a synchronizable item, and is still device-local in practice) | Yes |
| Starts when | Customer taps "Start 3-day free trial" / "Try free for 3 days" after reading the terms | First I'M UP | At **download**, even if the app sits unopened for weeks |
| Tamper resistance | Signed, verified by StoreKit | Can be reset by Keychain reset or device restore without backup | Signed |
| Extra work | One more IAP in App Store Connect; one tap for the customer | Custom storage, migration, edge cases (skipped mornings, Emergency disarm, test alarms) | None |
| Sandbox testing | Works with the `.storekit` file | Works | Always 2013-08-01 in sandbox, so hard to test [F] |

**Why not a strictly morning-based trial [J].** "Three mornings" means three real wake-ups, and only this iPhone knows when they happen. With no server, that count lives in on-device storage the customer controls: UserDefaults, which is wiped when the app is deleted, or Keychain, which isn't guaranteed to survive and isn't shared across devices. Apple's sanctioned trial is explicitly "time-based" and keyed to a $0 IAP. A morning meter would also reward *not* using the app ("save" trial mornings), and the line between a skipped morning, a test alarm and an Emergency-disarmed morning would be ours to argue with customers. Three calendar days for an alarm used every morning gives about the same three mornings, and it's honest and verifiable.

**Copy:** "3 days free" / "Try free for 3 days". Remaining time is shown unobtrusively as "Trial · 2 days left" / "Trial · ends today" (`EntitlementState.trialLabel(now:calendar:)`), never as a blocking screen.

**First-launch flow [J].** `.trialAvailable` does **not** allow arming (`allowsArmingNewMornings == false`), because the guideline requires the trial to start explicitly after its terms are shown. With the flag on, onboarding's `finish()` shows one more page, `TrialOfferView` (Figma M3), before Home:

- "Try WakeLock free for 3 days."
- "Everything is included during the trial. After 3 days, a one-time purchase of {displayPrice} keeps WakeLock arming new mornings. No subscription, and nothing is charged automatically." The price is the real `Product.displayPrice`, and "Start 3-day free trial" stays disabled until it has loaded, so the downstream charge is always on screen before the trial can start.
- Buttons: **Start 3-day free trial** (buys the $0 item, ember), **Unlock for life · {displayPrice}**, and **Not now · Restore purchase**.

The paywall (M1) keeps "Unlock for life · {displayPrice}" as the one ember action and "Try free for 3 days" as the secondary button, shown only while `.trialAvailable`. After expiry (M2) it shows the ember eyebrow "Your 3-day trial has ended" and no trial button.

### 3.1.1 disclosure checklist (what the customer sees before the trial starts)

| Required by 3.1.1 | Where |
|---|---|
| Duration | "Try WakeLock free for 3 days." (M3), "Try free for 3 days" and "3 days free, …" (M1) |
| What stops when it ends | "keeps WakeLock arming new mornings" (M3); "a one-time purchase to keep arming new mornings" (M1 fine print) |
| Downstream charge | "a one-time purchase of {displayPrice}" (M3); "Unlock for life · {displayPrice}" (M1, same screen as the trial button) |
| No automatic charge | "No subscription, and nothing is charged automatically." (M3); "No subscription; nothing is charged automatically." (M1/M2) |

### Reinstall and multi-device protection

The trial start is the **earliest of `purchaseDate` and `originalPurchaseDate`** of the verified, unrevoked $0 non-consumable transaction in `Transaction.currentEntitlements` (`Store.refreshEntitlements()`). Consequences:

- **Delete and reinstall:** the transaction is still on the Apple Account. StoreKit provides it at first launch [F], so the trial is not restarted. `originalPurchaseDate` stops a restore from moving the start date.
- **Another device on the same Apple Account:** same transaction, same start date, same days left.
- **`AppStore.sync()`** ("Restore purchase") restores it if the device's copy is missing.
- **Buying the trial again:** a non-consumable can't be bought twice; the App Store returns the existing transaction.

Residual limits (accepted) [J]:
- **A different Apple Account gets a new trial.** There is no server and no device fingerprinting (and adding either would change the "Data Not Collected" privacy label). Abuse costs the abuser an Apple Account per 3 days, which isn't worth defending for a US$9.99 one-time unlock.
- **No server:** no App Store Server Notifications, no receipt validation service. Verification is StoreKit 2's on-device JWS check.
- **Refunds and revocation are handled:** a refunded or family-revoked transaction disappears from `currentEntitlements` and `Store` also skips `revocationDate != nil`. A refunded lifetime drops the state back to trial/expired (armed mornings still ring, §3). A revoked trial transaction makes the trial available again (rare, costs nothing).
- **Device clock:** a clock set backwards counts as day 0 and can never add days beyond 3; a clock set forwards only ends the trial early.

---

## 2. Entitlement state machine

```
                 buy lifetime / restore / family share
   ┌──────────────────────────────────────────────────────────────┐
   │                                                              ▼
trialAvailable ──Start trial ($0 IAP)──► trial(daysLeft, endsAt) ──► unlocked
   │                                       │ now >= endsAt            ▲
   │                                       ▼                          │
   │                                    expired ───── buy / restore ──┘
   └─(lifetime refunded: back to whatever the trial says) ◄── unlocked
```

`EntitlementState.resolve(lifetimeOwned:trialStart:now:trialDays:calendar:)` is the only place this is decided:

1. `lifetimeOwned` → `.unlocked` (it wins over everything).
2. No trial start → `.trialAvailable`.
3. `start = min(trialStart, now)`: a clock set backwards, or a future start date, counts as day 0. It never gives more than 3 days left and never a negative count.
4. `endsAt = calendar.date(byAdding: .day, value: 3, to: start)`: same wall-clock time 3 calendar days later. A 23 h or 25 h DST day is still one day.
5. `now >= endsAt` → `.expired`. Otherwise `.trial(daysLeft: 3 − whole calendar days elapsed, clamped to 1...3, endsAt)`.

`trialDays` defaults to `EntitlementState.defaultTrialDays = 3`; `Store.trialDays` reads the same constant.

Day-by-day for a trial started Tuesday 06:30 (ends Friday 06:30):

| Time | `daysLeft` | Label |
|---|---|---|
| Tue 06:30 (day 0) | 3 | Trial · 3 days left |
| Wed 06:30 (day 1) | 2 | Trial · 2 days left |
| Thu 06:30 (day 2) | 1 | Trial · 1 day left |
| Fri 00:00–06:29 | 1 | Trial · ends today |
| Fri 06:30 (day 3) | `.expired` | Home: "Trial ended · Unlock to keep arming new mornings" |

Refunds move `unlocked` back to `trial`/`expired`/`trialAvailable`, because a revoked transaction disappears from `currentEntitlements` [F] and `Store` also skips any `revocationDate != nil` [J, belt and braces].

`Store` adds two runtime rules on top:
- **Feature flag:** with `Store.isEnabled == false`, `state` is always `.unlocked`, `allowsArmingNewMornings` is always `true`, and no StoreKit API is called (`init`, `loadProducts`, `purchase`, `restore` and `refreshEntitlements` all return early).
- **Fail open:** `Store.allowsArmingNewMornings` returns `true` until this launch has a determination: a fresh verified read, or a cached snapshot from an earlier verified read. A slow or broken StoreKit never stops a paying customer's alarms.

**Offline cache.** The last verified facts (`lifetimeOwned`, `trialStart`) go to UserDefaults (`store.entitlementSnapshot.v1`). They're only used to show a sensible state at launch until `refreshEntitlements()` finishes. A fresh verified result **always replaces the cache**, in both directions: a refund removes a cached unlock. StoreKit itself keeps transactions on the device, so `currentEntitlements` normally works offline. The cache is a display hint, not proof of purchase.

---

## 3. Gating rules (safety)

An expired trial (or `.trialAvailable`, or a refund) must **never**:
- stop a morning that is ringing or running (`GatedAction.keepRunningMorning`)
- break a morning that is already armed (or about to ring) (`.keepArmedMorning`)
- block **I'M UP**
- block **Emergency disarm**
- block the **test alarm**
- block reading or editing **Settings**

The locked state only stops *arming new mornings*, meaning mornings with no alarms in AlarmKit yet. This is coded as `EntitlementGate.allows(_:in:)`: an exhaustive switch in which `.armNewMorning` is the only `GatedAction` that depends on the state, and `testOnlyArmingNewMorningsIsEverGated` asserts it for every state and every action. The engine snippet in §4 is how this reaches AlarmKit; it is **still not applied**.

**Unobtrusive trial indicator** (only when `Store.isEnabled`):
- Home (M4): a Footnote in tertiary text under the readiness pill: "Trial · 2 days left" / "Trial · ends today". Expired: "Trial ended · Unlock to keep arming new mornings", which opens the paywall. Before a trial is started (customer tapped "Not now"): "3 days free · Start your trial". It never covers or blocks Home, the slider or I'M UP.
- Settings (M5): group "WakeLock Lifetime" with a row showing "Trial · N days left ›" (amber on the last day: "Trial · ends today ›"), "Unlock ›" (ember) or "Unlocked ✓" (green), and a "Restore purchase" row.

**Honest copy when locked** (Home warning and paywall):
- Warning title: "New mornings need the unlock"
- Detail: "Your trial has ended. Mornings already set still ring, and I'M UP and Emergency disarm always work. Unlock WakeLock to arm new mornings."
- Paywall fine print: "3 days free, then a one-time purchase to keep arming new mornings. No subscription; nothing is charged automatically. Alarms already set, I'M UP and Emergency disarm always work."

---

## 4. Engine integration (NOT applied, diff-ready)

**Principle:** the engine stays StoreKit-free. It gets one Boolean input, `allowsArmingNewMornings`, and reconcile keeps only mornings that are already armed when it's false. `runQuickTest()`, `imUp()`, `emergencyDisarm()` and the settings setters are **not** touched.

Line numbers are for `design/signature` at f72dcc4.

```diff
--- a/WakeLock/AlarmEngine.swift
+++ b/WakeLock/AlarmEngine.swift
@@ (stored properties, near `paused`, ~line 54)
+    /// Set by the app from `Store.allowsArmingNewMornings`. When false, reconcile keeps mornings
+    /// that are already armed (and anything running) but arms no new ones. Nothing else is gated.
+    @Published var allowsArmingNewMornings = true {
+        didSet { if oldValue != allowsArmingNewMornings { Task { await reconcile(reason: "entitlement") } } }
+    }
@@ reconcileOnce(reason:) ~line 446
         guard let system = readSystem() else { return }
+        // Days already armed, captured BEFORE a pending re-arm clears future mornings, so a sound
+        // change while locked re-arms the same mornings instead of dropping them.
+        let armedDays = Set(ledger.occurrences.values.filter { !$0.isTest }.map { calendar.startOfDay(for: $0.start) })
         if pendingRearm {
@@ ~line 460
-        let desired = paused ? [] : planned
+        var desired = paused ? [] : planned
+        if !allowsArmingNewMornings {
+            // Locked: keep running/imminent mornings and days already armed (a settings edit re-arms
+            // the same day under its new key), arm nothing new.
+            let lead = now.addingTimeInterval(Reconciler.defaultLead)
+            desired = desired.filter { $0.start <= lead || armedDays.contains(calendar.startOfDay(for: $0.start)) }
+        }
         let budget = min(settings.horizonBudget, learnedCapacity ?? .max)
@@ warnings(now:) ~line 374 and ~line 394
-        if hasSchedules, !paused, authorization == .authorized, progress == nil, let next = nextOccurrence(now: now) {
+        if hasSchedules, !paused, allowsArmingNewMornings, authorization == .authorized, progress == nil,
+           let next = nextOccurrence(now: now) {
@@
+        if !allowsArmingNewMornings && hasSchedules && !paused {
+            w.append(.init(id: "locked", severity: .caution, title: "New mornings need the unlock",
+                           detail: "Your trial has ended. Mornings already set still ring, and I'M UP and Emergency disarm always work. Unlock WakeLock to arm new mornings."))
+        }
         if paused && hasSchedules {
```

App wiring (in `WakeLockApp.swift`, when activated). `@StateObject private var store = Store()`, `.environmentObject(store)` and the guarded `store.recompute()` on foreground are already there; the remaining line is:

```swift
.onReceive(store.$state) { _ in engine.allowsArmingNewMornings = store.allowsArmingNewMornings }
```

Notes on the snippet [J]:
- `Reconciler.plan` step 4 already cancels ledger mornings that aren't `chosen`, unless they're ringing or running. Filtering `desired` to armed days therefore keeps every armed morning, and `Reconciler.plan` is unchanged.
- Days are matched by calendar day, not occurrence key. Changing the interval, duration or time of an armed morning (allowed: settings are never gated) re-arms that same day under its new key instead of silently dropping it.
- Locked + I'M UP: I'M UP ends the morning as today. The next reconcile simply doesn't arm a new one.
- Add `ReconcilerTests`-style tests for the filter when it's applied (an armed day is kept, a new day isn't, a sound re-arm keeps the day).

---

## 5. Restoration

- **Restore purchase** is visible on the paywall (M1/M2), on the onboarding trial page (M3) and as a row in Settings (M5).
- `Store.restore()` calls `AppStore.sync()` only from a **Restore purchase** button, because Apple says it can prompt for sign-in [F]. Cancelling the sign-in is silent. Then `refreshEntitlements()` runs, and "No lifetime unlock found for this Apple Account." is shown if nothing is found.
- No restore is needed after reinstall or on a new device: StoreKit provides all transactions at first launch [F], and `Store.init` calls `refreshEntitlements()`.
- The trial transaction is restored too, so a reinstall can't restart the trial.

## 6. Family Sharing

**Recommendation: ON for the lifetime unlock, OFF for the trial.** [J]

- WakeLock is sold to couples ("Keep waking up. Not your partner."). When the partner gets a Watch they'll want it too, and one purchase covering the household is a selling point and goodwill. It suits a no-subscription, no-account product.
- The cost is some lost second purchases. At US$9.99 the goodwill and review upside is worth more [J].
- **Turning on Family Sharing can't be undone** for that product in App Store Connect (https://developer.apple.com/help/app-store-connect/configure-in-app-purchase-settings/turn-on-family-sharing-for-in-app-purchases). Decide before launch.
- Keep the **trial** product not shareable. Otherwise a family member's trial could start (or expire) on the organiser's date.
- Shared access arrives through `Transaction.updates` and `currentEntitlements` like a purchase. If the organiser stops sharing or leaves the family, the transaction is revoked (`revocationDate` set, `revocationType` = family revoked) and drops out. `Store` handles this the same as a refund.

## 7. Refunds and revocation

- A refunded lifetime unlock disappears from `currentEntitlements` [F]. `Transaction.updates` delivers the revoked transaction while the app runs, `Store.handle(update:)` finishes it and re-reads the entitlements, and the state drops to `trial`/`expired`.
- **Safety:** a revocation never cancels armed mornings (§3). Only new arming stops, with honest copy.
- No server, so no App Store Server Notifications and no consumption-info response. That's acceptable for a US$9.99 non-consumable [J].
- A revoked *trial* transaction (rare) would make the trial available again. That's accepted: it costs nothing.

## 8. App Store Connect setup

1. **Agreements, Tax, and Banking:** the Paid Apps agreement must be active, or the IAPs won't load.
2. **In-App Purchases → +, Non-Consumable:**

   | Field | Lifetime | Trial |
   |---|---|---|
   | Reference Name | Lifetime Unlock | 3-Day Trial |
   | Product ID | `com.wakelock.app74fca0.lifetime` | `com.wakelock.app74fca0.trial3d` |
   | Price | US$9.99 (A$14.99 per COMMERCIAL.md, check the auto-equalised prices) | **Free** (Price Tier 0) |
   | Display Name (en-US) | WakeLock Lifetime | **3-Day Trial** (guideline naming "XX-day Trial") |
   | Description | Unlock WakeLock for life. One payment, no subscription. | Try WakeLock free for 3 days. Nothing is charged automatically. |
   | Family Sharing | On (irreversible, see §6) | Off |
   | Review screenshot | Paywall with the price visible | Onboarding trial page (M3) with "Start 3-day free trial", the price and the terms visible |

   Product IDs can never be reused once created, even after deletion. Double-check them against `Store.Products` before saving.
3. Attach both IAPs to the app version in its **In-App Purchases and Subscriptions** section. The first IAPs must be submitted with a new app version.
4. Optional: promote the lifetime IAP on the product page (then handle `PurchaseIntent`; not implemented).
5. Update the product page description with the trial and price, and keep it accurate (3.1.1 / 2.3).

## 9. Privacy label impact

**Confirmed: no change. The label stays "Data Not Collected".** [F + J]

Apple's definition (https://developer.apple.com/app-store/app-privacy-details/):
> "'Collect' refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time."

> "Data that is processed only on device is not 'collected' and does not need to be disclosed in your answers."

WakeLock has no server. Transactions are handled by Apple's StoreKit and read on the device only. The developer never receives purchase history (Apple's sales reports are aggregate App Store Connect data, not app collection) [J]. The UserDefaults cache stays on the device. The privacy manifest (`PrivacyInfo.xcprivacy`) already declares UserDefaults access under its required-reason API. Check that the declared reason (CA92.1, app-only data) still covers the cache when activating.

Update the privacy policy page with one sentence: "Purchases are processed by Apple. WakeLock does not receive or store your payment details."

## 10. Review notes text

> WakeLock is free to download with a 3-day free trial, then a one-time US$9.99 lifetime unlock (non-consumable; no subscription). The trial is a free non-consumable IAP named "3-Day Trial" (Guideline 3.1.1). Its terms (3 days, that arming new mornings stops afterwards, the one-time price) are shown before the customer starts it. Nothing is ever charged automatically: both IAPs are non-consumables.
>
> When the trial ends without a purchase, only arming NEW mornings stops. Alarms already scheduled still ring, and I'M UP, Emergency disarm (Settings, hold 3 seconds), the test alarm and all settings keep working, so the app never leaves anyone unable to stop an alarm.
>
> To review: finish or skip onboarding; its last page offers "Start 3-day free trial" (sandbox, free), "Unlock for life" and "Restore purchase". Afterwards the same options are in Settings › WakeLock Lifetime. No account or login is needed.


## 11. Local testing with the `.storekit` file

`WakeLock/WakeLock.storekit` holds both non-consumables (lifetime 9.99 with Family Sharing, trial 0.00 without). It's in the project navigator, not in a target. To use it: **Product › Scheme › Edit Scheme… › Run › Options › StoreKit Configuration → WakeLock.storekit**. The shared scheme isn't changed in this branch. Then **Debug › StoreKit › Manage Transactions** lets you refund (revocation path), delete the trial (to start over), and turn on Ask to Buy (`.pending` path). Edit the file's settings to fail transactions or speed up time. Xcode may offer to upgrade the file's format version on first open; accept.

---

## 12. Activation checklist

1. Owner approves pricing, the 3-day trial and the Family Sharing choice (§6). (Paywall, onboarding page, Home and Settings designs are approved: Figma 08 · Monetisation M1–M5.)
2. Build on the Mac: fix any compile issues (see the "uncertain" list in the handover), then run `swift test` (EntitlementTests).
3. App Store Connect: §8 steps 1–3.
4. Apply the engine snippet in §4 and add its tests. `Store` is already an `@StateObject` in `WakeLockApp` and the paywall entry points (onboarding M3, Home footnote, Settings row) are wired; what remains is passing `store.allowsArmingNewMornings` to the engine (§4 "App wiring") and presenting the paywall from the engine's "locked" warning.
5. Set `Store.isEnabled = true`.
6. Test with the `.storekit` file (§11): buy, cancel, Ask to Buy pending then approve, restore, refund lifetime (state drops; armed mornings still ring), 3-day trial expiry and the Home/Settings labels on day 0/1/2/"ends today" (Debug › StoreKit time rate, or change the device date), offline launch (cached state, then fresh), clock set backwards.
7. On the device: confirm an armed morning rings after expiry, and that I'M UP, Emergency disarm, the test alarm and settings edits all work while locked.
8. Sandbox test on TestFlight with a sandbox Apple Account, including reinstall (trial not restarted) and a second device.
9. Update product page copy, privacy policy sentence (§9), review notes (§10) and the IAP review screenshots.
10. Submit the IAPs with the new app version.
