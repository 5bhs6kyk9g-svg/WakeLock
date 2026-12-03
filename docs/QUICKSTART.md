# WakeLock RC: install and test tonight (one page)

## 1. Build and install (about 10 min)
```bash
cd ~/Developer/wakelock        # your clone
git fetch && git checkout design/signature && git pull
./scripts/rc_check.sh device   # unit tests, simulator build, then build and install on your iPhone
```
- You need Xcode 26.1 or later, an iPhone on iOS 26.1 or later (unlocked, trusting the Mac) and a paired Apple Watch.
- If it prints errors, paste them to Claude. The most likely compile spots are in `docs/RC_HANDOVER.md` §5.
- Installing over the old build keeps your alarms. Prototype settings (30 min, 3 mornings) move to the new defaults (15 min, 2 mornings).

## 2. Ten-minute smoke test (Watch on, Silent Mode on)
1. **Onboarding:** allow Alarms and Notifications, set the first alarm, run the test alarm.
   - **Pass:** the Watch vibrates continuously, there's no sound, the alert has an **Open** button, and sliding ends it → "You're up".
2. **Core rule:** add a one-off alarm for **now + 3 min**. When it rings, press **Stop on the Watch twice**.
   - **Pass:** it keeps coming back.
   - Then hold **I'M UP** on the iPhone for 5 s (v1.2: replaces the slide). **Pass:** it stops within 5 s, and Home still says **Locked in** for the next morning.
3. **Emergency:** repeat step 2. While it's ringing, tap the gear → **Emergency disarm** → hold 3 s.
   - **Pass:** everything stops and Home shows Paused.
   - Then **Resume arming**.
4. **Open button:** on the iPhone lock-screen alert, tap **Open**, then try it on the Watch alert too.
   - **Pass:** WakeLock opens, the next pulse still arrives within about 5 s, and only sliding ends the morning. The app must not show "ringing" forever afterwards.
5. **Upgrade check** (do this first, before onboarding, if the old build is installed):
   - **Pass:** after the update a banner says "Mornings now last 15 minutes…", tomorrow is still Locked in, and the morning rings silently. Old test sounds are bundled as silent copies.

## 3. Five reliability checks (about 40 min)
| # | Do | Record |
|---|---|---|
| R1 | Alarm for now + 5 min. **Restart the iPhone and don't unlock it.** | Does it fire before the first unlock? |
| R2 | Alarm for now + 3 min. **Force-quit** WakeLock. | Fires? Hold to end still ends it? |
| R3 | Set an **Apple Clock** alarm in the same minute as a WakeLock alarm. | After dismissing the Clock alarm, does WakeLock keep pulsing? |
| R4 | Watch in **Airplane Mode** at alarm time. | Where does it vibrate? Does it reach the Watch after you reconnect? |
| R5 | iOS **Settings › Apps › WakeLock › Alarms off**, then back on. | Home says Not armed? Are pending alarms gone? (This decides the support-page wording.) |

## 4. Two real nights
- **Night 1:** real alarm, Sleep Focus and Low Power Mode on, iPhone in another room.
  - **Pass:** the Watch wakes you, your partner doesn't wake, and sliding ends it.
- **Night 2:** don't open WakeLock beforehand.
  - **Pass:** it still fires, because it was armed 2 mornings ahead.

## 5. Report back
For each step, send Claude: ✔/✘ plus one line of notes. A screen recording of anything that looks visually off also helps. Only after these pass: merge `design/signature` → `main` and tag it. `release/v1.0-overnight-pass` stays as the fallback.
