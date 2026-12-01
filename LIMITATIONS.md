# Known limitations and open risks

Labels: **[DOC]** Apple documentation or an Apple engineer · **[REPORTED]** third-party developers · **[UNVERIFIED]** needs your hardware.

## Not verified at all
- **Never compiled.** It was built on Linux without Xcode, so only syntax was checked. Small API-signature fixes may be needed.
- **Never run on a device.** Everything in TESTING.md is untested.

## Make-or-break risks
1. **Vibration-only isn't an AlarmKit feature.** Alarm sounds can only be `.default` or `.named(file)`. There's no vibration or mute setting, and vibration follows the iPhone's own Sounds & Haptics settings **[REPORTED: kouiso/calendar-alarm#117, PavlovILYA/nudge#4]**. Using a silent custom file is a workaround. Nobody has shown that it keeps the vibration **[UNVERIFIED, T1]**.
2. **If the silent file fails, the fallback is loud.** AlarmKit alarms break through all Focus modes **[DOC: AlarmKit FAQ]** and are designed to ignore Silent mode **[DOC: WWDC25]**. That's why five different silent and near-silent files are included.
3. **Custom-sound bugs.** On iOS 26.0, custom sounds played a system error tone; Apple said a fix was due in 26.1 **[DOC: forum thread 802620]**. A developer reports custom sounds don't loop **[REPORTED]**. Files are 29 s, so each alarm's sound runs out after 29 s. Whether the vibration continues after that is **[UNVERIFIED]**.
4. **Mirroring to the watch is barely documented.** Apple says AlarmKit alarms appear on a paired Apple Watch **[DOC: WWDC25]**. What the watch does (vibration, buttons, what Stop affects) isn't documented **[UNVERIFIED, T2/T4]**.
5. **Stopping one alarm should not affect the others.** Each alarm has its own ID, and Apple says a button press dismisses "all **currently alerting** alarms" **[DOC: AlarmKit FAQ]**. That points to future alarms being unaffected, but nobody has confirmed it **[UNVERIFIED, T4]**.

## Smaller limits
- **Escapes you accepted:** taking the watch off or turning it off moves the alarms to the iPhone. Turning off the app's Alarms permission, deleting the app, or leaving the iPhone in the bedroom also defeats it.
- **Number of alarms:** Apple sets no fixed limit, but the device can refuse more (`maximumLimitReached`) **[DOC: FAQ]**. The app stops scheduling at that point and logs how many it got.
- **Spacing:** 5 s minimum (at 5 s alarms stack on the Watch; tested 1 Dec 2026). Gaps under ~30 s mean alarms can overlap (sounds are 29 s). Apple says a stop dismisses all *currently alerting* alarms, so one Watch Stop may clear several at once, and the Watch may queue or drop overlapping alerts **[UNVERIFIED, T4b]**. If a short gap misbehaves, the 60 s gap is the known-good fallback. Apple says which of several same-time alarms fires is unpredictable **[DOC: FAQ]**.
- **The stop intent** (used only for logging) has been reported not to run in some dismissal paths **[REPORTED: thread 815064]**. The sequence doesn't depend on it.
- **The "alarm gone" log entries** are only recorded while the app is running. The app re-checks every time it opens, so after T4 open it to see which alarms are still scheduled.
- **Hidden or passcode-locked apps can't use AlarmKit** (their alarms fail silently) **[DOC: FAQ]**. Don't hide or lock WakeLock.
- **Free Apple ID:** the app expires after 7 days. Re-run it from Xcode. Avoiding this needs the paid developer program.
- **No QR code or NFC.** Ending the sequence requires opening the app on the iPhone, as you asked.

## Sources
- AlarmKit FAQ (Apple DTS): https://developer.apple.com/forums/thread/797158
- Custom sound bug: https://developer.apple.com/forums/thread/802620
- Dismissal / stop intent: https://developer.apple.com/forums/thread/815064
- WWDC25 "Wake up to the AlarmKit API": https://developer.apple.com/videos/play/wwdc2025/230/
- https://github.com/kouiso/calendar-alarm/pull/117 · https://github.com/PavlovILYA/nudge/pull/4
