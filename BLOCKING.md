# Health and Screen Time capabilities (distraction blocking, Health bedtime)

## Status (3 Dec 2026)
- **Implemented and compiled.** The code is in `Shared/Blocking/BlockingShared.swift`, `WakeLock/Sleep/BlockingManager.swift`, the `WakeLockActivityMonitor` extension and `WakeLock/Sleep/HealthSleep.swift`.
- **Signed and installed (4 Dec 2026).** After the Xcode sign-in, automatic signing created explicit profiles for `com.wakelock.app74fca0` and `.activitymonitor`, carrying Family Controls, HealthKit (app only) and `group.com.wakelock.app74fca0`. The signed entitlements were checked with `codesign`. The build was installed on the iPhone.
- **Not yet device-tested.** Screen Time authorisation, app selection, the bedtime shield and Health verification have not been exercised on the phone.
- The capability lines are now **on** in `Config/Signing.xcconfig`. To fall back to the wildcard profile, comment them out again.

## Turning it on (about 5 minutes, no cost, development only)
1. Open Xcode → Settings → Accounts → + → Apple ID. Use the account for team U3SZLD2NU2.
2. In `Config/Signing.xcconfig`, uncomment both lines:
   ```
   WAKELOCK_APP_ENTITLEMENTS = Config/WakeLock.entitlements
   WAKELOCK_MONITOR_ENTITLEMENTS = Config/ActivityMonitor.entitlements
   ```
3. Open `WakeLock.xcodeproj`, choose your iPhone and press Run. Automatic signing then registers these, all free:
   - the explicit App IDs `com.wakelock.app74fca0` and `com.wakelock.app74fca0.activitymonitor`
   - the App Group `group.com.wakelock.app74fca0`
   - the Family Controls (Development) and HealthKit capabilities

   This changes identifiers in your developer account for WakeLock only. Nothing belonging to other apps is touched.
4. On the iPhone, go to WakeLock → Settings:
   - Distraction blocking → Allow Screen Time access → Face ID.
   - Pick apps and categories, then turn on **Block at bedtime**.
   - Apple Health → Verify bedtime with Health.

## What Apple requires
| Item | Development (your own iPhone) | Distribution (TestFlight / App Store / ad hoc) |
|---|---|---|
| Family Controls | Family Controls (Development) capability on a paid team. No approval reported; free personal teams are refused [F1] | **Separate approval** per bundle ID: the app *and* the DeviceActivity extension. Form: https://developer.apple.com/contact/request/family-controls-distribution [F1][F2]. Developers report 2+ weeks in "Submitted" and no published timeline [F3] |
| App Group | Free; created by automatic signing | Same |
| HealthKit | Capability plus `NSHealthShareUsageDescription` (added). Read-only | App Review checks the health data use (guideline 5.1.3). Health data must not be used for advertising |
| AlarmKit | Already used | `NSAlarmKitUsageDescription` (present) |

**Entitlement request draft (Family Controls distribution).** Only needed if WakeLock is ever distributed. Submit one for `com.wakelock.app74fca0` and one for `.activitymonitor`:
> WakeLock is a personal accountability alarm. With the user's own (individual) Screen Time authorization, it shields only the apps and categories the user picks, and only between the bedtime and wake-up times the user sets in their sleep schedule. The DeviceActivity monitor extension applies the shield at bedtime and removes it at wake-up. The user can lift it at any time with an in-app emergency unlock, and can revoke access in Settings → Screen Time. WakeLock never uses parental controls (no `.child` authorization), never blocks Phone or emergency calls, collects no usage data and sends nothing off the device.

## How it behaves (design)
- **Window:** for each wake-up with a sleep schedule, from bedtime to wake time. It's registered as one weekly-repeating `DeviceActivitySchedule` per window shape (at most 14).
- **Shield:** a named `ManagedSettingsStore` (`wakelock.bedtime`). It covers only the user's selection. Nothing else is touched, including Phone, Messages unless selected, and emergency SOS.
- **Extension:** `intervalDidStart` shields and `intervalDidEnd` clears. It works when WakeLock isn't running.
- **Fallback, because of reported extension misfires [F4]:** the app re-applies or clears the shield to match the current window whenever it runs (launch, foreground, every reconcile, bedtime check-in). The bedtime wind-down notification brings you into the app at bedtime.
- **Emergency unlock:** hold for 3 s in Settings. It lifts the shield until wake-up and records the bedtime as **overridden**.
- **Schedule changes:** handled on every reconcile; stale activities are stopped and new ones started.
- **Revocation in Settings → Screen Time:** detected on the next foreground and logged. Scheduling then stops. What iOS does to an applied shield on revocation is **unverified** (B6).
- **Reboot:** a `ManagedSettingsStore` shield is reported to persist (it even survives app deletion [F5]). Old reports say boundaries are missed if the phone was off over the start or end [F6]; the app fallback re-syncs on next launch. Unverified on iOS 27 (B5).

## Sources
- [F1] https://developer.apple.com/forums/thread/829311 ; personal-team refusal https://developer.apple.com/forums/thread/852204
- [F2] https://developer.apple.com/forums/thread/824845 , https://developer.apple.com/forums/thread/809208
- [F3] https://developer.apple.com/forums/thread/826340 , https://developer.apple.com/forums/thread/809190
- [F4] `intervalDidStart` not firing on iOS 26.3.1: https://developer.apple.com/forums/thread/819224 ; also 801172, 745035, 774285
- [F5] https://developer.apple.com/forums/thread/802242 ; stuck shields 744157, 818905
- [F6] https://developer.apple.com/forums/thread/720178 (device off over a boundary; "should be fixed in iOS 16")
- HealthKit read status is hidden by design: https://developer.apple.com/documentation/healthkit/hkauthorizationstatus
