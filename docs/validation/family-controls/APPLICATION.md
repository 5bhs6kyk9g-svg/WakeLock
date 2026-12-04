# Family Controls (Distribution): application package

**Status:** revised 4 Dec 2026 on branch `validation/family-controls`. **Nothing has been submitted.** The owner submits, signed in as the team's **Account Holder**.

**Companion files**
- [BUNDLE_IDS.md](BUNDLE_IDS.md) and [DEVICE_TESTS.md](DEVICE_TESTS.md)
- the PoC in `poc/family-controls/`
- the privacy package in [`docs/privacy/`](../../privacy/): DATA_AUDIT, PRIVACY_POLICY, APP_STORE_PRIVACY, and the new `site/wakelock/privacy/index.html`

**Evidence tags:** **[DOC]** Apple documentation · **[DTS]** Apple engineer on the forums · **[REPORTED]** developer reports, not confirmed by Apple · **[UNVERIFIED]** we could not confirm it · **[REPO]** this repository.

**What changed in this revision**
1. The form text now separates **built** (v1.2, development entitlement) from **planned**. The earlier draft described Flexible/Committed/Locked In and shield buttons as if they existed.
2. The privacy policy is rewritten from a code audit (DATA_AUDIT D1–D15). The old §3 paste-in text is retired.
3. **`.activityreport` is not requested** (§2.4).
4. **The Creator Browser is not mentioned** (§2.2).
5. A 4.10 monetisation check was added (§2.3).
6. The checklist is now click-by-click per bundle ID (§5–§6), with a "form differs" playbook (§7).

---

## 0. What this is, in one paragraph
- **Why it's needed.** WakeLock v1.2 already contains Screen Time code: `WakeLock/Sleep/BlockingManager.swift`, the `WakeLockActivityMonitor` extension and `Shared/Blocking/BlockingShared.swift`. It signs only with **Family Controls (Development)**, which works on our own devices with no approval, and only in the capability build (`Config/Signing.xcconfig:16-17`) [DOC][REPO].
- **The blocker.** TestFlight, Ad Hoc and the App Store need **Family Controls (Distribution)**. Apple grants it on request, with no published timeline [DOC][REPORTED].
- **Timing.** Request it now, so the wait overlaps development (ROADMAP: "request it this week").

## 1. Facts that shape the submission (research, Dec 2026)

| Topic | Finding | Source |
|---|---|---|
| Who submits | "your Apple Developer **Account Holder** must request permission to use the entitlement" | [DOC] https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement (re-fetched 4 Dec 2026) |
| Where | "Request the Family Controls entitlement at" the form **https://developer.apple.com/contact/request/family-controls-distribution** (needs sign-in). "You can also use the **Capability Requests** tab in Certificates, Identifiers & Profiles" | [DOC] same page; https://developer.apple.com/help/account/capabilities/capability-requests/ |
| Extensions | "If your app includes a Screen Time API app extension such as Device Activity Monitor, Device Activity Report, Shield Action, or Shield Configuration, **submit the same request for the extension**." DTS: once for the app and again for each extension, **same App Apple ID, change only the Bundle ID** | [DOC] same page (re-fetched); [DTS] https://developer.apple.com/forums/thread/817620 |
| Team-scoped? | Some 2026 replies say approval is now team-scoped. Others report extensions left without the capability, or a single account-level form with no bundle-ID field. **Conflicting; plan per bundle ID** | [REPORTED/UNVERIFIED] forum 828085, 825453 (search extracts), 824845, 824192 |
| Form fields | Confirmed only: **App Apple ID** and **Bundle ID** (DTS). All other labels are unverified | [DTS] 817620 |
| App Store Connect record | Needed in practice: the App Apple ID comes from it | [DTS] 817620 |
| How approval shows | Certificates, Identifiers & Profiles shows **Assigned**; the (i) button's Provisioning Support must list the distribution methods you need. With automatic signing and the development capability on, "Xcode automatically updates your app to use this capability for distribution" | [DOC] requesting page (re-fetched) |
| Turnaround | No SLA. Reports range from under a week to more than 2 months; backlog acknowledged Apr–May 2026; extension requests often slower; confirmation e-mails often absent | [REPORTED] forum 809190, 812332, 826340, 826427, 826592, 838802 |
| Review risk after approval | Jul–Nov 2026: teams with every ID "Assigned" still got an automated **2.5.1** pre-review rejection ("not submitted with the Family Controls entitlement"). No confirmed fix | [REPORTED] forum 838802 |
| DeviceActivityReport sandbox | "your extension runs in a sandbox. This sandbox prevents your extension from making network requests or moving sensitive content outside the extension's address space." Extension point `com.apple.deviceactivityui.report-extension` | [DOC] https://developer.apple.com/documentation/deviceactivity/deviceactivityreport (fetched 4 Dec 2026) |

### App Review guidelines that apply (https://developer.apple.com/app-store/review/guidelines/, fetched 4 Dec 2026) [DOC]
- **5.1.1(i):** a privacy-policy link is required in App Store Connect and in the app. It must say what data is collected and how consent is revoked. The **old policy fails this for v1.2** (DATA_AUDIT D1); the new one is on this branch.
- **5.1.2(i):** apps "may not require users to enable system functionalities … in order to access functionality". Blocking and Health are optional; alarms work without them [REPO].
- **5.1.2(vi):** HealthKit data may not be used for marketing or data mining. WakeLock only reads sleep periods on device (DATA_AUDIT §1.2).
- **4.10:** "You may not monetize built-in capabilities provided by … Apple services and technologies, such as … **Screen Time APIs**." See §2.3.
- **Kids:** not in the Kids category; no `.child` authorization.

### Privacy properties we can truthfully state [DOC unless noted]
- Selections are **opaque tokens**. Under `.individual` authorization the app can't read names or bundle IDs. Only Apple's `Label(token)` and the sandboxed shield extensions see display names.
- Tokens stay on the device (App Group `UserDefaults`, `BlockingShared.swift:44-51`) [REPO]. They are never synced or sent.
- WakeLock requests no Screen Time usage data and does **not** use the `family-controls.app-and-website-usage` entitlement or `.approvedWithDataAccess` [REPO; FEASIBILITY §2.1].
- No server, account, analytics, ads or third-party SDKs [REPO; DATA_AUDIT §1.4].

---

## 2. What to claim: built vs planned (owner decisions applied)

### 2.1 Feature truth table

| Feature (name used in the request) | Uses Screen Time? | Status today | Evidence |
|---|---|---|---|
| **Sleep Lock**: the user's chosen apps, app categories and websites are shielded from their bedtime until their wake-up alarm | Yes: FamilyControls `.individual`, ManagedSettings store `wakelock.bedtime`, DeviceActivity weekly schedules, DeviceActivityMonitor extension | **Built in v1.2** (development entitlement; never compiled; capability build only). Emergency unlock: hold 3 s in the app, lifts the shield until wake and records an override | `BlockingManager.swift:39-130`; `ActivityMonitor.swift:8-22`; `SleepSettingsViews.swift:57,77` |
| **Focus Lock**: scheduled focus commitments (e.g. a 9–11 am work block) shield the apps the user picked. Strictness the user chooses in advance: **Flexible** (end with a tap and a confirmation), **Committed** (a reason and a 3-second hold), **Locked In** (only Emergency during the window). An emergency exit is always available | Yes: one named ManagedSettings store per commitment, DeviceActivity, monitor + shield extensions | **Planned** (ROADMAP phase 2b; strictness in DECISIONS #1; emergency rule in DECISIONS #11) | `strategy/lock-in:docs/lock-in/DECISIONS.md` #1, #11; ARCHITECTURE §4.1 |
| **Branded shield + Emergency button** | Yes: ShieldConfiguration and ShieldAction extensions | **PoC only** (`poc/family-controls/ShieldConfig`, `/ShieldAction`, title "You chose something more important.", secondary button "Emergency access") | `poc/family-controls/ShieldConfig/PoCShieldConfiguration.swift:9,43-47` |
| **Desk Lock**: at a work start time an alarm repeats until the user checks in at their own paired Mac (scan a rotating code, or the Mac confirms over the local network) | **No** (today) | **Built in v1.2**. Planned: check-in also **starts the user's Focus Lock** | `DESK_LOCK.md`; ROADMAP §1.4 "chain arrived → Deep Work starts" |
| **Creator Windows**: inside a longer Focus Lock, short time-boxed windows (e.g. 15 min) unshield only the social apps the user chose for posting; the shield returns when the window ends | Yes: same APIs; a child store is cleared for the window | **Planned** (ROADMAP §1.6, phase 2b; DECISIONS #7 makes it the fallback to the browser) | ROADMAP §1.6 |
| **Creator Browser**: instagram.com / tiktok.com publishing pages in a `WKWebView`, feeds hidden | **No**: plain WebKit. Its only Screen Time interaction is an open question: whether our own web-domain shield also blocks our own web view (PoC test S-1/S-2) | **Unapproved PoC**; legal review pending; "High, uninsurable" risk in ROADMAP | `poc/creator-browser` README, LEGAL_RISK |
| On-device usage summaries (DeviceActivityReport) | Would be | **Not planned.** ROADMAP: progress comes from WakeLock's own events; Screen Time usage figures in our metrics = "Never" | ROADMAP:130; FEASIBILITY:464-466 |

**Rule for the form:** describe the **intended use of the API** (Apple reviews intent), and label anything not built as "planned". Never claim the app is released, has users, is "unbreakable", prevents deletion, or can tell which apps were picked.

### 2.2 Creator Browser: leave it out of the request
- **Recommendation: don't mention it.**
- **Reasons:**
  - It doesn't use any Screen Time API to provide access, so it isn't part of what the entitlement covers.
  - It is an unapproved PoC that may never ship (legal review, ToS risk).
  - Naming Instagram/TikTok feed-stripping in an entitlement request invites questions under 5.2.2 that the entitlement reviewer doesn't need to decide.
- **Honesty is preserved.** The request already says the user can shield the websites they choose. If the browser ships, its Screen Time interaction is still "shield what the user picked".
- **Only if the form explicitly asks for all planned features or other access methods**, add this one sentence and nothing more:
  > "We are also evaluating an in-app web view for the user's own social accounts. It would use standard WebKit only, would not use the Screen Time APIs to grant access, and would not change how the user's shields work."

### 2.3 Guideline 4.10: subscription vs Screen Time
- **Code copy: clean.**
  - `feature/subscriptions:Shared/Core/Subscription.swift:317-362`: disclosure, CTA, trial reminder.
  - The cancelled `design/signature-store:WakeLock/Store/PaywallView.swift:64-76`: "Silent on your wrist", "Keeps going until you're up", "Unlock for life" (alarm only).
  - Neither mentions Screen Time or blocking.
- **Flag (design, not code).** In Figma onboarding paywalls PW-A (54:2958) and PW-B (54:4845), the paywall row reads **"Eliminate distractions · Social and video locked during Deep Work"**. Welcome (51:1227) says **"Locks remove distractions before they start"** (`strategy/lock-in:docs/lock-in/REVIEW.md:27,37`).
  - With DECISIONS #2 (no free tier, subscription required), a paywall that sells "apps locked" reads as charging for Screen Time blocking.
  - The 4.10 risk is real but **untested**: competitors such as Opal and SocialLite charge subscriptions with Screen Time blocking inside [REPORTED, COMPETITORS.md]. How strictly 4.10 is applied to self-control apps is **[UNVERIFIED]**.
- **Do:**
  - Sell WakeLock's own system: "Plan your nights and work blocks once. WakeLock holds you to them: alarms that don't stop until you're up, Desk Lock, strictness levels, and your record."
  - If blocking is listed, frame it as part of the commitment, e.g. "Commitments can include the apps you choose to pause (uses Apple's Screen Time)".
  - Show "when Apple approves" if not yet enabled (REVIEW #2).
- **Don't:**
  - "Unlock app blocking", "Premium blocking", "Block apps with Pro", "Pay to block", "Screen Time Pro".
  - Make any per-feature price for blocking.
- **In the request:** don't raise pricing unless asked. If asked, use the §4 "Business model" answer.

### 2.4 `.activityreport` (DECISIONS #13): **not requested now**
- **Decision rule (#13):** "Include `.activityreport` … if it supports planned functionality and suits the application."
- **Planned functionality:** none uses it.
  - The planned **Progress** screen (NAVIGATION C, ROADMAP 2a/3) is built from WakeLock's own records: kept, missed, overridden, desk attendance.
  - ROADMAP:130 lists "Screen Time usage figures inside our metrics" as **Never**.
  - FEASIBILITY:464-466: "Our metrics must come from **our own events** … Never from exported Screen Time usage."
- **Suitability:** requesting a usage-*reading* extension we haven't designed:
  - contradicts the "no usage data" statement in the same request;
  - adds an ID that reviewers may expect to see working;
  - is one more ID that can trip the reported 2.5.1 automation (838802), where one team suspected usage-related entitlements.
- **Cost of waiting:** a later extension request may be awkward if the form has become account-level (forum 824845) [REPORTED]. That is acceptable: if a sandboxed "During your commitments" usage card is ever approved for the roadmap, file a separate request then, using the same App Apple ID.
- **If the owner overrides this**, add `com.wakelock.app74fca0.activityreport` with this text:
  > "Planned: a DeviceActivityReport extension that shows the user, inside WakeLock's Progress screen, how much time they spent in the apps they chose to limit during their own commitments. Rendered on-device in Apple's sandbox; no data leaves the extension."

  Then add a roadmap item first, so the claim is true.

---

## 3. Privacy policy: replaces the old §3
- **The new policy is on this branch:**
  - `site/wakelock/privacy/index.html` (same HTML structure and style as before);
  - `docs/privacy/PRIVACY_POLICY.md` (Markdown copy, plus update instructions for Focus, Creator and the browser).
- **It covers:** Health (read-only sleep, 4-day window, derived bedtime record), Screen Time (opaque tokens, revocation), Desk Lock (camera QR, LAN; signed but not encrypted), Live Activities and notifications, diagnostics contents, Purchases (Apple handles payment), no selling or tracking, user controls, adults 17+, changes, and contact.
- **Placeholders to fill in before deploy:** `[support email]`, `[Effective date]`.
- **App Store privacy label:** stays **Data Not Collected** (`docs/privacy/APP_STORE_PRIVACY.md` §1).

---

## 4. Copy-paste answers

- **Field labels are unverified** apart from App Apple ID and Bundle ID. Paste each answer into the closest field.
- Character counts are given so you can use the **short** version if a field has a limit.
- Text is identical for every bundle ID **except** the "Extension role" sentence.
- No personal details appear anywhere; the form takes contact details from the signed-in account.

**Team:** IKARUS PTY LTD (Team ID `U3SZLD2NU2`). **App name:** WakeLock. **App Apple ID:** ‹number from P5›.

**Bundle IDs (one request each, in this order):**
1. `com.wakelock.app74fca0`
2. `com.wakelock.app74fca0.activitymonitor`
3. `com.wakelock.app74fca0.shieldconfig`
4. `com.wakelock.app74fca0.shieldaction`

**App Store URL:** Not yet released.  **Privacy policy URL:** https://ikarus.online/wakelock/privacy/ (deploy the new page first, P6).

**Parental-control app? / Authorization type**
> No. WakeLock uses individual authorization only (AuthorizationCenter.requestAuthorization(for: .individual)). The person using the iPhone restricts their own apps. There is no parent, child, guardian or organisation role.

**App description** (≈490 characters)
> WakeLock is a personal commitment app for adults. Users plan their nights and work blocks in advance and WakeLock holds them to it: wake-up alarms that keep going until they are up, a bedtime they choose, and work starts confirmed at their own Mac (Desk Lock). All data stays on the user's devices: there are no accounts, servers, analytics, advertising or tracking. The app is in development and not yet on the App Store; it may be renamed before launch, but its bundle IDs will not change.

**How will your app use the Family Controls / Screen Time APIs?**

*Long version* (≈1,500 characters)
> With the user's own Screen Time authorization (individual, not parental), WakeLock lets the user pause apps, app categories and websites that they pick with FamilyActivityPicker, only during time windows they schedule for themselves.
>
> Built (development entitlement): Sleep Lock. From the user's bedtime until their wake-up alarm, their chosen apps and sites are shielded. A DeviceActivityMonitor extension applies and removes the shield at each window boundary while the app isn't running. An emergency unlock in the app (hold 3 seconds) lifts it until morning.
>
> Planned:
> - Focus Lock. Scheduled focus commitments, such as a morning work block, shield the apps the user picked for that commitment. Before it starts, the user chooses how hard it is to end early: Flexible (tap and confirm), Committed (give a reason and hold 3 seconds) or Locked In (only the emergency exit). An emergency exit is always available.
> - Desk Lock check-in. Arriving at their own paired Mac can start the user's Focus Lock.
> - Creator Windows. Inside a longer Focus Lock, the user can schedule short windows (for example 15 minutes) during which only the social apps they chose for posting are unshielded. The shield returns when the window ends.
> - A ShieldConfiguration extension shows a calm shield naming the commitment and when it ends, and a ShieldAction extension provides its buttons: close, or emergency access.
>
> Each commitment uses its own named ManagedSettingsStore. WakeLock never shields Phone or emergency calls.

*Short version* (≈640 characters)
> Individual authorization only. The user picks apps, categories and websites with FamilyActivityPicker and WakeLock shields them only during windows the user schedules: bedtime until the wake-up alarm (built), and planned focus blocks with a strictness the user chooses in advance (Flexible, Committed, Locked In). Planned Creator Windows briefly unshield only the social apps the user chose for posting. DeviceActivityMonitor applies and removes shields on schedule; ShieldConfiguration and ShieldAction show the shield and its close and emergency buttons. An emergency exit is always available. Phone and emergency calls are never shielded.

**Why does your app need these APIs?** (≈400 characters)
> Users ask WakeLock to hold them to commitments made in advance, such as no social apps after bedtime or during a morning work block. A reminder can be ignored at the moment willpower is lowest. ManagedSettings and DeviceActivity are the only supported way on iOS for a person to restrict their own apps and websites on a schedule, with system privacy (opaque tokens) and system-level revocation.

**How does the user give consent?** (≈460 characters)
> Blocking is optional and off by default; alarms, sleep scheduling and Desk Lock work without it. When the user turns it on, WakeLock explains what will happen, then calls requestAuthorization(for: .individual). iOS shows its own consent sheet, confirmed with Face ID, Touch ID or the passcode. The user then picks what to shield in Apple's FamilyActivityPicker and sets the schedule. If they decline, nothing is shielded and the rest of the app works normally.

**How can the user stop or reverse blocking?** (≈540 characters)
> At any time the user can:
> (1) end the window in WakeLock, with the friction they chose in advance (Flexible, Committed or Locked In);
> (2) use the emergency exit, which is always available and lifts that commitment's shield;
> (3) turn blocking off in WakeLock outside a window;
> (4) withdraw Screen Time access in Settings › Screen Time › Apps With Screen Time Access, or Settings › Apps › WakeLock;
> (5) delete the app.
> Shields also end automatically when the scheduled window ends. WakeLock never tries to prevent app deletion or sign-out.

**Data handling** (≈490 characters)
> WakeLock does not collect any data; our App Store privacy label is Data Not Collected. App and website selections are opaque tokens stored only in the app's App Group container on the device. They are never transmitted, synced or shared. WakeLock does not request Screen Time usage data and does not use the app-and-website-usage entitlement or a DeviceActivityReport extension. There are no third-party SDKs, analytics, advertising or tracking. Sharing any Screen Time data with third parties: none.

**Target audience / age** (≈250 characters)
> Adults managing their own phone use (positioned 17+). Not directed at children and not in the Kids category. WakeLock does not use .child authorization. The App Store age rating will be whatever the age-rating questionnaire produces for its content.

**Business model** (paste only if asked) (≈320 characters)
> WakeLock will be sold as an auto-renewable subscription through the App Store. The subscription pays for WakeLock's own product: the alarm system, scheduling, Desk Lock and progress records. Screen Time blocking is not sold as a separate unlock, and nothing is charged for access to Apple's Screen Time functionality.

**Extension role** (one sentence, only in that extension's request)
- `.activitymonitor` (exists in v1.2):
  > "This DeviceActivityMonitor extension applies and removes the user's shields at the start and end of the windows they scheduled, while WakeLock isn't running."
- `.shieldconfig` (planned; proof of concept exists):
  > "This ShieldConfiguration extension draws WakeLock's shield (title, the commitment and its end time, and two buttons) for the apps and websites the user chose to shield."
- `.shieldaction` (planned; proof of concept exists):
  > "This ShieldAction extension handles the shield's buttons: close the app, or emergency access, which lifts WakeLock's shield for that commitment."
- App (`com.wakelock.app74fca0`): leave the extension field empty, or write "Main app: requests authorization, shows FamilyActivityPicker, schedules DeviceActivity and applies shields."

**Additional information** (≈250 characters)
> Sleep Lock and the DeviceActivityMonitor run today with Family Controls (Development); the shield extensions exist as a proof of concept. We are requesting distribution for the app and each extension that uses the capability, all under the same App Apple ID.

---

## 5. Pre-flight (owner, before submitting; nothing here costs money)

- [ ] **P1. Confirm the bundle-ID set:** 4 IDs. `.activityreport` excluded (§2.4). To override, add it in P4 and §6.
- [ ] **P2. Sign in as Account Holder** of team `U3SZLD2NU2` at https://developer.apple.com/account.
  - Check the role at Account → **Membership details**.
  - An Admin can register IDs; only the Account Holder can request.
- [ ] **P3. Register the App Group** if missing:
  1. Certificates, Identifiers & Profiles → **Identifiers** → **+** → **App Groups** → Continue.
  2. Description `WakeLock shared`; Identifier `group.com.wakelock.app74fca0` → Continue → **Register**.
- [ ] **P4. Register or verify each explicit App ID:**
  1. Identifiers → **+** → **App IDs** → Continue → type **App** → Continue.
  2. Description and **Explicit** Bundle ID, from the table below.
  3. Capabilities: tick the boxes listed in the table.
  4. Continue → **Register**.
  5. Then open the ID → **App Groups → Configure** → tick `group.com.wakelock.app74fca0` → Continue → **Save**.

  | Description | Bundle ID (explicit) | Capabilities to tick |
  |---|---|---|
  | WakeLock | `com.wakelock.app74fca0` | Family Controls, App Groups, HealthKit (In-App Purchase is on by default) |
  | WakeLock Activity Monitor | `com.wakelock.app74fca0.activitymonitor` | Family Controls, App Groups |
  | WakeLock Shield | `com.wakelock.app74fca0.shieldconfig` | Family Controls, App Groups |
  | WakeLock Shield Action | `com.wakelock.app74fca0.shieldaction` | Family Controls, App Groups |
  | *(no Family Controls)* WakeLock Widget | `com.wakelock.app74fca0.widget` | App Groups (optional today) |

  Before approval, "Family Controls" here means the development capability.
- [ ] **P5. Create the App Store Connect record** (to get the App Apple ID):
  1. https://appstoreconnect.apple.com → **Apps** → **+** → **New App**.
  2. Fill in:
     - Platform **iOS**
     - Name **WakeLock** (if taken, a variant; it can change later; BRAND_LAUNCH says "WakeLock" alone is likely taken)
     - Primary language English (Australia)
     - Bundle ID `com.wakelock.app74fca0`
     - SKU `wakelock-ios`
     - User Access **Full**
  3. **Create**.
  4. Then **App Information → General Information → Apple ID**: copy the number.
- [ ] **P6. Privacy policy:**
  1. Read `docs/privacy/PRIVACY_POLICY.md`.
  2. Fill in `[support email]` and `[Effective date]` in `site/wakelock/privacy/index.html`.
  3. Make sure that mailbox exists.
  4. Deploy **only** `wakelock/privacy/` per `site/README.md`.
  5. Open https://ikarus.online/wakelock/privacy/ and check that it shows the new text.
  - **Do this before P8:** the reviewer may open it.
- [ ] **P7. Read §4 once more.** Replace `‹number from P5›`. Make sure nothing claims more than §2.1 allows.

---

## 6. Submission: click by click

**Route A (preferred): Capability Requests tab**, one bundle ID at a time.

1. https://developer.apple.com/account → **Certificates, IDs & Profiles** → **Identifiers**.
2. Click **`com.wakelock.app74fca0`** (description "WakeLock").
3. Open the **Capability Requests** tab → find **Family Controls (Distribution)** → **Request**.
4. Fill in the form with §4:
   - App Apple ID (from P5)
   - Bundle ID `com.wakelock.app74fca0`
   - the description, use, why, consent, reversal, data handling and audience answers
   - extension role: main-app sentence
   - additional information
5. Submit. **Screenshot** the confirmation, and record the date and any request ID (forum examples look like `WA2MPH4572`).
6. Back to **Identifiers** → `com.wakelock.app74fca0.activitymonitor` → steps 3–5, using the **same App Apple ID** and the `.activitymonitor` extension sentence.
7. Repeat for `com.wakelock.app74fca0.shieldconfig`, then `com.wakelock.app74fca0.shieldaction`, on the same day.
8. Store the four screenshots and dates with the team's records (not in this public repo).

**Route B (if a Capability Requests tab or button is missing):** open https://developer.apple.com/contact/request/family-controls-distribution and submit once per bundle ID with the same answers.
- **Use one route per bundle ID, never both.** Whether duplicates slow review is [UNVERIFIED], but there's no reason to risk it.

**After submitting**
- **Weekly:** Identifiers → each ID → **Capability Requests** → Status. Approval shows **Assigned**.
- **No change at ~3 weeks:**
  - https://developer.apple.com/contact/ → Development and Technical → entitlements;
  - give the Team ID, the four bundle IDs and the submission dates;
  - at ~5 weeks, consider a code-level support request (check that it uses an included incident).
  - Never post team or personal details on the forums.
- **When Assigned** (per ID):
  1. (i) → Provisioning Support lists Development, Ad Hoc and App Store.
  2. In the repo, uncomment `WAKELOCK_APP_ENTITLEMENTS` and `WAKELOCK_MONITOR_ENTITLEMENTS` in `Config/Signing.xcconfig` (plus the shield targets once added).
  3. Archive.
  4. Run `codesign -d --entitlements - WakeLock.app` and the same for each `PlugIns/*.appex`. Each must show `com.apple.developer.family-controls = true`.
  5. Run `security cms -D -i embedded.mobileprovision` on each.
  6. Upload to TestFlight.
- **Automated 2.5.1 "not submitted with the Family Controls entitlement"** [REPORTED 838802]:
  - reply in App Store Connect with the four IDs, their "Assigned" status and the `codesign` output;
  - confirm that no target links DeviceActivityReport or asks for `app-and-website-usage`.

---

## 7. If the form differs from this plan

| What you see | Do this |
|---|---|
| **A single account-level form with no Bundle ID field** (forum 824845) | Submit once. Paste the four bundle IDs as a list into the description or "additional information" field, each with its extension-role sentence. After approval, check that every ID shows Assigned; if an extension doesn't, contact Developer Support (§6) |
| **Character limits** | Use the *short* version of "How will your app use…" (≈640). Cut the other answers at sentence boundaries; keep the consent and reversal answers whole |
| **A question about sharing Screen Time / usage data with third parties** (DPLA 3.3.3) | "No. WakeLock does not receive usage data and shares nothing." (ROADMAP: answer "no") |
| **"Is this a parental-control app?" / "Who is the user?"** | "No. Individual self-restriction by an adult on their own device." |
| **Asks for screenshots or a video** | Record the PoC or v1.2 capability build on your own iPhone: Screen Time consent sheet, picker, a shielded app at bedtime, the emergency unlock. Don't show personal notifications or contacts. If it isn't recorded yet, answer "Available on request; the app is in development" |
| **Asks for a TestFlight or App Store link** | "Not yet released; Family Controls (Distribution) is needed before TestFlight." |
| **Asks for the business model or pricing** | Use §4 "Business model" |
| **Asks whether the app is a VPN, MDM or content filter** | "No." (no Network Extension, no MDM) |
| **Asks to list all features or planned access methods** | Add the single Creator Browser sentence from §2.2; nothing more |
| **Only one request allowed per App ID, and extensions are not selectable** | Submit for the app ID and mention the three extension IDs in the text (as in row 1) |
| **Anything else unexpected** | Stop. Screenshot the form, don't guess at legal declarations, and ask for an updated answer before submitting |

---

## 8. Name change (LOCK IN or another name) and the entitlement
- The request and the assigned capability attach to the **team and App IDs**, not the marketing name [DOC: managed capabilities are approved "for your App ID or team"].
- **Keep the bundle IDs** (DECISIONS #10). The description already says the app may be renamed.
- A **new** bundle ID would need new App IDs and, unless team scoping is real, new requests and a new wait.

---

## 9. Sources
- Apple:
  - Requesting the Family Controls entitlement (re-fetched 4 Dec 2026): https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement
  - DeviceActivityReport (fetched 4 Dec 2026): https://developer.apple.com/documentation/deviceactivity/deviceactivityreport
  - Configuring Family Controls: https://developer.apple.com/documentation/xcode/configuring-family-controls
  - Capability requests: https://developer.apple.com/help/account/capabilities/capability-requests/
  - Provisioning with managed capabilities: https://developer.apple.com/help/account/reference/provisioning-with-managed-capabilities
  - App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
  - App privacy details: https://developer.apple.com/app-store/app-privacy-details/
- Forums:
  - 817620 (DTS: per-extension requests; App Apple ID + Bundle ID)
  - 824845 (account-level form)
  - 824192 (extensions not showing)
  - 826592 (no confirmation)
  - 838802 (automated 2.5.1 rejections)
  - 809190, 812332, 826340, 826427 (timelines)
  - 828085, 825453 (team-scoped claim; search extracts only)
- Repo:
  - `docs/privacy/DATA_AUDIT.md`
  - `strategy/lock-in:docs/lock-in/{DECISIONS,ROADMAP,FEASIBILITY,ARCHITECTURE,REVIEW}.md`
  - `BLOCKING.md`, `DESK_LOCK.md`
  - `poc/creator-browser/README.md`
