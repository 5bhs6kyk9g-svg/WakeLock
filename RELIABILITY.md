# Reliability: how WakeLock works, what's guaranteed, what isn't

Every claim has a label:

| Label | Meaning |
|---|---|
| **[DOC]** | Apple: the AlarmKit FAQ by Apple DTS (https://developer.apple.com/forums/thread/797158) or another cited Apple source |
| **[SDK]** | Read directly from the iOS 27.2 SDK's AlarmKit interface |
| **[UNIT]** | Covered by the `swift test` suite |
| **[DEVICE ✓ date]** | Verified on your iPhone 15 Pro Max (iOS 27.2.1) and Apple Watch |
| **[REPORTED]** | Third-party developers, not Apple |
| **[UNVERIFIED]** | Needs a device test in [TESTING.md](TESTING.md) |

## The mechanism (unchanged from the working prototype)

- **Every vibration is a separate one-shot AlarmKit alarm** (`Alarm.Schedule.fixed(date)`) with its own ID. The default is one every 5 s for 30 min, which is 360 alarms. All of them sit in iOS before you go to sleep, and nothing at wake-up time depends on WakeLock running.
- **Silent:** each alarm uses a bundled sound file of digital silence (`silence.caf`), so AlarmKit's alert keeps its vibration without making a sound **[DEVICE ✓ 1 Dec 2026, T1]**.
  - AlarmKit has no vibration-only or mute option **[SDK]**. The only choices are `.default`, which is loud, or `.named(file)`.
  - v1.0 removes the loud option entirely and refuses to arm if the silent file is missing from the bundle, so AlarmKit can never fall back to its default tone.
- **Stopping doesn't end it:**
  - A physical button dismisses all *currently alerting* alarms **[DOC Q8]**, and the stop control stops only the alarm that's ringing **[DOC Q7]**.
  - The next alarm fires 5 s later.
  - At 5 s the alerts stack on the Watch like one continuous alarm. Stop on the Watch or the lock screen never ended a sequence **[DEVICE ✓ 1 Dec 2026, T4, T4b, T9b]**.
- **Only I'M UP ends it.**
  - It ends **one** sequence: the one ringing, else the one running, else the next one starting within the hour.
  - It stops anything ringing, cancels that sequence's remaining alarms, verifies none are left (and retries once if needed), and then arms upcoming mornings.
  - Separate later alarms (e.g. a 07:00 backup) are untouched.
  - **[DEVICE ✓ prototype T6; v1.0 UNVERIFIED]**

## Priority: is there anything stronger?

- **AlarmKit is already the alarm tier.** Its alarms break through **all Focus modes** **[DOC Q5]**. There's no priority, interruption-level or "critical" setting to raise **[SDK]**: `AlarmConfiguration` takes only a schedule, attributes, intents and a sound.
- **Critical Alerts** (a notification entitlement) needs Apple's approval and controls *sound* volume, so it wouldn't help a silent alarm. Notifications are also weaker than AlarmKit under Focus. WakeLock doesn't use notifications for waking; it uses only a silent *reminder* notification.
- **Two alarms at the same time from different apps:** Apple says there's "no way to guarantee which app or which alarm will win" **[DOC Q6]**. WakeLock fires every 5 s, so one lost alarm is covered by the next.

## Scenarios

| Scenario | What Apple says / how WakeLock handles it | Status |
|---|---|---|
| Sleep Focus, Do Not Disturb, other Focus | Breaks through all Focus modes **[DOC Q5]** | **[UNVERIFIED]** D5 |
| iPhone Silent mode | Not covered by the FAQ. The prototype tests ran with the iPhone in Silent mode (🔕 visible in your screenshot) and it vibrated silently | **[DEVICE ✓ 1 Dec 2026]** |
| iPhone haptics | Vibration follows iOS Sounds & Haptics settings **[REPORTED]**. Keep **Haptics: Always Play** on | setup step |
| Apple Watch Silent Mode | AlarmKit mirroring to the Watch isn't documented in the FAQ | **[UNVERIFIED]** D5 |
| Locked devices, screen off, wrist down | Watch got alarms with the iPhone locked in another room **[DEVICE ✓ T3]**. Wrist down with the screen off is untested | D5 |
| iPhone unlocked and in use | iOS shows alerts on the iPhone, not the Watch, while the iPhone is in use **[DEVICE ✓ observed 1 Dec]**. Overnight the iPhone is locked | by design |
| Low Power Mode | Not documented. No app code runs at wake time, so nothing of WakeLock's is throttled. WakeLock logs Low Power Mode changes | **[UNVERIFIED]** D6 |
| Overnight charging | Same as above | **[UNVERIFIED]** D6 |
| App in the background or force-quit, device restart | Alarms persist once scheduled, including after reboot, force quit and crash **[DOC Q2]** | **[UNVERIFIED]** D7 |
| No internet | AlarmKit is local, and WakeLock makes no network calls. Watch mirroring uses the local link | **[UNVERIFIED]** D8 |
| Native Clock alarm at the same time | Which alarm wins is non-deterministic **[DOC Q6]**. A button press on any alarm dismisses all *currently alerting* alarms **[DOC Q8]**, so it may clear the WakeLock stack, but the next WakeLock alarm still comes 5 s later. A Clock alarm is audible, so don't set one for the same time | **[UNVERIFIED]** D9 |
| Sleep Schedule wake-up alarm | Not covered by the FAQ. Same reasoning as Clock alarms. Turn off its *audible* alarm if you rely on WakeLock alone | **[UNVERIFIED]** D9 |
| Hidden or passcode-locked app | "Hidden or passcode required apps do not work with AlarmKit", and their alarms silently fail **[DOC Q3]**. Don't hide or lock WakeLock | rule |
| Alarms permission switched off | AlarmKit stops working for the app. WakeLock shows a red warning, refuses to show Armed, and the reminder notification says so | **[UNVERIFIED]** D10 |
| Watch taken off or turned off | Alerts go to the iPhone, which vibrates silently in another room, so you'd sleep through. This is an escape you accepted (prototype T5 skipped) | accepted |

## Recurring alarms without opening the app every evening

- AlarmKit's repeating schedule (`Alarm.Schedule.Relative`) has **hour and minute only, no seconds** **[SDK]**, so a 5-second sequence can't repeat by itself. WakeLock keeps a **rolling horizon** instead.
- **What's armed:** the next **3 mornings** are fully armed in iOS (1,080 alarms at the default). You can set 1–7 mornings in Settings → Upcoming.
- **When it tops up:**
  - every **I'M UP** (so the morning routine keeps it topped up)
  - app launch and every return to the foreground
  - any schedule or settings change
  - a time-zone change or significant time change
  - iOS Background App Refresh, which is opportunistic and not guaranteed
- **If you don't open WakeLock for 3 days**, the 4th morning isn't armed. A **silent reminder notification** arrives the evening before (10 h ahead) that morning.
- **iOS alarm limit:** Apple sets no fixed number, but the device may refuse with `maximumLimitReached` **[DOC Q1]**. WakeLock learns the limit and handles it like this:
  - it keeps the **next** morning even if partial, and warns in red with the exact count
  - it rolls back a partial *later* morning rather than leaving half of one armed
  - it arms fewer mornings ahead, and says so
  - 360 was accepted **[DEVICE ✓ T9b]**; 1,080 is **[UNVERIFIED]** D3
- **Daylight saving:** each morning's start is calculated in that day's UTC offset. A time skipped at spring-forward (e.g. 02:30) moves to 03:00, and a time repeated at fall-back uses its first occurrence **[UNIT]**.
- **Time-zone change:** the alarms for later mornings are re-created for the new local time on the next top-up **[UNIT]**. If the zone changes and WakeLock is never opened, the already-armed mornings still fire at the *old* absolute time. iOS sends a time-zone event when the app runs, and Background App Refresh may catch it. **[UNVERIFIED]**
- **No duplicates:**
  - identical or overlapping schedules (e.g. Daily 6:30 and Weekdays 6:30) merge into one sequence **[UNIT]**
  - every alarm is tracked in a ledger, and re-running the top-up schedules nothing new **[UNIT]**
  - alarms iOS holds that WakeLock didn't record (e.g. after a crash mid-arm) are cancelled and re-created, unless they're ringing or about to ring **[UNIT]**
- **A sequence that is ringing or due within 60 s is never touched** by a top-up, even if you edit or delete its schedule **[UNIT]**.
- **After I'M UP**, that morning's *time window* is marked dismissed. It's never re-armed, even if a settings or schedule change gives it a new identity, or if an arming pass was running at the same moment **[UNIT]**.
- **A running or due-within-60-s sequence is still topped up** (e.g. after Resume, or a partial first morning). Only fire dates more than 5 s ahead are added, so alarms already stopped never come back **[UNIT]**.
- **While anything is ringing, untracked alarms are never cleaned up** **[UNIT]**, and I'M UP is always available while anything rings.
- **Arming is crash- and lock-safe.** It runs as a background task and saves the ledger every 20 alarms, so alarms are never left untracked if iOS suspends the app mid-arm.
- **A learned iOS limit is re-checked after 24 h**, so the arm-ahead horizon can't shrink permanently.

## Reliability safeguards

| Requirement | Implementation |
|---|---|
| Verify every requested alarm was scheduled | After every top-up, WakeLock re-reads `AlarmManager.alarms` and counts that morning's alarms that iOS actually holds. The home screen shows "360 silent alarms verified" |
| Never show Armed if scheduling failed | **Armed** only shows when the next morning's verified count equals its expected count. Otherwise it shows **Incomplete** or **Not armed** in red |
| Missing permissions | The Alarms and Notifications status is shown, with a red warning and a button to open iOS Settings |
| Incomplete sequences | A red warning with the count, and a silent reminder notification |
| No orphaned or duplicate alarms | Ledger plus reconciler (see above) |
| Reliable cancellation | I'M UP stops the ringing alarms, cancels the rest, re-reads iOS to verify, and retries once. If anything is left, it tells you to use Emergency disarm |
| Partial scheduling failure | The next morning is kept if partial and flagged. Later partial mornings are rolled back. Up to 5 non-limit errors are tolerated per pass |
| Upcoming alarm not armed | Red warning in the app, plus a silent reminder the evening before |
| Emergency dismissal | Emergency disarm does two sweeps over everything iOS holds, verifies, and pauses automatic arming until you resume. Outside the app: turn off Alarms for WakeLock in iOS Settings or delete the app (whether turning Alarms off removes pending alarms is unverified, D10) |
| Never audible | No loud sound option exists. Arming is refused if the silent file is missing. The reminder notification has no sound |

## Battery and resources
- **Overnight:** no WakeLock code runs. iOS holds the alarms and fires them, so standby drain should be normal until the alarm starts.
- **During a 30-minute sequence:** iOS presents 360 alerts and mirrors them to the Watch. The cost is mostly the Watch's haptic motor and screen wakes. Measure it in D4/T10.
- **Arming:** happens while the app is open, after I'M UP. Each morning is up to 360 `schedule` calls; the prototype armed 360 in a few seconds **[DEVICE ✓ T9b]**.
- **Storage:** the ledger is about 70 KB for 1,080 alarms, and the diagnostics log is capped at 2 MB.
- **Background:** at most one opportunistic Background App Refresh every 3 h or more, which iOS decides.

## Signing
- **Team:** the paid team U3SZLD2NU2, with automatic signing.
- **Bundle ID:** WakeLock's own, `com.wakelock.app74fca0`, using the team's development profile.
  - It needs no capabilities.
  - It doesn't use or modify any other app's identifiers, profiles or settings.
- **Expiry:** the development profile expires 1 Dec 2027, and the signing certificate expires **3 Oct 2027**. That replaces the 7-day free-account expiry.
- **The old prototype**, `com.wakelock.proto.app74fca0` on the Personal Team, is a separate app. Delete it from the phone.

## Remaining limitations
- If you don't open WakeLock for more mornings than it keeps armed, later mornings aren't armed. A silent reminder warns you.
- Removing or turning off the Watch sends the silent alerts to the iPhone, so you'd sleep through. You accepted this.
- Behaviour alongside Clock or Sleep Schedule alarms, under Low Power Mode, and with the Watch in Silent Mode isn't documented by Apple. It needs the device tests.
- Whether iOS accepts 1,080 or more alarms at once is unknown. WakeLock adapts if it doesn't.
- The stop intent is used only for logging. It reportedly doesn't run in every dismissal path **[REPORTED: thread 815064]**, and nothing depends on it.
- Custom sounds reportedly don't loop **[REPORTED: thread 802620 comment]**. At 5 s spacing that doesn't matter.
