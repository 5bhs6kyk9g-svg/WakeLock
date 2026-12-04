# App Store Connect privacy answers and privacy-manifest notes

Derived from [DATA_AUDIT.md](DATA_AUDIT.md). Covers v1.2 (capability build), with notes for planned features. 4 Dec 2026. Nothing has been entered in App Store Connect.

## 1. App Privacy questionnaire (App Store Connect › the app › App Privacy)

Apple's definitions (https://developer.apple.com/app-store/app-privacy-details/, fetched 4 Dec 2026) [DOC]:
- "'Collect' refers to transmitting data off the device in a way that allows you and/or your third-party partners to access it for a period longer than what is necessary to service the transmitted request in real time."
- "Data that is processed only on device is not 'collected' and does not need to be disclosed."
- "You are not responsible for disclosing data collected by Apple."
- Payment info entered outside your app that the developer never accesses "is not collected".

| Step | Answer | Why (audit ref) |
|---|---|---|
| Privacy Policy URL | `https://ikarus.online/wakelock/privacy/`. Deploy the new policy first | D1 |
| Privacy Choices URL (optional) | Leave empty | No account or server-side choices exist |
| "Do you or your third-party partners collect data from this app?" | **No, we do not collect data from this app** | No server, SDK, analytics or crash reporter (§1.4) |
| Resulting label | **Data Not Collected** | — |

**Each category checked against "collect":**

| Category | Accessed on device? | Collected? | Reason |
|---|---|---|---|
| Health (HealthKit sleep) | Yes, read | **No** | Processed and stored only on the device (§1.2) |
| Fitness | No | No | — |
| Purchases (subscriptions) | StoreKit status on device | **No** | No server and no receipt upload. Apple's sales reports are Apple's collection |
| Financial / payment info | No | No | Apple's payment sheet |
| Location, contacts, user content, photos, audio | No in v1.2 | No | Creator Browser web uploads go to the platform, not to us; re-check then |
| Identifiers (user ID, device ID) | No | No | Desk Mac ID is a random UUID that never leaves the user's devices |
| Usage data (product interaction) | Attendance history on device | **No** | On-device only |
| Diagnostics | Log on device | **No (judgement)** | It leaves only when the user shares it to a destination they pick. If the owner's support process routinely asks users to e-mail logs to the developer, Apple's optional-disclosure test is **not** fully met (it requires the user's name to be shown "in the submission form"). The conservative alternative is to declare **Diagnostics › Other Diagnostic Data · App Functionality · Not linked to the user · Not used for tracking**. Recommendation: keep "Data Not Collected" while log sharing is rare and user-initiated; switch if support starts requesting logs as standard practice [interpretation, UNVERIFIED with Apple] |
| Other data (Screen Time) | Opaque tokens only | No | Apple doesn't give the app usage data; tokens stay in the App Group |
| Tracking (ATT) | — | **No tracking** | No IDFA, no data broker, no third-party ad SDK |

**Re-answer the questionnaire when any of these ship:**
- Creator Browser (check whether any WakeLock code sends anything off-device; the platforms' own collection is theirs, but App Review may ask);
- remote rule updates (a static file fetch with no identifiers is not collection, but document it);
- any backend, analytics, crash reporter or attribution SDK.

### Age rating (App Store Connect › App Information › Age Rating)
- Apple's 2025 questionnaire includes questions about in-app controls such as **parental controls** [UNVERIFIED: exact field wording; check the live form].
- Answer **No** to parental controls: WakeLock is self-restriction with `.individual` authorization, with no parent, guardian or child role.
- The age rating comes from the content answers (likely the lowest tier). "Intended for adults (17+)" is positioning in the description and policy, not a rating.
- If the owner wants the store rating itself to be 18+, that is a separate choice. It narrows distribution and isn't needed for Family Controls.

## 2. PrivacyInfo.xcprivacy: verdict for current targets

**No change needed** (DATA_AUDIT D12). Reason codes were checked against Apple's reason list (https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacyaccessedapitypes/nsprivacyaccessedapitypereasons, fetched 4 Dec 2026) [DOC]:

| Target | Declared | Code evidence | OK? |
|---|---|---|---|
| WakeLock app | UserDefaults **CA92.1** ("only accessible to the app itself") + **1C8F.1** ("same App Group"); FileTimestamp **C617.1** ("files inside the app container, app group container…") | `UserDefaults.standard` throughout; App Group suite `BlockingShared.swift:15-17`; `attributesOfItem` `DiagnosticLog.swift:31` | ✓ |
| WakeLockWidget | FileTimestamp C617.1 | `DiagnosticLog.swift` is compiled into the widget (project target membership) | ✓ (no UserDefaults in widget sources) |
| WakeLockActivityMonitor | UserDefaults 1C8F.1 | `BlockingShared` App Group defaults | ✓ |
| DeskMac | none | No UserDefaults, no file-timestamp APIs (`FileManager.setAttributes` for permissions only); `CGEventSource.secondsSinceLastEventType` is not a required-reason API | ✓ (macOS outside the App Store isn't subject to the upload check anyway) |

`NSPrivacyCollectedDataTypes` is empty in all four, and `NSPrivacyTracking` is false. Both are consistent with §1.

### Planned targets: manifests to add with them (doc patch, not applied)

For `ShieldConfig`, `ShieldAction` (and `.activityreport` only if it is ever built), each reading or writing App Group defaults:

```diff
+++ WakeLockShieldConfig/PrivacyInfo.xcprivacy   (new file, same for WakeLockShieldAction)
+<?xml version="1.0" encoding="UTF-8"?>
+<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
+<plist version="1.0">
+<dict>
+	<key>NSPrivacyTracking</key>
+	<false/>
+	<key>NSPrivacyTrackingDomains</key>
+	<array/>
+	<key>NSPrivacyCollectedDataTypes</key>
+	<array/>
+	<key>NSPrivacyAccessedAPITypes</key>
+	<array>
+		<dict>
+			<key>NSPrivacyAccessedAPIType</key>
+			<string>NSPrivacyAccessedAPICategoryUserDefaults</string>
+			<key>NSPrivacyAccessedAPITypeReasons</key>
+			<array>
+				<string>1C8F.1</string>
+			</array>
+		</dict>
+	</array>
+</dict>
+</plist>
```

- If commitments move to a JSON file in the App Group (ARCHITECTURE §281) and an extension reads file size or dates, add `NSPrivacyAccessedAPICategoryFileTimestamp` / `C617.1` to that extension.
- If the widget starts reading App Group defaults (BUNDLE_IDS.md row 6), add UserDefaults `1C8F.1` to the widget manifest.
- Subscriptions (`feature/subscriptions`) use `UserDefaults.standard` only, which the app's existing `CA92.1` already covers. No change.

### Info.plist changes when features ship (not applied)
- **Creator Browser:** `NSCameraUsageDescription` (already present; reword to cover web uploads), `NSMicrophoneUsageDescription`, `NSPhotoLibraryUsageDescription`, each scoped to "when you upload a post on the website you opened".
- **No other new keys** for Focus Lock, Creator Windows or the shield extensions. Shield extensions need their own `Info.plist` with `NSExtensionPointIdentifier` `com.apple.ManagedSettingsUI.shield-configuration-service` / `com.apple.ManagedSettings.shield-action-service` [DOC names as used in `poc/family-controls`; confirm on first compile].
