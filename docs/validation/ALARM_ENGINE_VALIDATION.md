# Alarm engine validation: Emergency scope and audible fallback

Branch: `validation/alarm-engine`, cut from `feature/v1.2-on-rc` at `f246cea`. This is an isolated validation branch. Nothing has been merged into any release or feature branch.

It covers owner decisions **#3** (Emergency disarm scope) and **#4** (audible fallback with safeguards) from `docs/lock-in/DECISIONS.md` on `strategy/lock-in`, updated to the owner's **final decisions of 2026-12-04** (§0).

**No production UI was added or changed.** The settings screens, Home, onboarding and the Emergency disarm screen behave exactly as on `feature/v1.2-on-rc`. Everything new can be reached only through:
- the pure core (`Shared/Core/EngineValidation.swift`, unit-tested);
- new engine methods in `WakeLock/AlarmEngine.swift`;
- a **DEBUG-only** "Engine validation" section in Settings › Advanced › Device tests (`CommitmentTestsScreen`, beside the existing DEBUG limit probe).

---

## 0. Final owner decisions (2026-12-04) and how this branch implements them

### 0.1 Decision #3: Emergency disarm stops the current wake alarm only

The new default scope is **`EmergencyScope.currentWakeAlarm`** (it replaces the earlier validation scope `.thisMorning`; a stored `"thisMorning"` from a DEBUG validation build is read as `.currentWakeAlarm` and rewritten once). It:

- stops and ends **the wake sequence ringing or running now**: a wake-up commitment (`kind == .wake`, iPhone- or Mac-dismissed), started and not past its last alarm + 30 s, or with an alarm alerting;
- ends with it **every wake sequence overlapping it**, transitively. Same-profile wake schedules are already merged by the planner into one sequence; overlapping wake schedules with different sound profiles (for example a silent 06:30 and an escalating 06:40) are separate sequences but **one wake alarm**, so they end together, exactly as I'M UP treats them;
- records an **override for that wake alarm only** (one attendance record per ended wake sequence; quick tests are never recorded);
- **does not touch** Desk Lock or Work Lock sessions (`kind == .work`), even when they ring at the same moment: their pulses keep ringing and their alarms stay armed. The plan lists them in `otherCommitmentsKept` and the engine logs them;
- **does not touch** bedtime distraction blocking (the engine's emergency path never calls `BlockingShared`);
- **does not touch** any future alarm, and **never pauses arming**. The follow-up reconcile tops up the horizon.

Untracked alarms (left by a crash mid-arm) cannot be attributed to a commitment. Every **ringing** untracked alarm is stopped (it may be the wake alarm, and stopping it cannot end a tracked commitment), and untracked alarms due inside the ended wake window are cancelled. When only untracked alarms ring, the window recorded as ended is scoped to **wake schedules only**.

**The hour-before edge (decided here, for owner confirmation).** An emergency pressed while no wake alarm is ringing or running, including in the hour before a wake alarm, **does nothing to that alarm**: it stays armed, nothing is recorded, and the plan reports it in `upcomingWakeKept`. Reasons:
1. Emergency is for stopping something that is happening. Pre-cancelling a morning is a different intent ("skip / disable"), which the separate, explicit **`.allFuture`** scope ("turn off all future alarms") still covers, as does editing or disabling the schedule.
2. A mis-tap or a panicked press the evening before can't silently remove the next morning.
3. It keeps Emergency from becoming a no-cost way to cancel a commitment ahead of time.
4. If the person is already awake in that hour, I'M UP's early window (`earlyDismissWindow`, 1 h) remains the way to end the morning early, and is recorded as kept, not overridden.

Banner for that case (engine): "No wake alarm is ringing. Your upcoming alarms stay armed." (or, if a Desk Lock session is active, "No wake alarm is ringing. Desk Lock ends at your Mac or with its Emergency override.").

#### Behaviour table (`.currentWakeAlarm`)

| Situation when Emergency is pressed | Wake alarm | Other commitments | Future alarms | Adherence |
|---|---|---|---|---|
| Wake alarm ringing | Stopped, cancelled, window dismissed (never re-armed) | Untouched | Kept | Override for that wake |
| Wake sequence running between pulses | Same as ringing | Untouched | Kept | Override for that wake |
| Wake alarm ringing during its last pulse | Same as ringing | Untouched | Kept | Override for that wake |
| Wake alarm ringing + Desk Lock ringing | Wake stopped | **Desk keeps ringing**; ends at the Mac or with its own Emergency override | Kept | Override for the wake only |
| Wake alarm ringing + Desk Lock due later (pending) | Wake stopped | Desk stays armed and complete | Kept | Override for the wake only |
| Only a Desk Lock / Work Lock ringing | No-op | Untouched (use its own exit) | Kept | Nothing |
| Overlapping wake schedules (merged morning) | All overlapping wake sequences end together | Untouched | Kept (a later, non-overlapping wake alarm is kept) | Override for each ended wake sequence |
| In the hour before a wake alarm (nothing running) | **No-op: stays armed** | Untouched | Kept | Nothing |
| After the sequence finished | No-op | Untouched | Kept | Nothing (the morning is already recorded by the existing rules) |
| Only untracked alarms ringing | Stopped; window scoped to wake schedules | Untouched | Kept | Nothing (no tracked commitment) |
| Quick test ringing | Stopped and removed | Untouched | Kept | Never recorded |
| `.allFuture` (explicit "turn off all future alarms") | Everything removed, arming paused, as v1.0–v1.2 | Every WakeLock alarm removed | None until Resume | Override for everything running/within 1 h, then every paused commitment |

#### Do other restrictions keep their own accessible emergency exit? (code audit at this branch's HEAD)

| Restriction | Own exit today | Where | Accessible? |
|---|---|---|---|
| **Desk Lock** session (Mac-dismissed, work or wake) | **Emergency override**, hold 3 s (was 5 s until the 5 Dec 2026 decision), recorded as override | Button: `WakeLock/Desk/DeskViews.swift:27` (in `DeskEndPanel`, shown on Home `WakeLock/Views/HomeView.swift:367-369` while ringing `:684-685` or due within the hour `:859`; also in `DeskSessionSheet` `WakeLock/Views/CommitmentsPreview.swift:119-128`). Sheet: `DeskViews.swift:147` (`OverrideSheet`), hold at `:170`. Engine: `WakeLock/Desk/AlarmEngine+Desk.swift:220` (`emergencyOverride`) | **Yes**: `accessibilityAction(named: "Override now")` in `OverrideSheet`, now behind a confirmation alert ("Override this Desk Lock?"). |
| **Work Lock** session (iPhone-dismissed `kind == .work`) | No emergency exit, but the normal end is always available: the Home hold pill "I'M HERE" | `HomeView.swift:678-681`; engine `activePhoneOccurrence` `WakeLock/AlarmEngine.swift:398` | Yes (the hold pill has an accessible end). It is recorded as **kept**, not overridden: there is no "override" record for a Work Lock. Owner to decide whether that matters. |
| **Bedtime distraction blocking** (Screen Time shield) | **Emergency unlock (hold 3 s)**, lifts the shield until wake-up, records the bedtime as overridden | Button: `WakeLock/Sleep/SleepSettingsViews.swift:68-71` (Settings › Distraction blocking › Block apps at bedtime, `CommitmentsPreview.swift:79-81` → `BlockingPreviewScreen` `:103-105`). Engine: `WakeLock/Sleep/BlockingManager.swift:121` (`emergencyUnlock`) | **No, gap.** The button's action is empty and the unlock is only a `simultaneousGesture(LongPressGesture(minimumDuration: 3))`, with no `accessibilityAction`, so VoiceOver / Switch Control users have no dependable way to trigger it. It is also shown only while `isShieldingNow` (`BlockingManager.swift:113`); if the extension applied a shield the app's own window calculation doesn't see, the button is hidden. The system-level exit (iOS Settings › Screen Time, remove WakeLock's access) always works and is mentioned in the footer (`SleepSettingsViews.swift:77`). **Not fixed here** (no UI changes on this branch). |
| Sleep Focus | Not a WakeLock restriction: WakeLock cannot turn Focus on or off | `WakeLock/Sleep/AlarmEngine+Sleep.swift:8` | n/a |

The production **Settings › Emergency disarm** (`.allFuture`) remains a universal backstop for alarms (it removes every WakeLock alarm, including Desk Lock's), but it does **not** lift the blocking shield.

### 0.2 Decision #4: five-minute audible fallback only with explicit consent

- **`AudibleFallbackConsent`** records the person's answer in setup: `decision` (granted / declined), `decidedAt`, `copyVersion` (the copy shown, `currentCopyVersion = 1`) and `source`. Stored under `audible.fallback.consent.v1`. A grant on copy older than `minimumCopyVersion` counts as never asked; unreadable data counts as never asked, never as a grant.
- **`AudibleFallbackRules.applies`**: the engine arms "audible after 5 min" in place of the stored choice only when **all** hold:
  1. the commitment is a **wake-up** (Desk Lock / Work Lock sessions are never made audible);
  2. its stored choice plays no sound with the current settings (silent, or an escalation delay ≥ the duration);
  3. wrist delivery is **not currently confirmed** (never, or stale: 30 days, iOS updated, clock moved back);
  4. consent is **granted**;
  5. five minutes is shorter than the sequence (a 5-min sequence can't reach it: stored choice + warning instead).
- It is applied **at arming time** (`AlarmEngine.armedSchedules` → `Planner`), **never stored** into the schedule. The person's stored mode is unchanged and the editor still shows it. New commitments always start silent (`defaultPolicyForNewCommitment` now always returns `.silentOnly`).
- **No consent (never asked) or declined:** the stored choice is armed unchanged; **never silently make sound**. The existing safeguard is raised instead (critical when never confirmed, caution when stale). Never asked: the safeguard's action is `askFallbackConsent` (show the consent step) instead of suggesting a mode change. Declined: only "run a wrist test"; WakeLock doesn't ask again.
- **Consent, then a Watch confirmation:** the silent choice is armed silent again (`silentIsHonoured`), the safeguard drops to none. Recording a confirmation re-arms future mornings (`reconcile`); a morning already ringing is never touched. If the confirmation later goes stale, the consented fallback applies again; the copy says so.
- **Existing installs:** no consent record, so nothing changes: same keys, nothing re-armed, until they go through the consent step.
- A fallback-armed morning is keyed `-esc5` like any escalation, so turning the fallback on or off re-arms future mornings once (ringing ones are never touched).

#### Consent copy proposal (copy version 1, PENDING OWNER APPROVAL; edited by the owner 5 Dec 2026)

Status: still **copy version 1** (not shipped, not yet approved as a whole). Owner edits of 5 Dec 2026 applied below: the speaker sentence and the "Who will hear it" line. The Silent-mode sentence stays out pending device test V4. The UI is built behind `UIFlags.audibleFallbackConsent` (OFF) in `D2AudibleConsentView` (strings: `AudibleConsentCopy`, `Shared/Core/D2/AlarmConfig.swift`).

> **If your Watch doesn't wake you**
>
> WakeLock alarms are silent. They tap your wrist through your Apple Watch. You haven't yet confirmed that a test alarm reached your Watch, so WakeLock can add sound as a backup.
>
> **If you allow sound:**
> - Your alarm starts silent, as usual.
> - If you haven't held I'M UP after 5 minutes, the rest of that alarm plays a sound from your iPhone until you do. Stopping a single pulse on your Watch doesn't prevent this; only I'M UP does.
> - The sound comes from your iPhone's speaker. Anyone in the room will hear it. *[Pending V4 step 6: "It can play even when your iPhone is on Silent." Keep or remove this sentence based on the device result.]*
> - When you confirm that a test alarm reached your Watch, your alarms go back to fully silent. If that confirmation is more than 30 days old, or iOS has updated since, the sound backup comes back until you confirm again.
> - Desk Lock and work sessions never use this sound.
>
> *Who will hear it:* anyone in the room or nearby, such as a partner, family or housemates.
>
> You can change this any time in an alarm's Sound settings. *(Location filled by the D2 UI.)*
>
> **[Allow sound after 5 minutes]**   **[Keep silent]**
>
> *After "Keep silent":* Your alarms stay silent. Because a silent alarm only works if it reaches your wrist, WakeLock will keep reminding you to test your Watch.

Notes for the owner: the bracketed location and the Silent-switch sentence depend on UI placement and device test V4. Any material change to what the copy promises should bump `currentCopyVersion` and `minimumCopyVersion`, which makes earlier grants count as never asked.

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

**Finding A2.** Adherence: during a pause, every planned commitment is recorded as overridden (`recordPausedCommitments`). With the `.currentWakeAlarm` scope, only the stopped wake alarm is recorded.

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

- **`EmergencyScope`** is `.currentWakeAlarm` or `.allFuture`. `productDefault = .currentWakeAlarm` follows final decision #3 (§0.1). `EmergencyScope(stored:)` reads the earlier name `"thisMorning"` as `.currentWakeAlarm`.
- **`EmergencyScopePreference.resolve(stored:isExistingInstall:)`** is the migration rule:
  - A stored value is kept (a legacy alias is rewritten under its new name).
  - With nothing stored, an **existing install gets `.allFuture`**, today's behaviour, and a new install gets `.currentWakeAlarm`.
  - The result is written once, so it never flips later.
- **`EmergencyScopeRules`**:
  - `current(in:alerting:now:)`: the wake sequences ringing or running, plus every wake sequence overlapping them (transitively). Never a Desk Lock / Work Lock session, never a wake alarm that hasn't started.
  - `plan(scope:...) -> EmergencyPlan`. For `.currentWakeAlarm`, it gives:
    - **stop**: the alerting alarms of the ended wake sequences, plus untracked alerting alarms (never another commitment's);
    - **cancel**: the ended sequences, their re-keyed copies (same commitment, overlapping), and untracked alarms ringing or due inside the ended window;
    - **dismissals**: the key and scoped window for each ended non-test sequence, so no reconcile ever re-arms it;
    - **preservedKeys**: every other ledger sequence, left armed;
    - **otherCommitmentsKept**: Desk Lock / Work Lock sessions ringing, running or due within the hour, deliberately left alone;
    - **upcomingWakeKept**: wake alarms due within the hour that haven't started and stay armed;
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
  - `armedPolicy(stored:status:)` **always returns the stored choice** (no consent). A safeguard never switches anything; `changesStoredChoice` is always false.
  - `defaultPolicyForNewCommitment(isExistingInstall:status:)` now **always returns silent** (final decision #4): the fallback is applied by the engine with consent, never stored.
- **`AudibleFallbackConsent`** / **`AudibleFallbackConsentState`** (`notAsked` / `declined` / `granted`) and **`AudibleFallbackRules`** (`applies`, `armedPolicy(kind:stored:status:consent:settings:)`, `armedSchedule`, `silentIsHonoured`, `decide(...) -> AudibleFallbackDecision`): see §0.2. New safeguard reason `audibleFallbackByConsent` (info) and action `askFallbackConsent`.
- **`ScheduleListing.summarize(ledger:system:intervalSeconds:)`** gives, per sequence: present/tracked alarms in iOS, how many are ringing, how many are audible, and the profile. It also counts untracked alarms and totals.

### 2.2 Engine wiring: `WakeLock/AlarmEngine.swift`

- `emergencyDisarm(scope: EmergencyScope = .allFuture)`.
  - **The default stays `.allFuture`, so the production call site (`SettingsView.swift:474`) is unchanged.**
  - The old body is untouched.
- `emergencyStopCurrentWakeAlarm()` (replaces `emergencyStopThisMorning`). It:
  1. computes the plan (untracked-alarm scope limited to wake schedules);
  2. logs the other commitments it leaves alone and wake alarms due within the hour that stay armed;
  3. records the overrides (wake only);
  4. stops and cancels;
  5. saves the ledger (with the dismissals);
  6. verifies against a fresh AlarmKit read and retries once;
  7. reconciles, which tops up tomorrow;
  8. logs a schedule listing.

  It never pauses arming. With no wake alarm in progress it changes nothing and says so.
- Planning uses **`armedSchedules`**: the stored schedules with the consented fallback applied (identical to `schedules` without a grant). `recordPausedCommitments` uses the same list so keys match.
- The new stored keys:
  - `emergency.scope.v1`, written once at launch, and only when saved state is readable, so a pre-unlock launch can't look like a new install;
  - `wrist.confirmation.v1`;
  - `audible.fallback.consent.v1`.
- `logScheduleListing(reason:)`, `confirmWristDelivery(source:)`, `clearWristConfirmation()`, `recordAudibleFallbackConsent(granted:source:)`, `clearAudibleFallbackConsent()` (each of the last four re-arms via `reconcile`), `wristStatus`, `armedSchedules`, `audibleSafeguards()` (now returns an `AudibleFallbackDecision` per commitment) and `logAudibleSafeguards()` (logs stored vs armed policy and the consent state).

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
- **Emergency: current wake alarm only**: asks for confirmation, then runs `emergencyDisarm(scope: .currentWakeAlarm)`.
- **Log wrist status + audible safeguards**.
- **It reached my Watch (record confirmation)**: stands in for the future production button.
- **Clear Watch confirmation**.
- **Audible fallback consent: grant / decline / clear (never asked)**: stand in for the future consent step (§0.2). Each logs the safeguards and re-arms.

The footer shows the stored Emergency preference, the wrist status and the consent state. Production **Settings › Emergency disarm** still removes everything and pauses arming.

### 2.5 Tests: `Tests/WakeLockCoreTests/EngineValidationTests.swift` (30 tests)

- **Emergency scope:**
  - current wake alarm vs all future, and all future identical to `EmergencyDisarmRules`, including a failed read;
  - **new (final #3):** a wake alarm and a Desk Lock ringing together: only the wake ends, the desk keeps ringing and stays armed (`testWakeStopLeavesARingingDeskLockAndALaterBackup`);
  - **new:** emergency while a Desk Lock is pending: the desk session stays complete, the follow-up reconcile cancels nothing; with only the desk ringing, the emergency is a no-op (`testWakeStopWhileDeskLockIsPendingKeepsTheDeskSession`);
  - **new:** emergency 59 / 20 / 1 min before a morning: no-op, the morning stays armed, nothing recorded; `.allFuture` still removes it (`testEmergencyInTheHourBeforeAMorningLeavesItArmed`, replaces the earlier "early stop ends the next morning");
  - **new:** merged morning: a same-profile merge plus an overlapping escalate sequence that hasn't started end together; a later non-overlapping wake alarm is kept (`testMergedMorningEndsTogether`);
  - **during the last pulse**, and after the sequence finished, which is a no-op that keeps tomorrow;
  - **tomorrow already armed** stays complete, checked with the follow-up `Reconciler.plan`;
  - tomorrow not yet armed is armed by the follow-up reconcile;
  - an early stop within the hour;
  - the **morning boundary**: a sequence that crosses midnight;
  - **DST** fall-back and spring-forward (New York), and a wake time inside the spring-forward gap;
  - re-keyed copies and untracked alarms in the window, while a future orphan is left for the reconciler;
  - untracked-only alarms give a scoped window or none;
  - a quick test is stopped but neither recorded nor dismissed.
- **Migration:**
  - the scope preference: existing installs get `.allFuture`, new ones `.currentWakeAlarm`, a stored value is kept (the legacy `"thisMorning"` is read as `.currentWakeAlarm` and rewritten), and it is never flipped;
  - v1.0 schedule JSON decodes as silent only with the key suffix unchanged;
  - an escalating schedule round-trips;
  - the policy round-trips through the stored mode.
- **Audible:**
  - the first-audible offset at 5 s and at the widened 8 s spacing (90 min), and with the delay ≥ the duration;
  - the offset equals `Occurrence.isAudible`.
- **Caps with mixed sound:** silent, escalate and audible commitments at the same time are 3 sequences, never merged. The pending total stays ≤ 720, and the rest goes beyond the budget. A silent sequence never gets an audible alarm.
- **Listing:** audible count per sequence (180 − 60 for escalation at 5 min), untracked count and totals.
- **Wrist confirmation:** never / confirmed / expired at 30 d / iOS updated / clock moved back, and the decode tolerance.
- **Safeguards:** the full matrix above; the stored choice is never switched; the new-commitment default is always silent.
- **Consent (new, final #4):**
  - absent: stored choice armed, no re-key, critical / caution warning, `askFallbackConsent` offered (`testConsentAbsentKeepsTheStoredChoiceAndWarns`);
  - declined: stored choice, warning, not asked again (`testConsentDeclinedKeepsTheStoredChoiceWarnsAndDoesNotAskAgain`);
  - granted: silent wake-ups armed `-esc5` (first audible at 300 s, index 61), stale counts as unconfirmed, own sound choices kept, never-reaching escalation gets the fallback, Desk/Work never audible, 5-min sequences fall back to the warning, old copy version counts as never asked (`testConsentGrantedAppliesAudibleAfterFiveForUnconfirmedWakeUps`);
  - granted, then Watch confirmed: armed silent, safeguard none; declining also returns to silent (`testConsentThenWatchConfirmationLetsThePersonBeSilent`);
  - the record round-trips; garbage is never a grant (`testConsentRecordRoundTripsAndToleratesGarbage`).

---

## 3. Compile and test status

- **`Shared/Core` and all unit tests compiled and ran on Linux** with Swift 6.1.3. The toolchain came from the official `swift:6.1-noble` Docker Hub image, unpacked into a chroot, because `download.swift.org` and GitHub release downloads are blocked by the proxy.
  - CryptoKit doesn't exist on Linux, so a scratch harness supplies a `CryptoKit` shim over `apple/swift-crypto`. The harness is not committed.
  - Result after the final decisions: **251 tests, 2 failures**, both `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources`, an artifact of the harness symlink (`#filePath` resolves outside the repository). The baseline before this change was 244 tests with the same 2 failures; the two stale expectations noted earlier were fixed in `a45136e`. All 30 `EngineValidationTests` pass.
  - **Re-run `swift test` on the Mac.**
- **App code (`AlarmEngine.swift`, `CommitmentsPreview.swift`) is NOT compiled.** (Re-checked after the final-decision changes.) AlarmKit, UIKit and SwiftUI are unavailable on Linux. Both files pass `swiftc -parse` (syntax only).
  - **Build in Xcode before any device test.**
  - The places most likely to need a fix are the tuple-returning `audibleSafeguards()`, `armedSchedules` (reads `UIDevice` via `wristStatus`; the engine is `@MainActor`) and the string interpolation of the enums in the footer `Text`.

---

## 4. Risks

1. **Resolved (final #3):** Emergency now ends only the wake alarm. A Desk Lock ringing at the same moment keeps ringing; the person must use its own Emergency override (accessible) or Settings › Emergency disarm. **Bedtime blocking's own exit is not accessible to VoiceOver / Switch Control** (§0.1 audit); fix before the redesigned Emergency ships.
2. **Resolved (final #3):** in the hour before a wake alarm, Emergency does nothing to it. Someone who wants to skip that morning must use "turn off all future alarms" or the editor. Overlapping wake sequences (for example 23:55–00:10 and 00:05) end together; non-overlapping ones never do.
3. **Untracked alarms due later than the stopped window** are left for the reconciler, which cancels orphans only while nothing is ringing. They could ring if WakeLock never runs again before then. This is the same as today's I'M UP behaviour.
4. **The follow-up reconcile needs AlarmKit to be readable.** If the read fails, tomorrow is kept as it was (nothing is cancelled), but a missing tomorrow isn't added until the next foreground. Existing warnings and the reminder cover this.
5. **Preference pinning:** `emergency.scope.v1` is written for existing installs at the first launch of a build containing this code. An existing install that has never been armed and has no schedules and no onboarding flag is treated as new.
6. **Wrist confirmation is self-reported** and can be wrong. It expires after 30 days and on iOS updates. Watch re-pairing or a watchOS update is **not detectable** without `WatchConnectivity`; `WCSession.isPaired` might be usable but is unverified.
7. **Consented fallback (final #4):** applied at arming time, so turning it on, confirming the Watch, or a confirmation going stale re-keys future silent wake-ups (`-esc5` ↔ none) and re-arms them once on the next reconcile. A confirmation that goes stale while WakeLock isn't opened takes effect only at the next reconcile (foreground, background refresh, or alarm intent). Desk Lock / Work Lock are never made audible; owner to confirm that scope. The consent copy (§0.2) needs approval, and the Silent-switch sentence depends on V4.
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

### V1. Emergency "current wake alarm only" keeps tomorrow and Desk Lock armed
1. Create a Daily alarm 3 min from now and a **Desk Lock** session 5 min from now (paired Mac). Leave Settings › Upcoming at 2 mornings. Wait for **Locked in**.
2. Device tests › **Log AlarmKit schedule**.
   - Expect the wake sequences for Today and Tomorrow and the Desk Lock sequences (`[-desk]`), each `N/N in iOS`.
   - Take screenshot V1-before.
3. When the wake alarm rings (after the first 2–3 pulses), tap **Emergency: current wake alarm only** and confirm.
4. Expected:
   - The wake pulses stop within 5 s on both the iPhone and the Watch (observed).
   - Banner: "This wake alarm is off. Your other alarms stay armed."
   - Log: `EMERGENCY STOP (current wake alarm only)`, `Emergency stop: left 1 other commitment(s) running (Desk/Work Lock): …`, then `Emergency stop finished: ended 1 wake sequence(s), …, still present 0, …, other commitments untouched 1`, then `Schedule listing (after emergency stop)` with **Tomorrow `N/N in iOS`**, the **Desk Lock `N/N in iOS`**, and `paused false`.
5. Home shows **Locked in** for tomorrow, and Readiness is green. Take screenshot V1-after.
6. At the Desk Lock time it rings as usual (observed) and ends at the Mac or with **Emergency override** (V1-desk).
7. Settings › Commitments / adherence: today's wake-up is **overridden**; the Desk Lock is recorded by its own end (kept or override), not by the wake emergency.
8. **Variant (both ringing):** set the Desk Lock to start 1 min after the wake alarm, press the emergency while both ring. Expected: wake pulses stop, Desk Lock pulses continue (observed), log as above.

### V2. Emergency "all future" (production button) is unchanged
1. Same setup as V1. While it rings, use **Settings › Emergency disarm** (3-s hold).
2. Expected:
   - All pulses stop.
   - Log: `EMERGENCY DISARM`, then `Emergency disarm finished: cleared N, remaining 0`.
   - Home shows **Paused**.
   - Device tests › Log AlarmKit schedule shows `0 alarms in iOS, paused true`.
3. Tap **Resume arming**. Log AlarmKit schedule shows the next mornings armed again.

### V3. Emergency with no wake alarm ringing
1. Have an alarm armed for tomorrow, and nothing within the hour. Tap **Emergency: current wake alarm only**.
2. Expected: banner "No wake alarm is ringing. Your upcoming alarms stay armed.", the log line `no wake alarm ringing or running; nothing changed`, and the listing is unchanged.
3. Repeat **30 min before** an alarm. Expected: **no change**: the log says `1 wake alarm(s) due within the hour have not started and stay armed`, the listing still shows that morning `N/N in iOS`, nothing is recorded in adherence, and the alarm **rings on time** (observed).
4. Repeat while only a Desk Lock rings. Expected: Desk Lock keeps ringing; banner "No wake alarm is ringing. Desk Lock ends at your Mac or with its Emergency override."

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

### V6. Unconfirmed Watch: safeguard and consented fallback
1. Device tests › **Clear Watch confirmation**, then **Audible fallback consent: clear (never asked)**, then **Log wrist status + audible safeguards**.
   - Expect `Wrist delivery: never; audible fallback consent: notAsked`.
   - Expect each silent wake-up to log `stored silentOnly, armed silentOnly → critical ["silentUnconfirmed"]`.
   - Log AlarmKit schedule: the silent wake-ups are `[silent wake]` with `0 audible`. **Nothing makes sound without consent.**
2. **Audible fallback consent: decline.** Expect `consent declined (devHook), copy v1`; the safeguards are unchanged (critical), and the schedule listing is unchanged (no re-arm, still `0 audible`).
3. **Audible fallback consent: grant.** Expect:
   - log `Audible fallback consent granted (devHook), copy v1`, a reconcile that re-arms future silent wake-ups;
   - safeguards: `stored silentOnly, armed audibleAfter(minutes: 5) (fallback by consent) → info [... "audibleFallbackByConsent"] first audible at 300 s`;
   - Log AlarmKit schedule: those mornings are `[-esc5]` with `120 audible` (15 min at 5 s: alarms 61–180);
   - Desk Lock sessions stay `[-desk]`, `0 audible`.
4. Arm a wake-up 3 min ahead (silent stored). Do **not** press I'M UP. Expected: silent for 5:00 ±5 s, then the audible tone (observed, ring switch on ring, then repeat on silent and record).
5. Run the Quick test with the Watch on. If you felt it on the wrist, tap **It reached my Watch**.
   - Expect a log line `Wrist delivery CONFIRMED by user (devHook), iOS <version>; valid 30 days`, then a reconcile re-arming the mornings back to `[silent wake]`, `0 audible`.
   - Expect silent commitments to show `armed silentOnly → none`: with consent and a confirmed Watch, the person can be silent.
6. Check that nothing switched in storage: open each commitment in the editor. The Alarm mode is exactly what it was before step 1. Take screenshot V6-editor.
7. After an iOS update (whenever one happens), check the log for `stale(… systemUpdated …)` and, with consent granted, the return of `[-esc5]`.

### V7. Watch mirroring with the iPhone outside the room (user-observed only)
1. Put the iPhone, locked, in another room. Wear the Watch in bed. Arm a Once alarm 5 min ahead in Silent mode.
2. Record whether each minute had pulses on the wrist, as a rough count of the gaps you felt.
3. Afterwards, the log shows the RINGING lines (the iPhone's view only). **This doesn't prove the Watch received them.**

### V8. DST
- Arm a Daily alarm for the morning after the next DST change. Take Log AlarmKit schedule screenshots the evening before and the morning after.
- Expected: the first alarm at the local wake time on both days. With the wake-only emergency on DST morning, the next morning is kept (`kept 1 sequence(s)`).
- If no DST change falls within the test window, record "not run" and rely on the unit tests.

### V9. Low battery, Low Power Mode, Focus and Do Not Disturb
For each of these conditions:
- Low Power Mode on and charging;
- battery below 20 % and not charging;
- Sleep Focus;
- Do Not Disturb;
- Watch Silent Mode on;

arm a Once alarm 3 min ahead. Expected: it rings (observed). For a silent alarm, the Watch vibrates. For an escalate alarm, the tone plays after N. The log has the `Low Power Mode →` lines where relevant. Run the wake-only emergency once under DND and expect V1's results.

### V10. Reboot
1. Arm a Daily alarm 10 min ahead, and have tomorrow armed.
2. Restart the iPhone and unlock it once. Before opening WakeLock, wait for the alarm. Expected: it rings (observed).
3. Then open WakeLock and run Log AlarmKit schedule. Today's and tomorrow's sequences are present, and there are 0 untracked.

### V11. App killed
1. Arm an alarm 3 min ahead and force-quit WakeLock. Expected: it rings.
2. Open WakeLock while it rings and use **Emergency: current wake alarm only**. Expected: as in V1.

### V12. Update from v1.0 or the release candidate, preserving settings
1. Install the **release candidate** (`design/signature`) build. Create two alarms (one silent; one escalate if available on that build), change the duration to 30 min, and arm.
2. Without deleting the app, install this branch's Debug build over it.
3. Expected:
   - schedules, duration and modes are unchanged (editor screenshots);
   - the Troubleshooting log has no `Re-arm: cleared` line, and the occurrence keys are unchanged (Log AlarmKit schedule shows the same sequences, `N/N in iOS`, without re-arming);
   - the Device tests footer shows `Emergency preference: allFuture` and `Audible fallback consent: notAsked`;
   - Log wrist status + audible safeguards shows `armed` equal to `stored` for every commitment (no fallback without consent).
4. Settings › Emergency disarm still says it removes everything and pauses (V2).
5. **Fresh install** (delete the app first): the footer shows `Emergency preference: currentWakeAlarm`.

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
- The owner approves the Emergency UI. Options: two buttons ("Stop this wake alarm", the default, and a separate "Turn off all future alarms"), or a scope choice in the hold screen.
- Then switch the production call site to `engine.emergencyDisarm(scope: engine.emergencyScopePreference)` and update the "All WakeLock alarms removed. Arming is paused." copy for that path.
- Give bedtime blocking's Emergency unlock an accessible activation (an `accessibilityAction`, as Desk Lock's override has) and decide whether it should also be reachable from Home while the shield is on (§0.1 audit).
- The owner approves the consent copy (§0.2), where the consent step sits in setup and in Settings, and confirms that Desk Lock / Work Lock are excluded from the fallback.
- The owner approves the "It reached my Watch" button (quick test result screen and onboarding) and where safeguard warnings appear (Home warnings or the editor).
- Build in Xcode, run `swift test` on the Mac, and run V1–V12.
