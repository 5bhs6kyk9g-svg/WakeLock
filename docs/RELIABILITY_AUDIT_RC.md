# Reliability audit: release candidate (2 Dec 2026)

**Branch:** `design/signature-reliability`, built on `design/signature` (`ea7e2e1`).
**Scope:** `WakeLock/AlarmEngine.swift`, `Shared/**`, `WakeLock/SoundOption.swift`, `Tests/**`. No file in `WakeLock/Views/` or `WakeLockApp.swift` was touched.
**Mechanism:** unchanged and protected. It is still one silent `.fixed(date)` AlarmKit alarm every 5 s for 30 min (360 per morning), 2 mornings ahead (at most 720 pending), and only I'M UP on the iPhone ends a morning.

> **Not compiled and not run.** This environment has no Swift toolchain. `scripts/swift_syntax_check.py` reports 0 issues. Before merging:
> 1. Run `swift test`. The suite now has 88 tests: 44 existing plus 44 new.
> 2. Do an Xcode device build with 0 errors and 0 warnings.
> 3. Run P1–P4 from the physical test list at the end.
>
> Uncertain-compile spots are listed in [§7](#7-uncertain-compile-spots).

**Labels:**
- **[DOC]**: Apple documentation or the AlarmKit FAQ ([thread 797158](https://developer.apple.com/forums/thread/797158))
- **[STAFF]**: an Apple employee on the forums
- **[REPORTED]**: a third-party developer report
- **[CODE]**: this repository
- **[UNIT]**: covered by a unit test
- **[DEVICE ✓]**: verified on the real iPhone and Watch
- **[UNVERIFIED]**: needs a device test

## 1. Commits on this branch

| Commit | What |
|---|---|
| `70f79b9` | Core: pure I'M UP decision (`endTarget`, `endPlan`, `isRepeatPress`), `coverage`, midnight-crossing sequences, tolerant `ArmedOccurrence` decoding, plus 44 tests |
| `7d785a9` | Engine: truthful status when permission is revoked, safer I'M UP, Quick test and disarm, per-alarm silent check, re-arm ordering, limit expiry, background-task end, new additive API |
| `56230ee` | DiagnosticLog: one cached formatter |
| (this doc) | `docs/RELIABILITY_AUDIT_RC.md` |

**Public API:** the UI depends only on existing names, labels and published properties, and all of them are unchanged. The additions are `coverage(now:) -> Coverage`, `@Published systemReadFailed`, and the warning ids `"unverified"` and `"gap"`. `HomeStatus` has **no** new case, so the existing exhaustive `switch` statements still compile.

## 2. Scenario table

Line numbers refer to this branch. "Device test" IDs are T* from [DEVICE_TEST_PLAN.md](DEVICE_TEST_PLAN.md) or P* from §6.

| # | Scenario | Expected behaviour | Evidence | Risk | Fix status | Device test |
|---|---|---|---|---|---|---|
| 1 | **AlarmKit scheduling** | Each fire date is its own `.fixed` alarm with its own UUID and is tracked in the ledger. The ledger is saved every 20 alarms. | `AlarmEngine.swift:476-570` (`apply`), `:573` (`configuration`). Already **[DEVICE ✓]** overnight | Low | OK. The background-task expiration handler now ends the task (`:484-489`), so iOS suspends the app instead of killing it | T1 |
| 2 | **Silent audio, never loud** | There is no `.default` path. Arming is refused if the file isn't in the bundle. | `SoundOption.swift:31-34` (`.named` only, `isBundled`). The gate is checked once per pass (`:412`), **and now before every single schedule call** (`:505`), so a sound change mid-pass can't hand AlarmKit a missing file. Quick test is gated too (`:712`). Every bundled file was measured from its header at < 30 s (silence.caf 29.0 s, silence_6s.caf 6.0 s), inside the documented 30 s rule for notification sounds | Low | **Enforced. Hardened in `7d785a9`** | T10 |
| 3 | **Watch mirroring** | A mirrored iPhone alert, only if the user allows mirroring. There is no Watch-side code. | **[STAFF]** thread 858200: "mirrored … as a standard alert … *if the user allows the mirroring*". **[DOC]** WWDC25-230: "right on Apple Watch, if it's paired to iPhone when the alarm fires" | **High if off** (silent failure, undetectable) | Can't be fixed in code. **UI requirement U3** | P3 |
| 4 | **Sleep Focus / DND** | Alarms break through. | **[DOC Q5]** "AlarmKit alarms can break through all focus modes". **[DEVICE ✓]** overnight | Low | OK | T1 |
| 5 | **iPhone Silent mode** | Alarms vibrate silently. | **[DEVICE ✓ 1 Dec]** | Low | OK | T1 |
| 6 | **iPhone unlocked and in use at alarm time** | The alert shows on the iPhone, not the Watch. One short vibration is reported. | **[REPORTED]** [thread 808260](https://developer.apple.com/forums/thread/808260): "when the screen is already on and unlocked, it only gives a single short vibration" | Low (overnight the phone is locked) | Documented | P6 |
| 7 | **Native Clock alarm in the same minute** | Non-deterministic. See §3. | **[DOC Q6]**, **[REPORTED]** 855535 | **Medium** | Documented. **UI requirement U4** | P2 |
| 8 | **Recurring schedules** | Rolling horizon of 2 occurrences, re-planned in each day's own UTC offset. | `Planner.swift:59-92`. **[UNIT]** daily, weekday, weekend, custom and one-off tests | Low | OK. Sequences that cross midnight now stay planned (`Planner.swift:59`, offset −1) | T9 |
| 9 | **Background refresh** | Opportunistic, no earlier than 3 h. Off in Low Power Mode, off when force-quit, off if disabled. | `:894` (`submitBackgroundRefresh`), `WakeLockApp.swift` `.backgroundTask(.appRefresh)`, `Info.plist` (`fetch`, `wakelock.refresh`) | Medium (not guaranteed) | Documented. **U1/U2** | T9 |
| 10 | **Force-quit** | Already-scheduled alarms still fire. Background refresh stops until the next launch. | **[DOC Q2]** | Low for armed mornings; medium for replenishment | OK. **U2** | T2 |
| 11 | **Restart, including before first unlock** | Alarms persist **[DOC Q2]**. If the process starts before first unlock, nothing is cancelled or armed until the saved state is readable. | `:89`, `:122`, `:144-155`, `:388-392`. Edits now also re-read state first (`:219` and the other edit paths) | Medium (whether alarms fire before first unlock is undocumented) | Guarded. Edits are hardened | T3 |
| 12 | **Low Power Mode** | Alarms fire. Background refresh pauses. The change is logged (`:186`). | No WakeLock code runs at fire time | Low | OK | T5 |
| 13 | **Offline** | No network code. AlarmKit is local, and mirroring uses Bluetooth or local Wi-Fi. | **[CODE]**: no URLSession anywhere | Low | OK | T1 (Wi-Fi off) |
| 14 | **Time-zone change** | Reconcile on `NSSystemTimeZoneDidChange` and significant time change (`:183-184`). Future mornings are re-keyed and re-armed for the new local time. A running morning is left to finish. | **[UNIT]** `testTravelToAnotherZoneKeepsLocalWakeTime`, `testTimeZoneChangeReplacesFutureOccurrences` | Medium. If WakeLock doesn't run after the change, armed mornings fire at the **old** absolute time. On travel day you may be woken twice | Documented. **U5** | P5 |
| 15 | **DST, including a wake time inside the gap** | Each morning resolves in its own offset. A skipped time moves to the first valid time (02:30 → 03:00). A repeated time uses its first occurrence. A sequence spanning the jump keeps 5 s absolute spacing and 30 real minutes. | `Planner.swift:89-92`. **[UNIT]** Sydney plus 4 new US tests | Low | OK | none needed |
| 16 | **Manual clock change** | iOS posts a significant time change, and WakeLock re-plans. **[REPORTED]** [thread 812784](https://developer.apple.com/forums/thread/812784): a `.fixed` alarm whose time had passed did not ring after the clock was set back | Low (manual clock changes are rare) | Documented | none |
| 17 | **Editing an alarm after it's armed** | Future mornings are re-keyed: old ones cancelled, new ones armed. A morning ringing or due within 60 s is never touched, even by delete. A label-only edit changes nothing. | `Reconciler.swift:182-194`. **[UNIT]** `testEditingTheTimeGivesNewKeysAndDates`, `testEditingOnlyTheLabelKeepsKeys`, `testRunningOccurrenceIsNeverTouched` | Low | OK | T8 |
| 18 | **Changing settings during an active sequence** | The running copy is kept and only extended. There are no duplicate fire dates. I'M UP ends both copies. A sound change re-arms only mornings starting more than 60 s ahead. | `Reconciler.swift:196-218`. Sound re-arm `:419-431`. **[UNIT]** `testKeyChangeMidSequence…`, `testImUpAfterKeyChange…` | Low | **Fixed:** a sound change no longer clears future mornings if the AlarmKit read then fails (`:419`) | T8 variant |
| 19 | **Overlapping schedules** | Identical or overlapping windows, and windows **starting ≤ one interval after** the previous one ends, merge into one sequence. One I'M UP ends the merged window. A merged morning can exceed 360 alarms (720 for 06:30 + 07:00), which uses the whole budget, so only 1 morning is armed ahead. | `Planner.swift:76`. **[UNIT]** `testBackToBackSchedulesMergeIntoOneLongMorning`, `testScheduleStartingMoreThanOneIntervalLaterStaysSeparate`, `testMergedBackToBackMorningUsesTheWholeBudget` | Medium (UX: a "backup" exactly 30 min later is merged) | Behaviour kept and pinned by tests. **U6** | none |
| 20 | **Partial failure / `maximumLimitReached`** | The next morning is kept even if partial (red "partly armed") and topped up on every reconcile. A partial later morning is rolled back. The limit is learned and expires after 24 h, **now also in a long-lived process** (`:395`, `:845`). Up to 5 other errors are tolerated per pass. | `:532-566`. **[UNIT]** `testNextMorningOverALearnedLimitIsStillToppedUp`, `testPartialSchedulingIsToppedUpOnNextReconcile` | Low–Medium (720 not yet device-verified at once) | Fixed (limit expiry) | T6 |
| 21 | **Permission revoked while armed** | Status = `.needsPermission`. Health now reports **0 present** while not authorized, so nothing shows "Ready", and the reminder notification fires with the permission text. The change triggers a reconcile immediately. | `:170-181`, `:288-299`. **[UNIT]** `testPermissionRevokedMeansNothingCountsAsArmed` | **Was High**: stale `systemAlarms` kept health "complete", so `updateReminder` (`:872`) found no target and **no reminder was scheduled** | **Fixed in `7d785a9`** | P4 |
| 22 | **Duplicates and orphans** | The ledger plus reconciler: an idempotent second pass. Orphans are cancelled except while anything rings or within 60 s. Duplicate entries in AlarmKit's list are harmless. | `Reconciler.swift:145-218`. **[UNIT]** `testFreshArm…Idempotent`, `testDuplicateEntriesInAlarmKitList…`, `testFutureOrphans…` | Low | OK. A corrupt ledger entry no longer makes the whole ledger unreadable (`Reconciler.swift:20`) | none |
| 23 | **Cancellation failures** | `cancelQuietly` swallows errors (expected for alarms already fired). IDs dropped from the ledger but still in AlarmKit become orphans and are cancelled on the next pass. I'M UP verifies, retries once, and otherwise shows "use Emergency disarm". | `:638-656`, `:831` | Low | OK | T8 |
| 24 | **Emergency disarm** | Pauses, stops alarms that are ringing, makes two sweeps of everything iOS holds, keeps dismissals, and removes the reminder. | `:661-695` | Was Medium: if AlarmKit couldn't be read, **nothing** was cancelled and the ledger was then wiped | **Fixed:** it falls back to the ledger plus the last known IDs | T7 |
| 25 | **Rapid repeated I'M UP taps** | The first tap ends the morning. A second tap within 10 s, while nothing rings, is ignored. A tap with nothing ringing or due is a no-op that records nothing. A tap is **never** ignored while anything rings. | `:597-623`. `Reconciler.swift:241-299`. **[UNIT]** `testRapidSecondTapIsIgnored…`, `testRepeatPressGuardNeverBlocks…`, `testEndPlanWithNothingToEndIsANoOp` | **Was Medium**: a second tap ended a separate backup due within the hour, or recorded a 30-min dismissal window from *now* that could suppress a later morning | **Fixed** | P1 |
| 26 | **I'M UP racing an in-flight arming pass** | After every awaited `schedule`, arming aborts if the morning was dismissed or paused, and cancels what it just made (`:516-524`). Quick test now does the same (`:727`). Reconcile passes are serialised. No new sequence is created during cancellation: I'M UP's stop/cancel/dismiss section has no `await`. | **[UNIT]** `testArmingPassRacingImUpCannotResurrectTheMorning` | Low | **Fixed** for Quick test (it could resurrect a test ended within its first ~2 s) | P1 |
| 27 | **I'M UP on a Quick test** | Ends the test only and records **no** dismissal window (it could otherwise hide an overlapping real morning). | `Reconciler.swift:289`. **[UNIT]** `testEndPlanForQuickTestRecordsNoDismissal` | Low | **Fixed** (audit #11) | D1 |
| 28 | **Sequence crossing midnight** (e.g. 23:50) | Stays planned after 00:00, so it can be topped up and shown. | `Planner.swift:59`. **[UNIT]** `testSequenceCrossingMidnightStaysPlannedAfterMidnight` | Low | **Fixed** (audit #13) | none |
| 29 | **Battery / CPU** | Overnight: no WakeLock code runs. Arming: ≤ 720 `schedule` calls. Each `alarmUpdates` delivery is O(n), so O(n²) ≈ 0.5 M cheap operations per full arm. `health()` is O(720) per call. Home `TimelineView` is 1 Hz (8 `health` calls per tick, about 6k set operations/s, negligible). | `:793-818`. Views: `HomeView.swift:19` (1 Hz), `DesignSystem.swift:610` (**10 Hz**, only while the hold-to-confirm control is on screen) | Low | Mass "removed before firing" logs are now summarised after 5 lines (a 720-alarm removal used to write 720 log lines). DiagnosticLog reuses its formatter. **U7** for the 10 Hz view | T10 / D4 |
| 30 | **AlarmKit list unreadable** | Status may be stale. A caution warning `"unverified"` is shown. | `:761-774`, `:343` | Low | **Added** | none |
| 31 | **Hidden or passcode-locked app** | Alarms silently fail. | **[DOC Q3]** | High if done | **U3** | none |
| 32 | **Watch off, dead or out of range** | Silent alerts go to the iPhone in another room, so you'd sleep through. | Accepted earlier | High (accepted) | **U3** | T4 |

## 3. Native alarm precedence: confirmed vs unknown

**Confirmed (Apple):**
- **Same-time alarms from different apps:** "Which alarm would get activated when multiple alarms are scheduled for the same time is non-deterministic. There is no way to guarantee which app or which alarm will 'win'." **[DOC Q6]**
- **Physical buttons:** "Pressing a physical button will dismiss all currently alerting alarms" **[DOC Q8]**. A Side-button press aimed at a Clock alarm therefore also stops the WakeLock alarm alerting at that moment. The next WakeLock alarm still comes ≤ 5 s later, because it is a separate scheduled alarm.
- **Focus:** AlarmKit breaks through every Focus mode **[DOC Q5]**.
- **Watch:** AlarmKit isn't on watchOS. The Watch shows the iPhone alarm through standard mirroring, "if the user allows the mirroring" **[STAFF thread 858200]**.
- **Clock alarms on the Watch:** Apple's Watch guide: with **Push Alerts from iPhone** on (Watch app → Clock), iPhone Clock alarms are pushed to the Watch. Whether this toggle also governs AlarmKit alarms is **not documented**.

**Reported (third party, not Apple):**
- **[Thread 855535](https://developer.apple.com/forums/thread/855535), Oct 2026, no Apple reply:** an AlarmKit alarm and a Clock alarm in the same second. "The full screen alert showed only the Clock alarm, and Stop only reached it. My alarm stayed 'alerting' with no sound." Also: "one or both can stay silent", and two of that developer's own alarms in the same minute both stayed silent.
- **[Thread 845563](https://developer.apple.com/forums/thread/845563), iOS 26.6.2, FB24757864, no reply:** when a later AlarmKit alarm becomes active while an earlier one is still alerting, the earlier one is silenced (audio). **Relevance:** WakeLock's design *relies* on a later alarm taking over every 5 s. It is silent anyway, and the Watch haptics stacking was **[DEVICE ✓]**. But this suggests the iPhone's own presentation may show only the newest alert.
- **Sleep schedule Wake Up alarm with the Watch worn:** plays on the **Watch** (haptic then sound). It is silent only if the Watch is in Silent mode. iOS 26.4+ adds "Always Play on iPhone" (off by default). (Apple Community and press reports.)

**Unknown (needs a device):**
- Whether a Clock or Sleep alarm *suppresses* a WakeLock alert that fires in the same minute on the **Watch**, and for how long. (It would presumably suppress only that one alert; the following WakeLock alarms fire 5 s apart.)
- Whether a WakeLock alarm left "alerting with no sound" (thread 855535) blocks later WakeLock alarms from presenting. If it did, the whole morning could degrade. **This is the main open risk**, and P2 tests it.
- Whether "Push Alerts from iPhone" or another mirroring setting controls AlarmKit alarms.

**Recommendation:** WakeLock can't detect other apps' alarms. Don't set a Clock or Sleep alarm in the same minute as a WakeLock alarm. If you want an audible backup, set it **≥ 2 min after** the WakeLock start, so the two first alerts never coincide. See U4.

## 4. Recurring re-arming strategy

**Confirmed: the current approach is the most reliable that public API allows.**
- **AlarmKit can't repeat a sub-minute sequence.** `Alarm.Schedule.relative` has hour and minute only, with `.weekly` recurrence **[DOC]**, so 5 s pulses must be `.fixed` dates. These are one-shot and finite.
- **A recurring "backstop" was considered and rejected.** The idea was up to 30 `.relative` weekly alarms, one per minute. It fails because a recurring alarm **can't be skipped for one day**. I'M UP would have to cancel it, which removes it for every future day. Re-creating it after I'M UP but inside the window rings again the same morning, and re-creating it later needs the app to run again: exactly the failure it was meant to cover. It would also double the pending count. **Not implemented.**
- **No server or push is possible.** WakeLock makes no network calls, and silent push isn't guaranteed either.
- **The mechanisms, strongest first:**
  1. **I'M UP every morning.** It is required to end the morning, so it re-arms the next 2 occurrences.
  2. **Any app open, foreground return, edit, or time-zone/time change.**
  3. **`BGAppRefreshTask`** (no earlier than 3 h, opportunistic). It doesn't run in Low Power Mode, after a force-quit, or with Background App Refresh off.
  4. **A silent reminder notification**, 10 h before the first morning that isn't fully armed. It is held during Sleep Focus (`.active`), so it shows when Focus ends.
- **The honest limit:**
  - "2 mornings ahead" means the next **2 alarm occurrences**, not 2 calendar days. With weekday alarms, Friday's I'M UP arms Monday and Tuesday.
  - If WakeLock doesn't run between one occurrence and the third (no I'M UP, because the 30 min ran out or the Watch was off, and no app open), **the third occurrence won't ring**. Background refresh *may* save it.
  - With merged back-to-back schedules (720 alarms per morning), only **1** occurrence is armed ahead.

### UI requirements (exact copy and behaviour)

The engine provides everything below. The UI engineers wire it in later.

| ID | Where | When | Copy / behaviour |
|---|---|---|---|
| **U1** | Home, under the status pill, and in Readiness | Always, when `engine.coverage(now:).armedCount > 0` | "Armed through **{dayTime(armedThrough)}**". If `firstGap != nil`, add: "Open WakeLock before **{dayTime(firstGap.start)}** to keep it going." Use `WakeText.dayTime`. |
| **U2** | Onboarding (final step) and Settings → Upcoming footer | Static | "WakeLock arms your next {armAhead} alarms at a time. Pressing I'M UP each morning re-arms the next ones. If you don't open WakeLock for {armAhead} alarms in a row (for example, the Watch was off, or you let it run out), later alarms won't ring. Force-quitting WakeLock or Low Power Mode stops background top-ups." |
| **U3** | Onboarding checklist and Readiness | Static | "On your Watch: keep it charged, worn, and in range of your iPhone. In the Watch app, make sure alerts from iPhone are mirrored to your Watch. Don't hide WakeLock or lock it with Face ID: iOS silently disables alarms for hidden or locked apps." |
| **U4** | Schedule editor, footer | Static | "Avoid a Clock or Sleep alarm in the same minute: iOS may show only one of them. For an audible backup, set it at least 2 minutes after this alarm." |
| **U5** | Readiness (and optionally a banner after a time-zone event) | Static | "Changed time zone? Open WakeLock once so it re-arms for the new local time. Until then, armed mornings ring at the old time." |
| **U6** | Schedule editor | When a second schedule starts ≤ one interval after another ends on a shared day | "Starts right after your {time} alarm, so they run as one sequence and one I'M UP ends both." |
| **U7** | `DesignSystem.swift:610` hold-to-confirm | Code note | The 10 Hz `TimelineView` should be 1 Hz, or render only while `holding`. It costs battery only while visible. |
| **U8** | Every status surface | Behaviour | Show "Ready / Locked in / armed" **only** from `engine.status(now:) == .armed` or `engine.health(next).isComplete`. Never derive it from `schedules`, `horizon` or `ledger` alone. Show warnings `"unverified"` (caution) and `"gap"` (caution) from `engine.warnings(now:)`; Readiness already lists the uncovered ones. |
| **U9** | I'M UP handler | Behaviour | Keep the existing `ending` guard. `imUp()` now also ignores a repeat within 10 s, and returns `true` for a no-op press. Don't show a second "Good morning" for it: show the success screen only if `activeOccurrence` was non-nil when the press started (HomeView already captures `active` first). |

## 5. Status truthfulness

`status(now:)` (`AlarmEngine.swift:320`) returns `.armed` only when **all** of these hold:
1. no arming pass is running;
2. nothing is ringing;
3. permission is `.authorized`;
4. not paused;
5. the next occurrence's `health` is complete. That means every future fire date of that morning is held by AlarmKit, checked by ID against the last read of `AlarmManager.alarms` or the `alarmUpdates` stream.

**Optimistic paths found and fixed:**
- **Permission revoked:** health used the stale `systemAlarms`, so `verifiedMornings` (a UI helper) and the reminder logic treated mornings as armed. Health now uses an empty system unless permission is authorized (`:288-293`).
- **AlarmKit read failure:** the status was silently stale. `systemReadFailed` and the `"unverified"` warning now flag it.

**Remaining by design:**
- `.ringing` is shown as "Locked in" by the current HomeView (`HomeView.swift:351`). That's acceptable, because something is ringing.
- Before the first unlock after a restart, `schedules` are empty in memory, so status reads `.noAlarms`. The UI isn't reachable then.

## 6. Physical tests (prioritised, about 40 min plus 1 night)

Run the T* gate from DEVICE_TEST_PLAN first: T1, T2, T3, T7, T8.

| ID | Steps | Pass |
|---|---|---|
| **P1** Rapid taps / race | (a) Add one-off alarms at now+3 min **and** now+40 min. When the first rings, tap I'M UP **3 times quickly**. (b) Start Quick test, then tap I'M UP within 2 s. | (a) The first ends. The +40 alarm is still listed as armed in Readiness, and the log shows "pressed again … ignored". (b) No test pulse fires afterwards. |
| **P2** Clock alarm in the same minute | A Clock alarm (sound on) and a WakeLock one-off at the same minute, 3 min ahead, phone locked, Watch worn. | **Record:** which alert shows; whether WakeLock pulses continue on the Watch after the Clock alarm is stopped with the side button; and whether the log shows WakeLock alarms "RINGING" continuing. **Fail** if WakeLock pulses stop for > 30 s. |
| **P3** Mirroring | In the Watch app, turn off mirroring of iPhone alerts (and, separately, Clock → Push Alerts from iPhone), then run Quick test. | **Record** which setting stops the pulses on the Watch. That fixes U3's exact wording. |
| **P4** Permission revoked while armed | With tomorrow armed: Settings → WakeLock → Alarms **off**. Return to the app. | Home shows "Won't pulse: Alarms are off", never "Ready". Readiness shows no verified morning. Notifications allowed → a reminder is pending (log: "permission changed"). Turn it back on and the next foreground re-arms. |
| **P5** Time zone without opening | Arm tomorrow. Settings → General → Date & Time → set the zone 2 h east. Don't open WakeLock; wait a few minutes; then open it. | The log shows "time zone changed" (if the app was woken) or the reconcile on open. Readiness shows the new local time, fully armed, with no duplicates (`alarms in iOS` ≤ 720). |
| **P6** iPhone in use at alarm time | Quick test while using the iPhone unlocked. | **Record** whether the Watch still pulses. Expected: alerts on the iPhone only. |
| **P7** 720 at once | Two schedules on different days, both armed. Diagnostics: "720 alarms in iOS". | No `maximumLimitReached` in the log. |

**Night test:** repeat Night 1 of DEVICE_TEST_PLAN with a Sleep schedule alarm set **2 min after** the WakeLock start, and the Watch in Silent mode. Record whether the Sleep alarm interrupts the pulses.

## 7. Uncertain-compile spots

These are the places most likely to need a touch on the Mac. All are small.

| Where | Why |
|---|---|
| `AlarmEngine.swift:484-489` | `MainActor.assumeIsolated { self?.… }` inside the `beginBackgroundTask` expiration handler. It is valid in Swift 5 mode (the project uses `SWIFT_VERSION = 5.0`) and iOS 17+, and the handler runs on the main thread. If the SDK already marks the handler `@MainActor`, it still compiles, possibly with a "redundant" warning. **Fallback:** call `self?.endArmingTask()` directly. |
| `AlarmEngine.swift:763` | A multi-statement closure in `try manager.alarms.map { … }`, now with an explicit `[SystemAlarm]` annotation. |
| `AlarmEngine.swift:671` | `Set(…).union(read == nil ? ledger.allIDs : [])`. The ternary infers `Set<UUID>`. |
| `Shared/Core/Reconciler.swift:20` | Custom `init(from:)` on `ArmedOccurrence` using synthesized `CodingKeys` (the same pattern `Ledger` already uses). |
| `Shared/DiagnosticLog.swift` | `private static let` `DateFormatter` in an `@unchecked Sendable` class. This is fine in Swift 5 mode, but would warn under strict concurrency. |

## 8. Not changed (decisions left to you)

- **Back-to-back merge rule** (audit #6): kept as is, now pinned by tests and with U6 copy. Changing `<=` to `<` in `Planner.swift:76` would keep a 07:00 backup separate. But at the boundary, an I'M UP pressed between 07:00:00 and 07:00:25 would end the 06:30 copy, while 07:00 kept ringing.
- **`subbass_30Hz_-30dBFS.caf` and `noise_-60dBFS.caf`** are *near*-silent developer options. Ship only `silence.caf` (or `silence_6s.caf` after T10). Removing those cases needs a SettingsView check, so they're left in place.
