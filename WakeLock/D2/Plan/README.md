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
| `PlanNestedWindowSheet` | 2h nested exception `54:4705` | "Inside Work · recommended" (with "Work's other blocks stay on. Only Instagram and TikTok change, for 15 min.") or "Replace Work for this time", plus any structural problem. No budget. Flag only, preview only. |
| `PlanCommitmentEditorSheet` | D1 20 editor `55:4640` | Summary rows. "Edit time, repeat and alarm" opens the existing `ScheduleEditorView`. On/Off toggle, sleep actions, loosening table (windows only). |
| `PlanSkipRestSheet` | D1 22 skip/rest `55:4779` | Skip today or tomorrow, or make it a rest day. See "Skip and rest" below. |
| list fallback | 1h pattern | Shown at accessibility text sizes or when VoiceOver is on (`DialListModel.prefersList`). Ordered rows. The adjustable action moves a row ±5 min (staged), and a double tap opens it. |

The pure logic lives in `Shared/Core/D2/`:
- `PlanModel.swift`: types, the feature gate, the builder, week rows and the list model.
- `PlanPrecedence.swift`: the ladder and conflicts.
- `PlanNesting.swift`: A2 nesting (structure only, no budget), scoped deltas and edit timing.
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

Nested exceptions are one level deep. Only a Creator window can nest, and only inside a Focus or Custom window. Still behind `UIFlags.creatorWindows` (OFF).

**No budget (owner decision, 5 Dec 2026).** The earlier "20 % of the parent in at most 2 windows" is removed. People set their own windows in advance: any number, any length that fits; the app enforces that plan and imposes no productivity rules. `PlanNesting.issues` checks structure only:
- inside the parent (it may be as long as the parent);
- no overlap with another window of the same parent (back to back is fine);
- at least 15 min (`PlanNesting.minimumWindowMinutes`). This is a platform limit, not a rule: each window is a DeviceActivity interval, `DeviceActivityCenter` refuses intervals that are too short (`MonitoringError.intervalTooShort`), and the minimum is reported as about 15 min (ARCHITECTURE A2 › Limits; confirm in PoC "DA-L").

**Scoped deltas (A2).** A window lifts only the restrictions it names (`PlanNestedWindow.lifts`; a Creator window lifts Instagram and TikTok) while it is active. `PlanNesting.effectiveRestrictions` = parent's blocked set − lifts of the windows active at that minute, so an unrelated restriction of the parent (Messages, YouTube, news) stays on, adjacent windows hand off cleanly, and removing a window restores the parent's full set. A name the parent doesn't block changes nothing (`liftsWithoutEffect`). Tests: `D2PlanTests` (structure only, unrelated restriction remains, two windows, adjacent windows, window removal restores).

With the flags OFF, Sleep is the only block that can conflict, so the conflict panel is mostly dormant in v1.2. The logic is fully tested.

## Skip and rest (approved 5 Dec 2026; flag OFF until device tests)

The owner approved one-day skips and rest days **subject to comprehensive engine testing**. The additive engine change is implemented and unit-tested; `UIFlags.oneDaySkips` stays **OFF** until the device tests (docs/D2_IMPLEMENTATION.md §9, S1–S10) pass. With the flag OFF the engine reads an empty log, so every path is exactly v1.2.

- **One-off commitment:** "Skip" uses the existing `setEnabled(id, false)` (unchanged, works with the flag OFF).
- **Repeating commitment, and rest days** (flag ON): saved through `AlarmEngine.applyPlanException(_:)`.

How the engine does it (`WakeLock/AlarmEngine.swift`, pure parts in `Shared/Core/D2/PlanExceptions.swift`):
1. **Plan filter.** In `reconcileOnce`, `planned = PlanSkipFilter.apply(Planner.occurrences(…), log: planExceptions, schedules:, calendar:, protecting: PlanSkipLock.protectedKeys(…))`. An occurrence leaves the plan only when every schedule merged into it is skipped (or rest-paused) on its start day. The unchanged Reconciler then cancels its alarms; removing the skip puts it back in the plan and the next reconcile re-arms it. Tracked sequences that are ringing, running or start within the 60-s lead are protected and never dropped.
2. **Guard.** `PlanSkipLock.refusal` refuses adding a skip / rest day for a sequence that is ringing, running or starts within 60 s ("A skip is made before that. To end it now, use I'M UP or Emergency."). Removing is allowed while an affected sequence hasn't started.
3. **Recorders.** `recordPausedCommitments` (Emergency pause) and `recordMissedSessions` leave skipped sequences out, so a skip is never recorded as overridden or missed. `recordPlannedExceptions` writes a neutral `skipped` / `rest` attendance record once the start has passed (look-back 7 days; a sequence that still ran gets its own record).
4. **Adherence.** `AttendanceRecord.Outcome.skipped` / `.rest` are neutral: `Adherence.status` leaves them out, a day with only those is `DayStatus.rest` / `.skipped` (not counted, streak continues across it), and Progress leaves them out of marks, kept / resolved and the adherence ratio ("Rest day" / "Skipped" on the day). Wake and Sleep stay on rest days and still count.
5. **Persistence.** `PlanExceptionStore` (`d2.plan.exceptions.v1`, JSON, pruned to 14 days), written only while the flag is ON. An upgrade has no value → empty log → nothing changes and nothing re-arms.

Rules kept from the pure layer: `PlanSkipRules` (Committed 2 skips a week before the start; Locked In only the evening before; a rest day pauses Desk, Work, Focus and Creator but keeps Sleep and Wake). Bedtime blocking and bedtime records are not affected by a skip (known limitation).

Tests: `Tests/WakeLockCoreTests/D2SkipEngineTests.swift` (12 tests: skip while armed / unskip, 60-s lock, protected sequences, rest day across DST, skip + Emergency, merged morning, 720 cap, persistence, upgrade, recorders, streaks, adherence ratio) plus the filter tests in `D2PlanTests.swift`.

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
7. **Skip a one-off.** It turns off, and no missed record appears. With `oneDaySkips` OFF, the repeating skip and "Make tomorrow a rest day" are disabled, with the reason. With it ON, see S1–S10 in docs/D2_IMPLEMENTATION.md §9.
8. **Week.** The seven rows match the alarms. Tapping Today or Tomorrow switches the segment, and another day opens its dial with "Week" back.
9. **Accessibility.**
   - At AX5 text or with VoiceOver, the ordered list replaces the dial.
   - Swiping up or down on a row stages a ±5 min move. The Save bar is reachable.
   - Handles are 44 pt and labelled ("Bedtime, 7:30 PM. Drag to change.").
10. **Takeover.** A wake alarm ringing while a Plan sheet is open shows the takeover, and the sheet is gone.
11. **SE 375 width.** The dial (max 320 pt) and the sheets fit without clipping.
