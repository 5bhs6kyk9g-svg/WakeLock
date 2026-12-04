# Alarm engine validation: Emergency scope and audible fallback

Branch: `validation/alarm-engine`, cut from `feature/v1.2-on-rc` at `f246cea`. This is an isolated validation branch. Nothing has been merged into any release or feature branch.

It covers owner decisions **#3** (Emergency disarm scope) and **#4** (audible fallback with safeguards) from `docs/lock-in/DECISIONS.md` on `strategy/lock-in`.

**No production UI was added or changed.** The settings screens, Home, onboarding and the Emergency disarm screen behave exactly as on `feature/v1.2-on-rc`. Everything new can be reached only through:
- the pure core (`Shared/Core/EngineValidation.swift`, unit-tested);
- new engine methods in `WakeLock/AlarmEngine.swift`;
- a **DEBUG-only** "Engine validation" section in Settings › Advanced › Device tests (`CommitmentTestsScreen`, beside the existing DEBUG limit probe).

---

## 1. Audit: how the engine behaves today (base `f246cea`)

### 1.1 Emergency disarm

| What | Where | Behaviour |
|---|---|---|
| Entry point | `WakeLock/Views/SettingsView.swift:474` (`EmergencyDisarmView.disarm`) → `AlarmEngine.emergencyDisarm()` `WakeLock/AlarmEngine.swift:834` | A single scope, **everything**. |
| Override records | `AlarmEngine.swift:840` → `EmergencyDisarmRules.overridden` `Shared/Core/EngineRules.swift:72` | Every non-test sequence that is running, ringing or starting within 1 h is recorded as *overridden*. |
| Pause | `AlarmEngine.swift:843-845` | Sets `paused` and `pausedSince` in UserDefaults. |
| Two sweeps | `AlarmEngine.swift:847-857`, with `toStop` / `toCancel` at `EngineRules.swift:81,87` | Stops every alerting alarm and cancels **every** alarm iOS holds for WakeLock. If AlarmKit can't be read, it cancels the last known list plus every ledger ID. |
| Ledger | `AlarmEngine.swift:858` → `ledgerAfterDisarm` `EngineRules.swift:93` | Every armed occurrence is forgotten. Dismissed mornings and windows are kept. |
| Reminder | `AlarmEngine.swift:862` | The "not armed" reminder notification is removed. |
| While paused | `AlarmEngine.swift:519-520` (`desired = paused ? [] : planned`), `:975` `recordPausedCommitments` | Nothing is armed, and **every commitment that passes while paused is recorded as overridden**, so streaks break for each day until the person taps Resume. |
| Races | `AlarmEngine.swift:614,630` | An arming pass in flight aborts if `paused` turns on while it awaits. |
| Resume | `AlarmEngine.swift:868`; UI at `SettingsView.swift:141,485` | Records the paused commitments, clears pause, reconciles. |

**Finding A1.** Today an emergency at 06:31 removes tomorrow's and every later morning too. Nothing re-arms until the person finds **Resume arming**. If they forget, the next morning silently doesn't ring. The existing safeguards then fire:
- the "Arming is paused" caution warning;
- the Paused home status.

The "not armed" reminder is suppressed while paused (`updateReminder` returns early at `AlarmEngine.swift:1107`). Decision #3 removes this trap for the default case.

**Finding A2.** Adherence: during a pause, every planned commitment is recorded as overridden (`recordPausedCommitments`). With the "this morning" scope, only the stopped morning is recorded.

### 1.2 How the sound is chosen

| What | Where | Behaviour |
|---|---|---|
| Per-commitment mode | `Shared/Core/WakeModels.swift:166-171` (`AlarmMode` silent / audible / escalate; escalation options 2/5/10/15 min) | Stored on each `WakeSchedule`. Older schedules decode as `.silent` (`WakeModels.swift:118`). |
| Opt-in | `WakeLock/Views/ScheduleEditorView.swift:143,172-174` | Sound or Escalate needs a confirmation alert ("Turn on sound"). Silent is the default. |
| Which alarm is audible | `Shared/Core/WakeModels.swift:226` `firstAudibleIndex`; `Shared/Core/Planner.swift:24,49,65` | The first audible index is `escalateAfterMinutes·60 / effectiveInterval + 1`. Every alarm from that index on is audible. It is nil when the delay is not shorter than the sequence. |
| Per-alarm sound | `WakeLock/AlarmEngine.swift:611` (`audible: occ.isAudible(index:)`), `:699` (`sound: audible ? AudibleSound.alertSound : sound.alertSound`) | **Every alarm is scheduled separately with its own `AlertSound`**, so one sequence can mix silent and audible alarms. This is how escalation already works. |
| Files | `WakeLock/SoundOption.swift:13,22` (`silence.caf`), `:31-34` (`AudibleSound`); `Shared/Core/EngineRules.swift:8-30` (`AlarmSoundPolicy`) | Arming is refused without `silence.caf` (`AlarmEngine.swift:488,601`). If `alert_audible.caf` is missing, audible alarms fall back to **the silent file**, never to the system default. |
| Keys | `WakeModels.swift:212` `keySuffix` | The mode is part of the occurrence key (`-aud`, `-escN`). A silent and an audible commitment at the same time are **never merged**: they are two sequences and two sets of alarms. Changing a mode re-arms that commitment. |
| Tests | `WakeLock/Views/CommitmentsPreview.swift:196` → `runQuickTest(audibleAfter: 60)` `AlarmEngine.swift:900` | The escalation device test. |

**Finding S1.** The escalation is **time-based from the sequence start**. Stopping single pulses on the Watch or lock screen doesn't delay it. Only I'M UP, which cancels the rest of the sequence, prevents it. That is the right semantics for "audible after N minutes of no I'M UP".

**Finding S2.** If `alert_audible.caf` is missing from the bundle, an "audible" commitment is **silently silent**. No warning is shown, because `soundAvailable` checks only the silent file. The new safeguard flags this as critical (`audibleFileMissing`).

**Finding S3.** An escalation delay that isn't shorter than the duration makes the commitment silent all morning (`firstAudibleIndex` is nil). The editor's picker filters these (`ScheduleEditorView.swift:181`), but a later change of duration can create one. The safeguard flags it (`fallbackNeverReached`).

**Finding S4.** Nothing records whether an alarm ever reached the wrist. Onboarding's "It works." (`OnboardingView.swift:455`) means only that I'M UP was pressed during the quick test. AlarmKit gives no Watch-delivery signal, so wrist delivery can only ever be **user-confirmed**.

**Finding S5.** `README.md` still says "There is no audible option". That has been out of date since v1.2. It is a documentation gap only.

**Finding S6 (platform).** A report on iOS 26.5 (ARCHITECTURE [A3]) says a bundled CAF played the **system default** sound. If that happens, both the silent and the audible file are at risk. It can only be checked on the device (tests V4 and V5).

---

## 2. What changed

### 2.1 Pure core: `Shared/Core/EngineValidation.swift` (new; added to the app target in `project.pbxproj`)

- **`EmergencyScope`** is `.thisMorning` or `.allFuture`. `productDefault = .thisMorning` follows owner decision #3.
- **`EmergencyScopePreference.resolve(stored:isExistingInstall:)`** is the migration rule:
  - A stored value is kept.
  - With nothing stored, an **existing install gets `.allFuture`**, today's behaviour, and a new install gets `.thisMorning`.
  - The result is written once, so it never flips later.
- **`EmergencyScopeRules`**:
  - `current(in:alerting:now:earlyWindow:)`: every tracked sequence ringing or running, of any kind: wake-up, Work Lock, Desk Lock or quick test. If there is none, the ones starting within the hour. A later morning is never "current".
  - `plan(scope:...) -> EmergencyPlan`. For `.thisMorning`, it gives:
    - **stop**: every alerting alarm;
    - **cancel**: the current sequences, their re-keyed copies (same commitment, overlapping), untracked alerting alarms, and untracked alarms due inside the stopped window;
    - **dismissals**: the key and scoped window for each stopped non-test sequence, so no reconcile ever re-arms it;
    - **preservedKeys**: every other ledger sequence, left armed;
    - `pausesArming = false`.

    For `.allFuture`, the plan reproduces `EmergencyDisarmRules` exactly, with pause on.
  - `expectedArmedAfter(plan, planned:now:)`: the mornings the follow-up reconcile keeps or re-arms. With `.allFuture` that is none.
- **`AudibleFallbackPolicy`** is `.silentOnly`, `.audibleAfter(minutes:)` or `.audibleAlways`.
  - It is a **view over the stored `AlarmMode` and `escalateAfterMinutes`**. Nothing new is stored, so **no occurrence key changes and nothing is re-armed by the upgrade**.
  - `firstAudibleOffset(settings:)` gives the seconds after the start until the first audible alarm, using the same rule as `Occurrence.isAudible`.
- **`WristDeliveryConfirmation`** is the person's own "It reached my Watch".
  - It records `confirmedAt`, the `iosVersion`, the app build and the source.
  - `status(...)` returns `.never`, `.confirmed(at:until:)` or `.stale(reason)`. A confirmation is stale:
    - after **30 days** (`validDays`), because a Watch change is not detectable;
    - when the **iOS version differs**, which is detectable;
    - when the clock moved back.
  - Unreadable stored data counts as never confirmed.
- **`AudibleSafeguardRules`**:
  - `evaluate(policy:status:settings:audibleBundled:)` returns a level (`none` / `info` / `caution` / `critical`), the reasons and the suggested actions (run a wrist test, suggest audible after 5 min, reinstall). See the table in §2.3.
  - `armedPolicy(stored:status:)` **always returns the stored choice**. A safeguard never switches anything; `changesStoredChoice` is always false.
  - `defaultPolicyForNewCommitment(isExistingInstall:status:)`:
    - existing install: silent;
    - new install with a confirmed wrist test: silent;
    - new install without one: audible after 5 min.

    **This is not wired to the editor.** The editor still starts Silent until the owner approves the UI and confirms this default.
- **`ScheduleListing.summarize(ledger:system:intervalSeconds:)`** gives, per sequence: present/tracked alarms in iOS, how many are ringing, how many are audible, and the profile. It also counts untracked alarms and totals.

### 2.2 Engine wiring: `WakeLock/AlarmEngine.swift`

- `emergencyDisarm(scope: EmergencyScope = .allFuture)`.
  - **The default stays `.allFuture`, so the production call site (`SettingsView.swift:474`) is unchanged.**
  - The old body is untouched.
- `emergencyStopThisMorning()` (new). It:
  1. computes the plan;
  2. records the overrides;
  3. stops and cancels;
  4. saves the ledger (with the dismissals);
  5. verifies against a fresh AlarmKit read and retries once;
  6. reconciles, which tops up tomorrow;
  7. logs a schedule listing.

  It never pauses arming. With nothing current it changes nothing and says so.
- The new stored keys:
  - `emergency.scope.v1`, written once at launch, and only when saved state is readable, so a pre-unlock launch can't look like a new install;
  - `wrist.confirmation.v1`.
- `logScheduleListing(reason:)`, `confirmWristDelivery(source:)`, `clearWristConfirmation()`, `wristStatus`, `audibleSafeguards()` and `logAudibleSafeguards()`.

**Reliability safeguards kept.** The ledger-first cancel, the verify-and-retry, the dismissed windows that block re-arming, the race abort in `apply` (`ledger.isDismissed(occ)` after every await), "never touch a ringing sequence on reconcile" and the silent-only arming refusal are all untouched or reused.

### 2.3 Safeguard matrix

| Policy | Wrist never confirmed | Confirmation stale (30 d / iOS updated) | Confirmed |
|---|---|---|---|
| Silent only | **critical**: run a wrist test, or switch to audible after 5 min | caution: re-run the test | none |
| Audible after N (N < duration) | info: the silent minutes rely on the Watch | info | none |
| Audible after N (N ≥ duration) | **critical**: never audible, plus the silent rules | caution, plus "never audible" | caution ("never audible") |
| Audible always | info: wakes others | info | info |
| Any audible, `alert_audible.caf` missing | **critical**: the audible alarms are silent (reinstall), plus the silent rules | | |

### 2.4 Dev hooks (DEBUG builds only): Settings › Advanced › Device tests › Engine validation

- **Log AlarmKit schedule**: writes the schedule listing to the Troubleshooting log.
- **Emergency: this morning only**: asks for confirmation, then runs `emergencyDisarm(scope: .thisMorning)`.
- **Log wrist status + audible safeguards**.
- **It reached my Watch (record confirmation)**: stands in for the future production button.
- **Clear Watch confirmation**.

The footer shows the stored Emergency preference and the wrist status. Production **Settings › Emergency disarm** still removes everything and pauses arming.

### 2.5 Tests: `Tests/WakeLockCoreTests/EngineValidationTests.swift` (23 tests)

- **Emergency scope:**
  - this morning vs all future, and all future identical to `EmergencyDisarmRules`, including a failed read;
  - **during the last pulse**, and after the sequence finished, which is a no-op that keeps tomorrow;
  - **tomorrow already armed** stays complete, checked with the follow-up `Reconciler.plan`;
  - tomorrow not yet armed is armed by the follow-up reconcile;
  - an early stop within the hour;
  - the **morning boundary**: a sequence that crosses midnight;
  - **DST** fall-back and spring-forward (New York), and a wake time inside the spring-forward gap;
  - several commitments ringing together, while an 08:00 backup is kept;
  - re-keyed copies and untracked alarms in the window, while a future orphan is left for the reconciler;
  - untracked-only alarms give a scoped window or none;
  - a quick test is stopped but neither recorded nor dismissed.
- **Migration:**
  - the scope preference: existing installs get `.allFuture`, new ones `.thisMorning`, a stored value is kept, and it is never flipped;
  - v1.0 schedule JSON decodes as silent only with the key suffix unchanged;
  - an escalating schedule round-trips;
  - the policy round-trips through the stored mode.
- **Audible:**
  - the first-audible offset at 5 s and at the widened 8 s spacing (90 min), and with the delay ≥ the duration;
  - the offset equals `Occurrence.isAudible`.
- **Caps with mixed sound:** silent, escalate and audible commitments at the same time are 3 sequences, never merged. The pending total stays ≤ 720, and the rest goes beyond the budget. A silent sequence never gets an audible alarm.
- **Listing:** audible count per sequence (180 − 60 for escalation at 5 min), untracked count and totals.
- **Wrist confirmation:** never / confirmed / expired at 30 d / iOS updated / clock moved back, and the decode tolerance.
- **Safeguards:** the full matrix above; the stored choice is never switched; the new-commitment default.

---

## 3. Compile and test status

- **`Shared/Core` and all unit tests compiled and ran on Linux** with Swift 6.1.3. The toolchain came from the official `swift:6.1-noble` Docker Hub image, unpacked into a chroot, because `download.swift.org` and GitHub release downloads are blocked by the proxy.
  - CryptoKit doesn't exist on Linux, so a scratch harness supplies a `CryptoKit` shim over `apple/swift-crypto`. The harness is not committed.
  - Result: **244 tests, 5 failures, all pre-existing on `feature/v1.2-on-rc`** (the same 5 fail before and after this change). The 23 new tests all pass.
    - `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources` fails twice. This is an artifact of the harness symlink: `#filePath` resolves outside the repository.
    - `PlannerTests.testSettingsChangeChangesKeys` expects 180 alarms at 10 s, but the 15-min default makes it 90. The expectation is stale.
    - `ReconcilerTests.testMergedOverlappingMorningEndsWithOneImUpAndKeepsFutureMornings` fails twice: `budget: 360` no longer covers two merged mornings.

    Fix the last two separately; they are out of scope here.
  - **Re-run `swift test` on the Mac.**
- **App code (`AlarmEngine.swift`, `CommitmentsPreview.swift`) is NOT compiled.** AlarmKit, UIKit and SwiftUI are unavailable on Linux. Both files pass `swiftc -parse` (syntax only).
  - **Build in Xcode before any device test.**
  - The places most likely to need a fix are the tuple-returning `audibleSafeguards()` and the string interpolation of the enum in the footer `Text`.

---

## 4. Risks

1. **Emergency "this morning" ends every ringing commitment**, including a Desk Lock or Work Lock session, as the existing override does. A separate later backup is kept. Whether "this morning" should end *only* the wake-up is an owner question.
2. **Within the hour before a morning**, "this morning" ends that next morning ("already awake"). If two mornings fall within one hour (for example 23:30 and 00:15), both are current.
3. **Untracked alarms due later than the stopped window** are left for the reconciler, which cancels orphans only while nothing is ringing. They could ring if WakeLock never runs again before then. This is the same as today's I'M UP behaviour.
4. **The follow-up reconcile needs AlarmKit to be readable.** If the read fails, tomorrow is kept as it was (nothing is cancelled), but a missing tomorrow isn't added until the next foreground. Existing warnings and the reminder cover this.
5. **Preference pinning:** `emergency.scope.v1` is written for existing installs at the first launch of a build containing this code. An existing install that has never been armed and has no schedules and no onboarding flag is treated as new.
6. **Wrist confirmation is self-reported** and can be wrong. It expires after 30 days and on iOS updates. Watch re-pairing or a watchOS update is **not detectable** without `WatchConnectivity`; `WCSession.isPaired` might be usable but is unverified.
7. **The new-commitment default for unconfirmed new installs** (audible after 5 min) changes the product's "silent" identity. It needs the owner's decision and isn't wired.
8. **The audible file may play the system default on some iOS builds** (S6), and a mixed sequence doubles the alarm count when a silent and an audible commitment overlap. The caps hold (tested), but fewer mornings fit.
9. **The app-side code is uncompiled** (§3).

---

## 5. On-device test protocol

**Setup:**
- Build **Debug** from Xcode on the iPhone with a paired Watch. The dev hooks are DEBUG-only.
- Clear the Troubleshooting log (Settings › About › Advanced › Troubleshooting log › Clear) at the start of each test.

**Evidence for each test:**
- Share the log (ShareLink) and save it as `V<n>-log.txt`.
- Take screenshots named `V<n>-<step>.png`.
- Note the time and the result in the table at the end.

**What can be verified, and what is only observed:**
- **Verifiable in software:** what AlarmKit holds (schedule listing, Readiness), ledger and override records, and log lines.
- **User-observed only:** vibration or sound on the wrist, sound from the iPhone, and anything on the Watch. **Watch delivery cannot be verified by WakeLock.** Record it as "observed: yes / no / partial", with what you felt or heard.

### V1. Emergency "this morning only" keeps tomorrow armed
1. Create a Daily alarm 3 min from now. Leave Settings › Upcoming at 2 mornings. Wait for **Locked in**.
2. Device tests › **Log AlarmKit schedule**.
   - Expect two lines, Today and Tomorrow, each `180/180 in iOS`.
   - Take screenshot V1-before.
3. When it rings (after the first 2–3 pulses), tap **Emergency: this morning only** and confirm.
4. Expected:
   - The pulses stop within 5 s on both the iPhone and the Watch (observed).
   - Banner: "This morning's alarms are off. Upcoming alarms stay armed."
   - Log: `EMERGENCY STOP (this morning only)`, then `Emergency stop finished: ended 1 …, still present 0, kept 1 future sequence(s)`, then `Schedule listing (after emergency stop)` with only **Tomorrow `180/180 in iOS`** and `paused false`.
5. Home shows **Locked in** for tomorrow, and Readiness is green. Take screenshot V1-after.
6. Settings › Commitments / adherence: today is shown as **overridden**, not missed and not kept.
7. Wait 2 min. No further pulses today (observed).

### V2. Emergency "all future" (production button) is unchanged
1. Same setup as V1. While it rings, use **Settings › Emergency disarm** (3-s hold).
2. Expected:
   - All pulses stop.
   - Log: `EMERGENCY DISARM`, then `Emergency disarm finished: cleared N, remaining 0`.
   - Home shows **Paused**.
   - Device tests › Log AlarmKit schedule shows `0 alarms in iOS, paused true`.
3. Tap **Resume arming**. Log AlarmKit schedule shows the next mornings armed again.

### V3. "This morning" with nothing ringing
1. Have an alarm armed for tomorrow, and nothing within the hour. Tap **Emergency: this morning only**.
2. Expected: banner "Nothing is ringing. Your upcoming alarms stay armed.", and the listing is unchanged.
3. Repeat 30 min before an alarm. Expect that morning to be ended (log `ended 1`) and the following morning kept.

### V4. Audible fallback timing (audible after N)
1. Make a commitment Escalate with "Sound after 2 min" and duration 5 min, starting in 3 min. Phone ring/silent switch: **ring**.
2. Log AlarmKit schedule. Expect `[-esc2]`, `60/60 in iOS`, `36 audible` (5 min at 5 s is 60 alarms; the first audible is #25).
3. When it starts, note the time.
   - Expected: silent haptics for 2:00 ±5 s, then the audible three-pip tone on each alarm (observed on both iPhone and Watch).
   - If the **system default sound** plays instead, the test **fails** (S6).
4. Stop single pulses on the Watch before 2:00. Escalation still starts at 2:00 (S1).
5. Hold I'M UP. Everything stops. Log: `End verified`.
6. Repeat with the ring/silent switch on **silent**, and record whether the audible pulses can be heard.

### V5. Escalation quick test (the existing C2, regression)
Device tests › Escalation test. Expected: silent for 1 min, then audible. Record the observation.

### V6. Unconfirmed-Watch safeguard
1. Device tests › **Clear Watch confirmation**, then **Log wrist status + audible safeguards**.
   - Expect `Wrist delivery: never`.
   - Expect each silent commitment to log `silentOnly → critical ["silentUnconfirmed"]`.
2. Run the Quick test with the Watch on. If you felt it on the wrist, tap **It reached my Watch**.
   - Expect a log line `Wrist delivery CONFIRMED by user (devHook), iOS <version>; valid 30 days`.
   - Expect silent commitments to show `none`.
3. Check that nothing switched: open each commitment in the editor. The Alarm mode is exactly what it was before step 1. Take screenshot V6-editor.
4. After an iOS update (whenever one happens), check the log for `stale(… systemUpdated …)`.

### V7. Watch mirroring with the iPhone outside the room (user-observed only)
1. Put the iPhone, locked, in another room. Wear the Watch in bed. Arm a Once alarm 5 min ahead in Silent mode.
2. Record whether each minute had pulses on the wrist, as a rough count of the gaps you felt.
3. Afterwards, the log shows the RINGING lines (the iPhone's view only). **This doesn't prove the Watch received them.**

### V8. DST
- Arm a Daily alarm for the morning after the next DST change. Take Log AlarmKit schedule screenshots the evening before and the morning after.
- Expected: the first alarm at the local wake time on both days. With the "this morning" emergency on DST morning, the next morning is kept (`kept 1`).
- If no DST change falls within the test window, record "not run" and rely on the unit tests.

### V9. Low battery, Low Power Mode, Focus and Do Not Disturb
For each of these conditions:
- Low Power Mode on and charging;
- battery below 20 % and not charging;
- Sleep Focus;
- Do Not Disturb;
- Watch Silent Mode on;

arm a Once alarm 3 min ahead. Expected: it rings (observed). For a silent alarm, the Watch vibrates. For an escalate alarm, the tone plays after N. The log has the `Low Power Mode →` lines where relevant. Run "this morning" once under DND and expect V1's results.

### V10. Reboot
1. Arm a Daily alarm 10 min ahead, and have tomorrow armed.
2. Restart the iPhone and unlock it once. Before opening WakeLock, wait for the alarm. Expected: it rings (observed).
3. Then open WakeLock and run Log AlarmKit schedule. Today's and tomorrow's sequences are present, and there are 0 untracked.

### V11. App killed
1. Arm an alarm 3 min ahead and force-quit WakeLock. Expected: it rings.
2. Open WakeLock while it rings and use **Emergency: this morning only**. Expected: as in V1.

### V12. Update from v1.0 or the release candidate, preserving settings
1. Install the **release candidate** (`design/signature`) build. Create two alarms (one silent; one escalate if available on that build), change the duration to 30 min, and arm.
2. Without deleting the app, install this branch's Debug build over it.
3. Expected:
   - schedules, duration and modes are unchanged (editor screenshots);
   - the Troubleshooting log has no `Re-arm: cleared` line, and the occurrence keys are unchanged (Log AlarmKit schedule shows the same sequences, `N/N in iOS`, without re-arming);
   - the Device tests footer shows `Emergency preference: allFuture`.
4. Settings › Emergency disarm still says it removes everything and pauses (V2).
5. **Fresh install** (delete the app first): the footer shows `Emergency preference: thisMorning`.

### Results table

| Test | Date/time | Build | Verified in software (log / listing) | Observed on wrist / ears | Pass? | Evidence files |
|---|---|---|---|---|---|---|
| V1 | | | | | | |
| V2 | | | | | | |
| V3 | | | | | | |
| V4 | | | | | | |
| V5 | | | | | | |
| V6 | | | | | | |
| V7 | | | n/a (iPhone view only) | | | |
| V8 | | | | | | |
| V9 | | | | | | |
| V10 | | | | | | |
| V11 | | | | | | |
| V12 | | | | | | |

## 6. Before this can ship
- The owner approves the Emergency UI. Options: two buttons ("Stop this morning", the default, and a separate "Turn off all future alarms"), or a scope choice in the hold screen.
- Then switch the production call site to `engine.emergencyDisarm(scope: engine.emergencyScopePreference)` and update the "All WakeLock alarms removed. Arming is paused." copy for that path.
- The owner approves the "It reached my Watch" button (quick test result screen and onboarding) and where safeguard warnings appear (Home warnings or the editor).
- The owner decides the new-commitment default for unconfirmed new installs (§2.1).
- Build in Xcode, run `swift test` on the Mac, and run V1–V12.
