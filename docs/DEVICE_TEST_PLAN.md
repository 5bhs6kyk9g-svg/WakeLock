# Device test plan (MVP gate)

**Build:** branch `mvp/alarm-tuning`. It already contains the `audit/reliability` fixes.
**Fallback:** `release/v1.0-overnight-pass`. Reinstall it if anything below fails badly.
**Time needed:** ~45 min of active testing plus 2 nights.

## 0. Build gate (Mac, 10 min)
- [ ] `git fetch && git checkout mvp/alarm-tuning`
- [ ] `swift test`: all tests pass, including the 6 new ones.
- [ ] Xcode device build: no new warnings.
- [ ] Install on your iPhone. Open WakeLock. In Settings, check:
  - "every 5 s for 30 min"
  - "2 mornings ahead"
  - the Diagnostics log line: `360 alarms`
- [ ] **Migration check:** if you had the prototype installed (3 mornings ahead), the log shows arm-ahead reduced to 2 and the total in iOS ≤ 720. If you installed the 15-min test build, set Settings → Vibration → 30 min by hand.

**Setup for every test:** watch on your wrist, Watch Silent Mode on, iPhone on silent, Quick test available.

## 1. Daytime session (~35 min)
Quick test fires within seconds. For tests that need time to prepare, add a one-off alarm a few minutes ahead and delete it afterwards.

| ID | Steps | Pass |
|---|---|---|
| T10 | Settings → Sound → **Silent, 6 s file**. Run Quick test, wear the Watch, don't touch it for 60 s. Repeat with **Silent (recommended)**. | Note for each: continuous vibration? any sound? Pick the default by this result. |
| T7 | Quick test. While ringing: Settings → **Emergency disarm** → confirm. | Vibration stops within ~5 s; nothing more fires for 2 min; Home shows paused. Then **Resume arming**. |
| T8 | Add a one-off alarm for **now + 3 min** (Edit later if needed). Let it ring. Press **Stop on the Watch** twice. Then press **I'M UP** on the iPhone. | Stop on the Watch does **not** end it (next pulse ≤ 5 s). I'M UP ends it within 5 s. Readiness still shows **tomorrow fully armed** (unchanged count). |
| T6 | Settings → set 3 alarms (weekday, weekend, one-off) so ≥ 3 mornings are wanted. Open Readiness. | Only 2 mornings armed, total ≤ 720. No crash. Log shows no `maximumLimitReached`. If it does show it: the next morning reads "partly armed" and tops up after re-opening. |
| T2 | One-off alarm for **now + 3 min**. **Force-quit** WakeLock immediately. | Alarms still fire on the Watch. Open the app → I'M UP ends it. |
| T5 | Turn **Low Power Mode on**. Quick test. | Fires and vibrates as normal. Leave Low Power Mode on overnight for N1. |
| T4 | One-off alarm for **now + 3 min**. Turn the **Watch to Airplane Mode** (or walk out of range). Wait for it to fire, then turn Airplane Mode off. | **Record** where it vibrates: iPhone only? Watch resumes after reconnecting? This defines the onboarding warning. End with I'M UP. |
| T3 | One-off alarm for **now + 5 min**. **Restart the iPhone immediately. Do NOT unlock it.** | **Record:** does the Watch vibrate before the first unlock? Then unlock → open app → I'M UP. The log should show "saved state read late" or a normal load, with no "no schedules" wipe. |

## 2. Night 1: real conditions (T1 + T5)
- [ ] Real alarm for tomorrow. Sleep Focus on. Low Power Mode on. iPhone locked in another room. Don't open the app the evening before.
- [ ] **Pass:**
  - Watch vibrates on time
  - partner not woken
  - continuous until I'M UP
  - I'M UP ends it
  - Readiness then shows the next 2 mornings armed

## 3. Night 2: replenishment without the app (T9)
- [ ] After Night 1's I'M UP, **don't open WakeLock at all** until Night 2's alarm.
- [ ] **Pass:** Night 2 fires on time (armed 2 days ahead by Night 1's I'M UP).
- [ ] **Optional:** skip I'M UP on Night 2 (let the 30 min run out). Check that a reminder notification arrives before the third morning, or that background refresh armed it (Readiness).

## Record results
Add a row per test to `TESTING.md`: date, build hash, pass/fail and notes. **Merge `mvp/alarm-tuning` → `main` only if T1, T2, T3, T7 and T8 pass.**
