# Failure scenarios: analysis before implementation

**Scope:** branch `mvp/alarm-tuning`, which is built on `audit/reliability`: 5 s spacing × 30 min, 2 mornings ahead, ≤ 720 pending (user instruction 2 Dec; was 15 min / 360).
**Status:** analysed from code plus Apple sources, and covered by unit tests where the logic is pure. **Nothing here is device-verified yet.** Device steps are in [DEVICE_TEST_PLAN.md](DEVICE_TEST_PLAN.md).

**Source labels:**
- **[APPLE]**: Apple docs or Apple staff (AlarmKit FAQ, forum thread 797158, unless noted)
- **[CODE]**: what WakeLock does
- **[UNIT]**: covered by a unit test
- **[DEVICE?]**: only a device can tell

| # | Scenario | Expected behaviour | Basis | Risk | Device test |
|---|---|---|---|---|---|
| 1 | iPhone locked overnight | Alarms fire; Watch vibrates via mirroring | [APPLE] alarms persist and alert regardless of app state; already passed overnight on device | Low | T1 |
| 2 | App force-closed | Alarms still fire. I'M UP works on next open. Arming tops up on the next launch or background refresh | [APPLE] "alarms are expected to persist regardless of app or device state changes… force quit" | Low | T2 |
| 3 | iPhone restarted after scheduling | Alarms persist. If the app launches before first unlock, it no longer wipes state: the `stateLoaded` guard skips reconcile until the state is readable | [APPLE] persistence across reboot; [CODE] audit fix #2 | **Medium**: does an alarm fire *before the first unlock* after a restart? Undocumented | T3 (key test) |
| 4 | Watch disconnected, then reconnected | Disconnected at alarm time: AlarmKit alerts on the iPhone only (silent sound → iPhone vibrates in another room → **you are not woken**). Reconnected before alarm time: mirroring resumes | [APPLE] AlarmKit isn't on watchOS; the Watch shows the iPhone alarm only through system mirroring (thread 858200) | **High (silent failure)**. Mitigation: onboarding and Readiness tell you to keep the Watch charged, worn and in Bluetooth/Wi-Fi range. WakeLock can't detect Watch connectivity without a Watch app | T4 |
| 5 | Sleep Focus | Alarms break through | [APPLE] "AlarmKit alarms can break through all focus modes"; already passed on device | Low | T1 (Sleep Focus on) |
| 6 | Low Power Mode | Alarms fire normally. Background App Refresh does **not** run in Low Power Mode, so replenishment waits for the next app open / I'M UP | [APPLE] Low Power Mode pauses background app refresh; [CODE] `BGAppRefreshTask` | Low for the next morning (2 are already armed); medium for the third | T5 |
| 7 | Partial scheduling failure | The morning is kept partly armed and flagged ("partly armed" warning + Home status). The next reconcile tops up only the missing fire dates | [CODE] limit handling; [UNIT] `testPartialSchedulingIsToppedUpOnNextReconcile`, `testTwoMorningsOf180FitThe360BudgetAndAThirdDoesNot` | Low | T6 |
| 8 | Emergency disarm during a ringing sequence | Stops every alerting alarm, cancels everything (two sweeps), pauses arming, keeps the record of mornings already ended | [CODE] `emergencyDisarm()` | Low | T7 |
| 9 | I'M UP ends this morning only | Cancels that morning's remaining alarms plus any untracked ones in its window. Marks the window dismissed. Re-arms; tomorrow is untouched | [CODE] `imUp()`; [UNIT] `testImUpEndsOnlyThatMorningAndKeepsTheNext`, `testImUpAfterKeyChangeMidSequenceLeavesNothingArmed` | Low | T8 |
| 10 | Replenishment without opening the app | Normal days: I'M UP opens the app every morning and re-arms the next 2 mornings. Missed I'M UP: background refresh (≥ 3 h, opportunistic, off in Low Power Mode or if the user disables it). Last resort: a silent reminder notification 10 h before the first morning that isn't fully armed | [CODE] `submitBackgroundRefresh`, `updateReminder` | **Medium**: if you ignore the alarm 2 days running *and* iOS doesn't grant background time *and* notifications are off, the third morning won't be armed | T9 |

## Decision: keep 2 mornings ahead
With 360 alarms per morning, 2 mornings is exactly the 720 cap. A third would need 1,080 (the prototype's setting). The daily I'M UP is the primary replenishment path, and the reminder notification is the safety net. No extra engineering for the MVP.

## Shorter silent audio file: recommendation
- **What is known.** AlarmKit takes `.named(file)` only. The documented notification-sound rule makes a file of 30 s or longer fall back to the **default (loud) sound**, and whether that rule binds AlarmKit is unconfirmed. Custom sounds are reported not to loop. `silence.caf` is 29.0 s: compliant, but 1 s from the cliff, and 2.5 MB.
- **What matters for the experience.** With 5 s spacing, a new alert starts every 5 s, so each alert's own sound only has to last about 5 s for continuity, *if* the Watch vibration is tied to sound playback. If the vibration is tied to the alert itself, file length doesn't matter at all.
- **Prepared:** `silence_6s.caf` (6 s, 0.5 MB) is an A/B option on `mvp/alarm-tuning`. The default is unchanged.
- **Recommendation:** A/B test it once (T10). If the 6 s file vibrates just as continuously, make it the default: smaller app, 24 s of margin from the 30 s rule, and no reliability downside. If it doesn't, keep `silence.caf`. Don't go below 6 s; it must outlast the 5 s spacing.
- **Shipping:** ship **one** silent file only. Remove the other test variants before submission (they're developer options).
