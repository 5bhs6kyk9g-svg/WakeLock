# WakeLock: Monetisation (prepared, OFF)

*Prepared 2 Dec 2026. Status: **code prepared, payments OFF** (`Store.isEnabled = false`). The owner has approved preparing this, not turning it on. Nothing in the app creates a `Store`, shows the paywall or gates the engine yet.*

**[F]** = sourced fact (quote + URL). **[J]** = our judgement.

| File | What it is |
|---|---|
| `Shared/Core/Entitlement.swift` | Pure rules: `EntitlementState.resolve(...)`, `allowsArmingNewMornings`, `EntitlementGate`. In the app target **and** the `WakeLockCore` SwiftPM target (Package.swift already compiles all of `Shared/Core`). |
| `Tests/WakeLockCoreTests/EntitlementTests.swift` | 11 tests (`swift test` on a Mac). |
| `WakeLock/Store/Store.swift` | StoreKit 2: products, purchase, restore, `Transaction.updates`, entitlement refresh, offline cache, feature flag. |
| `WakeLock/Store/PaywallView.swift` | Minimal paywall in the Signature design system. **Needs design approval.** Not wired into navigation. |
| `WakeLock/WakeLock.storekit` | Local StoreKit testing configuration. In the project navigator, not in any target. |

Business model (approved): free download, a **7-day free trial**, then a one-time **US$9.99 lifetime unlock** (non-consumable). No subscription, no backend, no accounts, no analytics.

---

## 1. Trial design: decision and research

### Recommendation: (a) a $0 non-consumable "7-Day Trial" IAP

1. Use a $0 non-consumable named **"7-Day Trial"**: the mechanism App Review 3.1.1 names for non-subscription apps.
2. Its verified `Transaction` date is the trial start. It survives deleting the app and follows the Apple Account to other devices, with no server.
3. Tell customers **"7 days free"**. Mornings can be shown as context ("you've woken with WakeLock 4 times"), never as the meter.
4. A strictly morning-counted trial would need state that only the device holds. Without a backend it can be reset, isn't shared across devices, and doesn't match the guideline's "time-based" wording.
5. When the trial ends, only **arming new mornings** stops. Mornings already armed, I'M UP, Emergency disarm, the test alarm and Settings keep working.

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

| | (a) $0 "7-Day Trial" IAP **(recommended)** | (b) Count mornings in Keychain | (c) `AppTransaction.originalPurchaseDate` + 7 days |
|---|---|---|---|
| Guideline fit | Exactly the sanctioned mechanism (3.1.1) | Not the named mechanism; a "morning" meter isn't "time-based" [J] | Not the named mechanism. An implicit trial with no explicit start, so it's hard to meet "Prior to the start of the trial, your app must clearly identify..." [J] |
| Survives deleting the app | Yes (App Store record) | Usually today (Keychain items have historically outlived deletion), but Apple doesn't promise this [J] | Yes |
| Other devices / new phone | Yes (same Apple Account) | No (Keychain sync needs iCloud Keychain and a synchronizable item, and is still device-local in practice) | Yes |
| Starts when | Customer taps "Start 7-day free trial" after reading the terms | First I'M UP | At **download**, even if the app sits unopened for weeks |
| Tamper resistance | Signed, verified by StoreKit | Can be reset by Keychain reset or device restore without backup | Signed |
| Extra work | One more IAP in App Store Connect; one tap for the customer | Custom storage, migration, edge cases (skipped mornings, Emergency disarm, test alarms) | None |
| Sandbox testing | Works with the `.storekit` file | Works | Always 2013-08-01 in sandbox, so hard to test [F] |

**Why not a strictly morning-based trial [J].** "Seven mornings" means seven real wake-ups, and only this iPhone knows when they happen. With no server, that count lives in on-device storage the customer controls: UserDefaults, which is wiped when the app is deleted, or Keychain, which isn't guaranteed to survive and isn't shared across devices. Apple's sanctioned trial is explicitly "time-based" and keyed to a $0 IAP. A morning meter would also reward *not* using the app ("save" trial mornings), and the line between a skipped morning, a test alarm and an Emergency-disarmed morning would be ours to argue with customers. Seven calendar days for an alarm used every morning gives about the same seven mornings, and it's honest and verifiable.

**Copy:** "7 days free". The paywall may also show "Day 3 of 7" or mornings woken as encouragement, never as the gate.

**First-launch flow [J].** `.trialAvailable` does **not** allow arming (`allowsArmingNewMornings == false`), because the guideline requires the trial to start explicitly after its terms are shown. When activated, onboarding's last page presents the paywall, with "Start 7-day free trial" as the main action for new customers. (If the owner prefers, swap the button order so the trial is primary in that context. The view currently keeps "Unlock for life" primary everywhere, pending design review.)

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
3. `start = min(trialStart, now)`: a clock set backwards, or a future start date, counts as day 0. It never gives more than 7 days left and never a negative count.
4. `endsAt = calendar.date(byAdding: .day, value: 7, to: start)`: same wall-clock time 7 calendar days later. A 23 h or 25 h DST day is still one day.
5. `now >= endsAt` → `.expired`. Otherwise `.trial(daysLeft: 7 − whole calendar days elapsed, clamped to 1...7, endsAt)`.

Refunds move `unlocked` back to `trial`/`expired`/`trialAvailable`, because a revoked transaction disappears from `currentEntitlements` [F] and `Store` also skips any `revocationDate != nil` [J, belt and braces].

`Store` adds two runtime rules on top:
- **Feature flag:** with `Store.isEnabled == false`, `state` is always `.unlocked`, `allowsArmingNewMornings` is always `true`, and no StoreKit API is called (`init`, `loadProducts`, `purchase`, `restore` and `refreshEntitlements` all return early).
- **Fail open:** `Store.allowsArmingNewMornings` returns `true` until this launch has a determination: a fresh verified read, or a cached snapshot from an earlier verified read. A slow or broken StoreKit never stops a paying customer's alarms.

**Offline cache.** The last verified facts (`lifetimeOwned`, `trialStart`) go to UserDefaults (`store.entitlementSnapshot.v1`). They're only used to show a sensible state at launch until `refreshEntitlements()` finishes. A fresh verified result **always replaces the cache**, in both directions: a refund removes a cached unlock. StoreKit itself keeps transactions on the device, so `currentEntitlements` normally works offline. The cache is a display hint, not proof of purchase.

---

## 3. Gating rules (safety)

An expired trial (or `.trialAvailable`) must **never**:
- break a morning that is already armed (or ringing, or about to ring)
- block **I'M UP**
- block **Emergency disarm**
- block the **test alarm**
- block reading or editing **Settings**

The locked state only stops *arming new mornings*, meaning mornings with no alarms in AlarmKit yet. This is coded as `EntitlementGate.allows(_:in:)`: `.armNewMorning` is the only `GatedAction` that depends on the state, and a test asserts this for every state.

**Honest copy when locked** (Home warning and paywall):
- Warning title: "New mornings need the unlock"
- Detail: "Your trial has ended. Mornings already set still ring, and I'M UP and Emergency disarm always work. Unlock WakeLock to arm new mornings."
- Paywall: "Alarms already set keep working. I'M UP and Emergency disarm always work."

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

App wiring (in `WakeLockApp.swift`, when activated):

```swift
@StateObject private var store = Store()
// ...
.onReceive(store.$state) { _ in engine.allowsArmingNewMornings = store.allowsArmingNewMornings }
.onChange(of: scenePhase) { _, phase in if phase == .active { store.recompute() } }
```

Notes on the snippet [J]:
- `Reconciler.plan` step 4 already cancels ledger mornings that aren't `chosen`, unless they're ringing or running. Filtering `desired` to armed days therefore keeps every armed morning, and `Reconciler.plan` is unchanged.
- Days are matched by calendar day, not occurrence key. Changing the interval, duration or time of an armed morning (allowed: settings are never gated) re-arms that same day under its new key instead of silently dropping it.
- Locked + I'M UP: I'M UP ends the morning as today. The next reconcile simply doesn't arm a new one.
- Add `ReconcilerTests`-style tests for the filter when it's applied (an armed day is kept, a new day isn't, a sound re-arm keeps the day).

---

## 5. Restoration

- `Store.restore()` calls `AppStore.sync()` only from the **Restore purchase** button, because Apple says it can prompt for sign-in [F]. Cancelling the sign-in is silent. Then `refreshEntitlements()` runs, and "No lifetime unlock found for this Apple Account." is shown if nothing is found.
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
   | Reference Name | Lifetime Unlock | 7-Day Trial |
   | Product ID | `com.wakelock.app74fca0.lifetime` | `com.wakelock.app74fca0.trial7d` |
   | Price | US$9.99 (A$14.99 per COMMERCIAL.md, check the auto-equalised prices) | **Free** (Price Tier 0) |
   | Display Name (en-US) | WakeLock Lifetime | **7-Day Trial** (guideline naming "XX-day Trial") |
   | Description | Unlock WakeLock for life. One payment, no subscription. | Try WakeLock free for 7 days. Nothing is charged. |
   | Family Sharing | On (irreversible, see §6) | Off |
   | Review screenshot | Paywall with the price visible | Paywall with "Start 7-day free trial" and the terms line visible |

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

> WakeLock is free to download with a 7-day free trial, then a one-time US$9.99 lifetime unlock (non-consumable; no subscription). The trial is a free non-consumable IAP named "7-Day Trial" (Guideline 3.1.1). Its terms (7 days, what stops afterwards, the one-time price) are shown on the paywall before the customer starts it.
>
> When the trial ends without a purchase, only arming NEW mornings stops. Alarms already scheduled still ring, and I'M UP, Emergency disarm (Settings, hold 3 seconds), the test alarm and all settings keep working, so the app never leaves anyone unable to stop an alarm.
>
> To review: open the paywall from onboarding's last page (or Settings › WakeLock Lifetime), tap "Start 7-day free trial" (sandbox, free) or "Unlock for life". "Restore purchase" is on the same screen. No account or login is needed.

(Adjust the paywall entry points to wherever design puts them.)

## 11. Local testing with the `.storekit` file

`WakeLock/WakeLock.storekit` holds both non-consumables (lifetime 9.99 with Family Sharing, trial 0.00 without). It's in the project navigator, not in a target. To use it: **Product › Scheme › Edit Scheme… › Run › Options › StoreKit Configuration → WakeLock.storekit**. The shared scheme isn't changed in this branch. Then **Debug › StoreKit › Manage Transactions** lets you refund (revocation path), delete the trial (to start over), and turn on Ask to Buy (`.pending` path). Edit the file's settings to fail transactions or speed up time. Xcode may offer to upgrade the file's format version on first open; accept.

---

## 12. Activation checklist

1. Owner approves pricing, trial and Family Sharing choice (§6), and the **paywall design** (PaywallView is a first pass, marked DESIGN APPROVAL NEEDED).
2. Build on the Mac: fix any compile issues (see the "uncertain" list in the handover), then run `swift test` (EntitlementTests).
3. App Store Connect: §8 steps 1–3.
4. Apply the engine snippet in §4 and add its tests. Wire `Store` into `WakeLockApp` as an `@StateObject`, pass `allowsArmingNewMornings` to the engine, and present `PaywallView` from onboarding's last page, from the "locked" warning and from Settings (add a "WakeLock Lifetime" row showing the state and "Restore purchase").
5. Set `Store.isEnabled = true`.
6. Test with the `.storekit` file (§11): buy, cancel, Ask to Buy pending then approve, restore, refund lifetime (state drops; armed mornings still ring), trial expiry (Debug › StoreKit time rate, or change the device date), offline launch (cached state, then fresh), clock set backwards.
7. On the device: confirm an armed morning rings after expiry, and that I'M UP, Emergency disarm, the test alarm and settings edits all work while locked.
8. Sandbox test on TestFlight with a sandbox Apple Account, including reinstall (trial not restarted) and a second device.
9. Update product page copy, privacy policy sentence (§9), review notes (§10) and the IAP review screenshots.
10. Submit the IAPs with the new app version.
