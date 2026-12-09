# Commitments line: field fixes from the 9 Dec device reports

Branch `fix/commitments-field`, cut from `origin/feature/commitments` (af356c1, the build on the owner's iPhone). No other branch was changed. Line numbers are for af356c1 unless marked "now".

Labels:

| Label | Meaning |
|---|---|
| **CONFIRMED (code)** | Read in this repository, with line numbers |
| **DOC** | Apple documentation |
| **INFERRED** | Our reasoning |
| **DEVICE** | Needs the iPhone, Watch and Mac (section 5) |

## 1. Work alarm says "Rise."

### Root cause (CONFIRMED (code))

- `WakeLock/Views/HomeView.swift:992`: the Today dial's `big` returned `"Rise."` whenever anything was ringing, whatever the commitment. Today is the default tab, and Home switches to it as soon as something rings (`HomeView.swift:38`). This is what the owner saw.
- The same model hard-coded morning text in its other lines:
  - `:987` eyebrow `"Now"`;
  - `:997` `"Press I'M UP to end it"`, which is wrong for a work session ending at the Mac;
  - `:1003` `"It's time. Feet on the floor."`.
- `:433`: the ringing card was already kind-aware. It still fell back to "Rise." when no tracked sequence was found.
- `:238` and `:254`: the I'M UP accessibility hint and caption said "this morning's alarm" for every kind.
- `:106`: the quote pool switched to the "morning" quotes whenever anything rang.
- `WakeLockWidget/WakeLockWidget.swift:42-43`: the Live Activity said `WakeLock n/N · open it on iPhone to stop` for every alarm. That is wrong for a Desk Lock session, which ends at the Mac. `WakeMetadata` carried only the index and count.
- The AlarmKit alert title (`AlarmEngine.swift:557`), which the Watch mirrors, already said "Work Lock" for work. It did not include the commitment's name. **No change was needed for correctness.**
- Notifications: the "not armed" reminder said "arm your next wake-ups".
- Desk Mac: no morning wording was found. The code window already says "Get to your desk."

### Fix

- New `Shared/Core/CommitmentWording.swift`. It is pure, Foundation only, and compiled into the app, the widget and the tests. One type decides every ringing string from the commitment's kind, how it ends (iPhone or Mac), and its label:
  - **Wake:** "Rise.", "Press I'M UP to end it", "It's time. Feet on the floor.", `WakeLock n/N · end it on iPhone`.
  - **Work:**
    - dial: eyebrow "Now · *label or Work Lock*", big "Work.", "Scan your Mac's code to end it" (or "Press I'M HERE" for an iPhone-ended work session);
    - guidance and ringing card: "Get to your desk." / "Get to your desk: *label*.";
    - alert title: `Work Lock n/N · <label> · scan your Mac to end`.
  - **Untracked ringing** (no tracked sequence): neutral wording ("Now.", "It's time."). It is never "Rise.".
  - Generic session labels ("Desk Lock", "Wake up") are not repeated as names.
  - A Mac-dismissed **wake-up** (`-wdesk`) keeps "Rise." but says to scan the Mac.
- `AlarmEngine.wording(for:)` and `ringingWording(now:)` pick the ringing sequence, or else the running one, via `activeOccurrence`. The dial, the ringing card, the I'M UP caption and hint, and the quote mood use them.
- `WakeMetadata` gains the optional `work`, `desk` and `label` fields, and the Live Activity uses `CommitmentWording`. **Compatibility:** alarms armed by older builds decode with `nil` fields and keep the old "WakeLock" text until the rolling horizon re-arms them.
- The AlarmKit alert title (iPhone lock screen and Watch) now includes the work commitment's label.
- The reminder body is now neutral ("arm your next alarms").

## 2. "I'm at my desk" does nothing

### Root cause (CONFIRMED (code); the owner's exact state INFERRED)

The design is **pull-only**. The Mac can't reach the iPhone; the iPhone asks the Mac, and a signed answer to its nonce counts.

1. **The click is local only.** `DeskMac/DeskState.swift:146-149` `confirmPresence()` set `confirmedAt` and logged. It counted only if the iPhone asked within `PresencePolicy.confirmWindow` = 120 s (`Shared/Core/DeskLock.swift:271`), and only for a Desk Lock session that had **started** (`startedDesk`, the safeguard that keeps the Mac from pre-ending a session).
2. **The iPhone rarely asked.** Before this fix it asked only:
   - while WakeLock was open, through `HomeView.swift:37` `.task { deskPollLoop() }` (`AlarmEngine+Desk.swift:200`), every 3 s during a started session;
   - when the alarm's "At desk" button ran `DeskCheckIntent` (`AlarmEngine+Desk.swift:242`). This is unverified on hardware.

   With the iPhone locked and the alarm ringing on the Watch, nothing asked the Mac. The click expired after 2 minutes without anything happening.
3. **No feedback, and enabled when it could never count.**
   - `DeskMacViews.swift:81` (menu panel) and `:176` (code window) showed the button and kept it enabled before pairing and with no session running.
   - A click changed nothing visible. `PresenceBadge` already showed "Active" from the click's own mouse input.

   So a click that would count looked the same as one that never could.

### Fix (Desk Lock safeguards unchanged)

- **Mac** (`DeskState`, `DeskMacViews`, `DeskServer`, pure `PresencePolicy.confirmState` in `DeskLock.swift`): the button now has a visible state.
  - **Not paired:** disabled. "Pair your iPhone first. Until then nothing can use this button."
  - **No session running:** disabled. "No Desk Lock session is running, so there's nothing to confirm. Next: …"
  - **Ready:** says that the click counts for 2 minutes and how WakeLock picks it up.
  - **Clicked:** "Confirmed · waiting for iPhone", counting down "Counts for N s more…".
  - **iPhone asked after the click:** "iPhone told you're here". The server now records when it sends a signed "present" answer.
  - `confirmPresence()` refuses, and logs, when the click couldn't count.
- **iPhone:**
  - **Foreground:** opening WakeLock during a started Desk Lock session asks the Mac at once (`foregrounded`), not on the poll loop's next tick.
  - **Stop on a Desk Lock pulse:** `StopWakeAlarmIntent` → `StopIntentBridge` → `handleStopIntent` now runs the same signed Mac check as the "At desk" button, inside a background task. Clicking "I'm at my desk" on the Mac and then pressing Stop on the Watch or lock screen ends the session without opening WakeLock. Whether iOS runs the stop intent from the Watch is a **DEVICE** question; the forum reports that it doesn't always run.
- **Unchanged:**
  - only a signed answer to the iPhone's nonce counts;
  - a locked Mac is never present;
  - the 15 s idle limit and the 120 s confirmation window are unchanged;
  - automatic paths end only a **started** session, never an upcoming one;
  - I'M UP never ends Desk Lock;
  - the code/QR and the override are unchanged.

## 3. Disarm and re-arm take ages; pulses kept ringing after I'M UP + leaving the app

### Root cause (CONFIRMED (code))

**I'M UP / Desk proof / override** (`AlarmEngine.endActive`):

- There was **no background task**. The view starts `Task { engine.imUp() }`, and nothing asks iOS for time.
- The order was:
  1. stop the alerting pulses (`:654`);
  2. remove the session from the ledger and record the dismissal (`:659-666`);
  3. cancel every pulse in a detached task in unordered `Set` order (`:668`).
- If the app was left right away, iOS suspended it and the cancel loop froze. The remaining pulses kept ringing on the Watch until WakeLock was opened again and the frozen task resumed. This matches the field report.
- If the process was killed instead, the session was already out of the ledger, so its surviving pulses were **untracked orphans**. `Reconciler.plan` step 1 (`Reconciler.swift:189-194`) protects orphans that are ringing or due within 60 s, **and every orphan while anything rings**. So the rest of the session kept ringing, one pulse after another. Test: `testOldOrderingLeftSurvivorsProtectedAsOrphans`.

**Emergency disarm** (`:694-726`):

- It ran two **synchronous passes on the main actor**, one `cancel` per alarm, over everything listed (often more than 1,000). That froze the UI for seconds.
- It had no background task.
- If it was interrupted, the ledger still held the running session, and the paused reconcile kept that session because it was running ("finish what is already happening").

**Re-arm** (`apply`, `:458-548`):

- One `await schedule(...)` per alarm on the main actor, about 360 per session, for three days or more of sessions.
- The background task's **expiration handler only logged and never ended the task** (`:462-464`). DOC (`beginBackgroundTask(withName:expirationHandler:)`): "Failure to end the task explicitly will result in the termination of the app." So leaving the app during a long arm got WakeLock killed after about 30 s.
- Progress was published every 20 alarms and the ledger saved every 60.
- Toggling a schedule off or on, and other edits, ran `reconcile` with a detached cancel and **no background task**.

### Fix (port of `fix/precompile-audit` §7, essentials only, adapted to this engine)

New `Shared/Core/DismissalLifecycle.swift` (pure), `Ledger.tombstones`, `Reconciler.plan` step 0, and `AlarmEngine` changes.

1. **Background task first.** `imUp()` and `endActive` begin one (`BackgroundActivity`) before any await. It is held through the cancel pass, the verification and the follow-up reconcile. The post-dismissal sweeps take their own task before it ends, so there is no gap. `BackgroundActivity` always ends its task, including from the expiration handler. DOC: the handler runs on the main thread.
2. **Persist a session tombstone BEFORE any AlarmKit call.**
   - `DismissalPlan.make` builds the ledger to save: the session is removed, and its key and scoped window are recorded exactly as before. The tombstone holds every pulse ID with its fire date.
   - Tombstones never change which sessions are armed (`isDismissed` is untouched).
   - Tombstones are pruned a day after the session ends. Old ledgers decode.
3. **Bulk-cancel, earliest first, then feedback.**
   - Stop the ringing pulses, plus listed pulses due within 5 s that may be hidden.
   - Cancel off the main thread in order: ringing → listed → earliest.
   - One re-read, then the banner.
   - Retries with backoff (0.25/0.5/1/2 s) and the "Dismissal end" summary run **afterwards**, inside the background task.
4. **Bounded calls.** Unlisted pulses due more than 10 min ago get no call (`DismissalPlan.recentWindow`). They stay in the tombstone. A late I'M UP no longer issues hundreds of calls before feedback.
5. **Reconcile step 0.** Tombstoned IDs still in AlarmKit are stopped (if alerting) and cancelled, **even while ringing or imminent**. They no longer count as "something ringing" for the orphan rule. Only exact tombstoned IDs that no live ledger session owns are touched.
6. **Post-dismissal guard.**
   - Every AlarmKit read (the `alarmUpdates` stream, refreshes, launch) stops and cancels tombstoned IDs and logs `POST-DISMISSAL`.
   - Timed re-sweeps run at +3 … 300 s while the process lives.
   - **The sweep runs first** on foreground and on background refresh, before reconcile.
7. **The Stop intent restarts the sweeps** when the stopped pulse belongs to an ended session (`handleStopIntent`).
8. **Racing arm pass.** Pulses that `apply` created while the session was being ended join its tombstone (`tombstoneLateArmed`) before the abort cancels them.
9. **Emergency disarm** follows the same pattern:
   - background task first;
   - "Disarming…" feedback and the Updating pill right away;
   - pause and tombstones for running or ringing sessions persisted first;
   - ringing stopped;
   - two **off-main**, earliest-first cancel passes;
   - then the result banner.

   Later sessions re-arm with new IDs on Resume, as before.
10. **Re-arm (Resume, edits, on/off toggles):**
    - `reconcile` now holds a background task, and `apply` holds its own. On expiry the pass stops at the next alarm, saves, ends the task, and asks for a background refresh in about 15 min. It also resumes on the next foreground. Before, iOS killed the app.
    - Order: `ArmBatching.ordered` arms sessions earliest first, and pulses earliest first within each, so an interrupted pass has armed the next commitment first.
    - Checkpoints every 30 alarms (`ArmBatching.batchSize`): progress ("Arming alarms N/M"), ledger save and `Task.yield()`.
    - Resume shows "Arming resumed. Your next commitment is armed first." at once. If iOS stopped the pass, it says that arming continues when WakeLock is opened.
    - **Concurrency deliberately 1** (`ArmBatching.concurrency`). Apple's AlarmKit reference declares `AlarmManager` as a plain `class` with no `Sendable` conformance. It documents `schedule(id:configuration:)` only as `async throws` and says nothing about concurrent calls or ordering. A TaskGroup fan-out would be a guess, so the speed-up comes from not blocking, ordering and staying alive in the background, not from parallel calls.

### Flags and defaults

**No new flags.** Items 1-10 are on by default. They are narrow correctness fixes for the field bug: they act only on the ended session's own pulse IDs, or they change when work happens, not what is armed.

**Unchanged:**
- a system Stop ends one pulse;
- I'M UP ends one commitment, and never a Desk Lock one;
- the ringing/imminent protection for live sessions and untracked alarms;
- the top-up, budget and 720 caps;
- `isDismissed`;
- the Quick test;
- no private API.

**Not ported** (minimal port): `departed` IDs, `retired`, the repeat-press guard, `LogOnce`, lateness lines, and the flag-gated `.currentWakeAlarm` emergency.

## 4. Test results

Pure core, `swift test` in the Linux chroot (`run_core_tests.sh commit`):

| | Tests | Failures |
|---|---|---|
| Baseline (af356c1) | 86 | 0 |
| This branch | 110 | 0 |

The `EngineRulesTests.testPolicyFileNamesExist…` harness failures known on other lines don't exist on this line: there is no `EngineRules` here.

24 new tests are in `Tests/WakeLockCoreTests/CommitmentsFieldFixTests.swift`:

- **Work wording.**
  - A work commitment never says "Rise", "morning" or "I'M UP".
  - The work alert title names Work Lock and the label.
  - Wake keeps "Rise.".
  - A Mac-dismissed wake-up keeps wake wording.
  - An iPhone-ended work session says I'M HERE.
  - Old metadata falls back to wake wording.
  - Untracked ringing is neutral.
- **Presence confirmation.**
  - Disabled before pairing.
  - Disabled with no session.
  - The ready → confirmed → delivered → expired lifecycle; an answer sent before the click doesn't count.
  - The click is presence within the window only, never when locked.
  - It reaches the iPhone only as a signed answer to its nonce.
- **Tombstone and dismissal ordering.**
  - The tombstone is in the first saved ledger and survives JSON.
  - Order: ringing, then earliest.
  - Bounded calls for a late I'M UP.
  - The old ordering left survivors protected (documents the bug).
  - Tombstones never touch other or live sessions.
  - Pruning.
  - Old ledgers decode.
  - Emergency tombstones running sessions only.
  - Late-armed pulses join the tombstone and are stopped.
  - The sweep window restarts from a Stop.
- **I'M UP then suspended:** after the persist plus 5 cancels, a relaunch reconcile a minute later cancels every survivor (ringing ones are stopped), and the session is not topped up.
- **Bounded re-arm batching.** Batches are ≤ 30 and cover everything, with one checkpoint per batch and the last alarm always included. Concurrency is 1. Order is earliest session first, then earliest pulse.

App and Mac files can only be parse-checked here. `swiftc -parse` passes for every changed Swift file. `scripts/swift_syntax_check.py` reports only a pre-existing false positive in `SleepSettingsViews.swift:640`, which is untouched.

**Not compiled.** Type-checking against the iOS 26 and macOS SDKs (AlarmKit, UIKit, AppKit) needs Xcode. Build both `WakeLock` (app and widget) and `WakeLockDesk` before installing.

`WakeLock.xcodeproj`:
- `CommitmentWording.swift` is added to the app and widget targets;
- `DismissalLifecycle.swift` is added to the app target;
- the Mac project is unchanged: it already compiles `DeskLock.swift`.

## 5. Device test script (owner)

Build from this branch onto the iPhone and the Mac. Keep Settings → Diagnostics open to read the log after each step.

**A. Work alarm wording (iPhone, Watch, Mac)**

1. Make a work commitment (Type: Work, ends at your Mac) named "Laptop work", 3 min from now. Pair the Mac.
2. When it rings, check:
   - **Today dial:** "NOW · LAPTOP WORK", big "Work.", "Scan your Mac's code to end it", and "Get to your desk: Laptop work." underneath. **Never "Rise."**
   - **Lock screen / Live Activity:** "Work Lock n/N · scan your Mac to stop".
   - **Watch alert:** "Work Lock n/N · Laptop work · scan your Mac to end".
   - **Mac code window:** "RUNNING NOW · Laptop work".
3. Repeat with a wake-up. It should still say "Rise." and "Press I'M UP to end it".

**B. "I'm at my desk"**

1. With no session running, open the Mac menu: the button is greyed out with "No Desk Lock session is running…".
2. On an unpaired Mac (Reset pairing), it is greyed out with "Pair your iPhone first…".
3. Start Settings → Developer → Desk Lock test. Lock the iPhone and leave WakeLock closed. When the Mac's code window opens, click **I'm at my desk**. It should show "Confirmed · waiting for iPhone" with a countdown.
4. Within 2 min, press **Stop** (or **At desk**) on the ringing alarm on the Watch or lock screen. Expected:
   - the Mac shows "iPhone told you're here";
   - the pulses stop;
   - the Diagnostics log shows `Stop on Desk Lock pulse: Mac confirmed presence, session ended` (or the `deskIntent` line).

   If nothing happens, note whether a `stopIntent ran` line appears: iOS may not run the intent from the Watch.
5. Repeat step 3, then open WakeLock instead of pressing Stop. It should end within about 1 s of opening (`Desk Lock: … confirmed presence over the network (foreground)`).
6. Lock the Mac and repeat. It must **not** end (a locked Mac is never present).

**C. I'M UP, then lock the phone at once, then wait 5 min**

1. Start a Quick test (or a real wake-up). While it rings, hold I'M UP and **immediately** press the side button. Wear the Watch.
2. Wait 5 min without opening WakeLock. **Expected: no further pulses.** Note any that arrive, and how long after.
3. Open WakeLock → Diagnostics, and look for these lines:
   - `Dismissal start (imup): … tombstone persisted first`;
   - `Dismissal end: requested N, confirmed gone N, still present 0`;
   - any `POST-DISMISSAL` lines (survivors that were caught);
   - `sweep +… s` reasons.
4. Optional: force-quit WakeLock right after I'M UP. On the next open the log should show `Reconcile (launch): N pulse(s) of ended session(s) still in iOS … stopped and cancelled` if anything survived.

**D. Disarm and re-arm timing**

1. With 3 days armed (Settings → Upcoming), tap Emergency Disarm → Disarm Everything. Expected:
   - "Disarming…" and the Updating pill appear at once;
   - the UI stays responsive;
   - note the seconds until "All WakeLock alarms removed";
   - the log shows `Emergency disarm finished: cleared N, remaining 0`.
2. Tap Resume arming. Expected:
   - "Arming resumed. Your next commitment is armed first." at once;
   - the pill counts "Arming alarms N/M" in steps of 30;
   - note the total time.
   - The log shows `Reconcile (resume): … scheduled N`.

**E. Leaving the app mid-re-arm**

1. Emergency disarm, then Resume, then immediately go to the Home Screen and lock the phone.
2. After 1 min, open WakeLock. Expected:
   - the next commitment is fully armed (Settings → Upcoming);
   - if iOS cut the pass short, the log shows `Arming stopped after n/M alarms: background time over` and **no crash or relaunch**. Before, the app was killed;
   - the remainder arms on opening.
3. Toggle a schedule off and immediately lock the phone. Its alarms should still be cancelled (`Reconcile (schedule off): cancelled N`).
