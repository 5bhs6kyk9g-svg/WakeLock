# WakeLock

A personal iPhone alarm that wakes you with **silent vibration on your Apple Watch** and keeps going until you get up. Every 5 seconds for 30 minutes, a separate silent AlarmKit alarm fires. They stack on the Watch into one continuous vibration, so stopping them on the Watch or the iPhone lock screen achieves nothing. The only way to end the morning is to open WakeLock on the iPhone and press **I'M UP**.

- Status: **v1.0**. Compiles with no warnings and has 34 passing unit tests. The core mechanism was verified on a real iPhone and Watch with the v0.1 prototype. The v1.0 features still need checking on the device: see [TESTING.md](TESTING.md).
- Why it is built this way, what Apple guarantees, and what is still unknown: [RELIABILITY.md](RELIABILITY.md).
- The working prototype is tagged `v0.1-prototype`.

## Using it
1. Open WakeLock and allow **Alarms**. Allow **Notifications** too: they're silent reminders if a morning isn't armed.
2. Tap **+** to add an alarm, then choose **Once**, **Daily**, **Weekdays**, **Weekends** or **Custom** days. To get different weekday and weekend times, add two alarms.
3. The home screen shows the next alarm, a countdown and its status. **Armed** with "360 silent alarms verified" means iOS really holds every alarm for that morning.
4. In the morning, open WakeLock and press **I'M UP**. This ends that morning only and arms the next ones. It works from an hour before the alarm, in case you're already awake.

**Settings** (gear icon):
- Vibration interval (default 5 s) and duration (default 30 min)
- How many mornings to keep armed ahead
- Upcoming mornings, with verified alarm counts
- Permissions
- **Emergency disarm**
- Silent sound choice, quick test, a "verify now" check, and diagnostics

**If WakeLock ever won't open:** go to Settings → WakeLock and turn off **Alarms**, or delete the app. Either removes every WakeLock alarm.

## Install
Requires a Mac with Xcode 26+, an iPhone on iOS 26.1+ and a paired Apple Watch.

```bash
git clone https://github.com/5bhs6kyk9g-svg/wakelock.git && cd wakelock
xcodebuild -project WakeLock.xcodeproj -scheme WakeLock -destination 'id=<iPhone UDID>' -allowProvisioningUpdates build
xcrun devicectl device install app --device <iPhone UDID> <DerivedData>/Build/Products/Debug-iphoneos/WakeLock.app
```

Or open `WakeLock.xcodeproj` and press Run.

Signing is in `Config/Signing.xcconfig`:
- **Team:** the paid team, so the development profile lasts a year instead of 7 days. The current signing certificate expires **3 Oct 2027**.
- **Bundle ID:** `com.wakelock.app74fca0`, which is WakeLock's own.

## Development
```bash
swift test
```
This runs the unit tests for the scheduling logic (`Shared/Core`) on the Mac.

```
WakeLock/            app: AlarmEngine (AlarmKit side), views, silent sounds, Info.plist
Shared/Core/         pure scheduling logic: models, Planner, Reconciler (unit-tested)
Shared/              compiled into app + widget: alarm metadata, diagnostics log, stop intent
WakeLockWidget/      Live Activity that AlarmKit uses for the lock screen / Dynamic Island
Tests/               WakeLockCore unit tests (swift test)
Config/              signing
scripts/             project generator, silent-sound generator, syntax checker
```
