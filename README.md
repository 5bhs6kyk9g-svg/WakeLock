# WakeLock

A personal iPhone prototype. It schedules a sequence of **silent** AlarmKit alarms, 5 s to 5 min apart, up to 360 alarms. On an Apple Watch you can stop each one, but with short gaps the next one arrives seconds later: the sequence only ends from inside the app on the iPhone.

> **Status:** this has never been compiled or run. It was written and statically checked on Linux: Swift syntax was parsed, the project file was generated with the `xcodeproj` gem, and the audio files were checked with ffprobe. Build it, then follow [TESTING.md](TESTING.md). Known limits are in [LIMITATIONS.md](LIMITATIONS.md).

## What it does
- Wake time picker. Sets 1–360 alarms with a gap of 5 s, 10 s, 15 s, 20 s, 30 s, 1, 2, 3 or 5 min (default gap 15 s). The footer shows how long the sequence lasts, e.g. 360 × 5 s ≈ 30 min. At 5 s the alarms stack on the Watch like one continuous alarm.
- Each alarm is a **separate** AlarmKit alarm with its own ID, all scheduled up front. Stopping one stops only that one.
- A **silent custom sound** is meant to keep the vibration without any audio. Five candidate sounds plus the loud system default (for comparison) can be picked in the app, so you can test them without rebuilding.
- **I'M UP. End sequence** stops anything that's ringing and cancels every remaining alarm.
- **Emergency disarm** does a double sweep of every WakeLock alarm. Outside the app: Settings → WakeLock → Alarms off, or delete the app.
- **Diagnostics log**: timestamped, saved on the phone, shareable. Records scheduling, every alarm state change, stop-intent calls and foreground checks.
- No watch app. AlarmKit shows the alarms on a paired Apple Watch itself.

## Requirements
- A Mac with **Xcode 26** or later. AlarmKit needs the iOS 26 SDK.
- An iPhone on **iOS 26.1 or later** (26.0 had a custom-sound bug). Developer Mode must be on.
- An Apple Watch paired to that iPhone.
- A free Apple ID is enough. Apps signed with a free account expire after **7 days**: just press Run again.

## Install (about 5 minutes)
1. `git clone` this repo on your Mac and open `WakeLock.xcodeproj`. To edit in VS Code, open `WakeLock.code-workspace` (VS Code can't build iOS apps; use Xcode for that).
2. Choose the **WakeLock** project → **WakeLock** target → *Signing & Capabilities* → Team = your Apple ID (Personal Team). Do the same for the **WakeLockWidget** target.
   - Or put your Team ID in `Config/Signing.xcconfig`.
   - If Xcode says the bundle ID is unavailable, change the suffix of `WAKELOCK_BUNDLE_ID` in `Config/Signing.xcconfig`.
3. Plug in the iPhone and pick it as the run destination.
   - On the iPhone: Settings → Privacy & Security → **Developer Mode** on. It restarts.
4. Press **Run** (⌘R).
   - First time only: on the iPhone, Settings → General → VPN & Device Management → trust your developer certificate. Then run again.
5. In the app, tap **Quick test** and allow Alarms when asked.

### If the build fails
The AlarmKit calls were checked against public sources but have never been compiled. The most likely failures are small signature differences in `SequenceController.configuration(...)` or `StopWakeAlarmIntent`. Xcode's fix-its usually resolve them, and the code comments say which API is used where.

### Regenerating the project (optional)
`WakeLock.xcodeproj` is committed. To recreate it: `gem install xcodeproj && ruby scripts/generate_project.rb`. To recreate the sounds: `python3 scripts/make_sounds.py WakeLock/Sounds`.

## Files
```
WakeLock/            app: UI, sequence controller, sound options, Info.plist, Sounds/
Shared/              compiled into app + widget: metadata, diagnostics log, stop intent
WakeLockWidget/      minimal Live Activity (Apple only requires it for countdown alarms; kept as a safe default)
Config/Signing.xcconfig   team + bundle ID (the only file you should need to edit)
scripts/             project generator, sound generator, Swift syntax checker
```
