# WakeLock: real-device test checklist (RC and v1.2)

Date: 4 Dec 2026. **Docs only.** No code or branch was changed to write this.

**Sources.** Every test traces to the repo's own docs:
- `origin/design/signature`: QUICKSTART, DEVICE_TEST_PLAN, RC_HANDOVER, RELIABILITY_AUDIT_RC, REGRESSION_REVIEW;
- `origin/feature/v1.2-on-rc`: HOME_V12, V1_2_INTEGRATION, FEATURE_AUDIT, TESTING, DESK_LOCK, BLOCKING.

Original IDs are kept in brackets, e.g. [T7], [P2], [H4], [C13], [DL5], [REG#3].

## 0. Read first

### 0.1 Builds under test

| Short | Branch @ tip | Version (build) | What it has | Compiled? |
|---|---|---|---|---|
| **RC** | `design/signature` @ `d1c941b` | 1.0 (1) | Signature UI, silent 5 s chain, 15 min default (30 optional, 5–30), 2 mornings ahead (1–2), ends with **slide to wake** (+ I'M UP button + VoiceOver action), "Open" on the alert, Readiness, coverage line, Emergency disarm (hold 3 s) | **Never.** 91 unit tests written, none run |
| **v1.2** | `feature/v1.2-on-rc` @ `f246cea` | 1.2 (4) | RC + Integrated Home: sleep dial, target and recommended bedtime, wind-down, bedtime countdown Live Activity, **Hold to end 5 s**, separate bed/wake streaks, Desk Lock / Work Lock + DeskMac, audible/escalation, durations 5–90, blocking (FamilyControls), Health bedtime, Device tests screen | **Never** |
| Fallback | `release/v1.0-overnight-pass` @ `07696b1` | — | Hardware-tested v1.0 | Yes (34 tests) |

**Both RC and v1.2 have never been compiled.** Gate B1 must pass before any test below means anything.

Both builds share the bundle ID `com.wakelock.app74fca0`, so installing one replaces the other. **Recommended order:**
1. B-gate RC.
2. Run the RC tests, including at least 2 nights.
3. Install v1.2 over the RC (that install is test U4).
4. Run the v1.2 tests.

**The phone's current build is uncertain** (AUDIT headline 1). It may be the RC, 1.1 (2) or 1.2 (3) (installed, never launched). U0 records it before anything is installed.

### 0.2 How to record every test

| Field | Values |
|---|---|
| Result | **✔** pass · **✘** fail · **◐** partial / differs from expected · **ⓘ** observation recorded (record-only tests have no pass/fail) · **—** not run (say why) |
| Notes | One line: what you saw, timings (first pulse at hh:mm:ss, gaps), and anything odd |
| Evidence | **SS** = screenshot · **SR** = screen recording · **LOG** = Troubleshooting log excerpt (Settings › About › Troubleshooting log; copy or screenshot the relevant lines) · **DIAG** = "Alarms in iOS" and armed-mornings counts from that log (v1.2 also: Device tests › Alarm budget). File name: `<ID>_<RC|V12>_<yyyymmdd>_<n>.png` |
| Severity if it fails | **S1** release blocker: an alarm doesn't fire, stops early, is audible when it should be silent, the morning can't be ended, emergency fails, schedules are lost, "Armed" is shown when it isn't, Phone is blocked, or a crash while ringing. **S2** major: wrong morning ended or kept, a replenishment gap with no warning, a feature broken with no workaround. **S3** minor: a workaround exists, or the copy is wrong. **S4** cosmetic |
| Branch | **RC** · **v1.2** · **both** |

**Tags:**
- **[FC]**: needs the Family Controls capability build (BLOCKING.md "Turning it on": uncomment `WAKELOCK_APP_ENTITLEMENTS` / `WAKELOCK_MONITOR_ENTITLEMENTS` in `Config/Signing.xcconfig`, paid team, development signing).
- **[HK]**: needs the HealthKit capability (same build).
- **[MAC]**: needs WakeLock Desk running on the Mac.
- **[DBG]**: Debug build only.
- **[XC]**: needs Xcode attached.
- **[NIGHT]**: real overnight.
- **[RISK]**: set a backup alarm (0.3).

### 0.3 Rules that protect you and the results

1. **Watch honesty.** WakeLock can't detect the Watch. For any Watch line, record only what you felt or saw: felt on the wrist yes/no, the time of the first tap, any gap longer than 10 s. Never write "Watch verified"; write "felt on wrist, continuous, 06:00:02–06:14:58".
2. **Backup on risky nights [RISK].** Set an audible Apple Clock alarm **at least 2 min after** the WakeLock start (RELIABILITY U4; the same minute can clash). Record which one woke you.
3. **Never** call an emergency number, and never trigger Emergency SOS (holding side + volume, or pressing the side button 5 times, can auto-call). Emergency tests use an ordinary call to a friend or your own voicemail. Open the Lock Screen emergency dialer only to see that it opens, then back out.
4. **Blocking tests [FC]:** select one harmless app (a game you can live without). Never test deletion with a shield active on your main phone (BL9).
5. Restore what you change: automatic time, time zone, Background App Refresh, Live Activities, permissions.

---

## 1. First night: one-page quick sequence

**Afternoon** (Mac + phone, about 60 min):
1. **B1** Build gate: `git fetch && git checkout design/signature && ./scripts/rc_check.sh device`. Record `swift test` totals and any `error:` lines.
2. **U0** Screenshot the currently installed version, alarms list, Readiness and DIAG *before* installing.
3. **U1/U3** Install over it. Check the banner, alarms kept, "Locked in", DIAG.
4. **D1** Quick test: silent; the Watch taps continuously (record what you felt); the **Open** button is on the alert.
5. **D2** One-off alarm at now + 3 min:
   - Stop on the Watch twice → it keeps coming;
   - end on the iPhone (RC: slide; v1.2: hold 5 s) → stops within 5 s;
   - tomorrow still "Locked in".
6. **D8** Repeat. While it rings: ⚙︎ → Emergency disarm → hold 3 s → Paused → **Resume arming** → armed again.
7. **D6** Open button on the iPhone lock screen and on the Watch: the next pulse comes ≤ 5 s later, and the app isn't stuck on "ringing".

**Evening** (10 min, before 9 pm):
1. Set tomorrow's real alarm. SS Home ("Locked in", "Armed through …"), Readiness, and DIAG (RC 15 min: 360 alarms in iOS for 2 mornings).
2. Watch: on the wrist, charged, Silent Mode on, Prominent Haptic on. iPhone: Silent mode on, Sleep Focus on, Low Power Mode on, plugged in, **in another room**, locked.
3. **[RISK] Backup** Clock alarm at WakeLock start + 2 min (first night of a never-compiled build).
4. Don't open WakeLock again tonight.

**Morning:**
1. Note the time you first felt the Watch, whether it was continuous, and whether a partner woke. Walk to the phone and end it there.
2. SS "You're up" plus Readiness (next 2 mornings armed) and DIAG. Note whether the backup alarm ever played.
3. **Don't open WakeLock until tomorrow's alarm** (N2: replenishment without the app).

**v1.2 first night adds:**
- Before the evening: set the target (8 h) on Home and check the recommended bedtime (S1).
- Leave wind-down on (30 min). Open the app once more than 4 h before bedtime, then not again (LA3: scheduled start).
- At wind-down: note whether the Live Activity appeared by itself. At bedtime: "Bedtime · Lights out".
- In the morning: tap the alarm Live Activity (D7), then **Hold to end 5 s**.

---

## 2. Build gate (B)

| ID | Br | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|---|
| B1 | both | Mac with Xcode 26.1+; iPhone on iOS 26.1+, unlocked, trusted; Watch paired | RC: `./scripts/rc_check.sh device`. v1.2: `./scripts/rc_check.sh` then `./scripts/rc_check.sh device` | `swift test` passes (RC: 91 written; v1.2 more, incl. `HomeV12Tests`, `V12IntegrationTests`, `EngineRulesTests`). Device build with 0 errors. v1.2 target list shows WakeLock, WakeLockWidget, WakeLockActivityMonitor; DeskMac builds unsigned | Test totals; every `error:`/`warning:` line; Xcode version; iOS/watchOS versions | S1 |
| B2 | both | B1 done | Note the known uncertain-compile spots if they fail (RC_HANDOVER §5; RELIABILITY §7; HOME_V12 §7) | Fixes are compile-only, with no behaviour change | List each fix and its file:line | S2 |
| B3 | v1.2 | B1 | Free-team build first: leave the `WAKELOCK_*_ENTITLEMENTS` variables empty | Installs. Blocking and Health show "Needs build" | SS Settings › Distraction blocking | S2 |
| B4 | v1.2 [FC][HK] | Paid team signed in to Xcode | Capability build (BLOCKING.md steps 1–4) | Installs. Screen Time access prompt works with Face ID | SS | S2 |
| B5 | v1.2 [DBG] | — | Debug build for L1 | Device tests shows "Probe AlarmKit limit" (DEBUG only) | SS | S3 |
| B6 | v1.2 | Release config | Open Settings › Advanced › Device tests | **Record whether it is visible in Release** (AUDIT headline 6: not `#if DEBUG`; the RC promised "no developer UI") | SS | S3 (App Review risk) |

---

## 3. Install and upgrade, keeping data (U)

| ID | Br | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|---|
| U0 | both | Before any install | Record the installed version and build (app About, or iOS Settings › General › iPhone Storage › WakeLock). SS the alarms, Readiness and DIAG | A baseline exists | Version (build); SS ×3 | — |
| U1 | RC | Existing build with a daily alarm armed; Settings never opened [REG must-pass 1] | Install the RC **without launching**: Xcode › Product › Build, then `xcrun devicectl device install app --device <UDID> <path>/WakeLock.app`. Let the next morning ring | It rings silently. Then launch and read LOG: note the sequence length and any unexpected "cancelled N". QUICKSTART expects 30 min / 3 mornings → 15 min / 2 with a banner. REGRESSION #1/#2 flagged a *silent* 30 → 15 change | Real length of the morning (first to last pulse); LOG | S1 if it doesn't ring or rings loud; S2 if the length changed with no banner |
| U2 | RC | Previous build had a non-default sound (v1.0 picker: noise/dither) and a morning ~10 min out [REG must-pass 2] | Update to the RC without launching. Let it ring with the ringer **on** and no Focus | The pulses are **silent** on iPhone and Watch. After launch, LOG shows "Re-arm: cleared N" | SR of the first pulses (audio); LOG | **S1** if audible |
| U3 | both | U1 done | Launch | Banner "Mornings now last 15 minutes…" once (only if legacy defaults). Alarms, labels and days kept. Tomorrow "Locked in". DIAG count matches the morning × pulses. No re-arm storm when nothing changed | SS Home, banner, DIAG | S1 if alarms are lost; S2 otherwise |
| U4 | v1.2 | RC installed and tested; tomorrow armed [C0] | Install v1.2 over the RC; launch | Alarms kept and shown as **Wake · iPhone**. 15 min is kept. "Armed through …" unchanged. DIAG "Alarms in iOS" unchanged (keys unchanged → no re-arm). No arming spinner | SS before/after; DIAG before/after | S1 if lost or not ringing |
| U5 | v1.2 | 1.1 (2) or 1.2 (3) data with a Desk Lock schedule (if one exists) | Install v1.2 over it | The Desk schedule shows **Work Lock · Mac**. Pairing survives (Keychain) | SS editor + Settings › Desk Lock | S2 |
| U6 | v1.2 | U4 done | On the **first real morning after the upgrade**, end it with Hold to end | Only that morning ends; the next stays armed (V1_2 §9: legacy unscoped dismissal windows) | Readiness after the end | S2 |
| U7 | both | Optional rehearsal of the fallback | Note how you'd reinstall `release/v1.0-overnight-pass`. **Only if a build is unusable**, install it and check that schedules decode | Schedules present. Record anything that didn't survive | SS | — |
| U8 | both | — | Replay the introduction (Settings › About › Show introduction) **within 1 h of a real morning**; run its test and end it [REG must-pass 11] | The real morning stays armed | Readiness | S2 |

---

## 4. Dismissal and ending (D)

Setup for every D test: Watch on the wrist with Silent Mode on; iPhone on silent. RC Quick test is in Settings › Test alarm (about 1 min, 12 pulses from +15 s). v1.2 Quick test is in Settings › Advanced › Device tests › Quick test (also Readiness › Test alarm).

| ID | Br | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|---|
| D1 | both | — | Quick test [QUICKSTART 2.1, D1] | 12 pulses 5 s apart, **no sound**, haptics. Alert title RC "WakeLock · open WakeLock and slide to end"; v1.2 "… hold to end". "Open" button present | Watch felt (ⓘ); SS alert | S1 if audible or nothing fires |
| D2 | both | One-off at now + 3 min [T8] | When it rings: Stop on the Watch ×2, Stop on the iPhone lock screen ×1, then end it (RC slide; v1.2 hold 5 s) | Each Stop ends one pulse; the next comes ≤ 5 s later. The end silences everything within 5 s. Readiness: tomorrow still armed, same count | Times; SS Readiness | S1 |
| D3 | v1.2 | Ringing [H2] | (1) Hold 2 s and release. (2) Hold, slide the finger off the pill, keep holding. (3) Hold 5 s | (1) The fill resets and pulses continue. (2) It doesn't end early and keeps counting. (3) Success haptic, "You're up", ended, next morning locked in | SR | S1 if (1) ends it |
| D4 | v1.2 | Ringing | Look for any single-tap I'M UP, double-tap or slide | **None exist** (HOME_V12 §3: removed so nothing bypasses the hold) | SS | S2 |
| D4r | RC | Ringing | Partial slide and release; full slide; double-tap on the slide track; the I'M UP text button | A partial slide springs back with no end; a full slide ends; ⓘ record whether the double-tap and the I'M UP text button end it (RC design: yes; v1.2 removed both) | SR | S1 if a partial slide ends |
| D5 | both | VoiceOver on; ringing [H7] | RC: the slide's VoiceOver action. v1.2: the "End morning" action | v1.2: confirmation "End this morning?"; Cancel keeps it ringing; confirm ends it. RC: record the behaviour | SR with VO audio | S2 |
| D6 | both | Ringing [REG must-pass 3, QUICKSTART 2.4] | Tap **Open** on: iPhone lock screen, unlocked banner, Watch. Repeat in Sleep Focus | The app opens after unlock; only that alert stops; the next pulse comes ≤ 5 s later; only slide/hold ends the morning; Home isn't stuck "ringing" after the end; LOG "stopped #n" | LOG; SS Home after the end | S2 (S1 if stuck alerting blocks later pulses) |
| D7 | v1.2 | Quick test, phone locked; repeat with Settings open in WakeLock before locking [H1] | Tap the alarm Live Activity **body** (not its buttons) | Opens the ringing Home with nothing covering it: Last night card + hold pill. Stop and Open unchanged | SS | S2 |
| D7r | RC | Same | Tap the Live Activity body | ⓘ record what opens (RC has no `widgetURL`) | SS | — |
| D8 | both | Ringing [T7, QUICKSTART 2.3] | ⚙︎ → Emergency disarm → hold 3 s | Pulses stop within about 5 s; nothing more for 2 min; Home "Paused"; DIAG 0 alarms in iOS. Then **Resume arming** → re-armed; tomorrow "Locked in" | SS Paused, DIAG, SS after Resume | **S1** |
| D9 | both | A one-off 30–50 min ahead | Use the end control in the hour before ("End early?") | The confirmation appears; after confirming, that morning never rings; the next morning stays armed | Readiness | S2 |
| D10 | both | One-offs at now + 3 and now + 40 min [P1a] | When the first rings, end it, then press the end control 3× quickly | The first ends. The +40 alarm stays armed (Readiness). LOG "pressed again … ignored" | LOG | S2 |
| D11 | both | [P1b] | Start the Quick test and end it within 2 s | No test pulse fires afterwards | Note | S2 |
| D12 | both | [REG must-pass 6] | (a) One-offs (or today's days) at T and T + 10 min: they merge. (b) Two schedules far apart, e.g. 06:00 + 14:00 daily | (a) One end ends the whole merged morning; tomorrow stays armed. (b) Record how many mornings are armed ahead (RC_HANDOVER §10.3: two alarms a day may arm only 1 day ahead); the coverage line shows the gap | DIAG; SS coverage | S2 |
| D13 | both | [REG must-pass 7] | (a) At 00:05 create "23:50 daily". (b) Let a 23:50 one-off cross midnight; open the app at 00:05 | (a) It does **not** start pulsing. (b) No duplicates; the end works | LOG | S2 |
| D14 | both | Ringing [REG must-pass 8] | Change Vibration (duration) mid-morning, then end | All pulses stop; no straggler copy | LOG | S2 |
| D15 | both | Watch on the wrist, untouched [REG must-pass 4] | Let 15 min (180 pulses) run; on another day 30 min (360) | ⓘ Feels continuous? Any gap > 10 s? Stop on the Watch never ended the morning | Notes per minute if there are gaps | S1 if Stop ends it |
| D16 | both | iPhone unlocked and in use [P6] | Quick test while using the phone | ⓘ Expected: alerts on the iPhone (a single short vibration reported); record whether the Watch also taps | Note | — |
| D17 | both | A Clock alarm with sound in the same minute as a one-off, 3 min ahead; phone locked; Watch on [P2, R3, D9] | Stop the Clock alarm with the side button; wait | ⓘ Record which alert shows. **Fail** if WakeLock pulses stop for > 30 s, or LOG shows WakeLock "alerting with no sound" blocking later pulses | LOG; timings | S2 (S1 if pulses stop for good) |
| D18 | v1.2 | Work Lock (iPhone end) session [L7, H7] | Let it ring | Pill reads **I'M HERE**; the "Desk Lock · label" eyebrow for desk sessions; no hold pill for a Mac-only session | SS | S3 |
| D19 | both | Ringing | Press the iPhone **side button** once (AlarmKit FAQ Q8) | The current alert is dismissed; the next pulse comes ≤ 5 s later; the morning continues | Note | S1 if it ends the morning |

---

## 5. Replenishment, durations and the alarm budget (R)

| ID | Br | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|---|
| R1 | both | One daily alarm, defaults | Open Readiness and DIAG | RC: 15 min × 5 s = 180 pulses, **2 mornings** → 360 in iOS. v1.2: the same by default ("2 mornings (chosen 2)"). Coverage "Armed through …" | SS Readiness, DIAG | S1 if "Armed" is shown while DIAG disagrees |
| R2 | both | After a real morning's end | Readiness again | The horizon rolls: the next 2 **occurrences** are armed; "Armed through" advances by one occurrence | SS before/after | S1 |
| R3 | v1.2 | — | Set the duration to 15, 30, 60, 90 in turn (Settings › Vibration). Read the effective spacing and the mornings, and Device tests › Alarm budget | 15 → 5 s, 180 pulses, mornings min(chosen, 4). 30 → 5 s, 360, 2. **60 → 5 s, 720, 1.** **90 → 8 s ("widened from 5 s"), 675, 1.** "N mornings (chosen M)". DIAG ≤ 720 | SS per duration | S2 |
| R3r | RC | — | Durations available | Only 5–30; 30 → 360 × 2 = 720 in iOS | SS | S3 |
| R4 | v1.2 | 90 min one-off 3 min ahead | Watch the first 10 pulses, then end | Spacing about 8 s | Timestamps (LOG) | S2 |
| R5 | both | Weekday-only alarm | End on Friday; Readiness | Mon and Tue are armed ("mornings" = occurrences, not days) | SS | S3 |
| R6 | both | Two schedules on different days, both at 30 min [P7] | DIAG | 720 in iOS; no `maximumLimitReached` in LOG | LOG | S2 |
| R7 | v1.2 [DBG] | No sequence in the next 2 h [L1] | Device tests › Probe AlarmKit limit; repeat once | LOG "LIMIT PROBE result: N", stable across runs; everything cancelled and re-armed normally afterwards (DIAG back to normal) | N ×2; DIAG after | S2 if it doesn't clean up |
| R8 | v1.2 | Watch on the wrist [L2] | 60 min at 5 s (720) starting in 3 min; another day 90 min (675 at 8 s); optionally the L1 limit in debug | ⓘ Every pulse taps? Delay vs iPhone? Watch battery drain per hour? Stop never ends the morning | Missed taps, delay, battery % | S1 if pulses drop for > 1 min |
| R9 | v1.2 | — | If L1 < 720: confirm the learned limit (Device tests › Alarm budget) and that the next morning is still fully armed | Degrades to fewer mornings, never a partial next morning; the learned value expires after 24 h | DIAG | S2 |

---

## 6. Background execution and the not-armed reminder (BG)

| ID | Br | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|---|
| BG1 | both [XC] | App in background, phone locked, attached to the Xcode debugger | Pause and run `e -l objc -- (void)[[BGTaskScheduler sharedScheduler] _simulateLaunchForTaskWithIdentifier:@"wakelock.refresh"]`, then resume | LOG shows a refresh pass; Readiness shows the next morning fully armed | LOG | S2 |
| BG2 | both | [REG must-pass 5] Legacy settings + legacy sound, app killed, phone locked | Simulate BG1 | The next morning is **fully** armed after the pass (no background re-key storm) | DIAG | S1 if partial |
| BG3 | both | Mornings ahead = 1; daily alarm; Notifications allowed | Let morning 1 **run out** (don't end it) and don't open WakeLock | A silent "not armed" notification about **10 h before morning 2**. During Sleep Focus it is held and shows when Focus ends (RELIABILITY §4). Opening from it arms morning 2 | Arrival time; SS notification | S2 (D10 never device-tested) |
| BG4 | both | Background App Refresh off for WakeLock | Repeat BG3 conditions; check LOG over the day | No refresh entries; the reminder (if scheduled earlier) still arrives; opening the app arms | LOG | S3 |
| BG5 | both | Low Power Mode on | Note LOG entries | The LPM change is logged; refresh pauses; alarms fire (T5) | LOG | S2 if alarms don't fire |
| BG6 | both | Force-quit WakeLock | Next day, LOG | No background top-ups until the next launch (documented U2); armed mornings still fire | LOG | S3 |
| BG7 | both | Readiness › coverage | With a gap provoked (BG3), read Home | "Open WakeLock before {time} to keep it going" (U1) | SS | S2 if missing |

---

## 7. Overnight reliability (N)

One variable per night. Each night is **[NIGHT]**. Every night, record:
- the alarm time;
- the first tap felt (ⓘ);
- continuity: whether you were woken, gaps;
- the end time and method;
- partner woken yes/no;
- battery % for iPhone and Watch, evening and morning;
- SS Readiness after the end.

| ID | Br | Conditions | Expected | Sev |
|---|---|---|---|---|
| N1 | both | Baseline: Sleep Focus on, LPM on, Silent mode on, iPhone locked, charging, **in another room**; Watch on the wrist (Silent Mode, Prominent Haptic); app not opened in the evening [T1/T5, QUICKSTART N1]. [RISK] backup on the first night | The Watch wakes you, no sound, partner not woken, continuous until the end, the end works, the next 2 mornings armed | S1 |
| N2 | both | After N1's end, **don't open WakeLock** until N2's alarm [T9] | It fires on time (armed 2 ahead by N1's end) | S1 |
| N3 | both | Force-quit WakeLock at bedtime | It fires; the end works | S1 |
| N4 | both | Background App Refresh **off** for WakeLock (after a normal N1-style evening) | It fires; record whether the next mornings are armed after the end | S1 |
| N5 | both [RISK] | Restart the iPhone at bedtime and **don't unlock it** until the alarm [R1, T3, C12] | ⓘ Did it fire before the first unlock? After unlocking: the end works; LOG shows a normal load or "saved state read late", no "no schedules" wipe | S1 if state is lost; ⓘ for firing |
| N6 | both | Start the night at about 30% **unplugged** with LPM on (never below 20%) | It fires; record the overnight drain | S2 |
| N7 | both [RISK] | Watch **off the wrist on its charger** | ⓘ Expected (accepted risk): silent pulses go to the iPhone in another room and don't wake you. Record exactly what happened | — (known hole) |
| N8 | both | **Do Not Disturb** instead of Sleep Focus [D5] | Same as N1 | S1 |
| N9 | both | A Health Sleep-schedule Wake Up alarm **2 min after** the WakeLock start, Watch in Silent Mode [RELIABILITY §6 night] | ⓘ Does the Sleep alarm interrupt the pulses, and do they resume? | S2 if the pulses stop for good |
| N10 | v1.2 | 60 or 90 min duration overnight | Fires for the full length (R8 notes); next morning armed after the end (720 cap → 1 ahead) | S1 |
| N11 | v1.2 [FC][HK] | Full evening: target 8 h, wind-down 30 min, countdown on, Block at bedtime (one harmless app), Health on | Wind-down notification; Live Activity at wind-down (LA3); "Lights out" at bedtime (LA4); shield at bedtime (BL2); alarm; next morning "Last night" from Health (S5) | per sub-test |
| N12 | both | A device on **exactly iOS 26.1** if available [REG must-pass 12] | As N1 | S1 |
| N13 | both | Weekday/weekend pattern over a weekend, app not opened Fri–Mon except to end | Monday fires (R5) | S1 |

---

## 8. Watch and device conditions, daytime (W)

All Watch rows are **ⓘ record-only**; never claim Watch delivery is verified.

| ID | Br | Steps | Record |
|---|---|---|---|
| W1 | both | Watch in **Airplane Mode** at alarm time, then off again [T4, R4] | Where it vibrated; whether the Watch resumed after reconnecting and how fast |
| W2 | both | Watch off the wrist on a table (wrist detection on) | Watch taps? iPhone? |
| W3 | both | Watch on its charger | Same |
| W4 | both | Watch powered off | Expected: iPhone only |
| W5 | both | Mirroring settings [P3]: in the Watch app, turn off mirroring of iPhone alerts; separately Clock › Push Alerts from iPhone; Quick test each | **Which setting stops the pulses.** This fixes the U3 onboarding copy |
| W6 | both | Watch Silent Mode off; then on. Prominent Haptic off; then on | Any sound on the Watch? Haptic strength |
| W7 | both | iPhone in Airplane Mode with Bluetooth back on (no internet) [D8] | Watch still taps |
| W8 | both | iPhone 2 rooms away, locked, 3 min one-off [T3] | Watch taps |

---

## 9. Sleep Focus interaction (F)

| ID | Br | Steps | Expected | Sev |
|---|---|---|---|---|
| F1 | both | Sleep Focus on; Quick test and a one-off | Alarms break through on the iPhone and the Watch ([DOC Q5]) | S1 |
| F2 | both | BG3 during Sleep Focus | The reminder is held until Focus ends; ⓘ record when it showed | S3 |
| F3 | v1.2 | Wind-down notification with Sleep Focus scheduled to start before it | ⓘ Delivered, or held? This decides whether wind-down should precede Sleep Focus | S3 |
| F4 | v1.2 | Bedtime Live Activity on the Sleep Focus (dimmed) Lock Screen | ⓘ Visible? Readable? | S3 |
| F5 | v1.2 | Settings › Sleep › Sleep Focus | Guidance only. No claim that WakeLock turns Focus on (no API exists) | S3 |

---

## 10. Desk Lock (DL), v1.2 only, [MAC]

Mac setup: WakeLock Desk is running from /Applications; allow Local Network when macOS asks (System Settings › Privacy & Security › Local Network).

| ID | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|
| DL1 | Mac app running | Mac menu › Pair iPhone… → iPhone Settings › Desk Lock › Pair a Mac (or the Camera app); allow Local Network and Camera | "Paired with …"; the Mac is listed; "Check Mac connection" = reachable or at desk | SS | S2 |
| DL2 | Paired | Settings › Desk Lock › Run Desk Lock Test (36 pulses); lock the phone; Stop on the Watch and the lock screen; open WakeLock; enter a **wrong** code, then the correct code | Title "Desk Lock n/36 · scan your Mac to end"; Stop doesn't end it; no I'M UP/hold for the desk session (scan instead); the wrong code is rejected and it keeps ringing; the right code → "You're at your desk", silence; other mornings' DIAG unchanged | SS; DIAG | S1 |
| DL3 | — | One-off "Desk test" in 3 min, Ends with Desk Lock; open the app near the Mac briefly | Hero "Desk Lock · Desk test", armed; at start the Mac code window **opens by itself** and shows the name [C15]; scan ends it; other alarms stay armed | SS Mac + iPhone | S2 |
| DL4 | During DL2 | Scan the Mac QR with the iPhone **Camera app** | WakeLock opens and ends the session | Note | S3 |
| DL5 | Same Wi-Fi | Desk test with WakeLock open; don't touch the Mac → then move the mouse, or "I'm at my desk"; repeat with the Mac **locked**; repeat with it **asleep** | "Waiting for you · no recent activity", then ends within about 3 s. Locked: doesn't end until unlocked and used. Asleep: no answer until woken | Timings | S2 |
| DL6 | Using the Mac | Tap **At desk** on the iPhone lock screen, then the Watch (experimental) | ⓘ Ended? LOG `deskIntent ran`? Either result is useful | LOG | — |
| DL7 | Mac off or away | Emergency override: hold 5 s | Ends; logged as an override; the calendar day is orange [C10]; the streak resets | SS attendance | S1 if it can't end |
| DL8 | After a real session | Settings › Desk Lock › Attendance | "At desk in N min" + method; the streak updates; tests not counted | SS | S3 |
| DL9 | — | Mac › Launch at login on; log out and back in | The icon returns | SS | S3 |
| DL10 | — | DL2 with Sleep Focus on, then with phone Wi-Fi off | Typing the code works offline; only automatic end needs Wi-Fi | Note | S2 |
| DL11 | Mac **asleep** at the session start | Let the session start; wake the Mac | The code window appears or is reachable after waking; the code works | Note | S2 |
| DL12 | Mac **shut down** | Session starts | Only the code-less path is override; ⓘ record the message shown | SS | S2 |
| DL13 | iPhone on **cellular** or a different Wi-Fi | Desk test | Wi-Fi presence fails gracefully; typing the code works | SS | S2 |
| DL14 | — | Let a Desk session **run out** with no proof | Recorded **missed**; streak per rules; the next session stays armed | SS attendance | S2 |
| DL15 | — | Device tests › Overlap test (wake + Desk) [C1] | Stop on the Watch: both continue. End the wake only (hold): the Desk alarms keep coming. The Mac code ends the rest | SR | **S1** if the wake end silences Desk |
| DL16 | — | Wake in 3 min (iPhone) + Work Lock "Deep work" in 5 min (Mac) [C3] | The wake end doesn't affect the work session; the work session ends only with the Mac code | Note | S1 |
| DL17 | DL16 ringing [C4] | Open the work session in the editor; try to change Type/End on/Alarm, turn it off, delete it | Fields greyed out with the lock note; off/delete don't stop the alarms | SR | S1 |
| DL18 | During a session | Open a pairing link | Refused mid-session; outside a session it needs in-app confirmation | SS | S2 |
| DL19 | — | 5 wrong codes | Lockout | SS | S2 |
| DL20 | iOS Local Network **denied** | Desk test | The code/QR still works; ⓘ record the UI message | SS | S3 |

---

## 11. Live Activities (LA)

| ID | Br | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|---|
| LA1 | both | Ringing, phone locked | Look at the Lock Screen and the Dynamic Island (if the model has one) | The alarm presentation shows the title (RC "…slide to end"; v1.2 "…hold to end"), Open; the compact trailing iPhone glyph | SS; device model | S3 |
| LA2 | v1.2 | Bedtime about 1 h away (alarm = now + 9 h with an 8 h target); open the app, lock [H3] | — | "BED IN 0:59:…" on the Lock Screen; compact moon + timer in the Island; minimal and expanded layouts; tapping opens Home (`wakelock://home`) | SS ×3 | S2 |
| LA3 | v1.2 | Bedtime about 5 h away, wind-down 30 min; open once, then never [H4] | Wait for wind-down | The system "Wind down" alert, and the countdown appears **without opening the app**. LOG "scheduled". If not: the wind-down notification → tap → countdown starts (fallback) | SS; LOG | S3 (fallback exists) |
| LA4 | v1.2 | LA2 running | Wait for bedtime | It turns stale: "Bedtime · Lights out", no red | SS | S3 |
| LA5 | v1.2 | Bedtime LA + ringing alarm (or another app's LA) | — | The alarm wins the Dynamic Island (`relevanceScore`); the bedtime LA ends when a morning rings | SS | S3 |
| LA6 | v1.2 | Target **under 8 h**; don't open the app after bedtime [H3 limitation] | At wake | ⓘ Does a stale countdown linger near wake? Opening the app ends it. 8 h active cap + up to 4 h on the Lock Screen | SS | S3 |
| LA7 | v1.2 | iOS Settings › WakeLock › Live Activities off | Open the Reminders sheet | It says the countdown is off in iOS; the notification still comes | SS | S3 |
| LA8 | v1.2 | Countdown toggle off (Settings › Sleep or Reminders) | — | No LA | Note | S3 |
| LA9 | v1.2 | LA running | Change bedtime; change wake; disable the alarm | The old LA is replaced (no duplicates) or ended when no wake-up is due | SS | S3 |

---

## 12. Sleep, Health, streaks (S), v1.2 only

| ID | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|
| S1 | — | Wake **4:45**, target 8 h | Recommended bedtime **8:45 pm** on the dial and chip ("Bed 8:45 pm · 8 h"). Also: 6:30 with 7 h 45 → 10:45 pm; wake 0:30 with 8 h → 4:30 pm the evening before (V1_2 §5a) | SS ×3 | S2 |
| S2 | — | [H6] Drag the moon in recommended mode; "Set my own bedtime" and drag; drag beyond 10 h; editor both handles + Reset; 24-hour time | Target in 15-min steps; own bedtime in 5-min steps; > 10 h springs back with a banner; out of range can't be saved; times follow 12/24 h | SR | S3 |
| S3 | Notifications allowed [C7] | Reminders sheet: offset 45; separately the legacy Settings wind-down screen (5–90, two reminders); bedtime about 35 min away | Quiet notifications at the offset(s) and at bedtime. ⓘ **Record which option set actually schedules and whether the two conflict** (AUDIT row 13: two inconsistent sets) | SS notifications | S3 |
| S4 | — | Edge cases: Work Lock earlier than the wake-up; no wake-up tomorrow; past bedtime; a later alarm the same morning; Health off | Tonight ignores Work Lock; dashed dial "Set an alarm"; "IF YOU SLEEP NOW …", no red; hollow ring; "Not verified" copy | SS ×5 | S3 |
| S5 | [HK] Health on, Watch sleep tracking on [C14, H5] | Sleep a night; then a night with Health off | With Health: "Asleep by …" in the Last night card and After I'M UP; kept if asleep or in bed by bedtime + 15 min. Without: "Not verified" after 8 h; **the bed streak is unchanged** | SS | S2 |
| S6 | — | [C8–C11] Sleep record (streak card → Sleep record) | Separate bed and wake streaks; month calendar with moon/sun dots; Both/Bedtime/Wake filter; kept/missed/overridden counts; average time; tests not counted; an override (orange) resets; a missed one-off (5 min, ignored) shows red | SS | S3 |
| S7 | Opportunistic DST night (Sydney: clocks go back Sun **4 Apr 2027**, 03:00 → 02:00; TESTING.md says 5 Apr; check the date for your zone) | Normal alarm that night | Bedtime stays a clock time; the alarm rings once at the clock time; the night is 1 h longer; no duplicate pulses | DIAG | S1 if it rings twice or not at all |
| S8 | Upgraded data | A legacy bedtime of exactly wake − 8 h | Shown as Recommended. A wake-up without a bedtime gets one only if wind-down was on | SS | S3 |

---

## 13. Distraction blocking (BL), v1.2 only, [FC]

| ID | Preconditions | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|
| BL1 | B4 | Settings › Distraction blocking › Allow Screen Time access; pick **one harmless app**; Block at bedtime on; bedtime 5 min ahead | Authorised with Face ID | SS | S2 |
| BL2 | BL1 [C13.1–2] | **Force-quit WakeLock**; wait for bedtime | The app shows the Screen Time shield; **Phone works** (make a normal call); Messages not blocked unless selected; WakeLock itself not shielded | SS shield | **S1** if Phone is blocked; S2 if there's no shield |
| BL3 | BL2 | Wait for wake time | The shield lifts | Note | S2 |
| BL4 | Shield on [C13.3] | Settings › Distraction blocking › Emergency unlock, hold 3 s | Lifts until wake; bedtime recorded **overridden** | SS record | S1 if it can't lift |
| BL5 | Shield on [C13.4, B5] | Restart the phone during the window | ⓘ Still shielded after the restart? Opening the app re-syncs | Note | S2 |
| BL6 | Shield on [C13.5, B6] | Revoke Screen Time access for WakeLock in Settings | ⓘ What happens to the shield; the app detects it on the next foreground (LOG) | LOG | S2 |
| BL7 | Window active, shield missing (e.g. after BL5) | Open WakeLock | The app re-applies the shield (fallback for extension misfires) | Note | S2 |
| BL8 | Shield on | Open the blocked app's website in Safari | ⓘ Expected **not** blocked (no web domains today). Informs LOCK IN | SS | — |
| BL9 | **Spare device only** | Delete WakeLock with a shield active | ⓘ Reported: shields can persist after uninstall (BLOCKING F5). Record and recover (reinstall → authorise → clear) | Note | S1 if unrecoverable |
| BL10 | Two wake-ups with overlapping bedtime windows | Let one window end | The extension keeps the shield while another window is active | Note | S2 |
| BL11 | — | Edit the bedtime | Activities updated; old windows stopped (no shield at the old time) | Note | S2 |

---

## 14. Failure recovery (FR)

| ID | Br | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|
| FR1 | both | Tomorrow armed → iOS Settings › Apps › WakeLock › **Alarms off** → return to the app → then **on** [R5, P4, D10, REG 10] | Off: Home "Won't pulse: Alarms are off", **never "Ready"**; Readiness shows no verified morning; a reminder is pending (LOG "permission changed"); ⓘ **record whether pending alarms are removed** (decides the support wording). On: the next foreground re-arms by itself | SS ×2; DIAG | S1 if it shows Ready while off |
| FR2 | both | Notifications **denied** | Arming still works (AlarmKit is separate); ⓘ record what the app says about reminders / wind-down | SS | S3 |
| FR3 | both | Arm tomorrow → change the time zone 2 h east **without opening** → wait → open [P5] | LOG "time zone changed" (if woken) or a reconcile on open; Readiness at the new local time, fully armed, no duplicates (≤ 720); copy U5 present | LOG; DIAG | S2 |
| FR4 | both | Armed one-off 10 min ahead → set the clock manually +1 h, then back; then automatic again | ⓘ Re-planned on the significant-time change? A passed `.fixed` alarm may not ring after the clock goes back (thread 812784) | LOG | S3 |
| FR5 | both [XC] | While a Quick test or one-off is **ringing**, install a new build from Xcode | Pulses continue during and after the install; after launch the end works; no duplicate copies; DIAG sane | LOG; DIAG | S1 if the morning can't be ended |
| FR6 | both | Spare device optional: storage nearly full | ⓘ Armed alarms still fire; record any save errors in LOG | LOG | S2 |
| FR7 | both | Opportunistic: an iOS point update with alarms armed (the update restarts the phone) | After the update and unlock: Readiness armed; nothing lost | SS | S1 |
| FR8 | both | Reboot, don't unlock; change the time zone or wait for BG; then unlock [REG 9] | All mornings intact | DIAG | S1 |
| FR9 | both | Optional: lock WakeLock with Face ID / hide it (iOS feature) → Quick test | ⓘ [DOC Q3] alarms fail silently; confirm the U3 warning copy is accurate. Undo afterwards | Note | — |
| FR10 | both | Low Power Mode on → Quick test [T5] | Fires normally | Note | S1 |
| FR11 | both | End of the programme, optional: delete the app | ⓘ Are pending alarms removed (Diagnostics unavailable; observe whether anything fires)? | Note | — |

---

## 15. Emergency access and calls (E)

| ID | Br | Steps | Expected | Record | Sev |
|---|---|---|---|---|---|
| E1 | both | During a ringing sequence, have someone **call you** | You can see and answer the call; ⓘ record whether pulses present over or interrupt the call, and whether the call audio works | Note | **S1** if the call can't be answered |
| E2 | both | During ringing, **make an ordinary call** (voicemail or a friend) | The call connects; ⓘ record pulse behaviour during the call | Note | S1 |
| E3 | both | During ringing, on the Lock Screen open **Emergency** (the dialer) and back out **without dialing** | The emergency dialer opens | Note | S1 |
| E4 | v1.2 [FC] | During a blocking window, open Phone | Phone works | Note | S1 |
| E5 | both | Count the taps from the ringing screen to Emergency disarm | RC/v1.2: ⚙︎ → Emergency disarm (2 taps) + hold 3 s; ⓘ also note the "Emergency disarm" link that appears after a failed end | Taps | S2 if > 2 |
| E6 | both | After D8, check every surface for the paused state | Home "Paused"; Readiness; ⓘ does any notification warn that tomorrow won't ring? (today: the reminder is removed on disarm) | SS | S2 |
| E7 | both | Look for an Emergency App Shortcut | **Not built** (RC_HANDOVER "Not done"). Record — so nobody assumes it exists | Note | — |

---

## 16. Regression list (FEATURE_AUDIT §6) → tests

These behaviours must stay identical on v1.2, and the RC must already show them. "Unit" means `swift test` in B1. Device behaviours are re-run here.

| # | Behaviour | Unit (B1) | Device test(s) |
|---|---|---|---|
| RG1 | 5 s silent pulses; count per duration; spacing widens only above the cap | Planner / V12 tests | D1, R3, R4 |
| RG2 | Silent unless opted in; escalation timing; never AlarmKit's default sound | CommitmentTests, EngineRulesTests | D1, U2, RG2a, RG2b |
| RG2a | v1.2: Device tests › Escalation test: silent 1 min, then the three-pip tone; ringer switch both ways; ⓘ Watch sound? [C2] | — | **S1** if the loud system sound plays |
| RG2b | v1.2: editor Audible/Escalate shows a "Play sound?"/"Escalate to sound?" alert; "Keep silent" keeps it silent [C5] | — | S2 |
| RG3 | Stop ends one pulse only; Open stops only its alert | **none (device only)** | D2, D6, D15, D19 |
| RG4 | The end ends only this morning (and only iPhone sequences) and keeps the next | ReconcilerTests, V12, CommitmentTests | D2, D3, D10, U6, DL15, DL16 |
| RG5 | Repeat-press guard; arming race | Reconciler tests | D10, D11 |
| RG6 | A dismissed morning is never re-armed; windows survive key changes | Reconciler tests | D9, D14 |
| RG7 | Untracked ringing alarms can be ended | Reconciler / V12 | ⓘ the hold pill shows while ringing even without a tracked occurrence (hard to provoke; note if seen) |
| RG8 | A running sequence is never touched or escaped by editing | Reconciler / Commitment | DL17, D14 |
| RG9 | No late start of an unarmed morning | Reconciler / V12 | D13a |
| RG10 | 2 mornings ahead; budget; next morning first | Budget tests | R1, R2, R3, R6, N2 |
| RG11 | Overlap merge (same profile only) | Planner / Commitment / Desk | D12, DL15 |
| RG12 | Orphans and duplicates; idempotent arming | Reconciler | DIAG checks in U3, U4, FR3, FR5 |
| RG13 | Emergency disarm / pause keeps the running morning to the engine | EngineRulesTests | D8, E6 |
| RG14 | "Armed" only when truly armed; coverage; permission revoked | Health/coverage tests | R1, FR1, BG7 |
| RG15 | Not-armed reminder | **none (gap)** | BG3, BG4, F2 |
| RG16 | DST, time zones, midnight | Planner / Commitment | FR3, D13, S7 |
| RG17 | Upgrade migration, keys unchanged, tolerant decoding | Planner / Commitment / Reconciler / Desk | U1–U6, S8 |
| RG18 | Sleep, adherence and Desk rules (no UI tests anywhere) | Commitment / Desk / HomeV12 | S1–S6, DL8, DL14 |
| RG19 | Visual pass: every RC/v1.2 screen at default and one large Dynamic Type size; ≥ 44 pt targets; no clipping (never rendered before) | — | V1: SS per screen; S3/S4 |

---

## 17. Results table template

Copy one row per test run. Keep one table per build.

| ID | Build (branch @ hash, version (build)) | iOS / watchOS | Date, time | Result (✔ ✘ ◐ ⓘ —) | Observed (one line) | Severity if ✘ | Evidence (SS/SR/LOG file names) | Follow-up / notes |
|---|---|---|---|---|---|---|---|---|
| B1 | design/signature @ d1c941b, 1.0 (1) | | | | | | | |
| U0 | | | | | | | | |
| D1 | | | | | | | | |
| D2 | | | | | | | | |
| D8 | | | | | | | | |
| N1 | | | | | | | | |
| N2 | | | | | | | | |
| … | | | | | | | | |

**Release gate (proposed, from DEVICE_TEST_PLAN and REGRESSION_REVIEW):** do not merge the RC into `main` (or promote v1.2) unless all of these are ✔ with no S1 open:
- B1;
- U1–U4 as applicable;
- D1, D2, D3 (v1.2), D6, D8;
- R1, R2;
- FR1, E1–E3;
- N1, N2, N5 (observed outcome recorded).

`release/v1.0-overnight-pass` stays the fallback.
