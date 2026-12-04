# D2 · Sleep

Direction 2 sleep editor ("the dial is the editor for Sleep + Wake"). Branch `d2/sleep`.

## Screens ↔ Figma (file UbA3K4rpzwdduaT1AcSQWE)

| View | Figma | Notes |
|---|---|---|
| `D2SleepScreen` | D2 · 3a 54:6406, 3c weekend 54:6652, 3d SE 54:6778; D1 S01 52:2288, S03 54:1361 | Header "‹ Plan", "Sleep", Weekdays/Weekend; dial; tiles Wind down · Bedtime · Wake; group Sleep target (−/+) · Wind down › · Bedtime reminder · WakeLock (Silent · 15 min) › |
| `D2SleepDial` | 3a "Day dial · 24 h", 3b 54:6538, S02 54:1167 | 44-pt moon/sun handles, inner wind-down band, sleep-opportunity arc, other alarms as marks, dashed ghost while dragging, 5-min snap + selection haptic |
| `D2SleepWakeReview` | 3b / S02 | old → new rows (Wake, Bedtime, Wind down), warning card per alarm that now starts before the new wake, "Release to review", Save / Cancel |
| `D2SleepDialList` | 1h pattern (DialAccessibility) | Ordered list at accessibility text sizes or with VoiceOver: Wind down → Bedtime → Wake → Sleep opportunity, 44-pt earlier/later buttons, adjustable actions |
| `D2SleepMoreSection` | S01b 52:2482 | Bedtime mode (Recommended / My own bedtime) + each night, Bedtime countdown, Bedtime blocking, Apple Health, Sleep Focus help |
| `D2SleepRemindersSheet` | 3a "Wind down" row, S01b reminders | Off / 15 / 30 / 45 / 60, At bedtime, Bedtime countdown, "No check-in", each night, notification preview (exact `WindDown.reminders` output) |
| `D2BedtimeUnlockView` / `D2BedtimeUnlockSheet` | A3 Emergency, LI/Hold to Confirm 5:123 (Emergency) | Bedtime blocking emergency unlock |
| `D2SleepTonightCard` | S04 54:1555 "TONIGHT" rows | Today's sleep summary → opens the editor |
| `D2LastNightRow` | v1.2 85:183 | Health-only "Last night" |

Pure logic: `Shared/Core/D2/SleepEditor.swift` (tests: `Tests/WakeLockCoreTests/D2SleepTests.swift`, 19).
Engine writes: `D2EngineAdapter+Sleep.swift` (`D2SleepActions`) only — existing APIs.

## Integration (integrator)

1. `ruby scripts/add_d2_to_project.rb` (adds the 7 Swift files here + `Shared/Core/D2/SleepEditor.swift`; the test file belongs to the SPM test target only).
2. `D2RootView.swift`:
   - add `case sleep(SleepNightGroup?)` to `D2Route` (SleepNightGroup is Hashable).
   - `destination(_:)`: `case .sleep(let g): D2SleepScreen(initialGroup: g, backTitle: <"Plan" or "Today">, addAlarm: { sheet = .newSchedule }, editAlarm: { sheet = .editSchedule($0) }, openRecord: { appendToCurrentPath(.adherence) })`. Presentation: **push** on the current tab's stack, tab bar **visible** (NavState unchanged; Settings is the only route that hides tabs).
   - `D2Sheet`: add `case bedtimeUnlock` (id `"bedtimeUnlock"`) → `D2BedtimeUnlockSheet { sheet = nil }`; keep `.sleepTarget` / `.reminders` for the v1.2 sheets or map them to `D2SleepScreen` / `D2SleepRemindersSheet()`.
3. Plan (2a–2i): the Sleep / Wake row pushes `.sleep(nil)` (or `.sleep(.weekend)` from a weekend row). Replace `PlanPlaceholderView`'s "Sleep target and bedtime" / "Wind-down reminders" buttons with that push.
4. Today: place `D2SleepTonightCard(now:openEditor: { path.append(.sleep(nil)) }, addAlarm: { sheet = .newSchedule })` under the hero (evening). Lights-out hero copy stays in `TodayResolver`.
5. Emergency hub (`D2EmergencyHubSheet`, Alarm area): when `D2BedtimeUnlock.isAvailable`, embed `D2BedtimeUnlockView(onUnlocked: nil)` and drop the line "Bedtime blocking has its own emergency unlock in Settings › Distraction blocking." Today must show its "Emergency" entry whenever `D2BedtimeUnlock.isAvailable` too (add `|| D2BedtimeUnlock.isAvailable` where Today reads `state.showsEmergency || nav.showsEmergency`, or feed it into `NavInputs`).
6. Settings (`SettingsView`, v1.2): under D2 the Health / blocking / Sleep Focus sections also live in Sleep › More. Keep them in Settings for the v1.2 Home; optionally replace the v1.2 `BlockingSection` emergency button with `D2BedtimeUnlockView()` (fixes the same accessibility bug there).

## Flags

None new. Nothing here depends on `focusCommitments` (the Figma 3b ratchet line "Committed asks you to confirm, then waits 60 s" is NOT shown: there is no strictness on Sleep in the engine). The 3b auto-move of Desk Lock / Deep Work is NOT implemented: the engine has no linked commitments, so the review only warns and says to change it in Plan.

## Behaviour notes

- Weekdays/Weekend = the earliest enabled repeating wake-up on Mon–Fri / Sat–Sun (existing model: separate alarms). An alarm on both shows "also rings on …; changes apply to those mornings too".
- Bedtime handle release = v1.2 Home moon: recommended → target (15-min steps, every night); own bedtime → manual bedtime. Clamped to 6–10 h while dragging. Step buttons/VoiceOver use 15 min in recommended mode (a 5-min step would round back), 5 min for an own bedtime.
- Wake handle keeps the sleep opportunity; Save calls `upsert` (reconcile re-arms). Disabled while the alarm runs or is ≤ 60 s away (rechecked on Save).
- Inline "Bedtime reminder" and target stepper write immediately; the Reminders sheet has Save.
- Times: `D2Format` with the device's 12/24-h style. Copy: "Sleep opportunity", "Lights out" (state), "Bedtime" (setting); no "!".

## Not compiled here (check in Xcode)

`swiftc -parse` only. APIs to verify: `sensoryFeedback(.selection, trigger:)` on `ClockTime`; `.gesture(_:including:)`; `accessibilityVoiceOverEnabled`; `NavigationLink { } label: { }` inside a `NavigationStack(path:)`; `familyActivityPicker` on a Button in a VStack; memberwise inits of views with `@State private` defaults; `ViewThatFits`.

## Device tests

1. Drag moon (recommended): target changes in 15-min steps; manual: bedtime changes in 5 min; haptic each step.
2. Drag sun: centre "Wake · keeps 8h 30m"; release → review; Save → alarm re-armed at the new time (readiness row, Settings › Diagnostics); Cancel restores.
3. Start a test alarm, open Sleep: sun disabled with the note.
4. VoiceOver: list replaces the dial; Bedtime/Wake adjustable; Wake change shows Save.
5. AX5 text: header/tiles stack, nothing clips.
6. Bedtime blocking active: Emergency → hold 3 s unlocks; VoiceOver double-tap → alert → "Confirm emergency" unlocks; attendance shows override.
7. Reminders: each option schedules the right notification (preview text matches the delivered one); countdown toggle starts/ends the Live Activity.
8. 24-hour device: dial labels "00"/"12", times "19:30".
