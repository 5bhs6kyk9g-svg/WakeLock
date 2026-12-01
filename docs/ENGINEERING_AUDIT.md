# Engineering audit: reliability (1 Dec 2026)

Scope: `WakeLock/AlarmEngine.swift`, `Shared/Core/*` (Planner, Reconciler, models), `Shared/*`, `WakeLock/Views/*`, `Tests/`, plus README, RELIABILITY and TESTING.

Baseline: commit `07696b1`. It is identical to `release/v1.0-overnight-pass`, the build that passed the overnight test this morning. Line numbers marked "was" refer to that commit. All other line numbers refer to this branch.

> **The changes on this branch have NOT been compiled.** This environment has no Swift toolchain. Only a tree-sitter syntax check (`scripts/swift_syntax_check.py`) was run, and it passed. Before merging, you must:
> 1. run `swift test` on the Mac: 34 existing tests plus 3 new ones, all passing;
> 2. build in Xcode for the device with 0 errors and 0 warnings;
> 3. repeat TESTING.md D1 (Quick Test + I'M UP) and D2 (a Once alarm 3 minutes ahead) on the iPhone and Watch.
>
> If anything fails, `release/v1.0-overnight-pass` is the known-good build. This branch never touched it.

The core mechanism is unchanged: one silent `.fixed(date)` AlarmKit alarm per interval, and I'M UP ends the morning. No view or layout code was changed.

## Summary of findings

| # | Finding | Severity | Implemented |
|---|---|---|---|
| 1 | Running copy of a morning survives I'M UP after a mid-sequence key change; duplicate alarms | High | **Yes** (Core + tests) |
| 2 | Empty in-memory state if the process starts before first unlock after a restart → could cancel every alarm | High | **Yes** (engine guard) |
| 3 | Signing expiry: the app can't open, so I'M UP is impossible and the horizon stops being topped up | High | Recommendation |
| 4 | I'M UP did nothing at all if reading AlarmKit failed; a failed verification read counted as "verified" | Medium | **Yes** (engine) |
| 5 | Background-task expiration handler never ends the task → iOS may kill the app mid-arm | Medium | Recommendation |
| 6 | Back-to-back schedules (06:30 + 07:00 at 30 min) merge into one 60-min sequence, which contradicts the README's "07:00 backup is untouched" | Medium | Recommendation (needs your decision) |
| 7 | Time-zone change while WakeLock isn't opened: armed mornings fire at the old absolute time | Medium | Documented limitation |
| 8 | At the iOS limit, the "keep partial" morning could be a running one, so the real next morning was rolled back | Low–Med | **Yes** (engine) |
| 9 | Over 1,080 alarms at once is unverified; the budget ignores alarms of a running sequence | Low–Med | Recommendation |
| 10 | Emergency disarm dropped `dismissedWindows` | Low | **Yes** (engine) |
| 11 | I'M UP on a Quick Test records a dismissal window that can suppress an overlapping real morning | Low | Recommendation |
| 12 | The learned iOS limit is re-probed only at process launch | Low | Recommendation |
| 13 | A sequence that crosses midnight drops out of `planned`, so it can't be topped up | Low | Recommendation |
| 14 | Main-thread cost during arming: O(n²) `alarmUpdates` ingest; DiagnosticLog does file I/O synchronously | Low | Recommendation |
| 15 | `verifyNow` banner can show a stale summary | Low | Recommendation |
| 16 | Docs disagree on the signing expiry date; TESTING.md doesn't record the overnight pass | Low | Recommendation |
| 17 | Sleep Focus, Silent Mode, Clock and Sleep Schedule alarms | Info | Nothing to fix in code |
| 18 | Device restart and force-quit | Info | See #2 |

---

## Findings

### 1. A running copy of a morning survives I'M UP, and duplicate alarms are created (High, implemented)

**Evidence**
- `Occurrence.key` encodes the absolute start, interval and count (`Shared/Core/Planner.swift:36-37`). A settings change (duration or interval) or a time-zone change gives the same morning a new key.
- Reconciler step 4 (was `Reconciler.swift:171`) kept any ledger occurrence that was `ringing || running`, even when it was no longer wanted.
- Step 5 (was `Reconciler.swift:184`) counted only the new key's own ledger entry as "present", so it re-scheduled every future fire date of the running sequence. The result was two AlarmKit alarms per fire date.
- `imUp()` (`AlarmEngine.swift:534-`) ends only the target occurrence (`activeOccurrence`, the one ringing) plus *untracked* alarms. The other copy is tracked, so it is not an orphan and was not cancelled.
- The reconcile after I'M UP then saw the other copy as dismissed (not chosen) but still `running`, so step 4 kept it.

**User impact**
- Trigger: changing the duration or interval while a sequence rings or is within 60 s of ringing, or a time-zone change during a sequence.
- I'M UP says "Good morning", but alarms keep firing for the rest of the copy's window. This breaks the app's central promise.
- Before you press I'M UP, every vibration is doubled, and the morning counts double against the iOS limit.

**Fix (implemented)**, `Shared/Core/Reconciler.swift`
- Step 4 (`:171-182`): a ringing or running occurrence whose window was dismissed is cancelled instead of left to finish. "Dismissed ⇒ never armed" now also means "dismissed ⇒ never left armed".
- Step 5 (`:188-205`): fire dates already held by another tracked, non-test occurrence that stays are not scheduled again.
- New `Ledger.isDismissed(key:start:end:)` (`:53-56`). `isDismissed(_:)` now calls it, with identical behaviour.
- Tests in `ReconcilerTests.swift`:
  - `testKeyChangeMidSequenceDoesNotDuplicateRunningAlarms`
  - `testImUpAfterKeyChangeMidSequenceLeavesNothingArmed`
  - `testRunningOccurrenceOverlappingDismissedWindowIsCancelledEvenIfRinging`
- Normal mornings are unaffected. A running occurrence that is *not* dismissed is still never touched (`testRunningOccurrenceIsNeverTouched` still applies). The Planner merges overlapping windows, so two *wanted* occurrences never share fire dates.

### 2. Empty state when the process starts before first unlock (High, implemented)

**Evidence**
- The ledger is written with `.completeFileProtectionUntilFirstUserAuthentication` (`AlarmEngine.swift:786`). Schedules and settings live in `UserDefaults`. Both read as empty before the first unlock after a restart. This is the well-known "UserDefaults empty after prewarm or background launch" behaviour.
- `init` (was `:94-105`) silently fell back to `schedules = []` and `ledger = Ledger()`.
- There is a plausible path:
  1. The phone restarts overnight (crash, update, or battery).
  2. AlarmKit fires before first unlock **[DOC Q2]**.
  3. You press Stop on the lock screen, and `StopWakeAlarmIntent` runs *in the app process* (`Shared/StopWakeAlarmIntent.swift`). That creates the App and its `@StateObject AlarmEngine` with empty state.
  4. You unlock and open WakeLock. The same process is resumed, `start()` runs, and the reconcile sees `desired = []` and an empty ledger.
  5. Nothing happens while anything rings, because orphan cleanup is skipped. After I'M UP, though, **every remaining WakeLock alarm (all later mornings) is an "orphan" and is cancelled**, and the home screen shows no alarms.
  6. If you then add an alarm, `saveSchedules()` overwrites your real schedule list.

**User impact:** after a night with a restart, later mornings can be silently disarmed and schedules can be lost. Whether iOS launches the intent before first unlock is **[UNVERIFIED]**. The guard is cheap, and does nothing in the normal path.

**Fix (implemented)**, `AlarmEngine.swift`
- `stateLoaded` (`:78-82`) is false only when `ledger.json` exists but can't be read (`:111-114`).
- `ensureStateLoaded()` (`:117-129`) re-reads the ledger, schedules, settings, sound and pause state once they become readable.
- `reconcileOnce` refuses to cancel or arm anything until then (`:344-348`).
- `imUp` re-reads first (`:536`), but still always proceeds, so it can end the ringing alarms.
- A corrupt but readable ledger behaves as before: it decodes to empty, and the orphans are re-created.

**Further recommendation:** in `start()`, defer `engine.start()` until `UIApplication.shared.isProtectedDataAvailable`, or listen for `protectedDataDidBecomeAvailableNotification`. Device-test it by restarting, letting a Once alarm fire before unlocking, pressing Stop on the lock screen, then unlocking and checking Diagnostics for "Saved state read late".

### 3. Signing expiry (High, recommendation)

**Evidence**
- `Config/Signing.xcconfig` contains only the team and bundle ID. It holds **no** expiry date.
- README says the certificate expires **3 Oct 2027**. RELIABILITY says the profile expires 1 Dec 2027 and the certificate 3 Oct 2027.
- A development profile stops being valid when its signing certificate expires, so the effective date is **3 Oct 2027**.

**What happens at expiry**
- iOS refuses to launch an app whose profile or certificate has expired.
- Already-scheduled AlarmKit alarms are held by the system. Whether they still fire for an app that can't launch is **undocumented [UNVERIFIED]**. Two outcomes are possible, and both are bad:
  - **They still fire.** The morning can't be ended: I'M UP is in the app, and the app won't open. The 30-minute sequence runs to the end. The only escapes are Settings → WakeLock → Alarms off, or deleting the app.
  - **They don't fire.** You sleep through, with no warning.
- Either way, no top-up happens, so after at most `armAhead` mornings nothing is armed. The silent reminder notification is also scheduled by the app, so it stops too.

**Recommendation**
1. Set a calendar reminder to rebuild and reinstall before **mid-September 2027**.
2. After design approval, add a non-layout warning through the existing `warnings(now:)` (caution 30 days before, critical 7 days before). It would read `ExpirationDate` from `embedded.mobileprovision`. It isn't implemented, because it is user-visible.
3. Reconcile the expiry dates stated in README and RELIABILITY.

### 4. I'M UP did nothing if AlarmKit couldn't be read (Medium, implemented)

**Evidence**
- Was `AlarmEngine.swift:505`: `guard let system = readSystem() else { return false }`. If that read threw, nothing was stopped or cancelled, and there was no banner.
- The verify step used `readSystem() ?? []`, so a failed read was reported as "I'M UP verified".
- The target came from `systemAlarms` (the stream copy), not the fresh read.

**User impact:** in a transient AlarmKit error, the press is silently ignored while alarms continue, or a false "verified" is logged.

**Fix (implemented)**, `AlarmEngine.swift:536-540` and `:567-572`
- I'M UP falls back to the last known state and updates `systemAlarms` from the fresh read before choosing the target.
- A failed verification read uses the earlier list, which yields the existing "could not be removed → Emergency disarm" banner instead of a false success.

### 5. The background-task expiration handler doesn't end the task (Medium, recommendation)

**Evidence:** `AlarmEngine.swift:432-434`. The expiration handler only logs. UIKit requires `endBackgroundTask` to be called from the handler, otherwise the app is terminated when background time runs out.

**User impact**
- Locking the phone right after an edit that arms 1,080 alarms can get WakeLock killed mid-arm.
- The ledger is saved every 20 alarms, so the next foreground self-heals (orphans are re-created). The impact is a crash log and a delayed arm, not a missed morning.

**Recommended fix** (not implemented, because it is concurrency-sensitive without a compiler):
- Store the identifier in a property (`private var armingTask: UIBackgroundTaskIdentifier = .invalid`).
- In the handler, call `MainActor.assumeIsolated { self?.endArmingTask() }`. That method ends the task and sets it to `.invalid`.
- Make the `defer` call the same method.

### 6. Back-to-back alarms are merged (Medium, needs a decision)

**Evidence**
- `Planner.swift:73` merges a window if `w.start <= last.end + interval`.
- With the defaults, 06:30 ends at 06:59:55, so a 07:00 alarm is merged into one 60-minute sequence. I'M UP at 06:35 then also ends the 07:00 alarm.
- README and RELIABILITY say: "Separate later alarms (e.g. a 07:00 backup) are untouched."

**User impact:** a backup alarm exactly one duration later doesn't ring after I'M UP. That is contrary to the docs, though it may be what you want.

**Options**
- (a) Change `<=` to `<` in the merge condition. Exactly adjacent windows then stay separate, and windows closer than one interval still merge. Add a Planner test for this.
- (b) Fix the docs to say "a backup must start more than one interval after the first sequence ends".

This isn't implemented, because it changes the behaviour of a morning that currently works.

### 7. Time-zone change without opening the app (Medium, documented limitation)

**Evidence**
- Alarms are `.fixed(Date)`, which is absolute (`AlarmEngine.swift:522`). Re-planning happens only on reconcile (`:153`, `NSSystemTimeZoneDidChange`, foreground, or BG refresh).
- RELIABILITY already states this.

**Edge cases**
- A zone change during a running sequence keeps the old sequence (it is running) and arms the new local-time morning as well, so you may be woken twice on travel day.
- One-off `DayStamp`s are interpreted in the new zone.

**Recommendation:** none in code beyond what exists. Add to TESTING.md D11: "change zone, don't open the app, observe old-time ring".

### 8. The partial morning kept at the iOS limit (Low–Medium, implemented)

**Evidence**
- Was `AlarmEngine.swift:379`: `primaryKey = chosen.first { $0.end > now }`.
- During a running sequence (a foreground before I'M UP), that is the running one. If the limit was hit while arming tomorrow, tomorrow was treated as non-primary and **rolled back completely** (was `:455-458`).
- A running sequence that wasn't primary could itself be rolled back.

**Fix (implemented)**
- The primary is the first chosen occurrence starting after the 60 s lead (`:406-408`).
- In the limit branch, an occurrence that is running or imminent is never rolled back (`:481-483`).

### 9. Alarm volume and the iOS limit (Low–Medium, recommendation)

**Evidence**
- The default is 360 alarms × `armAhead` 3 = 1,080, and up to 720 × 7 = 5,040 (`WakeModels.swift:102-115`).
- 360 is device-verified. 1,080 and above is **[UNVERIFIED]** (TESTING D3).
- The budget (`Reconciler.swift:148-168`) counts only *future* occurrences. A running sequence's alarms also occupy iOS capacity, so a reconcile during a sequence can exceed a learned limit, hit it again and roll back the furthest morning. This self-corrects after I'M UP.
- On the limit, `learnedCapacity` = total alarms in iOS at that moment (`AlarmEngine.swift:477`), including running alarms and orphans, so it may under-read for 24 h.

**Recommendation**
- Run D3 and record the number.
- Consider capping the `armAhead` options at 3 until 2,520 is verified.
- Optionally pass the count of present running alarms into the budget.

### 10. Emergency disarm dropped dismissal windows (Low, implemented)

**Evidence:** was `AlarmEngine.swift:563-565`. Only `ledger.dismissed` was preserved.

**User impact:** after I'M UP, then a settings change (which changes the key), then Emergency disarm, then Resume, the same morning could be re-armed.

**Fix:** windows are preserved too (`:599-603`).

### 11. A Quick Test dismissal window can hide a real morning (Low, recommendation)

**Evidence:** `imUp` calls `ledger.dismiss` for test occurrences too (`:559`). The window is about 1 minute. Any real occurrence overlapping it is treated as dismissed (and, after fix #1, cancelled if it is running).

**User impact:** only if a Quick Test is run within about 70 s before, or during, a real sequence.

**Fix:** skip `ledger.dismiss` when `target.isTest`. Just remove the test occurrence.

### 12. The learned limit is only re-probed at launch (Low, recommendation)

**Evidence:** the 24 h expiry is checked only in `init` (`:106`). A long-lived process keeps a stale limit.

**Fix:** check `capacityDate` age at the start of `reconcileOnce`.

### 13. A sequence crossing midnight drops out of `planned` (Low, recommendation)

**Evidence:** the Planner starts at `startOfDay(now)` (`Planner.swift:53-56`). Step 4 keeps a 23:50 sequence after midnight (running), but it can no longer be topped up.

**Fix:** start the loop at `offset = -1`. The existing `end >= now` filter already drops finished ones. Add a test.

### 14. Main-thread cost during arming (Low, recommendation)

**Evidence**
- `alarmUpdates` delivers the whole alarm list after each `schedule` call. `ingest` and `logTransitions` rebuild dictionaries over up to 1,080+ alarms each time, which is O(n²) per arm, on the main actor (`AlarmEngine.swift:143`, `ingest`).
- `DiagnosticLog.log` does a synchronous file stat, open and write on the caller's thread, and creates a `DateFormatter` per line (`Shared/DiagnosticLog.swift:30, 61, 68`).
- Overnight, no WakeLock code runs, so battery impact is limited to arming time and the Watch haptics.

**Fix:** coalesce `alarmUpdates` (keep only the latest value while `progress != nil`), and use a cached formatter.

### 15. The `verifyNow` banner can be stale (Low, recommendation)

**Evidence:** `reconcile` returns immediately if a pass is already running (`:333`), so `verifyNow` (`:621-625`) shows the previous summary.

**Fix:** wait while `reconciling` before reading the summary, in the same way as `runQuickTest` (`:636`).

### 16. Documentation drift (Low)

- The signing dates differ between README and RELIABILITY (see #3).
- TESTING.md D10 (overnight) is still unchecked, although it passed this morning. Record the date, settings and observations.
- README's test count becomes 37 once this branch passes.

### 17. Sleep Focus, Silent Mode, and native Clock and Sleep Schedule alarms (Info)

- AlarmKit breaks through Focus **[DOC Q5]**. Silent mode is device-verified. WakeLock has no code path that depends on either.
- The reminder notification uses `.active` (`:764`), so under Sleep Focus it is held until Focus ends. That is acceptable, because it is sent 10 h before (`:757`). `.timeSensitive` would need the entitlement.
- With a Clock alarm at the same time, one press dismisses all *currently alerting* alarms **[DOC Q8]**, and the next WakeLock alarm comes 5 s later. Nothing to fix. Run D9.

### 18. Device restart and force-quit (Info)

- AlarmKit alarms persist across reboot and force-quit **[DOC Q2]**, and nothing at fire time depends on WakeLock.
- The only app-side risk found is #2, now guarded. D7 should still be run.

---

## What is solid

- **The mechanism.** All alarms are pre-scheduled one-shot `.fixed` alarms with independent IDs. Nothing at wake time depends on the app. Stop on the Watch or lock screen can't end a morning. This is device-verified.
- **Silent by construction.** There is no `.default` sound path. `SoundOption` only offers bundled files, and arming is refused if the file is missing (`reconcileOnce`, `soundAvailable`).
- **Ledger plus pure reconciler.** Decisions are pure, unit-tested and idempotent: a second pass is a no-op. Orphans are cleaned, but never while anything rings, and never within the 60 s lead. Running sequences are only topped up with dates more than 5 s ahead, so stopped alarms never come back.
- **Daylight saving.** Each morning is resolved with `.nextTime` / `.first` in its own day's offset, and absolute 5 s spacing keeps a sequence that crosses a transition intact. Skipped times (02:30 → 03:00) and repeated times (first occurrence only) are unit-tested for Sydney.
- **Crash safety while arming.** The ledger is saved every 20 alarms. Any alarms that end up untracked are still ended by I'M UP's orphan sweep, which uses the window.
- **Race handling.** Reconcile passes are serialised (`reconciling` and `reconcileAgain`). After every `await schedule`, arming aborts if I'M UP or disarm ran in the meantime. Quick Test is serialised with reconcile.
- **Limit handling.** It keeps the next morning even if partial, rolls back later partial mornings, learns the limit and re-probes it after 24 h.
- **Honest status.** Armed shows only when the verified count equals the expected count. There is a silent reminder the evening before an unarmed morning.
- **Recovery path outside the app.** Settings → WakeLock → Alarms off, or deleting the app, is documented.

## Changes on this branch

| Commit | Files | What |
|---|---|---|
| `78e2b62` | `Shared/Core/Reconciler.swift`, `Tests/WakeLockCoreTests/ReconcilerTests.swift` | #1, plus 3 unit tests |
| `adecc1b` | `WakeLock/AlarmEngine.swift` | #2, #4, #8, #10 |
| (this doc) | `docs/ENGINEERING_AUDIT.md` | Audit |

The changes are uncompiled and must pass `swift test` and an Xcode device build (0 warnings), plus D1 and D2 on the device, before merging into `main`.
