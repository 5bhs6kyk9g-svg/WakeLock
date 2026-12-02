# WakeLock design: Signature v1

Source: Figma file `kRpPfjkCd5cCK4gwg3o3wq`, page **04 · Prototype A** ("D · Signature"). App icon: page **06 · App Icon**, component *App Icon/01 · Shackle Clock* (11:8): padlock with a clock face, chosen by the user over Wake W.

Status: implemented in SwiftUI on branch `design/signature`, **not compiled yet**. It was written on Linux and passes only the tree-sitter syntax check (`python3 scripts/swift_syntax_check.py .`). Build it in Xcode before testing on the device.

The alarm engine is unchanged. The UI only calls the existing `AlarmEngine` API. Read-only helpers (and the two permission prompts used by onboarding) live in `WakeLock/Views/EngineUI.swift`.

## Tokens (`WakeLock/Views/DesignSystem.swift`)

| Token | Value | Swift |
|---|---|---|
| bg base / raised / elevated | #000000 / #0C0C0E / #161618 | `Color.bgBase`, `.bgRaised`, `.bgElevated` |
| line hairline / strong | #1E1E21 / #2C2C30 | `Color.lineHairline`, `.lineStrong` |
| text primary / secondary / tertiary / quaternary | #F5F5F7 / #9A9AA1 / #5E5E65 / #3A3A3F | `Color.textPrimary` … `.textQuaternary` |
| accent ember | #FF6B1A | `Color.ember` |
| status armed / warning / critical | #3DDC84 / #FFB224 / #FF4D45 | `Color.statusArmed`, `.statusWarning`, `.statusCritical` |

The app is dark only (`.preferredColorScheme(.dark)` at the root) on true black. Type uses system text styles so Dynamic Type works. The hero numerals are SF Pro Thin at 120 pt, scaled with `@ScaledMetric`. Eyebrows are `caption2` semibold, uppercase, tracked 1.6.

## Components

| Figma component | SwiftUI |
|---|---|
| Comb (11:662): Armed / Arming / Ringing / Off | `CombView(style:)`: `.armed`, `.arming(f)`, `.partial(f)`, `.ringing(f)`, `.off`. 72 ticks, taller every 6th and 12th, tapered at the edges. It breathes while ringing, except with Reduce Motion. |
| Slide to wake (11:699): Locked / Available / Ringing / Sliding / Done | `SlideToWake(mode:onComplete:)`: a DragGesture track that triggers at 85 %, gives a success haptic and springs back. Double-tapping the track and the VoiceOver activate action also trigger it. |
| I'M UP text button (11:829) | `ImUpTextButton`, always shown under an active track |
| Alarm chip / Add chip (11:706, 11:707) | `AlarmChip`, `AddChip` |
| Header status (11:746) | `HeaderStatus(state:)`: Locked in / Arming / Not locked / Needs attention / Waking you / Good morning / Paused |
| Check row (11:781): OK / Warn / Fail / Pending | `CheckRow(status:title:subtitle:value:)` |
| Segment (11:786) | `SegmentChip` in a wrapping `FlowLayout` |
| Time wheel (11:787) | native `DatePicker(.wheel)` |
| Hold to confirm (11:828) | `HoldToConfirm(title:duration:onConfirm:)`: a 3 s hold with progress and countdown. The VoiceOver action confirms directly. |
| Buttons | `WLButtonStyle(kind:)`: `.primary` (light), `.secondary` (elevated), `.outline`, `.destructive` |

## Screen → frame mapping

| Screen (file) | Figma frames |
|---|---|
| Onboarding (`OnboardingView.swift`) | 01 Welcome 12:1070, 02 How it works 12:1174, 03 Allow Alarms 12:1230 (04 12:1282 is the real iOS alert), 05 Notifications 12:1344, 06 Watch setup 13:283, 07 iPhone outside 13:347, 08 First alarm 13:405, 09 Test alarm 13:483, 10 It works 13:594 |
| Home, armed (`HomeView.swift`, `.armed`) | Home 01 Armed 14:915 |
| Home, arming (`.arming`) | Home 02 Arming 14:1056 |
| Home, no alarms (`.noAlarms`, no schedules) | Home 03 No alarms 14:1195 |
| Home, all alarms off (`.noAlarms`, all schedules off) | Home 04 All alarms off 14:1305 |
| Home, needs permission (`.needsPermission`) | Home 05 Needs permission 14:1431 |
| Home, partial (`.incomplete`) / not armed (`.notArmed`) | Home 06 Partial scheduling 14:1564 |
| Home, paused (`.paused`) | no frame; Home 04 layout with "Resume arming" |
| Home, wake window open (I'M UP available, alarm not started) | Morning 01 15:1674 |
| Early-dismiss confirmation (`.alert`) | Morning 02 15:1808 |
| Home, ringing / running (`isMorningRunning`) | Morning 03 15:1949, Morning 04 15:2069 (drag state) |
| You're up (`WakeUpSuccessView`, full-screen cover after a successful `imUp()`) | Morning 05 15:2189 |
| Add / Edit alarm (`ScheduleEditorView.swift`) | Alarm 01 16:2341, Alarm 02 16:2446 |
| Settings (`SettingsView`) | Settings 01 18:2496 |
| Vibration sheet (`VibrationView`) | Settings 02 18:2580 |
| Readiness sheet (`ReadinessView.swift`), from the Home pill or Settings | Settings 03 18:2663 |
| Emergency disarm (`EmergencyDisarmView`) | Settings 04 18:3089, 05 18:3139, 06 18:3189 |
| Alarms denied (`AlarmsDeniedView`) | Error 01 18:3226 |
| Watch guidance (`WatchNotReadyView` + `WatchChecklist`) | Error 02 18:3271 |
| Silent Mode guidance (`SilentModeView`) | Error 03 18:3335 |
| About / Advanced (`AboutView`): silent sound, quick test, verify, diagnostics, replay intro | no frame (Settings 01 "About WakeLock" row) |

## Differences from the frames, and why

- **Copy that would be untrue with the current engine was changed:**
  - **Emergency disarm** removes every alarm and *pauses arming*. It does not switch the alarms off. The copy says so, and Home offers "Resume arming".
  - **The Watch can't be detected.** The Watch checklist is ticked by hand, and the "We'll re-check these every evening" line was replaced.
  - **Partial scheduling** says "Pulses may stop early" rather than a computed stop time.
- **Option ranges come from the engine:**
  - Interval options are 5, 10, 15, 20, 30 s and 1 min (the frame shows 4).
  - Durations are 5–30 min (the frame shows 10–60).
  - Mornings ahead is 1–2. Defaults are 5 s × 30 min, 2 mornings ahead (≤ 720 pending).
- **Not in the design:**
  - **Paused** has no frame. **Not armed** reuses the partial layout.
- **Native controls:**
  - The editor uses the native wheel `DatePicker` and native sheets.
  - Readiness uses a native navigation bar, so Diagnostics and the guidance screens can be pushed.
  - Settings uses a native large title and back button.
- **Onboarding** shows once, via `@AppStorage("onboarded")`. People who already have alarms skip it, and About › "Show introduction again" replays it. Every page has Skip.
- **Readiness rows** for Apple Watch, Silent Mode and Prominent Haptic are always "Check". They link to guidance, because iOS gives no API to read them.
