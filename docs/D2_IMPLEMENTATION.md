# Direction 2 ("dial-first") implementation

Branch `feature/d2-ui`, cut from `origin/feature/v1.2-on-rc` (`f246cea`) on 4 Dec 2026. The owner approved implementing Direction 2. Phase 1 built the foundation (design system, shell, pure core). **Phase 2** built the seven screen areas on separate `d2/*` branches and merged them here; the integration (this document's current state) wired them into the shell. The app is not renamed, bundle IDs are unchanged, and every alarm mechanism, reliability safeguard, scheduling rule and emergency control goes through the existing `AlarmEngine` / `BlockingManager` APIs, unchanged.

**Nothing in the SwiftUI layer has been compiled against the iOS SDK.** Linux has no iOS SDK: every Swift file passes `swiftc -parse` and the repo's tree-sitter check, the pure core is compiled and unit-tested, and cross-area initializers and members were checked by script (§7). The first Xcode build (§8) and the device test plan (§9) must pass before shipping.

Design source: Figma file `UbA3K4rpzwdduaT1AcSQWE`.
- Page 01 · Design System (`2:72`): variable collection `VariableCollectionId:2:81` with the modes Dark `2:2` and Daylight `2:3`, plus the `LI/*` components.
- Page 06 · Direction 2 (`2:77`), section `51:1153`. Each area README maps its screens to frame ids.

Binding copy and rules come from `docs/lock-in/*` on `strategy/lock-in`:
- GLOSSARY: terms, readiness row, countdowns, holds, lights out.
- GUIDANCE: owner lines, used verbatim.
- PHILOSOPHY: the only source for quotes.
- ARCHITECTURE A1–A3: navigation by state, nested exceptions, emergency.
- DECISIONS: #5 Settings hides tabs; #6 philosophy ON; #11 wake-only emergency; #12 audible fallback with consent.

---

## 1. Merges into this branch

### 1.1 Phase 1 merges

| Merge | What it brings | Conflicts and how they were resolved |
|---|---|---|
| `origin/validation/alarm-engine` | The approved engine decisions. Emergency `.currentWakeAlarm` scope (stops the current wake alarm only). The consent-gated audible fallback. Wrist-delivery confirmation. Pure core `EngineValidation.swift` with tests. DEBUG hooks. | None (fast, clean). Production call sites still use `emergencyDisarm()` = `.allFuture`, exactly as on v1.2. The new scope is reachable only through DEBUG hooks and is behind `UIFlags.wakeOnlyEmergency` (OFF) for the D2 UI. |
| `origin/feature/subscriptions` | StoreKit 2 layer (`WakeLock/Store/SubscriptionStore.swift`), `Shared/Core/Subscription.swift`, `WakeLock.storekit`, docs. `SubscriptionStore.isEnabled` stays **false**. | 2 files, both resolved by keeping both sides. **`WakeLock/WakeLockApp.swift`**: kept `AlarmEngine.shared` (v1.2, required by the Desk intent bridge and `BlockingManager`) instead of `AlarmEngine()`. Kept the v1.2 `init()` (DeskIntentBridge) and `onOpenURL` (AppRouter). Added the subscriptions `@StateObject`, its `environmentObject` and the guarded `recompute()` on foreground. **`WakeLock.xcodeproj/project.pbxproj`**: 6 hunks, union of both sides. Build files, file references, Core group children and the WakeLock group children (Desk/Sleep/Dev + Store/storekit) were kept from both. Both new groups were kept (v1.2 `Config` with the ActivityMonitor entitlements, subscriptions `Store`). The subscription sources were placed in the **app** target's Sources phase, not the ActivityMonitor extension's (the conflict hunk sat at that boundary). The duplicated `silence.wav`/`Reconciler.swift` reference lines were de-duplicated. The result opens with the `xcodeproj` gem (targets: WakeLock 47 → 65 sources after D2, WakeLockWidget 8, WakeLockActivityMonitor 2). |

After both merges, the pure core ran 268 tests with 2 failures. Both failures are the known harness path artefact in `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources`.

### 1.2 Phase 2 merges (integration, 4 Dec 2026)

Each area was built from `origin/feature/d2-ui` on its own branch, touching only its own folders, and merged with `--no-ff`:

| Branch | Commit(s) | Area |
|---|---|---|
| `d2/today` | `1105ec2` | Today: the day dial, legend, ordered list, wind down / lights out |
| `d2/plan` | `d9204fd` | Plan tab: editing on the dial, Week, create, skip / rest (flagged) |
| `d2/sleep` | `0e3d21e` | Sleep + wake editor, reminders, bedtime emergency unlock, Tonight card |
| `d2/alarm` | `e83f7fb` | Ringing takeover, Emergency hub, test alarm, consent, alarm settings |
| `d2/progress` | `942f3c0` | Progress tab (week dials, month heat map), Evening review |
| `d2/onboarding` | `caba44a`, `098f097` | Onboarding (fast / full paths), day reveal, paywall |
| `d2/more` | `8dad5a8` | D2 Settings, readiness list, Desk Lock screens, failure banners, Focus / Creator (flagged) |

- **Conflicts:** none. The areas used separate files.
- **Duplicate declarations:** none. All 512 top-level type names are unique; no two extensions of the same type (`D2EngineAdapter`, `View`, `TodayRoutes`, …) declare the same member; no duplicate top-level functions.
- **Cross-area seam fixed:** onboarding expected `D2AudibleFallbackConsentView(source:onDone:)`; the Alarm area built `D2AudibleConsentView(source:onDone:)` with the same labels. The call site in `WakeLockApp.swift` uses `D2AudibleConsentView` (no wrapper type).

## 2. Architecture

```
RootView (WakeLockApp.swift)
 ├─ not onboarded:  direction2 ? D2OnboardingView : OnboardingView (v1.2)
 │     D2OnboardingView's "Design the rest of my day" exit writes the one-shot
 │     UserDefaults "d2.pendingTab" = "plan"; D2RootView reads and clears it on appear.
 ├─ UIFlags.direction2 == false → HomeView (v1.2, unchanged)
 └─ UIFlags.direction2 == true  → D2RootView (WakeLock/D2/Shell)
       ├─ takeover (NavPolicy .takeover, latched until "Back to Today" after it stopped)
       │     D2AlarmSurfaces.useClassicTakeover → existing HomeView + "Back to Today"
       │     else Desk Lock only (latched deskTakeover, no phone alarm) → D2DeskSessionView
       │     else → D2AlarmTakeoverView (I'M UP 5-s hold, I'M HERE, Desk panel, Emergency,
       │            After-I'M-UP, "Did it reach your Watch?"); its Emergency hub's bedtime
       │            unlock opens D2BedtimeUnlockSheet over the takeover
       └─ tabs: Today · Plan · Progress (LITabBar, floating capsule)
             each tab = NavigationStack(path: [D2Route])
             Today    = TodayView(now:nav:routes: .shell(sheet:path:openClassicHome:))
             Plan     = PlanRootView(sheet:path:)
             Progress = D2ProgressView(now:path:)
             Classic Home = existing HomeView (fullScreenCover) — hour-before early I'M UP,
                            Desk pending panel
```

**Pushed destinations (`D2Route`)**

| Route | View | Pushed from |
|---|---|---|
| `.settings` | `D2SettingsView()` (tab bar hidden, DECISIONS #5) | the gear on every tab |
| `.adherence` | `AdherenceView()` (existing) | Progress, Sleep |
| `.attendance` | `AttendanceView()` (existing) | Progress |
| `.sleep(SleepNightGroup?)` | `D2SleepScreen(initialGroup:backTitle:addAlarm:editAlarm:openRecord:)` | Plan "Sleep and wind down", Today's Tonight card |
| `.alarm(UUID)` | `D2AlarmConfigView(scheduleID:)` | Plan › a commitment › "Sound and arming" |

**Sheets (`D2Sheet`)**

| Case | View |
|---|---|
| `.editSchedule(s)`, `.newSchedule` | `ScheduleEditorView` (existing) |
| `.sleepTarget`, `.reminders` | `SleepTargetSheet`, `RemindersSheet` (existing; kept for compatibility, no D2 caller left in Plan) |
| `.readiness` | `NavigationStack { D2ReadinessListView() }` (the old `ReadinessView` is inside it as "Arming details") |
| `.emergencyHub` | `D2EmergencyHubView(onOutcome:openBedtimeUnlock:close:)`; `.paused` → `.alarmPaused`; bedtime unlock → `.bedtimeUnlock` |
| `.emergencyDisarm` | `EmergencyDisarmView` (v1.2, fallback route) |
| `.testAlarm` | `D2TestAlarmView(close:)` |
| `.audibleConsent` | `D2AudibleConsentView(source: .settings, onDone:)` (records nothing while its flag is OFF) |
| `.alarmPaused` | `D2AlarmPausedView(onBack:)` ("Resume arming") |
| `.armedDetail(UUID?)` | `D2AlarmArmedDetailView(scheduleID:runTest:close:)` |
| `.bedtimeUnlock` | `D2BedtimeUnlockSheet(close:)` (3-s hold, VoiceOver action) |

**Today's routes (`TodayRoutes.shell`)**: gear → `.settings`; readiness row / "Review tomorrow" → `.readiness`; Emergency → `.emergencyHub`; "Run test alarm" → `.testAlarm`; Desk proof → Classic Home; sun drag → `.editSchedule`; Tonight card → `.sleep(nil)` / `.newSchedule`.

**Today embeds other areas' pieces** through `TodayScreenView`'s `bannerSlot` / `cardsSlot` (so it stays engine-free for previews):
- `D2FailureBannerSlot(now:openReadiness:)` (More) above the dial, and at the top of the ordered list;
- `D2DeskTodayCard(now:)` (More) and `D2SleepTonightCard(now:openEditor:addAlarm:)` (Sleep) under the hero, except at lights out and in Locked In;
- Emergency is shown when `model.showsEmergency || nav.showsEmergency || D2BedtimeUnlock.isAvailable`;
- guidance lines obey `MoreSettings.showsGuidance(isCritical:enabled:)` with `@AppStorage(MoreSettings.guidanceEnabledKey)` (default ON). Critical = alarm problem, ringing, lights out without a confirmed test alarm.

**The pure core** (`Shared/Core/D2/`, compiled into the app target and the SPM `WakeLockCore` target, tested on Linux) holds every decision; views only draw what it returns: `NavPolicy`, `TodayResolver` / `TodayScreenResolver`, `DayDialModel`, `DialListModel`, `PlanModel` / `PlanPrecedence` / `PlanNesting` / `PlanExceptions` / `PlanEdit`, `SleepEditor`, `AlarmSurfaces` / `AlarmEmergency` / `AlarmConfig`, `ProgressModel` / `ProgressEveningReview`, `OnboardingFlow` / `OnboardingPaywall`, `MoreSettings` / `MoreReadiness` / `MoreFailures` / `MoreDesk` / `MoreFocus`, `HoldPurpose`, `PhilosophyLibrary`, `D2Format`.

**The adapters** (`D2EngineAdapter` + `D2EngineAdapter+<Area>.swift`, `D2AlarmAdapter`, `D2SleepActions`, `D2MoreActions`) are the only places that read or write the engine, and only through existing APIs (`upsert`, `setEnabled`, `setManualBedtime`, `setSleepTarget`, `useRecommendedBedtime`, `setWindDown`, `imUp`, `emergencyDisarm()`, `emergencyDisarm(scope:)` (flag-gated), `resumeArming`, `runQuickTest`, `confirmWristDelivery`, `clearWristConfirmation`, `recordAudibleFallbackConsent` (flag-gated), `updateSettings`, `verifyNow`, `BlockingManager.emergencyUnlock`, …). Arming comes from `status(now:)` / `nextOccurrence` (RC U8), never from schedules alone.

### Navigation policy (ARCHITECTURE A1), as implemented

| State | Behaviour |
|---|---|
| Wake ringing / running | Takeover = `D2AlarmTakeoverView`. No tabs, all D2 sheets and pushes closed. "Back to Today" only after the sequence stopped. |
| Desk / Work Lock ringing | Desk only → `D2DeskSessionView` (its own presence loop). Work Lock, or Desk together with a phone alarm → `D2AlarmTakeoverView` (I'M HERE / Desk panel). Minimise needs `UIFlags.deskMinimise` (OFF). |
| Focus Flexible / Committed, Locked In immersive, Creator pinned countdown | Modelled and tested; views exist behind `UIFlags.focusCommitments` / `creatorWindows` (OFF) and show "not available" notices. No engine source. |
| Wind down | Today: "LIGHTS OUT IN 25 min", owner line, moon/sun handles on the dial, "Review tomorrow". |
| Lights out | Tab bar dimmed. Owner line only with a confirmed wrist test; else the GLOSSARY warning + "Run test alarm" (D2 test alarm sheet). |
| Bedtime blocking applied | Today shows Emergency; the hub offers "Unlock bedtime blocking" → `D2BedtimeUnlockSheet`. |
| Settings | Pushed `D2SettingsView`. Tab bar hidden (DECISIONS #5). Ringing still wins. |

## 3. Flags

| Flag | Default | Meaning |
|---|---|---|
| `UIFlags.direction2` (UserDefaults `ui.direction2.enabled`) | **ON** on this branch (`direction2Default = true`) | D2 shell and D2 onboarding. Settings › About › Interface › "Direction 2 interface" switches back to the v1.2 Home live (v1.2 Settings › Advanced has the same switch). **The classic interface is kept as a developer safeguard** (owner, 5 Dec 2026). Set `direction2Default = false` to ship the old UI by default. |
| `D2AlarmSurfaces.useClassicTakeover` (UserDefaults `d2.alarm.classicTakeover`) | OFF | Per-device: the existing v1.2 ringing Home as the takeover inside the D2 shell. Toggle: Settings › About › Interface › "Classic ringing screen". **Kept as a developer safeguard** (owner, 5 Dec 2026), in release builds too. |
| `PhilosophyLibrary.enabledKey` (`d2.dailyPhilosophy.enabled`) | ON (owner #6) | Daily philosophy. One tap on Today hides it; Settings or the onboarding done screen turns it back on. |
| `MoreSettings.guidanceEnabledKey` (`d2.guidanceLines.enabled`) | ON | Guidance lines. OFF hides calm lines only; critical warnings always show. |
| `UIFlags.deskMinimise` | OFF | Desk takeover → pinned bar on Today. |
| `UIFlags.focusCommitments` | OFF | Focus / Deep Work, strictness, Locked In immersive, Focus/Custom in Plan create (preview only). Needs the Day engine + Family Controls distribution. |
| `UIFlags.creatorWindows` | OFF | Creator windows, nested windows in Plan, Creator view. No window budget (owner, 5 Dec 2026): structural checks only, scoped deltas (§13). Creator Browser not implemented. |
| `UIFlags.audibleFallbackConsent` | OFF | Consent step (onboarding, alarm Sound settings, after "It didn't"). Engine logic merged; copy v1 (owner edits of 5 Dec 2026 applied) is **pending owner approval**; device tests V1–V12. |
| `UIFlags.wakeOnlyEmergency` | OFF | Emergency "Stop this wake alarm" (`.currentWakeAlarm`) + explicit "Turn off future alarms". OFF = one action, `emergencyDisarm()` (`.allFuture`), exactly v1.2. |
| `UIFlags.exitOffer` | OFF | Onboarding paywall's one-time exit offer (PW-X). Pricing undecided. Read through `D2OnboardingFlags.exitOffer`. |
| `UIFlags.oneDaySkips` | OFF | Plan: skip one day of a repeating alarm, rest days. Owner APPROVED subject to engine testing (5 Dec 2026); the ARCHITECTURE §3.2 engine change is implemented and unit-tested (§13). The engine reads the exception log only while this is ON, so OFF is exactly v1.2. Turn ON only after device tests S1–S10 (§9) pass. Read through `PlanFlags.oneDaySkips`. |
| `UIFlags.paywall` | = `SubscriptionStore.isEnabled` = false | Onboarding paywall. |
| `D2OnboardingFlags.paywallPreview` | DEBUG only, launch arg `-WakeLockD2PaywallPreview YES` | Walks the paywall with reference prices; nothing can be bought. |

Nothing behind an OFF flag is shown as operational.

## 4. File map

```
Shared/Core/D2/                      pure, Linux-testable (SPM target WakeLockCore + app target)
  D2Format, DayDialModel, NavState, TodayState, DialAccessibility, HoldPurpose,
  PhilosophyLibrary, PhilosophyEntries (GENERATED)                    phase 1
  TodayScreen                                                         Today
  PlanModel, PlanPrecedence, PlanNesting, PlanExceptions, PlanEdit    Plan
  SleepEditor                                                         Sleep
  AlarmSurfaces, AlarmEmergency, AlarmConfig                          Alarm
  ProgressModel, ProgressEveningReview                                Progress
  OnboardingFlow, OnboardingPaywall                                   Onboarding
  MoreSettings, MoreReadiness, MoreFailures, MoreDesk, MoreFocus      More
Tests/WakeLockCoreTests/D2CoreTests (31), D2TodayTests (19), D2PlanTests (28),
  D2SleepTests (19), D2AlarmTests (31), D2ProgressTests (18), D2OnboardingTests (26),
  D2MoreTests (21)
WakeLock/D2/
  UIFlags.swift
  DesignSystem/   LITokens, LIButton, LIHoldToConfirm, LIControls, LIContent, LIChrome
  Shell/          D2RootView (shell, D2Route, D2Sheet), D2EngineAdapter
  Screens/        D2Placeholders (only D2Header is left; used by Progress)
  Today/          TodayView (entry), TodayScreenView, LIDayDial, TodayRoutes,
                  D2EngineAdapter+Today, TodaySamples, README
  Plan/           PlanRootView (entry), PlanDialView, PlanCreateSheet, PlanCommitmentEditorSheet,
                  PlanSkipRestSheet, PlanNestedWindowSheet, D2EngineAdapter+Plan, README
  Sleep/          D2SleepScreen (entry), D2SleepDial, D2SleepSettings, D2BedtimeUnlock,
                  D2SleepTonightCard, D2EngineAdapter+Sleep, README
  Alarm/          D2AlarmEntry (entry list), D2AlarmTakeoverView, D2EmergencyHubView,
                  D2AlarmResultViews, D2TestAlarmView, D2AudibleConsentView, D2AlarmConfigView,
                  D2AlarmComponents, D2EngineAdapter+Alarm, README
  Progress/       D2ProgressView (entry), D2ProgressDial, D2EveningReviewView,
                  EveningReviewStore, D2EngineAdapter+Progress, README
  Onboarding/     D2OnboardingView (+Start, +Questions, +Finish, +Footer), D2OnboardingDayReveal,
                  D2OnboardingPaywallView, D2OnboardingComponents, README
  More/           D2EngineAdapter+More, Settings/ (D2SettingsView, D2SettingsPages,
                  D2ReadinessListView, MoreSettingsComponents), Desk/ (D2DeskSettingsView,
                  D2DeskSessionView), Failure/D2FailureBanner, Focus/D2FocusViews,
                  Creator/D2CreatorWindowView, README
scripts/add_d2_to_project.rb         adds WakeLock/D2/** + Shared/Core/D2/** to the app target
scripts/gen_d2_philosophy.py         regenerates PhilosophyEntries.swift
```

Existing (non-D2) files changed, all small and additive:
- `WakeLock/WakeLockApp.swift`: root switch on `UIFlags.direction2` (phase 1); D2 onboarding when `direction2` is on (integration).
- `WakeLock/Views/SettingsView.swift`: "Direction 2 interface" toggle and "Today › Daily philosophy" (phase 1).
- `WakeLock/Sleep/SleepSettingsViews.swift` (`BlockingSection`, shown by `BlockingPreviewScreen`, the Blocking page of both the v1.2 and the D2 Settings, and by the D2 readiness list): the long-press-only "Emergency unlock (hold)" button gains an accessibility hint and a named VoiceOver / Switch Control action "Unlock", which asks for confirmation in an alert and then calls the same `blocking.emergencyUnlock()`. The 3-s long press is unchanged. (`D2BedtimeUnlockView` was not dropped into the v1.2 `Form`: an LI hold control inside a Form row risks gesture conflicts; the action is the smaller, safer fix.)

`WakeLock/Views/DesignSystem.swift` and every `AlarmEngine*.swift` are **not** modified.

## 5. Component APIs (design system)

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

**Entry views** (exact initializers, verified against declarations by script):

```swift
TodayView(now: Date, nav: NavState, routes: TodayRoutes)
PlanRootView(sheet: Binding<D2Sheet?>, path: Binding<[D2Route]>)
D2ProgressView(now: Date, path: Binding<[D2Route]>)
D2SettingsView()
D2ReadinessListView()
D2SleepScreen(initialGroup: SleepNightGroup?, backTitle: String?, addAlarm:, editAlarm:, openRecord:)
D2SleepTonightCard(now:, openEditor:, addAlarm:);  D2BedtimeUnlockView(onUnlocked:);  D2BedtimeUnlockSheet(close:)
D2AlarmTakeoverView(onBackToToday:, openBedtimeUnlock:, openReadiness:)
D2EmergencyHubView(onOutcome: (EmergencyResult) -> Void, openBedtimeUnlock:, close:)
D2AlarmPausedView(onBack:);  D2TestAlarmView(close:);  D2AudibleConsentView(source:, onDone:)
D2AlarmConfigView(scheduleID: UUID);  D2AlarmArmedDetailView(scheduleID: UUID?, runTest:, close:)
D2DeskSessionView(onMinimise: (() -> Void)?, onDone:);  D2DeskTodayCard(now:);  D2DeskPinnedBar(now:restore:)
D2FailureBannerSlot(now:, openReadiness:)
D2OnboardingView(audibleConsent: D2AudibleConsentProvider?, onFinish: ((D2OnboardingExit) -> Void)?)
D2EveningReviewSheet(day:now:onClose:)
```

## 6. Per-area status

| Area | Figma | Built | Not built / limited | Tests |
|---|---|---|---|---|
| Today | 1a–1i, 1d-b | 24-h dial (sleep band, wind-down arc, arcs, ticks, now hand), legend + "Reading the dial", ordered list at AX sizes / VoiceOver, SE sizing, moon drag saves bedtime, sun drag opens the editor, kept/missed joined from attendance, morning state after I'M UP, wired banner / Desk / Tonight cards | 1e/1f/1g flagged (no data: allowed-app chips, Instagram/TikTok buttons); pinned Creator countdown | 19 |
| Plan | 2a–2i | Today / Tomorrow / Week, 44-pt handles, staged drag with Save/Cancel, draw-to-create, create sheet (Wake, Desk, Work, Sleep), conflicts ladder, commitment sheet (+ "Sound and arming" push), skip a one-off, list fallback with adjustable rows | Repeating skips and rest days built on the engine, flag OFF (`oneDaySkips`, §13); Focus / Creator / Custom preview only; nested windows flagged (no budget, scoped deltas) | 31 + 12 |
| Sleep | 3a–3d | Sleep+wake dial editor, Weekdays/Weekend, wake review with conflicts, reminders sheet, More (mode, countdown, blocking, Health), Last night (Health only), bedtime emergency unlock with VoiceOver path, Tonight card | 3b auto-move of linked commitments, ratchet line, 3c rest-day line | 19 |
| Alarm | 4a, 4c (layout), S07–S09 | LI takeover with I'M UP hold (existing `HoldToEnd`), I'M HERE, Desk panel, Emergency hub (flag-aware scopes), Paused, After-I'M-UP, test alarm + wrist question, consent (flagged), alarm settings (duration, mornings ahead, sound, safeguards, arming status) | 4b, 4d, 4e (need `focusCommitments`) | 31 |
| Progress | 5a–5c | Week dials, month heat map, evidence rows, streaks (month), ordered list, empty states, Evening review (local, deletable) | "Unscheduled windows" row, protected focus (no source) | 18 |
| Onboarding | 6a, 6b, D1 onboarding/paywall | Fast + full paths, v1.2 parity (permissions, first schedule, real quick test with I'M UP, Watch checklist, skip with consequence), day reveal, contract, paywall (StoreKit 2, off), exit offer (off) | Wordmark asset (SF Symbol stand-in); 6a dial not draggable | 26 |
| More | S1–S3, Desk 10–14, F3–F6, Focus, Creator | Settings in five groups (every v1.2 item mapped), readiness list with fixes, Desk Lock settings/pairing/session/scanner/Today card, failure banners, Focus/Creator views (flagged notices) | "Start Deep Work on arrival", "Keep home time", Creator Browser | 21 |

## 7. Compile and test status (integration)

- **Pure core** (Linux, Swift 6.1.3, `swift test` via the scratchpad harness): **462 tests, 460 pass**. The 2 failures are the known harness path artefact in `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources` (`silence.caf`, `alert_audible.caf`); they also fail on the unmodified baseline and pass on a Mac checkout. Every D2 suite passes (31 + 19 + 28 + 19 + 31 + 18 + 26 + 21).
- **Syntax:** all 163 Swift files in the repo pass `swiftc -parse` (Swift 6.1.3) and `scripts/swift_syntax_check.py` (tree-sitter).
- **Cross-area symbol checks** (scripts in the integrator's scratchpad, regex-based, no type checker):
  - duplicate top-level types / functions / extension members: none;
  - every `TypeName.member` reference in `WakeLock/D2/**` and `WakeLockApp.swift` to a repo type resolves to a declared member (0 unresolved; the check was validated by injecting a bad reference);
  - 966 initializer call sites checked against explicit or memberwise initializers: no real mismatch (the remaining flags were parser false positives, verified by hand: `@ViewBuilder let content` trailing closures, one-line nested structs);
  - no type referenced in D2 code is undeclared except Apple / standard-library types.
- **Not checked:** type inference, generic constraints, SwiftUI API availability, actor isolation, runtime behaviour. `scripts/rc_check.sh` needs `xcodebuild` (Mac).
- **Xcode project:** `scripts/add_d2_to_project.rb` (xcodeproj 1.28.1) added 70 files; a second run adds 0. App target WakeLock 65 → 135 sources (88 D2 files = every `.swift` under `WakeLock/D2` and `Shared/Core/D2`, no duplicates, no missing). WakeLockWidget (8) and WakeLockActivityMonitor (2) unchanged: they compile only specific `Shared/` files, never `Shared/Core`, so D2 core files belong only to the app target. READMEs and tests are not in the project.

## 8. First Xcode build checklist

1. `git checkout feature/d2-ui`, open `WakeLock.xcodeproj` in Xcode 26.x (iOS 26.1 target), build the WakeLock scheme. Then `swift test` (expect all tests to pass on the Mac, including the two EngineRules path tests).
2. Fix type-check errors in `WakeLock/D2/**`. APIs merged from all areas, deduplicated, most likely to need a tweak first:
   1. `@Environment(\.accessibilityVoiceOverEnabled)` (Today, Plan, Sleep, Progress). If the key path doesn't exist, use `UIAccessibility.isVoiceOverRunning` + `voiceOverStatusDidChangeNotification`.
   2. iOS 17 named coordinate spaces: `.coordinateSpace(.named(_:))`, `DragGesture(minimumDistance:coordinateSpace: .named(...))`, `SpatialTapGesture(coordinateSpace:)` (Today, Plan).
   3. `LISheet`'s defaulted generic `footer:` trailing closure, including `if`/`else` inside it (Alarm, Progress, More, phase 1).
   4. `.sensoryFeedback(.selection, trigger:)`, including on `ClockTime` (needs `Equatable`) (Plan, Sleep).
   5. `onChange(of:initial:_:)` / two-argument `onChange` with private `Equatable` structs (Alarm, Progress, shell).
   6. `LongPressGesture.sequenced(before:)` + `.onChanged` matching `.second(true, drag?)`; `onLongPressGesture(minimumDuration:perform:onPressingChanged:)`; `.gesture(_:including:)` (Plan, Today, Sleep).
   7. `.accessibilityAdjustableAction` (Plan, Onboarding); `accessibilityRepresentation` in `LIToggleStyle` (phase 1).
   8. `Canvas` (Alarm pulse comb, Onboarding signature with `DragGesture(minimumDistance: 0)`).
   9. `Path.addArc(... clockwise: false)` direction with y down: arcs must run clockwise from 12AM at the top (Plan, Onboarding 6a, Today dial).
   10. `.fontWeight(_:)` after `.liFont` (Progress, Onboarding, More); `Font.width(.expanded)`; `UIContentSizeCategory(DynamicTypeSize)` / `UIFontMetrics.scaledValue(for:compatibleWith:)` in `LIType.font` (phase 1).
   11. Generic views with `@ViewBuilder let content` memberwise inits and trailing closures: `D2Card`, `D2SleepRow`, `LIDayDial<Centre>` (Alarm, Sleep, Today).
   12. `navigationDestination(item:destination:)` (More readiness list); `navigationDestination(for:destination:)` given a method reference (shell); a value-less `NavigationLink { } label: { }` inside `NavigationStack(path:)` (Sleep).
   13. `.sheet(item:)` with nested `Identifiable` structs; sheet-on-sheet (`ScheduleEditorView` / `SleepTargetSheet` from Plan sheets); `.fullScreenCover` hosting the exit offer from inside the paywall step.
   14. `.familyActivityPicker(isPresented:selection:)` on a Button inside a VStack (Sleep, Onboarding).
   15. `TextField(_:text:axis:)` with `.lineLimit(1...3)` (Progress, More pairing sheet).
   16. `.alert(_:isPresented:actions:message:)` with a computed `String` title (Alarm).
   17. `switch` on an `Optional` inside a `@ViewBuilder`; `if let phase` shorthand on a computed property (Alarm, More).
   18. `LISegmented` tuple arrays built with `.map`; `ForEach` over tuples with `id: \.0`, over `Array(enumerated())` with `id: \.element` / `\.offset`, over an `ArraySlice` (Alarm, Plan, More, Progress).
   19. `Path.strokedPath(_:)` then `.fill` / `.stroke(style:)`; `Circle().inset(by:)` (Progress).
   20. `TimelineView(.everyMinute)`; two `TimelineView`s in the onboarding test step and its footer.
   21. StoreKit: `manageSubscriptionsSheet(isPresented:)`; `Product.SubscriptionInfo.introductoryOffer?.paymentMode == .freeTrial` with `isEligibleForTrial`.
   22. `presentationCornerRadius`; `preferredColorScheme(.dark)` on the takeover; `ViewThatFits`; `.contentTransition(.numericText())`; `#Preview(_:traits: .fixedLayout(width:height:))`; `ListFormatter.localizedString(byJoining:)`; `AttendanceRecord.Method` comparison `r.method == .health`.
   23. Integration code: `.onChange(of: D2EngineAdapter.deskTakeoverApplies(engine, now: now))` inside the `TimelineView`; `AnyView` slots passed into `TodayScreenView`; `.sheet(isPresented:)` attached to `D2AlarmTakeoverView`, which presents its own sheets.
   24. 5 Dec 2026 decisions: `AlarmEngine.applyPlanException` / `recordPlannedExceptions` (main-actor engine reading `UIFlags.oneDaySkips` and `PlanExceptionStore` from the D2 folder), the non-escaping `label:` closure calling `sessionLabel`; `.alert(_:isPresented:actions:message:)` with an `if let` message in `HoldToConfirm`; `.accessibilityAction(named:)` + `.alert` on `OverrideSheet`'s ring; `let notice = …` inside the `switch` of `D2WristQuestionView`; `ForEach(Array(issues.enumerated()), id: \.offset)` in `PlanNestedWindowSheet`; exhaustive `switch`es over the new `AttendanceRecord.Outcome.skipped/.rest` and `DayStatus.rest/.skipped` (all updated by hand).
3. Run the device test plan (§9). Nothing behind an OFF flag needs to pass before the flags stay OFF, but **every §9 A-block test must pass before shipping D2 with `direction2Default = true`**; otherwise set it to `false` (or turn on the classic ringing screen) for release.

## 9. Device test plan (ordered; alarm reliability first)

Run on a real iPhone with a paired Apple Watch, iOS 26.1, from a build of this branch. Repeat A1–A3 with the app foregrounded, backgrounded, force-quit, and the phone locked; also open from the Live Activity (`wakelock://ringing`).

**A. Alarm reliability (blocking: must pass before shipping)**
1. **Ringing takeover (wake):** a real alarm a few minutes ahead → D2 takeover full screen, no tabs, every sheet/push closed (also when a Plan sheet or Settings was open). Live Activity tap lands on the takeover.
2. **I'M UP hold:** letting go at 4 s ends nothing; a 5-s hold ends the morning; the After-I'M-UP screen shows; "Back to Today" appears only after the sequence stopped. VoiceOver: "End morning" action → confirmation → ends. Failed I'M UP (simulated AlarmKit failure): critical notice, Emergency reachable. Hour-before early I'M UP still works from Classic Home.
3. **Emergency, `wakeOnlyEmergency` OFF (shipping state):** Today / takeover Emergency → consequence → 3-s hold → everything stops and arming pauses (`.allFuture`, same as v1.2) → Paused screen → "Resume arming" re-arms (check the readiness row). VoiceOver "Confirm emergency" path works.
4. **Emergency, `wakeOnlyEmergency` ON (DEBUG build, V1–V12 of ALARM_ENGINE_VALIDATION):** "Stop this wake alarm" keeps tomorrow armed and a ringing Desk session keeps ringing; "Turn off future alarms" pauses everything; with nothing ringing only "Turn off future alarms" is offered.
5. **Test alarm:** Today "Run test alarm" (lights out without confirmation) → D2 test sheet → quick test rings in the takeover → ends without the early question → "Did it reach your Watch?": "It reached my Watch" stores the confirmation and Lights out then shows the owner line; "It didn't" clears it (owner-approved) and says so: with the sound backup allowed earlier (DEBUG consent hook), "Your Watch confirmation is cleared. Because you allowed a sound backup, your alarms will now play sound after 5 minutes if you haven't held I'M UP." and the next morning is armed `-esc5`; without consent, "…Your alarms stay silent…" and nothing becomes audible (check the Diagnostics schedule listing: 0 audible). Settings › Test alarm and the readiness list's test also ring.
6. **Upgrade from the RC / v1.2 build preserving settings:** install over an RC build with existing alarms, bedtime, wind-down reminders, Desk pairing, blocking selection and attendance history. Expect: onboarding is skipped (`onboarded` / existing schedules), D2 Today shows the same alarms armed (readiness "Alarm h:mm ✓"), Plan lists every schedule, Sleep shows the same bedtime/target/reminders, Progress shows the old history, the Mac stays paired, blocking still applies at bedtime. Toggle "Direction 2 interface" OFF → v1.2 Home identical to before; ON → back.
7. **Work Lock** reads "I'M HERE"; **Desk Lock only:** `D2DeskSessionView` (pending/on-time hero, 5-min grace, scan → confirmed → "Back to Today"; confirm after 5 min reads "late", recorded as kept; run-out → missed on Today); **Wake + Desk together:** I'M UP ends the wake only, the Desk session keeps ringing; Desk Emergency → existing `OverrideSheet`, **3-s hold** (was 5 s; owner, 5 Dec 2026): letting go at 2 s ends nothing, 3 s ends it, recorded as an override; VoiceOver "Override now" → "Override this Desk Lock?" → Cancel ends nothing, "Override now" ends it.
8. **Classic ringing screen** (About › Interface): the v1.2 ringing Home appears as the takeover and works end to end.
9. **Bedtime blocking emergency:** while blocking applies, Today shows Emergency → hub → "Unlock bedtime blocking" → 3-s hold unlocks; VoiceOver double-tap → alert → confirm unlocks; attendance shows the override. From the takeover's hub, the unlock sheet appears over the takeover. The shared `BlockingSection` (the Blocking page in both Settings, `BlockingPreviewScreen`): the 3-s long press still unlocks, and the VoiceOver "Unlock" action → alert → unlocks.

**B. Scheduling and editing**
10. Plan: move an alarm on the dial › Save → re-armed at the new time (readiness, Classic Home). Running alarm: no handles, "Running now", On toggle disabled.
11. Plan/Today/Sleep sleep handles: moon in recommended mode changes the target in 15-min steps, own bedtime in 5 min; 6–10 h limits refuse with the banner; sun keeps the sleep opportunity, review → Save re-arms, Cancel restores; sun disabled during a test alarm.
12. Plan: draw a 9 h arc → Sleep; 1 h arc → Wake; Desk Lock with no Mac shows the warning; "More alarm options" opens the existing editor; skip a one-off (no missed record); repeating skip / rest day disabled with the reason (flag OFF; ON: S1–S10); Week rows match.
13. Plan › commitment › "Sound and arming" → `D2AlarmConfigView`: Silent → Audible asks for confirmation; a running alarm's sound is locked; safeguards match `logAudibleSafeguards()`; duration 90 min reads 8 s spacing and 1 morning armed.
14. Sleep reminders: each option schedules the right notification; countdown toggle starts/ends the Live Activity.

**C. Onboarding and upgrade paths**
15. Fresh install, fast path (paywall off): Alarms + Notifications permissions, real test with the Watch (12 pulses), I'M UP hold, "Yes, I felt it" records the confirmation, done screen, schedule visible in Plan. Alarms denied: warning + Open Settings, nothing claims armed.
16. Full path with Screen Time provisioned: picker saves; blocking turns on only after the commit. "Design the rest of my day" lands on Plan once.
17. Replay the introduction (About): adds one alarm, earlier alarms untouched.
18. Paywall (sandbox, `SubscriptionStore.isEnabled` ON, DEBUG only): trial only when eligible, charge date, Close → saved disabled, purchase → armed, restore, Ask to Buy.

**D. Today, Progress, Settings**
19. Today 2:30 PM free: dial marks at the right positions, legend shows only drawn marks, long press explains, philosophy × hides it. Wind down and lights-out states as in the Today README. Morning after I'M UP with a Desk Lock 10 min later.
20. Failure banners: revoke Alarms → banner + fix; Desk with the Mac off network (F4); time-zone change (F6, "Keep local time").
21. Progress: new install empty states; I'M UP → filled mark; run-out → dashed mark + exception row; Health off note; emergency → half-tone mark and streak reset; Evening review save/edit/delete persists across relaunch.
22. Settings: gear pushes D2 Settings and hides the tab bar; every row opens its target; release build shows no Device tests; readiness rows (Alarms / Screen Time / Live Activities revoked states); guidance lines OFF hides calm lines but not warnings.

**S. One-day skips and rest days (`UIFlags.oneDaySkips` ON in a DEBUG build; all must pass before the flag ships ON)**
- S1. **Skip tomorrow while armed:** two repeating wake-ups armed (readiness ✓). Plan › Tomorrow › wake › Skip → the Diagnostics log shows "Plan exception saved" and a reconcile that cancels exactly tomorrow's alarms; the schedule listing shows no alarm tomorrow and the day after still fully armed. Tomorrow nothing rings.
- S2. **Unskip:** reopen Skip or rest › "Undo skip" → tomorrow is re-armed in full (listing count = sequence count, no duplicates).
- S3. **60-s lock / running:** try to skip a morning 30 s before it starts, while it rings, and while it runs → refused with "It's ringing, running or starts in less than a minute…"; nothing cancelled; I'M UP still ends it.
- S4. **Merged morning:** two wake-ups 5 min apart (one merged sequence). Skip one → still rings; skip both → cancelled.
- S5. **Rest day:** Desk Lock + Wake on Saturday; make Saturday a rest day → Desk Lock cancelled, Wake still armed. Undo → Desk re-armed. Repeat on a DST-change weekend if one is near (or set the device zone to one with a change that week).
- S6. **Skip + Emergency:** skip tomorrow, then Emergency (flag OFF: all future) → everything stops, paused; resume → tomorrow stays unarmed, the day after arms; Progress shows tomorrow as "Skipped", not as an emergency.
- S7. **Adherence:** after a skipped and a rest day pass, Progress shows "Skipped" / "Rest day" with no mark, the adherence ratio is unchanged, and the Wake streak continues across them; the Desk attendance list reads "Skipped · not counted".
- S8. **720 cap:** 30-min sequences, 3 mornings ahead; skip tomorrow → the next morning arms, the listing never exceeds 720.
- S9. **Persistence:** skip, force-quit, relaunch, restart the phone (before and after first unlock) → the skip holds and nothing re-arms tomorrow.
- S10. **Upgrade / flag OFF:** install over an RC build (no exception log) → same alarms, same keys, nothing re-armed. With the flag OFF, a saved log is ignored (alarms ring as v1.2).

**E. Accessibility and sizes (every screen)**
23. AX5 text and VoiceOver: ordered lists replace every dial (Today, Plan, Sleep, Progress, onboarding 6a); adjustable rows; holds have named actions with confirmations (every emergency hold is 3 s: D2 Emergency hub, bedtime unlock, Desk `OverrideSheet`, v1.2 Emergency disarm `HoldToConfirm`; each VoiceOver / Switch Control action shows a confirmation alert first; I'M UP stays 5 s); nothing clips; readiness row reads "Alarm 4:00, armed. …"; tab bar announces the selected tab.
24. iPhone SE (375 × 667): Today dial ≈ 240 pt, Plan dial and sheets, Progress four dials per row, onboarding 6b, nothing clipped. 24-hour device: "00"/"12" labels, "19:30".

## 10. Owner decisions (collected from the seven areas and the integration)

**Resolved on 5 Dec 2026** (implemented in §13):
- #1 "It didn't reach my Watch" clears an earlier confirmation: **approved**, with an explicit message of the change (with or without a prior sound-backup consent). Never turns sound on.
- #2 Consent copy: **owner edits applied** ("…iPhone's speaker. Anyone in the room will hear it."; "Who will hear it: …"). Still copy version 1, **pending owner approval**. The Silent-mode sentence stays out pending V4.
- #3 Emergency holds: **unified at 3 s** everywhere an emergency / override hold exists (Desk `OverrideSheet` was 5 s). I'M UP stays 5 s. Every hold has a VoiceOver / Switch Control action with confirmation.
- #7 Classic interface and classic ringing screen: **kept as developer safeguards** (Settings › About › Interface), no change.
- #8 One-day skips and rest days: **approved subject to comprehensive engine testing**. Implemented behind `UIFlags.oneDaySkips` (OFF until S1–S10 pass); skips and rest days are neutral in adherence and streaks.
- #9 Creator window budget: **removed**. Users configure their own windows; only structural checks (inside the parent, no overlap, 15-min Screen Time minimum). Nested windows lift only the restrictions they name. Still behind `UIFlags.creatorWindows` (OFF).

Still open:

**Alarm and safety**
1. ~~Alarm: "It didn't reach my Watch" clears an earlier wrist confirmation.~~ Resolved (approved).
2. Alarm: consent copy v1 (owner edits applied, still pending approval) — omits "can play even when your iPhone is on Silent" (pending V4), fills the "change this later" location as "an alarm's Sound settings", adds "Who may hear it". No "PROPOSED · ENGINE CHANGE" label (only one scope set shows at a time, chosen by the flag).
3. ~~Desk Lock override 5 s vs 3 s.~~ Resolved: 3 s everywhere.
4. More: Emergency subtitle reworded to what production does: "Stops every WakeLock alarm and pauses arming. Recorded."
5. Alarm: the Paused screen doesn't claim Lock Screen / widget display or promise a wind-down reminder (S09b proposals not implemented). Pulse count shows 181 (engine arithmetic), not Figma's 180.
6. Integration: Today shows Emergency whenever bedtime blocking applies; the v1.2 Settings unlock got a VoiceOver action + confirmation alert instead of the D2 hold view.
7. Integration: ship default — keep `direction2Default = true` only after §9 A passes. The "Direction 2 interface" and "Classic ringing screen" switches (About › Interface) stay as developer safeguards (resolved).

**Scheduling, Plan and Sleep**
8. ~~Plan: approve the additive engine change.~~ Approved and implemented (flag OFF until S1–S10). Open: bedtime blocking and bedtime records still apply on a skipped morning's night; Today's dial still draws a skipped commitment (readiness already shows the next unskipped morning).
9. ~~Creator window budget.~~ Removed (structure only). Confirm the 15-min minimum in PoC "DA-L".
10. Plan: week starts on Monday (Figma 2c).
11. Today: sun drag edits the repeating wake-up schedule; a "just tomorrow" override needs engine support.
12. Sleep: 3b auto-move of Desk Lock / Deep Work not built (no linked commitments) — the review only warns. The 3b ratchet line and the 3c rest-day line are not shown (no data).
13. Sleep: "Recommended / My own bedtime" and the target are global (every night), as in v1.2; VoiceOver/buttons step 15 min in recommended mode; the inline target stepper and "Bedtime reminder" toggle save immediately while the Reminders sheet keeps Save; a drag starting on the dial doesn't scroll the page.
14. Integration: Plan's "Sleep target and bedtime" + "Wind-down reminders" buttons became one "Sleep and wind down" push; Plan's commitment sheet gained "Sound and arming".

**Copy and evidence**
15. Today: wrist line "You confirmed a test alarm on your Watch · Mon 7 Dec" instead of Figma's "Test alarm felt on your Watch" (can't read as verified delivery).
16. Today: 1i's shortened line not used (full line wraps); gear kept on Today though Figma omits it; readiness row hidden at lights out (alarm-armed line instead); "Done for tonight" collapses details locally (intent unspecified). Integration: the Desk and Tonight cards are hidden at lights out.
17. Progress: marks drawn at least 40 min wide (drops 5a's "Arc / Tick" legend), adds "Half tone · emergency" and "Dot · not verified"; band labelled "sleep opportunity"; "Nothing recorded" instead of "Rest day"; "Unscheduled windows" row not built; privacy line "Private. Kept on this iPhone and never sent anywhere. Never scored."; streaks only in Month.
18. Progress: Evening review lives as a card on Progress (not a notification or Today entry).
19. Onboarding: distraction copy with `focusCommitments` OFF says blocking comes later (row muted); confirm the wording. Integration changed two onboarding lines to point to where D2 actually keeps blocking ("Settings › Blocking"; "While it is on, Emergency on Today unlocks it.").
20. More: late vs missed is display only (late = still kept); Device tests are DEBUG-only in the D2 Settings (v1.2 Settings still shows them); "Start Deep Work on arrival" omitted; time zone offers only "Keep local time".

**Business and assets**
21. Onboarding: with the paywall on, Close saves the schedule disabled ("alarm not armed" literally true) because the engine doesn't gate arming on a subscription.
22. Onboarding: exit offer reuses `.annualOffer` and its once-only rule; pricing undecided (`UIFlags.exitOffer` OFF).
23. Onboarding: wordmark is an SF Symbol stand-in (LI/Mark asset not downloadable); paywall links Apple's standard EULA (no app Terms); Desk Lock offered only when a Mac is already paired; 6a dial not draggable.

**Design verification**
24. Figma rate limits stopped several areas before every frame was re-checked: Today (annotations, 5a legend), Sleep (shared board 55:4954), Alarm (54:7457, 54:7628, S07 54:5419), Progress (5b, 5c), Onboarding (LI/Mark), More (everything after S1). Compare copy and layout against Figma before release. Plan notes: conflict-while-dragging is node `54:4593`; the shared-screens board is `55:4954`.
25. PHILOSOPHY.md §1 asks for a spot-check of the philosophy text against the printed editions before release.

## 11. Known limitations

- Nothing in `WakeLock/D2/**` is type-checked yet (§8).
- Focus / Deep Work, Locked In, Creator windows and Desk Minimise are built as flagged views without an engine source; all stay OFF.
- The hour-before-alarm early I'M UP and the Desk pending panel are still on Classic Home (reachable from Today).
- Two Desk presence loops cannot run at once: the shell's loop runs only with the tabs (not with Classic Home or a takeover, which run their own).
- `D2Sheet.sleepTarget` / `.reminders` are kept but no longer opened by Plan (D2 Sleep replaces them).
- One-day skips (flag OFF): a skip affects alarm sequences only. Bedtime blocking and the bedtime record for that night are unchanged, and Today's dial still draws the skipped commitment (the readiness row shows the next unskipped morning). A skipped sequence that still rings (only if the cancel never reached AlarmKit) is recorded as skipped, not missed.
- Creator windows (flag OFF): `PlanNestedWindow` / `PlanRestriction` model the scoped deltas; there is no store or Screen Time executor yet, so "Add window" stays disabled.

## 12. Code review of 3f230b1: fixed items

The correctness review of `feature/d2-ui` at `3f230b1` (against `origin/feature/v1.2-on-rc`) reported one blocker, two majors and seven minors. Each finding was re-checked against the code before it was fixed. No engine behaviour changed: every action still calls an existing `AlarmEngine` API, and the flag-OFF Emergency path is still `emergencyDisarm()` (`.allFuture`), exactly as in v1.2.

| # | Finding | Fix | Tests |
|---|---|---|---|
| B1 | `D2FocusTimes.endsLine` (nonisolated) read the `@MainActor` `D2EngineAdapter.clockStyle`. In Swift 5 mode this is a compile error. | `D2FocusTimes` is now `@MainActor`. Its only caller is a view body. A rescan of every nonisolated type under `WakeLock/D2` for main-actor symbol access found no other hit. | swiftc reproduction (`-swift-version 5`): the old pattern errors and the fixed one type-checks. |
| M1 | While paused, the Emergency hub had no action. It also said "No WakeLock alarm is scheduled", even when a disarm had left survivors ("N alarms remain. Try again.") or an alarm was still ringing. | `EmergencyHubInputs` gains `alarmsPresent` (`!systemAlarms.isEmpty \|\| untrackedRinging`) and `alarmsUnverified` (`systemReadFailed`). While paused, the hub offers "Emergency disarm again" whenever anything is still held, ringing or unverifiable. This is the same `emergencyDisarm()` call (`.allFuture`), made again as the default action. The hub says "iOS holds no WakeLock alarm" only when that is true. | `D2AlarmTests`: 4 new tests (flag ON and OFF). |
| M2 | `.ringing` was mapped to "Alarm h:mm ✓" without checking `health(next)`, and `systemReadFailed` was ignored. | The mapping moved to pure core as `AlarmReadinessMapper` (`TodayState.swift`). `.ringing` now shows ✓ only when `health(next).isComplete`, and checks pause and permission first. A failed AlarmKit read turns an armed morning into the new `AlarmReadiness.unverified(next:)`: the row reads "Alarm 4:00 · not verified" in the warning tone with no ✓, matching v1.2's "Not verified". Readiness, Settings, failure banners and the lights-out copy all handle it. | `D2CoreTests`: 3 mapper tests. |
| m1 | The hold pill said "You're up" or "Override logged" before the engine call had returned. | `LIHoldToConfirm` reads "Ending…" (`HoldPurpose.pendingLabel`) until the caller reports. Callers report through an optional `outcome: Binding<HoldOutcome?>` (`.succeeded`, `.failed` or `.cancelled`) and can set an optional `successLabel`. The API stays source compatible. Callers that report: the I'M UP takeover (the `imUp()` result, and cancelling "End this morning early?"), the Emergency hub ("Arming paused", or "Wake alarm stopped" only if nothing stoppable is left) and the bedtime unlock ("Apps unlocked" only if shielding stopped). | `D2CoreTests`: labels. |
| m2 | `D2DeskSessionView` added a second banner on top of the shell's banner. The Classic Home cover had no banner at all. | Removed the overlay from the Desk session. Added `BannerView` inside the Classic Home `fullScreenCover`. | — |
| m3 | A never-requested Alarms permission offered "Open iOS Settings", where no Alarms switch exists yet. | Added `AlarmReadiness.permissionNotAsked`. Today shows "ALARMS NOT ALLOWED" with the primary action "Allow alarms" (`TodayAction.allowAlarms`), which calls the existing `engine.requestAlarmsPermission()`. A denied permission still opens iOS Settings. | `D2CoreTests`. |
| m4 | A deep link or Live Activity tap closed the Emergency hub in the middle of a hold. | `homeRequest` now goes through `handleHomeRequest()`. It keeps `.emergencyHub`, `.emergencyDisarm`, `.bedtimeUnlock` and Classic Home open, matching v1.2 HomeView, and resets tabs and paths underneath. Entering the takeover still closes everything, because the takeover has its own Emergency. | — |
| m5 | When wake and Desk Lock overlapped, the Desk session replaced the After-I'M-UP result. | The alarm takeover tells the shell while I'M UP is ending or a result is up (`onHoldingResult`). The Desk branch waits for that to clear. While only Desk Lock remains, the result screen is shown instead of the ringing view, and its button reads "Continue to Desk Lock", which goes to the Desk session (it has its own exits). If no Desk session applies, the button is "Back to Today", as before. | — |
| m6 | The DEBUG device test called `emergencyDisarm(scope: .currentWakeAlarm)` while the flag was OFF. | Kept, because it is DEBUG-only and needed for device tests V1–V12. Its button and dialog now say plainly that it is a debug test of the wake-only scope and not the production Emergency. Release builds are unaffected. | — |
| m7 | Early I'M UP is only available in Classic Home. | Not changed. This is the known limitation in §11. | — |

After these fixes the pure core passes 471 tests with 2 failures, which are the same two known baseline harness failures. Every changed Swift file passes `swiftc -parse` (Swift 6.1.3, `-swift-version 5`).

Device checks to add to §9:
- **Not verified:** with AlarmKit unreadable, Today shows "Alarm h:mm · not verified" with no ✓.
- **Allow alarms:** on a fresh install, skip the Alarms permission, then check that Today's "Allow alarms" shows the system prompt.
- **Paused retry:** after a disarm that leaves survivors, Emergency offers "Emergency disarm again".
- **Overlap:** run the wake + Desk Lock overlap test, hold I'M UP, check that the result screen appears, then tap "Continue to Desk Lock".
- **Deep link during a hold:** open `wakelock://home` while the Emergency hub is open, and check that the hub stays open.

## 13. Owner decisions of 5 Dec 2026: implemented

All new engine behaviour is behind flags that stay **OFF**. Nothing changes for a build with the shipped flags.

| # | Decision | Implementation | Tests |
|---|---|---|---|
| 1 | Skips and rest days approved, subject to comprehensive engine testing | `AlarmEngine.reconcileOnce`: `planned = PlanSkipFilter.apply(Planner.occurrences(…), log: planExceptions, …, protecting: PlanSkipLock.protectedKeys(…))`; the unchanged Reconciler cancels skipped sequences and re-arms them when the skip is removed. `AlarmEngine.applyPlanException` checks `PlanSkipLock` (refuses ringing, running or < 60 s), saves `PlanExceptionStore` (`d2.plan.exceptions.v1`), reconciles. `recordPausedCommitments` and `recordMissedSessions` leave skipped sequences out; `recordPlannedExceptions` writes neutral `skipped` / `rest` records. `AttendanceRecord.Outcome.skipped` / `.rest`, `DayStatus.rest` / `.skipped`: neutral in `Adherence`, `Attendance.streak` and Progress (not counted, streak continues). `planExceptions` is an empty log while `UIFlags.oneDaySkips` is OFF. `PlanSkipRestSheet` saves through the engine and shows refusals / "Undo skip". | `D2SkipEngineTests` (12): skip while armed → cancelled, day after armed; unskip → re-armed; 60-s lock / ringing / running; protected sequences; rest day on DST days (Sydney, Berlin) and across midnight; skip + Emergency (no override recorded, stays unarmed after resume); merged morning; 720 cap; persistence round trip; upgrade (no log → identical plan); neutral records; streak across rest / skipped days; adherence ratio excludes them. Device: S1–S10 (§9). |
| 2 | Emergency holds 3 s everywhere | `HoldPurpose.emergency.seconds` (3) is read by the D2 hub and bedtime unlock (`LIHoldToConfirm`), the Desk `OverrideSheet` (was 5 s), the v1.2 Emergency disarm (`HoldToConfirm`) and the shared `BlockingSection` unlock. VoiceOver / Switch Control: `OverrideSheet` ("Override now" → "Override this Desk Lock?") and `HoldToConfirm` ("Confirm" → alert) now confirm before acting, like `LIHoldToConfirm` and `BlockingSection`. I'M UP stays 5 s. | `D2AlarmTests` source pins for each site; `D2CoreTests` durations. Device: §9 A7, A9, E23. |
| 3 | "It didn't reach my Watch" clears the earlier confirmation | `D2WristQuestionView` clears it and shows `WristTestCopy.didNotNotice`: with consent granted earlier, "Your Watch confirmation is cleared. Because you allowed a sound backup, your alarms will now play sound after 5 minutes if you haven't held I'M UP."; otherwise the alarms stay silent and the person is asked to test again. Sound only ever follows an earlier grant (`AudibleFallbackRules.applies`). | `D2AlarmTests.testDidNotReachClearsConfirmationAndExplainsTheChange`. Device: §9 A5. |
| 4 | Consent copy edits | `AudibleConsentCopy`: "The sound comes from your iPhone's speaker. Anyone in the room will hear it." and "Who will hear it: anyone in the room or nearby, such as a partner, family or housemates." Copy version stays 1, **pending owner approval** (ALARM_ENGINE_VALIDATION §0.2). Silent-mode sentence still out (V4). | `D2AlarmTests.testConsentCopyIsVersionOneAndMatchesEngine`. |
| 5 | Creator windows: no budget, scoped deltas | `PlanNesting`: the 20 % / 2-window budget is gone. `issues(of:inside:siblings:)` checks structure only: inside the parent (any length that fits), no overlap with another window (adjacent is fine), at least 15 min. The 15 min is a platform limit: each window is a DeviceActivity interval and `DeviceActivityCenter` refuses intervals that are too short (`MonitoringError.intervalTooShort`; reported minimum about 15 min, to confirm in PoC DA-L). `effectiveRestrictions` = parent's blocked set − lifts of the active windows, so a window lifts only what it names (Instagram, TikTok) and never an unrelated restriction of the parent. Sheet copy: "Work's other blocks stay on. Only Instagram and TikTok change, for 15 min." Behind `UIFlags.creatorWindows` (OFF). | `D2PlanTests`: structure only at every strictness, unrelated restriction remains, two windows, adjacent windows, window removal restores, midnight. |
| 6 | Classic interface and classic ringing screen stay | No code change. Settings › About › Interface: "Direction 2 interface" (and v1.2 Settings › Advanced) and "Classic ringing screen" remain in every build. | — |

After these changes the pure core runs **489 tests with 2 failures**, the same two known baseline harness failures (`EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources`). Every changed Swift file passes `swiftc -parse` (Swift 6.1.3, `-swift-version 5`) and `scripts/swift_syntax_check.py`. No source files were added (one test file), so `scripts/add_d2_to_project.rb` has nothing to add. Nothing under `WakeLock/` is type-checked yet (§8).
