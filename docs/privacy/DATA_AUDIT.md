# WakeLock data audit (v1.2, with planned additions)

Prepared 4 Dec 2026 on branch `validation/family-controls`, for the owner to review before the Family Controls (Distribution) request and before v1.2 ships. Nothing here has been submitted or deployed.

**Method.** The code is the source of truth. Every claim below cites `file:line` on `origin/feature/v1.2-on-rc` @ `f246cea` (this branch is built on that commit, so the same paths and lines apply here) unless another branch is named. Searches run across all Swift sources (`git grep`, excluding `poc/` and `Tests/`):
- `URLSession|https?://|NWConnection|NWListener|NetService` found only the Desk Lock LAN code and two web links opened in Safari;
- `Firebase|Sentry|Crashlytics|Mixpanel|Amplitude|Analytics` found nothing;
- `CloudKit|NSUbiquitous|iCloud` found nothing;
- `WatchConnectivity|WCSession` found nothing.

There are no Swift package dependencies (`Package.swift` has none; neither Xcode project has an `XCRemoteSwiftPackageReference`).

**Labels**
- **RC** = shipped in the release candidate on the owner's phone (`design/signature` @ `d1c941b`): alarms, notifications, diagnostics log only.
- **v1.2** = `feature/v1.2-on-rc` (never compiled; Health and Screen Time only work in the "capability build", see §0).
- **Planned** = on another branch, not merged: `feature/subscriptions`, `validation/alarm-engine`, `poc/creator-browser`, `strategy/lock-in` designs, `poc/family-controls`.

"Leaves device?" means leaves the user's own devices. Nothing in any branch sends data to the developer.

---

## 0. Build configuration that changes the answers

- `Config/Signing.xcconfig:16-17`: `WAKELOCK_APP_ENTITLEMENTS` and `WAKELOCK_MONITOR_ENTITLEMENTS` are **commented out**.
  - A default v1.2 build therefore has **no HealthKit, Family Controls or App Group entitlement**.
  - `BlockingShared.isProvisioned` is false (`Shared/Blocking/BlockingShared.swift:15-20`), and `HealthSleep.isAvailable` is false (`WakeLock/Sleep/HealthSleep.swift:23-27`), so Health and blocking do nothing.
- The **capability build** (both lines uncommented) signs with `Config/WakeLock.entitlements:5-14`:
  - `com.apple.developer.family-controls`
  - App Group `group.$(WAKELOCK_BUNDLE_ID)`
  - `com.apple.developer.healthkit`
  - `healthkit.access = []`, so no clinical records
- The monitor extension signs with `Config/ActivityMonitor.entitlements` (Family Controls + App Group).
- The privacy policy has to describe the capability build, because that is the build Family Controls (Distribution) would ship.
- There is no `aps-environment` (push) entitlement, no iCloud/CloudKit entitlement and no Keychain-sharing group.

---

## 1. Data inventory

### 1.1 Shipped in RC and still in v1.2

| Data | Source | Purpose | Storage | Retention / deletion | Leaves device? | Shared with | Evidence |
|---|---|---|---|---|---|---|---|
| Alarm schedules: time, days or one-off date, **label** (free text), kind (wake/work), end mode, alarm mode, bedtime and bedtime mode (v1.2) | User input | Arm the alarms | `UserDefaults.standard` key `schedules.v1` (JSON) | Until the user deletes the alarm or the app | No (device backups only, §3) | No one | `WakeLock/AlarmEngine.swift:109,126,1138`; fields `Shared/Core/WakeModels.swift:58-82` |
| Sequence settings, sound, paused / pausedSince, learned iOS alarm capacity (24 h) | User input / AlarmKit errors | Engine behaviour | `UserDefaults` keys `settings.v1`, `sound.v1`, `paused.v1`, `pausedSince.v1`, `capacity.v1`, `capacityDate.v1` | Overwritten on change; capacity re-probed after 24 h | No | No one | `AlarmEngine.swift:108-117,136-143,639-640,843-845` |
| Alarm **ledger**: armed sequences (start/end, label, alarm UUIDs) and dismissals | Engine | Reconcile against AlarmKit after restarts | `Application Support/ledger.json`, protection `completeUntilFirstUserAuthentication` | Ended sequences drop out on reconcile; deleted with the app | No | No one | `AlarmEngine.swift:119-123,1141-1144`; `Shared/Core/Reconciler.swift:87-90` |
| AlarmKit alarms: fire date, title "WakeLock · open WakeLock and hold to end" / "Work Lock · scan your Mac to end", sequence index/count | Engine | System alarms | iOS AlarmKit store (system) | Cancelled by WakeLock; the system removes them with the app [UNVERIFIED: Apple doesn't document deletion] | Mirrored by iOS to the paired Apple Watch | Apple (system service) | `AlarmEngine.swift:670-698`; `Shared/WakeMetadata.swift:4-7` |
| Local notifications: "not armed" reminder, Watch-ready reminder; v1.2 adds wind-down reminders ("Bed at 10:30 pm gives you 8 hr…") | Engine | Reminders | iOS notification centre (local only, no push) | Replaced on each reconcile; removed with the app | No | No one | `AlarmEngine.swift:1104-1121`; `WakeLock/Views/FlowComponents.swift:329-338`; `WakeLock/Sleep/AlarmEngine+Sleep.swift:134-155`; `Shared/Core/Adherence.swift:314-318` |
| **Diagnostics log** (§2) | Engine events | Support / troubleshooting | `Application Support/wakelock-diagnostics.log`, plus a separate copy in the widget extension's container | **2 MB cap, then trimmed to the newest 1 MB.** No time limit. In-app **Clear** | **Only if the user taps Share** (system share sheet, destination chosen by the user) | Whoever the user sends it to | `Shared/DiagnosticLog.swift:18-25,27-45,55-58`; `WakeLock/Views/SettingsView.swift:573,604-605` |
| Onboarding flag, Watch checklist ticks | User | UI state | `UserDefaults` `onboarded`, `watchChecklist` | Until app deletion | No | No one | `WakeLock/Views/OnboardingView.swift:12`; `FlowComponents.swift:295` |
| Unified system log (`os.Logger`, subsystem "WakeLock", messages marked `.public`) | Same lines as the diagnostics log | Xcode/Console debugging | iOS unified log | iOS manages it. **Included in a sysdiagnose if the user sends one to Apple** | Only through Apple's own diagnostics, if the user consents | Apple | `Shared/DiagnosticLog.swift:16,29` |

### 1.2 New in v1.2

| Data | Source | Purpose | Storage | Retention / deletion | Leaves device? | Shared with | Evidence |
|---|---|---|---|---|---|---|---|
| **HealthKit sleep samples** (read only): `HKCategoryType(.sleepAnalysis)`, all values except `.awake` (in bed, asleep core/deep/REM/unspecified); start and end dates only | Apple Health, **opt-in** ("Verify bedtime with Health") | Decide whether a bedtime was kept | **Memory only** (`cachedSamples`), never written to disk | Query window = **last 4 days**; refreshed on foreground/reconcile; gone when the app exits | No | No one | `WakeLock/Sleep/HealthSleep.swift:29-59` (request `:33`, predicate `:47`, filter `:52-53`); `SleepSettingsViews.swift:33` |
| **Health-derived bedtime record**: outcome kept/missed/unverified/override, `method = .health`, and the **sleep-onset time** (first in-bed/asleep sample ≥ 10 min, −3 h…+6 h around bedtime) | Derived from the samples above | Bedtime adherence/streak on Home and Progress | `Application Support/attendance.json` (category `.bedtime`), protection `completeUntilFirstUserAuthentication` | **Keeps the newest 400 records of all kinds** (comment: "a year at most"). **No in-app delete**; deleted with the app | No (device backups only) | No one | `AlarmEngine+Sleep.swift:162-172`; `Shared/Core/Adherence.swift:162-190`; `WakeLock/Desk/AlarmEngine+Desk.swift:249-261`; `WakeLock/Desk/DeskStore.swift:37-60`; `Shared/Core/DeskLock.swift:296-317` |
| Health on/off flag | User | — | `UserDefaults` `healthSleep.enabled.v1` | Until changed | No | — | `HealthSleep.swift:14,30,34` |
| Attendance for wake-ups and Desk Lock: label, scheduled start, ended at, outcome, method (qr/code/lan/intent/iphone) | Engine | Streaks, adherence | `attendance.json` (as above) | 400 newest | No | No one | `AlarmEngine+Desk.swift:237-279` |
| Sleep target, wind-down settings, bedtime-countdown toggle | User | Sleep plan | `UserDefaults` `sleepTarget.v1`, `windDown.v1`, `bedtimeCountdown.enabled.v1` | Until changed | No | — | `AlarmEngine+Sleep.swift:18-51`; `BedtimeActivityController.swift:17-31` |
| **Live Activity** (bedtime countdown): bedtime, wake time, planned-sleep text "8 h" | Sleep plan | Lock Screen / Dynamic Island countdown | ActivityKit (system); `pushType: nil`, so no push token is ever created | iOS ends it within 8 h; WakeLock ends it at bedtime | No (visible on the Lock Screen) | Apple (system UI) | `Shared/BedtimeActivityAttributes.swift:10-24`; `WakeLock/Sleep/BedtimeActivityController.swift:65,77` |
| **Screen Time authorization** (`.individual`) | System sheet, opt-in | Bedtime app blocking | Held by iOS | Revocable in Settings › Screen Time | No | — | `BlockingManager.swift:39-48`; `SleepSettingsViews.swift:57` |
| **FamilyActivitySelection** (opaque application/category/web-domain **tokens**) | Apple's FamilyActivityPicker | What to shield | App Group `UserDefaults` `blocking.selection.v1` (JSON-encoded tokens) | Until the user changes it or deletes the app; **iOS voids the tokens when authorization is revoked** [DOC, see APPLICATION.md §1] | No | No one | `Shared/Blocking/BlockingShared.swift:26,44-51` |
| Blocking state: enabled, unlockedUntil (emergency), bedtime windows [start, end] for 7 days, 60-line ring log ("shield ON: 3 apps, 1 categories") | App / monitor extension | Enforce at window boundaries | App Group `UserDefaults` `blocking.*.v1` | Ring log capped at 60 lines; windows rewritten on each sync. The ring log is **not shown or exported** anywhere | No | No one | `BlockingShared.swift:25-31,35-38,53-64,85-92`; `WakeLockActivityMonitor/ActivityMonitor.swift:8-22` |
| DeviceActivity schedules (names like `wakelock.bed.w2-2230-0630`) | App | Run the monitor at boundaries | iOS DeviceActivity (system) | Stopped when blocking is off; removed with the app | No | Apple (system) | `BlockingManager.swift:64-101` |
| ManagedSettings shield (store `wakelock.bedtime`) | App / extension | Shield picked apps/sites | iOS (system) | Cleared at window end, on emergency unlock, or when authorization is revoked | No | — | `BlockingShared.swift:22-23,68-82` |
| **Desk Lock pairing**: Mac ID (random UUID), **Mac name** (the computer's name, e.g. "Alex's MacBook Pro"), **256-bit shared secret**, pairing date | QR code or `wakelock://pair?…` link shown by the Mac | Verify desk codes and LAN answers | iPhone **Keychain**, generic password, `kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly` | Until **Unpair** in WakeLock. **Keychain items may survive app deletion on iOS** [REPORTED behaviour; Apple doesn't guarantee either way]. ThisDeviceOnly items are never restored to another device | No | No one | `WakeLock/Desk/DeskStore.swift:5-34`; `Shared/Core/DeskLock.swift:92-123`; `DeskViews.swift:201` |
| Last-used desk-code step per Mac | Engine | Replay protection | `UserDefaults` `deskLastStep.v1` | Overwritten | No | — | `AlarmEngine+Desk.swift:133,149-157` |
| **Camera frames** (QR scan) | VisionKit `DataScannerViewController`, QR only | Scan the Mac's pairing or desk code | **Not stored.** Frames are processed by VisionKit; the app receives only the decoded QR string | — | No | — | `WakeLock/Desk/DeskViews.swift:120-140`; `Info.plist:28-29` |
| **LAN presence request** iPhone → Mac: nonce, Mac ID, timestamp, HMAC, and **up to 20 upcoming Desk Lock sessions (start, end, label)** | Engine | Ask the paired Mac whether the user is present; tell it when to show its code | Sent over TCP on the local network (Bonjour `_wakelockdesk._tcp`, `includePeerToPeer = false`) | Not stored on the iPhone | **Yes, to the user's own paired Mac on the same network.** **Authenticated (HMAC-SHA256) but NOT encrypted**: anyone capturing traffic on that network can read the session labels and times | The user's own Mac | `WakeLock/Desk/DeskLAN.swift:15-55`; `AlarmEngine+Desk.swift:55-62`; `Shared/Core/DeskLock.swift:176-216` |
| **LAN presence response** Mac → iPhone: Mac ID, present, **screen locked, idle seconds, seconds since "I'm at my desk"**, timestamp, HMAC | Mac (CoreGraphics session state and input-idle time; public APIs) | End a Desk Lock sequence | Not stored on the iPhone | — | Yes (same as above; same no-encryption caveat) | — | `DeskMac/DeskServer.swift:75-108`; `DeskMac/DeskState.swift:37-54`; `Shared/Core/DeskLock.swift:218-262` |
| **Mac companion** (WakeLock Desk, not sandboxed): identity (Mac ID + secret), received sessions, `desk.log` | Mac app | Desk codes, presence | `~/Library/Application Support/WakeLockDesk/identity.json` (**plaintext file, mode 0600, not Keychain**), `sessions.json`, `desk.log` | Sessions are pruned 5 min after they end. **`desk.log` has no size cap.** Moving the app to the Trash **does not delete this folder** | Pairing link can be copied to the clipboard (Universal Clipboard may sync it to the user's nearby Apple devices) | No one | `DeskMac/DeskState.swift:8-35,72,103,135-142,178-188`; `DeskMac/DeskMacViews.swift:119-120`; `DESK_LOCK.md:77` |

### 1.3 Planned (not in v1.2)

| Data | Branch | Purpose | Storage | Retention | Leaves device? | Evidence |
|---|---|---|---|---|---|---|
| **StoreKit transactions**: product ID, status, expiry, grace-period expiry, trial flag, willAutoRenew, renewal product, family-shared flag, revocation date | `feature/subscriptions` (`isEnabled = false`) | Decide access offline | `UserDefaults` `subs.facts.v1` (cache); `subs.exitOfferShown.v1` | Overwritten on refresh; removed when no entitlement | **No by WakeLock.** Payment happens in Apple's sheet; WakeLock never sees payment details. No server, no receipt upload, no `appAccountToken` | `feature/subscriptions:WakeLock/Store/SubscriptionStore.swift:7-8,45-48,59-72,159-166,195-250`; `Shared/Core/Subscription.swift:105-120` |
| Trial-ending local notification | same | 24 h before trial end | iOS notification centre | One pending | No | `SubscriptionStore.swift:290-311` |
| **Wrist-delivery confirmation**: confirmedAt, iOS version, app build, source (quickTest/onboardingTest/devHook) | `validation/alarm-engine` | Decide whether to warn and offer the audible fallback | `UserDefaults` `wrist.confirmation.v1` | **Treated as stale after 30 days** or after an iOS update; user can clear it | No | `validation/alarm-engine:Shared/Core/EngineValidation.swift:227-262`; `WakeLock/AlarmEngine.swift` (+`wristConfirmation`) |
| **Audible-fallback consent**: stored as each schedule's `alarmMode` / `escalateAfterMinutes` (no separate consent record yet); emergency scope preference `emergency.scope.v1` | same | DECISIONS #4, #11, #12 | `UserDefaults` (inside `schedules.v1`) | With the schedule | No | `EngineValidation.swift:20-45,171-220`; `docs/validation/ALARM_ENGINE_VALIDATION.md:42-47,85-96` |
| Focus / Creator commitments, presets, exceptions, evidence, shield-action taps | `strategy/lock-in` ARCHITECTURE | Day engine, Progress | JSON in the App Group container | Not specified yet; **set a cap before shipping** | No | `strategy/lock-in:docs/lock-in/ARCHITECTURE.md:281`; FEASIBILITY.md:464-466 ("metrics must come from our own events… never from exported Screen Time usage") |
| ShieldConfiguration / ShieldAction extensions | `poc/family-controls` | Branded shield, Emergency button | Read commitment names/times and write "emergency requested" + override records in the App Group | As above | No (the shield extensions are sandboxed) | `docs/validation/family-controls/BUNDLE_IDS.md` rows 3–4 |
| **Creator Browser**: one persistent `WKWebsiteDataStore(forIdentifier:)` per platform (cookies, site storage, cache set by Instagram/TikTok); WebKit file-upload picker (photos/camera/microphone); a route log of rule IDs only | `poc/creator-browser` (standalone PoC, unapproved, legal review pending) | Feed-free publishing on the platforms' own websites | WebKit's isolated data store; the route log is in memory and holds no URLs or content | Until "Sign out and delete website data" (`WKWebsiteDataStore.remove(forIdentifier:)`) or app deletion | **Yes: the web view's own traffic goes directly to Instagram/TikTok**, under their privacy policies. WakeLock never reads passwords, cookies, form fields or page content (no `evaluateJavaScript`; the one injected script reads only `location.pathname`) | `poc/creator-browser:poc/creator-browser/README.md` (Sessions, Privacy guarantees); `App/Sources/AppModel.swift:47-79`; `CreatorBrowserKit/.../RouteObserverScript.swift:7,49` |
| DeviceActivityReport (`.activityreport`) | none | No roadmap feature uses it (see APPLICATION.md §3) | — | — | Apple sandbox: "prevents your extension from making network requests or moving sensitive content outside the extension's address space" [DOC] | `strategy/lock-in:docs/lock-in/ROADMAP.md:130`; https://developer.apple.com/documentation/deviceactivity/deviceactivityreport |

### 1.4 Not present (checked)
- No location, contacts, photos library, microphone, calendars, reminders, motion or Bluetooth in v1.2. The Creator Browser PoC would add camera, microphone and photo usage strings for web uploads.
- No advertising identifier and no ATT prompt. No fingerprinting APIs. `UIDevice.systemVersion` and `isLowPowerModeEnabled` go only into the local log.
- No server, account, analytics, crash reporter, ads SDK or remote config. The only `https://` URLs are the Privacy and Support links, opened in Safari (`WakeLock/Views/DesignSystem.swift:1131-1132`; `SettingsView.swift:552-557`).
- No Watch app or WatchConnectivity. Apple Watch involvement is AlarmKit's own mirroring.
- No iCloud, CloudKit, iCloud key-value store or shared Keychain.
- Background: `BGAppRefreshTask` `wakelock.refresh` (re-arms alarms, no network) (`Info.plist:7-10`; `AlarmEngine.swift:1124-1131`).

---

## 2. Diagnostics log: exact contents

Written by `DiagnosticLog.log` from the app and the widget extension. Shared only from Settings › About › Troubleshooting log › Share (`SettingsView.swift:604`), and the screen says "It never leaves your iPhone unless you share it" (`:573`).

| Contains | Example (source) |
|---|---|
| App version and build, **iOS version**, schedule count, ledger size, Low Power Mode | `AlarmEngine.swift:202-203,224-225` |
| Alarm times and **schedule labels** | "End (…) Ending Mon 06:00 Gym …" (`AlarmEngine.swift:783`); RINGING/stopped lines (`:1030-1040`) |
| Permission state changes | `:215,484` |
| **Paired Mac names** and the first 8 characters of the Mac ID; desk-code verify/reject; emergency override | `AlarmEngine+Desk.swift:86,91,108,152,158,194,221` |
| Sleep target ("Sleep target → 8 hr"), wind-down reminder times, bedtime-countdown times | `AlarmEngine+Sleep.swift:53,83,155`; `BedtimeActivityController.swift:62-81` |
| Blocking events (authorization revoked, schedule errors, "EMERGENCY UNLOCK until …") | `BlockingManager.swift:35,96,128` |
| URL scheme and host opened (`wakelock://desk`), but **never the query**, so no secret or code | `AlarmEngine+Desk.swift:114` |

**Health data in the log: none.** `HealthSleep` never logs samples. `resolveBedtimes` and `recordBedtime` do not log outcomes or sleep-onset times. A grep of every `log(` call confirms this.

**Blocked app names in the log: none.** The app only ever holds opaque tokens.

The State section of the Troubleshooting screen (time zone, counts) is shown on screen but is **not** part of the shared file (`SettingsView.swift:577-588`).

---

## 3. Backups, deletion and user controls (as implemented)

| Control | Works today? | Evidence / note |
|---|---|---|
| Revoke Health | Yes: Settings › Health › Data Access & Devices › WakeLock, or the in-app toggle. WakeLock then treats no data as "not verified" | `HealthSleep.swift:4-6,30` |
| Revoke Screen Time | Yes: Settings › Screen Time › Apps With Screen Time Access, or Settings › Apps › WakeLock. WakeLock detects it and stops scheduling | `BlockingManager.swift:30-37` |
| Turn off blocking / emergency unlock | Yes (hold 3 s) | `SleepSettingsViews.swift:77`; `BlockingManager.swift:121-130` |
| Clear diagnostics log | Yes (app log only; the widget extension's copy has no UI) | `SettingsView.swift:605` |
| Unpair a Mac | Yes (swipe) | `DeskViews.swift:201` |
| Delete adherence / attendance history | **No in-app control**. Only by deleting the app | gap: recommendation R3 |
| Delete everything | Delete the app: removes the container, App Group, notifications, alarms and shields. **Keychain pairing may persist**, so unpair first. Mac: delete `~/Library/Application Support/WakeLockDesk` | §1.2 |
| Backups | Container and App Group data are included in the user's iCloud/Finder backup (encrypted iCloud backup; Finder backups encrypted if the user chooses). `ThisDeviceOnly` Keychain items don't move to another device. Health data is in Apple's Health store, not ours | iOS behaviour [DOC: general iOS backup behaviour, not app-specific] |

---

## 4. Discrepancies (ranked)

| # | Severity | Where | What is wrong | Fix |
|---|---|---|---|---|
| D1 | **Critical (blocks the FC request)** | `site/wakelock/privacy/index.html:8,30-49` (published at the Privacy URL the Family Controls reviewer will open) | Written for the RC. It says WakeLock "does not access … health data … or camera", lists only Alarms and Notifications, and says nothing about Screen Time, Apple Health, the local network, the Keychain, Live Activities, attendance history or the Mac companion. All of these are false or missing for v1.2 | Replaced on this branch (`site/wakelock/privacy/index.html`, `docs/privacy/PRIVACY_POLICY.md`). Owner approval and deploy needed |
| D2 | High | `docs/APP_REVIEW_SUBMISSION.md:88` ("The app makes no network connections"); `docs/COMPLIANCE_MATERIALS.md:21` ("The app does no networking") | False for v1.2: Desk Lock uses Bonjour + TCP on the local network | When v1.2 is submitted, say: "No internet connections. Desk Lock talks only to the user's own paired Mac on the local network." |
| D3 | High | `docs/validation/family-controls/APPLICATION.md` (before this commit) §3 and §4 | The Health paragraph said data "never leaves your device"; health-derived bedtime outcomes are stored in `attendance.json` and are part of device backups. The form copy described Flexible/Committed/Locked In and shield-based Emergency as if built; v1.2 has only bedtime blocking with no shield extensions. The `.activityreport` line described a feature no roadmap contains | Rewritten in this commit (planned vs built labelled; `.activityreport` excluded) |
| D4 | Medium | `attendance.json` | Health-derived sleep-onset times are kept for up to 400 records (more than a year of daily bedtimes) with no in-app delete. Not wrong, but it must be disclosed and is hard to control | Disclosed in the policy. R3: add Settings › Data › "Delete history" before v1.2 ships |
| D5 | Medium | Desk Lock LAN (`DeskLAN.swift`, `DeskServer.swift`) | HMAC-authenticated but **cleartext**: Desk Lock labels and times (iPhone → Mac) and screen-locked/idle state (Mac → iPhone) are readable by anyone sniffing the same Wi-Fi. Mac ID in Bonjour is a random UUID, not a name (good) | The policy says "authenticated, not encrypted". R4: encrypt each line with ChaChaPoly using a key derived from the pairing secret (HKDF), or use TLS-PSK. A one-day change, then recheck export compliance (still exempt: authentication/standard crypto) |
| D6 | Medium | `DeskStore.swift:5-34` | The Keychain pairing secret may outlive app deletion, so "delete the app to remove everything" is not strictly true | The policy tells users to unpair first. R5: on first launch, if no `onboarded` flag exists, wipe the `com.wakelock.desk.pairings` item (standard "fresh install" pattern) |
| D7 | Medium | Mac companion (`DeskState.swift:178-188`) | `desk.log` grows without limit; secret stored in a 0600 file rather than the Keychain; data not removed when the app is trashed; not mentioned in any policy | Disclosed in the policy. R6: cap `desk.log` like the iPhone log; add "Reset and remove data" to the Mac menu |
| D8 | Medium | Diagnostics log | It contains schedule labels and **Mac names (often the owner's first name)**. The policy only said "optional troubleshooting log". The widget extension writes its own 2 MB log that can't be viewed, cleared or shared | Policy now lists the contents. R7: optionally redact Mac names to "Mac 1a2b" in log lines |
| D9 | Low | Policy "Children" section | Said "not directed at children under 13". Owner positioning is adults (17+) | Rewritten: intended for adults, not directed at children |
| D10 | Low | Policy contact | Used `wakelock@ikarus.online`, a mailbox `site/README.md` says may not exist yet | Replaced by the `[support email]` placeholder (instruction: no personal email). Owner fills it in before deploy |
| D11 | Low (4.10 risk, design not code) | Figma onboarding paywall PW-A/PW-B, flagged in `strategy/lock-in:docs/lock-in/REVIEW.md:27,37` | Paywall row "Eliminate distractions · Social and video locked during Deep Work", right after a screen saying blocking is off; Welcome "Locks remove distractions before they start". Combined with DECISIONS #2 (no free tier), the paywall reads as selling Screen Time blocking. **Code copy is clean**: `feature/subscriptions:Shared/Core/Subscription.swift:317-362` and the cancelled `design/signature-store:WakeLock/Store/PaywallView.swift:64-76,313-319` mention only alarms, trial and price | See APPLICATION.md §2.3 for safe paywall wording |
| D12 | Low | `PrivacyInfo.xcprivacy` (all four) | **Accurate for v1.2.** Reason codes match the code: app CA92.1 + 1C8F.1 (UserDefaults, App Group) and C617.1 (`attributesOfItem` in `DiagnosticLog.swift:31`); widget C617.1; monitor 1C8F.1; Mac none. Collected data types are empty, which is correct because nothing leaves the device to us. No other required-reason API is used: no boot time, disk space or active keyboards. `CGEventSource.secondsSinceLastEventType` on the Mac is not on Apple's list | No change to production manifests. Templates for the future shield extensions are in `docs/privacy/APP_STORE_PRIVACY.md` §3 |
| D13 | Low | App Store privacy label "Data Not Collected" (`docs/COMPLIANCE_MATERIALS.md:23-24`, `APP_REVIEW.md:208`) | **Still correct for v1.2 and for subscriptions**: nothing is transmitted off the device in a way the developer can access. One caveat: if support routinely asks users to e-mail the diagnostics log, that is a judgement call (see APP_STORE_PRIVACY.md §1) | Keep "Data Not Collected"; re-check when a server, the Creator Browser or remote rule updates arrive |
| D14 | Info | Purpose strings (`Info.plist:22-33`) | Accurate: the Health string says read-only and "never writes"; there's no `NSHealthUpdateUsageDescription`, correct because nothing is written. Camera, local network and AlarmKit are accurate | — |
| D15 | Info | Mac pairing link on the clipboard (`DeskMacViews.swift:119-120`) | The 256-bit secret goes on the general pasteboard and may reach other devices via Universal Clipboard | R8: mark the item `org.nspasteboard.ConcealedType` and clear it after 60 s, or show the QR only |

### Recommendations (code, none done here: production targets are untouched)
- **R1:** deploy the new policy (owner).
- **R2:** fix the two "no network" sentences (D2) when preparing the v1.2 submission.
- **R3:** in-app "Delete history" (attendance) and "Delete all WakeLock data".
- **R4:** encrypt Desk Lock LAN lines.
- **R5:** clear stale Keychain pairings on a fresh install.
- **R6:** cap and allow wiping the Mac's data.
- **R7:** redact Mac names in the log.
- **R8:** concealed or expiring pasteboard for the pairing link.
- **R9:** before Focus/Creator ship, set a retention cap for commitment evidence (suggest the same 400 records or 12 months).
