# Family Controls: bundle IDs, current vs needed

Status: revised 4 Dec 2026. Branch `validation/family-controls`. Nothing has been registered or requested. The owner does both (see APPLICATION.md §5–§6).

**Request set: 4 bundle IDs** (#1–#4). #5 `.activityreport` is **not requested** (APPLICATION.md §2.4, DECISIONS #13: no planned feature uses it).

## The naming scheme
- Root: `WAKELOCK_BUNDLE_ID = com.wakelock.app74fca0` (`Config/Signing.xcconfig`; the subscriptions branch uses the same value). Team `U3SZLD2NU2`.
- Extensions: `$(WAKELOCK_BUNDLE_ID).<lowercase role>`, as in the existing `.activitymonitor` and `.widget`.
- Apple requires an extension's bundle ID to begin with its containing app's bundle ID, so every new ID below follows that rule.
- App Group: `group.com.wakelock.app74fca0` (`Config/*.entitlements`).

## Production targets

| # | Target | Bundle ID | Exists in `WakeLock.xcodeproj`? | Uses FamilyControls? | Family Controls (Distribution) needed? | Today |
|---|---|---|---|---|---|---|
| 1 | WakeLock (app) | `com.wakelock.app74fca0` | Yes | Yes: `BlockingManager` (authorization, picker, DeviceActivityCenter) | **Yes** | Development entitlement only, and **off by default**: `WAKELOCK_APP_ENTITLEMENTS` is commented out in `Signing.xcconfig` |
| 2 | WakeLockActivityMonitor (DeviceActivityMonitor) | `com.wakelock.app74fca0.activitymonitor` | Yes | Yes: applies and clears shields at boundaries | **Yes** | Development only, off by default (`WAKELOCK_MONITOR_ENTITLEMENTS`) |
| 3 | ShieldConfiguration extension | `com.wakelock.app74fca0.shieldconfig` (proposed) | **No**: proved in the PoC first (`poc/family-controls/ShieldConfig`) | Yes: branded shield ("You chose something more important.") | **Yes** | Not registered |
| 4 | ShieldAction extension | `com.wakelock.app74fca0.shieldaction` (proposed) | **No**: PoC first (`poc/family-controls/ShieldAction`) | Yes: shield buttons, Emergency path | **Yes** | Not registered |
| 5 | DeviceActivityReport extension | `com.wakelock.app74fca0.activityreport` (reserved name only) | No | No planned feature uses it. The Progress screen is built from WakeLock's own records; ROADMAP:130 lists Screen Time usage figures as "Never" | **No, not now.** Request separately if a roadmap item ever needs it | Don't register |
| 6 | WakeLockWidget | `com.wakelock.app74fca0.widget` | Yes | **No** (WidgetKit/ActivityKit only) | **No** | Needs only the App Group if it ever reads blocking state |
| — | DeskMac (macOS) | separate project | — | No: Screen Time APIs are iOS/visionOS only for this use | No | — |

**Capabilities per App ID** (Certificates, Identifiers & Profiles → Identifiers → the ID → Capabilities):

| App ID | Family Controls | App Groups (`group.com.wakelock.app74fca0`) | HealthKit | Other |
|---|---|---|---|---|
| `com.wakelock.app74fca0` | ✓ | ✓ | ✓ (Health bedtime verification, `Config/WakeLock.entitlements`) | In-App Purchase (when subscriptions ship). AlarmKit needs no portal capability |
| `.activitymonitor` | ✓ | ✓ | — | — |
| `.shieldconfig` | ✓ | ✓ (reads commitment names and times for the subtitle) | — | — |
| `.shieldaction` | ✓ | ✓ (writes "emergency requested" and override records) | — | — |
| `.widget` | — | ✓ (already in the plan for Live Activity and widget state) | — | — |

## Why #5 is not requested (changed 4 Dec 2026)
- The earlier draft suggested requesting it pre-emptively, because a later extension request may be awkward if the form has become account-level (https://developer.apple.com/forums/thread/824845) [REPORTED].
- DECISIONS #13 sets the test: include it "if it supports planned functionality". No roadmap item uses a DeviceActivityReport:
  - Progress uses WakeLock's own events (`strategy/lock-in:docs/lock-in/FEASIBILITY.md:464-466`);
  - Screen Time usage figures in metrics are "Never" (`ROADMAP.md:130`).
- Asking for a usage-reading extension would also contradict the "we don't request usage data" answer in the same request.
- If a sandboxed usage card is added to the roadmap later, register `.activityreport` then and file one more request with the same App Apple ID. APPLICATION.md §2.4 has the wording.

## Will approval be per bundle ID or per team?
The evidence conflicts. Treat it as per bundle ID and check each identifier after approval.
- **Apple documentation:** "If your app includes a Screen Time API app extension such as Device Activity Monitor, Device Activity Report, Shield Action, or Shield Configuration, submit the same request for the extension." Apple adds the entitlement "to your developer account using managed capabilities" (https://developer.apple.com/documentation/familycontrols/requesting-the-family-controls-entitlement) [DOC].
- **DTS (Quinn, Mar 2026):** submit "once for the app and again for all the app extensions that use the Family Controls capability". The form has **App Apple ID** and **Bundle ID** fields. Use the same App Apple ID each time and change only the Bundle ID (https://developer.apple.com/forums/thread/817620) [DTS].
- **Later forum replies:** if approved, "the entitlement is scoped to your team… you no longer need to submit a request for individual bundle IDs" (search extracts of https://developer.apple.com/forums/thread/828085 and /825453; the pages returned HTTP 429 to us, so this is **unverified**) [REPORTED].
- **Counter-reports:** distribution granted to the main ID but not the extensions (thread title only, not opened: https://developer.apple.com/forums/thread/774455), and extensions "approved" without the capability appearing (https://developer.apple.com/forums/thread/824192, Apr 2026; DTS asked a follow-up question) [REPORTED].
- **The help page's own wording** covers both cases: the Capabilities tab "will include managed capabilities that have been approved for your App ID **or team**" (https://developer.apple.com/help/account/capabilities/capability-requests/) [DOC].

## PoC bundle IDs (development only; never request distribution)

| Target | Bundle ID | Notes |
|---|---|---|
| FCPoC (debug app) | `com.wakelock.fcpoc74fca0` | Deliberately **not** under `com.wakelock.app74fca0`, so installing the PoC doesn't create or change any of WakeLock's App IDs |
| FCPoCMonitor | `com.wakelock.fcpoc74fca0.monitor` | DeviceActivityMonitor |
| FCPoCShieldConfig | `com.wakelock.fcpoc74fca0.shieldconfig` | ShieldConfiguration |
| FCPoCShieldAction | `com.wakelock.fcpoc74fca0.shieldaction` | ShieldAction |
| App Group | `group.com.wakelock.fcpoc74fca0` | Separate from WakeLock's group |

Xcode automatic signing creates these explicit App IDs with Family Controls (Development) and App Groups on the first Run. That is free and needs no approval on a paid team. Personal (free) teams are refused (https://developer.apple.com/forums/thread/852204, cited in BLOCKING.md) [REPORTED]. Delete them later in Identifiers if wanted.

## When production targets #3 and #4 are added to `WakeLock.xcodeproj`
- Add them with an idempotent xcodeproj-gem script, following `scripts/add_home_v12_to_project.rb`: new `app_extension` targets, the embed phase, and `PRODUCT_BUNDLE_IDENTIFIER = $(WAKELOCK_BUNDLE_ID).shieldconfig` / `.shieldaction`.
- Each needs an entitlements file like `Config/ActivityMonitor.entitlements` (family-controls + the App Group) and its own `PrivacyInfo.xcprivacy`.
- Not done on this branch: the brief says no production changes before the PoC passes on a device.
- A name change (LOCK IN) does **not** require new bundle IDs. Keep them (DECISIONS #10). See APPLICATION.md §8.
