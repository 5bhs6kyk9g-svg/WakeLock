# Direction 2 · "more" area: Settings, Desk Lock, failure states, Focus, Creator

Branch `d2/more` (from `feature/d2-ui`). D2 reuses the D1 frames on page 05 for these screens (shared-screens board `55:4961`). Pure logic lives in `Shared/Core/D2/More*.swift`, with tests in `Tests/WakeLockCoreTests/D2MoreTests.swift`. Views live in this folder.

## Screens ↔ Figma

| Screen | Figma (page 05) | View | Logic |
|---|---|---|---|
| Settings | S1 `54:6893` | `Settings/D2SettingsView` | `MoreSettings` |
| Subscription | S2 `54:6995` | `Settings/D2SubscriptionView` (only when `SubscriptionStore.isActive`) | `MoreSettings.subscriptionValue` |
| Permissions & readiness | S3 `54:7041` | `Settings/D2ReadinessListView` | `MoreReadiness` |
| Desk Lock configuration | 10 `54:7682` | `Desk/D2DeskSettingsView` | `MoreDesk.proofLines` |
| Mac pairing | 11 `54:7766` | `Desk/D2MacPairingSheet` | (engine) |
| Desk pending | 12 `54:7819` | `Desk/D2DeskTodayCard` (before the start), `Desk/D2DeskSessionView` (takeover) | `MoreDesk` |
| Desk scanner | 12b `69:3945` | `Desk/D2DeskScannerSheet` | (engine) |
| Desk confirmed | 13 `54:7914` | `D2DeskSessionView` | `MoreDesk` |
| Desk missed | 14 `54:7995` | `D2DeskSessionView`, `D2DeskTodayCard` | `MoreDesk` |
| Failure banners F1–F6 | `55:4138` … `55:4539`, SE `55:4823` | `Failure/D2FailureBanner`, `D2FailureBannerSlot` | `MoreFailures` |
| Focus 15 / 17 / 18a / 18b / 19 | `55:5270` … `56:3638` | `Focus/D2FocusViews` (flag) | `MoreFocusExit`, `MoreFocusSession` |
| Creator window C1a / 07 / C5 | `51:1496`, `53:1523` | `Creator/D2CreatorWindowView` (flag) | `MoreCreatorWindow` |

Copy sources: the GLOSSARY, the GUIDANCE owner lines (used verbatim) and the D1 frame copy.

During this phase the Figma MCP hit its plan rate limit after S1. The copy for S2, S3, 10–14, 15–19, F1–F6, C1a and C5 was taken from the scripts that generated those frames (scratchpad `lockin/d1c`, `d1s/b5–b7`). Before release, compare it against Figma.

## Settings: every v1.2 item and where it lives now

The v1.2 `SettingsView` is unchanged. It is still used when "Direction 2 interface" is off. `D2SettingsView` has exactly five groups.

| v1.2 item | D2 location |
|---|---|
| Sequence › Vibration | Commitment defaults › Alarm › Vibration (same `VibrationView`) |
| Sequence › Mornings kept armed, and its note | Commitment defaults › Alarm |
| Readiness › Readiness (sheet) | Permissions & readiness › Readiness (S3 list). The old sheet is kept as "Arming details" (pulses, Verify now, Silent Mode). |
| Readiness › Test alarm | Permissions & readiness › Test alarm, plus the button on the S3 page |
| Setup › Alarms permission | S3 › Alarms row: fix "Allow" or "Open Settings" |
| Setup › Notifications | S3 › Notifications row: fix "Allow" or "Open Settings" |
| Setup › Apple Watch setup | S3 › "Apple Watch checklist" link. No status row: delivery to the Watch is not verifiable. |
| Sleep › Sleep target | Commitment defaults › Sleep › Sleep target |
| Sleep › Wind-down & reminders | Commitment defaults › Wind down (`RemindersSheet`) |
| Sleep › Bedtime countdown | Commitment defaults › Sleep › Bedtime countdown. Also S3 › Live Activities. |
| Sleep › Sleep record | Commitment defaults › Sleep › Sleep record |
| Sleep › Apple Health | Commitment defaults › Sleep › Apple Health. Also S3 › Apple Health. |
| Sleep › Sleep Focus | Commitment defaults › Sleep › Sleep Focus |
| Distraction blocking (including the bedtime emergency unlock) | Commitment defaults › Blocking (same `BlockingPreviewScreen`). Also S3 › Screen Time. |
| Desk Lock › Paired Macs: pair, unpair, check connection, attendance, Desk Lock test | Commitment defaults › Desk Lock (`D2DeskSettingsView`): all of these, plus the Desk Lock times. Also S3 › Mac pairing. |
| Safety › Resume arming | Emergency & safety › Resume arming (actionable only while paused) |
| Safety › Emergency disarm | Emergency & safety › Emergency (same `EmergencyDisarmView`, `.allFuture`) |
| Safety › About WakeLock | About & help › About |
| Today › Daily philosophy | Commitment defaults › Daily philosophy (default ON) |
| (new) Guidance lines | Commitment defaults › Guidance lines (default ON; critical warnings always show) |
| Help › Support, Privacy Policy | About & help › Help & privacy |
| Advanced › Direction 2 interface | About & help › About › Interface |
| Advanced › Device tests | About & help › About › Developer, **DEBUG builds only** |
| Footer "If WakeLock won't open…" | About page footnote |
| About › Troubleshooting log | About › Diagnostics (diagnostics sit behind About) |
| About › Show introduction again | About › Interface |
| Device tests › Quick test | Test alarm (release) |
| Device tests › Desk Lock test | Desk Lock › Test Desk Lock (release; a user readiness check, like Test alarm) |
| Device tests › Escalation, Overlap, Alarm budget, engine hooks, limit probe | DEBUG only (NAVIGATION: "tests DEBUG only") |
| (new) Subscription | Account & subscription. It reads "Not offered yet" while `SubscriptionStore.isActive` is false. |
| (new) Strictness default | Commitment defaults, only with `UIFlags.focusCommitments` |

## Integration (for the integrator)

Do not edit `D2RootView.swift` from this branch. Apply the following in `WakeLock/D2/Shell/D2RootView.swift`:

1. **Settings (pushed; the tab bar is already hidden by `NavPolicy`).** In `destination(_:)`, change
   `case .settings: SettingsView()` to `case .settings: D2SettingsView()`.

2. **Readiness sheet (optional, recommended).** In `sheetView(_:)`, change
   `case .readiness: ReadinessView()` to:
   ```swift
   case .readiness: NavigationStack { D2ReadinessListView() }
   ```
   The old sheet stays one tap away as "Arming details".

3. **Desk Lock takeover.**
   - Add `@State private var deskTakeover = false`.
   - In `enterTakeover()`, add:
     ```swift
     deskTakeover = D2EngineAdapter.deskTakeoverApplies(engine, now: Date())
     ```
   - In `takeover(now:)`, wrap the existing body:
     ```swift
     if deskTakeover && engine.activePhoneOccurrence(now: now) == nil && !engine.untrackedRinging {
         D2DeskSessionView(onMinimise: nil, onDone: { deskTakeover = false; takeoverLatched = false; tab = .today })
     } else {
         /* existing HomeView + "Back to Today" inset, unchanged */
     }
     ```
   - `D2DeskSessionView` runs `engine.deskPollLoop()` itself. Its "Back to Today" replaces the shell inset.
   - Behaviour that does not change:
     - A wake alarm, Work Lock ("I'M HERE") or untracked alarms always get the existing Home.
     - Quick tests are unchanged.
   - Pairing confirmation:
     - The `pendingPairing` alert lives on the tabs and stays as is.
     - Pairing is refused during a session anyway.
   - `UIFlags.deskMinimise` (OFF). When it is turned on:
     - pass `onMinimise: { deskMinimised = true; takeoverLatched = false }`;
     - feed `deskMinimised` into `NavInputs` (the adapter passes `false` today);
     - show `D2DeskPinnedBar(now:restore:)` as the `.deskRinging` pinned accessory.

4. **Today (owned by the Today agent; these are the hooks to add).**
   - Failure banner: put `D2FailureBannerSlot(now: now, openReadiness: { sheet = .readiness })` at the top of Today, above the hero. It shows one banner (the most urgent) and nothing when all is well.
   - Desk card: put `D2DeskTodayCard(now: now)` under the hero. It shows pending (frame 12) within the hour before a Desk Lock, and today's missed one (frame 14).
   - Guidance lines setting: hide only non-critical lines.
     ```swift
     @AppStorage(MoreSettings.guidanceEnabledKey) private var guidanceLines = MoreSettings.guidanceDefault
     let critical = state.action.map { $0 != .reviewTomorrow } ?? false
     if MoreSettings.showsGuidance(isCritical: critical, enabled: guidanceLines) { LIGuidanceLine(…) }
     ```
     The lights-out warning ("Run test alarm"), "Arm now", "Resume arming" and "Open iOS Settings" always show.

5. **Focus and Creator (`UIFlags.focusCommitments`, `UIFlags.creatorWindows`, both OFF).**
   - With a flag off, each view renders `D2FlagOffNotice`.
   - When the Day engine exists, how to present each view:
     - Flexible / Committed: `D2FocusSessionView(session:onEnd:onEmergency:)` as the Today hero.
     - Locked In: `D2FocusSessionView` in `NavPolicy .immersive`. The shell keeps the "Plan · Progress" control.
     - `D2FocusEndEarlySheet` is presented internally.
     - `D2FocusCompleteView`.
     - `D2FocusConfigView(onSave:)`, pushed from Plan.
     - `D2CreatorWindowView(window:onLeaveNow:onPublished:)` as the Today hero.
   - `onEmergency` should open the shell's Emergency sheet.

6. **Xcode project.** Run `ruby scripts/add_d2_to_project.rb`. It picks up `WakeLock/D2/More/**` and `Shared/Core/D2/More*.swift`.

## Flags

| Flag | Used here |
|---|---|
| `deskMinimise` (OFF) | "Minimise to Today" in `D2DeskSessionView`, and `D2DeskPinnedBar` |
| `focusCommitments` (OFF) | Focus views, the Settings › Strictness row, and the reminders-only banner input |
| `creatorWindows` (OFF) | Creator view, and the reminders-only banner input |
| `direction2` | Toggle in About › Interface |

The Creator Browser (Phase 4) is **not** implemented here.

## Behaviour notes for the owner

- **Desk override hold: 3 s (owner decision, 5 Dec 2026).**
  - The Desk Lock "Emergency" opens the EXISTING `OverrideSheet`, now with a **3 s** hold (`HoldPurpose.emergency.seconds`), like every other emergency hold. The engine call (`emergencyOverride(expectKey:)`) is unchanged.
  - VoiceOver / Switch Control: the "Override now" action (and double-tap) opens a confirmation alert before acting.
- **5-min grace; late ≠ missed (display only).**
  - Confirmations up to 5 min after the Desk Lock time read "confirmed". Later ones, while the pulses still run, read "late": they are still recorded as kept (`.atDesk`) with their time.
  - "Missed" is only what the engine records when the pulses run out (`recordMissedSessions`).
  - After that, a code can no longer be entered (engine), so frame 14's "confirm now = late" is offered only while the pulses still run.
- **"Start Deep Work on arrival" (frame 10) is not shown.** It needs the Day engine.
- **Emergency subtitle.** S1's "Pause all alarms and locks. Recorded." is reworded to what production does: "Stops every WakeLock alarm and pauses arming. Recorded." Blocking keeps its own unlock.
- **Time zone (F6).**
  - Only "Keep local time" is offered: the engine re-arms in local time. "Keep home time" has no engine support.
  - On first run the current zone is stored silently (`d2.acknowledgedTimeZone`).
- **Reminders only (F3).** The banner shows only when this build lacks Family Controls **and** a locking feature is on (a flag, or bedtime blocking switched on).
- **Device tests in release.** In the D2 Settings, release builds no longer show the Escalation test, the Overlap test or the Alarm budget readout. They are DEBUG-only, per NAVIGATION. The v1.2 Settings (Direction 2 off) still shows them.
- **"Revoked" state.** It is used only with evidence: Screen Time when blocking was on and access is gone, and Live Activities when the countdown is on but iOS disallows it. Health read access can't be detected (HealthKit hides it).

## Not compiled here: APIs to check in Xcode

Everything passes `swiftc -parse`; nothing is type-checked. Check these in Xcode:
- `navigationDestination(item:destination:)` (iOS 17) in `D2ReadinessListView`.
- `manageSubscriptionsSheet(isPresented:)` (StoreKit).
- `.fontWeight(.light)` applied after `.liFont(.titleL)`, to keep Dynamic Type.
- `TextField(axis: .vertical)` in the pairing sheet.
- `LISheet` with a `footer:` trailing closure in `D2FocusEndEarlySheet`.
- `ForEach` over `Array(enumerated())` with `id: \.element` / `\.offset`.
- `if let phase` shorthand on a computed property in `D2DeskTodayCard`.

## Device tests to run

1. Settings: the gear pushes D2 Settings and the tab bar hides.
   - Every row opens its target (see the map above).
   - The "Direction 2 interface" toggle switches to the v1.2 Home.
   - A release build shows no Device tests.
2. S3:
   - Revoke Alarms → the Alarms row reads Needs action and "Open Settings" works.
   - Revoke Screen Time with blocking on → the row reads Revoked, and "Restore access" re-requests access.
   - Turn off Live Activities → the row reads Revoked.
3. Desk Lock, with a paired Mac.
   - Run Desk Lock › Test Desk Lock. The D2 takeover should show:
     - the pending/on-time hero;
     - the 5-min grace countdown;
     - Scan → confirmed (frame 13) → "Back to Today".
   - Repeat and confirm after 5 min → reads late, not missed.
   - Let a real session run out → frame 14 on Today.
   - Overlap test (DEBUG): the wake alarm must get the existing Home first.
4. F4: during a Desk session, put the Mac off the network → banner and link line; "Enter code" works offline.
5. F6: change the time zone in iOS Settings → banner; "Keep local time" clears it; the arming line is correct.
6. Accessibility:
   - AX5 text: rows stack, nothing clips.
   - VoiceOver reads each readiness row as "Title, state. Detail."
   - Every hold has its named action and confirmation.
