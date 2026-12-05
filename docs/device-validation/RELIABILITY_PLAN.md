# Direction 2 build: consolidated device reliability plan

Prepared 5 Dec 2026 on branch `docs/device-validation`, for `feature/d2-ui` @ `5112a01` or later. **Docs only.**

This plan merges every device test in the repo into one ordered list and removes the duplicates. Each test keeps its source IDs in brackets so you can trace it back. Sources:

| Tag | Source |
|---|---|
| `A#`–`E#` | `docs/D2_IMPLEMENTATION.md` §9 (A = blocking before shipping D2) and §12 "device checks to add" (`R-M1`, `R-m3`, …) |
| `V#` | `docs/validation/ALARM_ENGINE_VALIDATION.md` §5, V1–V12 |
| `Alarm#`, `Today#`, `Plan#`, `Sleep#`, `Prog#`, `Onb#`, `More#` | "Device tests" in each `WakeLock/D2/*/README.md` |
| `H#` | `docs/HOME_V12.md` §4, H1–H7 |
| `T#`, `C#`, `DL#` (old), `L#` | `TESTING.md`, `docs/DEVICE_TEST_PLAN.md`, `docs/V1_2_INTEGRATION.md` (L1, L2) |
| `CL:<id>` | `docs/lock-in/DEVICE_TEST_CHECKLIST.md` on `origin/strategy/lock-in` (B, U, D, R, BG, N, W, F, DL, LA, S, BL, FR, E, RG) |
| `RELIABILITY` | `RELIABILITY.md` scenario table |

How to build each configuration is in [BUILD_ON_MAC.md](BUILD_ON_MAC.md). The visual walkthrough is in [VISUAL_QA.md](VISUAL_QA.md).

---

## 0. Read first

### 0.1 Builds

| Code | What | How | Used for |
|---|---|---|---|
| **OLD** | The build on the phone now (RC 1.0 (1), or v1.2 (3)/(4)) | Already installed. Record it in UP-0 | Upgrade source |
| **CAP** | `feature/d2-ui` tip, **Debug**, **capability build** (Family Controls dev + App Group + HealthKit), every flag at its default | BUILD_ON_MAC §3.2, §5 | **Almost every test.** It is the shipping configuration plus the DEBUG hooks |
| **REL** | CAP in the **Release** configuration | Edit Scheme › Run › Release | B-3 only (no developer UI) |
| **FLAG** | CAP + local DEBUG-only edit: `wakeOnlyEmergency = true`, `audibleFallbackConsent = true` | BUILD_ON_MAC §4.3; never committed | AF-*, EM-7…EM-12 |
| **SKIP** | Future: CAP + the ARCHITECTURE §3.2 engine change + `oneDaySkips = true` in DEBUG | Not possible yet | SK-1…SK-6 |
| **DESK3** | Future: CAP after the Desk override moves to the unified 3-s Emergency (open decision #3) | Not possible yet | DL-6b |

The D2 build carries both interfaces. The in-app fallback is Settings › About & help › About › Interface › **Direction 2 interface** off (v1.2 Home) or **Classic ringing screen** on. Use it before reinstalling anything (BUILD_ON_MAC §1.2).

### 0.2 Verified in software vs observed by you

Each test is tagged:
- **SW**: WakeLock or iOS can prove it, and the proof is captured. Examples: what AlarmKit holds (Log AlarmKit schedule, Readiness, alarm budget), ledger and attendance records, log lines, what the screen shows.
- **OBS**: only you can say. Examples: vibration on the wrist, sound from the iPhone or Watch, whether a partner woke, whether you could answer a call. **WakeLock cannot detect the Watch.** Write "felt on the wrist, continuous, 06:00:02–06:14:58", never "Watch verified".
- **SW+OBS**: both halves are recorded separately. The test passes only if both pass.

### 0.3 Recording

- **Result:** ✔ pass · ✘ fail · ◐ partial · ⓘ observation only (no pass/fail) · — not run (say why).
- **Severity if ✘** (from `CL:0.2`):
  - **S1** release blocker: an alarm doesn't fire, stops early, is audible when it should be silent, the morning can't be ended, Emergency fails, schedules are lost, "Armed" shows when it isn't, Phone is blocked, or the app crashes while ringing;
  - **S2** major: wrong morning ended or kept, a replenishment gap with no warning, a feature broken with no workaround;
  - **S3** minor: a workaround exists, or the copy is wrong;
  - **S4** cosmetic.
- **Evidence:** **SS** screenshot, **SR** screen recording, **LOG** Troubleshooting log, **LIST** Log AlarmKit schedule output, **BUD** Device tests › Alarm budget. Name files `<ID>_<build>_<yyyymmdd>_<n>.<ext>`.
- **Before each test:** clear the Troubleshooting log (Settings › About & help › About › Diagnostics). **After:** share it as `<ID>-log.txt`.
- **Results table:** §6. One row per run, with the branch hash.

### 0.4 Rules that protect you and the results (from `CL:0.3`)

1. **Backup alarm on risky nights [RISK].** Set an audible Apple Clock alarm **at least 2 min after** the WakeLock start (the same minute can clash, AD-8). Record which one woke you.
2. **Never call an emergency number** and never trigger Emergency SOS (holding side + volume, or pressing the side button 5 times, can auto-call). Call tests use an ordinary call to a friend or your own voicemail.
3. **Blocking tests [FC]:** select one harmless app. Never delete WakeLock with a shield active on your main phone.
4. **Restore what you change:** automatic time, time zone, Background App Refresh, Live Activities, permissions, Focus, Low Power Mode.
5. **Partner:** warn them before any test that may make sound (SM, AF).
6. **Clock-moving tests (TZ, DST)** can create dated attendance records that the app can't delete (DATA_AUDIT D4). Archive the container first (BUILD_ON_MAC §1.3) and run them after the Progress checks.

### 0.5 Standard setup ("baseline conditions")

- **Watch:** on the wrist, charged, Silent Mode on, Prominent Haptic on, Wrist Detection on.
- **iPhone:** Haptics Always Play, Silent mode on, locked.
- Mornings ahead and duration at their defaults: 2 mornings, 15 min, 5 s spacing (180 pulses per morning).
- **Quick test:** about 1 min, 12 pulses from +15 s. In D2 it is Settings › Test alarm, Today's "Run test alarm" or Device tests › Quick test.

---

## 1. The tests, in priority order

Execution order is different: see the multi-night schedule (§3). The install itself is UP-1/UP-2, so §1.14 runs first on build day.

### 1.0 Build gate (B)

| ID | Build | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|
| B-1 [D2 §8, CL:B1] | CAP | BUILD_ON_MAC §4–§5: `add_d2_to_project.rb`, `swift test`, simulator build, device build | 0 project changes; `swift test` 471 tests, 0 failures; device build 0 errors. Targets WakeLock, WakeLockWidget, WakeLockActivityMonitor; DeskMac builds unsigned | Totals; every `error:` line and its fix (file:line) | SW | ☐ |
| B-2 [CL:B2] | CAP | List every compile fix | Compile-only fixes. **No behaviour change** in `AlarmEngine*.swift`, `Planner`, `Reconciler`, `WakeModels`, `SoundOption` | Diff summary | SW | ☐ |
| B-3 [D2 §9 #22, CL:B6, More#1] | REL | Open Settings › About & help › About | No "Developer (debug builds)" group and no Device tests. D2 Settings never shows the escalation, overlap or budget tests in Release | SS | SW | ☐ |
| B-4 [CL:B4] | CAP [FC][HK] | First launch after install | Settings › Blocking offers Screen Time access (Face ID). Apple Health can be turned on. Readiness lists Screen Time and Health rows | SS | SW | ☐ |

### 1.1 Alarm delivery (AD)

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| AD-1 [T-D1, CL:D1, Onb#1] | CAP | Baseline | Quick test | 12 pulses, 5 s apart, **no sound**, haptics on iPhone and Watch. Alert title "… open WakeLock and hold to end"; **Open** button present. D2 takeover appears when you open the app | SS alert; LOG `RINGING` lines; wrist notes | SW+OBS | ☐ |
| AD-2 [A1, Alarm#1, Plan#10, CL:D2] | CAP | Plan: a Once alarm at now + 3 min. Open Settings (tab bar hidden), or a Plan sheet, before it rings | Let it ring with the app in the **foreground** | The D2 takeover goes full screen. No tabs. Every sheet and push is closed. Clock, "Ringing … · pulses every 5 s until …", pulse comb, "Hold to end · I'M UP" | SR | SW | ☐ |
| AD-3 [A1 repeat] | CAP | As AD-2 | Repeat with the app (a) in the background, (b) force-quit, (c) with the phone locked. Then open WakeLock (or tap the Live Activity, LA-1) | It rings in every case. Opening shows the takeover, not Today | LOG; SS ×3 | SW+OBS | ☐ |
| AD-4 [T8, CL:D2, CL:D19, RG3] | CAP | Ringing | Stop on the Watch ×2, Stop on the lock screen ×1, the side button ×1 | Each ends one pulse. The next comes ≤ 5 s later. The morning continues | Times of each pulse | OBS | ☐ |
| AD-5 [CL:D12, RG11] | CAP | (a) Two alarms in the same morning, 10 min apart (same sound). (b) Two schedules far apart (06:00 and 14:00 daily) | Log AlarmKit schedule; Readiness | (a) Merged into one sequence; one I'M UP ends both; tomorrow stays armed. (b) Record how many mornings are armed ahead, and that the coverage line shows any gap honestly | LIST; SS coverage | SW | ☐ |
| AD-6 [R-M2, R-m3, D2 §12] | CAP | — | (a) Fresh-install path only (UP-6): skip the Alarms permission → Today. (b) Readiness row with alarms armed | (a) "ALARMS NOT ALLOWED" + **Allow alarms**, which shows the system prompt. (b) "Alarm h:mm ✓" only when the next morning's count is complete. If AlarmKit can't be read, it shows "Alarm h:mm · not verified" with no ✓ (ⓘ if you can't provoke it) | SS | SW | ☐ |
| AD-7 [CL:FR1, R5, T-D10] | CAP | Tomorrow armed | iOS Settings › Apps › WakeLock › **Alarms off**, return to WakeLock; later turn it **on** | Off: Today shows the alarm problem, **never "Ready"/✓**; Readiness: no verified morning; the S3 Alarms row says Needs action, and "Open Settings" works [More#2]. ⓘ **Record whether the pending alarms were removed** (decides the support wording). On: the next foreground re-arms by itself | SS ×2; LIST before/after | SW | ☐ |
| AD-8 [T-D9, CL:D17, CL:N9, RELIABILITY] | CAP | An audible Clock alarm in the same minute as a WakeLock Once alarm 3 min ahead; phone locked | Stop the Clock alarm with the side button; wait | ⓘ Which alert shows. **Fail** if WakeLock pulses stop for > 30 s | LOG; timings | SW+OBS | ☐ |
| AD-9 [CL:E1–E3] | CAP | Ringing | (1) Someone calls you. (2) Make an ordinary call. (3) Open the Lock Screen emergency dialer and back out **without dialing** | You can answer (1) and connect (2); the dialer opens (3). ⓘ How pulses behave during the call | Notes | OBS | ☐ |
| AD-10 [CL:R3, R4, R6, Alarm#12, Plan/Alarm #13] | CAP | — | Settings › Default for new commitments › Alarm duration 15, 30, 60, 90. Read the alarm config ("What will happen") and Device tests › Alarm budget. Ring one 90-min alarm for its first 10 pulses | 15 → 5 s, 180, min(chosen, 4) mornings; 30 → 5 s, 360, 2; **60 → 5 s, 720, 1**; **90 → 8 s "widened", 675, 1 morning (explained)**. In iOS ≤ 720. The 90-min spacing is about 8 s | SS per duration; BUD; LOG timestamps | SW | ☐ |
| AD-11 [CL:R7, L1] | CAP | No sequence in the next 2 h | Device tests › Limit probe › Start probe; repeat once | LOG "LIMIT PROBE result: N", stable across runs. Afterwards everything is cleaned up and re-armed (BUD back to normal) | N ×2; BUD | SW | ☐ |
| AD-12 [CL:BG3, T-D11, RG15] | CAP | Mornings ahead = 1; a daily alarm; Notifications allowed | Let a morning **run out** (don't end it) and don't open WakeLock | A silent "not armed" notification about **10 h before the next morning**. During Sleep Focus it is held until Focus ends. Opening WakeLock from it arms the morning. Progress records a missed wake (dashed mark) [Prog#3] | Arrival time; SS | SW | ☐ |

### 1.2 Watch mirroring (WM): all user-observed

| ID | Build | Steps | Record / expected | V | ✔/✘ |
|---|---|---|---|---|---|
| WM-1 [CL:D15, RG3] | CAP | Let a 15-min (180 pulses) sequence run untouched; another day 30 min (360) | Feels continuous? Any gap > 10 s (note the minute)? Stop on the Watch never ends the morning (**S1** if it does) | OBS | ☐ |
| WM-2 [V7, CL:W8, T3] | CAP | iPhone locked **two rooms away**; Once alarm 5 min ahead | Taps per minute, rough gap count. LOG shows the iPhone's RINGING lines only, which doesn't prove the Watch got them | OBS | ☐ |
| WM-3 [CL:W1, T4] | CAP | Watch in **Airplane Mode** at alarm time, then off again | Where it vibrated; whether the Watch resumed after reconnecting, and how fast | OBS ⓘ | ☐ |
| WM-4 [CL:W2–W4] | CAP | Watch (a) off the wrist on a table, (b) on its charger, (c) powered off; Quick test each | Where the taps go. Expected for (c): iPhone only. This is the known, accepted hole | OBS ⓘ | ☐ |
| WM-5 [CL:W5] | CAP | Watch app: turn off mirroring of iPhone alerts; separately Clock › Push Alerts from iPhone; Quick test each; restore | **Which setting stops the pulses.** This fixes the onboarding Watch checklist copy | OBS ⓘ | ☐ |
| WM-6 [CL:W6] | CAP | Watch Silent Mode off, then on; Prominent Haptic off, then on | Any sound on the Watch? Haptic strength | OBS ⓘ | ☐ |
| WM-7 [CL:D16] | CAP | Quick test while using the iPhone (unlocked) | Expected: alerts on the iPhone. Record whether the Watch also taps | OBS ⓘ | ☐ |
| WM-8 [CL:W7, T-D8] | CAP | iPhone Airplane Mode with Bluetooth back on (no internet); Quick test | The Watch still taps | OBS | ☐ |
| WM-9 [L2, CL:R8, CL:N10] | CAP | 60 min at 5 s (720) starting in 3 min; another time 90 min (675 at 8 s) | Every pulse taps? Delay vs the iPhone? Watch battery drain per hour? **S1** if pulses drop for > 1 min | OBS | ☐ |

### 1.3 Sleep Focus and Do Not Disturb (FS)

| ID | Build | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|
| FS-1 [CL:F1, T-D5, V9, RELIABILITY] | CAP | Sleep Focus on, both devices locked; Quick test, then a Once alarm 3 min ahead | Alarms break through on iPhone and Watch (AlarmKit breaks through all Focus modes [DOC Q5]); no sound | LOG; wrist notes | SW+OBS | ☐ |
| FS-2 [CL:N8, V9] | CAP | As FS-1 with **Do Not Disturb** instead | Same | same | SW+OBS | ☐ |
| FS-3 [CL:F2] | CAP | AD-12 while Sleep Focus is on | The reminder is held until Focus ends. Record when it showed | SS | SW ⓘ | ☐ |
| FS-4 [CL:F3] | CAP | Wind-down notification with Sleep Focus scheduled to start before it | ⓘ Delivered or held? Decides whether wind-down should precede Sleep Focus | SS | SW ⓘ | ☐ |
| FS-5 [CL:F4] | CAP | Bedtime Live Activity on the Sleep Focus (dimmed) Lock Screen | ⓘ Visible and readable? | SS | OBS ⓘ | ☐ |
| FS-6 [CL:F5, Sleep#…] | CAP | Sleep › More › Sleep Focus help | Guidance only. Never claims WakeLock turns Focus on (there is no API) | SS | SW | ☐ |

### 1.4 Silent mode (SM): ringer switch, Focus, and the consent sentence

On iPhones without a Ring/Silent switch, use the Action button or Control Centre › Silent Mode.

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| SM-1 [CL:U2, RELIABILITY "never audible"] | CAP | A **silent** wake alarm (the default); ringer **ON** (not silent); no Focus | Once alarm 3 min ahead; screen-record with audio | Pulses are **silent** on iPhone and Watch. **S1** if audible | SR with audio; LIST shows `0 audible` | SW+OBS | ☐ |
| SM-2 | CAP | Same with ringer **silent** | Same | Silent; haptics present | SR | OBS | ☐ |
| SM-3 [V5, C2, CL:RG2a] | CAP | — | Device tests › Escalation test (sound after 1 min). Run it with the ringer **on**, then with the ringer **silent**, then ringer silent **+ Sleep Focus** | Silent for 1:00, then the bundled three-pip tone on each pulse, **never the loud system alarm** (**S1** if the system default plays, finding S6). Record for each ringer state: **did the tone play from the iPhone? Did the Watch play sound?** | SR with audio, ×3 | SW+OBS | ☐ |
| SM-4 [V4] | CAP | An alarm set to Escalate "Sound after 2 min", duration 5 min, starting in 3 min | Log AlarmKit schedule; let it ring; stop single pulses on the Watch before 2:00; then hold I'M UP. Repeat with the ringer on silent | LIST `[-esc2]`, `60/60 in iOS`, `36 audible` (the first audible is #25). Silent haptics for 2:00 ± 5 s, then the tone, with both ringer states recorded. Stopping single pulses doesn't delay the tone (finding S1). I'M UP stops everything; LOG `End verified` | LIST; SR ×2 | SW+OBS | ☐ |

**SM-3/SM-4/AF-5 settle the consent sentence.** The draft consent copy v1 has a pending sentence: "It can play even when your iPhone is on Silent." (ALARM_ENGINE_VALIDATION §0.2; D2 open decision #2).
- **If the tone was heard with the ringer on silent** in SM-3 and SM-4 (and AF-5), on the iOS version you test: **keep the sentence**. It is a material promise, so bump `currentCopyVersion` and `minimumCopyVersion`.
- If it was **not** heard: drop the sentence. Add a line telling people that Silent mode mutes the sound backup, and treat the fallback as weaker.
- Record the iOS version with the result. Re-check after each iOS update.

### 1.5 Background execution (BG): killed, rebooted, low power

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| BG-1 [V11, T2, CL:N3, DEVICE_TEST_PLAN T2] | CAP | Once alarm 3 min ahead | Force-quit WakeLock immediately; wait | It rings. Opening WakeLock shows the takeover; I'M UP ends it | LOG | SW+OBS | ☐ |
| BG-2 [V10, C12, T-D7] | CAP | Daily alarm 10 min ahead; tomorrow armed | Restart the iPhone, unlock once, **don't open WakeLock**; wait | It rings. Then open: LIST shows today's and tomorrow's sequences, 0 untracked | LIST | SW+OBS | ☐ |
| BG-3 [T3, CL:N5, CL:FR8, QUICKSTART R1] [RISK] | CAP | Once alarm 5 min ahead | Restart, **don't unlock** | ⓘ Did it fire before the first unlock? After unlocking: the end works; LOG shows a normal load or "saved state read late", **no "no schedules" wipe** (**S1** if state is lost) | LOG | SW+OBS | ☐ |
| BG-4 [V9, T5, T-D6, CL:FR10] | CAP | **Low Power Mode on, charging** | Once alarm 3 min ahead | It rings normally; LOG has the `Low Power Mode →` line | LOG | SW+OBS | ☐ |
| BG-5 [V9, CL:N6] | CAP | Battery **below 20 %, not charging**, Low Power Mode on | Once alarm 3 min ahead | It rings | LOG | SW+OBS | ☐ |
| BG-6 [CL:BG1, BG2] [XC] | CAP | App in the background, phone locked, attached to the Xcode debugger | Pause, then `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"wakelock.refresh"]`, then resume | LOG shows a refresh pass. The next morning is **fully** armed, with no re-key storm | LOG; BUD | SW | ☐ |
| BG-7 [CL:BG4, CL:N4] | CAP | Background App Refresh **off** for WakeLock | Normal evening; next day, check LOG | No refresh entries; the alarm fires; the reminder (if one was scheduled earlier) still arrives; opening the app arms | LOG | SW | ☐ |
| BG-8 [T9, CL:N2] | CAP | After a real morning's I'M UP | **Don't open WakeLock** until the next morning's alarm | It fires on time: it was armed 2 mornings ahead by the previous I'M UP | LIST next day | SW+OBS | ☐ |
| BG-9 [CL:BG7] | CAP | A coverage gap provoked (AD-12) | Read Today and Readiness | "Open WakeLock before {time} to keep it going", or the D2 equivalent; never ✓ for an unarmed morning | SS | SW | ☐ |

### 1.6 Dismissal (DS): Stop vs I'M UP, holds, results

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| DS-1 [A2, H2, Alarm#1, CL:D3] | CAP | Ringing | (1) Hold I'M UP 4 s, release. (2) Hold, slide the finger off the pill, keep holding. (3) Hold 5 s | (1) Nothing ends; the fill resets; pulses continue (**S1** if it ends). (2) Doesn't end early; keeps counting. (3) The pill reads "Ending…" until the engine reports (review m1), then a success haptic; the morning ends; the next morning stays armed | SR | SW | ☐ |
| DS-2 [CL:D4, H2] | CAP | Ringing | Look for any single-tap I'M UP, double-tap or slide | None exist | SS | SW | ☐ |
| DS-3 [A2, Alarm#2, H7, CL:D5] | CAP | VoiceOver on; ringing | Use the "End morning" action | The confirmation "End this morning?"; Cancel keeps it ringing; confirm ends it | SR with VoiceOver audio | SW | ☐ |
| DS-4 [A2, Alarm#1] | CAP | After DS-1 (3) | Watch the screens | The After-I'M-UP screen ("Feet on the floor. / The day has begun."), readiness row, next alarm verified. "Back to Today" only after the sequence has stopped | SS | SW | ☐ |
| DS-5 [CL:D6, H1, QUICKSTART 2.4] | CAP | Ringing | Tap **Open** on the iPhone lock screen, on an unlocked banner, and on the Watch. Repeat in Sleep Focus | The app opens after unlock; only that alert stops; the next pulse comes ≤ 5 s later; only I'M UP ends the morning; Today isn't stuck "ringing" after the end; LOG `stopped #n` | LOG; SS | SW+OBS | ☐ |
| DS-6 [CL:D9, Today#7, D2 §11, R-m7] | CAP | A Once alarm 30–50 min ahead | Today › Classic Home (Desk proof link, or the route Today offers) › end early | "End early?" confirmation; after confirming that morning never rings; the next stays armed. **Early I'M UP exists only in Classic Home**: record whether you could find it from Today | Readiness SS | SW | ☐ |
| DS-7 [CL:D10, D11, RG5] | CAP | Once alarms at now + 3 and now + 40 min | When the first rings, hold I'M UP, then try to hold again quickly. Separately: start a Quick test and end it within 2 s | The first ends; the +40 alarm stays armed; LOG "pressed again … ignored". No test pulse fires after the early end | LOG | SW | ☐ |
| DS-8 [A2, Alarm#3] | CAP | Ringing with I'M UP failing | Only if a failure occurs naturally (no code change is planned to simulate one) | Critical notice; Emergency reachable from it | SS | SW ⓘ | ☐ |
| DS-9 [A7, Alarm#4, CL:D18] | CAP | A Work Lock (iPhone-ended) session | Let it ring | The pill reads **I'M HERE**; the hold ends it; recorded as kept | SS | SW | ☐ |
| DS-10 [A7, Alarm#6, C1, CL:DL15, R-m5] [MAC] | CAP | Device tests › Overlap test (wake + Desk Lock), or a real wake + Desk Lock 1 min apart | Stop on the Watch; then hold I'M UP | Stop: both continue. I'M UP ends **only the wake**; the result screen appears with **"Continue to Desk Lock"**, which goes to the Desk session; the Desk pulses keep coming until the Mac code. **S1** if the wake end silences Desk | SR | SW+OBS | ☐ |
| DS-11 [A8] | CAP | About › Interface › **Classic ringing screen** on | A Once alarm 3 min ahead; end it | The v1.2 ringing Home is the takeover and works end to end; "Back to Today" afterwards. Turn the switch off again | SR | SW | ☐ |
| DS-12 [A5, Alarm#9, Today#3, Onb#1] | CAP | Debug: Device tests › Clear Watch confirmation | Today at lights out › "Run test alarm" → D2 test sheet → Quick test rings in the takeover → it ends **without** the early question → "Did it reach your Watch?" Answer **It reached my Watch**. Later repeat and answer **It didn't** | Confirmation stored (LOG `Wrist delivery CONFIRMED`); lights out then shows the owner line and "You confirmed a test alarm on your Watch · <date>". "It didn't" withdraws it (LOG). Settings › Test alarm and the readiness list's test ring too | LOG; SS | SW (+OBS for the felt pulses) | ☐ |

### 1.7 Audible fallback with consent (AF): FLAG build, DEBUG only

Engine behaviour: ALARM_ENGINE_VALIDATION §0.2. UI: `D2AudibleConsentView`, copy v1. Warn anyone nearby first.

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| AF-1 [V6.1] | FLAG | Device tests › Clear Watch confirmation › Audible fallback consent: clear › Log wrist status + audible safeguards | Read LOG; Log AlarmKit schedule | `Wrist delivery: never; audible fallback consent: notAsked`. Each silent wake-up `stored silentOnly, armed silentOnly → critical ["silentUnconfirmed"]`. LIST `[silent wake]`, `0 audible`. **Nothing makes sound without consent** | LOG; LIST | SW | ☐ |
| AF-2 [V6.2, Alarm#11] | FLAG | AF-1 | D2 consent step (alarm config › Sound backup, or after "It didn't") › **Keep silent** | LOG `consent declined (…), copy v1`; safeguards unchanged (critical); LIST unchanged; WakeLock doesn't ask again (only "run a wrist test") | LOG; SS | SW | ☐ |
| AF-3 [V6.3, Alarm#11, Onb] | FLAG | Consent cleared again | Grant through the D2 UI: **Allow sound after 5 minutes**. Once each from onboarding (Show introduction again), alarm settings, and after "It didn't" | LOG `Audible fallback consent granted (<source>), copy v1`, then a reconcile. Safeguards `armed audibleAfter(minutes: 5) (fallback by consent) → info … first audible at 300 s`. LIST future silent wake-ups `[-esc5]`, `120 audible` (15 min at 5 s). **Desk Lock stays `[-desk]`, `0 audible`** | LOG; LIST; SS consent screen | SW | ☐ |
| AF-4 [V6.4] | FLAG | AF-3 granted; ringer **on** | Silent wake-up 3 min ahead; **don't** hold I'M UP | Silent for **5:00 ± 5 s**, then the bundled tone (never the system alarm) | SR with audio; timestamps | SW+OBS | ☐ |
| AF-5 [V4.6 for the fallback] | FLAG | Same, ringer **silent**; repeat with Sleep Focus on | Same | Record whether the tone was heard. **Feeds the consent sentence** (§1.4) | SR | OBS | ☐ |
| AF-6 [V6.5, Alarm#9] | FLAG | AF-3 | Quick test with the Watch on; answer **It reached my Watch** | LOG `Wrist delivery CONFIRMED by user (quickTest) … valid 30 days`, then a reconcile re-arming mornings to `[silent wake]`, `0 audible`; safeguards `armed silentOnly → none`. Then answer **It didn't** on another test: the confirmation is cleared and the fallback re-arms `-esc5` | LOG; LIST ×2 | SW | ☐ |
| AF-7 [V6.6] | FLAG | After AF-3…AF-6 | Open each commitment's alarm config / editor | The stored Alarm mode is exactly what it was before AF-1 (the fallback is never stored) | SS editor | SW | ☐ |
| AF-8 [D2 Alarm#10] | FLAG | — | Alarm config: Silent → Audible; open a running alarm's sound | Silent → Audible asks for confirmation; a running alarm's sound is locked; safeguards on screen match `logAudibleSafeguards()` | SS; LOG | SW | ☐ |
| AF-9 [V6.7] | any | Opportunistic: after an iOS update | Log wrist status | `stale(… systemUpdated …)`; with consent granted, `[-esc5]` returns | LOG | SW | ☐ |
| **AF-10** | FLAG → CAP | **End of every FLAG session** | Device tests › Audible fallback consent: **clear (never asked)**; Clear Watch confirmation if wanted; `git checkout -- WakeLock/D2/UIFlags.swift`; rebuild and install CAP; Log wrist status + audible safeguards; LIST | `consent: notAsked`; every wake-up `armed == stored`; LIST `0 audible` for silent wake-ups. **The engine applies a stored consent even with the flag off** (`AlarmEngine.armedSchedules`), so skipping this step leaves alarms audible after 5 min on the default build | LOG; LIST | SW | ☐ |

### 1.8 Emergency disarm (EM)

**Current default (flag OFF, shipping):** one action, `emergencyDisarm()` = `.allFuture`. It stops everything, removes every WakeLock alarm and pauses arming until Resume. This is the same as v1.2.

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| EM-1 [A3, Alarm#7, V2, T7, CL:D8] | CAP | Ringing (a Once alarm, plus tomorrow armed) | Takeover › Emergency → consequence sheet → **hold 3 s** | Pulses stop within about 5 s; nothing more for 2 min; pill "Arming paused" only after the engine reports; Paused screen ("All WakeLock alarms are paused."); LIST `0 alarms in iOS, paused true`; LOG `EMERGENCY DISARM … remaining 0`. **Resume arming** → re-armed; the readiness row shows tomorrow ✓ | SR; LIST before/after/resume | SW+OBS | ☐ |
| EM-2 [A3] | CAP | Nothing ringing | Today › Emergency (if shown) or Settings › Emergency & safety › Emergency › hold | Same `.allFuture` result. The subtitle says "Stops every WakeLock alarm and pauses arming. Recorded." (open decision #4) | SS; LIST | SW | ☐ |
| EM-3 [R-M1, D2 §12] | CAP | Paused, with something still held (if a disarm left survivors) or a sequence ringing | Open Emergency | It offers **"Emergency disarm again"**. It says "iOS holds no WakeLock alarm" only when that is true | SS; LIST | SW | ☐ |
| EM-4 [A3, Alarm#2] | CAP | VoiceOver on | Emergency › "Confirm emergency" action → alert → confirm | Disarms as EM-1 | SR | SW | ☐ |
| EM-5 [R-m4] | CAP | Emergency hub open, mid-hold | Open `wakelock://home` (Notes link or Safari), or tap the Live Activity | The hub stays open; tabs reset underneath | SR | SW | ☐ |
| EM-6 [CL:E5, E6] | CAP | After EM-1 | Count taps from the ringing screen to the disarm. Check every surface for the paused state | Emergency is one tap + hold from the takeover. Today, Readiness and Settings all show Paused. ⓘ Does any notification warn that tomorrow won't ring? | Notes; SS | SW | ☐ |
| EM-7 [A4, V1, Alarm#8] [MAC] | FLAG | Daily wake alarm 3 min ahead + a **Desk Lock** 5 min ahead; 2 mornings ahead; wait for Locked in; LIST | When the wake alarm rings: Emergency › **Stop this wake alarm** › hold | Wake pulses stop within 5 s (OBS); result "This wake alarm is off." with the next alarm verified; LOG `EMERGENCY STOP (current wake alarm only)`, `left 1 other commitment(s) running`, `still present 0`, `paused false`; LIST **tomorrow `N/N in iOS`** and **Desk `N/N in iOS`**. At its time, Desk rings and ends at the Mac or with its own override. Adherence: today's wake **overridden**; Desk recorded by its own end. **Variant:** Desk 1 min after the wake, press while both ring: Desk keeps ringing (OBS) | LIST ×2; LOG; SR | SW+OBS | ☐ |
| EM-8 [A4, V2] | FLAG | As EM-7 | Emergency › **Turn off future alarms** › hold | `.allFuture`: everything stops, Paused; Resume re-arms | LIST | SW | ☐ |
| EM-9 [A4, V3] | FLAG | Tomorrow armed; nothing within the hour | Open Emergency | Only **Turn off future alarms** is offered. Debug hook (Device tests › wake-only test): banner "No wake alarm is ringing. Your upcoming alarms stay armed."; LIST unchanged. **Repeat 30 min before an alarm:** no change, LOG `1 wake alarm(s) due within the hour have not started and stay armed`, nothing recorded, and the alarm **rings on time** (OBS) | SS; LOG; LIST | SW+OBS | ☐ |
| EM-10 [V3.4] [MAC] | FLAG | Only a Desk Lock ringing | Open Emergency | No wake-only action; Desk keeps ringing; "No wake alarm is ringing. Desk Lock ends at your Mac or with its Emergency override." Emergency lists "Desk Lock emergency override" [Alarm#5] | SS | SW+OBS | ☐ |
| EM-11 [V11.2, V9] | FLAG | (a) Ringing with the app force-quit before it rang. (b) Ringing under DND | Open WakeLock; Stop this wake alarm | As EM-7 in both | LOG; LIST | SW | ☐ |
| EM-12 [V12.3, V12.5, R-m6] | CAP | After UP-2 (an upgraded install) | Device tests footer; the "Debug test: wake-only Emergency scope" dialog | Footer `Emergency preference: allFuture` and `Audible fallback consent: notAsked` on an upgraded install (`currentWakeAlarm` only after a fresh install, UP-6). The debug dialog says plainly it is not the production Emergency | SS | SW | ☐ |
| EM-13 [A9, Sleep#6, CL:BL1–BL4, C13] [FC] | CAP | Settings › Blocking: Screen Time access; pick **one harmless app**; Block at bedtime on; bedtime 5 min ahead; **force-quit WakeLock** | At bedtime: open the app → shield; Phone still works. Then: Today › Emergency → hub → **Unlock bedtime blocking** → hold 3 s. Repeat with VoiceOver: double-tap → alert → "Confirm emergency". Repeat from the takeover's hub while a quick test rings. Also Settings › Blocking page: 3-s long press, and the VoiceOver **Unlock** action | Shield at bedtime; **Phone works** (**S1** if blocked); Today shows Emergency while blocking applies; each path unlocks until wake; pill "Apps unlocked" only if shielding stopped; attendance shows the bedtime **overridden**; from the takeover, the unlock sheet appears over it | SS shield; SS attendance; SR | SW | ☐ |
| EM-14 [CL:E7] | CAP | — | Look for an Emergency App Shortcut | Not built. Record it so nobody assumes it exists | Note | SW | ☐ |

### 1.9 Future alarm preservation (FP)

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| FP-1 [T8, CL:R1, R2, RG4, RG10] | CAP | One daily alarm, defaults | LIST before; ring and hold I'M UP; LIST after | Before: 2 mornings × 180 = 360 in iOS. After: the next 2 **occurrences** armed, "Armed through" advanced by one, the ended morning gone, no other change | LIST ×2 | SW | ☐ |
| FP-2 [CL:R5, RG10] | CAP | Weekday-only alarm | End it on a Friday; Readiness | Monday and Tuesday armed ("mornings" are occurrences, not days) | SS | SW | ☐ |
| FP-3 [Plan#2, C4, CL:DL17, RG8] | CAP | A sequence running (wake, or Work Lock at the Mac) | Plan › the commitment: try to drag it, toggle it off, delete it in the editor | No handles; "Running now"; On toggle disabled; locked fields greyed with the lock note; off/delete don't stop the pulses | SR | SW | ☐ |
| FP-4 [CL:D14, RG6] | CAP | Ringing | Change the duration mid-morning, then hold I'M UP | All pulses stop; no straggler copy | LOG; LIST | SW | ☐ |
| FP-5 [CL:U8, C17] | CAP | A real morning within 1 h | Settings › About › Interface › Show introduction again; run its test; end it | The real morning stays armed; one alarm added; earlier alarms untouched | Readiness SS; LIST | SW | ☐ |
| FP-6 [CL:D13, RG9] | CAP | — | (a) At 00:05 create "23:50 daily". (b) Let a 23:50 one-off cross midnight; open the app at 00:05 | (a) It does not start pulsing. (b) No duplicates; the end works | LOG | SW | ☐ |
| FP-7 [CL:R9] | CAP | AD-11 result | If the probe limit is below 720: Alarm budget | Fewer mornings, never a partial next morning; the learned value expires after 24 h | BUD | SW | ☐ |

### 1.10 Desk Lock (DL) [MAC]

Mac setup: WakeLock Desk in /Applications, running; Local Network allowed (System Settings › Privacy & Security › Local Network).

| ID | Build | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|
| DL-1 [DL1] | CAP | Mac menu › Pair iPhone… → Settings › Desk Lock › Pair a Mac (or the Camera app); allow Local Network and Camera | "Paired with …"; the Mac listed; "Check Mac connection" = reachable or at desk; S3 Mac pairing row OK | SS | SW | ☐ |
| DL-2 [A7, More#3, DL2] | CAP | Settings › Desk Lock › Test Desk Lock; lock the phone; Stop on the Watch and lock screen; open WakeLock; enter a **wrong** code, then the right one | D2 Desk takeover: pending/on-time hero; **no I'M UP**; Stop doesn't end it; the wrong code is rejected and it keeps ringing; the right code → confirmed (frame 13) → "Back to Today". Other mornings' LIST unchanged | SS; LIST | SW+OBS | ☐ |
| DL-3 [A7, More#3] | CAP | Repeat DL-2, confirming **after 5 min** | Reads **late**, recorded as kept (not missed) | SS attendance | SW | ☐ |
| DL-4 [DL3, C15] | CAP | Once "Desk test" in 3 min, Ends with Desk Lock; open the app near the Mac briefly | The Mac code window opens by itself and shows the name; scan ends it; other alarms stay armed | SS Mac + iPhone | SW | ☐ |
| DL-5 [DL4, DL5] | CAP | (a) Scan the Mac QR with the iPhone Camera app. (b) Same Wi-Fi, WakeLock open, don't touch the Mac → move the mouse; repeat with the Mac locked, then asleep | (a) WakeLock opens and ends it. (b) "Waiting for you", then it ends within about 3 s; locked: not until unlocked and used; asleep: not until woken | Timings | SW | ☐ |
| DL-6a [More "5 s vs 3 s", DL7, C10] | CAP | Mac off or away; a Desk session ringing → Emergency → Desk Lock emergency override (`OverrideSheet`) | **Today: a 5-s hold.** Letting go early ends nothing; 5 s ends it; VoiceOver action "Override now" works; recorded **override**; the streak resets | SR; SS attendance | SW | ☐ |
| DL-6b [open decision #3] | DESK3 | Same, after standardisation | **3-s hold** (`HoldPurpose.emergency`), like every other Emergency: release at about 2.5 s ends nothing; 3 s ends it; "Ending…" until the engine reports; named VoiceOver action with confirmation; recorded override | SR | SW | ☐ |
| DL-7 [A7, More#3, DL14] | CAP | Let a real Desk session **run out** with no proof | Recorded **missed**; Today shows frame 14 (missed card); the next session stays armed | SS Today; attendance | SW | ☐ |
| DL-8 [More#4, D20, F4] | CAP | During a Desk session, take the Mac off the network | F4 banner and link line; "Enter code" works offline | SS | SW | ☐ |
| DL-9 [C3, CL:DL16] | CAP | Wake in 3 min (iPhone) + Work Lock "Deep work" in 5 min (Mac) | I'M UP doesn't affect the work session; it ends only with the Mac code | Note | SW+OBS | ☐ |
| DL-10 [CL:DL10–DL13, DL20] | CAP | Desk test with Sleep Focus on; phone Wi-Fi off; Mac asleep at the start; Mac shut down; Local Network denied | Typing the code works offline; the code window is reachable after waking; with the Mac off only the override works (record the message) | Notes; SS | SW | ☐ |
| DL-11 [DL8, CL:DL8] | CAP | After a real session: Settings › Desk Lock › Attendance; Progress | "At desk in N min" + method; streak; tests not counted; Progress shows "confirmed on Mac" | SS | SW | ☐ |
| DL-12 [CL:DL18, DL19] | CAP | Open a pairing link mid-session; enter 5 wrong codes | Refused mid-session; lockout after 5 | SS | SW | ☐ |

### 1.11 Bedtime Live Activities and the Dynamic Island (LA)

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| LA-1 [H1, A1, CL:D7, CL:LA1] | CAP | Quick test, phone locked; repeat with Settings open in WakeLock before locking | Tap the alarm Live Activity **body** (not its buttons) | WakeLock opens on the **D2 takeover** with nothing covering it. Stop and Open unchanged. Dynamic Island compact shows the alarm | SS ×2 | SW | ☐ |
| LA-2 [H3, CL:LA2] | CAP | Bedtime about 1 h away (alarm = now + 9 h, target 8 h); countdown on; open the app, lock | Look at the Lock Screen and Island; long-press the Island | "BED IN 0:59:…" on the Lock Screen; compact moon + timer; minimal and expanded layouts; a tap opens Today (`wakelock://home`) | SS ×3 (Lock Screen, compact, expanded) | SW | ☐ |
| LA-3 [H4, CL:LA3] | CAP | Bedtime about 5 h away, wind-down 30 min; open once, then never again | Wait for wind-down | The system "Wind down" alert, and the countdown appears **without opening the app**; LOG "scheduled". If not: the wind-down notification → tap → countdown (fallback). Record which | SS; LOG | SW | ☐ |
| LA-4 [CL:LA4] | CAP | LA-2 running | Wait for bedtime | Stale: "Bedtime · Lights out", no red | SS | SW | ☐ |
| LA-5 [CL:LA5] | CAP | Bedtime LA + a ringing alarm | — | The alarm wins the Island; the bedtime LA ends when a morning rings | SS | SW | ☐ |
| LA-6 [CL:LA6] | CAP | Target under 8 h; don't open the app after bedtime | At wake | ⓘ Does a stale countdown linger? Opening the app ends it | SS | SW ⓘ | ☐ |
| LA-7 [CL:LA7, More#2] | CAP | iOS Settings › WakeLock › Live Activities off | Open Readiness and the Reminders sheet | S3 Live Activities row reads **Revoked** (countdown on but iOS disallows it); the sheet says the countdown is off in iOS; the notification still comes | SS | SW | ☐ |
| LA-8 [Sleep#7, CL:LA8, B14] | CAP | — | Sleep › Reminders: countdown toggle off, then on | Off: no LA. On: the LA starts as in LA-2 | Note | SW | ☐ |
| LA-9 [CL:LA9] | CAP | LA running | Change bedtime; change wake; disable the alarm | The old LA is replaced (no duplicates) or ended when no wake-up is due | SS | SW | ☐ |

### 1.12 Schedule and settings persistence (SP)

| ID | Build | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|
| SP-1 | CAP | Set: two alarms, sleep target 7 h 45, own bedtime, reminders 45 min, philosophy hidden, guidance lines off, one Evening review, Classic ringing screen on. Force-quit, relaunch; then restart the phone | Everything persists after each step [Prog#7 for the review] | SS before/after | SW | ☐ |
| SP-2 [B10, Plan#1] | CAP | Plan › Today › tap the wake tick › drag the grip to a new time › **Save** | Re-armed at the new time for every repeat day; readiness "Alarm h:mm ✓"; Classic Home shows the same; LIST shows the new key; Cancel restores | LIST; SS | SW | ☐ |
| SP-3 [B11, Plan#3, Sleep#1–#3, Today#2, H6] | CAP | Sleep handles on Plan, Today (wind down) and Sleep: moon in recommended mode; own bedtime; past 10 h; sun drag → review → Save / Cancel; sun during a test alarm; 24-hour device | Recommended: target in 15-min steps; own: 5-min steps; > 10 h or < 6 h refused with "Sleep must be 6 to 10 hours." and snaps back; sun keeps the sleep opportunity; Save re-arms; Cancel restores; sun disabled during a test alarm with the note; times follow 12/24 h | SR; LIST | SW | ☐ |
| SP-4 [B12, Plan#4–#8] | CAP | Draw a 9-h arc → Commit; draw a 1-h arc; create a Desk Lock with no Mac; "More alarm options"; Week rows | 9 h → Sleep: a Wake with your own bedtime; 1 h → Wake at its start; no Mac → warning, still armed; the existing editor opens; Week rows match | LIST; SS | SW | ☐ |
| SP-5 [B13] | CAP | Plan › commitment › Sound and arming | See AF-8 (flag OFF: the Sound backup row is absent); duration 90 → 8 s, 1 morning (AD-10) | SS | SW | ☐ |
| SP-6 [B14, Sleep#7, C7, CL:S3] | CAP | Reminders: each option (Off / 15 / 30 / 45 / 60, At bedtime) with bedtime about 35 min away | Each schedules the right notification; preview text = delivered text. ⓘ Do the D2 sheet and the legacy wind-down options conflict? | SS notifications | SW | ☐ |
| SP-7 [CL:FR5] [XC] | CAP | While a Quick test or Once alarm is **ringing**, install a new build from Xcode | Pulses continue during and after; after launch the end works; no duplicates; LIST sane. **S1** if the morning can't be ended | LOG; LIST | SW+OBS | ☐ |
| SP-8 [CL:FR7] | any | Opportunistic: an iOS point update with alarms armed | After the update and unlock: Readiness armed; nothing lost | SS | SW | ☐ |

### 1.13 Time-zone changes (TZ)

**Precautions** (§0.4 rule 6):
- Archive the container first.
- Do it in the daytime, with tomorrow's real alarm armed.
- Restore Set Automatically afterwards and open WakeLock once to reconcile.

| ID | Build | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|
| TZ-1 [D20, More#5, CL:FR3, T-D11, RELIABILITY] | CAP | Arm tomorrow → Settings › General › Date & Time › Set Automatically off → pick a zone **2 h east** → don't open WakeLock for 5 min → open | LOG "time zone changed" (if woken) or a reconcile on open; **F6 banner**; "Keep local time" clears it; Readiness at the new local time, fully armed, no duplicates (≤ 720) | LIST before/after; SS banner | SW | ☐ |
| TZ-2 [CL:FR4] | CAP | A Once alarm 10 min ahead → set the clock manually +1 h, then back, then automatic | ⓘ Re-planned on the significant time change? A `.fixed` alarm whose time passed may not ring after the clock goes back | LOG | SW ⓘ | ☐ |
| TZ-3 [CL:FR8, REG 9] | CAP | Reboot, don't unlock; change the time zone (or wait for background refresh); then unlock | All mornings intact | LIST | SW | ☐ |

### 1.14 Daylight saving (DST)

The **next Australian change is Sunday 4 April 2027**: in NSW, Victoria, the ACT and Tasmania, clocks go back from 03:00 AEDT to 02:00 AEST (South Australia from 03:00 ACDT). TESTING.md's "5 Apr 2027" is wrong: that date is a Monday. The real night is four months away, so **simulate it now** with a manual clock, and record the real night when it comes.

**Precautions** before simulating:
- Archive the container.
- **Turn every real alarm off** (Plan › each › On off) and check Device tests › Alarm budget "In iOS now 0". Jumping the clock past armed `.fixed` alarms could fire whole sequences at once.
- Afterwards: Set Automatically on, open WakeLock, turn the alarms back on, and check LIST.
- Expect missed or paused records for the skipped days. Replace the container to undo them if you care about Progress.

| ID | Build | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|
| DST-1 (simulated fall-back) [V8, S7, RG16] | CAP | Set Automatically off; time zone Sydney (Australia/Sydney); date **Sun 4 Apr 2027, 02:40**. Open WakeLock; create a Once alarm at **02:50** and a Daily alarm at **06:00**; LIST. Watch the clock go 02:59 → **03:00 → 02:00** | LIST: the 06:00 alarms at 06:00 local on 4 Apr (now UTC+10) and 5 Apr. The 02:50 Once alarm rings **once** (the first 02:50), not again after the fall-back. Bedtime stays a clock time; the night is 1 h longer; no duplicate pulses | LIST ×2; LOG; SS clock | SW+OBS | ☐ |
| DST-2 (simulated spring-forward) | CAP | Same zone, date **Sun 3 Oct 2027, 01:50** (clocks go 02:00 → 03:00). Daily alarm at **02:30** (inside the gap) and **06:00**; LIST | The 02:30 morning starts at **03:00** (a skipped time moves to 03:00); 06:00 stays 06:00; no duplicate | LIST | SW | ☐ |
| DST-3 (real night) [S7, V8] | CAP | Night of Sat 3 → Sun 4 Apr 2027, a normal alarm; LIST the evening before and the morning after | Rings once at the clock time; next morning armed. With the FLAG build: the wake-only emergency on DST morning keeps the next morning (`kept 1 sequence(s)`) | LIST ×2 | SW+OBS | ☐ |

### 1.15 Upgrade from the RC / v1.2, preserving settings (UP)

| ID | Build | Preconditions | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|---|
| UP-0 [CL:U0] | OLD | Before anything is installed | Record the version (Settings › About, or iOS Settings › General › iPhone Storage › WakeLock); SS alarms, Readiness, Settings; Log AlarmKit schedule if that build has it; **archive the container** (BUILD_ON_MAC §1.3) | Baseline exists | SS ×3; `.xcappdata` | SW | ☐ |
| UP-1 [CL:U1] | OLD → CAP | A daily alarm armed in OLD, ideally tomorrow at your real time | Install CAP **without launching** (BUILD_ON_MAC §5 step 5); let the next morning ring | It rings **silently** at the right time, with the OLD length | Wrist notes; LOG after launch | SW+OBS | ☐ |
| UP-2 [A6, V12, CL:U3, U4, C0] | CAP | After UP-1 (or straight after install) | Launch | **Onboarding skipped.** D2 Today shows the same alarms armed ("Alarm h:mm ✓"); Plan lists every schedule (Wake · iPhone / Work Lock · Mac); Sleep: same bedtime, target and reminders; Progress: the old history; the Mac still paired; blocking still applies at bedtime [FC]. LOG: **no `Re-arm: cleared`**; LIST: the same keys, `N/N in iOS`, no re-arming; durations and modes unchanged (editor SS); EM-12 footer values | SS ×6; LIST before/after; LOG | SW | ☐ |
| UP-3 [CL:U6] | CAP | First real morning after the upgrade | End it with I'M UP | Only that morning ends; the next stays armed (legacy unscoped dismissal windows) | Readiness SS; LIST | SW | ☐ |
| UP-4 [A6] | CAP | — | Settings › About › Interface › Direction 2 interface **off**, look around, then **on** | Off: the v1.2 Home identical to before; on: back to D2. Alarms unchanged (LIST) | SS ×2; LIST | SW | ☐ |
| UP-5 [CL:U7] | (optional) | Only if CAP is unusable, or as a rehearsal near the end | Roll back per BUILD_ON_MAC §1.4 | Schedules present; record what didn't survive | SS | SW | ☐ |
| UP-6 [V12.5, C15–C16, Onb#1–#3, Today/D2 R-m3] | CAP | **Last**, after archiving: delete the app (or use a second device) | Fresh install: fast path, then full path with Screen Time; Alarms denied path; skip Alarms → Today "Allow alarms"; "Design the rest of my day" lands on Plan once | As in the Onboarding README device tests; footer `Emergency preference: currentWakeAlarm`. Restore your data afterwards with **Replace Container** | SS per step | SW+OBS | ☐ |

### 1.16 Skip and rest days (SK): flag build, blocked today

`UIFlags.oneDaySkips` must not be turned on until the ARCHITECTURE §3.2 engine change exists: `PlanSkipFilter.apply` around `planned`, with the missed and overridden recorders skipping the same occurrences and recording "skipped". On today's build only SK-0 runs.

| ID | Build | Steps | Expected | Evidence | V | ✔/✘ |
|---|---|---|---|---|---|---|
| SK-0 [B12, Plan#7] | CAP | Skip a one-off; open the skip option on a repeating alarm; "Make tomorrow a rest day" | One-off turns off, no missed record. Repeating skip and rest day **disabled with the reason** | SS | SW | ☐ |
| SK-1 | SKIP | Skip **tomorrow** of a daily alarm; LIST | Tomorrow's sequence absent from iOS; the day after still armed; Plan/Week show the skip | LIST | SW | ☐ |
| SK-2 | SKIP | Let the skipped morning pass without opening the app | **No ringing** (OBS); no missed record; Progress shows "skipped", not missed; streak per rules | SS Progress | SW+OBS | ☐ |
| SK-3 | SKIP | Undo the skip before it happens | Re-armed (LIST) | LIST | SW | ☐ |
| SK-4 | SKIP | Rest day for tomorrow with a wake alarm + a Desk Lock | Both skipped; nothing rings; the next day armed | LIST | SW | ☐ |
| SK-5 | SKIP | Skip, then reboot / kill / change the time zone before the morning | The skip survives; no stray arming | LIST | SW | ☐ |
| SK-6 | SKIP | Try to skip a running or ringing sequence | Refused (locked) | SS | SW | ☐ |

---

## 2. Already covered elsewhere (deduplicated)

- **Today, Plan, Progress and Settings UI checks** (D2 §9 D19–D24; Today#1, #4–#6; Prog#1–#8; More#1, #6): run in [VISUAL_QA.md](VISUAL_QA.md). Only the alarm-affecting parts are above.
- **Paywall sandbox** (D2 §9 C18, Onb#6): VISUAL_QA §8 and §9; StoreKit stays off.
- **Native Sleep-schedule alarm interference** (`CL:N9`, T-D9): optional night ON-3 in §3.
- **Distraction blocking deep cases** (`CL:BL5`–`BL11`: reboot during a window, revoke, Safari domains, deletion on a spare device, overlapping windows, editing bedtime): they belong to the Family Controls programme (`docs/validation/family-controls/DEVICE_TESTS.md` on `origin/validation/family-controls`). Run BL5, BL6, BL7 and BL11 on a CAP night if time allows. Never run BL9 on the main phone.
- **Health** (`CL:S5`, C14, H5): checked on N1/N2 mornings, if Health and Watch sleep tracking are on.

---

## 3. Multi-night schedule

The overnight tests come first in batches: only nights can prove "it woke me". **One main variable per night**, plus record-only observations that can't affect firing. Nights don't have to be consecutive, except N1 → N2 and the weekend block N8 → N10. Daytime sessions can be done on any day between.

**Every night**, record:
- the alarm time and the first tap felt;
- continuity (gaps);
- the end time and method;
- partner woken yes/no;
- battery % for iPhone and Watch, evening and morning;
- SS Readiness after the end, and LIST the evening before and the morning after.

### 3.1 Calendar

| # | When | Build | Main variable | Conditions (on top of §0.5) | Also covered | Pass (all must hold) |
|---|---|---|---|---|---|---|
| **Day 0** | Build day, about 2.5 h | OLD → CAP | Build, install, smoke | — | B-1…B-4, UP-0…UP-2, UP-4, AD-1, AD-2, AD-4, DS-1, DS-3, DS-4, DS-12, EM-1, FP-1, LA-1, SP-1 | No S1; tomorrow armed (LIST) |
| **N1** | Night of Day 0 | CAP | **Baseline: first real night on D2** | Sleep Focus, Silent, Low Power Mode + charging, iPhone **in another room**, app not opened after evening setup; **[RISK] backup Clock alarm +2 min** | UP-1/UP-3 (first morning after upgrade), LA-3 (wind-down start without the app), LA-4, Today lights-out screenshot before bed, EM-13 shield at bedtime [FC] with one harmless app, BL3 shield lifts at wake, Health "Last night" [HK] | The Watch wakes you on time; no sound; partner not woken; continuous until I'M UP; LA-1 tap → takeover; next 2 mornings armed |
| **N2** | The next night | CAP | **Replenishment without the app** (BG-8) | As N1; **don't open WakeLock** between N1's I'M UP and N2's alarm | SP persistence; Progress after the morning | Fires on time; next mornings armed after I'M UP |
| **Day A** | Any day, about 75 min | CAP | Alarm, emergency and edges, daytime | — | EM-2…EM-6, DS-5…DS-11, AD-3, AD-5…AD-10, FP-2…FP-6, SP-2…SP-6, LA-2, LA-5…LA-9, BG-1, BG-2, BG-4, BG-6, SM-1, SM-2, SM-3, FS-1, FS-6, WM-2…WM-8, AD-9 | — |
| **N3** | — | CAP | **App not running**: force-quit at bedtime **+** Background App Refresh off (BG-1 night, BG-7) | As N1 | — | Fires; I'M UP works; LOG shows no refresh. If it fails, split the two variables over two nights |
| **N4** | — | CAP | **Reboot at bedtime, don't unlock until the alarm** (BG-3) | As N1; **[RISK] backup** | — | ⓘ Fired before first unlock?; after unlock, no state lost (**S1** if lost) |
| **N5** | — | CAP | **Ringer ON, no Focus** (SM-1 overnight, the worst case for a sound leak) | Watch Silent Mode still on; iPhone in another room | FS-3 if a reminder is pending | Silent all morning; partner not woken |
| **Day B** | Any day, about 90 min | FLAG | Audible fallback + wake-only Emergency | Warn anyone nearby | AF-1…AF-8, **AF-10 last**, SM-4, EM-7…EM-11 (Mac for EM-7/EM-10) | Consent sentence decided (§1.4); CAP reinstalled, `0 audible` |
| **N6** | — | CAP | **Do Not Disturb instead of Sleep Focus + unplugged** (about 30 %, never below 20 %, Low Power Mode on) (FS-2, BG-5) | As N1 otherwise | Overnight drain | Fires; record drain. If it fails, split |
| **N7** | — | CAP | **90-min duration (8 s spacing)**, iPhone two rooms away (WM-9 overnight, AD-10) | As N1; set the duration back afterwards | Watch battery per hour | Fires for the full length if not ended; no gap > 1 min (OBS); next morning armed (720 cap → 1 ahead) |
| **Day C** | Any day with the Mac, about 60 min | CAP | Desk Lock | Mac running WakeLock Desk | DL-1…DL-12, DS-10 | — |
| **N8–N10** | Fri → Mon | CAP | **Weekday/weekend pattern, app opened only to hold I'M UP** (`CL:N13`, FP-2) | Weekday + weekend alarms; open WakeLock last on Friday evening | DL-7 if a Desk session falls on Monday | Sat, Sun and Mon all fire |
| **Day D** | After the Progress / visual checks, about 60 min | CAP | Clock day: **archive the container first** | All real alarms off for the DST simulation | TZ-1…TZ-3, DST-1, DST-2, AD-7, AD-12 (set up here; the reminder arrives that evening), FP-7, AD-11 | Restore automatic time; LIST normal |
| **Last** | — | CAP | Fresh install | Archive; delete; reinstall; restore with Replace Container | UP-6, AD-6a, VISUAL_QA onboarding | — |

**Optional nights** (record-only or when available):
- **ON-1** (FLAG, partner warned): consent granted, Watch confirmation cleared, real morning, don't hold I'M UP for 5 min. Proves the fallback overnight before `audibleFallbackConsent` goes on by default.
- **ON-2** [`CL:N7`]: Watch off the wrist on its charger. The known hole; record what happened. **[RISK]**
- **ON-3** [`CL:N9`]: a Health Sleep-schedule Wake Up alarm 2 min after the WakeLock start.
- **ON-4** [`CL:N12`]: a device on exactly iOS 26.1, if one is available.
- **ON-5** (DST-3): the real fall-back night, Sat 3 → Sun 4 Apr 2027.

**Totals:** 10 core nights (N1–N7 and the N8–N10 weekend block), about two calendar weeks. Five daytime sessions (about 6 h). Visual QA about 2 h (VISUAL_QA.md). Optional nights as wanted.

### 3.2 Release gate for D2 (from D2 §8 item 3, D2 §9 A and `CL:17`)

Keep `UIFlags.direction2Default = true` for release only if **all** of these are ✔ with **no S1 open**:
- B-1, B-2;
- UP-1, UP-2, UP-3;
- AD-1…AD-4, AD-7;
- DS-1…DS-5, DS-9, DS-10, DS-11, DS-12;
- EM-1, EM-4, EM-13;
- FP-1, FP-3;
- BG-1, BG-2, BG-8;
- SM-1;
- AD-9 (E1–E3);
- nights N1, N2, N3, N4 (observed outcome recorded), N5.

Otherwise set `direction2Default = false`, or ship with the Classic ringing screen as the default takeover, and keep D2 behind the per-device switch. `release/v1.0-overnight-pass` stays the hardware-tested fallback.

---

## 4. When to turn each flag on by default

A flag goes on by default only when (a) its tests pass on a device, (b) its open owner decision is made, and (c) any required code change has landed and been re-tested.

| Flag (default) | Device tests that must pass | Decisions / code first | Then |
|---|---|---|---|
| `direction2Default` (ON on the branch) | §3.2 release gate | D2 §10 #7 | Keep ON |
| `D2AlarmSurfaces.useClassicTakeover` (OFF, per device) | DS-11 | — | Stays a per-device fallback; never the default unless the D2 takeover fails DS-1…DS-4 |
| `UIFlags.wakeOnlyEmergency` (OFF) | EM-7, EM-8, EM-9 (including 30 min before, rings on time), EM-10, EM-11, EM-12; DST-3 if it falls in the window (else unit tests); one real morning using "Stop this wake alarm" with tomorrow ringing next day (SW+OBS); EM-13 (bedtime blocking has its own accessible exit) | Owner approves the two-action UI (ALARM_ENGINE_VALIDATION §6). Production call sites move to `emergencyDisarm(scope: engine.emergencyScopePreference)`; "All WakeLock alarms removed. Arming is paused." copy updated for that path; the hour-before rule confirmed | Existing installs keep `.allFuture` (migration pin); new installs get `.currentWakeAlarm` |
| `UIFlags.audibleFallbackConsent` (OFF) | AF-1…AF-8, AF-10; SM-3 and SM-4 with **no system-default sound**; AF-5 result written into the copy; ON-1 recommended | Consent copy v1 approved, with the Silent sentence settled (§1.4); placement approved (onboarding step, alarm Sound settings, after "It didn't"); Desk/Work exclusion confirmed; D2 §10 #1 ("It didn't" clears the confirmation) confirmed; **bump `currentCopyVersion`/`minimumCopyVersion` if the copy changed** | Release builds start offering consent |
| `UIFlags.oneDaySkips` (OFF) | SK-1…SK-6 on SKIP; FP-1 and BG-8 re-run on that build (no regression); unit tests for the filter | ARCHITECTURE §3.2 engine change approved (D2 §10 #8) and merged; "skipped" records in Progress | — |
| `UIFlags.deskMinimise` (OFF) | Desk session minimised → pinned bar on Today; the presence loop still ends the session (DL-5 while minimised); takeover returns on a wake alarm | Two-loop limitation resolved (D2 §11) | — |
| Desk override 3 s (code change, not a flag) | DL-6b | Open decision #3 | Replace DL-6a in this plan |
| `UIFlags.exitOffer`, `paywall` / `SubscriptionStore.isEnabled` (OFF) | Onb#6 sandbox: trial eligibility, charge date, Close → saved disabled, purchase → armed, restore, Ask to Buy | Pricing (DECISIONS #9); 4.10-safe paywall copy (SUBMISSIONS.md §3) | — |
| `UIFlags.focusCommitments`, `creatorWindows` (OFF) | Out of scope for this build: they need the Day engine and **Family Controls (Distribution)** (SUBMISSIONS.md), plus `DEVICE_TESTS.md` DT-01…DT-12 on the PoC | See CREATOR_BROWSER_MILESTONE.md | — |

---

## 5. Not testable on device today (noted so nobody waits for them)

- **"Not verified" readiness (AlarmKit unreadable)** and **failed I'M UP**: there is no hook to provoke them. They are covered by unit tests (`D2CoreTests` mapper). Record them if seen (AD-6b, DS-8).
- **The Watch receiving a given pulse**: never verifiable by WakeLock (finding S4). Always OBS.
- **Repeating skips and rest days**: blocked on the engine change (§1.16).

---

## 6. Results table

One table per build. Copy rows as needed.

| ID | Build (branch @ hash, version (build), Debug/Release, CAP/FLAG) | iOS / watchOS | Date, time | Result (✔ ✘ ◐ ⓘ —) | Software evidence (LOG / LIST / SS names) | Observed on wrist / by ear | Severity if ✘ | Follow-up |
|---|---|---|---|---|---|---|---|---|
| B-1 | feature/d2-ui @ … | | | | | n/a | | |
| UP-2 | | | | | | n/a | | |
| AD-1 | | | | | | | | |
| N1 | | | | | | | | |
| … | | | | | | | | |
