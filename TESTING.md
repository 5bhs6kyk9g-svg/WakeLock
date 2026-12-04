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
| Daylight saving | ✅ | ✅ | ✅ Sydney spring/fall | ⏳ (next DST change Sun 4 Apr 2027) | — |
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
