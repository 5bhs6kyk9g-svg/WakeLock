# Hardware testing checklist

Run the tests **in order**. Each one tells you whether the next is worth doing. Record results in the table at the bottom, and export the log afterwards (Diagnostics → Share).

**Safety:** for T1–T3, make sure your partner is out or asleep in another room. If a "silent" sound doesn't work, AlarmKit may play its **loud** default sound, which ignores Silent mode and Focus. Keep the iPhone in your hand for those tests so you can stop it.

### Setup (once)
- [ ] iPhone: Settings → Sounds & Haptics → **Haptics: Always Play** (otherwise the iPhone may not vibrate in Silent mode).
- [ ] iPhone in Silent mode.
- [ ] Watch: **Silent Mode** on. Settings → Sounds & Haptics → **Prominent Haptic** on.
- [ ] Watch app on iPhone → Clock → **Push Alerts from iPhone** on (may affect AlarmKit mirroring; note it if changing it makes a difference).
- [ ] App launched once, Alarms permission = `authorized`.

## Phase A: Is it silent? Does it vibrate? (decides the whole concept)
**T1. Silent sound, iPhone in hand, watch not worn.** Sound = *Silent (CAF, digital zero)* → **Quick test**.
- [ ] Alarm #1 appears at +15 s (Quick test: 12 alarms, 5 s apart)
- [ ] **No audible sound** (ear right next to the speaker)
- [ ] **iPhone vibrates**
- [ ] Repeat with the other sounds: *dither*, *−60 dBFS noise*, *30 Hz*, *WAV*. Note any that are audible or fall back to the default tone.

If **none** of the silent options vibrate the iPhone, or all of them play the default tone, stop here: silent vibration isn't possible with AlarmKit. Note which sound came closest.

**T2. Watch mirroring.** Watch on your wrist and unlocked. iPhone locked, on a table 3+ m away. Use the best sound from T1 → Quick test.
- [ ] **Watch vibrates** for alarm #1
- [ ] Watch shows the WakeLock alarm with a Stop control
- [ ] iPhone makes **no sound** (vibration is fine)
- [ ] Note: does the watch keep vibrating until you act, or tap once? How long?

**T3. Distance.** Same as T2, but the iPhone is in **another room** (as it will be for real).
- [ ] Watch still gets alarm #1. If not, try with Bluetooth on and both devices on the same Wi-Fi.

## Phase B: Can the sequence be ended from the watch? (the core requirement)
**T4. Stopping one alarm on the watch doesn't end the sequence.** Quick test. When #1 fires, press **Stop on the watch**.
- [ ] #2 fires one gap later
- [ ] Stop #2 on the watch → #3 still fires
- [ ] Open the app and look at the Diagnostics log: it should show `#1 ... gone (stopped/dismissed while alerting)` and #2, #3 still `scheduled` at that point. Also note whether `stopIntent ran` lines appear.

**T4b. Short gaps (the "Stop is pointless" strategy).** Gap = 15 s, Alarms = 20, wake time = next minute, Arm. iPhone locked 3+ m away, Watch on.
- [ ] Press Stop on the Watch every time it buzzes for ~2 min: it keeps coming back within seconds
- [ ] Note: does one Stop clear several alarms? Does the Watch skip, merge or queue alerts?
- [ ] Diagnostics: how many alarms went `alerting`, and any overlaps (two `alerting` at once)
- [ ] Repeat with Gap = 10 s, then Quick test (5 s). Pick the shortest gap that behaves cleanly
- [ ] I'M UP on the iPhone ends it

**T5. Every other watch-side escape.** Quick test each time. When #1 fires, try:
- [ ] Watch side button / Digital Crown press
- [ ] Covering the watch face with your palm
- [ ] Swiping the alert away
- [ ] Control Center on the watch → a Focus such as Do Not Disturb, or Sleep
- [ ] Airplane mode on the watch
- [ ] Look on the watch for any "turn off / mute WakeLock" option (Settings → Notifications etc.)
- For each, record: did #2 still fire? Did it still reach the watch?

**Requirement is met if, for every watch-side action, later alarms keep coming.** Expected exception, which you accepted: taking the watch off or turning it off moves the alerts to the iPhone in the other room.

**T6. Ending it on the iPhone.** Quick test. Stop #1 on the watch, walk to the iPhone, tap **I'M UP. End sequence**.
- [ ] Nothing else fires. The Alarms list is empty.
- [ ] Repeat, but tap I'M UP **while #2 is ringing**: ringing stops and #3 never fires.

**T7. Emergency disarm.** Arm a full sequence for 5 min ahead → Emergency disarm → confirm.
- [ ] Alarms list empty, nothing fires
- [ ] Also try Settings → WakeLock → Alarms off with a sequence armed: nothing fires

## Phase C: Real conditions
**T8. Locked and Sleep Focus.** Set 3 alarms for +3 min (wake time = now + 3, Alarms = 3). Lock both devices, turn **Sleep Focus** on, watch on your wrist, lower your wrist.
- [ ] Watch vibrates for each alarm with the screen off

**T9. Full sequence and limits.** Arm 360 alarms at 5 s in the daytime (≈ 30 min; end it with I'M UP).
- [ ] Log shows `ARMED 360/360` (if lower, note the "System alarm limit reached" number)
- [ ] Stop each alarm on the watch for 5 minutes: each new one still arrives

**T10. Overnight.** Real wake time, alarms and gap from T4b/T9 (e.g. 360 × 5 s ≈ 30 min), iPhone in another room.
- [ ] First alarm fires on time
- [ ] Your partner heard nothing
- [ ] You had to walk to the iPhone to end it
- [ ] Battery: watch ___% → ___%, iPhone ___% → ___% (AlarmKit runs no app code overnight, so expect normal standby drain)

**T11. Persistence.** Arm, then force-quit the app, and separately restart the iPhone.
- [ ] Alarms still fire (Apple says they persist through both)

## Results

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
