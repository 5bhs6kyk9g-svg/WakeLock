# Direction 2 · Alarm

Branch `d2/alarm`. Views in `WakeLock/D2/Alarm/`, pure logic in `Shared/Core/D2/Alarm*.swift`, tests in `Tests/WakeLockCoreTests/D2AlarmTests.swift`.

The highest reliability stakes in the app. Every screen here is built on the **existing** engine APIs, and none of it changes how alarms are planned, armed, verified or ended. Behaviour that depends on the engine stays behind the existing flags in `WakeLock/D2/UIFlags.swift`.

## Screens ↔ Figma

| Screen (entry view) | Figma | What it does |
|---|---|---|
| `D2AlarmTakeoverView`, ringing | D2 4a `54:7395`; D1 S07 `54:5419`, S08 `54:5645` | Full-screen and tabs hidden. It shows the clock, "Ringing 42 s · pulses every 5 s until 4:15", the pulse comb, the owner line "Feet on the floor." and the GLOSSARY alarm copy. "Hold to end · I'M UP" uses `LIHoldToConfirm(.endMorning)`: the `HoldToEnd` machine, 5 s. Emergency sits top right. "Last night · from Health" appears only with Apple Health data. A Work Lock session reads "I'M HERE". A Desk Lock session gets the existing `DeskEndPanel`. |
| `D2AfterImUpView` | D1 S08b `68:7094` | "Feet on the floor. / The day has begun." Below it: the summary, the readiness row, the next alarm with its verified armed state, and "Locked in ahead". |
| `D2EmergencyHubView` | D1 S09a `54:5873`, S09a′ `69:3797`, 09c `69:3860`; D2 4c `54:7516` (sheet layout) | Consequence sheet, then a 3 s hold (`LIHoldToConfirm(.emergency)`), then the engine call, which logs an override. Other restrictions keep their own exits. |
| `D2AlarmPausedView` | D1 S09b `54:6117` | "All WakeLock alarms are paused." Resume arming is the only prominent action. "Not now" is a quiet text button. |
| `D2WakeStoppedView` | none (wake-only result) | "This wake alarm is off." It shows the next alarm's verified state. |
| `D2AlarmEndedView` | none | The sequence stopped another way (it ran out, or was stopped elsewhere). |
| `D2TestAlarmView` + `D2WristQuestionView` | D1 S06b `68:7031` | "Feel for 12 taps on your Watch." Starts the existing quick test. After it ends, the takeover asks "Did it reach your Watch?" with the answers "It reached my Watch" or "It didn't". |
| `D2AudibleConsentView` | none (copy v1, ALARM_ENGINE_VALIDATION §0.2) | Explicit authorise or decline. Explains who may hear the sound. Records the answer with copy version 1. |
| `D2AlarmConfigView` | D1 S05 `54:4155`, S05b `54:4231` | Shows "What will happen" and the alarm copy. Sets duration 5–90 min (default 15) with the auto-widen explanation, and mornings armed ahead. Sound options: Silent only, Audible after N min, Audible always, each with safeguards. Also shows how the morning ends, plus Test alarm, Readiness and Edit alarm. |
| `D2AlarmArmedDetailView` | D1 S06 `54:4344` | "Armed for …". Read back from iOS: pulses present of expected, the window, mornings armed. Includes "What WakeLock can't confirm", Run a test alarm, and Verify now. |

D2 4b, 4d and 4e (`54:7457`, `54:7567`, `54:7628`) are the Locked In / Deep Work states. They need `UIFlags.focusCommitments` (the Day engine and Family Controls), so they are not built here. 4c (`54:7516`) is used only as the layout for the Emergency consequence sheet.

## Engine APIs called (all existing)

- **Ending the morning:**
  - `imUp()`
  - `isMorningRunning(now:)`, `isWakeWindowOpen(now:)`
  - `activePhoneOccurrence(now:)`, `activeDesk`, `untrackedRinging`
  - `pulseInfo(for:now:)`
  - `HomeView.earlyMessage(engine:now:)` (existing copy)
  - `deskPollLoop()`, `confirmPendingPairing()`, `pendingPairing`
  - `lastNightBedtime(now:)`
- **Emergency:**
  - `emergencyDisarm()`: flag OFF. This is `.allFuture` and unchanged.
  - `emergencyDisarm(scope: .allFuture)`: flag ON, "Turn off future alarms".
  - `emergencyDisarm(scope: .currentWakeAlarm)`: flag ON, "Stop this wake alarm". It routes to `emergencyStopCurrentWakeAlarm()`.
  - Desk Lock keeps its own `OverrideSheet()`, which calls `emergencyOverride(expectKey:)`.
  - Reads: `ledger`, `systemAlarms` and `EmergencyScopeRules.current(in:alerting:now:)` (pure). The wake-only option is offered only when that call would not be a no-op.
- **Paused:** `resumeArming()`, `paused`, `nextOccurrence(now:)`.
- **Status:**
  - `status(now:)`, `health(_:now:)`, `planned`, `ledger.isDismissed(_:)`
  - `lastReconcile`, `systemReadFailed`, `verifiedMornings(now:)`, `progress`
  - `verifyNow()`
- **Settings:** `settings`, `updateSettings(_:)`, `upsert(_:)` (sound only, via `AudibleFallbackPolicy.applied(to:)`), `isLocked(_:)`.
- **Wrist:** `runQuickTest()`, `wristStatus`, `wristConfirmation`, `confirmWristDelivery(source: .quickTest)`, `clearWristConfirmation()`.
- **Consent and safeguards:** `audibleFallbackConsent`, `recordAudibleFallbackConsent(granted:source:)`, `audibleSafeguards()`.

## Flags

- **`UIFlags.wakeOnlyEmergency` (OFF):**
  - OFF: one action, "Emergency disarm" (`.allFuture`). This is exactly v1.2. The copy is honest: it pauses everything until Resume.
  - ON: the default is "Stop this wake alarm" (`.currentWakeAlarm`). It is offered only while a wake alarm rings or runs, or untracked alarms ring. A separate, explicit "Turn off future alarms" (`.allFuture`) is also offered.
- **`UIFlags.audibleFallbackConsent` (OFF):**
  - OFF: the consent step can't record anything, and is never offered from safeguards or the wrist question.
  - ON: "Sound backup" appears in alarm config, a safeguard can ask for consent, and the consent step is offered after "It didn't".
- **`D2AlarmSurfaces.useClassicTakeover`** (UserDefaults `d2.alarm.classicTakeover`, default OFF): a per-device switch back to the existing ringing Home inside the D2 shell. With `UIFlags.direction2` OFF, the root is the v1.2 Home, unchanged.

## Integration (integrator: these files are not edited on this branch)

1. **`D2RootView.takeover(now:)`.** Replace the `HomeView()` body and its "Back to Today" inset with the code below. The new view has its own Back to Today, shown only once nothing rings.
   ```swift
   if D2AlarmSurfaces.useClassicTakeover {
       /* existing HomeView() + "Back to Today" inset, unchanged */
   } else {
       D2AlarmTakeoverView(onBackToToday: { takeoverLatched = false; tab = .today },
                           openBedtimeUnlock: { takeoverLatched = false; tab = .today; appendToCurrentPath(.settings) },
                           openReadiness: nil)
   }
   ```
   The takeover runs `deskPollLoop()` and the pairing alert itself, as HomeView did. The tabs' `.task` is already off while the takeover is shown.
2. **`D2Sheet`.** Add these cases: `.testAlarm`, `.audibleConsent`, `.alarmPaused`, `.armedDetail(UUID?)`. Then, in `sheetView`:
   ```swift
   case .emergencyHub:
       D2EmergencyHubView(onOutcome: { r in sheet = (r == .paused) ? .alarmPaused : nil },
                          openBedtimeUnlock: { sheet = nil; appendToCurrentPath(.settings) },
                          close: { sheet = nil })
   case .alarmPaused: D2AlarmPausedView(onBack: { sheet = nil })
   case .testAlarm: D2TestAlarmView { sheet = nil }
   case .audibleConsent: D2AudibleConsentView(source: .settings) { sheet = nil }
   case .armedDetail(let id): D2AlarmArmedDetailView(scheduleID: id, runTest: { sheet = .testAlarm }, close: { sheet = nil })
   ```
   `D2EmergencyHubSheet` in `D2Placeholders.swift` can then be deleted. `.emergencyDisarm` (the old v1.2 `EmergencyDisarmView`) may stay as a fallback route.
3. **`D2Route`.** Add `.alarm(UUID)` and map it to `D2AlarmConfigView(scheduleID: id)`, pushed. The Plan list rows should push it. The existing editor stays reachable from its "Edit alarm" button.
4. **Today guidance `.runTestAlarm`.** Set `sheet = .testAlarm`; today this pushes Settings. Lights out "Run test alarm" does the same.
5. **Onboarding (flag ON only).** Present `D2AudibleConsentView(source: .onboarding, onDone:)` as a step.
6. **Bedtime unlock route.** When the Sleep area exposes its D2 emergency unlock, point `openBedtimeUnlock` at it. Until then it goes to Settings (Settings › Distraction blocking).
7. **Settings › Advanced (optional).** Add a toggle bound to `@AppStorage(D2AlarmSurfaces.classicTakeoverKey)`: "Classic ringing screen".
8. Run `ruby scripts/add_d2_to_project.rb`. It picks up `WakeLock/D2/Alarm/*.swift` and `Shared/Core/D2/Alarm*.swift`.

## Not compiled here (check in Xcode)

Every file passes `swiftc -parse` only. These APIs are most likely to need a tweak:

- `Canvas` in `D2PulseComb`.
- `onChange(of:initial:_:)` with a private `Equatable` struct.
- `D2Card`'s `@ViewBuilder let content` memberwise init.
- `.alert(_:isPresented:actions:message:)` with a computed `String` title.
- The `LISegmented` tuple arrays built with `.map`.
- `switch` on an `Optional` inside a `@ViewBuilder`.
- `LISheet` with a trailing `footer:` closure.
- `preferredColorScheme(.dark)` on the takeover. HomeView did the same; it affects the window while shown.
- `AttendanceRecord.Method` comparison `r.method == .health`.

## Device tests (before any flag flips and before shipping the takeover)

1. **Ringing (wake):**
   - The takeover appears with the app foregrounded, backgrounded and closed (also via the Live Activity).
   - A 5 s hold ends the morning; letting go at 4 s ends nothing.
   - The After screen shows, and Back to Today appears only after the sequence stopped.
   - The quick test ends without the early question, then "Did it reach your Watch?" appears.
2. **VoiceOver:** "End morning" action, then confirm, then the morning ends. For Emergency: "Confirm emergency" action, then the alert, then the action.
3. **Failed I'M UP** (simulate AlarmKit failure): the critical notice and Emergency are reachable.
4. **Work Lock:** reads "I'M HERE".
5. **Desk Lock only:** no hold, the Desk panel shows, and Emergency lists "Desk Lock emergency override".
6. **Wake and Desk together:** I'M UP ends the wake alarm only, and the Desk session keeps ringing in the takeover.
7. **Emergency, flag OFF:** pauses everything, then the Paused screen. Resume re-arms.
8. **Emergency, flag ON** (V1–V12 of ALARM_ENGINE_VALIDATION):
   - "Stop this wake alarm" keeps tomorrow armed (check Readiness), and the Desk session keeps ringing.
   - "Turn off future alarms" pauses everything.
   - With nothing ringing, only "Turn off future alarms" is offered.
9. **Wrist:**
   - "It reached my Watch" stores the confirmation; the Lights-out owner line then shows.
   - "It didn't" withdraws an earlier confirmation; a consented fallback re-arms future mornings.
10. **Sound options:**
    - Silent → Audible asks for confirmation.
    - A running alarm's sound is locked.
    - The safeguards match `logAudibleSafeguards()`.
11. **Consent (flag ON):** grant or decline is recorded with copy v1, and future mornings re-arm (`-esc5` keys).
12. **Duration 90 min:** spacing reads 8 s, and only 1 morning is kept armed (explained).
13. **AX5 text:** every alarm screen scrolls with nothing clipped; the hold grows up to 96 pt.

## Copy notes for the owner

- The consent copy is v1 from §0.2. It omits "It can play even when your iPhone is on Silent." (pending V4 step 6). The Settings location reads "an alarm's Sound settings". "Who will hear it" was added as the explanation the brief asked for. Owner edit 5 Dec 2026: "The sound comes from your iPhone's speaker. Anyone in the room will hear it." and "Who will hear it: …". Still copy version 1, pending owner approval.
- GLOSSARY asks to label the proposed scope "PROPOSED · ENGINE CHANGE". In the app only one scope set shows at a time, chosen by the flag, so no label is shown. When the flag is OFF, nothing proposed is visible.
- The Paused screen says "Shown on Today until you resume". It does not claim the Lock Screen or widgets, and it does not promise a wind-down reminder (S09b proposals that aren't implemented).
