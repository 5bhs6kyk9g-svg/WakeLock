# v1.2 integration: commitments on the release candidate

Branch `feature/v1.2-on-rc`, created from `origin/design/signature` (RC, `d1c941b`) and merged with `origin/feature/commitments` (`c9a1022`, v1.2 (3)). Merge base: `07696b1`. The RC and commitments branches were not modified; nor were `main`, `release/v1.0-overnight-pass` or `feature/desk-lock`.

> **Visuals.** This branch has **no redesign**. The new feature screens reuse the Signature DesignSystem tokens and components (`bgBase`, `ember`, `status*`, `SettingsGroup`/`SettingsRow`, `SheetRowGroup`/`SheetRow`, `SegmentButton`, `WLButtonStyle`, `QuietTextButton`, `GlyphCircle`, `SheetHeader`, `wlSheet`), plus a small `wlForm()` wrapper for system Forms. They were reached from **Settings › Commitments · preview**. *Update 3 Dec 2026 (`docs/HOME_V12.md`):* the Integrated Home (Figma page 83:6) is built; Sleep, Distraction blocking and Desk Lock are now their own Settings groups and the device tests are under **Settings › Advanced › Device tests**. Blocking, Health and Desk Lock screens still await final visuals.

## 1. Merge strategy

A real `git merge` (both histories preserved), not a squash or cherry-pick. Rules:

- **The RC wins** for alarm-engine fixes, data migration, and all UI styling and layout. Its Home, Settings, editor and design system are the base.
- **Commitments wins** for the new services, models, extensions and tests:
  - Desk Lock
  - Sleep, wind-down and Health
  - Blocking and the DeviceActivity monitor
  - Adherence
  - the DeskMac app
  - `PlatformAlarmBackend`
  - `DeskCheckIntent`
  - the commitments fields on `WakeSchedule`/`ArmedOccurrence`
- Where both sides changed the same logic (the Reconciler and AlarmEngine end paths), the RC fix was kept and **generalised** to commitments' per-commitment scoping, rather than one side being picked. Each case is listed in §3.

Eleven files were changed on both sides:

| File | Resolution |
|---|---|
| `Shared/Core/WakeModels.swift` | RC model + commitments fields. RC's fixed caps and option lists are replaced by the duration budget model (§4). `legacyDefaults` kept for migration. |
| `Shared/Core/Planner.swift` | RC's offset −1 loop (late start skip) kept verbatim; commitments' profile merge kept; spacing now `effectiveIntervalSeconds`. |
| `Shared/Core/Reconciler.swift` | Single tolerant `ArmedOccurrence` decoder: the two sides each added an `init(from:)`, now merged into one. RC's `endPlan`/`endTarget` kept, with commitments' `matching:` scope, `isSameCommitment` and scoped dismissal windows (§3). |
| `WakeLock/AlarmEngine.swift` | RC engine as the base. Added: Desk state, `activePhoneOccurrence`, the per-commitment end path, `configuration(...audible:)` and the budget. Details in §3. |
| `WakeLock/Views/HomeView.swift` | RC view. Adds the Desk session sheet, desk poll loop, pairing alert, and an "End at your Mac" primary action when only a Mac session is running or due. |
| `WakeLock/Views/ScheduleEditorView.swift` | RC view + one "Commitment" `SheetRowGroup`: type, end on, alarm mode with an opt-in alert, sound after, and bedtime. Locked while running. |
| `WakeLock/Views/SettingsView.swift` | RC view + `CommitmentsSettingsGroup`. Shows the effective spacing and mornings. |
| `WakeLock/SoundOption.swift` | RC silent legacy copies + commitments `AudibleSound`. |
| `WakeLock/Info.plist` | RC keys (`ITSAppUsesNonExemptEncryption=false`) + commitments keys (BGTask, `wakelock` URL scheme, Bonjour, camera, Health, local network). New `NSAlarmKitUsageDescription` that mentions sound and the Mac. |
| `WakeLock/WakeLockApp.swift` | Commitments version: `AlarmEngine.shared`, `DeskIntentBridge`, `onOpenURL`. The RC root view is unchanged. |
| `WakeLock.xcodeproj/project.pbxproj` | The RC project, then `scripts/add_v12_to_project.rb` (xcodeproj gem, idempotent). Details in §6. |

Commitments-only views that the RC Home and Settings no longer host now live in `WakeLock/Views/CommitmentsPreview.swift`:

- the bedtime check-in
- the Sleep, Blocking and Desk screens
- Consistency
- Device tests

`DeskViews`, `AdherenceView` and `SleepSettingsViews` were restyled to tokens only, not redesigned.

## 2. Conflicts that needed judgement

1. **Migration clamp versus longer durations.** The RC migration runs on every launch and clamped durations to 30 minutes and mornings to 2. That would silently undo a user's choice of 45 to 90 minutes. The clamp now uses the option maxima (`durationOptions.last`, `armAheadOptions.last`). The legacy-defaults → 15 minute upgrade and its banner are unchanged.
2. **"I'M UP" repeat-press guard.** This RC guard now applies to iPhone ends only. The Mac proof path has its own rate limiting.
3. **Verify-after-end.** The RC re-checked that *every* alerting alarm stopped. It now checks only `targets ∪ stop`. Otherwise ending a wake-up would retry against a Work Lock that must keep ringing.
4. **Alert configuration.** The RC's iOS 26.1 `Alert(title:secondaryButton:…)` has no stop button and was kept. The secondary button is "Open" (`OpenWakeLockIntent`) for iPhone sequences and "At desk" (`DeskCheckIntent`) for Desk Lock. Commitments' separate `alarmBudget(now:)` was removed in favour of `AlarmBudget` (§4).
5. **Tests that assumed a 30-minute default.** `CommitmentTests` and `DeskLockTests` now use an explicit `SequenceSettings(5, 30, 3)` fixture, so they test the same behaviour under the RC's 15-minute default.

## 3. Preserved RC fixes (diff-checked)

Every line the RC added to `Planner`, `Reconciler`, `WakeModels` and `AlarmEngine` (relative to the merge base) was checked against the merged files.

**Planner:** all RC lines are present verbatim.

**Elsewhere:** lines that differ were replaced on purpose. Each RC fix still holds:

| RC fix | Where | Status |
|---|---|---|
| No late start of an unarmed morning (offset −1 loop, skip if past) | Planner | Verbatim. Test `testUnrelatedRunningSessionDoesNotMakeAWakeUpStartLate` (V12) + RC tests. |
| `endPlan` cancels re-keyed copies of the ended sequence | Reconciler | Kept, now only copies where `isSameCommitment`. Test `testReKeyedCopyEndsButAnOverlappingOtherCommitmentDoesNot`. |
| Stop only the alert being ended ("Open stops only its alert") | Reconciler/AlarmEngine | Kept. `stop = alerting ∩ cancel`. |
| Imminent sequence never rolled back; partial primary at the limit | Reconciler `plan` | Kept. `forceFirstFuture` is true unless a running sequence already holds the budget. |
| `ensureStateLoaded` before upsert/end | AlarmEngine | Verbatim. |
| Upgrade migration to 15 min with a notice banner | AlarmEngine | Kept. Clamp widened (§2.1). |
| Silent legacy sound names | SoundOption | Verbatim. |
| `readSystem()` failure falls back to the last known list | AlarmEngine | Verbatim. |
| Arming runs as a background task | AlarmEngine | Verbatim. |
| Learned capacity expiry | AlarmEngine | Verbatim. It also feeds `AlarmBudget`. |
| Tolerant ledger decoding | Reconciler | Merged into one decoder. Test `testLedgerRecordDecodesTolerantlyWithNewFields`. |
| Untracked ringing alarms can be ended | Reconciler `endPlan` | Kept. With `untrackedScope`, the dismissal window is scoped to iPhone commitments overlapping the guess window; nil keeps the RC's unscoped behaviour. |
| I'M UP repeat-press guard | AlarmEngine | Kept for iPhone ends (§2.2). |
| BGAppRefresh top-up and reconciler | AlarmEngine | Unchanged. |

## 4. Durations and the alarm budget

**Durations are configurable.** The editor offers **5, 10, 15, 20, 30, 45, 60 and 90 minutes**, with 15 as the default (Settings › Vibration). Users can choose up to six times the old 15-minute length.

The constants are in `Shared/Core/WakeModels.swift`, and the owner can change them:

```swift
public enum AlarmLimits {
    public static let maxAlarmsPerSequence = 720   // per morning
    public static let maxPendingAlarms     = 720   // total scheduled in iOS
}
SequenceSettings.durationOptions = [5, 10, 15, 20, 30, 45, 60, 90]
SequenceSettings.armAheadOptions = [1, 2, 3]
```

The rules are pure functions, unit-tested in `V12IntegrationTests` and `PlannerTests`:

- **Per-morning cap → automatic wider spacing.** The effective spacing is `max(chosen, ceil(duration·60 / maxAlarmsPerSequence))`. At a 5 s spacing:
  - up to 60 minutes stays at 5 s (720 pulses);
  - 90 minutes widens to **8 s** (675 pulses).

  Settings › Vibration and the preview show the effective spacing with a note ("widened from 5 s"). The planner, the pulse preview and the Home pulse info all use the effective value.
- **Total pending cap → fewer mornings armed ahead.** Effective mornings = `max(1, min(chosen, maxPendingAlarms / pulsesPerMorning))`. For example:
  - 15 min at 5 s is 180 pulses, so 3 mornings fit;
  - 30 min is 360 pulses, so 2;
  - 60 min is 720 pulses, so 1.

  Settings shows "N mornings (chosen M)".
- **Rolling horizon prioritises the next morning.** `AlarmBudget.compute` does three things:
  1. It **reserves** the remaining future pulses of any running or imminent sequence.
  2. It asks only for occurrences starting within the effective horizon.
  3. It gives the reconciler `budget = min(need, cap − reserved)`, also limited by the learned iOS capacity.

  The reconciler fills occurrences in time order, so the next morning is always armed first. A later morning is added only when the whole of it fits. It is never armed partially at the expense of the next one.
- **The reconciler and BGAppRefresh top-up are unchanged.** As mornings pass, the freed budget arms the next ones on the next reconcile (app open, background refresh, alarm intent, end).
- `engine.budgetInfo` is published. Settings › Advanced › Device tests › *Alarm budget* shows:
  - spacing
  - pulses
  - mornings
  - cap
  - pulses held by a running sequence
  - the number of alarms in iOS
  - the learned limit

**Why 720?** AlarmKit's real maximum is undocumented, and 720 is a conservative starting point. Device test L1 measures the real maximum. Once it is known, set `maxPendingAlarms` a safe margin below it. `maxAlarmsPerSequence` depends on L2 (Watch mirroring).

### Device test L1: AlarmKit's real maximum (debug build)

1. Use a debug build on the iPhone, with no sequence in the next 2 hours.
2. Go to Settings › Advanced › Device tests › **Probe AlarmKit limit** and confirm.
3. The probe (`WakeLock/Dev/AlarmEngine+LimitProbe.swift`, `#if DEBUG`) schedules **silent** one-shot alarms 30 days ahead, 5 s apart. It continues until iOS throws `maximumLimitReached` (ceiling 4,000). It records the count in the log, then cancels everything it added and re-arms normally.
   - A test record in the ledger means a crash mid-probe is cleaned up on the next reconcile.
4. Read the result in Settings › Log ("LIMIT PROBE result: N").
5. Repeat once to confirm the number is stable.
6. Set `AlarmLimits.maxPendingAlarms` to about 90% of N.

### Device test L2: effect on Apple Watch mirroring

AlarmKit alerts are mirrored to a paired Watch, and very many pending alarms may slow or drop mirroring. With the Watch paired and on the wrist:

1. Set a sequence of 60 minutes at 5 s (720 pulses) starting in 3 minutes. Note whether **every** pulse taps the Watch, and how long after the iPhone each one arrives.
2. Repeat with 90 minutes (8 s spacing, 675 pulses).
3. Repeat at the L1 limit, if it is above 720, by temporarily raising both caps in a debug build.
4. Record:
   - missed taps
   - delay
   - Watch battery drain per hour
   - whether Stop on the Watch affects later pulses

   (It should not. Only I'M UP or the Mac ends a sequence.)
5. If mirroring degrades, lower `maxAlarmsPerSequence`. Spacing then widens automatically.

## 5. Feature status

None of the v1.2 work on this branch has been compiled or run yet: this Linux environment has no Swift toolchain or Xcode.

- **Implemented, untested:** the code is written, passes `scripts/swift_syntax_check.py`, and has XCTests where the logic is pure. The tests have not been executed.
- **Device-tested:** refers to earlier device runs on the source branches. Those runs need repeating on this merged build.

| Feature | Status | Notes / tests |
|---|---|---|
| Silent alarm sequence (haptics only) | **Implemented & device-tested** (RC) | Re-run RC device plan on this build. |
| Audible alarms (bundled `alert_audible.caf`, opt-in) | Implemented, untested | C2, C5. Commitments' device install was never launched. |
| Escalating alarms (silent → sound after N min) | Implemented, untested | C2. Test `testEscalationDelayHoldsAtWidenedSpacing`. |
| Dismiss on iPhone (Hold to end · I'M UP, Open) | **Implemented & device-tested** (RC) | Now scoped to iPhone commitments. Re-run C1. |
| Dismiss at Mac (Desk Lock code / LAN probe) | Implemented, untested | DL1 to DL10 and C3 need the DeskMac app on the owner's Mac. |
| Independent work-start alarms (Work Lock) | Implemented, untested | C1, C3, C4. Scoping is unit-tested. |
| Configurable duration 5 to 90 min, default 15 | Implemented, untested | Budget maths unit-tested. L1 and L2 on device. |
| Per-morning cap with automatic spacing; pending cap with fewer mornings armed | Implemented, untested | `V12IntegrationTests`. |
| Sleep schedule (weekday/weekend/custom bedtime per wake-up) | Implemented, untested | C6. **The circular wheel (`SleepWheel`) is compiled but not used** on this branch: the editor sets bedtime with a Bedtime toggle and a plain time picker. The wheel was on `feature/commitments` and was left out of the merge pending the Figma designs (FEATURE_AUDIT L1). |
| Target sleep duration and recommended bedtime | Implemented (logic), untested; **UI pending Figma** | `Shared/Core/SleepTarget.swift`, `AlarmEngine+Sleep` (`sleepTarget`, `setSleepTarget`, `tonight`). Target 6–10 h in 15-min steps (default 8 h); bedtime = wake − target unless overridden per schedule; reminders, check-in, adherence and blocking use the effective bedtime. `SleepTargetTests`. Set from Home (Sleep target sheet, moon drag) and Settings › Sleep since 3 Dec (`docs/HOME_V12.md`). |
| Sleep Focus | Guidance only | iOS has no public API to turn Sleep Focus on or off. The app explains how to set it up in Settings. |
| Wind-down reminders | Implemented, untested | C7. |
| Bedtime check-in | **Removed 3 Dec 2026** (owner: phone stays outside the bedroom) | Bedtime is verified from Apple Health only; old check-in records still decode. C8 updated. |
| Health bedtime verification | Implemented, untested | C14. Needs the HealthKit entitlement build. |
| Scheduled distraction blocking (FamilyControls + DeviceActivity monitor) | Implemented, untested | C13. Needs the Family Controls entitlement, which for distribution must first be approved (§8). |
| Monthly adherence calendar and streaks | Implemented, untested | C9. Home streak card → Sleep record (Figma 86:542); also Settings › Sleep › Sleep record. Separate bed and wake streaks. |
| Missed and override records | Implemented, untested | C10, C11. |
| Upgrade migration (v1.0/1.1 → 1.2, 15 min notice) | Implemented (RC device-tested for 1.1→RC) | C0. The rules are unit-tested (`EngineRulesTests`: 45 to 90 min survive relaunch, legacy 30/3 → 15/2 once, stale sound → silent); still check on device. |
| Final visual design of the new screens | **Not implemented** | Awaits Figma approval. |
| Home streak strip and bedtime card (commitments Home) | **Built on `feature/commitments`, left out of this merge** | `HomeView.consistencyStrip` and `bedtimeCard` exist on `feature/commitments` (`c9a1022`) and were deliberately not carried into the RC Home until the Figma designs are approved. Their services are here. *3 Dec 2026:* replaced by the Integrated Home (dial, streak card, Last night card; no check-in), `docs/HOME_V12.md`. |

### 5a. Target sleep and recommended bedtime: rules (logic only, UI pending Figma)

- **Target:** default 8 h; 6–10 h in 15-min steps; 7–9 h flagged healthy. Stored as `sleepTarget.v1`.
- **Recommended bedtime** = wake − target as a clock time, wrapping midnight (4:45 → 20:45; 6:30 − 7 h 45 → 22:45; 0:30 → 16:30 the evening before).
- **Per schedule:** `bedtimeMode` is `.recommended` (follows wake − target) or `.manual` (fixed time).
  - A schedule saved with a bedtime before this change counts as manual.
  - A dragged bedtime derives target = wake − bedtime (mod 24 h). It is rejected outside 6–10 h.
- **Edits through the current editor** (`AlarmEngine.upsert` → `sleepAdjusted`): the bedtime stays recommended when the user did not change it, and moves with the new wake time. Any other bedtime becomes a manual override.
- **Tonight** (`SleepPlan.nextNight`): the earliest enabled **wake-up** due within 24 h. Work Lock sessions are ignored, even when earlier. It returns nil when no wake-up is due, and marks "bedtime passed" between bedtime and wake.
- **Daylight saving:** recommended bedtimes are clock times, like manual ones. On a DST night the real night is 1 h shorter or longer.
- **Reminders:** wind-down = bedtime − offset; reminders also fire at bedtime. They are rebuilt on every reconcile (wake-time edits) and on `setSleepTarget`. `WindDownSettings.bedtimeOffsetOptions = [15, 30, 45, 60]`, default 30, are for the new screens. The existing Settings screen still offers 5–90 min with two reminders (default 30 and 10).
- **Migration (once):** a bedtime saved before this change becomes manual. A wake-up without a bedtime gets a recommended bedtime **only if wind-down reminders are on**. Users who never enabled them get no new notifications.

## 6. Project and targets

`scripts/add_v12_to_project.rb` is run on the RC `project.pbxproj`. It is idempotent. Run it with `gem install xcodeproj`, then `ruby scripts/add_v12_to_project.rb`. It adds:

- **WakeLock** (iOS app):
  - all commitments and new sources (34 sources, no duplicates)
  - `alert_audible.caf`
  - `CODE_SIGN_ENTITLEMENTS = $(WAKELOCK_APP_ENTITLEMENTS)`
- **WakeLockWidget:** `DeskCheckIntent.swift`, needed for the Live Activity "At desk" button.
- **WakeLockActivityMonitor** (new DeviceActivity monitor extension):
  - bundle ID `$(WAKELOCK_BUNDLE_ID).activitymonitor`
  - iOS 26.1
  - FamilyControls, ManagedSettings and DeviceActivity, linked SDK-relative
  - embedded in the app
  - `$(WAKELOCK_MONITOR_ENTITLEMENTS)`
  - its own `PrivacyInfo.xcprivacy` (UserDefaults 1C8F.1, App Group)
- **Tests:** the SwiftPM target `WakeLockCoreTests` (`swift test`) covers the pure core. The Xcode project has no separate test target, as on the RC.
- **WakeLockDesk** (macOS, separate project `DeskMac/WakeLockDesk.xcodeproj`): adds `PrivacyInfo.xcprivacy` (no required-reason APIs) and changes the Cocoa link to SDK-relative.
- **Entitlements.** These are opt-in through `Config/Signing.xcconfig`, so the RC still builds with a free team:
  - `Config/WakeLock.entitlements`: Family Controls, HealthKit, App Group
  - `Config/ActivityMonitor.entitlements`: Family Controls, App Group
- The app's `PrivacyInfo.xcprivacy` gains the 1C8F.1 reason (App Group defaults).
- Version: `MARKETING_VERSION 1.2`, `CURRENT_PROJECT_VERSION 4`.

## 7. Owner's Mac test plan

From the repo root on the Mac, on `feature/v1.2-on-rc`:

```bash
git fetch && git switch feature/v1.2-on-rc
./scripts/rc_check.sh            # swift test, iOS simulator build, target list, DeskMac build
./scripts/rc_check.sh device     # + install on the connected iPhone
```

`rc_check.sh` now also:

- lists the Xcode targets (expect WakeLock, WakeLockWidget and WakeLockActivityMonitor);
- builds the Mac companion unsigned.

Paste any `error:` lines back to Claude. Expect a first round of compile fixes: this merge has never been compiled.

Then:

1. **Free-team build (no capabilities):**
   - leave `WAKELOCK_*_ENTITLEMENTS` empty;
   - test C0 (install over the RC), the RC device plan, C1 to C5 and L1/L2;
   - Blocking and Health show "Needs build".
2. **Capability build:**
   - set the entitlement variables in `Config/Signing.xcconfig` (see BLOCKING.md);
   - development-signed Family Controls works without Apple's distribution approval;
   - test C13 (blocking) and C14 (Health).
3. **Mac:**
   - run the WakeLockDesk app and pair it (Settings › Desk Lock);
   - then run DL1 to DL10, and C3.

These device tests are reached from **Settings › Advanced › Device tests** (restored 3 Dec 2026; TESTING.md matches again). The sleep record is on Home (streak card) and in Settings › Sleep.

## 8. Family Controls distribution approval (manual, by the owner)

Claude has **not** applied and must not. Development builds can use Family Controls on the owner's devices without approval. TestFlight and the App Store need Apple's distribution entitlement:

1. Sign in at developer.apple.com with the Account Holder role.
2. Request the **Family Controls (Distribution)** entitlement on Apple's request form (Contact Us / entitlement request, "Family Controls"). Apply for the app's bundle ID **and** the `.activitymonitor` extension's bundle ID.
3. Describe the use: "User-initiated self-restriction of distracting apps during a user-chosen schedule (bedtime / work start); the user picks apps with FamilyActivityPicker; no data leaves the device."
4. Wait for Apple's email. This usually takes days to weeks.
5. Once approved, go to Certificates, Identifiers & Profiles › Identifiers, open each identifier, and confirm Family Controls (Distribution) is enabled. Regenerate the distribution provisioning profiles.
6. Set the entitlement variables for Release and archive. (No App Store submission is part of this branch.)

## 9. Risks

- **Never compiled.** The merge passes only the syntax check. Type errors are likely in AlarmEngine, the views and the pbxproj wiring.
- **Legacy unscoped dismissal windows.** A ledger record from 1.1 or the RC has no `scheduleIDs`, so any overlapping unscoped window ends it.
  - Mitigation: schedule-ID adoption on the first reconcile after upgrade.
  - Residual risk: an alarm ringing during the upgrade itself.
- **720 total cap.**
  - A 60-minute morning arms only 1 morning ahead.
  - While today's sequence runs, tomorrow's waits for the reserved pulses to free up. It is armed on the next reconcile: after the end, or at the BGAppRefresh top-up.
  - If the phone stays off WakeLock for a whole day *and* background refresh does not run, the next morning may not be armed. Home's coverage warning shows this.
  - Raise the cap after L1.
- **Watch mirroring at large counts** is unknown (L2).
- **Audible sound and the ring/silent switch:** behaviour on iPhone and Watch is unverified (C2).
- **App intents on the lock screen:** "At desk" and "Open" run `LiveActivityIntent`s. Whether they run without unlocking varies by iOS 26.x point release (DL3).
- **DeskMac:** the idle check (`CGEventSource`) and launch at login need testing on the owner's macOS version. The Mac app's privacy manifest declares no required-reason APIs, so re-check this if file timestamp or uptime APIs are added.
- **Export compliance:** `ITSAppUsesNonExemptEncryption = false` is kept. Desk Lock pairing uses HMAC with CryptoKit over the LAN (authentication only, standard system crypto), which normally stays exempt. The owner should confirm this in App Store Connect before any submission.
- **Visuals:** the commitments screens are functional placeholders on Signature tokens until the Figma designs are approved.
