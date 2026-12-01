# WakeLock: App Store Review compliance report

- **Scope:** WakeLock v1.0 (iOS 26 AlarmKit app, iPhone only, plus a Live Activity widget extension).
- **Date of research:** 1 Dec 2026.
- **Code read:** `README.md`, `RELIABILITY.md`, `WakeLock/AlarmEngine.swift`, `WakeLock/SoundOption.swift`, `WakeLock/Info.plist`, `Shared/StopWakeAlarmIntent.swift`, `Shared/DiagnosticLog.swift`, `Shared/Core/WakeModels.swift`, `WakeLock/Views/*.swift`, `WakeLockWidget/*`, `WakeLock.xcodeproj/project.pbxproj`.

**Nothing here predicts Apple's decision.** App Review is done by people, and outcomes vary by reviewer. Likelihoods below are judgement calls, not forecasts.

## Evidence labels

| Label | Meaning |
|---|---|
| **[DOC]** | Apple text: Review Guidelines, developer docs, WWDC, HIG, or an Apple DTS engineer's forum reply. Quoted or paraphrased closely. |
| **[CODE]** | Read directly from this repository. |
| **[REPORTED]** | Third-party developers. Anecdotal. |
| **[INFERENCE]** | My reasoning. Not stated by Apple. |

## Correction to the brief: the app *does* use background execution

The brief says WakeLock has no background execution. The code says otherwise **[CODE]**:

- `Info.plist` declares `UIBackgroundModes = [fetch]` and `BGTaskSchedulerPermittedIdentifiers = [wakelock.refresh]`.
- `AlarmEngine.submitBackgroundRefresh()` submits a `BGAppRefreshTaskRequest` every 3 h or more, and `WakeLockApp` handles it with `.backgroundTask(.appRefresh(...))`.
- `AlarmEngine.apply()` wraps arming in `UIApplication.beginBackgroundTask` (finite task completion).

What is true is that **nothing runs at wake-up time**, and there is **no `audio` background mode**. That is the part that matters most for review (see area 4).

---

## Risk summary

| # | Area | Likelihood | Main guidelines |
|---|---|---|---|
| 9 | Privacy manifest missing | **High** (upload is blocked, not just reviewed) | 5.1.1, ASC required-reason policy |
| 2 | ~360 alarms per morning, up to 5,040 | **Med** | 2.5.1, 2.4.2 |
| 6 / 15a | System Stop deliberately made ineffective; escape path | **Med** | 2.5.9, 1.x user safety (inference) |
| 15b | Reviewer can't experience the core feature (no Watch, iPad) | **Med** | 2.1, 2.3.1(a), 4.2 |
| 10 | "Can't snooze / can't stop" claims | **Med** if used, Low if not | 2.3.1, 2.3.7 |
| 15c | Experimental and personal UI text (sound variants, "your iPhone") | **Low–Med** | 2.2, 2.1, 2.3 |
| 13 | Deprecated `stopButton` initializer, 26.0 deployment target | **Low–Med** | 2.5.1 |
| 3 | Silent audio files as alarm sounds | **Low–Med** | 2.5.1, 2.1 |
| 7 | Battery during a 30-min sequence | **Low–Med** | 2.4.2 |
| 5 | Permission prompts and purpose strings | **Low** | 5.1.1(ii), 5.1.1(iv), 4.5.4 |
| 1 | AlarmKit purpose (wake-up alarm) | **Low** | 2.5.1 |
| 4 | Background execution | **Low** | 2.5.4 |
| 11 | 4.2 minimum functionality / 4.3 spam | **Low** | 4.2, 4.3(b) |
| 12 | Live Activity widget | **Low** | 4.5.3, HIG |
| 8 | Accessibility | **Low** (review risk); real usability gaps | HIG; ASC Accessibility Nutrition Labels |
| 14 | Screenshots and metadata | **Low** if done right | 2.3.3, 2.3.7 |

---

## 1. AlarmKit usage and intended purpose

- **Likelihood:** Low.
- **Guidelines:** 2.5.1 ("Apps should use APIs and frameworks for their intended purposes and indicate that integration in their app description").
- **Evidence:**
  - **[DOC]** WWDC25 session 230: "Alarms are a great fit for … recurring alerts with a schedule, like a wake-up alarm. They are not a replacement for other prominent notifications, like critical alerts or time-sensitive notifications." https://developer.apple.com/videos/play/wwdc2025/230/
  - **[DOC]** AlarmKit overview: "Schedule prominent alarms and countdowns to help people manage their time." https://developer.apple.com/documentation/alarmkit
  - **[CODE]** WakeLock is a user-scheduled wake-up alarm. That is the canonical use case.
- **Inference:** The *purpose* fits. The risk is in the *method* (area 2), not the purpose.
- **Compliant solution:** Say "Uses iOS AlarmKit alarms" in the App Store description, as 2.5.1 asks. Explain the mechanism in the Review Notes.

## 2. Scheduling hundreds of alarms

- **Likelihood:** Med.
- **Guidelines:** 2.5.1 (intended purpose), 2.4.2 ("unnecessary strain on device resources").
- **Evidence:**
  - **[DOC]** AlarmKit FAQ Q1: "There is no set number as a limit, but this does not mean you can schedule a limitless number of alarms. Depending on device state, available resources, etc., the device may impose a limit… you will receive the maximumLimitReached error." https://developer.apple.com/forums/thread/797158
  - **[DOC]** Apple DTS (Albert, WWDR), thread 852856: "If you attempt a best-effort approach by preregistering multiple sibling alarms, like scheduling occurrences at 10-minute intervals to simulate an auto-snooze you may encounter significant execution constraints as I don't think that was the intended designed for the API." The same reply also says: "the system expects explicit user interaction to dismiss an actively ringing alarm." https://developer.apple.com/forums/thread/852856
  - **[REPORTED]** Thread 825427: a "fan-out" of `.fixed` alarms over ~50 min fired 20 s to 4+ min late, or bunched, on a locked device. No Apple answer. https://developer.apple.com/forums/thread/825427
  - **[REPORTED]** Thread 845563: overlapping alerting alarms silence each other. No Apple answer. https://developer.apple.com/forums/thread/845563
  - **[CODE]** Default is 360 alarms per morning × 3 mornings = 1,080. Settings allow up to 720 per morning (`maxAlarmsPerSequence`) × 7 mornings = **5,040**. `maximumLimitReached` is handled gracefully (learned limit, partial roll-back).
- **Inference:**
  - DTS described WakeLock's exact pattern (preregistered sibling alarms) as not the intended design, at intervals 120× sparser than WakeLock's.
  - A reviewer won't read the code. They *will* see a lock screen alert titled "WakeLock 1/360". Whether that draws a 2.5.1 objection depends on the reviewer.
  - No public rejection for this pattern was found, and no approval either.
  - No API offers "repeat until dismissed in the app", so this risk can be reduced and disclosed but not removed.
- **Compliant solution (keeps silent, recurring until I'M UP):**
  1. **Lower the ceiling.** Cap total armed alarms (for example ≤ 1,000) and remove the 720 × 7 combination. Default `armAhead` to 1 or 2.
  2. Consider a **less dense default** (for example 10 s × 20 min = 120), with 5 s as an opt-in "continuous" setting. Only do this if the Watch still stacks at that density (needs a device test).
  3. Keep the `maximumLimitReached` handling, and never retry in a loop.
  4. In the Review Notes, state plainly: "Each wake-up is N one-shot AlarmKit alarms at fixed times, because AlarmKit repeat schedules have minute resolution. All are scheduled while the app is open; nothing runs in the background at wake time."

## 3. Silent audio files as alarm sounds

- **Likelihood:** Low–Med.
- **Guidelines:** 2.5.1 (intended use), 2.1 (works as described).
- **Evidence:**
  - **[DOC]** WWDC25 230: a custom sound is supported; the file "should be either in your app's main bundle or Library/Sounds folder". No rule about content or loudness.
  - **[DOC]** Apple DTS, thread 824460: haptics are "tightly coupled with the system sound behavior … there is no hidden workaround to disable them." No vibration-only API exists. https://developer.apple.com/forums/thread/824460
  - **[DOC]** Apple engineer, thread 802620: custom sounds on iOS 26.0 played a system error tone. "There is a known issue which is being fixed in iOS 26.1". https://developer.apple.com/forums/thread/802620
  - **[REPORTED]** Thread 836432: `.named("x")` without the extension fell back to the **default (loud)** sound on 26.5, but `.named("x.caf")` worked. That app's file is named `lifeloop_alarm_silent.caf`, which suggests other apps also use near-silent sounds. https://developer.apple.com/forums/thread/836432
  - **[CODE]** `SoundOption.alertSound` uses `.named(rawValue)` *with* the extension. This is good. `IPHONEOS_DEPLOYMENT_TARGET = 26.0`.
- **Inference:**
  - No guideline bans silent sounds. The review risk is that a reviewer **hears nothing and sees nothing useful** (no Watch, or haptics off) and files it as 2.1 "doesn't work".
  - The user-safety risk is the opposite: on iOS 26.0, a custom sound may play an audible error tone.
- **Compliant solution:**
  - Raise the minimum to **iOS 26.1**.
  - Ship only `silence.caf` (device-verified). Remove `noise_-60dBFS`, `subbass_30Hz_-30dBFS`, dither and WAV variants, which are untested and labelled "near-silent".
  - In onboarding, tell users to keep *Haptics* on (Settings → Sounds & Haptics).

## 4. Background execution

- **Likelihood:** Low.
- **Guidelines:** 2.5.4 ("Multitasking apps may only use background services for their intended purposes: VoIP, audio playback, location, task completion, local notifications, etc.").
- **Evidence:**
  - **[CODE]** `fetch` mode plus `BGAppRefreshTask` (tops up the alarm horizon) and `beginBackgroundTask` (finishes arming). No `audio`, `location` or VoIP.
  - **[REPORTED]** Most known alarm-app rejections under 2.5.4 involve the `audio` background mode used to keep the app alive. Summary of search results: https://github.com/gdelataillade/alarm/discussions/87
- **Inference:** Using app refresh for a rolling schedule is the intended use. Nothing executes at wake time. This is low risk.
- **Compliant solution:** One line in the Review Notes: "Background App Refresh is used only to top up future mornings. The app does not run in the background when alarms fire."

## 5. Permission prompts and purpose strings

- **Likelihood:** Low.
- **Guidelines:** 5.1.1(ii) ("Ensure your purpose strings clearly and completely describe your use"), 5.1.1(iv) (don't trick or force consent), 4.5.4 / 5.1.2(i) (notifications must not be required).
- **Evidence:**
  - **[DOC]** WWDC25 230: add `NSAlarmKitUsageDescription` "explaining the use case… If denied, it's important to make it clear in your app's interface that the alarm will not be scheduled."
  - **[CODE]**
    - The purpose string is: "WakeLock schedules silent wake-up alarms that keep coming until you end them on this iPhone." It is clear and accurate.
    - Authorization is requested on the first reconcile once a schedule exists, or from an "Allow Alarms" button.
    - The notification request (`.alert, .badge`) comes only after saving an alarm.
    - Denial shows red warnings. Notifications are optional.
  - **[REPORTED]** One AlarmKit app was rejected under 5.1.1(iv) because its *pre-permission* screen button said "Allow". Source is a search-result summary of a third-party blog that could not be opened from this environment.
- **Inference:**
  - In-app "Allow Alarms" fires the system prompt directly, with no custom pre-prompt, so the reported issue probably doesn't apply. Renaming it removes the doubt.
  - `.badge` is requested but never used.
- **Compliant solution:**
  - Rename the button to "Set Up Alarms" or "Continue".
  - Request `[.alert]` only, or add `.provisional`.
  - Optionally mention Apple Watch in the purpose string: "…silent wake-up alarms that vibrate your iPhone and Apple Watch…".

## 6. Emergency cancellation and user safety

- **Likelihood:** Med.
- **Guidelines:** 2.5.9 ("Apps that alter or disable the functions of … native user interface elements or behaviors will be rejected"), 2.1. No guideline is specific to alarms.
- **Evidence:**
  - **[DOC]** FAQ Q7 and Q8: a physical button stops or dismisses all *currently alerting* alarms. https://developer.apple.com/forums/thread/797158
  - **[DOC]** DTS, thread 852856: "the system expects explicit user interaction to dismiss an actively ringing alarm." WakeLock's design makes that interaction ineffective after 5 s.
  - **[CODE]** Escape routes:
    - in-app I'M UP
    - Settings → Emergency Disarm (two sweeps, with verification)
    - the footer claim: "Settings → WakeLock → turn off Alarms, or delete the app. Both remove every WakeLock alarm."
  - **[CODE]** `RELIABILITY.md` marks the Alarms-permission-off path **[UNVERIFIED] D10**. The in-app footer states it as fact.
  - **[REPORTED]** Alarmy v26.23.1 (May 2026) reportedly crashed at launch, so users couldn't stop alarms. This shows the failure mode is real. https://mwm.ai/articles/alarmy-v26-23-1-update-causes-crashes-and-freezes-halting-alarms-in-may-2026
- **Inference:**
  - A reviewer who presses Stop and keeps getting alerts may read it as an app overriding a native control (2.5.9), or as a broken app.
  - The escape path must be obvious and tested, especially if the app ever fails to launch.
- **Compliant solution (Stop still doesn't end the morning; ending still happens on the iPhone):**
  1. Add a **secondary alarm button "Open WakeLock"**. Use `secondaryButtonBehavior: .custom` and a `LiveActivityIntent` that opens the app. WWDC25 230 shows a custom secondary button running an App Intent. This makes the way out one tap from the alert.
  2. Add an **App Shortcut "Emergency disarm WakeLock"** (Siri, Shortcuts, Spotlight). It is a recovery path if the UI is broken, and it still runs on the iPhone.
  3. **Device-test D10** (Alarms permission off removes or stops all alarms). Until it passes, reword the footer to "turn off Alarms (stops new alerts) or delete the app".
  4. Show a one-time **onboarding disclosure** before arming: what Stop does, how to end it, and the escape routes.
  5. Warn about FAQ Q3: hidden or passcode-locked apps' alarms "silently fail".

## 7. Battery

- **Likelihood:** Low–Med.
- **Guidelines:** 2.4.2 ("should not rapidly drain battery, generate excessive heat, or put unnecessary strain on device resources").
- **Evidence:**
  - **[CODE]** Nothing runs overnight. Arming makes up to 360 `schedule` calls per morning (1,080 by default) while the app is open. The ledger is about 70 KB, and the log is capped at 2 MB.
  - **[CODE]** `RELIABILITY.md`: battery during a sequence is unmeasured (D4/T10).
  - **[REPORTED]** Thread 825427 suggests dense fan-outs interact with power management (late or bunched firing).
- **Inference:** 360 alerts and screen wakes in 30 min on iPhone and Watch is unusual, but short and user-initiated. A reviewer is unlikely to measure it. Write amplification is small.
- **Compliant solution:**
  - Measure drain for one 30-min sequence on iPhone and Watch, and keep the numbers for any App Review question.
  - Lower the caps (area 2).
  - Save the ledger less often than every 20 alarms during arming, for example every 100 alarms plus once at the end.

## 8. Accessibility (VoiceOver, Dynamic Type, Reduce Motion)

- **Likelihood:** Low as a rejection reason. The usability gaps are real.
- **Guidelines:** No guideline mandates accessibility. The HIG covers it. **[DOC]** App Store Connect Accessibility Nutrition Labels: Apple says it will eventually require them for submissions, with no date yet. https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels
- **Evidence [CODE]:**
  - **Dynamic Type:** fixed sizes don't scale.
    - `ClockText`: `.system(size: 84/44)`
    - I'M UP label: `.system(size: 34)`
    - "Wake up": `.system(size: 56)`
    - `minimumScaleFactor(0.6)` shrinks text but never grows it.
  - **Reduce Motion:** `PressableStyle` spring scale, the banner `.move(edge:)` transition and `.numericText()` don't check `accessibilityReduceMotion`.
  - **VoiceOver, good:** labels on Settings, Add, day buttons and the clock; a status pill label; a hint on I'M UP.
  - **VoiceOver, gaps:**
    - `ScheduleRow` uses `.accessibilityElement(children: .combine)` over a Button *and* a Toggle, so toggle activation may be lost. Use `.accessibilityRepresentation` or custom actions.
    - `TimelineView` refreshes every 1 s, which can make VoiceOver re-announce the countdown.
    - The Live Activity reads "1/360" literally.
  - The banner auto-hides after 5 s, which may be too short for VoiceOver users.
- **Compliant solution:**
  - Use text styles (`.largeTitle` and similar) or `@ScaledMetric`.
  - Gate animations on `@Environment(\.accessibilityReduceMotion)`.
  - Add `accessibilityLabel("Alarm \(i) of \(n)")` in the widget.
  - Keep banners visible while VoiceOver is on.
  - Fill in the Accessibility Nutrition Labels honestly.

## 9. Privacy: privacy manifest and data labels

- **Likelihood:** **High** that App Store Connect rejects or flags the upload if there is no manifest. Low for the rest.
- **Guidelines:** 5.1.1(i) (a privacy policy link is required for **all** apps), 5.1.2. Required-reason API policy.
- **Evidence:**
  - **[DOC]** "Starting May 1, 2024, apps that don't describe their use of required reason API in their privacy manifest file aren't accepted by App Store Connect." Also: "For each executable … the bundle that includes the executable … needs to include a privacy manifest file". https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
  - **[CODE]** No `PrivacyInfo.xcprivacy` exists anywhere in the repo.
  - **[CODE]** Required-reason APIs used:
    - **UserDefaults**: `AlarmEngine` (schedules, settings, sound, paused, capacity) → `NSPrivacyAccessedAPICategoryUserDefaults`, reason **CA92.1** (app-only access).
    - **`FileManager.attributesOfItem(atPath:)`**: `DiagnosticLog.log()`, compiled into **both** the app and the widget extension. It reads only `.size`, but the call returns creation and modification dates. **[INFERENCE]** Treat it as the File Timestamp category, reason **C617.1** (files inside the app container). Declaring it costs nothing; missing it can block the upload.
  - **[CODE]** No network calls, analytics, ads or third-party SDKs. Diagnostics are shared only through a user-initiated `ShareLink`.
- **Compliant solution:**
  - Add `PrivacyInfo.xcprivacy` to **both** targets. App: UserDefaults/CA92.1 and FileTimestamp/C617.1. Widget: FileTimestamp/C617.1.
  - Set `NSPrivacyTracking = false` and leave `NSPrivacyCollectedDataTypes` empty.
  - App Privacy label: **"Data Not Collected"**.
  - Still publish a privacy policy URL, as 5.1.1(i) requires for all apps. It can be one page saying no data leaves the device.
  - Optionally add `ITSAppUsesNonExemptEncryption = NO` to Info.plist.

## 10. Reliability claims in marketing

- **Likelihood:** Med if claims like "can't snooze", "impossible to turn off" or "guaranteed" are used. Low with accurate copy.
- **Guidelines:** 2.3.1(a) (misleading marketing), 2.3.7 (subtitles must not "make unverifiable product claims").
- **Evidence:**
  - **[DOC]** FAQ Q7 and Q8: physical buttons dismiss all alerting alarms. Q3: hidden or locked apps silently fail. Q6: overlap is non-deterministic.
  - **[CODE]** These routes also end it: Emergency Disarm; the Alarms permission off (unverified); deleting the app; and taking off the Watch, which `RELIABILITY.md` calls an accepted escape.
  - **[CODE]** Many reliability rows are **[UNVERIFIED]**: Focus, Low Power Mode, 1,080 alarms, Watch Silent Mode.
  - **[REPORTED]** Thread 825427: fan-out alarms can fire minutes late when locked.
- **Inference:** "Can't snooze" is literally true, because there is no snooze button. "Can't stop", "guaranteed" or "never miss" are not supportable.
- **Compliant solution:** Use copy such as "Silent wake-up on your Apple Watch that keeps vibrating until you tap I'M UP in the app." Avoid absolutes. Add an "Apple Watch recommended" line, and a "How to stop in an emergency" note in the description and support page.

## 11. Guideline 4.2 (minimum functionality) and 4.3 (spam / duplicates)

- **Likelihood:** Low.
- **Guidelines:** 4.2, 4.3(a), 4.3(b) (saturated categories include "simple timers").
- **Evidence:**
  - **[CODE]** WakeLock offers schedules, repeat rules, arm-ahead verification, Live Activity, diagnostics and a distinct mechanism (silent Watch wake, dismiss only in the app).
  - **[REPORTED]** One AlarmKit alarm app was reportedly rejected under 4.2. Outcome unknown. https://devoria.fr/en/blog/guideline-4-2-minimum-functionality-app-rejected
  - **[CODE]** One bundle ID. The old prototype (`com.wakelock.proto…`) must never be submitted, per 4.3(a).
- **Inference:** It is clearly app-like and differentiated. The 4.2 exposure comes mainly from a reviewer who can't experience the Watch behaviour (area 15b).
- **Compliant solution:** Lead the description and the first screenshot with the differentiator ("silent, Watch-only wake-up"). Submit only one app.

## 12. The Live Activity widget

- **Likelihood:** Low.
- **Guidelines:** 4.5.3 ("Do not use Apple Services to spam… including … Live Activities"). HIG Live Activities.
- **Evidence:**
  - **[DOC]** WWDC25 230: a Live Activity is *required* only for countdown alarms. WakeLock has no countdown (`countdownDuration: nil`), so the widget is optional but harmless.
  - **[DOC]** HIG Live Activities: "Alert people only for essential updates…"; "Make sure tapping the Live Activity opens your app at the right location"; compact views should fit a 28 pt circle in limited width. https://developer.apple.com/design/human-interface-guidelines/live-activities
  - **[CODE]**
    - The views have no `widgetURL`, so a tap opens the app's root (I'M UP is on the root screen, which is fine).
    - The title is "WakeLock i/n · open it on iPhone to stop".
    - Compact trailing shows "i/n", which could reach "720/720" and is wide.
- **Inference:** 360 system alerts in 30 min is the opposite of "essential updates only", but these are system alarm alerts, not app-driven pushes. Low risk.
- **Compliant solution:**
  - Add `.widgetURL(URL(string: "wakelock://imup"))` and route it to I'M UP.
  - Shorten the compact trailing view, for example to a progress ring or the minutes left.
  - Add accessibility labels.
  - Use a gentler title, such as "Open WakeLock to end".

## 13. `stopButton` (deprecated in iOS 26.1)

- **Likelihood:** Low–Med.
- **Guidelines:** 2.5.1 ("phase out any deprecated features").
- **Evidence:**
  - **[DOC]** `init(title:stopButton:secondaryButton:secondaryButtonBehavior:)` has availability "iOS 26.0 – 26.1", which marks it deprecated in 26.1. The replacement is `init(title:secondaryButton:secondaryButtonBehavior:)` with "a system-provided stop control". https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct
  - **[CODE]** `AlarmEngine.configuration()` uses the deprecated initializer with `stopButton: AlarmButton(text: "Stop", …)`. Its comment says 26.1+ ignores it.
- **Inference:** Deprecated APIs are rarely a rejection reason on their own. It is also cheap to fix, and the fix pairs with area 3's 26.1 minimum.
- **Compliant solution:** Set the deployment target to 26.1 and use `AlarmPresentation.Alert(title:secondaryButton:secondaryButtonBehavior:)` with the "Open WakeLock" secondary button from area 6. Otherwise, gate with `if #available(iOS 26.1, *)`.

## 14. Metadata: screenshots must show the app in use

- **Likelihood:** Low if done right.
- **Guidelines:** 2.3.3 ("Screenshots should show the app in use, and not merely the title art, login page, or splash screen"; text overlays are allowed), 2.3.7, 2.3.1(a).
- **Evidence [CODE]:** There is no watchOS app, so App Store Connect has no Watch screenshot slot. The Watch vibration can't be shown natively.
- **Compliant solution:**
  - Use real captures:
    1. Home screen in the Armed state, showing "360 silent alarms verified"
    2. the ringing state with I'M UP
    3. the alarm editor
    4. the Settings sections for Upcoming and Safety
    5. the lock screen alert or Live Activity
  - Show the Watch only as an overlay on an in-app screenshot, captioned accurately.
  - Avoid "Apple Watch" in the app *name*. "for Apple Watch" in the subtitle or description is safer. Follow Apple's trademark guidance under 5.2.5 **[INFERENCE]**.
  - Use no device frames that misrepresent features.

## 15. Anything else

**a. Deliberately neutralising the system Stop control (2.5.9). Likelihood Med.** This is covered in area 6. It is the item most likely to need a human explanation. Pre-empt it in the Review Notes: "Stop works as designed and stops the current alarm; WakeLock schedules the next one 5 s later by user choice. The app offers one-tap 'Open WakeLock', Emergency Disarm, and a Siri shortcut."

**b. The reviewer can't see the core feature (2.1, 2.3.1(a), 4.2). Likelihood Med.**
- **[CODE]** `TARGETED_DEVICE_FAMILY = 1` (iPhone only). Apple may still review on iPad in compatibility mode, where there is no vibration and no Watch **[INFERENCE]**.
- A reviewer without a paired Watch experiences a silent iPhone at most.
- **Fix:**
  - Put an explicit **Review Notes** script in place: Settings → Run Quick Test (12 alarms in 15 s), then I'M UP.
  - Attach a **video** of the Watch vibrating and stopping.
  - State "Apple Watch strongly recommended" in the description.

**c. Experimental and personal UI (2.2: "Demos, betas, and trial versions … don't belong on the App Store"; 2.1 placeholder content). Likelihood Low–Med.**
- **[CODE]** These experimental items are in the UI:
  - five "silent" variants, including "Silent, ±1-bit dither" and "Near-silent 30 Hz (−30 dB)"
  - the SoundPicker footer "verified on your iPhone and Watch"
  - a raw Diagnostics log
  - Verify Alarms Now
  - Run Quick Test
- **Fix:**
  - Ship only `silence.caf`.
  - Reword the copy so it addresses any user.
  - Move Diagnostics under an "Advanced → Troubleshooting" label. Keep Quick Test, which helps reviewers.

**d. iOS 26.0 custom-sound bug → possible audible tone (safety, 2.1).** See area 3. Raise the minimum to 26.1.

**e. Support URL and privacy policy URL (1.5, 5.1.1(i)).** Both are required in App Store Connect. Neither exists yet **[CODE: none referenced]**.

**f. Hidden or passcode-locked apps' alarms "silently fail" (FAQ Q3) [DOC].** Disclose this in onboarding and on the support page. The app can't detect it.

**g. Reliability statements in UI.** "Armed · 360 silent alarms verified" counts what iOS *holds*, not what will fire on time (thread 825427). That's acceptable in-app. Don't repeat it as a guarantee in metadata.

---

## Pre-submission checklist (priority order)

1. **[Blocker]** Add `PrivacyInfo.xcprivacy` to the app (UserDefaults CA92.1, FileTimestamp C617.1) and to the widget (FileTimestamp C617.1). Set tracking to false and collected data to none.
2. **[Blocker]** Create a privacy policy URL and a support URL. Set the App Privacy label to "Data Not Collected".
3. Raise the deployment target to **iOS 26.1**. Switch to `AlarmPresentation.Alert(title:secondaryButton:secondaryButtonBehavior:)` and drop `stopButton`.
4. Add a secondary **"Open WakeLock"** alarm button (custom `LiveActivityIntent` that opens the app) and a **Siri/App Shortcut for Emergency Disarm**.
5. Device-test D10 (Alarms permission off clears alarms). Until it passes, fix the Safety footer wording.
6. Cap the alarm volume: lower `maxAlarmsPerSequence` and the arm-ahead options so the total stays ≤ ~1,000. Default `armAhead` to 1–2.
7. Ship only `silence.caf`. Remove the experimental sound variants and "your iPhone/Watch" copy.
8. Write the Review Notes:
   - the mechanism (N one-shot AlarmKit alarms, and why)
   - that there is no background work at wake time, and why `fetch` is used
   - the Quick Test steps
   - the escape routes
   - that an Apple Watch is recommended
   - a link to a demo video
9. Make the marketing copy accurate: no "can't stop", "guaranteed" or "never miss". Mention AlarmKit in the description (2.5.1).
10. Take screenshots of real in-app states (Armed, Ringing with I'M UP, Editor, Settings → Safety) with accurate captions.
11. Add a one-time onboarding disclosure covering how it works, how to end it, emergency options, the hidden-app warning, and keeping Haptics on.
12. Accessibility: replace fixed font sizes with text styles or `@ScaledMetric`, gate animations on Reduce Motion, fix the `ScheduleRow` combine, and add widget labels. Then fill in the Accessibility Nutrition Labels.
13. Widget: add a `widgetURL` to I'M UP and a shorter compact trailing view.
14. Measure battery for one 30-min sequence on iPhone and Watch. Keep the numbers.
15. Notifications: request `.alert` only. Rename "Allow Alarms" to "Set Up Alarms".
16. Optional: add `ITSAppUsesNonExemptEncryption = NO`.

## Overall verdict

**Approvable in principle, with a medium overall risk. It is not ready to submit as-is.**

- **Documented facts:**
  - A user-scheduled wake-up alarm is AlarmKit's stated purpose.
  - Custom bundled sounds are supported.
  - No guideline bans silent sounds or multiple alarms.
  - App Store Connect does not accept uploads that use required-reason APIs without a privacy manifest, and WakeLock has none.
- **Main uncertainty (inference):** An Apple DTS engineer has said that preregistering sibling alarms "was not the intended design" of the API. WakeLock does this at very high density, and it deliberately makes the system Stop ineffective. Whether a given reviewer treats that as a 2.5.1 or 2.5.9 issue cannot be predicted. No public approvals or rejections of this exact pattern were found.
- **Best risk reduction while keeping the core behaviour:**
  - fix the manifest
  - lower the alarm caps
  - add a one-tap "Open WakeLock" path and a Siri emergency disarm
  - remove experimental UI
  - target iOS 26.1
  - give the reviewer a Quick Test script plus a Watch video

## Sources

Apple:
- App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- AlarmKit: https://developer.apple.com/documentation/alarmkit
- `AlarmPresentation.Alert`: https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct
- Deprecated `stopButton` initializer: https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct/init(title:stopbutton:secondarybutton:secondarybuttonbehavior:)
- WWDC25 session 230, "Wake up to the AlarmKit API": https://developer.apple.com/videos/play/wwdc2025/230/
- AlarmKit FAQ (DTS): https://developer.apple.com/forums/thread/797158
- DTS on sibling alarms and dismissal: https://developer.apple.com/forums/thread/852856
- DTS on haptics coupled to sound: https://developer.apple.com/forums/thread/824460
- Custom sound bug fixed in 26.1: https://developer.apple.com/forums/thread/802620
- Required reason API: https://developer.apple.com/documentation/bundleresources/describing-use-of-required-reason-api
- HIG, Live Activities: https://developer.apple.com/design/human-interface-guidelines/live-activities (there is no alarm-specific HIG page)
- Accessibility Nutrition Labels: https://developer.apple.com/help/app-store-connect/manage-app-accessibility/overview-of-accessibility-nutrition-labels

Third-party (anecdotal):
- Dense fan-out firing late: https://developer.apple.com/forums/thread/825427
- Overlapping alarms silencing each other: https://developer.apple.com/forums/thread/845563
- stopIntent not always called: https://developer.apple.com/forums/thread/815064
- Max fixed alarms, unanswered: https://developer.apple.com/forums/thread/787520
- `.named` needs the extension: https://developer.apple.com/forums/thread/836432
- Alarm plugin and App Store: https://github.com/gdelataillade/alarm/discussions/87
- 4.2 rejection of an alarm app: https://devoria.fr/en/blog/guideline-4-2-minimum-functionality-app-rejected
- Alarmy crash report: https://mwm.ai/articles/alarmy-v26-23-1-update-causes-crashes-and-freezes-halting-alarms-in-may-2026

**Not reachable from this environment:** ltng.jp and dev.to (blocked by network policy). Their AlarmKit App Review write-ups are cited only through search-result summaries. **No public record was found of Alarmy or UNBED-style apps being approved or rejected specifically for AlarmKit use.**
