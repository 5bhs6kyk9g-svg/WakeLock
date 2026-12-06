# Dismissal lifecycle: the 7 Dec "three more after I'M UP" report

Branch: `fix/dismissal-lifecycle`, cut from `origin/feature/d2-ui` (43fdf56). No other branch was changed.

Labels:

| Label | Meaning |
|---|---|
| **CONFIRMED (code)** | Read in this repository, with line numbers |
| **DOC** | Apple documentation, or an Apple DTS reply |
| **REPORTED** | Third-party developers on the Apple forums |
| **INFERRED** | Our reasoning |
| **DEVICE** | Needs the iPhone and Watch (section 5) |

## 1. What the owner saw (morning of 7 Dec)

- **A.** An Apple Clock alarm and a WakeLock morning were set for the same minute. The Clock alarm rang first and was dismissed on the Watch. About 30 s later the WakeLock pulses started.
- **B.** The owner dismissed WakeLock on the iPhone and everything stopped. About 1 min later, three more WakeLock pulses rang, one at a time. Each needed a manual dismiss, and then it stayed quiet.
- Unknown: the build that was installed (v1.2 `f246cea` or RC `d1c941b`), and the control that was used (system Stop/slide, I'M UP hold, or Emergency disarm). Every path is covered below.

## 2. Root-cause analysis

### 2.1 The dismissal lifecycle before this fix

Line numbers are for `origin/feature/d2-ui`. The logic is identical on v1.2; see section 4.

**I'M UP / Desk proof / override** (`AlarmEngine.endActive`, `WakeLock/AlarmEngine.swift:763-862`):

1. `readSystem()` takes one snapshot of `AlarmManager.alarms`.
2. `Reconciler.endPlan` (`Shared/Core/Reconciler.swift:354-402`) builds two sets:
   - **cancel**: the target's ledger IDs (`target.alarms`, line 377), plus untracked alarms that are alerting or due inside the window, plus re-keyed copies of the same commitment.
   - **stop**: only the IDs that the snapshot reports `.alerting` (line 388).
3. The engine calls `stop` on those IDs, then `cancelQuietly` on every ID in cancel (lines 818-819). `cancelQuietly` swallows every error and logs nothing (lines 1294-1298).
4. **Only after that** does it remove the occurrence and record the dismissed key and window, then `saveLedger()` (lines 820-832).
5. It re-reads AlarmKit once, retries once, and reports (lines 835-857).
6. It then starts `reconcile("after end")` (line 860).

**Reconcile** (`reconcileOnce`, lines 483-595) is triggered by launch, foreground (`scenePhase`), the BG app refresh task, time-zone and significant-time changes, the permission stream, edits, and after end. The `alarmUpdates` stream (line 226) **only logs** (`ingest`, lines 1244-1252). It never reacts.

- The ledger and plan work is synchronous on the main actor between reading AlarmKit and `saveLedger()`. The only suspension points are inside `apply`, which re-checks `ledger.isDismissed(occ)` after every `await`.
- So no stale ledger can overwrite a dismissal, and a top-up can't re-arm a dismissed morning. Step 3 skips dismissed occurrences, and `apply` aborts and cancels. **CONFIRMED (code).**
- **Step 1, orphans** (`Reconciler.swift:208-213`): an AlarmKit alarm that the ledger doesn't know is **left alone while it is alerting, while anything else is alerting, or when it is due within 60 s**.
- **Step 2, forget** (line 216 and engine lines 566-570): ledger IDs that AlarmKit no longer lists are dropped from the ledger.

**Intents.** `StopWakeAlarmIntent` and `OpenWakeLockIntent` (`Shared/*.swift`) run in the app process. They only `stop` their own alarm and never read or write the ledger. There is no separate engine instance. The ledger is a file in the app's own Application Support, not an App Group. There's no widget-side state. **CONFIRMED (code).**

**Emergency disarm** (`.allFuture`, lines 868-901) does two sweeps. Each one stops every alerting alarm and cancels **every** alarm AlarmKit lists. The `.currentWakeAlarm` emergency is flag-gated and works like I'M UP, scoped to wake sessions.

**System Stop / slide / side button** stops one alarm, or by FAQ Q8 every *currently alerting* alarm. By design it never ends the session (`StopWakeAlarmIntent`). No code path treats it as a whole-session dismissal. **CONFIRMED (code).**

### 2.2 Relevant OS behaviour (research)

- **DOC, AlarmKit FAQ, DTS** ([thread 797158](https://developer.apple.com/forums/thread/797158)):
  - Q6: which of several simultaneous alarms "wins" is non-deterministic.
  - Q7: a physical button stops the currently alerting alarm.
  - Q8: a physical button dismisses **all currently alerting** alarms.
  - Q4: the `stopIntent` is called on dismissal.
- **DOC, AlarmKit reference** (developer.apple.com JSON docs):
  - `stop(id:)`: "If the alarm is a one-shot … the system deletes the alarm."
  - `cancel(id:)`: "Deletes the alarm from the system."
  - `alarms`: "As soon as an alarm fires and stops it's deleted from the daemon's store … If the array is missing scheduled alarms, then those alarms fired."
  - Nothing documents queueing, deferral, or what `cancel` does to an alert that is already being presented.
- **DOC (DTS):** AlarmKit has no atomic hand-off between alarms ([thread 852856](https://developer.apple.com/forums/thread/852856)).
- **REPORTED:** only one alarm is presented at a time. Alarms that come due meanwhile sit in `.alerting` with no UI or sound, and are presented after the front one is stopped. This includes the case where the front alarm is a Clock alarm ([855535](https://developer.apple.com/forums/thread/855535), [845563](https://developer.apple.com/forums/thread/845563), [812789](https://developer.apple.com/forums/thread/812789)). No Apple reply.
- **REPORTED:** dense fixed-date fan-outs on a locked device fire 20 s to 4+ min late, and are "bunched". An `alarmUpdates` subscriber sees no `.alerting` transitions during the gap, then "a flurry of events when the device wakes" ([825427](https://developer.apple.com/forums/thread/825427), [846063](https://developer.apple.com/forums/thread/846063)).
- **REPORTED:** the `stopIntent` does **not** run for some dismissal paths, such as interacting with the unlocked screen or swiping the banner away. A DTS engineer couldn't reproduce this ([815064](https://developer.apple.com/forums/thread/815064)).
- **REPORTED:** a non-repeating alarm can remain listed as Scheduled after firing ([796901](https://developer.apple.com/forums/thread/796901)).
- **DOC:** "The system forwards the alert presentation to a paired watch" (AlarmKit sample article). Nothing covers what happens to an alert that has already been forwarded when the alarm is cancelled.

**RELIABILITY.md line 50 is wrong** (not edited here; it lives on other branches too). It says that after a clash with a Clock alarm "the next WakeLock alarm still comes 5 s later". Per the reports above, WakeLock pulses that come due while another alarm is presented do not ring 5 s later. They wait, hidden in `.alerting`, and surface only after the front alert is stopped. The 7 Dec morning (about 30 s delay) matches that.

### 2.3 Ranked hypotheses for B ("all stopped, ~1 min later exactly 3 more, each needing a manual dismiss")

The three late pulses behaved like **independent, already-fired alerts presented one at a time**: each needed its own dismiss, and then nothing more came. A still-armed sequence would have kept pulsing every 5 s for the rest of the 15 min. So the rest of the morning *was* cancelled, and only a handful of individual pulses escaped.

| # | Hypothesis | Layer | Confidence |
|---|---|---|---|
| H1 | **Hidden or late-published `.alerting` pulses escaped the one-shot dismissal, and nothing caught them when they surfaced.** Pulses due while the Clock alarm was in front were held back (REPORTED). At I'M UP, any of them that the snapshot didn't report as alerting got only `cancel` (`stop` is reserved for snapshot-alerting IDs, line 388). Any that AlarmKit didn't list at all were missed by the verify, which only checks listed IDs (lines 835-840). If an earlier foreground reconcile had already *forgotten* them (step 2, line 216; opening the app to press I'M UP triggers exactly that reconcile), they weren't even in the cancel set (line 377 uses only the live `target.alarms`). When they surfaced about 1 min later (REPORTED: 20 s to minutes, a "flurry" on wake), WakeLock didn't react: `alarmUpdates` only logs, and there are no tombstone or re-sweep. Because they had already been removed from the ledger, the follow-up reconcile saw them as **untracked orphans**, which step 1 explicitly protects while they ring or are due within 60 s (lines 208-213). Presentation is serialised, so three surfaced one after another, each needing a manual stop. | OS trigger + **our code gap** | **Likely (about 60 %).** The OS part is REPORTED, not verified. The code gaps are CONFIRMED |
| H2 | **Cancel doesn't withdraw an alert that has already been handed to presentation, or forwarded to the Watch.** AlarmKit's store deletes the alarm, but a presentation that is already queued (iPhone or Watch) still shows. WakeLock can't see or cancel it; it has already left `alarms`. | OS only | Plausible (about 25 %), unverified. Not documented anywhere |
| H3 | **A cancel or stop call failed, and the failure was invisible.** `cancelQuietly` swallows every error, and `stop` uses `try?`. The single retry happens immediately. If AlarmKit's list doesn't yet show the surviving alarm, "End verified" is logged anyway. Any survivor then becomes an orphan that reconcile protects (as in H1). | **Our code** | Possible (about 10 %), and it makes H1 worse |
| H4 | **The process was suspended between the cancels and the ledger write** (cancel before persist, lines 818-832). The next reconcile would see a running, undismissed morning and **top up** its missing future pulses. | Our code | Unlikely for this report (about 3 %). That would re-arm the rest of the morning, not exactly 3. Fixed anyway |
| H5 | **A duplicate chain.** A second, non-merged sequence overlapping the morning: a different profile (silent vs escalate), a separate Work/Desk session, a Quick test, or a key that changed mid-run. `endTarget` ends **one** commitment, plus re-keyed copies of the same one (lines 322-336, 381-387). | Our code (by design) | Unlikely (about 2 %). A second chain would keep pulsing every 5 s, not stop after 3. The device log (section 5) can rule it out |
| — | **Ruled out by code:** a reconcile or top-up re-arming the dismissed morning (step 3 plus the `apply` abort, lines 645-652); a stale ledger overwrite (no suspension between read and save); intents with their own engine or defaults (none); the system Stop being read as a whole-session dismissal (never); a Health sleep-schedule alarm (invisible to AlarmKit; it acts like the Clock alarm, i.e. H1's trigger). | | |

**If the system Stop/slide was used** rather than I'M UP: FAQ Q8 dismisses every currently alerting pulse ("all stopped"). The remaining pulses are still armed, so they keep coming, and late, per the reports above. That would not stop after three unless the morning was near its end, so it fits the report less well. Section 5 tells them apart.

**If Emergency disarm was used:** it cancels everything AlarmKit lists, twice. Three later pulses would then point to H2, or to H1's "not listed at the time" variant.

### 2.4 Issue A (the ~30 s delay)

No WakeLock code runs at alarm time. All pulses are pre-scheduled `.fixed` dates, and the first one is at the exact start (`Planner.swift:36-45`). **CONFIRMED (code).** The delay is OS-level:

- the order is non-deterministic (DOC Q6);
- only one alert is presented at a time, so the WakeLock pulses that came due behind the Clock alert waited, hidden, until the Clock alarm was dismissed (REPORTED);
- locked-device lateness of about 20 s and more is reported even without a conflict (REPORTED).

WakeLock can't detect another app's or the Clock's alarms (DOC: `alarms` lists only the app's own; the sleep schedule isn't readable). The fix therefore **logs lateness** for every observed alert. A late first pulse, over 15 s, is flagged "another alarm (e.g. Clock) presented first, or OS deferral". That is the only overlap detection possible.

## 3. The fix

### 3.1 On by default (narrow correctness fixes for this bug)

1. **A session tombstone, persisted before any cancel.**
   - What it is: `Ledger.tombstones[key] = SessionTombstone`, holding every pulse ID the session owned (live and departed) with its fire date, plus `dismissedAt` and the reason.
   - `DismissalPlan.make` (pure) builds the ledger to save. The engine now calls `saveLedger()` **first**, then `stop`/`cancel`.
   - The existing `dismissed` key and window are written in the same save, with unchanged rules.
   - Tombstones **never change which mornings are re-armed**: `isDismissed` is untouched. They only act on the session's own pulse IDs.
   - Old ledgers decode (`decodeIfPresent`). Tombstones are pruned a day after the session ends.
2. **Reconcile honours tombstones** (`Reconciler.plan` step 0): any tombstoned ID still in AlarmKit is **stopped (if alerting) and cancelled, even while it rings or is imminent**. This replaces the orphan protection that kept survivors ringing.
   - IDs are unique per pulse, so tomorrow and other commitments can't be touched.
   - This also covers relaunch after a force-quit or kill.
   - Tombstoned alerting alarms no longer count as "anything ringing" for the orphan rule.
3. **Departed IDs.** IDs that AlarmKit stops listing still leave `alarms`, exactly as before, so health, coverage and top-up are unchanged. They are now remembered in `ArmedOccurrence.departed`, and I'M UP cancels them too. Cancelling an ID that is really gone is a harmless error.
4. **`stop` for due pulses.** `EndPlan.stopDue` holds pulses in the cancel set whose fire date has passed (or is within 5 s) but that aren't reported alerting. They get `stop(id:)` as well as `cancel(id:)`, because they may be hidden or published late. `stop` on a one-shot deletes it (DOC).
5. **Verify with backoff.** The engine re-reads AlarmKit and retries `stop` + `cancel` after 0.25, 0.5, 1 and 2 s (about 3.75 s worst case; no delay when nothing is left). Before, it retried once, immediately.
6. **Racing arming pass.** IDs that an `apply` pass created while the morning was being ended are cancelled, as before, **and** added to the tombstone (`Ledger.tombstoneLateArmed`), so a failed abort-cancel can't leave an orphan.
7. **Emergency.**
   - Both scopes add tombstones for the sessions they stop. For `.allFuture`, only sessions already running or ringing are included, so a morning due later in the hour still re-arms on Resume as before. They are persisted before the sweeps.
   - `ledgerAfterDisarm` keeps tombstones.
   - Sweeps and verification are otherwise unchanged.
8. **Diagnostics** (the existing Troubleshooting log, `DiagnosticLog.shared`):
   - `Dismissal start (imup|desk|override): <key>, stop N alerting + M due/hidden, cancel K (tombstone persisted first)`
   - `Dismissal: N alarms still present, retry i in s`
   - `Dismissal end: requested K, confirmed gone K-L, still present L, cancel errors E (expected for already-fired pulses), attempts A`
   - `Reconcile (<reason>): N pulse(s) of dismissed session(s) still in iOS (M alerting): stopped and cancelled`
   - `Reconcile (<reason>): not re-arming N ended session(s) (tombstone/dismissed)` (not logged on plain foreground passes)
   - `[<source>] POST-DISMISSAL ALERT: pulse #n due HH:MM:SS of <key> rang S s after dismissal (+L s late); stopped, cancel ok|error`
   - `[<source>] Post-dismissal leftover: pulse #n … still in iOS …; cancel ok|error`
   - `POST-DISMISSAL ALERT stopped by hand: pulse #n due … , S s after dismissal` (from the system Stop's intent, when iOS runs it)
   - `RINGING #n HH:MM:SS (due HH:MM:SS, +S s late: another alarm (e.g. Clock) presented first, or OS deferral)`: delivery delay and overlap heuristic on every alert. It reads `(due …, on time)` within 5 s.
   - `RINGING #n … (DISMISSED session HH:MM:SS)`: the label for a pulse that belongs to a tombstone.

### 3.2 Behind `DismissalLifecycleFlags` (`Shared/Core/DismissalLifecycle.swift`)

| Flag | Default | What it does | Why this default |
|---|---|---|---|
| `postDismissalGuard` | **ON** | (a) On every AlarmKit read (the `alarmUpdates` stream, refreshes, launch, reconcile verify) and on the system Stop intent: any **tombstoned** ID seen is stopped and cancelled at once, and logged. (b) Timed re-sweeps at +3, 10, 20, 30, 45, 60, 90, 120, 180 and 300 s after a dismissal, while the process lives. A UIKit background task covers the first ~30 s. | It only ever touches IDs recorded in that session's tombstone, the pulses the person just ended. It can't reach tomorrow, another commitment, or a Clock alarm. Its effect is "the dismissal is still in force", which is the owner's requirement. Speculative part: whether the process is alive when the pulses surface. If it isn't, nothing happens, and the next launch's reconcile does the same via step 0. |
| `guardUntrackedInWindow` | **OFF** | Also stop **untracked** alarms that start alerting inside a dismissed window after the dismissal. | Such an alarm can't be attributed to the session with certainty (e.g. a crash-left alarm of another commitment). It is logged only. |

### 3.3 Unchanged

- The system Stop ends one pulse only.
- I'M UP ends one commitment, plus its re-keyed copies and untracked alarms in its window.
- Desk/Work sessions are untouched by an I'M UP.
- Top-up rules, budget, horizon and "never touch a running sequence" for un-dismissed mornings are unchanged.
- The repeat-press guard, Quick test, and both emergency scopes' sweeps are unchanged.
- No private API.

### 3.4 Files

- `Shared/Core/DismissalLifecycle.swift` (new, pure): tombstone, `DismissalPlan`, `DismissalVerify`, `PostDismissalGuard`, `AlertTiming`, flags. Added to the app target in `WakeLock.xcodeproj` next to `Reconciler.swift`.
- `Shared/Core/Reconciler.swift`: `departed`, `everyID`, `tombstones`, `forget(_:)`, reconcile step 0 (`tombstoned`, `stop`, `skippedDismissed`), and `EndPlan.stopDue`.
- `Shared/Core/EngineRules.swift`: `ledgerAfterDisarm` keeps tombstones.
- `WakeLock/AlarmEngine.swift`:
  - `endActive`: persist first, counted cancels, backoff verify, sweeps;
  - `reconcileOnce`: stop tombstoned, `ledger.forget`;
  - `apply`: abort adds the IDs to the tombstone;
  - both emergencies;
  - `guardDismissed`, `startPostDismissalSweeps`, `handleStopIntent`, `cancelLogged`;
  - lateness in RINGING lines.
- `Shared/StopWakeAlarmIntent.swift` and `WakeLock/WakeLockApp.swift`: `StopIntentBridge`, the same pattern as `DeskIntentBridge`. It is nil in the widget extension, and it only logs and re-sweeps a session that has *already been dismissed*.
- `Tests/WakeLockCoreTests/DismissalLifecycleTests.swift` (new).

## 4. Results

### 4.1 Automated (Linux chroot, `swift test` on WakeLockCore)

- Baseline `origin/feature/d2-ui`: **489 tests, 2 failures.** Both are the known `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources` failures (sound files aren't in the Linux checkout).
- This branch: **510 tests, 2 failures (the same 2 known).** That is 21 new tests in `DismissalLifecycleTests`, and every existing test passes unchanged.
- The new tests use a simulated AlarmKit with hidden pulses (unlisted, deaf to stop and cancel until they surface), late publication, cancel errors, and "deaf" alarms.

| Scenario | Test |
|---|---|
| Dismissal, then an immediate reconcile: nothing left, no re-arm, tombstone holds every pulse | `testDismissalThenImmediateReconcileLeavesNothingAndDoesNotRearm` |
| Tombstone persisted before any cancel | `testTombstoneIsPersistedBeforeAnyCancel` |
| Killed after the persist, before any cancel: relaunch finishes, no re-arm | `testKilledMidDismissalRelaunchFinishesTheJobWithoutRearming` |
| Reconcile racing dismissal (stale plan, late-armed ID whose cancel fails) | `testReconcileRacingDismissalCannotResurrectTheMorning` |
| **7 Dec replay**: three pulses hidden behind the Clock alarm are forgotten by the foreground reconcile, then surface one at a time about 1 min after I'M UP. The guard stops all three. Tomorrow is complete | `testSevenDecemberReplay_hiddenPulsesSurfacingAfterImUpAreStoppedByTheGuard` |
| The pre-fix rules leave such a survivor ringing (the code gap) | `testPreFixRulesLeaveASurfacingPulseRinging` |
| Pulse late because a native alarm was ringing (overdue, not reported alerting): stopped as well as cancelled, lateness flagged | `testPulseLateBecauseNativeAlarmWasRingingIsStoppedAndFlagged` |
| Cancel failure, then retry | `testCancelFailureIsRetriedWithBackoffUntilConfirmed` |
| Cancel that keeps failing: every retry used and reported, then finished by the next reconcile even though it is imminent | `testCancelThatKeepsFailingIsFinishedByTheNextReconcileAndTheGuard` |
| Stale ledger IDs, plus untracked pulses in and out of the window | `testStaleLedgerIDsAndUntrackedPulsesInTheWindow` |
| Duplicate or re-keyed chain ends together; an overlapping Desk Lock session keeps ringing | `testReKeyedDuplicateChainEndsTogetherAndOtherCommitmentKeepsRinging` |
| Two mornings ahead: tomorrow and the day after are untouched by dismissal, every sweep and reconcile | `testTomorrowAndTheDayAfterAreUntouchedByDismissalReconcileAndGuard` |
| System Stop on one pulse does **not** end the session, and isn't re-created | `testSystemStopOnOnePulseEndsOnlyThatPulse` |
| Dismissal across a spacing change (pulses past the new window's end) | `testDismissalAcrossASpacingChangeCoversPulsesPastTheNewWindow` |
| App relaunch after dismissal: JSON round trip, no re-arm, pruned after a day | `testRelaunchAfterDismissalDoesNotRearmAndKeepsTheTombstone` |
| Tombstone alone never blocks re-arming (emergency, then Resume) | `testTombstoneAloneNeverBlocksRearming` |
| Old ledger JSON decodes; a stray press records nothing; emergency keeps tombstones; an untracked alert is report-only by default; pulse numbers and sweep window | 5 more tests |

- `scratchpad/parse_decide.sh` (`swiftc -parse`) passes on every changed Swift file, including `AlarmEngine.swift`, `StopWakeAlarmIntent.swift` and `WakeLockApp.swift`.
- The app layer (UIKit, AlarmKit) **can't be compiled or run on Linux**. It needs an Xcode build.

### 4.2 Needs the iPhone and Watch

All of section 5. The OS behaviours in H1 and H2 are unverified until then.

### 4.3 Do v1.2 and the RC have the same bug?

- **v1.2 (`feature/v1.2-on-rc`, f246cea): yes, identical.**
  - `endActive` (`AlarmEngine.swift:732-830`) cancels, then persists (787-801), and retries once.
  - `Reconciler.swift:208-216` has the same orphan protection and forget.
  - `ingest` only logs.
  - The only D2 differences are emergency scope, the skip filter and listings. None of them affect this path.
- **RC (`design/signature`, d1c941b): yes, the same structure.** `endActive` is around lines 637-700: `stop`/`cancel` (667-668), then `ledger.dismiss(key:start:end:)` and `saveLedger()` (672-677). Its `Reconciler` has the same forget (line 157) and the same orphan protection, with unscoped dismissed windows (no `scheduleIDs`).
- **Porting (not done):**
  1. Copy `DismissalLifecycle.swift`.
  2. In `Reconciler.swift`, add `departed`/`everyID`, `tombstones` (decode-if-present, prune), `forget(_:)`, step 0, and `EndPlan.stopDue`.
  3. In `ledgerAfterDisarm`, keep tombstones.
  4. Re-apply the `AlarmEngine` hunks:
     - persist-first and backoff verify in `endActive`;
     - `ledger.forget` and the tombstoned stop in `reconcileOnce`;
     - the late-arm tombstone in `apply`;
     - emergency tombstones;
     - `guardDismissed` in `refreshSystem` and `ingest`;
     - sweeps;
     - the RINGING lateness;
     - `StopIntentBridge`.
  5. RC only: its `DismissedWindow` has no `scheduleIDs`. `tombstoneLateArmed` must drop the scope check, and `SessionTombstone.scheduleIDs` stays empty.
  6. RC only: there's no `.currentWakeAlarm` emergency.
  7. Add the file to each branch's Xcode project.
  8. Port the tests, minus the D2-only Desk/profile assertions on the RC.
- Expect conflicts only in `AlarmEngine.swift`.

## 5. Physical device test (owner)

**Setup for every test**

- Install this branch's build. Keep the Watch on, and the iPhone locked on a table unless a step says otherwise.
- Settings › About › Troubleshooting log: **Clear** it first.
- After each test, **Share** the log and keep it.
- Write down the wall-clock time of every action, to the second.

**T1. Clock + WakeLock in the same minute**

1. Create a WakeLock one-off for HH:MM, 3 min from now. Use the default 5 s × 15 min, silent.
2. Create a Clock alarm for the same HH:MM.
3. Lock the iPhone.
4. When the Clock alarm rings, dismiss it on the Watch, then note the time.
5. Note when the first WakeLock pulse vibrates.
6. In the log, find the first `RINGING #1 … (due HH:MM:00, +S s late …)`. S is the delay that WakeLock observed.
7. Count the `RINGING` lines with a due time before the Clock dismissal. Those pulses were held behind the Clock alert.

Expected: WakeLock starts after the Clock dismissal. The lateness is logged.

**T2. Dismiss with the I'M UP hold, then stand by**

1. Repeat T1 steps 1-5.
2. About 30 s into WakeLock, unlock the iPhone, open WakeLock and hold I'M UP for 5 s.
3. Note the time.
4. **Do nothing for 5 minutes.** Leave the iPhone on the table, unlocked for the first minute, then let it lock.
5. Note every vibration on the Watch and the iPhone with its time.
6. In the log, check for:
   - `Dismissal start … tombstone persisted first` and `Dismissal end: requested N, confirmed gone N, still present 0 …`;
   - any `POST-DISMISSAL ALERT` lines (the time after dismissal and the lateness);
   - `Post-dismissal leftover` lines;
   - `sweep +N s` lines;
   - any `RINGING` line labelled `(DISMISSED session …)`.

Expected (fixed): no vibration after I'M UP. If one does come, it must be cut short at once by the guard (logged as `POST-DISMISSAL ALERT … stopped`).

If a vibration comes **without** any log line, the alert was presented without AlarmKit reporting it to WakeLock. That points to H2, an OS issue. Note whether it was on the Watch only.

**T3. Dismiss with the system Stop (slide or Watch button), then stand by**

1. Repeat T1 steps 1-5.
2. Stop the current pulse with the system Stop on the Watch.
3. Stand by for 3 min.

Expected: pulses keep coming, late or not, until I'M UP. That is the unchanged design. `stopIntent ran …` lines appear, if iOS runs the intent. There is no `POST-DISMISSAL` line, because nothing was dismissed.

Then hold I'M UP and continue as in T2 step 4.

**T4. Dismiss with Emergency disarm, then stand by**

1. Repeat T1 steps 1-5.
2. Open the Emergency hub and hold Emergency disarm.
3. Stand by for 3 min and log the vibrations.
4. In the log, check `EMERGENCY DISARM`, `Emergency disarm finished: cleared N, remaining 0` and any `POST-DISMISSAL` lines.
5. Then **Resume arming** in Settings.

**T5. Tomorrow is still armed**

1. Use a repeating schedule (e.g. weekdays) instead of a one-off.
2. After T2, open Readiness and tap Verify now. Expected: "Tomorrow … is locked in".
3. In the log, the `Schedule listing` (Emergency stop) or the last `Reconcile … N/N mornings fully armed` line shows tomorrow complete.

**T6. Force-quit and relaunch after dismissal**

1. Repeat T2 through the I'M UP hold.
2. Within 2 s, swipe WakeLock away in the app switcher.
3. Stand by for 3 min.
4. Relaunch WakeLock.
5. In the log, check for a `Launch:` line followed by `Reconcile (launch): …`. If any pulse survived, you'll see `Reconcile (launch): N pulse(s) of dismissed session(s) still in iOS … stopped and cancelled`.
6. Check for no `scheduled` count for today's morning: today isn't re-armed.
7. Check that tomorrow is still armed (T5).

**T7 (optional, without a Clock alarm).** Repeat T2 with no Clock alarm. Compare the `+S s late` values with T1 to separate the clash delay from locked-device lateness.

**What to send back:** the shared log from each test, your notes on the times of every vibration and dismissal, and which device presented each alert (iPhone or Watch).

## 6. Open OS-level questions (unverified)

1. Do pulses that come due while another app's or a Clock alarm is presented sit in `.alerting` hidden? Are they listed in `AlarmManager.alarms`, and as which state? (T1 and T2 logs.)
2. Does `cancel(id:)` or `stop(id:)` on such a hidden pulse take effect, or is it ignored until the pulse is presented?
3. Once an alert is forwarded to the Watch, does a cancel or stop on the iPhone withdraw it? (T2: a vibration on the Watch with no log line.)
4. Does `alarmUpdates` deliver the surfacing `.alerting` transition promptly while WakeLock is suspended? (The guard only works while the process runs; otherwise the next launch cleans up.)
5. Does iOS run the `stopIntent` for Watch dismissals of AlarmKit alerts? (Thread 815064 says not always.)
6. How long can presentation lag on a locked device after a Clock clash? (The reports say 20 s to 4+ min.)
