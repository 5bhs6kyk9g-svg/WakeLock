# Build the Direction 2 build on your Mac and install it on your iPhone

Prepared 5 Dec 2026 on branch `docs/device-validation`, from `origin/feature/d2-ui` @ `5112a01`. **This is documentation only.** No code was changed to write it.

Read this with:
- [RELIABILITY_PLAN.md](RELIABILITY_PLAN.md): what to test, in which order, and on which nights;
- [VISUAL_QA.md](VISUAL_QA.md): the walkthrough against Figma.

**The Direction 2 (D2) SwiftUI layer has never been compiled against the iOS SDK** (`docs/D2_IMPLEMENTATION.md` §7). The first Xcode build will almost certainly show type-check errors in `WakeLock/D2/**`. §8 says how to let Claude fix them on your Mac through Remote Control.

---

## 0. What you need

| Item | Requirement | Why |
|---|---|---|
| Mac | macOS that runs Xcode 26.1 or later | The deployment target is iOS 26.1 for every target (`project.pbxproj`). |
| Xcode | **26.1 or later**, and new enough to support the iOS version on your iPhone. If the phone runs a newer iOS than this Xcode knows, Xcode shows "iOS x.y is not supported" or asks to install device support. Update Xcode first. | `docs/D2_IMPLEMENTATION.md` §8; `docs/QUICKSTART.md` |
| Command-line tools | `xcode-select -p` points at that Xcode (`sudo xcode-select -s /Applications/Xcode.app`) | `swift test`, `xcodebuild`, `xcrun devicectl` |
| Ruby gem | `xcodeproj` (`gem install xcodeproj`, or `sudo gem install xcodeproj` with the system Ruby) | `scripts/add_d2_to_project.rb` |
| iPhone | iOS 26.1 or later, unlocked, connected by cable, "Trust This Computer" accepted. **Developer Mode on**: Settings › Privacy & Security › Developer Mode (the phone restarts) | Running a development build |
| Apple Watch | Paired with this iPhone, charged, on your wrist for any alarm test (§6) | AlarmKit mirroring is the product |
| Apple ID in Xcode | The paid developer team that `Config/Signing.xcconfig` names (`DEVELOPMENT_TEAM`) | Signing (§3) |
| Mac with WakeLock Desk | Only for Desk Lock tests | `DeskMac/` |

---

## 1. Keep the build you have now: what replaces what

### 1.1 One bundle ID means one app on the phone

Every WakeLock build uses the same bundle ID, `$(WAKELOCK_BUNDLE_ID)` = `com.wakelock.app74fca0` (`Config/Signing.xcconfig`). The widget and the activity monitor use `.widget` and `.activitymonitor` after it. That holds for the hardware-tested v1.0 (`release/v1.0-overnight-pass`), the RC (`design/signature`), v1.2 (`feature/v1.2-on-rc`) and D2 (`feature/d2-ui`).

What follows:
- **Installing the D2 build replaces the installed app.** You cannot keep v1.0/RC and D2 installed side by side with the repo as it is.
- **Installing over the same bundle ID keeps the app's data.** iOS treats it as an update:
  - your alarms (`UserDefaults` `schedules.v1`), the ledger, attendance history (`attendance.json`) and settings stay;
  - alarms already handed to AlarmKit stay armed and keep their old titles until they are next re-armed;
  - Desk Lock pairings live in the Keychain and survive.

  **That is exactly the upgrade-path test** (RELIABILITY_PLAN UP-1). Do not delete the app first.
- There is **one shared scheme**, `WakeLock` (`WakeLock.xcodeproj/xcshareddata/xcschemes/WakeLock.xcscheme`). There is no separate "D2" scheme, and you don't need one: the branch decides what you build.

**Don't install side by side with a second bundle ID.** You could override `WAKELOCK_BUNDLE_ID` locally (for example `com.wakelock.app74fca0dev`), but it is a bad idea for reliability testing:
- two apps arming the same morning would give double pulses;
- each app has its own AlarmKit budget, Desk pairing, App Group and Screen Time authorization;
- it would invalidate the upgrade test;
- the capability build would register more App IDs in the developer account.

Use it only for a no-alarm visual check, if ever, and never commit it.

### 1.2 The cheapest fallback needs no reinstall

The D2 build contains the v1.2 interface. If D2 misbehaves:
1. Settings (gear) › About & help › About › Interface › **Direction 2 interface** off. You get the v1.2 Home, unchanged, live (`UIFlags.direction2`, UserDefaults `ui.direction2.enabled`).
2. Or keep D2 and turn on **Classic ringing screen** in the same place. The v1.2 ringing Home is then used as the takeover (`d2.alarm.classicTakeover`).

The alarm engine is the same in both, so neither switch changes what is armed.

### 1.3 Archive the current app's data before you install (recommended, 2 min)

Do this before the first D2 install, and again before any test that moves the clock (RELIABILITY_PLAN DST-1, TZ-1):
1. Connect the iPhone. In Xcode: **Window › Devices and Simulators** › your iPhone › **Installed Apps** › WakeLock › **⋯ › Download Container…**
2. Save it as `wakelock-<build>-<yyyymmdd>.xcappdata` somewhere outside the repo.
   - This works because the installed build is development-signed by your own team.
   - It includes `UserDefaults` (schedules, settings, consent and wrist records), `ledger.json`, `attendance.json` and the diagnostics log.
   - It does **not** include the App Group container (blocking selection), the Keychain (Desk pairing) or the alarms AlarmKit holds.
3. Also take three screenshots: the alarms list, Readiness, and Settings › About (version and build). This is the U0 baseline in RELIABILITY_PLAN.

To restore: same menu › **Replace Container…** with the saved file, then open WakeLock so it reconciles.

### 1.4 Roll back to a known build

Use this if the D2 build is unusable and §1.2 doesn't help:

```bash
cd ~/Developer/wakelock            # your clone
git fetch
git switch --detach origin/design/signature                 # the RC, 1.0 (1)
# or: git switch --detach origin/release/v1.0-overnight-pass  # hardware-tested v1.0
# or: git switch --detach origin/feature/v1.2-on-rc           # v1.2 without D2
```

Then build and run (§5). This is again an install over the same bundle ID, so the data stays.

**Before you roll back:**
- **Turn off Block at bedtime** (Settings › Blocking) if you used the capability build. An older build without the App Group entitlement can't see or clear the shield it left behind. The system exit is always iOS Settings › Screen Time › Apps With Screen Time Access › WakeLock off.
- Older code ignores the newer keys (D2 philosophy, guidance, evening reviews, consent, wrist confirmation). It reads schedules through tolerant decoding, but **v1.0 and the RC have no Desk Lock, Work Lock, sleep or audible modes**. Check the alarms list after the rollback, and expect Desk/Work schedules to be missing or treated as plain alarms. RELIABILITY_PLAN UP-5 is the optional rehearsal.
- Xcode installs a lower build number over a higher one for development builds. If it ever refuses, delete the app (this loses the data), install, then **Replace Container** with the archive from §1.3.
- Open the rolled-back app once while nothing is ringing, so it reconciles. Check that Readiness shows tomorrow armed.

---

## 2. Get the branch

```bash
cd ~/Developer
git clone https://github.com/5bhs6kyk9g-svg/WakeLock.git wakelock   # skip if you already have the clone
cd wakelock
git fetch origin
git switch feature/d2-ui            # tracks origin/feature/d2-ui
git pull --ff-only
git log -1 --oneline                # note the hash for every test record
```

`feature/d2-ui` is still moving: another session is fixing code on it. **Before each test day, `git pull --ff-only` and write the hash into the results table.** If you changed anything locally (a flag build, §4.3), `git stash` first, pull, then `git stash pop`.

---

## 3. Signing and capabilities

### 3.1 The one file to edit: `Config/Signing.xcconfig`

| Setting | Value on the branch | What to do |
|---|---|---|
| `DEVELOPMENT_TEAM` | the paid team (already set) | Leave it. Sign in to that team in Xcode › Settings › Accounts. |
| `WAKELOCK_BUNDLE_ID` | `com.wakelock.app74fca0` | Leave it (§1.1). |
| `WAKELOCK_APP_ENTITLEMENTS` | commented out | Uncomment for the **capability build** (§3.2) |
| `WAKELOCK_MONITOR_ENTITLEMENTS` | commented out | Uncomment together with the line above |

Both targets that sign with entitlements read these variables (`CODE_SIGN_ENTITLEMENTS = $(WAKELOCK_APP_ENTITLEMENTS)` and `$(WAKELOCK_MONITOR_ENTITLEMENTS)`). Signing is automatic (`-allowProvisioningUpdates` in `scripts/rc_check.sh`).

### 3.2 Which capabilities the build needs

| Capability | Where it is set | Default build | Capability build |
|---|---|---|---|
| **AlarmKit** | No portal capability. It needs only `NSAlarmKitUsageDescription` (`WakeLock/Info.plist`, present) and the user's permission | ✓ | ✓ |
| Live Activities | `NSSupportsLiveActivities` (Info.plist, present) | ✓ | ✓ |
| Background refresh | `UIBackgroundModes` + `BGTaskSchedulerPermittedIdentifiers` `wakelock.refresh` (Info.plist) | ✓ | ✓ |
| Camera, Local Network | Info.plist usage strings (Desk Lock) | ✓ | ✓ |
| **Family Controls (Development)** | `Config/WakeLock.entitlements` and `Config/ActivityMonitor.entitlements`: `com.apple.developer.family-controls` | — (blocking shows "Needs build") | ✓. Free on a paid team, no Apple approval, **your own devices only** |
| **App Group** `group.com.wakelock.app74fca0` | both entitlements files | — | ✓ (shared blocking state between the app and the monitor extension) |
| **HealthKit** | `Config/WakeLock.entitlements` (`healthkit`, `healthkit.access = []`) | — | ✓ (Health bedtime verification, read only) |

**Recommendation: test with the capability build.**
- It is the build Family Controls (Distribution) would ship, and the privacy policy describes it.
- It is the only build where bedtime blocking, the bedtime emergency unlock and the Health "Last night" line work.
- RELIABILITY_PLAN marks the tests that need it **[FC]** / **[HK]**.

Steps (from `BLOCKING.md` "Turning it on"):
1. Xcode › Settings › Accounts: the paid team's Apple ID is signed in.
2. In `Config/Signing.xcconfig`, uncomment:
   ```
   WAKELOCK_APP_ENTITLEMENTS = Config/WakeLock.entitlements
   WAKELOCK_MONITOR_ENTITLEMENTS = Config/ActivityMonitor.entitlements
   ```
   **Don't commit this change** while another session works on the branch. Keep it local (`git update-index --skip-worktree Config/Signing.xcconfig` if you like; undo with `--no-skip-worktree`).
3. The first Run registers the explicit App IDs `com.wakelock.app74fca0` and `.activitymonitor`, the App Group, and the Family Controls (Development) and HealthKit capabilities, automatically. It touches only WakeLock's identifiers.
4. If Xcode reports "Provisioning profile doesn't include the com.apple.developer.family-controls entitlement": open the target › **Signing & Capabilities**, check that Team is set and "Automatically manage signing" is on, then **Try Again**. A free Personal Team is refused for Family Controls.

---

## 4. Prepare the project

### 4.1 Add the D2 files to the Xcode project

```bash
gem install xcodeproj               # once
ruby scripts/add_d2_to_project.rb   # idempotent: a second run reports 0 added
git status                          # expect no change if the branch is current
```

The integration already ran the script and committed the project (`docs/D2_IMPLEMENTATION.md` §7: app target 135 sources). Run it again after every pull: if files under `WakeLock/D2/**` or `Shared/Core/D2/**` were added, renamed or deleted, the script fixes the project. If it changes `project.pbxproj`, don't commit that from your Mac unless the other session agrees; tell Claude instead.

### 4.2 Unit tests

```bash
swift test 2>&1 | tail -5
```

Expected: **471 tests, 0 failures** on the Mac. On Linux the same suite has 2 failures in `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources`, a path artefact of the Linux harness; they should pass on a Mac checkout. If they fail on the Mac too, note it; it is not an alarm bug by itself.

The one-shot alternative is `./scripts/rc_check.sh`: `swift test`, then a simulator build, then the DeskMac build, with a log in `build/rc_check.log`.

### 4.3 Flag builds (only when RELIABILITY_PLAN asks)

The later-phase flags are **compile-time constants** in `WakeLock/D2/UIFlags.swift`, all `false`. A flag test build is a **local, uncommitted edit** that turns one on in DEBUG only, so a Release build can never ship it:

```swift
// WakeLock/D2/UIFlags.swift — local test edit, never commit
#if DEBUG
static let wakeOnlyEmergency = true
#else
static let wakeOnlyEmergency = false
#endif
```

Do the same for `audibleFallbackConsent`.

**Do not turn on `oneDaySkips` yet.** Its own comment says "turning this on alone would show skips that don't happen": the engine change (ARCHITECTURE §3.2) must land first.

After a flag session, `git checkout -- WakeLock/D2/UIFlags.swift` and rebuild the default build.

**Important:** a consent recorded in a flag build stays in `UserDefaults` (`audible.fallback.consent.v1`). **The engine applies it with the flag off too** (`AlarmEngine.armedSchedules` doesn't read the flag). Before going back to the default build, clear it: Device tests › Engine validation › **Audible fallback consent: clear (never asked)**. RELIABILITY_PLAN AF-7 checks this.

### 4.4 Debug and Release configurations

- **Debug** (the default for Run) has the developer hooks: Settings › About & help › About › Developer (debug builds) › **Device tests**. That screen has the quick, escalation, Desk Lock and overlap tests; the alarm budget; Log AlarmKit schedule; the wake-only Emergency debug test; wrist confirmation and consent hooks; and the limit probe. **Most reliability tests need Debug.**
- **Release**: Product › Scheme › Edit Scheme… › Run › Build Configuration › Release. Use it once to check that no developer UI shows (RELIABILITY_PLAN B-3).
- **Launch arguments**: Edit Scheme › Run › Arguments › "Arguments Passed On Launch". Add each as one line, tick it, and untick it when done:
  - `-WakeLockD2PaywallPreview YES`: walks the onboarding paywall with reference prices; nothing can be bought. Reach it with Settings › About › Interface › **Show introduction again**.
  - `-WakeLockSubscriptionsDebug YES`: turns the StoreKit layer on against `WakeLock.storekit`. Also set Edit Scheme › Run › Options › **StoreKit Configuration** to `WakeLock.storekit`. Only for paywall sandbox tests.

---

## 5. Build and run on the iPhone

1. `open WakeLock.xcodeproj`.
2. Scheme **WakeLock**; destination: your iPhone (top bar).
3. **Product › Build** (⌘B). Expect errors on the first build (§8). The most likely ones are listed in `docs/D2_IMPLEMENTATION.md` §8 item 2 (23 API families) and in each area README under "Not compiled here".
4. When it builds: **Product › Run** (⌘R). The first install of a new signing identity may need the phone's Settings › General › VPN & Device Management › trust the developer app.
5. Before the first launch of an upgrade test, see RELIABILITY_PLAN UP-1. **Install without launching** is possible: build only, then
   ```bash
   xcrun devicectl list devices
   xcrun devicectl device install app --device <UDID> \
     ~/Library/Developer/Xcode/DerivedData/WakeLock-*/Build/Products/Debug-iphoneos/WakeLock.app
   ```
   Or use `./scripts/rc_check.sh device`, which builds into `build/dd` and installs.
6. Leave the phone connected the first time. If the app crashes at launch, the Xcode console shows why (§7).

**Never install a new build while an alarm is ringing**, except in the deliberate test FR-5 (RELIABILITY_PLAN).

---

## 6. Apple Watch prerequisites (check once, before any alarm test)

WakeLock has no Watch app. The Watch receives AlarmKit's mirrored alerts. Settings that change what you feel:

| Where | Setting | Why |
|---|---|---|
| iPhone › Settings › Sounds & Haptics | **Haptics: Always Play** | Vibration follows this (RELIABILITY) |
| iPhone | Silent mode as the test asks (Ring/Silent switch, or the Action button / Control Centre on models without a switch) | Silent and audible tests |
| Watch app (iPhone) › General › Software Update | Watch up to date; note the watchOS version for every record | Mirroring behaviour can change per version |
| Watch app › Notifications | **Mirror iPhone alerts** on for WakeLock, if it is listed | W5 in RELIABILITY_PLAN finds which switch actually stops the pulses |
| Watch app › Clock | Push Alerts from iPhone: leave at default and record it | Same |
| Watch › Settings › Sounds & Haptics | **Silent Mode on**, **Prominent Haptic on** | The baseline every earlier test used |
| Watch › Settings › Passcode | **Wrist Detection on** | W2/W3 depend on it |
| Watch | Charged, on the wrist, unlocked once after putting it on | A locked or off-wrist Watch hands alerts back to the iPhone |
| Bluetooth | On for both | Mirroring uses the local link, not the internet |

**WakeLock cannot detect the Watch.** Every Watch result is what you felt ("felt on the wrist, continuous, 06:00:02 to 06:14:58"), never "verified".

---

## 7. Capture logs and evidence

| Source | How | Use for |
|---|---|---|
| **Troubleshooting log** (in the app) | D2: Settings › About & help › About › Diagnostics › **Troubleshooting log** › Share (save to Files or AirDrop to the Mac). **Clear** at the start of each test. v1.2 interface: Settings › About › Troubleshooting log. | Every reliability test. It holds alarm times, schedule labels, RINGING/stopped lines, reconcile results, Low Power Mode changes, emergency and consent lines. It doesn't hold Health data. It does hold paired Mac names and schedule labels, so **check before sending it to anyone**. |
| **Log AlarmKit schedule** (Debug) | Device tests › Engine validation › Log AlarmKit schedule, then share the Troubleshooting log | What iOS really holds per sequence: `N/N in iOS`, audible counts, untracked alarms, `paused` |
| **Console.app** (Mac) | Connect the iPhone › Console › select the iPhone in the sidebar › **Start streaming** › search `subsystem:WakeLock` (add `category:subs` for StoreKit). Keep "Include Info Messages" on. Save with File › Save… | Live view during a test; the same lines as the log, plus system messages around them |
| Log archive | `sudo log collect --device --last 30m --output ~/Desktop/wl-<ID>.logarchive` (iPhone connected and unlocked), open it in Console | After the fact, when you forgot to stream |
| **Xcode console** | Run from Xcode with the phone connected | Crashes at launch, `fatalError` lines, SwiftUI runtime warnings |
| Crash reports | iPhone › Settings › Privacy & Security › Analytics & Improvements › Analytics Data › `WakeLock-…ips`; or Xcode › Devices and Simulators › **View Device Logs** | Any crash. Attach the `.ips` |
| Screenshots / screen recordings | Side + volume up; Control Centre › Screen Recording (hold the button for microphone audio when sound matters) | Name them `<ID>_<build>_<yyyymmdd>_<n>.png` / `.mov` |

Evidence goes in a folder per test day on your Mac, **not in the repo**. Only the results table (pass/fail, notes, file names) goes back into git, if at all.

---

## 8. Let Claude iterate on compile errors on your Mac (Remote Control)

The cloud sessions that wrote D2 have no iOS SDK. The fastest way through the first-build errors is to let a Claude session run `xcodebuild` on your Mac and fix what it reports. **Your Mac does the building; you keep control of what is allowed.**

### Option A: Claude desktop app (recommended)
1. Install or update the Claude desktop app on the Mac and sign in.
2. Settings › **Claude Code** › **Remote Control**: add the folder of your clone (for example `~/Developer/wakelock`). Not your home folder: a folder under home is required.
3. Keep the app running and the Mac awake while you work (System Settings › Battery/Energy › prevent sleep while plugged in, or `caffeinate -d` in Terminal).
4. In the Claude Code session (web or app), ask it to use that folder. It asks for permission, and **you approve it on the Mac**. You can disconnect at any time from the conversation's connected-computer indicator, or by removing the folder from that settings page.

### Option B: terminal
In Terminal, `cd ~/Developer/wakelock && claude remote-control`. The folder then appears in the Claude Code app as a session on your computer. Stop it with Ctrl-C.

### What to ask Claude to do once connected
- `git switch feature/d2-ui && git pull --ff-only && ruby scripts/add_d2_to_project.rb`
- `swift test 2>&1 | tail -20`
- Build loop, simulator first (fast, no signing):
  ```bash
  xcodebuild -project WakeLock.xcodeproj -scheme WakeLock \
    -destination 'generic/platform=iOS Simulator' -derivedDataPath build/dd build 2>&1 \
    | grep -E "error:|warning: .*D2" | sort -u | head -60
  ```
  Then fix the errors in `WakeLock/D2/**` and repeat until clean.
- Then a device build: `./scripts/rc_check.sh device`, with the iPhone connected and unlocked.
- Rules to give it:
  - "Compile fixes only. No behaviour change in `AlarmEngine*.swift`, `Shared/Core/{Planner,Reconciler,WakeModels}.swift` or `SoundOption.swift`."
  - "Don't commit `Config/Signing.xcconfig` or `UIFlags.swift` test edits."
  - "Commit on `feature/d2-ui` only after checking with the session already working on it." Two sessions pushing to one branch at once will conflict; let one of them own the branch.

What Claude **can't** do over Remote Control:
- see or touch the iPhone screen;
- feel the Watch;
- hear a sound.

Every result marked **OBS** in RELIABILITY_PLAN is yours to report. Claude can read the logs you share and the `xcodebuild` output.

---

## 9. Checklist for build day

- [ ] Xcode 26.1+ supports the phone's iOS; Developer Mode on; Watch paired (§0, §6)
- [ ] Container archived and U0 screenshots taken (§1.3)
- [ ] `git switch feature/d2-ui && git pull --ff-only`; hash noted (§2)
- [ ] Capability build lines uncommented locally (§3.2)
- [ ] `ruby scripts/add_d2_to_project.rb` → 0 added (§4.1)
- [ ] `swift test` → 471 / 0 failures (§4.2)
- [ ] Simulator build clean (§8 loop), then device build
- [ ] Installed over the existing build **without deleting it** → RELIABILITY_PLAN UP-1
- [ ] Troubleshooting log cleared; Console streaming ready (§7)
