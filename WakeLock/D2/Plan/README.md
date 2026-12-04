# Direction 2 · Plan tab

Planning on the dial. Branch `d2/plan`, cut from `feature/d2-ui`.

## Screens and Figma frames

File `UbA3K4rpzwdduaT1AcSQWE`. Page 06 is Direction 2. Page 05 is Direction 1; the board `55:4954` lists the D1 screens that D2 shares.

| Screen (code) | Figma frame | Notes |
|---|---|---|
| `PlanRootView` · Today | 2a Today edit `54:2398` | Dial in edit mode with 44 pt handles. The list of short items under 30 min. "+ Add a short item". |
| `PlanRootView` · Tomorrow | 2b Tomorrow `54:2513` | Moon and sun handles on Sleep. Readiness row. "Make tomorrow a rest day". |
| `PlanRootView` · Week | 2c Week `54:2662` | Seven rows, each with a mini dial (`PlanMiniDial`). A row opens that day's dial. |
| `PlanDialView` drawing | 2d draw arc `54:2814` | Long-press the empty ring, then drag. Snaps to 5 min. Shows a "Fits between …" line. |
| `PlanCreateSheet` · details | 2e sheet `54:4414`, 2i SE 375 `54:4797` | Name, type chips, time pickers, repeat (Once / Weekdays / Daily / Custom), strictness (window types only). |
| `PlanCreateSheet` · confirm | 2f confirm `54:4514` | Dial preview, summary lines (GLOSSARY alarm copy), "Commit" with a lock icon, "More alarm options". |
| `PlanRootView` conflict panel | 2g conflict while dragging `54:4593` | "Overlaps Work · 30 min", the explanation from the ladder, the resolution buttons, "Nothing changes until you choose." |
| `PlanNestedWindowSheet` | 2h nested exception `54:4705` | "Inside Work · recommended" or "Replace Work for this time", plus the budget line. Flag only, preview only. |
| `PlanCommitmentEditorSheet` | D1 20 editor `55:4640` | Summary rows. "Edit time, repeat and alarm" opens the existing `ScheduleEditorView`. On/Off toggle, sleep actions, loosening table (windows only). |
| `PlanSkipRestSheet` | D1 22 skip/rest `55:4779` | Skip today or tomorrow, or make it a rest day. See "Skip and rest" below. |
| list fallback | 1h pattern | Shown at accessibility text sizes or when VoiceOver is on (`DialListModel.prefersList`). Ordered rows. The adjustable action moves a row ±5 min (staged), and a double tap opens it. |

The pure logic lives in `Shared/Core/D2/`:
- `PlanModel.swift`: types, the feature gate, the builder, week rows and the list model.
- `PlanPrecedence.swift`: the ladder and conflicts.
- `PlanNesting.swift`: A2 nesting, budget and edit timing.
- `PlanExceptions.swift`: skip and rest rules, the log and the filter.
- `PlanEdit.swift`: gesture or draft → engine call, the confirm summary and the drawing helpers.

Tests are in `Tests/WakeLockCoreTests/D2PlanTests.swift` (28 tests).

## What a commitment is in v1.2

The audit found exactly one stored commitment, `WakeSchedule`:

| Commitment | Stored as |
|---|---|
| Wake | `kind .wake`, `endMode .wake` |
| Desk Lock | `endMode .desk` |
| Work Lock | `kind .work`, `endMode .wake` |
| Sleep | The `bedtime` of a wake-up. Either recommended (wake − target) or manual. |

Wind down is a global setting. Focus, Creator and Custom have no store and no executor.

What the create flow offers:
- **Flags OFF:** Wake, Desk Lock, Work Lock and Sleep. A drawn Sleep arc creates a Wake at the arc's end, with a manual bedtime at its start. The 6–10 h rule comes from the existing `withManualBedtime`.
- **Flags ON** (`UIFlags.focusCommitments`, `UIFlags.creatorWindows`): Focus/Custom and Creator also appear, labelled "· preview". Their Commit button reads "Preview only" and is disabled.

## How edits reach the engine

Every write goes through the existing API, so the Reconciler and its safeguards are unchanged.

- **Dial drag:** the change is staged in a bar with Save and Cancel. Save applies `PlanEdit.outcome`:
  - `.save(s)` → `engine.upsert(s)`;
  - `.manualBedtime` → `engine.setManualBedtime`.
- **Create:** `engine.upsert(PlanDraft.makeSchedule())`. "More alarm options" opens the existing `ScheduleEditorView` with the draft instead.
- **Edit:** the existing `ScheduleEditorView`. It also handles delete, enable, mode, escalation, bedtime and the dismissal-device lock.
- **On/Off:** `engine.setEnabled`.
- **Sleep:**
  - `useRecommendedBedtime` (existing);
  - `SleepTargetSheet` (existing);
  - "Sleep target and bedtime" and "Wind-down reminders" stay at the bottom of the tab.

Handles depend on the commitment:
- **Running or ringing** (`engine.isLocked`): no handles, and the On toggle is disabled.
- **Alarm-backed:** a move handle only. The sequence length stays global (Settings › Alarm).
- **Sleep:** moon (bedtime) and sun (wake).

## Precedence and conflicts (ARCHITECTURE §2.1, A2)

`PlanPrecedence.governor` implements the ladder, highest rung first:
1. Ringing alarm.
2. Sleep window.
3. Strictness.
4. Restrictive type (Desk/Focus > Creator > Custom).
5. Later start.
6. Most recently edited.
7. Id.

The safety floor is rung 0. It is not a commitment, so it never appears in a conflict.

Which overlaps count as conflicts:
- Alarm points never conflict. The engine merges sequences with the same profile and keeps different ones independent.
- Parent/child pairs never conflict.
- Back-to-back blocks never conflict.

Nested exceptions are one level deep. Only a Creator window can nest, and only inside a Focus or Custom window. The Committed budget (20 % of the parent, 2 windows) comes from the design and **needs owner confirmation**.

With the flags OFF, Sleep is the only block that can conflict, so the conflict panel is mostly dormant in v1.2. The logic is fully tested.

## Skip and rest (needs owner attention)

The audit found no per-day exception for a repeating schedule in the engine.
- **One-off commitment:** "Skip" works today. It uses the existing `setEnabled(id, false)`, and the copy says so ("It won't ring and isn't counted as missed").
- **Repeating commitment, and rest days:** shown, explained and **disabled**. They are behind `PlanFlags.oneDaySkips`, which is OFF.

The pure parts are ready:
- `PlanExceptionLog`;
- `PlanSkipRules`: Committed 2 skips a week before the start; Locked In only the evening before; a rest day pauses Desk, Work, Focus and Creator but keeps Sleep and Wake;
- `PlanSkipFilter.apply`: drops an occurrence only when every schedule merged into it is skipped.

To turn this on, all of the following are needed:
1. Owner approval of the additive engine change (ARCHITECTURE §3.2).
2. In `WakeLock/AlarmEngine.swift` › `reconcile` (currently line 496: `planned = Planner.occurrences(for: armedSchedules, …)`), wrap the result behind the flag:
   ```swift
   planned = PlanSkipFilter.apply(Planner.occurrences(for: armedSchedules, settings: settings, now: now, calendar: calendar,
                                                      days: max(8, settings.armAhead + 2)),
                                  log: PlanExceptionStore.load(), schedules: schedules, calendar: calendar)
   ```
   Then call `reconcile(reason: "plan exception")` after each save. `PlanExceptionStore.save` writes only while the flag is ON.
3. Adherence must record `skipped` (neutral). The missed-session paths that call `Planner.occurrences` (e.g. `recordPausedCommitments`, the missed-session recorder) must skip the same occurrences, so a skip is never recorded as missed or overridden.
4. Move `PlanFlags.oneDaySkips` into `UIFlags` as `static let oneDaySkips = false`. Then make `PlanFlags.oneDaySkips` return `UIFlags.oneDaySkips`.
5. Device tests: skip tomorrow's repeating wake, and check it doesn't ring while the next day still does. Repeat across midnight and with a merged sequence.

## Integration (exact)

1. **`WakeLock/D2/Shell/D2RootView.swift`**, in `tabs(nav:now:)` › `case .plan:`, replace
   ```swift
   PlanPlaceholderView(sheet: $sheet, path: $planPath)
   ```
   with
   ```swift
   PlanRootView(sheet: $sheet, path: $planPath)
   ```
   - It is the tab root, inside the existing `NavigationStack(path: $planPath)`, with `.navigationDestination(for: D2Route.self, destination: destination)` unchanged.
   - It uses the shell's `D2Sheet` cases `.readiness`, `.sleepTarget` and `.reminders`, and the route `.settings`.
   - Its own sheets (create, edit, skip/rest, nested) are presented by `PlanRootView` itself.
   - NavState: `tabs`, tab bar visible. Its sheets close on takeover, because the shell replaces the whole tab tree.
2. Optionally delete `PlanPlaceholderView` from `D2Placeholders.swift` (now unused).
3. Run `ruby scripts/add_d2_to_project.rb`. It adds `WakeLock/D2/Plan/*.swift` and `Shared/Core/D2/Plan*.swift` to the app target. `README.md` is not a source file.
4. `D2Tab.plan` is already in `LITabBar`. No `UIFlags` change is needed: the gate reads `UIFlags.focusCommitments` and `UIFlags.creatorWindows`.

## APIs not compiled here (check in Xcode 26)

No SwiftUI code in this area has been type-checked; Linux has no iOS SDK. Every file passes `swiftc -parse` only. Check these first:
- `.coordinateSpace(.named(_:))`, plus `DragGesture(minimumDistance:coordinateSpace: .named(...))` and `SpatialTapGesture(coordinateSpace:)` (iOS 17 `CoordinateSpaceProtocol` forms);
- `LongPressGesture.sequenced(before:).onChanged`, matching `.second(true, drag?)`;
- `.sensoryFeedback(.selection, trigger:)`;
- `TimelineView(.everyMinute)`;
- `.accessibilityAdjustableAction`;
- `@Environment(\.accessibilityVoiceOverEnabled)`;
- `Path.addArc(... clockwise: false)`, which should draw visually clockwise with y down. Verify the arcs run clockwise from 12AM at the top;
- `ListFormatter.localizedString(byJoining:)`;
- `ForEach` over `(Strictness, String)` tuples with `id: \.0`;
- the sheet-on-sheet presentation of `ScheduleEditorView` and `SleepTargetSheet` from Plan sheets.

## Device tests

1. **Move an alarm.** Today › tap the wake tick › drag the grip to 4:30 › Save. The alarm moves for every repeat day, Readiness re-arms ("Alarm 4:30 ✓"), and the Classic Home shows the same time.
2. **Running alarm.** While a sequence runs, it has no handles, the editor shows "Running now", and the On toggle is disabled.
3. **Sleep handles.**
   - Drag the moon to 7:30 PM › Save. The bedtime becomes manual, and wind-down reminders move.
   - Drag past 10 h. The change is refused with "Sleep must be 6 to 10 hours."
   - Drag the sun. The wake time moves, and a recommended bedtime follows it.
4. **Draw a 9 h arc.** The create sheet opens with type Sleep. Commit creates a Wake with your own bedtime. Draw a 1 h arc: you get Wake at its start.
5. **Create a Desk Lock** with no Mac paired. The warning shows. Commit, and it is armed as before.
6. **"More alarm options"** opens the existing editor. Saving there closes the Plan flow.
7. **Skip a one-off.** It turns off, and no missed record appears. On a repeating commitment the option is disabled, with the reason. "Make tomorrow a rest day" is disabled, with the reason.
8. **Week.** The seven rows match the alarms. Tapping Today or Tomorrow switches the segment, and another day opens its dial with "Week" back.
9. **Accessibility.**
   - At AX5 text or with VoiceOver, the ordered list replaces the dial.
   - Swiping up or down on a row stages a ±5 min move. The Save bar is reachable.
   - Handles are 44 pt and labelled ("Bedtime, 7:30 PM. Drag to change.").
10. **Takeover.** A wake alarm ringing while a Plan sheet is open shows the takeover, and the sheet is gone.
11. **SE 375 width.** The dial (max 320 pt) and the sheets fit without clipping.
