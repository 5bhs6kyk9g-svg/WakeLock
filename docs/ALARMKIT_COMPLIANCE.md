# AlarmKit compliance: is WakeLock's multi-alarm mechanism allowed on the App Store?

- **Question:** Can WakeLock ship commercially with its current mechanism: hundreds of pre-scheduled one-shot AlarmKit alarms per morning, each with a silent custom sound, where only an in-app I'M UP ends the sequence?
- **Date of research:** 1 Dec 2026.
- **Builds on:** [APP_REVIEW.md](APP_REVIEW.md). That report covered the privacy manifest, permissions, accessibility, the Live Activity, metadata, the deprecated `stopButton`, and the escape routes. **None of that is repeated here.** This report covers only the alarm mechanism.
- **Labels:** **[DOC]** Apple documentation or guidelines. **[STAFF]** an Apple employee on the Developer Forums. **[REPORTED]** a third-party developer or vendor. **[CODE]** this repository. **[JUDGEMENT]** my reasoning, not a fact.

**Nothing here predicts Apple's decision.** App Review is done by people. No public approval or rejection of this exact pattern was found.

## The mechanism as it stands [CODE]

Confirmed against `WakeLock/AlarmEngine.swift`, `Shared/Core/WakeModels.swift`, `Shared/StopWakeAlarmIntent.swift`, `RELIABILITY.md` and `TESTING.md`.

| Item | Value | Where |
|---|---|---|
| Alarm type | `AlarmConfiguration(countdownDuration: nil, schedule: .fixed(fire), …)`, one UUID per alarm | `AlarmEngine.configuration()` |
| Default | every **5 s** for **30 min** = **360 alarms per morning** | `SequenceSettings.init` (5, 30, 3) |
| Interval options | 5, 10, 15, 20, 30, 60 s (minimum 5 s) | `intervalOptions`, `minimumInterval` |
| Duration options | 5–60 min | `durationOptions` |
| Per-morning cap | **720** (5 s × 60 min) | `maxAlarmsPerSequence` |
| Mornings armed ahead | default **3**; options 1, 2, 3, 5, 7 | `armAheadOptions` |
| Total held by iOS | **1,080** by default; up to **5,040** (720 × 7) | `horizonBudget` |
| Sound | `.named("silence.caf")`: 16-bit linear PCM at 44.1 kHz, **29.0 s** of digital silence (parsed from the file header) | `SoundOption` |
| Alert title | `"WakeLock \(index)/\(count) · end it on iPhone"`, for example "WakeLock 1/360" | `configuration()` |
| stopIntent | `StopWakeAlarmIntent`: logs and stops that one alarm. **Nothing depends on it** | `Shared/StopWakeAlarmIntent.swift` |
| Device-verified | 360 armed (T9b). Stop on the Watch or lock screen never ended a sequence (T4, T4b, T9b). I'M UP ends it (T6). 1,080 is **not** verified (D3) | `TESTING.md` |
| `maximumLimitReached` | handled: the next morning is kept if partial, later partial mornings roll back, and the limit is re-checked after 24 h | `AlarmEngine` ~l.440 |

---

## A. Confirmed requirements (documented Apple rules)

### A1. App Review Guidelines (https://developer.apple.com/app-store/review/guidelines/)

- **2.5.1:** "Apps may only use public APIs … Apps should use APIs and frameworks for their intended purposes and indicate that integration in their app description."
- **2.5.4:** "Multitasking apps may only use background services for their intended purposes: VoIP, audio playback, location, task completion, local notifications, etc."
- **2.5.9:** "Apps that alter or disable the functions of standard switches … or other native user interface elements or behaviors will be rejected."
- **2.4.2:** "Apps should not rapidly drain battery, generate excessive heat, or put unnecessary strain on device resources."
- **2.3.1(a):** "All new features, functionality, and product changes must be described with specificity in the Notes for Review section of App Store Connect (generic descriptions will be rejected)…"
- **4.2:** "If your app is not particularly useful, unique, or 'app-like,' it doesn't belong on the App Store."
- **The words "vibration" and "haptic" do not appear** in the guidelines. "Alarm" appears only in 5.1.5, about car alarms. "Silent" appears only in 2.5.9 ("Ring/Silent switches"). **No guideline limits the number of alarms or bans silent alarm sounds.** [DOC]

### A2. What AlarmKit offers for re-alerting

None of these re-alerts on its own after the user presses Stop.

| API | What Apple documents | Can it re-alert automatically after Stop? |
|---|---|---|
| `Alarm.Schedule.relative` | "An object that describes when an alarm alerts, relative to the device's timezone." `Relative.Time` is "the hour and minute at which an alarm alerts". `Recurrence` has `.never` and `.weekly([Locale.Weekday])`. https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum/relative | **No.** The smallest step is one day; there are no seconds and no intra-day repeat. |
| `Alarm.CountdownDuration.postAlert` | "The duration applied after the alarm has alerted at least once and moves back to the countdown state. For example, this would be the snooze duration for an alarm." https://developer.apple.com/documentation/alarmkit/alarm/countdownduration-swift.struct/postalert | **Only after a snooze.** WWDC25: "If the alarm is snoozed the countdown UI will appear again for the duration of the post-alert interval. Once this interval elapses, the alarm will fire again and can be snoozed or dismissed." |
| `secondaryButtonBehavior: .countdown` | "When the `secondaryButtonBehavior` property is set to `countdown`, the secondary button is a `Repeat` action, which re-triggers the alarm after a certain `TimeInterval`, as specified in `postAlert`." https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit | **Only if the user taps Repeat or Snooze.** Stop ends it. |
| `AlarmManager.countdown(id:)` | "Performs a countdown for the alarm with the specified ID if it's currently alerting. The function throws otherwise. This is identical to the repeat function of a timer, or the snooze function of an alarm." https://developer.apple.com/documentation/alarmkit/alarmmanager/countdown(id:) | **Only while the alarm is still alerting**, and only from app code. It cannot be called after Stop. |
| `stopIntent` | FAQ Q4: "When an alarm is dismissed, the stopIntent set in the AlarmConfiguration is called. Any code in the perform method of this AppIntent would execute." https://developer.apple.com/forums/thread/797158 | **Possibly**, by scheduling a new alarm from `perform()`. See B1 and C2 for why this is not reliable. |
| `secondaryIntent` | "You can pass in an optional secondary intent that the system executes when a person taps a secondary button. This is only available after first unlock." https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration | Only on a tap. |

**Conclusion [DOC]:** AlarmKit has **no documented "re-alert until the app says stop" policy**. The only documented automatic re-fire is a snooze countdown, and the person has to choose it.

### A3. Limits

- **`maximumLimitReached`:** "A maximum number of alarms is already scheduled." https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmerror/maximumlimitreached
- **FAQ Q1:** "There is no set number as a limit, but this does not mean you can schedule a limitless number of alarms. Depending on device state, available resources, etc., the device may impose a limit, and restrict an app trying to schedule too many simultaneously." https://developer.apple.com/forums/thread/797158
- **No documented or recommended number exists** anywhere in the AlarmKit reference, the sample, WWDC25 session 230, or the FAQ. [DOC]

### A4. Sounds

- **WWDC25 session 230:** "Because AlarmKit uses ActivityKit for alarm presentation, you can define a custom sound by using its AlertSound struct. You will need to specify the name of the sound file, which should be either in your app's main bundle or Library/Sounds folder of your app's data container." https://developer.apple.com/videos/play/wwdc2025/230/
- **`AlertConfiguration.AlertSound.named(_:)`:** the reference page has only the declaration and the abstract. It states no format, length or loudness rule. https://developer.apple.com/documentation/activitykit/alertconfiguration/alertsound/named(_:)
- **The closest documented file rules** are in `UNNotificationSound`, not AlarmKit:
  - "The system sound facility plays custom alert sounds, so they must be in one of the following audio data formats: Linear PCM, MA4 (IMA/ADPCM), µLaw, aLaw. You can package the audio data in an aiff, wav, or caf file."
  - "Sound files must be less than 30 seconds in length. If the sound file is longer than 30 seconds, the system plays the default sound instead."
  - https://developer.apple.com/documentation/usernotifications/unnotificationsound
  - **[JUDGEMENT]** Whether AlarmKit applies the same rules is undocumented. `silence.caf` (linear PCM, 29.0 s) meets them anyway. **Keep it under 30 s.** If the default-sound fallback applies, a longer file would make every alarm **loud**.
- **No vibration-only or mute option exists.** `AlarmConfiguration` takes only `.default` or `.named` [DOC, SDK]. APP_REVIEW.md area 3 cites DTS thread 824460: haptics are coupled to sound, with "no hidden workaround".
- **No Apple text anywhere says alarm sounds must be audible.** No HIG page covers alarms. [DOC; APP_REVIEW.md]

### A5. Apple Watch

- **AlarmKit sample:** "The system forwards the alert presentation to a paired watch (if any) to notify people when an alarm is alerting." [DOC]
- **WWDC25 session 230:** alarms appear "right on Apple Watch, if it's paired to iPhone when the alarm fires." [DOC]

### A6. watchOS smart-alarm session (the alternative in E6)

Source: https://developer.apple.com/documentation/watchkit/using-extended-runtime-sessions and the `WKExtendedRuntimeSession` reference.

- **Purpose:** "Smart alarm: Schedule a window of time to monitor the user's heart rate and motion. The app uses this information to determine the optimal time to play an alarm, usually to wake the user from sleep."
- **How to choose a session type:** "Select a session type based on the app's intended use—not based on the features that the session provides."
- **Duration:** Smart alarm is a Background session with a **30 minutes** limit (from the session-type table).
- **Scheduling:**
  - "For alarm sessions, you can schedule the session to start any time within the next 36 hours by calling start(at:)."
  - "You must schedule the session by calling start(at:) while your app is in the active state."
  - "You can only schedule one session at a time."
- **`notifyUser(hapticType:repeatHandler:)`:**
  - "The haptic feedback repeats at the interval specified by the repeatHandler, and continues to repeat until the application or system alert invalidates the session."
  - "If the app isn't active, the user can tap the Stop button to invalidate the session or tap the Open button to activate the app."
  - "During a smart alarm session, your app must call this method before the session expires."
- **If no haptic plays:** "If you fail to play a haptic during the session, the system displays a warning and offers to disable future sessions."

---

## B. Apple staff statements (DTS and forums)

### B1. Thread 852856, in full context (Oct 2026)

https://developer.apple.com/forums/thread/852856

**What the developer asked.** The developer wanted a system-owned alert timeout that then "transition[s] into another alarm/countdown after a configurable interval, with a bounded repeat count, while Stop cancels the remaining opportunities for the same occurrence". They noted that "Preregistering multiple alarms also raises overlap and cleanup issues". They asked whether cancelling sibling alarms from `stopIntent` is recommended and what guarantees apply.

**Apple's reply, complete.** Albert, DTS Engineer, WWDR:

> I do not see an API to automatically end audible alerting after a configurable duration without user interaction while the app is suspended or not running. While is running you could trigger a timer to call cancel(id:)
>
> Because alarms are designed fundamentally to ensure the user is awakened or alerted, the system expects explicit user interaction to dismiss an actively ringing alarm.
>
> If you attempt a best-effort approach by preregistering multiple sibling alarms, like scheduling occurrences at 10-minute intervals to simulate an auto-snooze you may encounter significant execution constraints as I don't think that was the intended designed for the API.
>
> When the device is unlocked, dismissing the alarm via the system Stop UI or a physical button will invoke your code allowing you to cancel the pending sibling alarms.
>
> AlarmKit does not provide an atomic, system owned alternative to scheduling the next alarm and stopping the current one. You can use the pause and cancel API and manage all the alarms while your app is running.

**How to read it [JUDGEMENT]:**

- **It is a technical caution, not a policy.** "May encounter significant execution constraints" and "I don't think that was the intended design" are one engineer's opinion about **runtime behaviour**. They are not an App Review rule. DTS does not speak for App Review.
- **"Intended design" in context** means scheduling an occurrence once per wake-up and letting the user dismiss it, with snooze through the countdown or postAlert mechanism. The developer's use case (auto-snooze every 10 minutes) was far sparser than WakeLock's 5 s.
- **The phrase "the system expects explicit user interaction to dismiss"** supports WakeLock's premise that alarms should be hard to dismiss passively. But "dismiss" here means the system Stop, which WakeLock deliberately makes ineffective.
- **"When the device is unlocked … will invoke your code."** That qualifier matters. Overnight the iPhone is locked, so DTS gives no assurance that `stopIntent` runs on a locked iPhone, or on a Watch-mirrored Stop.
- **No atomic "schedule next, then stop" exists.** A stopIntent chain can fail open: if one intent doesn't run, the sequence ends.

### B2. Other Apple staff statements

| Thread | Statement | Relevance |
|---|---|---|
| 797158, the AlarmKit FAQ (Argun Tekant, DTS, Aug 2025) | Q1 limit (A3). Q7: "Any physical button that causes a reaction from AlarmKit will stop the currently alerting alarm." Q8: "Pressing a physical button will dismiss all currently alerting alarms." | Already used in RELIABILITY.md |
| 833511, persistent emergency alarms (Apple Engineer, Jun 2026, "Recommended") | The developer currently schedules "multiple Critical Alert notifications … to create a longer continuous alarm" until acknowledged. Apple: "The behavior you're describing is not currently supported in the UserNotifications framework. AlarmKit would be a better fit." https://developer.apple.com/forums/thread/833511 | **[JUDGEMENT]** Mild support that "keep alerting until acknowledged" is a goal AlarmKit is meant for. It says nothing about using many alarms to get there. |
| 858200, watchOS custom wake screen (Ziqiao Chen, DTS, about Nov 2026) | "Unless you invalidate the session, the system will detect an active background alarm alert is ongoing, and show the Open/Stop alert when your app 'isn't active'. There is no supported way for a third-party app to present a custom wake screen in this case." Also: "AlarmKit isn't currently available on watchOS, and so its impact is no more than the standard mirroring mechanism. That is, an iPhone alarm / notification is mirrored to its paired watch as a standard alert / notification banner, **if the user allows the mirroring**." https://developer.apple.com/forums/thread/858200 | (a) A Watch-app alternative **must** show the system Stop, and Stop invalidates the session (E6). (b) WakeLock's Watch delivery depends on the user's **mirroring setting**. It is a mirrored iPhone alert, not a Watch alarm. Onboarding should say so. |
| 815064, stopIntent paths (Albert Pascual, DTS, Feb 2026) | "I never seen that issue on AlarmKit. Very interested to see if you can reproduce that…" | No confirmation either way that stopIntent runs on every path. |
| 846063, single alarms late (DTS, 2026) | "Unfortunately, personally I do not know a workaround and I do not work for the AlarmKit team." https://developer.apple.com/forums/thread/846063 | Late firing also affects **single** relative alarms (C4), not only dense fan-outs. |
| 807752, custom sound plays once (Albert Pascual, DTS, Nov 2025) | The reply is garbled and does not say whether custom sounds loop. https://developer.apple.com/forums/thread/807752 | Nothing usable |
| 817926, hardware buttons (Quinn, DTS, May 2026) | Filing feedback (FB22686646) is "the best path forward for requests like this." https://developer.apple.com/forums/thread/817926 | Confirms there is no API to change what the buttons do |

**No Apple statement was found** that gives a recommended maximum number of alarms, comments on silent or near-silent alarm sounds, or addresses App Review of multi-alarm designs.

---

## C. Developer reports (third party, anecdotal)

### C1. Observed alarm-count limits

| Source | Number | Reliability |
|---|---|---|
| **WakeLock, T9b** [CODE] | **360 accepted** on an iPhone 15 Pro Max (iOS 27.2.1) | Device-verified, but on one device and one day |
| WakeLock, D3 | 1,080: **not tested** | Unknown |
| Thread 787520 (Jun 2025) | Asked how many fixed-date alarms are allowed, for "a full year's alarms". The only reply guesses, by analogy with the 64-notification limit. **Unanswered.** https://developer.apple.com/forums/thread/787520 | None |
| Thread 796998 (May 2026 follow-up) | "I've been trying to find an answer to this but so far haven't been able to." https://developer.apple.com/forums/thread/796998 | None |
| A search summary cited "around 64 alarms on iOS 26.0 (Swift Crafted)" | The PR it was attributed to (bannzai/Signalarm #189) **does not contain that figure** when opened. It says the limit is unknown and measured nothing on a device. https://github.com/bannzai/Signalarm/pull/189 | **Unverified.** WakeLock's 360 on iOS 27.2 contradicts it for at least that OS version. |
| ryakel/boomerang PR #1066 | Saw "com.apple.AlarmKit.Alarm error 0" on re-arm and guesses it is `maximumLimitReached`. Gives no count. https://github.com/ryakel/boomerang/pull/1066 | Low |

**Summary:** No public, reproducible count exists. WakeLock's own 360 is the best data point available.

### C2. Whether stopIntent runs (relevant to E4 and E5)

| Report | Path where stopIntent did **not** run |
|---|---|
| Thread 815064 (iOS 26.2.1) | Alarm fired while unlocked and in use; Live Activity banner swiped up; power button. https://developer.apple.com/forums/thread/815064 |
| Thread 842638 (iOS 26.6 and 26.6.1, FB24407814) | Touching the "bottom notch area": "NEITHER the stopIntent nor the secondaryIntent … is executed". The alarm also stays `.alerting`. About 3.5% of the developer's monthly active users hit this. https://developer.apple.com/forums/thread/842638 |
| Thread 849075 (FB25014413) | A custom secondary intent that schedules a replacement alarm then cancels the original: failure states left the original `.alerting` with no controls. https://developer.apple.com/forums/thread/849075 |
| Simon Støvring, WWDC25 seed 1 | "there's no way to detect when a user swipes an alarm away. The stop intent doesn't get called." (FB18054896) https://x.com/simonbs/status/1933874805067108653 |
| **Apple Watch Stop** | **No public report either way.** WakeLock logs stopIntent but `TESTING.md` records no Watch result. **[UNVERIFIED]** |

### C3. Dense sequences and reliability

- **Thread 825427:** "a single user-set alarm becomes a sequence of AlarmKit alarms firing at regular intervals over ~50 minutes … until they complete an explicit dismissal action". The developer adds: "We've seen other iOS alarm apps use a similar approach reliably on iOS 26+". On a locked device the alarms fired late by between about 20 s and more than 4 min, or bunched together. No Apple answer. https://developer.apple.com/forums/thread/825427
- **Thread 849652:** a developer explicitly does "NOT want to repeatedly schedule/re-ring multiple alarms every 20–30 seconds" and asks for a supported alternative. No answer. https://developer.apple.com/forums/thread/849652

### C4. Late firing also affects single alarms

**Thread 846063:** a single 6:00 relative alarm was late "probably once out of every 3 to 5 alarms" on test devices, from iOS 26.0 to the 27.0 RC. https://developer.apple.com/forums/thread/846063

**[JUDGEMENT]** Late firing is not unique to dense chains. A dense chain actually *masks* it, because one late alarm is covered by the next.

### C5. Open-source projects using the same pattern

- **better-alarm-ios:** "follow-up system alarms at +1, +3, +6, +10, +15 minutes and beyond … Completing a mission is the only thing that cancels the chain." App Store status is unknown. Its README also says distribution "require[s] Apple's AlarmKit entitlement". **That claim is not supported** by Apple's docs, which require only `NSAlarmKitUsageDescription`, and WakeLock has no entitlement. https://github.com/shivam098/better-alarm-ios
- **alarm-beans:** a silent Apple Watch wake-up using "a schedulable extended runtime session" with "Watch haptics every five seconds", plus "an iPhone fallback [that] uses AlarmKit". Its README says "Apple's intended-use fit for the smart-alarm background mode require[s] physical-device validation". App Store status is unknown. https://github.com/agawlbb/alarm-beans

### C6. Apps on the App Store with comparable enforcement

**Scope of this check.** apps.apple.com, mwm.ai, techcrunch.com, ltng.jp, beyondalarm.app, byebed.com and support.sleepcycle.com **could not be opened** from this environment because of network policy. Everything below comes from search-result summaries of those pages and is **vendor marketing unless stated**. "Live" means a listing URL appeared in results on 1 Dec 2026, not that I confirmed it is still available.

| App | How it reportedly forces wake-up | AlarmKit? | Repeated alarms? | Live? |
|---|---|---|---|---|
| **Alarmy** (id1163786766) | Missions. Help centre: from v25.45.0 the alarm shows on the Lock Screen, and "even if Alarmy isn't running in the background, your alarm will still go off". A search summary says Alarmy claims its AlarmKit alarms ring until the mission is done; **not confirmed from Alarmy's own text**. Before AlarmKit, forum posters believed it scheduled bursts of local notifications about 3 s apart (thread 768374, unconfirmed). | Yes (iOS 26 Lock Screen alarm and alarm permission) | **Unknown implementation** | Yes |
| **Beyond Alarm** | The developer's blog: "If you slide and don't unlock, the full lock-screen alarm comes back within about two seconds. Leave the app before you're done and it comes back within seconds too." Another post describes "a re-ring a couple of minutes later that only finishing the mission cancels". iPhone version since 21 Oct 2026. | Yes (self-reported) | **Yes, behaviourally** (mechanism unknown) | Reportedly |
| **ByeBed** | "a system alarm that comes back if the mission is not done"; "Alarms are scheduled by iOS itself" | Yes (self-reported, iOS 26+) | Yes, behaviourally | Reportedly |
| **Rooster: Heavy Sleeper Alarm** (id6791535362) | "built on Apple's own alarm engine". "Five minutes later Rooster asks 'Still up?' If you don't answer, it rings once more." | Yes | **One** follow-up | Yes |
| **Risly** | "repeating alarms get a backup alarm 8 minutes after the alarm time" | Unknown | One backup | Unknown |
| **Alarm Scan: Barcode Wake Up** (id6756415028), **BarLock** (id6772532044) | Scan a barcode to turn it off; "keeps ringing until you do". Requires iOS 26.0 / 26.1+ | **Likely** (iOS 26+ minimum), unconfirmed | Unknown | Yes |
| **UNBED** (id6739950076) | Tap the phone on a physical NFC block: "the phone will ring and vibrate until you turn off the alarm by tapping the phone on the Unbed block". No scan for the morning alarm. | Not stated | Unknown | Yes |
| **Kiwake** (id951876055) | A multi-step routine with photo proof. One review: the alarm kept ringing after a crash until the phone was restarted. | Unknown (the app predates AlarmKit) | Unknown | Yes |
| **Galarm** (id1187849174) | Social or shared alarms. Uses **Critical Alerts** since v8.1 (May 2024) to ring when muted. | Not stated | Unknown | Yes |
| **Sleep Cycle** (id320606217) | A standalone watch app with "silent alarm clock that relies on the Taptic Engine"; customisable wake window and snooze. The original 2018 watch app was discontinued "due to restrictions" in iOS. | Watch app (API unknown) | Snooze only | Yes |
| **Silent Alarm for Watch** (id6760286258) | A vibration-only watchOS app (watchOS 7+), with Light, Medium and Strong haptics | No (watchOS) | Unknown | Yes |
| **WonderWatch Silent Alarm Clock** (id6819599978) | Standalone watchOS (10+); "spaced-out wrist taps that gradually become more frequent" | No | Unknown | Yes |
| **Silent Wake: Vibrate Alarm** (id6755125344), **Vibration Alarm: Silent Wake** (id949082325) | iPhone-only vibration alarms ("under a pillow"). No Watch or AlarmKit mentioned. | Not stated | Unknown | Yes |
| "Rise & Scan" | **Not found** under that name | n/a | n/a | n/a |

**What this shows [JUDGEMENT]:**

- **Several live 2026 apps advertise alarms that "come back" until an in-app action is done.** Beyond Alarm, ByeBed and Alarmy do, and the 825427 developer says "other iOS alarm apps use a similar approach reliably".
- **None documents its implementation, interval or alarm count.** None is known to use a 5-second, 360-alarm chain, and none uses silent sounds plus Watch-only mirroring.
- **Vibration-only alarm apps are live.** Precedent for vibration-only alarms exists, but on watchOS, or on iPhone without AlarmKit. **No live AlarmKit app was found that is known to use a silent sound.**

---

## D. Speculative risks (my judgement, with likelihood)

Likelihoods are relative judgement calls about review friction. They are not forecasts.

| # | Risk | Likelihood | Reasoning |
|---|---|---|---|
| D1 | **2.5.1 "intended purpose"** objection to hundreds of pre-registered alarms | **Low–Med** | The *purpose* (a user-scheduled wake-up) is AlarmKit's headline use. The *method* is what DTS called not "the intended design". Reviewers rarely see the count unless the UI shows it, and today it does: "WakeLock 1/360" and "360 silent alarms verified". Similar comeback behaviour is advertised by live apps (C6). |
| D2 | **2.5.9** "disables native behaviour" because Stop doesn't end the sequence | **Low–Med** | Stop does stop the current alarm, so the native control works. But a reviewer pressing Stop and getting another alert in 5 s may perceive an override. Mission apps such as Beyond Alarm, ByeBed and Alarmy do the same in effect. Already covered in APP_REVIEW.md areas 6 and 15a. |
| D3 | **2.1 "doesn't work"** because the reviewer hears and feels nothing (no Watch, mirroring off, iPad, haptics off) | **Med** | It is the most concrete risk. B2/858200 confirms Watch delivery depends on the user's mirroring setting. The fix is Review Notes plus a video (APP_REVIEW.md 15b). |
| D4 | **2.4.2** resource strain from 1,080–5,040 held alarms and 360 alerts in 30 min | **Low** for review; **Med** for real-world reliability | DTS's "significant execution constraints" and C3 suggest the *system* may throttle dense chains. That is a reliability problem, not a policy one. |
| D5 | **The silent sound** is read as a workaround (2.5.1) | **Low** | No rule covers sound content. The silent file is the only way to get vibration-only output, because no haptic-only API exists. A guideline that never mentions haptics cannot be cited for it. The risk rises if marketing says "hacks" or "tricks". |
| D6 | **Future OS change** (not a review risk) | **Unknown** | Apple could throttle dense or same-app sibling alarms, apply the 30 s or format rule to silent files differently, or change mirroring. WakeLock's degradation logic (learned limit, partial roll-back) is the right hedge. |
| D7 | **A user safety complaint after launch** (an alarm that "won't stop" when the app fails to launch, like the Alarmy crash in APP_REVIEW.md) | **Low–Med** | Grounds for later removal rather than a first rejection. Mitigated by the escape routes in APP_REVIEW.md area 6. |

**Would fewer alarms materially improve approval odds? [JUDGEMENT]**

- **Probably only modestly.** No guideline names a number, so a reviewer would object to the *behaviour* (Stop doesn't end it; silent), not to "360". Cutting to 120 does not change that behaviour.
- **What a lower count does change:**
  - It removes a large, visible number from the alert title and the home screen.
  - It keeps the app within the one device-verified envelope (360 held in total).
  - It reduces the chance of `maximumLimitReached` and of system throttling, which are real 2.1 reliability risks.
  - It makes the Review Notes read as proportionate ("about 120 alarms over 20 minutes") rather than extreme ("up to 5,040").
- **Net:** worth doing mainly for **reliability and presentation**. The bigger approval levers are D3 (the reviewer can experience it) and D2 (explain Stop up front).

---

## E. Alternative architectures

The UX to preserve: a **silent wrist vibration that keeps recurring until I'M UP on the iPhone**.

| # | Architecture | Alarms per morning | Preserved | Lost | Documented | Unverified |
|---|---|---|---|---|---|---|
| E0 | **Current**: 5 s × 30 min, 3 mornings (max 720 × 7) | 360 (max 720) | Everything; continuous stacked feel on the Watch (T4b) | Nothing | `.fixed` schedules; `maximumLimitReached` exists | 1,080+ held; behaviour under throttling (825427) |
| E1 | **Longer interval** (30–60 s) | 30–60 | Recurrence until I'M UP; silence | The "continuous" feel. Each Stop buys 30–60 s of quiet, which is enough to drift back to sleep for some people | Same APIs | Whether Watch haptics per alert are long enough to wake at 30–60 s spacing. T4b found 10–15 s "works", and shorter was better. |
| E2 | **Fewer mornings ahead** (1–2) | Same per morning | Everything on mornings that are armed | Robustness if the app isn't opened for 2+ days (the silent reminder covers it) | Same | None new. I'M UP already tops up. |
| E3 | **Countdown or snooze chain** (`postAlert` with a `.countdown` secondary button) | 1 | Silence; one alarm | **Automatic re-alert after Stop.** It re-fires only if the user taps Repeat or Snooze, and Stop ends it (A2). | Fully documented | n/a. **Does not meet the requirement.** |
| E4 | **stopIntent schedules the next alarm** only after a Stop | 1–2 | One alarm at a time; minimal footprint | **Fails open.** Any path where stopIntent doesn't run (C2: swipes, power button, notch, unlocked-in-use; Watch unknown) ends the morning. DTS: no atomic "schedule next, stop current" (B1); its guarantee is qualified "when the device is unlocked". | stopIntent exists; FAQ Q4 says it is called | Runs when the device is locked? Runs from a Watch Stop? Can it schedule from the background before first unlock? **Not acceptable as the sole mechanism.** |
| E5 | **Hybrid: a sparse pre-scheduled backbone with a dense head**, plus stopIntent top-ups that are best-effort only | e.g. 36 + 50 = **86** | Recurrence until I'M UP is guaranteed by the backbone (fails closed). Continuous feel in the first minutes. stopIntent can add a near-term alarm when it runs. | Continuous feel after the head, because the tail is every 30 s | Same APIs | Whether stopIntent top-ups run (C2). The design must not depend on them. Two code paths to test. |
| E6 | **watchOS companion with a smart-alarm `WKExtendedRuntimeSession`** | 0 AlarmKit alarms, or 1 as an iPhone fallback | True Watch haptics (`notifyUser` repeats "until … invalidates the session"); no iPhone mirroring dependency | **Stop on the Watch's system alert ends it** ("tap the Stop button to invalidate the session"; DTS 858200: no custom screen). **Ending only on the iPhone is impossible.** The session lasts 30 min at most and must be scheduled **from the Watch app while it is active**, at most 36 h ahead, one at a time, so the user must open the Watch app every 1–2 days. The intended use is heart-rate and motion monitoring, so a plain fixed alarm is a 2.5.1/2.5.4 fit question. | Fully documented (A6) | Whether App Review accepts smart-alarm sessions without heart-rate or motion logic. Sleep Cycle and Silent Alarm for Watch are live, but their API use is unknown. |

**[JUDGEMENT] on E6:** It is the most "intended" API for a silent wrist alarm. But it **breaks the core rule** (Stop on the Watch ends it) and adds a nightly Watch-side step. It also has its own 2.5.1 question unless the app really uses motion or heart-rate data. It is not a drop-in replacement. A combined design that runs the Watch session first and then a small AlarmKit backbone on the iPhone after the Watch Stop could restore "recurs until I'M UP". That is a v2 project.

---

## F. Recommendation for v1

**Keep the core design (E0's mechanism) but ship it as a bounded E5-style profile.** Every Stop is still followed by another silent alarm, and only I'M UP ends the morning. The volume drops by about 3–9×, and the app stays within the one device-verified count.

### F1. Parameters

| Setting | Now | v1 recommendation | Why |
|---|---|---|---|
| Default pattern | 5 s × 30 min = 360 | **Dense head, sparse tail:** every **10 s for the first 5 min** (30 alarms), then every **30 s to minute 20** (30 alarms) = **60 alarms over 20 min** | Keeps a near-continuous feel while the user is waking up, and keeps the stop-and-sleep window at 30 s or less. T4b: 10 s "works". |
| Simple alternative (if two segments are too much for v1) | n/a | Uniform **10 s × 20 min = 120** | One code path. 3× fewer alarms than now. |
| Interval options | 5–60 s | **10, 15, 20, 30 s.** Allow 5 s only as "Continuous" if duration ≤ 15 min (≤ 180) | Bounds the worst case |
| Duration options | 5–60 min | **10, 15, 20, 30 min** | Removes the 720-alarm combination |
| Per-morning cap | 720 | **180** | Half the verified count |
| Mornings ahead | default 3; 1–7 | **Default 2; options 1, 2, 3** | I'M UP already tops up daily, and the reminder covers gaps |
| **Total cap held by iOS** | 5,040 | **≤ 360**, enforced in `horizonBudget`: arm fewer mornings rather than exceed it | 360 is the only device-verified count (T9b) |
| stopIntent | logs only | Optionally, **best-effort**: if the next pre-scheduled alarm is more than 15 s away, schedule one extra alarm 10 s ahead. Never depend on it. Keep the ledger reconcile. | Tightens the gap when the intent does run; fails closed when it doesn't |
| Alert title | "WakeLock 1/360 · end it on iPhone" | **"WakeLock · open on iPhone to end"** (no counter) | Removes the visible count. It is honest and simpler. |
| Home status | "360 silent alarms verified" | **"Armed · next 2 mornings verified"** (count in Diagnostics) | Same |
| Sound | `silence.caf`, 29.0 s LPCM | Keep it. **Add a unit test that the file is under 30 s** and in a supported format. Remove the other variants (APP_REVIEW.md area 3). | Guards against the documented default-sound fallback |

**Before shipping, device-test:**

- the head and tail profile on the Watch (does 30 s still feel recurring?)
- whether `stopIntent` runs after a **Watch** Stop and after a **locked-iPhone** Stop (log it in Diagnostics)
- that 360 total holds across 2 mornings (D3 at the new cap)

### F2. Wording for the App Review notes (draft)

> **What WakeLock does.** WakeLock is a silent wake-up alarm for people who wear an Apple Watch. At the time the user picks, it vibrates the user's iPhone and the paired Apple Watch (through the system's alarm mirroring) without sound, and keeps re-alerting until the user opens WakeLock on the iPhone and taps I'M UP. Getting up to reach the phone is the point of the app.
>
> **How it uses AlarmKit.** Each wake-up is a short series of one-shot AlarmKit alarms (`Alarm.Schedule.fixed`) scheduled in advance: by default every 10 seconds for 5 minutes, then every 30 seconds until 20 minutes, which is 60 alarms. WakeLock never holds more than 360 alarms in total, and arms at most 3 mornings ahead. We use separate alarms because AlarmKit's repeating schedule has minute resolution and the countdown or snooze re-alert only runs if the user picks it. The system Stop control works normally and stops the current alarm. The next scheduled alarm follows a few seconds later, as the user chose. If iOS reports `maximumLimitReached`, WakeLock arms fewer alarms and tells the user. It never retries in a loop.
>
> **Silent sound.** AlarmKit has no vibration-only option, so each alarm uses a bundled sound file of silence (`silence.caf`, under 30 s, linear PCM). The alert's vibration is unchanged.
>
> **Background use.** Nothing runs when alarms fire; iOS presents them. Background App Refresh is used only to schedule future mornings.
>
> **How to stop it.** I'M UP in the app; Settings → Emergency Disarm; the "Open WakeLock" button on the alert; [the Siri shortcut, if shipped]; or turning off Alarms for WakeLock in iOS Settings, or deleting the app.
>
> **How to test.** An Apple Watch paired with "Mirror iPhone alerts" on is needed to feel the wrist vibration. On a device without a Watch, the iPhone vibrates silently. Open Settings → Run Quick Test (about 12 alarms in 15 seconds), press Stop on an alert to see the next one arrive, then tap I'M UP. A video of the Watch behaviour is attached: [link].

Also, per 2.5.1, state in the App Store description that it "uses iOS alarms (AlarmKit)".

### F3. If App Review objects anyway

**[JUDGEMENT]** These are the fallbacks, in the order they keep the most UX:

1. Uniform 30 s × 20 min (40 alarms, 1–2 mornings).
2. Add an optional audible "last-resort" alarm at the end of the sequence.
3. A watchOS smart-alarm companion in v2 (E6). It **gives up** "only the iPhone ends it" on the Watch side, unless it is backed by a small iPhone AlarmKit backbone.

Ask App Review for a call through App Store Connect rather than guessing which part was objected to.

---

## Sources

**Apple: guidelines and docs**
- App Review Guidelines: https://developer.apple.com/app-store/review/guidelines/
- AlarmKit: https://developer.apple.com/documentation/alarmkit
- Scheduling an alarm with AlarmKit (sample): https://developer.apple.com/documentation/alarmkit/scheduling-an-alarm-with-alarmkit
- `AlarmManager.AlarmConfiguration`: https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration
- `Alarm.Schedule.Relative`: https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum/relative
- `CountdownDuration.postAlert`: https://developer.apple.com/documentation/alarmkit/alarm/countdownduration-swift.struct/postalert
- `AlarmManager.countdown(id:)`: https://developer.apple.com/documentation/alarmkit/alarmmanager/countdown(id:)
- `SecondaryButtonBehavior`: https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct/secondarybuttonbehavior-swift.enum
- `maximumLimitReached`: https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmerror/maximumlimitreached
- `AlertConfiguration.AlertSound.named(_:)`: https://developer.apple.com/documentation/activitykit/alertconfiguration/alertsound/named(_:)
- `UNNotificationSound` (formats, 30 s rule): https://developer.apple.com/documentation/usernotifications/unnotificationsound
- WWDC25 session 230: https://developer.apple.com/videos/play/wwdc2025/230/
- Using extended runtime sessions: https://developer.apple.com/documentation/watchkit/using-extended-runtime-sessions
- `notifyUser(hapticType:repeatHandler:)`: https://developer.apple.com/documentation/watchkit/wkextendedruntimesession/notifyuser(haptictype:repeathandler:)
- `start(at:)`: https://developer.apple.com/documentation/watchkit/wkextendedruntimesession/start(at:)

**Apple staff on the forums**
- 797158 (FAQ), 852856 (sibling alarms), 833511 (persistent alarms → AlarmKit), 858200 (watchOS alarm UI, mirroring), 815064, 846063, 807752, 817926: `https://developer.apple.com/forums/thread/<id>`

**Third party**
- Forums: 825427, 842638, 849075, 849652, 787520, 796998, 768374
- https://github.com/shivam098/better-alarm-ios
- https://github.com/agawlbb/alarm-beans
- https://github.com/bannzai/Signalarm/pull/189
- https://github.com/ryakel/boomerang/pull/1066
- https://x.com/simonbs/status/1933874805067108653
- Alarmy help centre: https://alarmy-ios.zendesk.com/hc/en-us/articles/53760654821785--New-on-iOS-26-Alarmy-alarm-now-shows-on-your-Lock-Screen
- Beyond Alarm blog: https://beyondalarm.app/blog/iphone-alarm-not-going-off and https://beyondalarm.app/blog/alarmy-vs-beyond-alarm
- ByeBed: https://byebed.com/blog/best-mission-alarm-apps-2026/
- Rooster: https://apps.apple.com/app/id6791535362
- App Store listings named in C6, by id

**Not reachable from this environment** (network policy): apps.apple.com, mwm.ai, techcrunch.com, ltng.jp, beyondalarm.app, byebed.com, support.sleepcycle.com. Claims from these come only from search-result summaries and are marked as such. To verify them, allow these hosts in the session's network settings.
