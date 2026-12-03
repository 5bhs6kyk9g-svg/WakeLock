# v1.2 Integrated Home: bedtime countdown, hold to end, sleep dial

Date: 3 Dec 2026. Branch: `feature/v1.2-on-rc`. Figma reference (read-only): file `kRpPfjkCd5cCK4gwg3o3wq`, page 83:6 "12 · Integrated Home (sleep dial)".
- Main frames: Evening 84:6, Wind-down 84:306, Ringing 85:183, After I'M UP 85:306.
- Sheets: Sleep target 86:386, Reminders 86:478, Adherence detail 86:542.
- Edge cases: 87:441, 87:512, 87:574, 87:644, 87:718.

**Not compiled.** There is no Swift compiler in the authoring environment. Every file passes `scripts/swift_syntax_check.py` (tree-sitter, syntax only). The first Xcode build must be run before any device test. Uncertain APIs are listed in §7.

## 0. Owner changes this implements (verbatim)

> "I don't want a I'M IN BED button because the whole point is to have your phone OUTSIDE your bedroom, I'd like a notification to wind down, and a Dynamic Island timer counting down to your bedtime, also a live activity one on the lock screen of your phone. Also a live activity on lock screen when the alarm is going off but u have to tap it and go into the app, then u have to hold a pill button for like 5 seconds [to end the morning]."

Owner decisions (3 Dec 2026):
- Times follow the device locale.
- Bedtime and wake streaks are separate.
- Wind-down: one offset (15/30/45/60 min, default 30) plus a bedtime reminder toggle.
- Target 6–10 h in 15-min steps. Dragging the moon snaps to 5 min.
- A legacy bedtime of exactly wake − 8 h is treated as recommended.
- DST: bedtimes are clock times.

## 1. What was built

| Area | Files | Notes |
|---|---|---|
| Hold-to-end rules (pure) | `Shared/Core/HoldToEnd.swift` | 5 s continuous press. An early release resets and never ends anything. A cancelled gesture never completes. Unit tests are in `HomeV12Tests`. |
| Hold pill (UI) | `WakeLock/Views/HoldToEndPill.swift` | "Hold to end · I'M UP" (or "I'M HERE" for Work Lock). Ember fill shows progress, with "Keep holding · N". Light haptic on press, success haptic on completion. VoiceOver: default action and a named "End morning" action, then a confirmation alert. Visually distinct from Emergency disarm (red, 3 s, behind the gear), which is unchanged. |
| Bedtime countdown rules (pure) | `Shared/Core/BedtimeCountdown.swift` | Decides start now / schedule at wind-down / keep / end (§3). Unit tests are in `HomeV12Tests`. |
| Bedtime countdown Live Activity | `Shared/BedtimeActivityAttributes.swift` (app + widget), `WakeLock/Sleep/BedtimeActivityController.swift`, `WakeLockWidget/BedtimeCountdownLiveActivity.swift` | Lock Screen: "BED IN 1:05:12", bedtime, sleep and wake time, and "Phone stays outside the bedroom." Dynamic Island: compact moon plus timer, minimal moon, expanded layout. Tapping opens `wakelock://home`. At bedtime it goes stale and shows "Bedtime · Lights out" (no red). |
| Alarm Live Activity tap | `WakeLockWidget/WakeLockWidget.swift` | `.widgetURL(wakelock://ringing)` on the Lock Screen view and the Dynamic Island. The "Open" button (`OpenWakeLockIntent`) and system Stop are unchanged. |
| Deep links | `WakeLock/Views/AppRouter.swift`, `WakeLockApp.onOpenURL` | `wakelock://ringing` and `wakelock://home` close Settings, sheets and editors. Every other URL still goes to `AlarmEngine.handle(url:)` (Desk pairing and codes). Home also closes everything when the alarm starts. |
| Check-in removed | `AlarmEngine+Sleep.swift`, `Shared/Core/Adherence.swift`, `CommitmentsPreview.swift`, `SleepSettingsViews.swift` | `checkInTarget`, `checkInForBed`, `hasCheckedIn` and `BedtimeCheckInSection` are gone. Bedtime is resolved from Apple Health only, otherwise it is "Not verified", which never breaks a streak. Old `checkIn` records still decode and display (tested). |
| Integrated Home | `WakeLock/Views/HomeSleepViews.swift`, `WakeLock/Views/HomeView.swift` | See below. |
| Sheets | `WakeLock/Sleep/SleepSheets.swift` | Sleep target (86:386) and Reminders (86:478). Reminders includes a "Bedtime countdown" toggle. |
| Sleep record | `WakeLock/Sleep/AdherenceView.swift` | Restyled to 86:542. Covers Both/Bedtime/Wake-up, bed and wake streaks, on-time %, average asleep and up times, this week, a month calendar (a moon dot and a sun dot per day), the legend and All records. |
| Editor dial (L1) | `WakeLock/Sleep/SleepWheel.swift` (restyled), `ScheduleEditorView.swift` | The editor shows the dial with both handles and a "Recommended / Your own bedtime · Reset" row. The time picker stays as the accessible fallback. A bedtime outside 6–10 h cannot be saved. |
| Settings (L10, L11) | `SettingsView.swift`, `CommitmentsPreview.swift` | "Commitments · preview" is gone. The new groups are:<ul><li>**Sleep**: target, wind-down & reminders, bedtime countdown, sleep record, Apple Health, Sleep Focus.</li><li>**Distraction blocking**.</li><li>**Desk Lock**.</li><li>**Advanced › Device tests**.</li></ul> |
| Onboarding test | `OnboardingView.swift` | The test alarm ends with the same hold pill. |
| Xcode project | `scripts/add_home_v12_to_project.rb` (idempotent, already run) | Adds the new app files, plus `BedtimeActivityAttributes.swift` and `BedtimeCountdownLiveActivity.swift` to the widget. `NSSupportsLiveActivities` is already `true` in `WakeLock/Info.plist`. |

**Home layouts** (`HomeModel.integrated`):
- **Evening, locked in or locking in** (84:6, 84:306). Shows:
  - the readiness pill and the gear in the nav;
  - tonight's dial, where the moon is draggable and a tap opens Sleep target;
  - Recommended bedtime and Wake-up alarm columns;
  - the Wind-down row, which opens Reminders;
  - "Mornings · armed through …" and the chips (badges and "Bed 8:45 pm · 8 h", L5, L6);
  - the streak card, which opens the Sleep record;
  - the hold pill, locked, at the bottom.
- **Wind-down phase**: "BED IN" in the dial centre, "Wind-down has started", a pill reading "countdown on your Lock Screen", and the Health line ("No check-in …").
- **Edge cases**:
  - Different wake time tonight: a note (87:441).
  - No alarm tomorrow: an inactive dashed dial with "Set an alarm" and the next alarm (87:512).
  - Bedtime passed: "IF YOU SLEEP NOW 6 h 40" and calm copy, no red or shaming (87:574).
  - A later alarm the same morning: a hollow ring on the dial, with rows "sets bedtime" and "doesn't move it" (87:644).
  - Without Apple Health: "Not verified" copy (87:718).
- **Ringing** (85:183): the RC hero and comb, the notice "Stopping a pulse on your Watch won't end the morning. Hold the button below for 5 seconds when you're up.", the **Last night** card (Health only), and the hold pill.
- **Desk Lock**:
  - inline `DeskEndPanel` (L9);
  - "Desk Lock · label" eyebrow and the ringing hero "Get to your desk · ringing for m:ss" (L8);
  - "I'M HERE" for Work Lock sessions (L7).
- **After I'M UP** (85:306): You're up, plus these rows: Wake-up kept, Bedtime last night (Health or Not verified), Streaks, Tonight, Next alarm and Locked in ahead. A "See your sleep record" link follows.
- **Problem states** (needs permission, partial, not armed, paused), **no alarms** and **the hour before the alarm**: unchanged RC layout.

**Moon drag on Home.**
- In recommended mode, the drag sets the **target** (wake − bedtime, snapped to 15 min), as Figma 86:386 describes.
- With "Set my own bedtime", the drag sets that wake-up's manual bedtime (5-min steps).
- A drag outside 6–10 h springs back with a banner.
- VoiceOver: an adjustable action moves the bedtime by 5 min.

## 2. Research: how to show a countdown to bedtime

The question: can a Live Activity show a countdown to bedtime on the Lock Screen and in the Dynamic Island, while the phone sits outside the bedroom and the app is closed?

| Finding | Source |
|---|---|
| An app can start a Live Activity only while it is in the foreground. The exceptions are ActivityKit push-to-start, and a `LiveActivityIntent` the system runs for a user action (a widget button, Shortcut, Siri). A background task, a local notification or BGAppRefresh cannot start one. | [Displaying live data with Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities); [LiveActivityIntent](https://developer.apple.com/documentation/appintents/liveactivityintent); Apple DTS on the developer forums, [thread 818467](https://developer.apple.com/forums/thread/818467) |
| Push-to-start needs a server that sends APNs pushes with the push-to-start token. WakeLock has no server (privacy promise, no accounts), so this is ruled out. | [Starting and updating Live Activities with ActivityKit push notifications](https://developer.apple.com/documentation/activitykit/starting-and-updating-live-activities-with-activitykit-push-notifications) |
| **iOS 26: scheduled Live Activities.** `Activity.request(attributes:content:pushType:style:alertConfiguration:start:)` takes a future `start` date. The system starts the activity at that time even if the app is not running, and alerts with the given `AlertConfiguration`. A scheduled activity counts toward the app's activity limit. | [Activity.request(attributes:content:pushType:style:alertConfiguration:start:)](https://developer.apple.com/documentation/activitykit/activity/request(attributes:content:pushtype:style:alertconfiguration:start:)); WWDC25 "What's new in widgets" |
| A Live Activity can be active for at most 8 hours. After it ends it can stay on the Lock Screen for up to 4 more hours (12 h in all). | [Displaying live data with Live Activities](https://developer.apple.com/documentation/activitykit/displaying-live-data-with-live-activities) |
| `Text(timerInterval:countsDown:showsHours:)` counts down on its own. The activity needs no updates (and so no background work or push budget). | [Text init(timerInterval:pauseTime:countsDown:showsHours:)](https://developer.apple.com/documentation/swiftui/text/init(timerinterval:pausetime:countsdown:showshours:)) |
| `ActivityContent(state:staleDate:relevanceScore:)`. After `staleDate` the widget sees `context.isStale` and can change its UI. When several activities are live, `relevanceScore` decides which one the Dynamic Island shows. | [ActivityContent](https://developer.apple.com/documentation/activitykit/activitycontent) |
| `widgetURL(_:)` sets the URL that opens the app when the Live Activity is tapped. | [widgetURL(_:)](https://developer.apple.com/documentation/swiftui/view/widgeturl(_:)) |
| **AlarmKit countdown** (`Alarm.CountdownDuration(preAlert:postAlert:)`) shows a system countdown UI in a Live Activity, but it **ends in a full alarm alert** (and is mirrored to the Watch). It also uses the alarm budget that the morning sequence needs. It is rejected for bedtime: the owner wants a quiet countdown, not another alarm. | [AlarmKit](https://developer.apple.com/documentation/alarmkit); [Alarm.CountdownDuration](https://developer.apple.com/documentation/alarmkit/alarm/countdownduration); WWDC25 "Wake up to the AlarmKit API" |
| AlarmKit draws its alert itself (title, Stop, secondary button). The widget extension customises the non-alerting presentations. The secondary button with an `openAppWhenRun` intent opens the app; this is WakeLock's existing "Open". | [AlarmKit](https://developer.apple.com/documentation/alarmkit); [AlarmPresentation](https://developer.apple.com/documentation/alarmkit/alarmpresentation) |
| Design guidance: Live Activities are for tasks with a clear start and end, should be glanceable, and should not repeat what a notification says. | [HIG: Live Activities](https://developer.apple.com/design/human-interface-guidelines/live-activities) |

## 3. Chosen approach

**Bedtime countdown**, a separate `BedtimeActivityAttributes` that is never an alarm:
1. **Foreground start.** Every time WakeLock is opened (and on every reconcile), `refreshSleep()` → `syncBedtimeCountdown()` runs the pure `BedtimeCountdown.decide`:
   - If tonight's bedtime is at most **4 h** away, the countdown starts **now**. It counts from now, or from the wind-down start if that is later.
2. **Scheduled start (iOS 26).** If bedtime is further away and wind-down is on, the activity is **scheduled** for the wind-down time with `request(…start:)`. Its `AlertConfiguration` ("Wind down · Bed at 8:45 pm. Phone stays outside the bedroom.") is what lights the screen at wind-down.
3. **The wind-down notification stays.** It is the existing silent local notification. If the system did not start the activity (Live Activities off, scheduling unsupported or failed), tapping the notification opens WakeLock, and that starts the countdown (step 1).
4. **Ending.** Ended activities are dismissed at once.
   - All are ended when any of these holds: the countdown is switched off; a morning is ringing or running; no wake-up is due; the bedtime passed; or the plan changed (a different bedtime replaces the old activity, duplicates are ended). This happens on every foreground and every reconcile, including background refresh.
   - Ending works from the background. The system's 8 h cap is the backstop.
   - At bedtime the activity goes **stale** (`staleDate = bedtime`) and shows "Bedtime · Lights out".
5. `relevanceScore` is low (1). The alarm's own Live Activity therefore wins the Dynamic Island if both exist.
6. **Switches.** Settings › Sleep › Bedtime countdown, or the Reminders sheet. The countdown is also off when iOS has Live Activities off for WakeLock; the Reminders sheet then says so.

Known limitation (device test H3): with a target under 8 h, if WakeLock is not opened after bedtime, a stale countdown can still be on the Lock Screen near wake time (up to 8 h after it started, plus the system's dismissal window). The next foreground or reconcile ends it.

**Ringing.**
- **Tap → app.** Tapping the alarm Live Activity opens `wakelock://ringing`, which closes everything and shows the ringing Home.
- **Open and Stop stay as they are.**
  - Open opens the app and stops only its own alert.
  - System Stop ends one pulse.
- **Hold to end.** In the app, the morning ends only with the 5 s **Hold to end · I'M UP**.
- **VoiceOver.** "End morning" asks for confirmation.
- **Desk Lock** still needs Mac proof.
- **Emergency disarm** (3 s hold behind the gear) is unchanged.

**End paths on the RC, and what changed:**

| RC end path | v1.2 Integrated Home |
|---|---|
| Slide to wake (drag) | **Replaced** by Hold to end (5 s) |
| Double-tap on the slide track | **Removed** (would bypass the hold) |
| Slide's VoiceOver activate action | **Replaced** by "End morning" plus a confirmation alert |
| "I'M UP" text button (single tap) | **Removed** (would bypass the hold) |
| Alarm alert "Open" (`OpenWakeLockIntent`) | Unchanged: opens the app, stops only its own alert |
| System Stop on the alert / Watch | Unchanged: ends one pulse |
| Emergency disarm (red, 3 s, Settings / after a failed I'M UP) | Unchanged |
| Desk Lock: Mac code / QR / LAN / emergency override | Unchanged; the panel is now inline on Home (L9) |
| Hour-before "End early?" confirmation | Unchanged; it now follows the hold |

## 4. Device test plan

Run on an iPhone with iOS 26.1 or later and a paired Apple Watch, from a clean build of this branch. Before H1, run the RC regression tests (§5).

| # | Test | Pass |
|---|---|---|
| H1 | **Ringing → tap the Lock Screen Live Activity.** Arm a quick test (Settings › Advanced › Device tests), lock the phone, wait for the pulses, then tap the alarm Live Activity (not the buttons). Repeat with Settings open in WakeLock before locking. | WakeLock opens on the ringing Home with nothing covering it: the Last night card and "Hold to end · I'M UP". Stop still ends only one pulse. Open still opens the app. |
| H2 | **Hold to end.** While ringing:<ol><li>hold 2 s and release;</li><li>hold, slide your finger off the pill, keep holding;</li><li>hold 5 s.</li></ol> | (1) The fill resets and the pulses continue. (2) It does not end early, and keeps counting while the finger stays down. (3) A success haptic, "You're up", the morning ends, and the next morning stays locked in (Readiness). |
| H3 | **Bedtime countdown, foreground start.** Set an alarm and target so that tonight's bedtime is about 1 h away (e.g. alarm = now + 9 h with an 8 h target). Open WakeLock, then lock the phone. | "BED IN 0:59:…" appears on the Lock Screen, and the compact moon plus timer in the Dynamic Island. A tap opens Home. At bedtime it reads "Bedtime · Lights out". Opening WakeLock after bedtime removes it. |
| H4 | **Scheduled start at wind-down** (iOS 26 `start:`). Bedtime about 5 h away, wind-down 30 min. Open WakeLock once, then don't open it again. | At wind-down the system shows the "Wind down" alert, and the countdown appears without opening the app. Record in the diagnostic log whether "scheduled" was logged. If it never appears, the fallback is the wind-down notification → tap → countdown. |
| H5 | **No check-in, Health only.** With Apple Health off, sleep through a night; then turn Health on for another night. | No "I'm in bed" anywhere. Without Health: "Not verified", and the bed streak is unchanged. With Health: "Asleep by …" in the Last night card and After I'M UP; the bed and wake streaks move separately. |
| H6 | **Sheets and dial.** Drag the moon on Home in recommended mode; then choose "Set my own bedtime" and drag again; drag beyond 10 h. Open the alarm editor and drag both handles, then Reset. Change the wind-down offset to 45 min in Reminders. Repeat with the device set to 24-hour time. | Recommended: the target changes in 15-min steps. Own: the bedtime moves in 5-min steps. Beyond 10 h: it springs back with a banner. Editor: "Recommended / Your own bedtime · Reset" works, and out-of-range cannot be saved. The wind-down row and the notification preview show the new time. Times follow 12/24 h. |
| H7 | **VoiceOver and Desk Lock.** VoiceOver on: while ringing, use the "End morning" action. Then a Work Lock / Desk Lock session due within the hour. | VoiceOver: a confirmation alert "End this morning?", and only "End morning" ends it. Desk: "Desk Lock · label" eyebrow; while ringing, "Get to your desk · ringing for m:ss" and the inline Mac panel; there is no hold pill for a Mac-only session. A Work Lock iPhone session says "I'M HERE". |

## 5. Regression checklist (FEATURE_AUDIT §6)

Engine files (`Shared/Core/{Planner,Reconciler,WakeModels}.swift`, `SoundOption.swift`, `Shared/StopWakeAlarmIntent.swift`) are **unchanged**. `WakeLock/AlarmEngine.swift` changed **only in user-facing strings**:
- the alarm alert title "… open WakeLock and hold to end";
- the quick-test and escalation-test banners "Hold I'M UP to end them".

`Shared/OpenWakeLockIntent.swift` changed **only in a comment and its description**. The alarm alert title is not part of an occurrence key, so no re-arm is triggered. Already-armed alarms keep the old title until they are next re-armed.

| Behaviour (§6) | Status after this change |
|---|---|
| 5 s silent pulses; counts; spacing | Untouched (Planner) |
| Silent unless opted in; escalation | Untouched |
| Stop ends one pulse; Open stops only its alert | Untouched intents. Device: H1 |
| I'M UP ends only this morning and keeps the next | Same `engine.imUp()`; only the trigger changed (hold). Device: H2 |
| Repeat-press guard; arming race | Untouched; the pill is also disabled while `ending` |
| Dismissed morning never re-armed | Untouched |
| Untracked ringing alarms can be ended | The hold pill shows while ringing even without a tracked occurrence (`untrackedRinging`), as the slide did |
| Running sequence never touched by editing | Untouched. The editor's bedtime changes don't affect alarm keys |
| Late start, budget, overlap merge, orphans | Untouched |
| Emergency disarm | Unchanged UI and engine |
| "Armed" only when truly armed; coverage | Untouched; coverage is shown as "Mornings · armed through …" on the integrated Home and as the warning line when there is a gap |
| DST, time zones | Bedtimes stay clock times (`SleepTargetTests`) |
| Upgrade migration | Legacy wake − 8 h bedtime becomes recommended (`SleepTargetTests`); old check-in records decode (`HomeV12Tests`) |
| Sleep, adherence, Desk rules | `HomeV12Tests` (Health-only bedtime, separate streaks), `SleepTargetTests`, existing `CommitmentTests` and `DeskLockTests` |

Unit tests added: `Tests/WakeLockCoreTests/HomeV12Tests.swift`, covering:
- hold-to-end;
- countdown decisions (start within 4 h, schedule at wind-down, keep, dedupe, replace, end for a morning, a passed bedtime, disabled or no plan);
- Health-only adherence and separate streaks;
- old record decoding;
- wind-down copy and `SleepPlan.compact`.

`SleepTargetTests` was updated for the legacy-default decision. Run `swift test` and `scripts/rc_check.sh` on a Mac; there is no Swift toolchain here.

Then re-run the device-only checks: QUICKSTART §2–4 (now with "hold I'M UP"), V1_2 §7 C0–C14, DL1–DL10, L1, L2.

## 6. What's intentionally not done

- No push server (push-to-start ruled out).
- No AlarmKit countdown for bedtime.
- The Blocking, Health and Desk Lock settings screens are still system Forms on the Signature tokens (no Figma frames for them on page 83:6).
- `DeskSessionSheet` remains in `CommitmentsPreview.swift` but is no longer opened from Home.

## 7. Uncertain APIs (check on the first Xcode build and device)

- `Activity.request(attributes:content:pushType:style:alertConfiguration:start:)` (iOS 26): the exact label set, whether `style: .standard` is required, and that it throws rather than silently ignoring a past `start`.
- `AlertConfiguration(title:body:sound: .default)`: the initialiser takes `LocalizedStringResource` and `AlertConfiguration.AlertSound`. A string interpolation may need `LocalizedStringResource(stringLiteral:)`.
- `ActivityState.pending` (scheduled, not started yet): the case name, and whether `end(_:dismissalPolicy:)` cancels a pending activity.
- Whether the system honours `.widgetURL` on the AlarmKit `AlarmAttributes` activity while the alert itself is showing. AlarmKit draws the alert, so the tap may only apply to our non-alert presentation. The "Open" button remains the guaranteed path. Device test H1.
- `Text(timerInterval:countsDown:showsHours:)`: the `pauseTime:` default argument is assumed.
- `.gesture(_:including:)` with `GestureMask` on the dial; `sensoryFeedback(.impact(weight: .light), trigger:)`.
- `accessibilityAdjustableAction` on the dial combined with `.accessibilityElement(children: .ignore)`.
