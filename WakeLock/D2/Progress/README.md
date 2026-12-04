# D2 · Progress

Direction 2 Progress tab and the shared Evening review. Built only from real v1.2 data: `engine.attendance` (`AttendanceRecord`) and the unchanged streak rules in `Shared/Core/Adherence.swift`.

## Screens and Figma frames

| Screen | Figma | Code |
|---|---|---|
| Progress · Week: seven evidence dials, a count per day, legend, per-type rows, footer, exceptions | D2 5a `55:803` | `D2ProgressView` (`.week`), `D2ProgressDayDial`, `D2ProgressLegend` |
| Progress · Month: heat map in opacity steps, missed marker, ‹ › (44 pt), rows, separate streaks | D2 5b `55:933`, D1 P3 | `D2ProgressView` (`.month`) |
| Progress · Week on SE 375 | D2 5c `55:1112` | Same view. Four flexible columns, 72 pt dials |
| Evidence legend / "How we measure" | D1 P1 / P2 legends, NAVIGATION C | `measureSection` |
| Exceptions (missed / emergency, facts only) | D1 P2 | `weekSection` |
| Evening review | D1 P5 (shared, board `55:4954`) | `D2EveningReviewSheet`, `EveningReviewStore` |
| Large text / VoiceOver | DialAccessibility pattern (D2 1h) | Ordered list, newest day first: `ProgressModel.accessibleList` |

Pure logic (unit-tested, `Tests/WakeLockCoreTests/D2ProgressTests.swift`, 18 tests):
- `Shared/Core/D2/ProgressModel.swift`: evidence and mark styles, days, week, month, heat levels, rows, streaks (reuses `Adherence.streaks`), accessible list.
- `Shared/Core/D2/ProgressEveningReview.swift`: `EveningReview`, `EveningReviewBook` (save / delete / delete all / prune / codec), the observed-only summary line.

## Evidence rules as implemented

- **Wake**: kept = I'M UP hold. Observed.
- **Bedtime**: kept or missed from Apple Health only. Observed. No Health data means "not verified": never counted, never breaks a streak. Legacy check-ins (saved before the v1.2 Home) are shown as "confirmed by you", drawn with an outline.
- **Desk**: Mac code, QR, LAN presence or intent shows "confirmed on Mac". Work Lock I'M HERE shows "observed · I'M HERE".
- **Emergency**: recorded, shown in a half tone, never counted as kept.
- **Counting**: one rule. "k of n kept" means kept ÷ resolved, where resolved = kept + missed + emergency. Day counts add up to the per-type rows, and the rows add up to the week total (tested).
- **Sleep band**: the scheduled sleep opportunity, drawn from the recorded bedtime to the recorded wake. Labelled "sleep opportunity", never "sleep".
- **Protected focus**: shown only when `UIFlags.focusCommitments` is ON **and** a real source exists. v1.2 has no source, so the row never shows. Copy: "scheduled time, not work".
- No "time worked", "slept" or "failed" anywhere (tested).

## Shell integration (for the integrator)

1. `WakeLock/D2/Shell/D2RootView.swift`, case `.progress`. Replace
   `ProgressPlaceholderView(now: now, path: $progressPath)`
   with
   `D2ProgressView(now: now, path: $progressPath)`.
   Keep `.navigationDestination(for: D2Route.self, destination: destination)`. It is the tab root, with NavState `presentation == .tabs`. It pushes `.settings`, `.adherence` and `.attendance` on its path. It presents the Evening review sheet itself (`.sheet(item:)`), so no `D2Sheet` case is needed.
2. Optional: delete `ProgressPlaceholderView` from `D2Placeholders.swift`. Nothing else uses it.
3. Run `ruby scripts/add_d2_to_project.rb`. It adds `WakeLock/D2/Progress/*.swift` and `Shared/Core/D2/Progress*.swift` to the app target.
4. Optional, Today area: to show last night's line after wake, use `EveningReviewStore.shared.lineForMorning(of: DayStamp(now, calendar: cal))`. To open the review from Today, present `D2EveningReviewSheet(day: DayStamp(now, calendar: cal), now: now, onClose: …)` as a sheet. It needs `AlarmEngine` in the environment, as every shell sheet does.

## Storage and privacy

Reviews are JSON in `UserDefaults.standard`, key `d2.eveningReviews.v1`. This is the same pattern as the wind-down and sleep-target settings.
- Not in the App Group, because no extension reads them.
- Not iCloud, and no network.
- At most 120 evenings are kept. Each review has a delete button, and "Delete all reviews" asks for confirmation first.
- Reviews are never scored and never feed Progress numbers.

## Flags

- `UIFlags.focusCommitments`: the protected-focus row. It stays hidden until there is a real source.
- No other flags. Progress is read-only and does not touch AlarmEngine.

## APIs to check in Xcode (syntax-checked only)

- `@Environment(\.accessibilityVoiceOverEnabled)`.
- `Path.strokedPath(_:)`, then `.fill` / `.stroke(style:)` on the resulting `Path`.
- `Circle().inset(by:).stroke(_:lineWidth:)`.
- `TextField(_:text:axis:)` with `.lineLimit(1...3)`.
- `.onChange(of:) { _, new in }`.
- `.sheet(item:)` with a nested `Identifiable` struct.
- `LISheet`'s `footer:` with `if`/`else`.
- `.fontWeight(_:)` after `.liFont`.
- `ForEach` over an `ArraySlice` (`Array(past)`).

## Device tests

1. New install: Week shows "No records yet" plus the Plan hint. Month shows the empty card. The Evening review works without records ("Nothing recorded today.").
2. Hold I'M UP: the dial for today shows a filled mark at the wake time, with "1 of 1 so far".
3. Let a wake sequence run out: a dashed mark appears, the Exceptions row reads "The alarm ran out with no I'M UP hold.", and the Month cell shows the ring marker.
4. Health off, with a sleep schedule: the note reads "Bedtime shows as scheduled only. Health access is off." Bedtime marks are dots, "not verified".
5. Emergency disarm during a ringing alarm: a half-tone mark and the Emergencies row appear, and the wake streak resets. The Month note reads "Wake streak reset. The next one counts."
6. AX5 text and VoiceOver: the dials become an ordered list, newest day first. Every row reads e.g. "Today, Tuesday 8 December. 2 of 2 so far. Wake 4:03 AM, kept, observed." The month becomes a day list. Chips and ‹ › are at least 44 pt.
7. Evening review: save, edit, then delete one, then delete all. Kill and relaunch: the state persists. "Noted. Wind down at …" shows only while wind down is still ahead.
8. SE (375 pt): four dials per row, nothing clipped.
