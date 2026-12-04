# LOCK IN: technical feasibility (deliverable 9)

*Research date: 4 Dec 2026. Research only: no code or Figma changes. The repo was read from `origin/feature/v1.2-on-rc` (BLOCKING.md, DESK_LOCK.md, docs/FEATURE_AUDIT.md, docs/V1_2_INTEGRATION.md, docs/HOME_V12.md) and `origin/feature/subscriptions` (docs/SUBSCRIPTIONS.md).*

**Evidence labels**
- **[DOC]**: Apple or platform primary documentation, fetched 4 Dec 2026.
- **[DTS]**: an Apple engineer's reply on the Developer Forums.
- **[REPORTED]**: a developer forum report or credible third-party report.
- **[REPO]**: from WakeLock's own docs.
- **[UNVERIFIED]**: reasoned or remembered but not confirmed by a source fetched today.

**Access gaps in this session.** The network blocked `developers.facebook.com`, `developers.tiktok.com`, `apps.apple.com` and some third-party review sites. Meta and TikTok facts below come from **search-engine extracts of their official pages**, not full-page reads. Re-check them against the live pages before any build decision; they are marked [DOC*].

---

## 0. Executive summary

1. **The core product can ship now without Creator Mode.** That means alarms, sleep, Desk Lock and Live Activities, plus scheduled blocking once Apple grants the Family Controls *distribution* entitlement. Blocking is **implemented but never device-tested** [REPO]. The entitlement must be requested now: there is no published timeline, and reports range from a few days to more than a month [REPORTED].
2. **Strictness has a hard ceiling.** With individual (self) authorization, the user can always:
   - revoke Screen Time access in Settings, using Face ID or the device passcode, and Screen Time-passcode gating is inconsistent across iOS 26.x [REPORTED]
   - delete the app, because Apple documents that individual authorization removes the anti-deletion restriction [DOC].

   "Locked In" can mean **friction plus accountability**, never "impossible". Revocation can only be detected the next time our code runs.
3. **Shields got better in iOS 26.4–26.5** [DOC]:
   - a secondary-button submenu with up to 3 custom choices (iOS 26.4)
   - a new `ShieldActionResponse.openParentalControlsApp` (iOS 26.5), the first documented way for a shield to open the owning app.

   Whether that response works under *individual* authorization is untested, so it **needs a proof of concept**.
4. **Creator Mode through WKWebView is technically plausible but carries real platform risk.** SocialLite shows the pattern (an in-app web view of the platform site with the feed removed) and is on the App Store [REPORTED]. The risks:
   - **(a) ToS:** Instagram's Terms bar modifying or creating derivative works of its products. TikTok bars unauthorised automated access. Apple 5.2.2 requires that we be "specifically permitted" under the third party's terms.
   - **(b) Brittleness:** feeds are hidden with CSS/JS against obfuscated single-page apps.
   - **(c) Login:** SSO through Google or Facebook fails in embedded web views [DOC], and passkeys are unreliable there.
   - **(d) The key unknown:** blocking instagram.com in Safari through Screen Time may also block our own WKWebView. iOS 26 added `WKWebView.isBlockedByScreenTime`, which shows that Screen Time website limits reach third-party web views [DOC][DTS].
5. **Official APIs cannot deliver Creator Mode as the brief describes it.**
   - **Instagram:** publishing covers professional accounts only, needs Meta App Review and Business Verification for other people's accounts, and requires images at a **public URL**, so we would need a server [DOC*]. DMs through the API are a business messaging product with a 24-hour reply window, not a personal inbox [DOC*].
   - **TikTok:** Content Posting needs an audit. Unaudited clients post **private-only** for up to 5 users a day [DOC*]. Token exchange needs `client_secret`, which also means a server [DOC*].

   Both contradict WakeLock's no-server, no-account principle.
6. **Recommendation.** Ship **Creator Windows** first: scheduled, time-boxed un-shielding of the *native* Instagram and TikTok apps, with intent prompts. This is high-confidence, needs no ToS exposure and uses only Apple APIs. In parallel, run a **Creator Browser proof of concept** (instagram.com and tiktok.com in WKWebView with a route allowlist, no credential access) behind a beta flag. Consider official APIs only after demand is proven and the owner accepts running a backend. See §7.

---

## 1. Classification table

**Classification key:** IMPL·T = implemented and device-tested · IMPL·U = implemented, untested · PARTIAL · HIGH-CONF = high-confidence implementation · POC = requires technical proof of concept · APPROVAL = requires external entitlement or platform approval · NOT FEASIBLE · FUTURE.

### Alarms and Apple Watch

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| Silent wrist alarms (AlarmKit, `silence.caf`, 5 s pulses) | **IMPL·T** | FEATURE_AUDIT #1 (v1.0 T1/T4b/T9b) [REPO] | Real AlarmKit pending maximum unknown (720 cap is conservative) | Device test L1 |
| Watch mirroring of alarms | **IMPL·T (partial)** | FEATURE_AUDIT #2, T2 partial [REPO] | Mirroring at large counts unknown (L2); no Watch-native third-party alarm API | L2 test |
| Watch "Stop" ends one pulse only | **IMPL·T** | #3 [REPO] | User confusion; the copy must explain it | — |
| iPhone backup chains, arm-ahead budget, overlap merge, DST | **IMPL·U** (logic unit-tested) | V1_2 §4, Planner tests [REPO] | DTS called sibling-alarm preregistration "probably not the intended use" (2.5.4 scrutiny) | App Review |
| Audible escalation | **IMPL·U** | #14, C2/C5 [REPO] | Ring/silent switch behaviour unverified | C2 |
| Hold-to-end 5 s, emergency disarm | **IMPL·U** | #4/#5, HomeV12Tests [REPO] | — | Device run |

### Desk Lock

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| Rotating code / QR (TOTP-SHA256) | **IMPL·U** (unit-tested, RFC vectors) | DESK_LOCK [REPO] | Proves only that someone saw the Mac screen at that moment | Mac app installed |
| Wi-Fi presence (Bonjour, HMAC) | **IMPL·U** | DESK_LOCK, TN3179 [REPO][DOC] | Local Network prompt; Bonjour rename; screen sharing or synthetic input can fake it | Both permissions |

### Sleep

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| Sleep schedule, recommended bedtime, wind-down reminders | **IMPL·U** (logic); dial UI pending | FEATURE_AUDIT #17–20 [REPO] | `SleepWheel` is dead code on v1.2 | Figma |
| Health bedtime verification (read-only) | **IMPL·U** | BLOCKING.md, #25 [REPO] | HealthKit read status hidden by design | HealthKit capability |

### Screen Time blocking

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| Scheduled blocking (FamilyControls individual + DeviceActivity + ManagedSettings) | **IMPL·U + APPROVAL** | BLOCKING.md; [DOC] | `intervalDidStart` misfires reported; app-side reconcile fallback exists | Distribution entitlement for app **and** each extension |
| Custom shield appearance (icon, title, subtitle, colours, 2 buttons) | **HIGH-CONF** | `ShieldConfiguration` [DOC] | No custom fonts or layout; system fallback if slow | ShieldConfiguration extension (not yet built) |
| Shield "15 more minutes"-style submenu (≤3 items) | **HIGH-CONF (iOS 26.4+)** | `secondaryButtonSubmenuItems` [DOC] | iOS 26.4 floor; older iOS needs a fallback | ShieldAction extension |
| Shield button opens our app | **POC (iOS 26.5+)** | `openParentalControlsApp` [DOC]; before 26.5 there was no supported way [REPORTED] | May be limited to `.child` authorization or behave oddly | Device test on 26.5+ |
| Block Safari web domains (Instagram/TikTok sites) | **HIGH-CONF (Safari)**; **POC (other browsers, our WKWebView)** | `shield.webDomains` (≤50 tokens), `webContent.blockedByFilter` (≤50 domains, disables Private Browsing) [DOC] | Large lists fail; third-party browsers only partly covered | — |
| Block Phone, emergency calls, Settings | **NOT FEASIBLE** (and not wanted) | Phone not in picker and not blockable [REPORTED] | — | — |
| Prevent revocation or deletion with individual authorization | **NOT FEASIBLE** | `requestAuthorization(for:)` docs: individual authorization lets the user delete the app [DOC] | Core strictness ceiling | — |
| Detect revocation | **PARTIAL** | `authorizationStatus` publisher; detected when our code next runs [DOC] | No push-style alert to us at the moment of revocation [UNVERIFIED] | — |
| Waiting period / friction before ending a commitment (in-app) | **HIGH-CONF** | Our own UI; shield submenu [DOC] | Can be bypassed by revoking access | — |
| "Most restrictive wins" across overlapping commitments | **HIGH-CONF** | Multiple named `ManagedSettingsStore`s combine [DOC: "system determines effective state"] | ≤50 tokens per store; 20 monitored activities [REPORTED] | Scheduler design |

### Creator Mode

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| **Creator Windows**: time-boxed un-shield of native IG/TikTok | **HIGH-CONF** | ManagedSettings + DeviceActivity [DOC] | User must pick IG/TikTok in the picker; tokens are opaque, so we can't confirm the choice | Entitlement |
| Creator Browser: instagram.com in WKWebView, first-party login | **POC** | SocialLite precedent [REPORTED] | ToS, checkpoint challenges, SSO blocked, passkeys | PoC CB-1…CB-6 |
| Creator Browser: hide feeds, Explore, Reels (CSS/JS + route guard) | **POC** (high maintenance) | WKUserScript, WKNavigationDelegate [DOC] | SPA routes bypass navigation delegate; obfuscated class names; ToS "modify" clause | PoC |
| Instagram web: post photo/carousel/Reel | **POC** | Desktop web supports photo/video/Reels posting [REPORTED, 2025 guides] | Mobile-web create flow uncertain; may need desktop UA | PoC CB-3 |
| Instagram web: Stories | **POC / likely partial** | Desktop web doesn't support Stories; mobile web photo stories historically [REPORTED] | High | PoC |
| Instagram web: DMs, comments | **POC** | instagram.com supports DMs [UNVERIFIED for mobile web 2026] | Medium | PoC |
| TikTok web upload (TikTok Studio) | **POC** | tiktok.com/tiktokstudio upload; Safari shows "unsupported browser" yet uploads work [REPORTED] | Mobile web pushes the app; may need desktop UA | PoC CB-4 |
| Instagram official publishing API | **APPROVAL + server** | Professional accounts; App Review; 100 posts/24 h (older doc said 50); images by public URL [DOC*] | Personal accounts excluded; backend needed | Meta review, Business Verification, server |
| Instagram official DMs/comments API | **APPROVAL + server**; DMs **NOT FEASIBLE as a personal inbox** | `instagram_business_manage_messages`/`_comments`; 24-h window [DOC*] | Business-messaging policy | Meta review |
| TikTok Content Posting API | **APPROVAL + server** | Audit; unaudited = private-only, ≤5 users/24 h; `creator_info` UX rules [DOC*] | Audit can take weeks [REPORTED] | TikTok audit, server |
| TikTok comments/DM API for creators | **NOT FEASIBLE** (no public comment-reply or DM API found) | [UNVERIFIED] | — | — |

### Mac

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| Mac distraction blocking via Screen Time APIs | **NOT FEASIBLE** today | FamilyControls is iOS-only; Catalyst authorization fails [DTS][REPORTED] | — | Apple |
| Mac blocking via Network Extension content filter (system extension) | **FUTURE** | TN3134: macOS content filter = system extension, App Store or Developer ID [DOC] | User approval in System Settings; easy to disable | New Mac app |
| Mac menu bar app (Desk Lock status, countdown) | **HIGH-CONF** | DeskMac exists [REPO] | — | — |
| Cross-device sync with no server of our own (iCloud KVS / CloudKit private DB) | **HIGH-CONF** (KVS) / **FUTURE** (CloudKit) | KVS: 1024 keys, 1 MB [DOC] | Sync latency is not real-time; enforcement can't depend on it | iCloud capability |

### Live Activities, widgets, Watch

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| Bedtime countdown Live Activity | **IMPL·U** | HOME_V12 [REPO] | 8 h active + 4 h on Lock Screen [DOC] | — |
| Scheduled Live Activity start (no server) | **HIGH-CONF (iOS 26+)** | `request(…start:)` [DOC] | Counts toward the activity limit | — |
| Focus/Creator countdown in Dynamic Island | **HIGH-CONF** | ActivityKit [DOC] | Started in foreground or via `LiveActivityIntent` | — |
| Interactive widgets, Control Center "Start focus" | **HIGH-CONF** | ControlWidget iOS 18+, watchOS 26, macOS 26 [DOC] | — | App Intents |
| Watch complications / Smart Stack widgets | **HIGH-CONF** | WidgetKit on watchOS [DOC] | Needs a watchOS widget target (none today) | — |
| Watch app with blocking control | **FUTURE / NOT FEASIBLE** | No FamilyControls on watchOS [UNVERIFIED] | — | — |

### Compliance and other

| Feature | Classification | Evidence | Risk | Dependency |
|---|---|---|---|---|
| Subscriptions (A$49.99/yr trial, A$9.99/mo, A$29.99 exit) | **IMPL (off)** | SUBSCRIPTIONS.md [REPO] | 3.1.2(a) "ongoing value" | ASC setup |
| Adherence metrics (observed vs confirmed vs scheduled) | **PARTIAL** | Adherence, BedtimeVerifier [REPO] | Must never present scheduled time as actual | — |
| Screen Time usage stats in our UI | **PARTIAL** | Only through `DeviceActivityReport` extension, rendered on-device; data can't leave the extension [DOC]; DPLA 3.3.3(P)/(Q) [REPORTED] | Can't feed into our adherence numbers | — |

---

## 2. Deep dive 1: Screen Time APIs

### 2.1 Authorization (FamilyControls, `.individual`)

**Flow.**
- `AuthorizationCenter.shared.requestAuthorization(for: .individual)` (iOS 16+). The user sees a system alert, then Face ID or Touch ID [DOC].
- Status values: `notDetermined`, `denied`, `approved`, and `approvedWithDataAccess`.
- `approvedWithDataAccess` is new in iOS 26.4. It is **EU-only for customers**, one app per device, and needs the extra `family-controls.app-and-website-usage` entitlement [DOC]. It is not needed for LOCK IN.

**The strictness ceiling.** Apple's `requestAuthorization(for:)` documentation says that after an individual authorizes, "the system removes any restrictions that prevent the user from bypassing parental controls so the user can delete an authorized app or sign out of iCloud as needed" [DOC]. `denyAppRemoval` therefore protects only `.child` setups.

**Revocation.** Two paths: Settings › Screen Time › Apps With Screen Time Access, or Settings › Apps › LOCK IN.
- Reports from iOS 18 to 26.3: the Screen Time passcode wasn't required.
- On iOS 26.4 one forum report says Face ID was asked instead, while a third-party blog says 26.4 gates it behind the Screen Time passcode. The reports conflict [REPORTED: threads 821959, 758333, 727291; techlockdown].
- When authorization is revoked, every `FamilyActivitySelection` token is **voided** [DOC]. The user has to re-pick apps after re-authorizing.

**Detection.**
- Observe `$authorizationStatus` whenever the app runs. BLOCKING.md already logs revocation on foreground.
- There is no documented callback to an extension at the moment of revocation [UNVERIFIED].
- What happens to a shield that is already applied when access is revoked is **unverified** (BLOCKING B6). The `revokeAuthorization` docs say "the system no longer enforces restrictions" [DOC], which implies shields drop.

**App deletion.**
- Normally, deleting the app removes its settings [UNVERIFIED as a guarantee].
- There are also reports of shields **persisting after uninstall, even across reboot, with the user unable to clear them** (forum 802242, DTS asked for versions, unresolved) [REPORTED].
- Support and copy need a recovery path for this: reinstall, re-authorize, clear.

### 2.2 ManagedSettings: what can be shielded

**Can be shielded** [DOC]:
- `shield.applications`: ≤50 `ApplicationToken`s per store.
- `shield.applicationCategories`: `.specific(categories, except:)` or `.all(except:)`.
- `shield.webDomains`: ≤50 tokens.
- `shield.webDomainCategories`.
- `application.blockedApplications`: hides the app rather than covering it with a shield.
- `webContent.blockedByFilter`: `.specific(domains)` takes **plain domain strings**, ≤50 plus ≤50 exceptions, and disables Safari Private Browsing. It can't be customised with our shield, and lists of about 100 domains have failed completely [REPORTED 730444, 804684].

**Cannot be shielded:**
- Phone (not in the picker; blocking by bundle ID failed) [REPORTED 729891].
- Apps on the user's Screen Time "Always Allowed" list (Messages, FaceTime and Maps by default) unless the user removes them there [REPORTED].
- Our own app: apps authorized through FamilyControls are exempt [DTS].
- Settings app: [UNVERIFIED]. Treat as not blockable and don't attempt it; emergency access must always stay available.

**Multiple stores.** Named `ManagedSettingsStore`s (BLOCKING uses `wakelock.bedtime`) combine. "The system is responsible for determining its effective state" [DOC]. A union of shields gives "most restrictive wins" for free; to clear, set a store's values to nil.

### 2.3 DeviceActivity: schedules and reliability

- **Interval callbacks.** `DeviceActivitySchedule(intervalStart:intervalEnd:repeats:warningTime:)` drives `intervalDidStart`/`intervalDidEnd`, plus warnings and event thresholds [DOC].
- **Official caveat:** "The system only invokes `intervalDidStart(for:)` and `intervalDidEnd(for:)` when the device is in use" [DOC, DeviceActivityCenter overview]. So a boundary that passes while the phone sleeps fires when the user next unlocks. That's acceptable for shields, which matter only when the phone is used, but metrics must not assume an exact boundary time.
- **Limits:**
  - Errors include `excessiveActivities`, `intervalTooShort` and `intervalTooLong` [DOC].
  - About **20 monitored activities** per app [REPORTED, quoting docs]. BLOCKING uses ≤14.
  - Minimum interval of about 15 minutes [REPORTED/UNVERIFIED].
  - The monitor extension has a **6 MB memory cap** and is killed if it exceeds it [REPORTED 735454, 823431]. Keep it to reading from the App Group and writing to the store; no SwiftUI and no large JSON.
- **Reliability:**
  - Missed `intervalDidStart` has been reported up to iOS 26.3.1 [REPORTED 819224, 745035, 773228].
  - Thresholds have been reported to fire immediately on 26.2 [REPORTED 814559].
  - Mitigation already designed: the app reconciles shields on every launch, foreground and notification tap [REPO].
  - **Never market exact-to-the-second enforcement.**

### 2.4 Shield UI (ShieldConfiguration and ShieldAction extensions)

**Customisable** [DOC]:
- background blur style and colour
- icon (`UIImage`)
- title and subtitle (`Label` with text and colour)
- primary button label and background colour
- secondary button label
- from iOS 26.4, `secondaryButtonSubmenuItems`: up to 3 strings such as "15 more minutes" or "Emergency access", plus a system Cancel.

**Not customisable:** layout, fonts, animation, extra buttons, progress rings and live countdowns. The configuration is a snapshot built when the shield is shown, so a countdown can only be static text such as "until 6:00 AM".

**Extension constraints.**
- The data source receives display names, bundle IDs and domains, so the shield *can* say "Instagram is unavailable" [DOC].
- It runs in a sandbox with no network and nothing leaving the extension [DOC].
- It must return quickly or the system uses its default shield [DOC].

**Actions** [DOC]:
- `ShieldAction`: primary, secondary, or submenu items 1–3.
- `ShieldActionResponse`: `.close` (close the app or browser), `.defer` (keep the shield and redraw, used after the extension changes state), `.none`, and from **iOS 26.5** `.openParentalControlsApp`.
- Before 26.5 developers had no supported way to open the main app and used notifications as a workaround (one sec's developer, Mar 2026) [REPORTED 820790, 766644]. Whether `.openParentalControlsApp` works under `.individual` authorization is **POC-S3**.

**Brief example copy fits.** Title: "You chose to focus." Subtitle: "Instagram is unavailable until 6:00 AM." Primary: "Return to commitment" (`.close`). Secondary submenu: "5 minutes for a reason" (needs a waiting period: the action writes an "unlock requested" record, returns `.defer`, and our app or monitor lifts the shield after N seconds), "Emergency access", "Open LOCK IN".

### 2.5 FamilyActivityPicker and tokens

- Selections are **opaque** tokens [DOC]. Our UI can show `Label(token)` (system-rendered icon and name) but can't read names or bundle IDs under `.approved`.
- **We cannot preselect "Instagram" or "TikTok".** The user must pick them, and we can't verify the selection.
- The Creator Mode onboarding has to say: "Choose Instagram and TikTok (and their websites) in the list."
- The picker includes web domains the user has visited, but only on the same device [DOC].

### 2.6 Web blocking across browsers

- **Safari:** `shield.webDomains` (token) or `webContent.blockedByFilter` (string) both work, with the list-size caveats above.
- **Third-party browsers and in-app web views:**
  - The Screen Time **web content filter** is reported to apply system-wide to WebKit views, including in-app browsers [REPORTED, techlockdown].
  - DeviceActivity web usage counts Safari plus browsers that report through `STWebpageController` [DOC].
  - Chrome and Firefox on iOS use WebKit, so they likely inherit WebKit-level filtering [UNVERIFIED].
  - **Reliable fallback:** shield the third-party browser apps themselves (user-picked tokens) during Locked In.
- **Our own WKWebView (key question).** iOS 26 added `WKWebView.isBlockedByScreenTime`. An Apple frameworks engineer explained that it reports a page blocked by Screen Time **App Limits for websites** [DOC][DTS 810534]. Screen Time web restrictions therefore do reach WKWebViews in third-party apps.
  - Whether a third-party app's `shield.webDomains` or `blockedByFilter` blocks instagram.com inside **our own** WKWebView is undocumented. Our app being exempt from *app* shields doesn't obviously extend to web content.
  - **POC-S1 decides the architecture.**
- **Network Extension content filter on iOS** for Screen Time apps works on **child devices only** [DOC TN3134], so it isn't available to us.
- **NE URL Filter (iOS 26+)** needs a Bloom filter plus our own **PIR server**, registered through CloudKit Console [DOC]. That breaks the no-server principle; mark FUTURE.

### 2.7 Distribution entitlement

- Request through developer.apple.com/contact/request/family-controls-distribution, **per bundle ID**: the app, the DeviceActivityMonitor, the ShieldConfiguration and the ShieldAction extension [DOC][REPO].
- No SLA. Reported waits run from a few days to more than 4 weeks, with extension requests often slower [REPORTED 809190, 826340, 826427, 812332].
- BLOCKING.md already has a request draft. Update it to cover the shield extensions and Creator Windows, and **submit before the design work finishes.**
- The questionnaire asks whether device or usage data will be shared beyond the individual (DPLA 3.3.3(P)/(Q)) [REPORTED 857037, 848997]. Answer: no.

### 2.8 Alternative: Shortcuts intercept (One Sec style)

- A personal automation "When *App* is opened → Run immediately → [LOCK IN App Intent]" (iOS 17+) opens our app on top as an intention prompt [REPORTED, one-sec setup docs].
- **Pros:** no entitlement; it shows our own full-screen UI (breathing pause, "Open Creator Browser instead?").
- **Cons:**
  - The user creates one automation per app by hand.
  - The automation is trivially disabled.
  - It fires on every open.
  - It doesn't block; it only interrupts.
- **Use:** as an optional "Intentional" layer and a fallback while the entitlement is pending. Classification **HIGH-CONF (as a nudge)**.

---

## 3. Deep dive 2: Creator Mode

### 3.1 What SocialLite does

Third-party reviews of SocialLite ("SocialLite – Block Reels & Shorts", App Store id6757661674) [REPORTED, habitdoom 2026 review via search extract] say it:
- loads each platform's **website inside its own app** and removes feed surfaces; for example, an Instagram "DMs only + Hide feed" mode opens straight into the inbox
- shields the native apps with a screen that offers "open in SocialLite"
- lets you watch a single shared video but not scroll to the next.

Reviewers note that features are slower or missing compared with the native app. Pricing is reported inconsistently ($6.99–9.99/mo).

Its precise mechanism (CSS versus route blocking, user agent) is **not public** [UNVERIFIED]. "Friendly Social Browser" (id400169658) shows the web-wrapper pattern has survived App Review for years [REPORTED].

### 3.2 Embedded-browser login

| Login method | In WKWebView | Evidence |
|---|---|---|
| Instagram username + password on instagram.com | Works in practice (SocialLite) | [REPORTED] |
| "Continue with Facebook" | Likely fails or is disallowed. Meta discourages Facebook Login in in-app browsers; a Meta community thread asks whether the ban covers Instagram | [REPORTED] |
| Google sign-in (TikTok) | **Blocked**: Google returns 403 `disallowed_useragent` for WKWebView, and spoofing the UA doesn't help | Google Developers Blog, Jun 2021 [DOC]; Apple forum 808734 |
| Sign in with Apple (TikTok) | Unreliable in embedded views | [REPORTED] |
| Passkeys | Generally unavailable to third-party WKWebView without the RP's associated domains | [REPORTED, corbado] |
| 2FA (SMS/TOTP/approve-on-device) | Works as page forms. "Approve on another device" needs the native app, which is shielded, so the Creator flow must briefly allow it | [UNVERIFIED] |
| Checkpoint "suspicious login" | Expect it on first login from a new WebKit fingerprint; possible lockouts | [REPORTED] |

**Persistence.** Use one persistent `WKWebsiteDataStore` per platform. The `WKWebsiteDataStore(forIdentifier:)` API (iOS 17+) gives a separate store per platform, with a logout control that deletes it [DOC, UNVERIFIED symbol name].

**Privacy rules (non-negotiable):**
- no `WKUserScript` on login or account pages
- never read form fields, cookies or tokens into app code
- no analytics on web content
- no server.

Even so, users can't verify this; the App Privacy label and copy must state it. Apple 5.1.1 also requires an in-app way to revoke social network access, which the logout control covers [DOC].

### 3.3 What each website supports (2025–26, all [REPORTED], needs a proof of concept)

| Platform | Capability | Desktop web | Mobile web |
|---|---|---|---|
| Instagram | Photo / carousel / video / Reels posting | Yes (Create → Post) | Uncertain; may need desktop UA |
| Instagram | Stories | No | Photo stories historically |
| Instagram | DMs, comments, own profile | Yes | Yes |
| TikTok | Upload | Yes (TikTok Studio, tiktok.com/tiktokstudio); Safari warns "unsupported browser" but uploads work | Upload uncertain; the site pushes the app. Reported mobile upload cap about 287 MB versus 10 GB on desktop |
| TikTok | Inbox / comments | Desktop web has them | Unknown |

### 3.4 Restricting the web UI

- **Navigation allowlist (strongest control).** `WKNavigationDelegate.decidePolicyFor` sees full loads only. Instagram and TikTok are SPAs: in-app routes change through `history.pushState`, which **does not hit the delegate**.
  - Add a document-start `WKUserScript` that wraps `pushState`/`replaceState` and listens to `popstate`.
  - Post route changes through `WKScriptMessageHandler`.
  - Native code then redirects off disallowed routes (`/explore`, `/reels`, `/` feed, `/foryou`, `/live`) to our "Create" landing.
- **Element hiding (weakest, highest maintenance).** CSS injection against obfuscated, frequently changing class names; prefer ARIA roles, hrefs and route-based hiding. Expect breakage every few weeks [UNVERIFIED cadence].
  - Rules must ship as **data** (route patterns, selectors) in the app bundle.
  - Remotely updatable rules would need hosting and risk guideline 2.5.2 (downloaded code). Don't download JS.
- **Desktop UA option.** A `customUserAgent` for Safari macOS may unlock web create flows, at the cost of a desktop layout on a phone. Decide with POC-CB-3/4.

### 3.5 Terms and App Review risk

| Source | Clause (paraphrased from search extracts) | Impact |
|---|---|---|
| Instagram Terms of Use | Users may not modify, translate, create derivative works of, or reverse-engineer Instagram's products; may not access or collect information in unauthorised or automated ways [DOC*] | CSS/JS feed removal is arguably "modifying". Account-level enforcement risk falls on the **user** |
| Meta precedent | Meta permanently banned the developer of "Unfollow Everything" (2021, a browser extension that changed the Facebook feed) and sent a cease-and-desist [REPORTED, widely covered 2021; UNVERIFIED today] | Shows willingness to enforce against feed-modifying tools |
| TikTok Terms (updated 22 Jan 2026) | Prohibits automated extraction or scraping without written approval [REPORTED via clause database] | Lower risk if we do no automation, but "modify" or "frame" language isn't confirmed |
| Apple 5.2.2 | Apps that use or display a third-party service must be "specifically permitted… under the service's terms… Authorization must be provided upon request" [DOC] | **Main App Review risk**: a reviewer or a Meta complaint can trigger removal |
| Apple 4.2 / 4.2.2 | Must go beyond a "repackaged website"; not "web clippings" [DOC] | Mitigated because Creator Browser is one feature of a larger app |
| Apple 5.2.1 | No third-party trademarks without permission [DOC] | Plain-text platform names for nominative use only. **No Instagram or TikTok logos** in icon, screenshots or shields; never "Instagram" in the app name or subtitle (2.3.7) |
| Apple 5.1.1(v) | Social sign-in rules; revocation inside the app; tokens never stored off-device [DOC] | Satisfied by the design |

**Overall risk.**
- Creator Browser: **medium-high, uninsurable**.
- Creator Windows on native apps: **low**.

### 3.6 Official APIs ([DOC*] from search extracts)

**Instagram API with Instagram Login**
- **Accounts:** professional (Business or Creator) accounts only. Personal accounts are excluded.
- **Permissions:** `instagram_business_basic`, `_content_publish`, `_manage_comments`, `_manage_messages`.
- **Access levels:** Standard Access covers accounts we own or manage. Serving the public needs **Advanced Access** through App Review and Business Verification.
- **Publishing:** single image or video, Reels (`media_type=REELS`), Stories (`STORIES`), and carousels of ≤10 items that count as one post.
  - Limit: **100 API posts per rolling 24 h**. An older doc revision said 50, and the 2021 launch said 25.
  - Images must be at a **publicly reachable URL** (Meta fetches them). Video can use resumable upload to Meta's host.
  - One older page restricts Stories to Business accounts; the Instagram Login page doesn't. Unresolved.
- **Comments:** read and reply is supported.
- **Messages:** the IG Messaging API is a **business messaging** product. Replies are allowed only within a 24 h window after the user's message (7 days with the Human Agent tag, for manual replies only), and apps need an escalation path to a human. It isn't a substitute for a personal inbox.
- **Insights:** available for professional accounts [DOC*].
- **Server needed:** OAuth code exchange uses the app secret, plus image hosting. **Contradicts the no-server design.**

**TikTok Content Posting API**
- **Flows:** Direct Post or Upload to inbox (drafts), video and photo.
- **Before posting:** query `creator_info` and respect `max_video_post_duration_sec` and `privacy_level_options`. The user must choose privacy with no default, and we must stop when the creator can't post.
- **Unaudited clients:** private (`SELF_ONLY`) only, ≤5 users per 24 h, and the error `unaudited_client_can_only_post_to_private_accounts`. Audit reportedly takes days to 2 weeks.
- **Caps:** a per-creator daily cap, reportedly about 15 posts across all API clients [REPORTED].
- **Auth:** Login Kit for iOS uses PKCE, but the documented token endpoint needs `client_secret` server-side.
- No public creator comment-reply or DM API was found [UNVERIFIED].

**Verdict.** The official routes fit a **publishing-only** feature for professional accounts, at the cost of a backend, two third-party reviews and ongoing compliance. Classify as **APPROVAL** and Phase 3 only.

### 3.7 Preventing bypass

| Bypass route | Control | Confidence |
|---|---|---|
| Native IG/TikTok apps | Shield the user-picked tokens outside Creator Windows | High |
| instagram.com / tiktok.com in Safari | `shield.webDomains` (tokens) or `blockedByFilter.specific` (strings) | High |
| Chrome, Firefox, other browsers | Shield those browser apps during Locked In; rely on WebKit-level filtering otherwise | Medium (POC-S2) |
| Our own Creator Browser (if web blocking also blocks it) | Lift the web block only while a Creator Browser session is active, accepting that Safari opens too for that window | POC-S1 |
| Revoke access / delete app | Not preventable. Detect on next run and record "commitment broken"; accountability, not trapping | — |

---

## 4. Deep dive 3: Alarms and Watch (from repo docs)

**What AlarmKit can do.** Silent alarms are AlarmKit alarms using a custom silent sound (`silence.caf`, the only device-verified option). They repeat every 5 s as separate pre-registered alarms ("pulses"), and iOS mirrors them to a paired Apple Watch, which taps the wrist [REPO FEATURE_AUDIT #1–2].

**Device-tested** (v1.0 T1/T2-partial/T3/T4/T4b/T6/T9b):
- the silent pulse chain
- Watch mirroring at normal counts
- **system Stop ends one pulse only**, so later pulses keep coming
- I'M UP ends the morning
- quick test.

**Known constraints:**
- Only app code (`AlarmManager`) can cancel alarms. There is no remote or server cancel. Silent push is unreliable [REPO DESK_LOCK §1].
- The real maximum number of pending alarms is **undocumented**. The 720 cap is a guess, and the L1 probe isn't run [REPO V1_2 §4].
- Watch mirroring at large counts (L2), Watch battery drain, and whether Watch Stop runs our `secondaryIntent` are all unknown [REPO].
- There is **no third-party Watch-native alarm API**. The Watch only mirrors iPhone AlarmKit alerts [REPO].
- The secondary-button `LiveActivityIntent` reportedly sometimes doesn't call `perform()` from the Lock Screen [REPO, forum 855611].
- App Review: DTS said preregistering sibling alarms is "probably not the intended use" (2.5.4 scrutiny) [REPO, DTS 852856].
- AlarmKit countdown pre-alerts end in a full alarm, so they're rejected for bedtime [REPO HOME_V12].

**Untested in v1.2:** audible and escalation (C2/C5), emergency disarm (D7), hold-to-end UI, and everything in v1.2. **v1.2 has never been compiled** [brief context].

---

## 5. Deep dive 4: Mac

**What Desk Lock verifies** [REPO DESK_LOCK]:
- Someone read a fresh TOTP code or QR code from the paired Mac's screen within about ±60 s, which is single-use and needs the 256-bit pairing secret.
- Or, while the app is open, that the Mac answers signed LAN requests showing it **unlocked**, with input in the last 15 s or "I'm at my desk" clicked within 2 minutes.

**What it cannot verify:**
- that the person who scanned is the account owner
- that they stayed
- that they did focused or productive work
- presence through screen sharing or Universal Control, which counts as input
- that a mouse-jiggler isn't faking idle time (it can't fake the code)
- anything at all while the Mac is asleep or locked, since no app code runs.

**Desktop blocking options for a future Mac app:**

| Option | Status | Notes |
|---|---|---|
| FamilyControls / ManagedSettings on macOS | **NOT FEASIBLE** | DTS: Screen Time APIs are iOS-only. Catalyst authorization fails at runtime [DTS 721295; REPORTED 814446]. Users can set Mac Screen Time themselves, but our app can't. |
| NE content filter (`NEFilterDataProvider`) as a **system extension** | **FUTURE / POC** | macOS 10.15+, App Store or Developer ID [DOC TN3134]. The user must approve it in System Settings and can disable it there. Sees flows (hostnames), not app UI. |
| NE URL Filter (macOS 26) | FUTURE | Needs our own PIR server [DOC]. |
| App-level blocking: watch `NSWorkspace` for app launches, hide or terminate the app | HIGH-CONF (soft) | Sandbox and App Store limits apply; easy to bypass [UNVERIFIED for MAS]. |
| Menu bar app (status, countdown, Desk code) | HIGH-CONF | Extends DeskMac. iPhone Live Activities also appear in the Mac menu bar [DOC: "Live Activities… the menu bar"]. Scheduled Live Activities on macOS are listed as 27.3+ [DOC]. |

**Cross-device sync without our own server:**
- **iCloud key-value store:** 1024 keys, 1 MB total [DOC]. Enough for schedules and commitment templates. Eventually consistent, so it must never gate enforcement.
- **CloudKit private database:** feasible and Apple-hosted. The repo notes a CloudKit container is **permanent once created** [REPO], so treat it as a deliberate decision.
- **Desk proof** stays peer-to-peer (LAN or code).
- **Screen Time tokens and usage data must not sync** (tokens are device-scoped; DPLA) [DOC/REPORTED].

---

## 6. Deep dive 5: Live Activities, widgets, Watch

**Live Activity lifetime and size:**
- ≤8 h active, then the system ends it and removes it from the Dynamic Island.
- It stays on the Lock Screen ≤4 more hours, so ≤12 h total.
- Static plus dynamic payload ≤4 KB.
- Images no larger than the presentation size [DOC].
- An overnight sleep session longer than 8 h **can't be one Live Activity**. Chain bedtime countdown → (wake) alarm, or accept the stale state.

**Starting a Live Activity:**
- From the foreground, or a `LiveActivityIntent` (widget or Control button, Shortcut, Siri) [DOC].
- **Scheduled start** `request(…, start:)` on iOS 26+ needs an `alertConfiguration`, and scheduled activities count toward the per-app limit [DOC].
- Push-to-start and frequent push updates need APNs and a server; ruled out [REPO].

**Where it shows:** Dynamic Island (`relevanceScore` picks between activities; on some devices the width is limited, use `isDynamicIslandLimitedInWidth`), paired Apple Watch Smart Stack, Mac menu bar, CarPlay (buttons inactive) [DOC].

**Interactive widgets and controls:**
- Widget buttons and toggles run App Intents (iOS 17+).
- Control Center/Lock Screen controls (`ControlWidget`) on iOS 18+, **watchOS 26, macOS 26** [DOC].
- A "Start Deep Work" control can call an App Intent that writes the `ManagedSettingsStore` and starts the Live Activity without opening the app. Writing the store from an intent is [UNVERIFIED]; **POC-W1**.

**Watch:**
- WidgetKit accessory families work as complications and Smart Stack widgets.
- A watchOS widget target would be new work.
- No Screen Time control on watchOS [UNVERIFIED].
- Watch alarm status can only reflect iPhone state shared through the App Group, iCloud KVS or WatchConnectivity.

---

## 7. Deep dive 6: Background, battery, compliance

**Background execution:**
- Nothing in LOCK IN needs continuous background running.
- Enforcement comes from the system: AlarmKit, ManagedSettings and DeviceActivity extensions, and scheduled Live Activities.
- Guideline 2.5.4 limits background modes to their intended purpose. Don't add audio or location background modes to keep the app alive [DOC].

**Battery:**
- Shields have negligible cost [UNVERIFIED].
- The 5 s alarm chain's Watch drain hasn't been measured (L2) [REPO].
- The Creator Browser (WKWebView video upload) has the main cost, but only while it's open.

**Data:**
- The DeviceActivityReport and Shield extensions are sandboxed with no network [DOC].
- DPLA 3.3.3(P)/(Q) restrict sharing Screen Time usage beyond the individual [REPORTED].
- Our metrics must come from **our own events**: commitments, shield-action taps logged through the App Group, alarms, Desk proofs and Health. Never from exported Screen Time usage.
- Privacy label: "Data not collected" stays true only if the Creator Browser collects nothing and nothing leaves the device.

**Subscription:**
- 3.1.2(a) requires "ongoing value" [DOC]. A Screen Time and commitment system with regular updates supports this better than an alarm alone.
- Don't gate emergency disarm or emergency access behind payment.

**Review notes:** explain Screen Time use, individual authorization, emergency access, and that Phone is never blocked. Supply a demo path. For the Creator Browser, explain that there's no credential handling and give the terms rationale (5.2.2).

---

## 8. Recommended Creator Mode architecture and phases

**Principles:**
- Apple APIs first.
- Never touch credentials.
- No server.
- Each phase ships value even if the next one fails.

| Phase | What ships | Mechanism | Classification | Exit criteria |
|---|---|---|---|---|
| **0: Launch (v1.x)** | Alarm, sleep, Desk, scheduled Focus blocking. **No Creator Mode** | Existing code plus device tests | IMPL·U → T | Entitlement approved; C13/C14 pass |
| **1: Creator Windows** | "Creator 6:00–6:45": native IG/TikTok unshielded only inside the window. The shield outside the window says when the next window opens. Optional intent prompt (Shortcuts) and a "post, then leave" reminder at window end. A Live Activity counts the window down | ManagedSettings (user-picked tokens), DeviceActivity, Live Activity, shield submenu | **HIGH-CONF** | Shield and window boundaries reliable in POC-S4 |
| **2: Creator Browser (beta flag)** | In-app instagram.com / tiktok.com: Publish, Inbox, Profile. Feed, Explore, Reels, For You and LIVE routes redirect to a "Create" landing | WKWebView, per-platform persistent data store, document-start route guard, minimal CSS, no scripts on auth pages, logout = delete store. Native apps stay shielded all day | **POC** | CB-1…CB-6 and S1 pass; legal review of ToS; App Review accepts |
| **3: Official publishing (optional)** | "Publish" for professional accounts through APIs; inbox stays web or native | Instagram API with Instagram Login, TikTok Content Posting; **requires a backend** | **APPROVAL** | Owner accepts a server; Meta App Review, Business Verification and TikTok audit pass |

**Fallback ladder:**
- If S1 fails (web blocking also blocks our web view), lift the web block during Creator Browser sessions only.
- If CB-3/4 fail (no mobile-web posting), the Creator Browser becomes Inbox + Profile only, and posting happens inside a Creator Window in the native app.
- If Meta or TikTok object, or App Review rejects, remove the Creator Browser and keep Creator Windows.

---

## 9. Proofs of concept to run on device (iOS 26.5+, with a 26.2–26.4 device where noted)

| ID | Test | Pass | Fail → consequence |
|---|---|---|---|
| **S1** | Shield instagram.com through (a) `shield.webDomains` token and (b) `webContent.blockedByFilter.specific`. Load instagram.com in **our** WKWebView | Our view loads while Safari is blocked | View blocked or error 104/105 → Creator sessions must lift web blocking (§3.7) |
| **S2** | Same shields; open instagram.com in Chrome, Firefox, and an in-app browser in another app | All blocked | Shield the browser apps themselves in Locked In; say "Safari" in copy |
| **S3** | `.openParentalControlsApp` from the shield's primary button under `.individual` authorization | LOCK IN opens to the right screen | Use a notification fallback; no "Open LOCK IN" button on the shield |
| **S4** | Schedule 3 windows; phone locked over each boundary; reboot inside a window; airplane mode; low power | Shield correct within 1 minute of the next unlock, every case, 7 nights | Increase in-app reconcile; copy says "when you next use your phone" |
| **S5** | Revoke access in Settings during a window, with and without a Screen Time passcode (26.3 vs 26.5) | We detect it on next launch; record what auth was required and whether shields drop | Document the exact friction; never claim more |
| **S6** | Delete the app during an active shield; reinstall | Shields gone after deletion, or cleared after reinstall + re-auth | Recovery guide in support docs |
| **S7** | Submenu "5 more minutes" → `.defer` → re-shield after 5 min, extension within 6 MB | Works 10/10 | Fall back to a single secondary button |
| **CB-1** | Instagram login in WKWebView (password + TOTP 2FA, new account and an established one) over 7 days | No lockout; session survives relaunch and reboot | Creator Browser not viable for IG |
| **CB-2** | SPA route guard: tap 50 random links and back gestures; any feed, Explore or Reels surface reachable? | 0 leaks in 50 | Add CSS hiding or drop Intentional mode |
| **CB-3** | IG post photo, carousel, Reel and Story from mobile UA and from desktop UA | Photo + carousel + Reel succeed in at least one UA | Publishing only through native Creator Window |
| **CB-4** | TikTok Studio upload (mobile and desktop UA, 60 s and 3 min clips) | Upload + publish completes | TikTok = Creator Window only |
| **CB-5** | Google, Apple and Facebook SSO buttons in WKWebView | Detect them and show "Use password login or a Creator Window" | — |
| **CB-6** | Memory, battery and thermal during a 500 MB video upload | No jetsam; <10% battery for the upload [target, UNVERIFIED baseline] | Desktop-upload guidance |
| **W1** | Control Center control → App Intent writes the ManagedSettings store and starts the Live Activity with the app closed | Both happen within 2 s | The control opens the app instead |
| **L1/L2** | (Existing) AlarmKit limit probe; Watch mirroring at 720 pulses | Real limit recorded; every pulse taps | Lower caps; widen spacing |

---

## 10. Copy claims we must NOT make

1. "Impossible to bypass", "can't be turned off", "no way out". The user can revoke access in Settings or delete the app.
2. "Blocks Instagram/TikTok everywhere" or "on every browser". Say "the apps and websites you choose".
3. "Blocks *everything* except essentials" while Phone, emergency services and Always Allowed apps can't be blocked. Instead say "Phone and emergency calls always work", which is true.
4. "Verified at your desk", "proves you worked", "productive hours". Desk Lock proves a code was read from the paired Mac, or the Mac was unlocked and in use.
5. "Hours slept", "sleep tracked". We hold schedules, plus Health-reported sleep start only where available. Label scheduled versus observed.
6. "Productivity up X%", or any statistic, testimonial or subscriber count we don't have.
7. "Official Instagram/TikTok integration", "partner", "approved by Meta/TikTok". No platform logos.
8. "Post Stories/Reels from LOCK IN" until CB-3/CB-4 pass; and "no feed, ever" (route guards can leak).
9. "We never see your login" stated as a technical guarantee is acceptable only if the code truly never injects into auth pages. Never say "secure login" or "encrypted login" as if it were our feature.
10. "Exact-time enforcement" or "starts at 9:00:00". Shields apply when the device is next in use; DeviceActivity can misfire.
11. "Works on Apple Watch on its own" or "Watch alarm app". Alarms are iPhone AlarmKit alerts mirrored to the Watch.
12. "Live Activity all night". 8 h maximum (12 h with Lock Screen linger).
13. "Mac blocking", "blocks distractions on your Mac". Not built; not possible through Screen Time APIs.
14. "Synced Screen Time data" or "your usage across devices". Not allowed or possible.
15. "Guaranteed to wake you". Reliability is engineered and tested, not guaranteed (phone off or damaged, user disarms).
16. "A$29.99 for the first year". With option (a) it renews at A$29.99/yr [REPO SUBSCRIPTIONS].

---

## Sources (accessed 4 Dec 2026)

### Apple documentation, technotes and guidelines
- FamilyControls: https://developer.apple.com/documentation/familycontrols
- AuthorizationCenter: https://developer.apple.com/documentation/familycontrols/authorizationcenter
- `requestAuthorization(for:)`: https://developer.apple.com/documentation/familycontrols/authorizationcenter/requestauthorization(for:)
- `revokeAuthorization`: https://developer.apple.com/documentation/familycontrols/authorizationcenter/revokeauthorization(completionhandler:)
- AuthorizationStatus / approvedWithDataAccess: https://developer.apple.com/documentation/familycontrols/authorizationstatus/approvedwithdataaccess
- FamilyActivitySelection: https://developer.apple.com/documentation/familycontrols/familyactivityselection
- FamilyActivityPicker: https://developer.apple.com/documentation/familycontrols/familyactivitypicker
- ManagedSettings: https://developer.apple.com/documentation/managedsettings
- ManagedSettingsStore: https://developer.apple.com/documentation/managedsettings/managedsettingsstore
- ShieldSettings: https://developer.apple.com/documentation/managedsettings/shieldsettings
- `webDomains` (50-token cap): https://developer.apple.com/documentation/managedsettings/shieldsettings/webdomains-swift.property
- `applications` (50-token cap): https://developer.apple.com/documentation/managedsettings/shieldsettings/applications-swift.property
- WebContentSettings `blockedByFilter`: https://developer.apple.com/documentation/managedsettings/webcontentsettings/blockedbyfilter-swift.property
- ApplicationSettings: https://developer.apple.com/documentation/managedsettings/applicationsettings
- ShieldAction: https://developer.apple.com/documentation/managedsettings/shieldaction
- ShieldActionResponse: https://developer.apple.com/documentation/managedsettings/shieldactionresponse
- openParentalControlsApp (iOS 26.5): https://developer.apple.com/documentation/managedsettings/shieldactionresponse/openparentalcontrolsapp
- ShieldActionDelegate: https://developer.apple.com/documentation/managedsettings/shieldactiondelegate
- ShieldConfiguration: https://developer.apple.com/documentation/managedsettingsui/shieldconfiguration
- `secondaryButtonSubmenuItems` (iOS 26.4): https://developer.apple.com/documentation/managedsettingsui/shieldconfiguration/secondarybuttonsubmenuitems
- ShieldConfigurationDataSource: https://developer.apple.com/documentation/managedsettingsui/shieldconfigurationdatasource
- DeviceActivityCenter: https://developer.apple.com/documentation/deviceactivity/deviceactivitycenter
- MonitoringError: https://developer.apple.com/documentation/deviceactivity/deviceactivitycenter/monitoringerror
- DeviceActivityMonitor: https://developer.apple.com/documentation/deviceactivity/deviceactivitymonitor
- DeviceActivitySchedule: https://developer.apple.com/documentation/deviceactivity/deviceactivityschedule
- DeviceActivityEvent: https://developer.apple.com/documentation/deviceactivity/deviceactivityevent
- STWebpageController: https://developer.apple.com/documentation/screentime/stwebpagecontroller
- WKWebView `isBlockedByScreenTime`: https://developer.apple.com/documentation/webkit/wkwebview/isblockedbyscreentime
- TN3134 Network Extension provider deployment: https://developer.apple.com/documentation/technotes/tn3134-network-extension-provider-deployment
- URL filters: https://developer.apple.com/documentation/networkextension/url-filters
- NEFilterDataProvider: https://developer.apple.com/documentation/networkextension/nefilterdataprovider
- Displaying live data with Live Activities: https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities
- Scheduled `request(…start:)`: https://developer.apple.com/documentation/activitykit/activity/request(attributes:content:pushtype:style:alertconfiguration:start:)
- LiveActivityIntent: https://developer.apple.com/documentation/appintents/liveactivityintent
- ControlWidget: https://developer.apple.com/documentation/widgetkit/controlwidget
- NSUbiquitousKeyValueStore: https://developer.apple.com/documentation/foundation/nsubiquitouskeyvaluestore
- AlarmKit: https://developer.apple.com/documentation/alarmkit
- App Review Guidelines (2.5.4, 3.1.2(a), 4.2, 4.2.2, 5.1.1, 5.2.1, 5.2.2): https://developer.apple.com/app-store/review/guidelines/
- Family Controls distribution request form: https://developer.apple.com/contact/request/family-controls-distribution

### WWDC sessions
- WWDC21 10123 "Meet the Screen Time API" [UNVERIFIED number]
- WWDC22 110336 "What's new in Screen Time API"
- WWDC25 230 "Wake up to the AlarmKit API" [REPO]
- WWDC25 "What's new in widgets" [REPO]

### Apple Developer Forums
- WKWebView `isBlockedByScreenTime` (DTS + frameworks engineer): https://developer.apple.com/forums/thread/810534
- Shields persist after uninstall: https://developer.apple.com/forums/thread/802242
- openParentApp request (Mar 2026): https://developer.apple.com/forums/thread/820790
- Earlier open-app thread: https://developer.apple.com/forums/thread/766644
- Individual authorization questions: https://developer.apple.com/forums/thread/860738
- System apps can't be shielded: https://developer.apple.com/forums/thread/729891
- Revocation with Face ID on 26.4: https://developer.apple.com/forums/thread/821959
- Earlier revocation threads: https://developer.apple.com/forums/thread/758333 and https://developer.apple.com/forums/thread/727291
- 6 MB extension memory cap: https://developer.apple.com/forums/thread/735454 and https://developer.apple.com/forums/thread/823431
- Activity limits: https://developer.apple.com/forums/thread/710915
- Threshold fires immediately on 26.2: https://developer.apple.com/forums/thread/814559
- Entitlement timelines: https://developer.apple.com/forums/thread/809190 , https://developer.apple.com/forums/thread/826340 , https://developer.apple.com/forums/thread/826427 , https://developer.apple.com/forums/thread/812332
- DPLA 3.3.3(P): https://developer.apple.com/forums/thread/857037 and https://developer.apple.com/forums/thread/848997
- Screen Time APIs iOS-only on Mac: https://developer.apple.com/forums/thread/721295 and https://developer.apple.com/forums/thread/814446
- Domain-list size: https://developer.apple.com/forums/thread/730444 and https://developer.apple.com/forums/thread/804684

### Meta (search extracts; page could not be fetched)
- https://developers.facebook.com/docs/instagram-platform/content-publishing/
- https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/content_publishing_limit
- https://developers.facebook.com/docs/instagram-platform/app-review
- https://developers.facebook.com/documentation/instagram-platform/instagram-api-with-instagram-login/messaging-api
- https://developers.facebook.com/docs/messenger-platform/policy/policy-overview
- Instagram Terms of Use: https://help.instagram.com/581066165581870
- In-app browser login thread: https://developers.facebook.com/community/threads/210744983754775/

### TikTok (search extracts)
- https://developers.tiktok.com/doc/content-posting-api-reference-direct-post
- https://developers.tiktok.com/doc/content-sharing-guidelines
- https://developers.tiktok.com/doc/content-posting-api-reference-query-creator-info
- https://developers.tiktok.com/docs/en/login-kit-ios-quickstart
- https://developers.tiktok.com/doc/oauth-get-a-user-access-token
- TikTok Terms of Service: https://www.tiktok.com/legal/page/us/terms-of-service/en (secondary clause records via conductatlas.com)

### Google
- Embedded-webview OAuth block: https://developers.googleblog.com/2021/06/upcoming-security-changes-to-googles-oauth-2.0-authorization-endpoint.html

### Third-party reports
- SocialLite review: https://habitdoom.com/blog/sociallite-review
- Web content filter applies to in-app web views: https://www.techlockdown.com/articles/block-in-app-browser-iphone
- 26.4 revocation change: https://techlockdown.com/articles/ios26-update-screen-time-protected-app-permissions
- one sec iOS 17+ setup: https://feedback.one-sec.app/help/articles/3470183
- TikTok in Safari: https://bugs.webkit.org/show_bug.cgi?id=290372
- TikTok Studio upload guide: https://store.hollyland.com/blogs/creator-hub/upload-on-tiktok
- Instagram web posting guide: https://www.captions.ai/blog-post/how-to-post-on-instagram-from-pc
- Passkeys in in-app browsers: https://www.corbado.com/blog/passkeys-in-app-browsers
