# Family Controls (Distribution): application package

Status: prepared 4 Dec 2026 on branch `validation/family-controls`. **Nothing has been submitted.** The owner submits, signed in as the team's **Account Holder**. Companion files: [BUNDLE_IDS.md](BUNDLE_IDS.md), [DEVICE_TESTS.md](DEVICE_TESTS.md), PoC in `poc/family-controls/`.

Evidence tags: **[DOC]** Apple documentation · **[DTS]** Apple engineer on the forums · **[REPORTED]** developer reports, not confirmed by Apple · **[UNVERIFIED]** we could not confirm it.

---

## 0. What this is, in one paragraph
- **Why it's needed.** WakeLock already contains Screen Time code: `BlockingManager`, the `WakeLockActivityMonitor` extension and `BlockingShared`. It signs only with **Family Controls (Development)**, which works on our own devices with no approval [DOC].
- **The blocker.** TestFlight, Ad Hoc and the App Store need **Family Controls (Distribution)**. Apple grants it on request, and there is no published timeline [DOC][REPORTED].
- **Timing.** Request it now, before the commitments/shields work is finished, so the wait overlaps development.

## 1. Facts that shape the submission (research, Dec 2026)

| Topic | Finding | Source |
|---|---|---|
| Who submits | "your Apple Developer **Account Holder** must request permission." The Capability Requests page says "Required role: Account Holder." For organisations, the Account Holder submits for the team | [DOC] https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement ; https://developer.apple.com/help/account/capabilities/capability-requests/ |
| Where | Form: **https://developer.apple.com/contact/request/family-controls-distribution** (needs sign-in; it redirected us to the Apple ID login, so we could not see its fields). **Or** Certificates, Identifiers & Profiles → Identifiers → *the App ID* → **Capability Requests** tab → Family Controls (Distribution) → **Request** | [DOC] same pages |
| Extensions | "If your app includes a Screen Time API app extension such as Device Activity Monitor, Device Activity Report, Shield Action, or Shield Configuration, **submit the same request for the extension**." DTS: "once for the app and again for all the app extensions that use the Family Controls capability"; use the **same App Apple ID** each time and change only the **Bundle ID** | [DOC] above; [DTS] https://developer.apple.com/forums/thread/817620 (Mar 2026) |
| Team-scoped? | Some 2026 replies say an approval is now "scoped to your team" and per-bundle requests are no longer needed. Other developers report extensions left without the capability, and one says the form became "a single account-level form" with no bundle-ID field. **Conflicting; plan per bundle ID** | [REPORTED/UNVERIFIED] search extracts of forum threads 828085, 825453 (HTTP 429 when fetched); https://developer.apple.com/forums/thread/824845 ; /824192 |
| Form fields | Confirmed only: **App Apple ID** and **Bundle ID** (DTS). Every other field label below is a best guess for a "describe your app and use" form. **[UNVERIFIED]** | [DTS] 817620 |
| Needs an App Store Connect record | Yes, in practice. The App Apple ID is the numeric ID App Store Connect assigns when you create the app record | [DTS] 817620 |
| Turnaround | **No SLA.** Reports run from under a week to more than 6 weeks, some over 2 months. Apr–May 2026: "there's currently a backlog", and a moderator said the team is "working on resolving the backlog". Extension requests are often slower than the app's. No confirmation e-mail is commonly reported. One team was "assigned … by email" | [REPORTED] https://developer.apple.com/forums/thread/809190 , /812332 , /826340 , /826427 , /826592 , /838802 |
| How approval shows | The Capability Requests tab shows **Assigned** for Family Controls (Distribution). The (i) button shows "Provisioning Support" (check that Development, Ad Hoc and App Store are listed). The capability is then enabled on the App ID, and new profiles include `com.apple.developer.family-controls`. With automatic signing and the development capability already on, "Xcode automatically updates your app to use this capability for distribution" | [DOC] requesting-the-family-controls-entitlement ; https://developer.apple.com/help/account/reference/provisioning-with-managed-capabilities |
| Development | Works now: automatic signing on a paid team enables Family Controls (Development) on the App ID. No approval. Free personal teams are refused | [DOC] https://developer.apple.com/documentation/xcode/configuring-family-controls ; [REPORTED] forum 852204 (BLOCKING.md) |
| Follow-up | If there's no response after weeks, forum moderators suggest a **code-level support request** with the Team ID and bundle IDs. Phone support says it can't attach entitlements | [REPORTED] 809190, 824845 |
| Review risk after approval | Jul–Nov 2026: several teams with Distribution "Assigned" on every App ID got an **automated pre-review rejection (2.5.1)**: "the app uses one or more Screen Time APIs but the app has not been submitted with the Family Controls entitlement." None reported a fix. One suspected the separate `app-and-website-usage` entitlement | [REPORTED] https://developer.apple.com/forums/thread/838802 |

### App Review guidelines that apply (quoted from https://developer.apple.com/app-store/review/guidelines/, fetched 4 Dec 2026) [DOC]
- **5.1.1(i):** a privacy-policy link is required in App Store Connect and in the app. It must say what data is collected and how consent is revoked. Our policy must mention Screen Time and Health; it currently doesn't (§3).
- **5.1.2(i):** don't "use, transmit, or share someone's personal data without first obtaining their permission"; the app "may not require users to enable system functionalities … in order to access functionality". Blocking is optional: alarms, sleep and Desk Lock work without Screen Time access.
- **5.1.2(vi):** HealthKit data may not be used for marketing or data mining. This is relevant because the same app reads sleep data.
- **4.10:** "You may not monetize built-in capabilities provided by … Apple services and technologies, such as … **Screen Time APIs**."
  - The planned subscription has to pay for WakeLock's own product (alarm chain, Desk Lock, commitments, adherence), not for "access to Screen Time blocking" as such.
  - How strictly reviewers apply this to self-control apps that charge a subscription is **[UNVERIFIED]**. Several such apps are on sale. Keep marketing and paywall copy away from "unlock app blocking".
- **2.5.x:** none of the visible 2.5.x text mentions Screen Time. The 2.5.1 ("only public APIs") number is what the automated "no Family Controls entitlement" message cites [REPORTED 838802].
- **5.4 / 5.5** (VPN, MDM) do not apply: we use neither.
- **Kids:** WakeLock is not in the Kids category and does not use `.child` authorization.

### Privacy properties of the Screen Time APIs (what we can truthfully say) [DOC unless noted]
- Selections are **opaque tokens**. Under `.individual` authorization the app cannot read the names or bundle IDs of the apps or sites the user picked. Our UI shows them only through the system's `Label(token)`.
- Shield extensions get display names to draw the shield, inside Apple's sandbox. The DeviceActivityReport extension (if ever built) can't send data out of the extension.
- Tokens are device-scoped and are voided when authorization is revoked. Tokens and Screen Time data must not be synced or sent off the device (FEASIBILITY §5; DPLA 3.3.3(P) per forum 857037/848997 [REPORTED]).
- WakeLock has **no server, no account, no analytics, no ads** (`site/wakelock/privacy/`). Selections live only in the App Group on the device.

---

## 2. Pre-flight checklist (owner, before the request)

Do these in order. Nothing here costs money.

- [ ] **P1. Decide the optional DeviceActivityReport ID** (BUNDLE_IDS.md #5). The recommendation is to include it, described honestly as "planned".
- [ ] **P2. Sign in as the Account Holder** of team `U3SZLD2NU2` (IKARUS PTY LTD) at https://developer.apple.com/account. If you're unsure who holds that role: Account → Membership details. An Admin can register IDs, but only the Account Holder can request.
- [ ] **P3. Register the App Group** if it doesn't exist: Certificates, Identifiers & Profiles → Identifiers → **+** → App Groups → Description "WakeLock shared", Identifier `group.com.wakelock.app74fca0` → Continue → Register.
- [ ] **P4. Register or verify the explicit App IDs.** For each: Identifiers → **+** → App IDs → App → Continue → Description, **Explicit** Bundle ID → in Capabilities tick **Family Controls** and **App Groups** (plus HealthKit for the app) → Continue → Register. Then open the ID → App Groups → Configure → tick `group.com.wakelock.app74fca0` → Save.

  | Description | Bundle ID (explicit) | Capabilities |
  |---|---|---|
  | WakeLock | `com.wakelock.app74fca0` | Family Controls, App Groups, HealthKit (+ In-App Purchase is on by default) |
  | WakeLock Activity Monitor | `com.wakelock.app74fca0.activitymonitor` | Family Controls, App Groups |
  | WakeLock Shield | `com.wakelock.app74fca0.shieldconfig` | Family Controls, App Groups |
  | WakeLock Shield Action | `com.wakelock.app74fca0.shieldaction` | Family Controls, App Groups |
  | WakeLock Activity Report *(if P1 = yes)* | `com.wakelock.app74fca0.activityreport` | Family Controls, App Groups |
  | *(no Family Controls)* WakeLock Widget | `com.wakelock.app74fca0.widget` | App Groups |

  The first two may already exist if BLOCKING.md's "Turning it on" was done; just verify them. Before approval, "Family Controls" here is the development capability.
- [ ] **P5. Create the App Store Connect record** to get the **App Apple ID**: https://appstoreconnect.apple.com → Apps → **+** → New App.
  - Fill in: Platform iOS · Name "WakeLock" (if taken, use a variant such as "WakeLock Alarm"; the name can be changed later) · Primary language English (Australia or U.S.) · Bundle ID `com.wakelock.app74fca0` · SKU `wakelock-ios` · User access Full.
  - Then App Information → General Information → **Apple ID** (a number such as 6740000000). Copy it.
  - This creates no listing and costs nothing (APP_REVIEW_SUBMISSION.md already lists it as a pre-release step).
- [ ] **P6. Privacy policy.** Update `site/wakelock/privacy/index.html` with §3 and deploy it to https://ikarus.online/wakelock/privacy/ (owner approval needed to deploy, per `site/README.md`). The current text says WakeLock "does not access … health data" and doesn't mention Screen Time. That is wrong for the build being described, so fix it before a reviewer reads it.
- [ ] **P7. Re-read §4 answers** and replace every `‹…›` placeholder.

---

## 3. Privacy policy additions (paste into the policy before P6)

> **Screen Time (optional).** If you turn on distraction blocking, WakeLock asks for Screen Time access for your own device (Apple's "individual" authorization). You choose which apps, categories and websites to block, and when. Apple gives WakeLock only anonymous tokens for your choices: WakeLock cannot see the names of the apps or websites you picked, and it does not receive your Screen Time usage. Your choices are stored only on your iPhone and are never sent to us or anyone else. You can turn blocking off in WakeLock at any time, and you can withdraw Screen Time access in Settings › Screen Time or Settings › Apps › WakeLock.
>
> **Apple Health (optional).** If you allow it, WakeLock reads your sleep data on your iPhone to check whether you went to bed on time. It does not write to Health, and the data never leaves your device or is used for advertising.

---

## 4. Copy-paste answers for the form

**Field labels are not verified** (the form is behind sign-in), apart from App Apple ID and Bundle ID. Map each answer to the closest field. Submit one request per bundle ID, starting with the app; the text can be identical apart from the Bundle ID and the "Extension role" sentence.

**Developer / Team:** IKARUS PTY LTD (Team ID U3SZLD2NU2)

**App name:** WakeLock

**App Apple ID:** ‹number from P5›

**Bundle ID:** one per request:
1. `com.wakelock.app74fca0`
2. `com.wakelock.app74fca0.activitymonitor`
3. `com.wakelock.app74fca0.shieldconfig`
4. `com.wakelock.app74fca0.shieldaction`
5. *(optional)* `com.wakelock.app74fca0.activityreport`

**App Store URL:** Not yet released.

**Privacy policy URL:** https://ikarus.online/wakelock/privacy/

**Is this a parental-control app?** No. WakeLock uses individual authorization only (`AuthorizationCenter.requestAuthorization(for: .individual)`). The person using the iPhone restricts their own apps. There is no child, parent, guardian or organisation role.

**Description of the app** (≈600 characters):
> WakeLock is a personal commitment app for adults. It wakes the user with alarms they set and helps them keep the time blocks they choose for themselves: sleep, waking up, getting to their desk, focused work, and short "creator" windows for posting content. All data stays on the iPhone. There are no accounts, no servers, no analytics and no advertising. The app may be renamed before launch; its bundle IDs will not change.

**How will your app use the Family Controls / Screen Time API?** (≈1,200 characters):
> With the user's own Screen Time authorization (individual, not parental), WakeLock lets the user shield apps, app categories and websites that they pick with FamilyActivityPicker, only during time windows that they schedule themselves. Examples: from bedtime until their wake-up alarm, or during a work block they set. A short window inside a work block (for example 15 minutes) can unshield only the apps the user chose for it, while the rest stay shielded.
>
> We use ManagedSettings to apply the shields (one named store per commitment) and DeviceActivity to start and end them on schedule when the app is not running. A ShieldConfiguration extension shows a calm, branded shield explaining the commitment and when it ends. A ShieldAction extension handles the shield's buttons: close the app, or an emergency option that lifts the shields.
>
> WakeLock does not block Phone or emergency calls, never uses .child authorization, and does not read, store or transmit Screen Time usage data.

**Why does your app need the Screen Time API?** (≈500 characters):
> Users ask WakeLock to hold them to commitments they set in advance, such as no social apps after bedtime or during a morning work block. Without the Screen Time API, the only way to do this is a reminder the user can ignore. ManagedSettings and DeviceActivity are the only supported way on iOS for a user to restrict their own apps and websites on a schedule, with system-provided privacy (opaque tokens) and system-level revocation.

**How does the user give consent?**
> Blocking is optional and off by default; alarms and sleep features work without it. When the user turns it on, WakeLock explains what will happen, then calls AuthorizationCenter.requestAuthorization(for: .individual), and iOS shows its own consent sheet confirmed with Face ID, Touch ID or the passcode. The user then picks what to shield with Apple's FamilyActivityPicker and sets the schedule. If they decline, nothing is shielded and the rest of the app works normally.

**How can the user stop or reverse blocking?**
> At any time, the user can:
> (1) end or edit a commitment in WakeLock (depending on the strictness they chose: Flexible is one tap with a confirmation; Committed asks for a reason and a 3-second hold; Locked In offers only the Emergency option during the window);
> (2) use Emergency, which is always available in the app, and, from iOS 26.4 or later, from the shield, which immediately lifts all WakeLock shields;
> (3) withdraw Screen Time access in Settings › Screen Time › Apps With Screen Time Access or Settings › Apps › WakeLock;
> (4) delete the app.
> Shields end automatically when the scheduled window ends. WakeLock never prevents app deletion or account sign-out for individual authorization.

**Data handling** (≈500 characters):
> WakeLock collects no data. App and website selections are opaque tokens that are stored only in the app's App Group container on the device and are never transmitted, synced or shared. The app does not request Screen Time usage data and does not use the app-and-website-usage entitlement. There are no third-party SDKs, analytics, advertising or tracking. Our App Store privacy label is "Data Not Collected".

**Target audience / age:**
> Adults and older teenagers managing their own phone use (intended for 17+; not directed at children, not in the Kids category). The App Store age rating will be whatever the age-rating questionnaire produces for its content.

The questionnaire likely produces a low rating, because the app has no objectionable content. "Intended for adults" is our positioning, not an Apple rating. Apple also changed its rating tiers in 2025 (13+/16+/18+). **[UNVERIFIED]** for how that interacts with this field.

**Extension role** (one sentence; only in that extension's request):
- `.activitymonitor`: "This DeviceActivityMonitor extension applies and removes the user's shields at the start and end of the windows they scheduled, while WakeLock isn't running."
- `.shieldconfig`: "This ShieldConfiguration extension draws WakeLock's shield (title, subtitle, two buttons) for the apps and websites the user chose to shield."
- `.shieldaction`: "This ShieldAction extension handles the shield's buttons: close the app, or an emergency option that removes WakeLock's shields."
- `.activityreport`: "Planned, not yet built: a DeviceActivityReport extension to show the user, on-device only, how much time their shielded apps were blocked. No data leaves the extension."

**Additional information:**
> WakeLock's Screen Time features run with the Family Controls (Development) capability today. We are asking for distribution for the app and each extension that uses the capability. Contact: the Account Holder's developer account e-mail.

The form presumably pre-fills the contact from the signed-in account, so don't paste personal details into free text.

**Things not to claim.** None of these are true today, so leave them out:
- That WakeLock is shipped or has users.
- That it is "unbreakable" or prevents deletion.
- That it can tell which apps were picked.
- Any partnership with Instagram or TikTok.
- The Creator Browser (an unapproved PoC with ToS risk; FEASIBILITY §3).

---

## 5. Submission steps (exact order)

1. **Pre-flight P1–P7** (above).
2. Signed in as Account Holder, go to Certificates, Identifiers & Profiles → **Identifiers** → `com.wakelock.app74fca0` → **Capability Requests** tab → find **Family Controls (Distribution)** → **Request**.
   - Fill in §4 and submit.
   - Alternatively open https://developer.apple.com/contact/request/family-controls-distribution and enter App Apple ID + Bundle ID.
   - **Use one route per bundle ID, not both.** Whether duplicates slow review is **[UNVERIFIED]**, but there's no reason to risk it.
3. Repeat step 2 for `.activitymonitor`, `.shieldconfig`, `.shieldaction` (and `.activityreport` if P1 = yes), on the same day, with the same App Apple ID.
4. **Record** for each request: date, screenshot of the confirmation, and any request ID shown (forum posts show IDs like `WA2MPH4572`). Store them where the team can find them. Many developers report no confirmation e-mail [REPORTED].
5. **Check status** weekly: Identifiers → the ID → Capability Requests → **Status**. Approval shows **Assigned**.
6. **No change after ~3 weeks:**
   - Open Contact Developer Support (https://developer.apple.com/contact/), choose *Development and Technical* → entitlement/capability, and give the Team ID, bundle IDs and submission dates.
   - If it is still stuck at ~5 weeks, file a code-level support request; check that it uses an included request and doesn't charge.
   - **Don't** post the team's personal details on the forums.
7. **When Assigned** (per ID):
   - (a) Click (i) and check that Provisioning Support lists Development, Ad Hoc and App Store.
   - (b) Identifiers → the ID → Capabilities should show Family Controls (Distribution) enabled.
   - (c) In the repo, uncomment `WAKELOCK_APP_ENTITLEMENTS` and `WAKELOCK_MONITOR_ENTITLEMENTS` in `Config/Signing.xcconfig`, plus the new shield targets once they exist.
   - (d) Xcode → Product → Archive.
   - (e) Check each signed binary in the archive: `codesign -d --entitlements - WakeLock.app` and the same for each `PlugIns/*.appex`. Each must show `com.apple.developer.family-controls = true`.
   - (f) Check `security cms -D -i <embedded.mobileprovision>` for each.
   - (g) Upload to TestFlight.
8. **If App Review sends the automated 2.5.1 "not submitted with the Family Controls entitlement" message** [REPORTED 838802]:
   - reply in App Store Connect with the list of bundle IDs and their "Assigned" status, and the `codesign` output from 7e;
   - make sure no target links `DeviceActivityReport` APIs or asks for the `app-and-website-usage` entitlement unless it really uses them.
   - No forum poster has reported a reliable fix yet.

---

## 6. Name change (LOCK IN) and the entitlement
- The request and the assigned capability attach to the **team and App IDs (bundle IDs)**, not to the marketing name [DOC: capability requests are made per App ID; managed capabilities are assigned "for your App ID or team"].
- Renaming the App Store listing or `CFBundleDisplayName` from WakeLock to LOCK IN does **not** affect the entitlement. **Keep the bundle IDs** (DECISIONS #10: "do not rename or change bundle IDs").
- A **new** bundle ID, e.g. `com.lockin.app`, would need new App IDs and, unless team scoping is real, new requests and a new wait.
- If the rename is decided before Apple replies, nothing needs resubmitting. The description already says "The app may be renamed before launch; its bundle IDs will not change." If App Review later sees "LOCK IN" while the request said "WakeLock", the bundle IDs and App Apple ID still match.
- Changing the App Store Connect record name later is a normal metadata edit.

---

## 7. Sources
- Apple, Requesting the Family Controls entitlement: https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement
- Apple, Configuring Family Controls: https://developer.apple.com/documentation/xcode/configuring-family-controls
- Apple, Capability requests: https://developer.apple.com/help/account/capabilities/capability-requests/
- Apple, Provisioning with managed capabilities: https://developer.apple.com/help/account/reference/provisioning-with-managed-capabilities
- Apple, App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- Apple, `WKWebView.isBlockedByScreenTime` (iOS 26.0+): https://developer.apple.com/documentation/webkit/wkwebview/isblockedbyscreentime
- Forums:
  - per-extension requests, App Apple ID + Bundle ID fields (DTS, Mar 2026): https://developer.apple.com/forums/thread/817620
  - account-level form, adding a later extension (Apr 2026): https://developer.apple.com/forums/thread/824845
  - approved extensions not showing (Apr 2026): https://developer.apple.com/forums/thread/824192
  - no confirmation, pending 10 days (May 2026): https://developer.apple.com/forums/thread/826592
  - automated 2.5.1 rejections despite Assigned (Jul–Nov 2026): https://developer.apple.com/forums/thread/838802
  - timelines: https://developer.apple.com/forums/thread/809190 , /812332 , /826340 , /826427
  - team-scoped claim (search extract only, 429 on fetch): https://developer.apple.com/forums/thread/828085 , /825453
- Earlier repo research: `BLOCKING.md` (F1–F6) and `docs/lock-in/FEASIBILITY.md` §2 on `origin/strategy/lock-in`.
