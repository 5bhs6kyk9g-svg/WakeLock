# D2 · Today (dial-first home)

Branch `d2/today`. Replaces `TodayPlaceholderView` (WakeLock/D2/Screens/D2Placeholders.swift).

## Screens ↔ Figma (file UbA3K4rpzwdduaT1AcSQWE, page 06, section 51:1157)

| Frame | Node | State (`TodayScreenKind`) | Shown when |
|---|---|---|---|
| 1a free / default | 52:1088 | `.free` (`.dayDone` = "ALL KEPT") | always available |
| 1b morning after wake | 52:1211 | `.morning` | I'M UP recorded today (attendance, method iphone): 60 min, or until a pending Desk Lock starts (≤ 3 h) |
| 1c wind down | 52:1336 | `.windDown` | wind-down window of tonight's plan |
| 1d lights out, test confirmed | 52:1468 | `.lightsOut(wristConfirmed: true)` | `engine.wristStatus` is `.confirmed` (user-confirmed, current) |
| 1d-b lights out, not confirmed | 68:6194 | `.lightsOut(wristConfirmed: false)` | otherwise: GLOSSARY warning + "Run test alarm" |
| 1e Committed focus | 53:233 | `.focus(.committed / .flexible)` | **`UIFlags.focusCommitments` only** |
| 1f Locked In | 53:365 | `.lockedIn` | **`UIFlags.focusCommitments` only** |
| 1g Creator window | 53:428 | `.creator` | **`UIFlags.creatorWindows` only** |
| 1h large text / VoiceOver | 53:561 | ordered list (`TodayOrderedList`) | accessibility text sizes or VoiceOver (`DialListModel.prefersList`) |
| 1i SE 375 | 53:635 | same as 1a | dial shrinks to ≈ 240 pt on short screens |

Alarm problems (not armed / paused / off) take the dial centre with their one action (`.alarmProblem`).

## Files

- `Shared/Core/D2/TodayScreen.swift` (pure, tested in `Tests/WakeLockCoreTests/D2TodayTests.swift`):
  `TodayFeatureFlags`, `TodayScreenInputs`, `TodayScreenResolver.resolve` → `TodayScreenModel`,
  `DialLegend` (compact legend + long-press explanation), `TodayOrderedList` (1h).
  Wraps `TodayResolver` (unchanged); focus / creator / custom items are dropped before resolving when
  their flags are off.
- `LIDayDial.swift`: the 24-h dial view drawing `DayDialModel` (bezel, track, hour ticks, 12AM/12PM,
  wind-down arc, sleep band, arcs ≥ 30 min, ticks, notches, now hand, centre content, moon/sun handles).
- `TodayScreenView.swift`: the screen from a model (dial layout + list layout), legend, explainer,
  reveal-tabs control. No engine access (previews use it).
- `TodayView.swift`: the engine-backed entry view.
- `TodayRoutes.swift`: navigation closures + `TodayRoutes.shell(...)` for the phase-1 shell.
- `D2EngineAdapter+Today.swift`: attendance join, morning time, wrist date, kept count, bedtime drag.
- `TodaySamples.swift` (DEBUG): SAMPLE previews for every frame.

## Integration (shell, `D2RootView.swift`)

Replace the Today case in `tabs(nav:now:)`:

```swift
case .today:
    NavigationStack(path: $todayPath) {
        TodayView(now: now, nav: nav,
                  routes: .shell(sheet: $sheet, path: $todayPath,
                                 openClassicHome: { showClassicHome = true }))
            .navigationDestination(for: D2Route.self, destination: destination)
    }
```

Then delete `TodayPlaceholderView` from `D2Placeholders.swift` (keep `D2Header` and the rest) and run
`ruby scripts/add_d2_to_project.rb` to add the new files. Presentation: tab root (NavState
`.tabs`, tab bar visible; dimmed at lights out; `.collapsed` in Locked In once focus exists).

When the Alarm area lands, override `routes.runTestAlarm` (its test flow, ending in "It reached my
Watch" → `engine.confirmWristDelivery`) and `routes.openEmergency` (its consequence sheet).

## Signature interaction and legend

- **Wind down (1c):** drag the moon (bedtime) or the sun (wake), snapping to 5 min; the sleep band and
  wind-down arc follow live. Releasing the moon commits through the same engine calls as the v1.2
  Home dial (`SleepPlan.drag` validation → `setManualBedtime` / `setSleepTarget` /
  `useRecommendedBedtime`). Releasing the sun opens the existing schedule editor with the new time
  (`routes.reviewWakeChange`); nothing is saved until the person saves there.
- **Reading the dial (REVIEW #13):** a compact legend line under the dial ("Sleep · 30 min+ · Under
  30 min" with marks, only for what is drawn); tapping it or long-pressing the ring opens "Reading
  the dial", which explains each mark and names every arc and tick with its times. VoiceOver: the
  "Explain the dial" action (but VoiceOver gets the ordered list anyway).

## Flags

`UIFlags.focusCommitments` (1e, 1f, quick action "Lock in · 60 min Focus"), `UIFlags.creatorWindows`
(1g), `d2.dailyPhilosophy.enabled` (philosophy, free states only). All later-phase flags are OFF, so
Today shows only the alarm, sleep and Desk states that exist in v1.2.

## APIs not verified (no iOS SDK here; every file passes `swiftc -parse` only)

- `onLongPressGesture(minimumDuration:perform:onPressingChanged:)`, `.coordinateSpace(.named(_:))`,
  `DragGesture(coordinateSpace: .named(_:))` (iOS 17).
- `@Environment(\.accessibilityVoiceOverEnabled)`, `DynamicTypeSize.isAccessibilitySize`.
- `#Preview(_:traits: .fixedLayout(width:height:))`.
- Generic `LIDayDial<Centre>` with a `@ViewBuilder let centre` memberwise init and trailing closure.
- `.contentTransition(.numericText())` on a frequently re-created `Text`.

## Device tests

1. 2:30 PM free: dial arcs/ticks at the right clock positions (midnight top, clockwise); legend line
   shows only drawn marks; long-press opens the explanation; philosophy × hides it.
2. Wind down: drag the moon 30 min earlier → bedtime saved (check Plan / Classic Home), invalid drags
   (< 6 h / > 10 h) show the banner and snap back; drag the sun → schedule editor opens prefilled.
3. Lights out without a wrist confirmation: warning + "Run test alarm" (never the owner line); after
   confirming a test on the Watch: the owner line and "You confirmed a test alarm on your Watch · <date>".
4. I'M UP with a Desk Lock 10 min later: "MORNING · ENDED h:mm", "Desk Lock in N min", "Scan code at your
   Mac" → Classic Home Desk panel.
5. AX3+ text and VoiceOver: the numbered list replaces the dial; row 1 is "Now"; Emergency and the
   action stay reachable.
6. SE (375 × 667): dial ≈ 240 pt, nothing clips.
7. Classic Home stays reachable from Today in every state (hour-before early I'M UP at night).
