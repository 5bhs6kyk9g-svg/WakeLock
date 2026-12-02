# WakeLock compliance materials (prepared for App Store Connect)

Both privacy manifests are now on `design/signature` (app and widget). Build in Xcode and check both targets bundle `PrivacyInfo.xcprivacy`. The final, copy-paste review notes are in `APP_REVIEW_SUBMISSION.md`; the drafts below are kept for history.

## 1. Privacy manifests (added)
| Target | File | Declares |
|---|---|---|
| WakeLock (app) | `WakeLock/PrivacyInfo.xcprivacy` | No tracking, no tracking domains, no collected data. **UserDefaults** reason `CA92.1` (the app's own data). **File timestamp** reason `C617.1` (files inside the app container). |
| WakeLockWidget | `WakeLockWidget/PrivacyInfo.xcprivacy` | No tracking, no collected data. **File timestamp** reason `C617.1`. |

Why each API category applies:
- `UserDefaults.standard` in `WakeLock/AlarmEngine.swift` stores schedules, settings and the alarm ledger. Apple's required-reason list covers it.
- `FileManager.attributesOfItem(atPath:)` in `Shared/DiagnosticLog.swift` reads the diagnostics log size. Its result includes file dates, and it is built on `stat`, which Apple's file-timestamp list does name. Whether `attributesOfItem` itself is listed is unconfirmed, so it's declared conservatively: over-declaring is harmless, and under-declaring blocks upload. Alternatively, replace that call with `FileHandle.seekToEnd()` to get the size and remove the declaration. `DiagnosticLog.swift` is compiled into both targets, so both declare it.
- `ProcessInfo.isLowPowerModeEnabled` is not a required-reason API.
- No system-boot-time, disk-space or active-keyboard APIs are used. Searched with `grep`. Re-check after any code change.

Third-party SDKs: none, so no SDK manifests are needed.
Source: https://developer.apple.com/documentation/bundleresources/privacy-manifest-files/describing-use-of-required-reason-api

## 2. Export compliance (added)
`ITSAppUsesNonExemptEncryption = NO` in `WakeLock/Info.plist`. The app does no networking and uses no custom encryption (a `grep` for URLSession, URLRequest and Network found nothing). This skips the export-compliance question on every upload.

## 3. App Privacy "nutrition label" answers
- **Data collection: "No, we do not collect data from this app."**
- Rationale:
  - Alarms, settings and the diagnostics log never leave the device.
  - The Share button on the diagnostics log is a user-initiated share-sheet export, which isn't collection by the developer.
  - There's no analytics, crash SDK or account.
- If analytics or crash reporting (even TestFlight-style) is ever added, revisit this.

## 4. Privacy policy (required URL; draft text)
Publish this at a public URL, e.g. a GitHub Pages page or a simple site.

> **WakeLock Privacy Policy**. Last updated: [date]
> WakeLock does not collect, store on our servers, share or sell any personal information. We have no servers.
> **On your device:** your alarm times, schedules and settings, and an optional diagnostics log, are stored only on your iPhone and are deleted when you delete the app.
> **Permissions:** WakeLock asks for permission to schedule Alarms (to wake you) and optionally Notifications (to remind you if tomorrow's alarm isn't fully set). It does not access your location, contacts, health data, microphone or camera.
> **Diagnostics:** if you choose to share the diagnostics log, it is sent only where you send it with the iOS share sheet.
> **Children:** WakeLock is not directed at children under 13.
> **Contact:** [support email]

## 5. Support URL (required; draft)
A page with:
- a short FAQ: "Why does my Watch keep vibrating?", "How do I stop it in an emergency?" (gear → Emergency disarm; if WakeLock won't open, turn off Alarms for WakeLock in iOS Settings or delete the app), and "It didn't vibrate my Watch" (Silent Mode, wrist detection, pairing)
- a contact email

## 6. App Review notes (draft; refine after ALARMKIT_COMPLIANCE.md)
> WakeLock is a silent alarm for people who share a bed. At the user's wake time it schedules a short sequence of silent AlarmKit alerts, so a paired Apple Watch vibrates without waking a partner. Stopping an individual alert stops only that alert; the sequence ends when the user opens WakeLock on their iPhone and taps I'M UP.
> **To test quickly:** open WakeLock → gear → Test alarm. Alerts begin in about 15 seconds. Then slide to end (or tap I'M UP).
> **To stop everything at any time:** gear → Emergency disarm (hold 3 seconds). If WakeLock won't open, turn off Alarms for WakeLock in iOS Settings or delete the app.
> A video of the Watch behaviour: [link].
> No account is required. No data is collected.

## 7. Other submission checklist items
- [ ] **Remove the developer-only sound variants.** Ship only the chosen silent file; drop the noise, sub-bass and dither variants and the WAV duplicate, and remove the picker from Settings. This changes Settings UI, so it's pending design approval. It doesn't affect the mechanism as long as `silence.caf` remains the default. Verify which file is the default in `SoundOption.swift`.
- [ ] **Hide diagnostics from casual users** (e.g. behind About), or keep them but label them plainly. Raw logs can read as unfinished (Guideline 2.1).
- [ ] **Age rating:** 4+.
- [ ] **Category:** Utilities, or Health & Fitness, or Lifestyle. Utilities is recommended.
- [ ] **Screenshot 02 in Figma:** replace it with a real capture (see `DESIGN.md`).
- [ ] **Copy:** avoid "can't stop", "guaranteed" and "never miss" (Guideline 2.3.1).
- [ ] **Minimum OS:** consider iOS 26.1 (the custom-sound fix; see `APP_REVIEW.md`).
