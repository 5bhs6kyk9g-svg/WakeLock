# Direction 2 ("dial-first") implementation

Branch `feature/d2-ui`, cut from `origin/feature/v1.2-on-rc` (`f246cea`) on 4 Dec 2026. The owner approved implementing Direction 2. This document covers **phase 1: foundation**. The app is not renamed, bundle IDs are unchanged, and every existing alarm mechanism, reliability safeguard, scheduling rule and emergency control is untouched.

Design source: Figma file `UbA3K4rpzwdduaT1AcSQWE`.
- Page 01 · Design System (`2:72`): variable collection `VariableCollectionId:2:81` with the modes Dark `2:2` and Daylight `2:3`, plus the `LI/*` components.
- Page 06 · Direction 2 (`2:77`), section `51:1153`.

Binding copy and rules come from `docs/lock-in/*` on `strategy/lock-in`:
- GLOSSARY: terms, readiness row, countdowns, holds, lights out.
- GUIDANCE: owner lines, used verbatim.
- PHILOSOPHY: the only source for quotes.
- ARCHITECTURE A1–A3: navigation by state, nested exceptions, emergency.
- DECISIONS: #5 Settings hides tabs; #6 philosophy ON; #11 wake-only emergency; #12 audible fallback with consent.

---

## 1. Merges into this branch

| Merge | What it brings | Conflicts and how they were resolved |
|---|---|---|
| `origin/validation/alarm-engine` | The approved engine decisions. Emergency `.currentWakeAlarm` scope (stops the current wake alarm only). The consent-gated audible fallback. Wrist-delivery confirmation. Pure core `EngineValidation.swift` with tests. DEBUG hooks. | None (fast, clean). Production call sites still use `emergencyDisarm()` = `.allFuture`, exactly as on v1.2. The new scope is reachable only through DEBUG hooks and is behind `UIFlags.wakeOnlyEmergency` (OFF) for the D2 UI. |
| `origin/feature/subscriptions` | StoreKit 2 layer (`WakeLock/Store/SubscriptionStore.swift`), `Shared/Core/Subscription.swift`, `WakeLock.storekit`, docs. `SubscriptionStore.isEnabled` stays **false**. | 2 files, both resolved by keeping both sides. **`WakeLock/WakeLockApp.swift`**: kept `AlarmEngine.shared` (v1.2, required by the Desk intent bridge and `BlockingManager`) instead of `AlarmEngine()`. Kept the v1.2 `init()` (DeskIntentBridge) and `onOpenURL` (AppRouter). Added the subscriptions `@StateObject`, its `environmentObject` and the guarded `recompute()` on foreground. **`WakeLock.xcodeproj/project.pbxproj`**: 6 hunks, union of both sides. Build files, file references, Core group children and the WakeLock group children (Desk/Sleep/Dev + Store/storekit) were kept from both. Both new groups were kept (v1.2 `Config` with the ActivityMonitor entitlements, subscriptions `Store`). The subscription sources were placed in the **app** target's Sources phase, not the ActivityMonitor extension's (the conflict hunk sat at that boundary). The duplicated `silence.wav`/`Reconciler.swift` reference lines were de-duplicated. The result opens with the `xcodeproj` gem (targets: WakeLock 47 → 65 sources after D2, WakeLockWidget 8, WakeLockActivityMonitor 2). |

After both merges, the pure core ran 268 tests with 2 failures. Both failures are the known harness path artefact in `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources`.

## 2. Architecture of the new UI layer

```
RootView (WakeLockApp.swift)
 ├─ onboarding (unchanged)
 ├─ UIFlags.direction2 == false → HomeView (v1.2, unchanged)
 └─ UIFlags.direction2 == true  → D2RootView
       ├─ takeover (NavPolicy .takeover, latched) → existing HomeView full screen
       │     I'M UP hold, I'M HERE, Desk end panel, Emergency disarm, After-I'M-UP;
       │     "Back to Today" appears only once the sequence has stopped
       └─ tabs: Today · Plan · Progress (LITabBar, floating capsule)
             each tab = NavigationStack(path: [D2Route])
             D2Route.settings → SettingsView (tab bar hidden), .adherence, .attendance
             sheets: D2Sheet (existing editors reused), Classic Home (fullScreenCover)
```

**The pure core** (`Shared/Core/D2/`) is compiled into the app and tested on Linux. It has no UI code. Views only draw what it returns.
- `NavPolicy.resolve(NavInputs) -> NavState`: presentation (takeover / immersive / pushed / tabs), tab bar (visible / dimmed / collapsed / hidden), pinned accessory, palette, Emergency visibility, sheets allowed, Minimise.
- `TodayResolver.resolve(TodayInputs) -> TodayState`: mode, hero (eyebrow / primary / detail), guidance line + action, now / next / upcoming, readiness row, Emergency.
- `DayDialModel`: 24-h ring geometry. Midnight is at the top, time runs clockwise, and y points down.
- `DialDrag`: snaps handles to 5 min.
- `DialListModel`: the ordered list used at large text sizes or with VoiceOver.
- `HoldPurpose`: the three holds.
- `PhilosophyLibrary`: daily line.
- `D2Format`: GLOSSARY formats.

**The adapter** (`WakeLock/D2/Shell/D2EngineAdapter.swift`, `@MainActor`, read-only) turns `AlarmEngine` / `BlockingManager` / Desk pairings into `NavInputs` and `TodayInputs`. Arming comes from `status(now:)` / `nextOccurrence` (RC U8), never from schedules alone.

### Navigation policy (ARCHITECTURE A1), as implemented

| State | Today in phase 1 |
|---|---|
| Wake ringing / running | Takeover = existing ringing Home. No tabs, all D2 sheets and pushes closed. |
| Desk / Work Lock ringing | Takeover = existing Home (Desk end panel). Minimise is in `NavPolicy` but `UIFlags.deskMinimise` is OFF. |
| Focus Flexible / Committed, Locked In immersive, Creator pinned countdown | Modelled and tested in `NavPolicy`; no engine source yet (`UIFlags.focusCommitments`, `UIFlags.creatorWindows` OFF). |
| Wind down | Tabs visible; Today hero "LIGHTS OUT IN 25 min" + owner line + "Review tomorrow". |
| Lights out | Tab bar dimmed (labels never below text/tertiary, 4.5:1). Owner line only with a confirmed wrist test, else the GLOSSARY warning + "Run test alarm". |
| Settings | Pushed. Tab bar hidden (DECISIONS #5). Ringing still wins. |

## 3. Flags

| Flag | Default | Meaning |
|---|---|---|
| `UIFlags.direction2` (UserDefaults `ui.direction2.enabled`) | **ON** on this branch (`direction2Default = true`) | The D2 shell. Settings › Advanced › "Direction 2 interface" switches back to the v1.2 Home live (fallback and comparison). Set `direction2Default = false` to ship the old Home by default. |
| `PhilosophyLibrary.enabledKey` (`d2.dailyPhilosophy.enabled`) | ON (owner #6) | One tap on Today hides it. Settings › Today › "Daily philosophy" turns it back on. |
| `UIFlags.deskMinimise` | OFF | Desk takeover → pinned bar. |
| `UIFlags.focusCommitments` | OFF | Focus / Deep Work, strictness, Locked In immersive (needs Day engine + Family Controls distribution). |
| `UIFlags.creatorWindows` | OFF | Creator windows / Creator Browser PoC. |
| `UIFlags.audibleFallbackConsent` | OFF | Consent step UI (engine logic merged; copy needs owner approval; device tests V1–V12). |
| `UIFlags.wakeOnlyEmergency` | OFF | Ringing-screen Emergency with `.currentWakeAlarm`. Production stays `.allFuture`. |
| `UIFlags.paywall` | = `SubscriptionStore.isEnabled` = false | Onboarding paywall. |

Nothing behind an OFF flag is shown as operational.

## 4. File map

```
Shared/Core/D2/                      pure, Linux-testable (SPM target WakeLockCore + app target)
  D2Format.swift                     times, "25 min" / "4h 15m" / "1:24:36", separator
  DayDialModel.swift                 DialItem, arcs/ticks/short items, sleep band, now hand,
                                     conflicts, contains(), DialDrag (5-min snapping)
  NavState.swift                     Strictness, D2Tab, NavInputs, NavState, NavPolicy (A1)
  TodayState.swift                   TodayItem, AlarmReadiness/BlockingReadiness/MacReadiness,
                                     NightWindow, ReadinessRowModel, TodayMode/Hero/State,
                                     TodayResolver (owner lines as constants)
  DialAccessibility.swift            DialListModel (ordered list), DayDialModel(todayItems:)
  HoldPurpose.swift                  endMorning 5 s / endEarly 3 s / emergency 3 s
  PhilosophyLibrary.swift            entry(for:calendar:surface:), pool, 60-day no-repeat
  PhilosophyEntries.swift            GENERATED (scripts/gen_d2_philosophy.py), 88 entries
Tests/WakeLockCoreTests/D2CoreTests.swift   31 tests
WakeLock/D2/
  UIFlags.swift
  DesignSystem/LITokens.swift        LI.Colors / LI.Space / LI.Radius / LI.Stroke / LI.Motion,
                                     LIType + .liFont(_:), .liScreen(), LIIcon (SF Symbols)
  DesignSystem/LIButton.swift        LIButton, LIButtonStyle, LITextButton, LIIconButton
  DesignSystem/LIHoldToConfirm.swift LIHoldToConfirm(purpose:label:confirmationMessage:onComplete:)
  DesignSystem/LIControls.swift      LIToggleStyle, LISegmented, LIStatusChip
  DesignSystem/LIContent.swift       LIReadinessRow, LIGuidanceLine, LIDailyPhilosophy(+Slot),
                                     LICountdown, LIShortItemRow
  DesignSystem/LIChrome.swift        LISheet, .liSheetPresentation(), LITabBar
  Shell/D2RootView.swift             shell, D2Route, D2Sheet
  Shell/D2EngineAdapter.swift        engine → NavInputs / TodayInputs
  Screens/D2Placeholders.swift       Today / Plan / Progress placeholders, D2Header,
                                     D2EmergencyHubSheet
scripts/add_d2_to_project.rb         adds WakeLock/D2/** + Shared/Core/D2/** to the app target
scripts/gen_d2_philosophy.py         regenerates PhilosophyEntries.swift
```

Changed existing files (small, additive):
- `WakeLock/WakeLockApp.swift`: merge resolution, plus the root switch on `UIFlags.direction2`.
- `WakeLock/Views/SettingsView.swift`: "Direction 2 interface" toggle in Advanced; "Today › Daily philosophy" group shown only when D2 is on; the `SettingsToggleRow` helper.

`WakeLock/Views/DesignSystem.swift` is **not** modified. The new tokens are namespaced (`LI.*`, `LI*` types), so the Signature screens keep their look.

## 5. Component APIs (for the next agents)

```swift
// Tokens
LI.Colors.bg / surface1-3 / borderSubtle / borderStrong / textPrimary / textSecondary /
          textTertiary / textInverse / accent / accentMuted / success(+Muted) / warning(+Muted) /
          critical(+Muted) / night / nightSurface         // dynamic Dark/Daylight
LI.Space.s0…s80, .margin (24), .hit (44);  LI.Radius.xs…xl, .full;  LI.Stroke.hairline/control/ring
Text("…").liFont(.titleL | .titleM | .headline | .body | .callout | .caption | .labelCaps |
                 .tabLabel | .guidance | .countdownL/M/S | .numeralsL/XL | .editorialS |
                 .editorial | .editorialL | .wordmark)
view.liScreen();  sheetContent.liSheetPresentation()

// Components
LIButton("Lock in now", icon: .lock, variant: .primary | .secondary | .ghost | .destructive,
         isLoading: false, loadingTitle: "Arming…", fullWidth: true) { … }
LITextButton("Emergency", icon: .emergency, tone: .critical) { … }
LIIconButton(icon: .gear, accessibilityLabel: "Settings") { … }
LIHoldToConfirm(purpose: .endMorning | .endEarly | .emergency, label: nil,
                confirmationMessage: "…consequence…") { /* completed */ }
Toggle("Daily philosophy", isOn: $on).toggleStyle(LIToggleStyle())
LISegmented([(value: X, title: String)], selection: $x)          // ≤ 4 segments
LIStatusChip("Locked in", tone: .neutral | .lockedIn | .success | .warning | .critical, icon: nil)
LIReadinessRow(model: ReadinessRowModel) { openReadiness() }       // from TodayState.readiness
LIGuidanceLine(text:, actionTitle:, actionIcon:, action:)
LIDailyPhilosophy(entry:, onHide:);  LIDailyPhilosophySlot(date:)  // honours the setting
LICountdown(target:, style: .relative | .timer, size: .countdownL)
LIShortItemRow(time:, title:, detail:, trailing:, isNext:)
LISheet("Title", subtitle:, onClose:) { content } footer: { LIButton(…) }
LITabBar(selection: $tab, dimmed: Bool)
```

The pure-core entry points are:
- `TodayResolver.resolve(_:)`;
- `NavPolicy.resolve(_:)`;
- `DayDialModel(todayItems:night:now:calendar:)`, then `.arcs`, `.sleepBand`, `.windDownArc`, `.ticks`, `.shortItems`, `.nowAngle`, `.nextItemID`, `.conflicts`;
- `DayDialModel.point(forMinute:centerX:centerY:radius:)` and `minute(atX:y:centerX:centerY:)`;
- `DialDrag.apply(_:handle:toMinute:)`;
- `DialListModel.rows(...)` and `prefersList(...)`;
- `PhilosophyLibrary.entry(for:calendar:)`.

## 6. What later phases fill

| Phase | Figma | Work | Notes |
|---|---|---|---|
| Today dial | 1a–1i (52:1088 … 53:635), 1d-b | `LIDayDial` view drawing `DayDialModel`: bezel, hour ticks, 12AM/12PM labels, sleep band, wind-down arc, block arcs, ticks, notches, now hand, centre hero. Large text / VoiceOver → `DialListModel` (1h). SE 375 (1i). Replace `TodayPlaceholderView`. | Put views in `WakeLock/D2/Today/`. Keep "Classic Home" until the ringing / hour-before / Desk-pending flows are rebuilt. |
| Plan on the dial | 2a–2i (54:2398 … 54:4797) | Edit mode with handles (`DialDrag`), Today / Tomorrow / Week (seven mini dials), create by drawing an arc, the create sheet, conflict while dragging (`conflicts`), nested exception (`contains`). | Writes go through the existing `engine.upsert` / editor rules. Alarm edits never touch a ringing or ≤ 60 s alarm (engine rule). |
| Sleep editor | 3a–3d (54:6406 …) | The dial as the Sleep + Wake editor; wind down / lights out on Today, **including the not-confirmed state** (1d-b: `TodayResolver.lightsOutUnconfirmedLine` + "Run test alarm"). | Uses `SleepPlan` / `SleepTarget` (existing). |
| Alarm | 4a–4e (54:7395 …) | Ringing takeover in LI style with `LIHoldToConfirm(.endMorning)`. Emergency consequence sheet (A3) with scopes: `.currentWakeAlarm` default and an explicit "turn off all future alarms" (`.allFuture`), behind `UIFlags.wakeOnlyEmergency` until device tests pass. Audible-fallback **consent** step (`UIFlags.audibleFallbackConsent`, copy v1 in ALARM_ENGINE_VALIDATION §0.2). Active Lock 4b–4d needs focus commitments. | 4a is "existing, same as D1". Swap `HoldToEndPill` only after a device run. |
| Progress | 5a–5c (55:803 …) | Seven evidence dials + month heatmap from `engine.attendance` / `Adherence`. | Observed vs confirmed evidence; "missed", never "failed". |
| Onboarding reveal + paywall | 6a/6b (55:5018, 55:5100) | "Your locked-in day" dial reveal. Paywall only when `SubscriptionStore.isEnabled`. | Pricing per DECISIONS (exit offer deferred). |
| Desk / Focus / Creator | 1e–1g, 4b–4e | Desk Minimise (`deskMinimise`), Focus heroes, Locked In immersive with the 1 s "Plan · Progress" reveal, Creator pinned countdown. | Flagged OFF; needs Day engine, Family Controls approval and the Creator Browser PoC. |

Folders to use:
- `WakeLock/D2/Today/`, `WakeLock/D2/Plan/`, `WakeLock/D2/Sleep/`, `WakeLock/D2/Alarm/`, `WakeLock/D2/Progress/`, `WakeLock/D2/Onboarding/` for views;
- `Shared/Core/D2/` for pure logic;
- `Tests/WakeLockCoreTests/D2*Tests.swift` for tests.

Then run `ruby scripts/add_d2_to_project.rb`.

## 7. Compile and test status

- **Pure core**: Linux, Swift 6.1.3, `swift test`. **299 tests run, 297 pass**. The 2 failures are the known harness path artefact in `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources`; they also fail on the unmodified baseline. All 31 new `D2CoreTests` pass.
- **SwiftUI / app code**: not compiled (no iOS SDK on Linux). Every new and changed Swift file passes `swiftc -parse` (syntax only). Type checking, SwiftUI API availability and runtime behaviour need Xcode.
- **Xcode project**: `scripts/add_d2_to_project.rb` was run with the `xcodeproj` gem 1.28.1. It added 18 files and is idempotent (a second run adds 0). No dangling references.

## 8. Mac build checklist

1. `git checkout feature/d2-ui`, open `WakeLock.xcodeproj` in Xcode 26.x (iOS 26.1 target), build the WakeLock scheme.
2. Fix any type-check errors in `WakeLock/D2/**`. These are the APIs most likely to need a tweak:
   - `UIContentSizeCategory(DynamicTypeSize)` and `UIFontMetrics.scaledValue(for:compatibleWith:)` in `LIType.font`;
   - `Font.width(.expanded)`;
   - `presentationCornerRadius`;
   - `accessibilityRepresentation` inside `LIToggleStyle`;
   - `navigationDestination(for:destination:)` given a method reference;
   - `LISheet`'s defaulted generic `footer`.
3. `swift test` on the Mac (`Package.swift`, WakeLockCore). Expect all D2CoreTests to pass. The two EngineRules path tests pass on a Mac checkout.
4. First run (fresh install and upgrade):
   - onboarding is unchanged, then the D2 Today shows;
   - the readiness row reads e.g. "Alarm 4:00 ✓ · Blocking on · Mac paired";
   - the philosophy line shows and its × hides it;
   - Settings › Today brings it back.
5. Settings: the gear on any tab pushes Settings and the tab bar disappears; Back shows it again.
6. Settings › Advanced › "Direction 2 interface" OFF switches to the v1.2 Home at once; ON switches back.
7. **Alarm regression (critical).** Run Settings › Test alarm from the D2 shell. When it rings:
   - the existing ringing Home appears full screen (no tabs) and I'M UP (5 s hold) ends it;
   - the After-I'M-UP screen shows;
   - "Back to Today" appears only after the sequence stopped.

   Repeat with a real alarm a few minutes ahead, with the app backgrounded and with it closed; then open from the Live Activity (`wakelock://ringing`).
8. Emergency:
   - Today › Emergency (shown at lights out) → Emergency disarm works as before (`.allFuture`, pauses arming);
   - Resume arming from Today's "Resume arming" action.
9. Desk Lock:
   - pair a Mac from the D2 shell (the pairing alert appears);
   - a Desk session rings → existing Home takeover with the Desk end panel;
   - LAN auto-end while the D2 tabs are shown.
10. Bedtime blocking still applies at bedtime. Its emergency unlock is under Settings › Distraction blocking.
11. Accessibility:
    - VoiceOver on the readiness row reads "Alarm 4:00, armed. …";
    - the tab bar announces the selected tab;
    - AX5 text: Today scrolls, nothing clips, the readiness row wraps to a column.
12. Lights out with no wrist confirmation shows the warning and "Run test alarm", never the owner line.

## 9. Known limitations of phase 1

- No dial is drawn yet. Today shows the hero, guidance and the ordered list (the accessible form).
- Today's alarm items have no adherence status joined, so past items read "Not recorded".
- The hour-before-alarm early I'M UP and the "Desk pending" panel are reachable through "Classic Home", not on the D2 Today.
- Two Desk presence loops cannot run at once: the D2 shell suspends its loop while Classic Home is open. The takeover Home runs its own loop.
- The philosophy text is verbatim from PHILOSOPHY.md. Its §1 asks for a spot-check against the printed editions before release.
