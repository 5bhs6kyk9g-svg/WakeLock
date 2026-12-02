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
| Emergency override (hold 5 s), recorded | ✅ | ✅ | — | — | ⏳ DL7 |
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
1. During a test with the Mac off or away, tap **Emergency override** and hold for 5 s.
2. Expect it to end, logged as an override.

**DL8. Attendance.** After a real (non-test) session: Settings → Desk Lock → Attendance should show "At desk in N min" with the method, and the streak should update. Overrides and missed sessions break the streak. Tests aren't counted.

**DL9. Mac launch at login.** Menu → Launch at login → on. Log out and back in; the icon should return. (Approve it in System Settings → Login Items if asked.)

**DL10. Sleep Focus and network loss.** Run DL2 with Sleep Focus on, then with Wi-Fi off on the phone. Typing the code still works offline; only automatic end needs Wi-Fi.
