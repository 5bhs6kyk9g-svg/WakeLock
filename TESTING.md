# Test matrix

Legend:
- ✅ = done
- — = not applicable
- ⏳ = needs your iPhone and Watch

"Compiled" means the v1.0 build compiles for both the simulator and the device with no warnings. "Unit" means it's covered by `swift test` (34 tests, all passing). "Device" means you've physically verified it.

## Status of v1.0 (1 Dec 2026)

| Area | Implemented | Compiled | Unit | Device | Test |
|---|---|---|---|---|---|
| Silent 5 s × 30 min sequence, separate AlarmKit alarms | ✅ | ✅ | ✅ planner | ✅ prototype only | D1 |
| Stop on the Watch or lock screen doesn't end it | ✅ unchanged | ✅ | — | ✅ prototype only | D1 |
| I'M UP ends only this morning, verifies, re-arms the next | ✅ | ✅ | ✅ dismissed never re-armed | ⏳ | D1, D2 |
| I'M UP up to 1 h early ("already awake") | ✅ | ✅ | — | ⏳ | D2 |
| Daily / custom days / weekdays + weekends / once | ✅ | ✅ | ✅ | ⏳ | D2 |
| Auto-arming the next N mornings (default 3) | ✅ | ✅ | ✅ budget/horizon | ⏳ | D3 |
| iOS alarm limit learned, graceful degradation | ✅ | ✅ | ✅ budget logic | ⏳ | D3 |
| Verified count and Armed only when complete | ✅ | ✅ | ✅ health | ⏳ | D2 |
| No duplicates, orphan cleanup | ✅ | ✅ | ✅ | ⏳ | D2 |
| Daylight saving | ✅ | ✅ | ✅ Sydney spring/fall | ⏳ (next DST change 5 Apr 2027) | — |
| Time-zone change | ✅ | ✅ | ✅ | ⏳ | D11 |
| Silent reminder if a morning isn't armed | ✅ | ✅ | — | ⏳ | D10 |
| Emergency disarm + pause/resume | ✅ | ✅ | — | ⏳ | D7 |
| Refuses to arm without the silent file; no loud option | ✅ | ✅ | — | — (by code) | — |
| Light / dark mode UI | ✅ | ✅ | — | ✅ simulator only | D2 |
| Sleep Focus, DND, Silent mode, Watch Silent, wrist down | — (AlarmKit) | — | — | ⏳ | D5 |
| Low Power Mode, overnight charging | — (AlarmKit) | — | — | ⏳ | D6 |
| Force-quit, restart | — (AlarmKit) | — | — | ⏳ | D7 |
| No internet | — | — | — | ⏳ | D8 |
| Clock alarm / Sleep Schedule at the same time | — | — | — | ⏳ | D9 |
| 1-year signing, no 7-day expiry | ✅ | ✅ | — | ✅ installed 1 Dec 2026 | — |

### Automated checks run in this environment
- `swift test`: 34 tests, 0 failures. Covered: planner, daylight saving (spring-forward, fall-back, skipped and repeated times), time zones, merging, one-offs, and reconciler idempotence, orphans, budget, dismissal and JSON round-trips.
- `xcodebuild` builds for the simulator and the device, with 0 errors and 0 warnings.
- The simulator showed the empty state, the AlarmKit permission prompt and the main screen, in light and dark mode. AlarmKit arming couldn't be exercised there, because tapping Allow needs your approval of the simulator tool.
- An independent code review of the engine found 10 issues, all fixed with 4 new unit tests:
  - I'M UP could also end a separate alarm within the hour
  - ledger saved only per morning, so alarms could be left untracked mid-arm
  - a running or partial sequence was never topped up
  - a dismissal could be lost after a settings change
  - re-saving a one-off could move it to tomorrow
  - saving a disabled alarm kept it off
  - I'M UP was unavailable while untracked alarms rang
  - sound change, disarm and quick test could race with arming
  - the learned limit could ratchet down permanently
  - the daylight-saving shift in the time picker

## Device tests, in priority order

**Before you start:**
- If the old **WakeLock** prototype is still on the phone, delete it. (It wasn't in the phone's app list on 1 Dec.)
- iPhone: **Haptics: Always Play**, and Silent mode on.
- Watch: Silent Mode on, and Prominent Haptic on.
- For any test that could ring, keep the iPhone with you.

**D1. The core still works (5 min).** Settings → Advanced → **Run Quick Test** (12 alarms, 5 s apart, starting at +15 s).
- [ ] Silent, Watch vibrates, alarms stack
- [ ] Stop on the Watch a few times: it keeps coming
- [ ] **I'M UP** ends it, and nothing more fires

**D2. A real alarm and the UI (10 min).** Add a **Once** alarm 3 minutes from now.
- [ ] The home screen shows **Armed**, the time, a countdown, and "360 silent alarms verified"
- [ ] It rings on time. Stop on the Watch doesn't end it, and I'M UP does
- [ ] Afterwards the alarm switches itself off, and the log shows "I'M UP verified"
- [ ] Add a **Weekdays** and a **Weekends** alarm. Settings → Upcoming lists the next mornings, each with ✓
- [ ] Add a second alarm at the same time: the count stays 360 (merged, no duplicates)
- [ ] Look at it in dark mode as well

**D3. How many alarms will iOS hold? (2 min).** With 3 mornings armed ahead, Settings → Advanced → Diagnostics.
- [ ] "Alarms in iOS" = 1,080 and "iOS alarm limit: not reached". If a limit was hit, note the number. WakeLock adapts and shows an orange warning.
- [ ] Try **7 mornings** (2,520) and note the result, then set it back.

**D4. Battery.** Note the Watch and iPhone battery before and after D10.

**D5. Focus and silence (one morning).** Sleep Focus on, both devices locked, Watch on your wrist with the wrist down, iPhone in another room.
- [ ] The Watch vibrates for the whole sequence, and the iPhone makes no sound
- [ ] Repeat once with **Do Not Disturb** instead of Sleep Focus

**D6. Low Power Mode + charging.** Arm a Once alarm 5 min ahead, with Low Power Mode on and the iPhone charging.
- [ ] It rings normally

**D7. Persistence + emergency disarm.**
- [ ] Arm a Once alarm 5 min ahead, then force-quit WakeLock: it still rings. End it with I'M UP.
- [ ] Arm a Once alarm 10 min ahead, then restart the iPhone (unlock it once after): it still rings.
- [ ] Settings → **Emergency Disarm**: Diagnostics shows 0 alarms in iOS, and the status shows **Paused**. Then tap **Resume Arming**.

**D8. No internet.** Turn on Airplane mode on the iPhone, with Bluetooth back on, and run the Quick Test.
- [ ] The Watch still gets it

**D9. Native alarms.**
- [ ] Set a Clock alarm 1 min after a WakeLock Once alarm starts. Note whether WakeLock keeps firing after you stop the Clock alarm. The Clock alarm is audible.
- [ ] If you use Sleep Schedule, note whether its wake-up alarm interferes with WakeLock's.

**D10. Overnight (the real test).** Use your normal schedule.
- [ ] It fires on time, and your partner hears nothing
- [ ] You had to walk to the iPhone to end it
- [ ] After I'M UP, Settings → Upcoming shows the next mornings re-armed

**D11. Reminder and time zone (optional).**
- [ ] Set "Keep armed ahead" to 1 morning and don't open the app the next day: a silent reminder should arrive the evening before the un-armed morning
- [ ] Change the time zone in Settings → General → Date & Time, then reopen WakeLock: the next alarm still shows your local time, verified

## Prototype results (v0.1, tag `v0.1-prototype`)

| Test | Result | Notes |
|---|---|---|
| T1 silent + iPhone vibrates (which sound?) | PASS (1 Dec 2026) | iPhone alarmed silently, haptics only. Sound not recorded; 29 s cut-off not checked. Other sounds not tried. |
| T2 watch vibrates, iPhone silent | Partial pass (1 Dec 2026) | Alarm reached both iPhone and Watch. Not yet checked: iPhone locked 3 m+ away, Watch vibration pattern. |
| T3 iPhone in another room | PASS (1 Dec 2026) | Watch still received alarms with the iPhone in another room. |
| T4 watch Stop doesn't end sequence | PASS (1 Dec 2026) | Stopping alarms on the Watch never ended the sequence; next alarms kept coming. |
| T4b short gaps (15 s / 10 s) | PASS (1 Dec 2026) | Shorter gap works better: a Watch Stop feels almost pointless. At 5 s (Quick test) alarms stack on the Watch: newest shown, older ones still there, so Stop must be pressed repeatedly; feels like one continuous alarm. Best result so far. |
| T5 other watch escapes | Skipped (owner's choice) | Not a concern for this prototype. Known: Watch off/removed sends silent alarms to the iPhone. |
| T6 I'M UP ends it | PASS (1 Dec 2026) | I'M UP ends the sequence, including while an alarm is ringing. |
| T7 emergency disarm | | |
| T8 locked + Sleep Focus | | |
| T9 120 alarms scheduled | PASS (1 Dec 2026) | All requested alarms were armed. |
| T9b 360 alarms at 5 s | PASS (1 Dec 2026) | All 360 armed. Alarms keep coming after Stop on the Watch or on the iPhone lock screen; only I'M UP in the app ends it. |
| T10 overnight | | |
| T11 persistence | | |

---

# Desk Lock (branch `feature/desk-lock`, v1.1 build 2, 2 Dec 2026)

See DESK_LOCK.md for the feasibility findings and architecture.

| Area | Implemented | Compiled | Unit | Tested on Mac | Device |
|---|---|---|---|---|---|
| Desk Lock end mode per schedule (recurring, one-off, named) | ✅ | ✅ | ✅ planner, merge | — | ⏳ DL3 |
| Same silent 5 s sequence; wake schedules unchanged | ✅ | ✅ | ✅ regression | — | ⏳ DL2 |
| I'M UP refuses desk sessions | ✅ | ✅ | — | — | ⏳ DL2 |
| Rotating 6-digit code + QR, verified offline | ✅ | ✅ | ✅ RFC 6238 vectors | ✅ verified / wrong rejected | ⏳ DL2 |
| Camera-app QR → opens WakeLock → ends | ✅ | ✅ | ✅ URL parsing | — | ⏳ DL4 |
| Signed Wi-Fi presence (automatic end while the app is open) | ✅ | ✅ | ✅ replay/forge/stale | ✅ loopback 10–18 ms, locked Mac = away | ⏳ DL5 |
| Bonjour discovery across devices | ✅ | ✅ | — | ⏳ needs the Mac's Local Network Allow | ⏳ DL5 |
| "At desk" button on the ringing alarm (background intent) | ✅ experimental | ✅ | — | — | ⏳ DL6 |
| Only the active session ends; future sessions stay armed | ✅ (shared end path with I'M UP) | ✅ | ✅ (existing) | — | ⏳ DL3 |
| Emergency override (hold 3 s since 5 Dec 2026; was 5 s), recorded | ✅ | ✅ | — | — | ⏳ DL7 |
| Attendance: at desk / override / missed, streak | ✅ | ✅ | ✅ | — | ⏳ DL8 |
| Pairing (QR, Camera app, or pasted link); Keychain | ✅ | ✅ | ✅ round-trip | ✅ link generated | ⏳ DL1 |
| Mac: presence (unlocked + input within 15 s, or "I'm at my desk") | ✅ | ✅ | ✅ policy | ✅ locked = away | ⏳ DL5 |
| Mac: code window opens automatically at session start | ✅ | ✅ | — | — | ⏳ DL3 |
| Mac: launch at login | ✅ | ✅ | — | — | ⏳ DL9 |
| Sleep Focus, locked phone, sleeping Mac, network loss | — | — | — | — | ⏳ DL5, DL10 |

## Desk Lock device tests

**Setup (Mac):**
1. WakeLock Desk is installed at /Applications/WakeLock Desk.app and is running. Look for the desktop icon in the menu bar.
2. If macOS asks "Allow WakeLock Desk to find devices on local networks?", click **Allow**.
3. If you missed it: System Settings → Privacy & Security → Local Network → WakeLock Desk on.

**DL1. Pairing.**
1. Mac: menu-bar icon → **Pair iPhone…**
2. iPhone, either way:
   - WakeLock → Settings → Desk Lock → **Pair a Mac** → scan the QR.
   - Or scan the QR with the Camera app.
3. Allow **Local Network** and **Camera** when asked.

Expect:
- the "Paired with …" banner
- the Mac listed in Settings → Desk Lock
- "Check Mac connection" showing *reachable* or *at desk*

**DL2. Desk Lock test with the code (5 min).**
1. Settings → Desk Lock → **Run Desk Lock Test**. That's 36 alarms, 5 s apart, from +15 s.
2. Lock the phone and let it ring. The alarm should say "Desk Lock n/36 · scan your Mac to end".
3. Press Stop on the Watch and the lock screen: it should keep coming.
4. Open WakeLock. **I'M UP is replaced by SCAN MAC CODE.**
5. Type a **wrong** code: it should be rejected and keep ringing.
6. Scan or type the Mac's current code. Expect "You're at your desk", silence, and nothing after.
7. Diagnostics → "Alarms in iOS" should be unchanged for your other mornings.

**DL3. A real scheduled session.**
1. Add an alarm 3 minutes ahead: Once, named "Desk test", **Ends with: Desk Lock**.
2. Expect the hero to show "Desk Lock · Desk test" and Armed.
3. Leave WakeLock open briefly near the Mac (this syncs the session to the Mac).
4. At the start time, the Mac's large code window should open by itself.
5. Scan it. Expect it to end, with your other alarms still armed (check Settings → Upcoming).

**DL4. Camera-app path.** During DL2, scan the Mac's QR with the iPhone Camera app instead. Expect WakeLock to open and end the session.

**DL5. Automatic end on Wi-Fi.**
1. Phone and Mac on the same Wi-Fi.
2. Run the Desk Lock Test.
3. Keep WakeLock open on the phone and do not touch the Mac. The Mac row should say "Waiting for you · no recent activity".
4. Then move the mouse, or click **I'm at my desk**. Expect it to end within about 3 s, without scanning.
5. Repeat with the Mac **locked**: it should not end until you unlock it and use it.
6. Repeat with the Mac **asleep**: no answer is expected. Wake it, then it ends.

**DL6. "At desk" alarm button (experimental).**
1. During a Desk Lock Test, while you use the Mac, tap **At desk** on the iPhone lock screen, then on the Watch.
2. Note whether it ended the session, then check Diagnostics for `deskIntent ran`.

Either result is useful.

**DL7. Emergency override.**
1. During a test with the Mac off or away, tap **Emergency override** and hold for 3 s (5 s before the 5 Dec 2026 decision). Letting go at 2 s ends nothing.
2. Expect it to end, logged as an override. With VoiceOver: the "Override now" action shows "Override this Desk Lock?"; Cancel ends nothing, "Override now" ends it.

**DL8. Attendance.** After a real (non-test) session: Settings → Desk Lock → Attendance should show "At desk in N min" with the method, and the streak should update. Overrides and missed sessions break the streak. Tests aren't counted.

**DL9. Mac launch at login.** Menu → Launch at login → on. Log out and back in; the icon should return. (Approve it in System Settings → Login Items if asked.)

**DL10. Sleep Focus and network loss.** Run DL2 with Sleep Focus on, then with Wi-Fi off on the phone. Typing the code still works offline; only automatic end needs Wi-Fi.

## v1.2 commitments: status (3 Dec 2026, branch `feature/commitments`)

Legend as above. "Device" is ⏳ for everything new: nothing below has been tried on your iPhone, Watch or Mac yet.

| Area | Implemented | Compiled | Unit | Device | Test |
|---|---|---|---|---|---|
| Wake-up and Work Lock commitments, independent sequences | ✅ | ✅ | ✅ | ⏳ | C1, C3 |
| I'M UP ends only iPhone sequences; Mac proof only Mac ones | ✅ | ✅ | ✅ dismissal scoping | ⏳ | C1 |
| Alarm mode Silent / Audible / Escalation (2/5/10/15 min), explicit opt-in | ✅ | ✅ | ✅ audible index | ⏳ | C2, C5 |
| Never AlarmKit's default sound (bundled `alert_audible.caf`) | ✅ | ✅ | — (by code) | ⏳ | C2 |
| Dismissal (iPhone or Mac) and mode locked while running | ✅ | ✅ | ✅ no escape twin | ⏳ | C4 |
| Override recorded as override | ✅ | ✅ | ✅ adherence | ⏳ | C10 |
| Missed wake-ups and work sessions recorded | ✅ | ✅ | ✅ | ⏳ | C11 |
| Sleep schedule on wake-ups, circular wheel, weekday/weekend/custom | ✅ | ✅ | ✅ bedtimes, DST | ⏳ | C6 |
| Wind-down reminders (offsets plus at bedtime) | ✅ | ✅ | ✅ | ⏳ | C7 |
| Bedtime verification (Apple Health only; check-in removed in v1.2 Home) | ✅ | ✅ | ✅ rules | ⏳ | C8 |
| Monthly calendar, streaks, %, kept/missed/overridden, time-to-complete | ✅ placeholder UI | ✅ | ✅ | ⏳ | C9 |
| Sleep Focus guidance (no automatic control; none exists) | ✅ | ✅ | — | ⏳ | — |
| Distraction blocking (FamilyControls + DeviceActivity extension) | ✅ | ✅ | ✅ window | ❌ needs capability build | C13 |
| Health bedtime verification | ✅ | ✅ | ✅ rules | ❌ needs capability build | C14 |
| Migration of v1.0 / v1.1 data, keys unchanged | ✅ | ✅ | ✅ | ⏳ (just install over 1.1) | C0 |

Automated: `swift test` 86 tests, 0 failures (37 new). iOS app, activity-monitor extension and Mac companion compile with 0 errors. Signed build installed on the iPhone as 1.2 (3) on 3 Dec 2026, not launched (phone locked). An independent code review found 12 issues; 11 were fixed with 5 regression tests:
- quick-test and orphan dismissals could suppress other commitments
- sequences armed before the upgrade weren't edit-locked
- Emergency disarm escaped adherence
- a Mac-dismissed wake-up and a Work Lock could share a key
- merged-sequence dismissal
- early I'M UP without confirmation
- bedtime day assignment and duplicates
- daylight-saving bedtime now follows the chosen clock time
- blocking window names, one-offs and overlaps
- escalation longer than the sequence

Not changed: the alarm budget is still limited only by the learned iOS limit.

## v1.2 device tests
**C0. Upgrade.** Install over 1.1. Your existing alarms must still be there and show **Wake · iPhone** (or **Work Lock · Mac** for Desk Lock ones). Settings → Upcoming should show them armed with no re-arming spinner.

**C1. Overlap (most important).** Settings → Advanced → **Run Overlap Test (wake + Desk Lock)**. A wake test starts in 15 s and a Desk Lock test in 25 s, both silent and running at the same time.
1. When both buzz, press **Stop** on the Watch. Both should keep coming.
2. Press **I'M UP**. Only the wake test ends: the banner says "Quick test ended", and the Desk Lock alarms keep coming.
3. End the Desk Lock test with your Mac's code. Everything stops.

Pass: step 2 does not silence the Desk Lock alarms.

**C2. Escalation.** Settings → Advanced → **Run Escalation Test** → confirm. Silent haptics for 1 minute, then a three-pip tone on each alarm.
- Try it with the iPhone ring/silent switch both ways, and note whether the Watch plays sound.
- Press I'M UP to end it.
- Record: did sound start at about 1:00, was it the pips (not the loud system alarm), and did silent mode block it?

**C3. Real independent commitments.**
1. Create **Wake** in 3 minutes, dismissed on iPhone.
2. Create **Work Lock** "Deep work" in 5 minutes, dismissed on Mac.
3. When the wake-up rings, press I'M UP. At 5 minutes the work session must still ring and end only with the Mac code.

**C4. No escape by editing.** While C3's work session rings, open it in the editor. Type, Dismiss on and Alarm should be greyed out with the lock note. Turning it off or deleting it must not stop the alarms. Only the Mac code or Emergency override ends it.

**C5. Opt-in.** In the editor, choose Audible or Escalate. A "Play sound?" or "Escalate to sound?" alert must appear, and "Keep silent" must leave it Silent.

**C6. Sleep wheel.** Edit a wake-up → Sleep schedule on.
- Drag the moon and sun independently; the duration in the centre should update live, in 5-minute steps.
- Set a bedtime of 8:10 PM and wake of 4:10 AM. The centre should show 8 hr.
- Save. The row should show "Bed 8:10 PM · 8 hr".
- Do weekdays and weekends with different times.

**C7. Wind-down.**
1. Settings → Wind-down → on, 30 and 10 min, plus At bedtime.
2. Set a wake-up whose bedtime is about 35 minutes from now.
3. Expect quiet notifications at −30, −10 and bedtime.

**C8. Bedtime verification.** *(v1.2 Integrated Home: the "I'm in bed" check-in is gone; the phone stays outside the bedroom.)* With Apple Health on, a night is kept if Health shows you asleep or in bed by bedtime + 15 min, and missed if later. With no Health data it's "not verified" 8 h after bedtime, and never breaks a streak. Bedtime and wake streaks are separate. Old check-in records still show (as "earlier version").

**C9. Consistency.** Tap the streak strip on Home. Check:
- the month dots and the All / Wake / Bedtime / Work filter
- current and longest streak, and %
- kept, missed and overridden counts, and average time to complete

**C10. Override.** During a Mac session, use Emergency override. It should end, and the calendar day should show orange (overridden). The streak resets.

**C11. Missed.** Create a one-off wake-up in 2 minutes with a 5-minute duration (Settings → For). Ignore it, then open WakeLock about 10 minutes later. Today should show red (missed).

**C12. Restart.** Arm a wake-up 10 minutes ahead, restart the iPhone and don't open WakeLock. It must still ring.

**C13. Distraction blocking** (after BLOCKING.md setup).
1. Pick one app, turn on Block at bedtime, and set a bedtime 5 minutes ahead.
2. Force-quit WakeLock. At bedtime the app should show the Screen Time shield, and Phone must still work.
3. Hold Emergency unlock for 3 s. The shield should lift, and the bedtime should be recorded as overridden.
4. Restart the phone during a window. Is it still shielded?
5. Revoke access in Settings → Screen Time. What happens to the shield?

**C14. Health** (capability build, Apple Watch sleep tracking on). Turn on Verify bedtime with Health. After a night, bedtime should show kept or missed with method "health".

**C15. Mac.** For a Work Lock session dismissed on the Mac, the Mac's code window should open at start and show its name.

## v1.2 on the release candidate (`feature/v1.2-on-rc`)
The commitments were merged onto the Signature RC. See `docs/V1_2_INTEGRATION.md` for what was merged, the status table, the duration/alarm-budget model and the extra device tests L1 (AlarmKit limit probe) and L2 (Watch mirroring). Since the v1.2 Integrated Home (`docs/HOME_V12.md`) the tests above are under **Settings › Advanced › Device tests** again, and the streaks are on Home (streak card → Sleep record; also Settings › Sleep › Sleep record). The morning ends with **Hold to end · I'M UP** (5 s); slide, the single-tap button and double-tap are gone. Integrated Home device tests: H1–H7 in `docs/HOME_V12.md`.
