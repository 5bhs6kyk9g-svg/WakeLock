# WakeLock feature audit: all branches vs the agreed feature list

Date: 3 Dec 2026. Audited by reading every branch on `origin` (`git fetch` first). Method: `git grep` and `git show` per branch, file-list diffs against `feature/v1.2-on-rc`, a symbol diff of the 11 files that both sides changed in merge `475c26d`, and a line-by-line comparison of `feature/commitments` `HomeView.swift` (502 lines) against `feature/v1.2-on-rc` `HomeView.swift` (946 lines).

**No code was changed** by the audit itself. No branch other than `feature/v1.2-on-rc` was touched. *Updated 3 Dec 2026 after the non-visual sleep-target work and regression tests (§3 rows 18–19, §5, §6), and again after the v1.2 Integrated Home (`docs/HOME_V12.md`): L1–L11 are now restored or superseded (status in §4), the check-in is removed, and the morning ends with a 5 s hold.*

## 0. Short answer for the owner

> **Update, 3 Dec 2026 (Integrated Home, `docs/HOME_V12.md`):**
> - The sleep dial is back on Home and in the alarm editor.
> - The recommended-bedtime UI is built: Sleep target sheet, moon drag, and "Recommended · Reset".
> - The "I'm in bed" check-in is **removed** (owner decision). Bedtime is verified from Apple Health only.
> - There is a bedtime countdown Live Activity on the Lock Screen and in the Dynamic Island.
> - Tapping the alarm Live Activity opens the ringing Home.
> - The morning ends with **Hold to end · I'M UP** (5 s).
> - Settings has Sleep, Distraction blocking, Desk Lock and Advanced › Device tests groups again.
>
> Not compiled yet; see HOME_V12 §7. The points below describe the state before that work.

- **You most likely installed `design/signature`, the release candidate.** `docs/QUICKSTART.md` and `docs/RC_HANDOVER.md` §5 on that branch tell you to `git checkout design/signature && ./scripts/rc_check.sh device`.
  - That branch was cut before any sleep work existed. It has **no sleep schedule, no dial, no bedtime, no wind-down, no check-in, no streaks, no blocking, no Health, no Desk Lock and no Work Lock.** Nothing is hidden there: the code is simply not on that branch.
- **The sleep dial was built**, as `SleepWheel`, on `feature/commitments`. It was **dropped from the UI in the v1.2 merge.**
  - On `feature/v1.2-on-rc`, `WakeLock/Sleep/SleepWheel.swift` is still compiled into the target, but **nothing instantiates it**.
  - The editor's "Commitment" rows offer only a "Bedtime" toggle and a plain "Planned bedtime" time picker.
- **The recommended bedtime calculation was never built on any branch before 3 Dec 2026.** It is now **implemented (logic), untested, UI pending Figma** on `feature/v1.2-on-rc` (see §5).
  - `Shared/Core/SleepTarget.swift`: target sleep duration (6–10 h, 15-min steps, default 8 h), recommended bedtime = wake − target ("4:45 wake + 8 h target" → 20:45), per-schedule recommended/manual mode, tonight's plan. The engine keeps reminders, check-in, adherence and blocking on the effective bedtime.
  - No screen sets the target yet: the editor still opens a new bedtime at wake − 8 h, and the engine treats that untouched default as "recommended".
- **The Home bedtime card ("I'm in bed") and the streak strip were built on `feature/commitments` and left off the v1.2 Home.**
  - `docs/V1_2_INTEGRATION.md` lists them as "Not implemented". More accurately, they were **implemented on commitments and deliberately not carried into the RC Home**, pending Figma approval.
  - The check-in survives in Settings › Commitments · preview › Sleep. The calendar and streaks survive in Settings › Commitments · preview › Consistency.
- **No alarm-engine code was lost.** The merge kept every RC engine fix and every commitments service:
  - Planner, Reconciler, AlarmEngine end paths, migration
  - Sleep, Desk and Blocking services, plus the hooks that call them (`refreshSleep`, `recordMissedSessions`, `BlockingManager.sync`, `deskPollLoop`)

  What was lost is only **UI surfaces**. See §4.
- **Subscriptions are on a side branch.** `feature/subscriptions` is built on the RC, not on v1.2, and it is switched off (`SubscriptionStore.isEnabled = false`).

## 1. Which build shows what

| Build | How you'd get it | Sleep dial | Bedtime | Recommended bedtime | Check-in | Streaks / calendar | Desk Lock / Work Lock | Audible / escalate | Subscriptions |
|---|---|---|---|---|---|---|---|---|---|
| `release/v1.0-overnight-pass` (`07696b1`) | Hardware-tested fallback | — | — | — | — | — | — | — | — |
| `design/signature` RC (`d1c941b`) | **QUICKSTART / RC_HANDOVER: most likely the installed build** | — | — | — | — | — | — | — | — |
| `feature/commitments` (`c9a1022`) | Pre-RC UI (system List style). Installed as 1.2 (3) on 3 Dec, never launched (TESTING.md) | **Yes**, in the editor when "Sleep schedule" is on | Yes: wheel, plus "Bed 8:10 PM · 8 hr" on the Home alarm row | — | **Home card** "I'm in bed" | **Home strip**: streak, 7 dots, % this month; tap opens the calendar | Yes | Yes | — |
| `feature/v1.2-on-rc` (`516ce09`) | `docs/V1_2_INTEGRATION.md` §7. Never compiled | **No** (file compiled, unused) | Toggle + time picker in the editor. Not shown on Home | Logic only (no UI yet) | Settings › Commitments · preview › Sleep | Settings › Commitments · preview › Consistency | Yes (editor rows; "End at your Mac" sheet) | Yes (editor rows) | — |
| `feature/subscriptions` (`8c87e28`) | Not for install (flag off) | — | — | — | — | — | — | — | Code present, OFF |

## 2. Branch map

| Branch | Tip | Base / content | Contained in RC? | Contained in v1.2-on-rc? |
|---|---|---|---|---|
| `main` | `a3ad9d0` | v1.0 code plus 8 docs commits | no (docs only, 8 ahead) | no (docs only) |
| `release/v1.0-overnight-pass` | `07696b1` | v1.0 hardware-tested; merge base of RC and commitments | yes | yes |
| `audit/reliability` | `3c23dbb` | Engineering audit | yes | yes |
| `mvp/alarm-tuning` | `63d206e` | 15-min tuning, migration | yes | yes |
| `compliance/privacy-manifest` | `faea336` | Privacy manifests, compliance docs | no (6 ahead; the RC has its own manifests) | no (same) |
| `design/signature-home`, `-flows`, `-fixes`, `-reliability` | — | Signature UI pieces | yes | yes |
| `design/signature-store` | `2b1a3f2` | **Cancelled** lifetime-unlock paywall (Store/Entitlement/PaywallView) | no (9 ahead) | no |
| `design/signature` (RC) | `d1c941b` | Signature UI release candidate | — | yes |
| `feature/desk-lock` | `136f553` | v1.1 Desk Lock on the v1.0 UI | no | yes |
| `feature/commitments` | `c9a1022` | Desk Lock + v1.2 commitments on the v1.0 UI | no | yes |
| `feature/subscriptions` | `8c87e28` | RC + StoreKit 2 subscription layer (OFF) | no (2 ahead) | **no** |
| `feature/v1.2-on-rc` | `516ce09` | RC merged with commitments (`475c26d`) | — | — |

**Files on other branches that are absent from v1.2-on-rc:**

| Branch | Missing files | Notes |
|---|---|---|
| `release/v1.0-overnight-pass`, `audit/reliability`, `mvp/alarm-tuning`, `feature/desk-lock`, `feature/commitments`, all `design/signature-*` except `-store` | **None.** Every file is present on v1.2. | |
| `main`, `-fixes`, `-reliability` | `site/wakelock/privacy.html`, `support.html` | Replaced by `privacy/index.html` and `support/index.html` |
| `main`, `compliance/privacy-manifest` | `.claude/settings.json` | |
| `design/signature-store` | `Shared/Core/Entitlement.swift`, `WakeLock/Store/{Store,PaywallView}.swift`, `WakeLock.storekit`, `EntitlementTests`, `docs/MONETISATION*.md` | Cancelled pricing model |
| `feature/subscriptions` | `Shared/Core/Subscription.swift`, `WakeLock/Store/SubscriptionStore.swift`, `WakeLock.storekit`, `SubscriptionTests`, `docs/SUBSCRIPTIONS.md`, `docs/MONETISATION_FLAG.md` | |

## 3. Feature matrix

**Status legend:**
- **DT**: device-tested. Earlier runs on v0.1 / v1.0 hardware (TESTING.md, 1 Dec 2026). They must be repeated on any new build.
- **IU**: implemented, untested on device.
- **SB**: on a separate branch only.
- **NB**: not built anywhere.
- **Guide**: guidance text only.

The RC and v1.2 have never been compiled (RC_HANDOVER, V1_2_INTEGRATION §5), so every feature on them is device-untested *as a build*.

**Branch columns:**
- **v1.0**: `release/v1.0-overnight-pass`
- **RC**: `design/signature`
- **Com**: `feature/commitments` (includes Desk Lock)
- **v1.2**: `feature/v1.2-on-rc`
- **Subs**: `feature/subscriptions`

| # | Agreed feature | v1.0 | RC | Com | v1.2 | Subs | Where it appears on v1.2 | Status | Code (v1.2) |
|---|---|---|---|---|---|---|---|---|---|
| 1 | Silent vibration-only AlarmKit alarms every 5 s | ✅ | ✅ | ✅ | ✅ | ✅ | Engine | **DT** (v1.0 T1, T4b, T9b) | `AlarmEngine.swift`, `SoundOption.swift` (only `silence.caf`) |
| 2 | Mirrored to Apple Watch | ✅ | ✅ | ✅ | ✅ | ✅ | System | **DT** (T2 partial, T3) | AlarmKit behaviour. Watch checklist in RC Readiness |
| 3 | Stop ends one pulse only | ✅ | ✅ | ✅ | ✅ | ✅ | Alert Stop / Open button | **DT** (T4, T9b). The RC "Open" button is IU | `Shared/StopWakeAlarmIntent.swift`, `Shared/OpenWakeLockIntent.swift` |
| 4 | I'M UP slide on iPhone ends the morning | button | slide + button | button | slide + button | slide | Home bottom (`SlideToWake`, `ImUpTextButton`) | I'M UP **DT** (T6). Slide IU | `HomeView.slideCompleted`, `AlarmEngine.imUp()` |
| 5 | Emergency disarm | ✅ | ✅ 3 s hold | ✅ | ✅ | ✅ | Settings; Home link after a failed I'M UP | IU (v1.0 D7 ⏳) | `AlarmEngine.emergencyDisarm()`, `EmergencyDisarmView` |
| 6 | Test alarm | ✅ | ✅ | ✅ | ✅ | ✅ | Onboarding, Settings; quick / escalation / desk / overlap tests in Settings › Advanced › Device tests | DT (quick test, T4b) | `AlarmEngine.runQuickTest(...)` |
| 7 | Readiness check | — | ✅ | — | ✅ | ✅ | Home status pill → `ReadinessView` | IU | `Views/ReadinessView.swift` |
| 8 | Not-armed reminder | ✅ | ✅ | ✅ | ✅ | ✅ | Notification (`reminderID`) + Home coverage line | IU (D10 ⏳) | `AlarmEngine.swift` ~L1120–1140 |
| 9 | 15-min default | 30 | **15** | 30 | **15** | 15 | Settings › Vibration | IU | `SequenceSettings` |
| 10 | Configurable durations 5–90 | 5–60 | 5–30 | 5–60 | **5–90** | 5–30 | Settings › Vibration | IU (budget unit-tested) | `durationOptions = [5,10,15,20,30,45,60,90]`, `AlarmLimits` |
| 11 | 2 mornings ahead | 3 (1–7) | 2 (1–2) | 3 (1–7) | 2 (1–3, auto-reduced) | 2 | Settings › Vibration | IU | `armAheadOptions`, `AlarmBudget` |
| 12 | Overlapping schedules merged | ✅ | ✅ | ✅ (same profile only) | ✅ (same profile only) | ✅ | Engine | Unit | `Planner` |
| 13 | Upgrade migration | — | ✅ (+banner) | ✅ (v1.0/1.1 → 1.2 decoding) | ✅ both; clamp widened to 90 min | ✅ | Banner | IU | `AlarmEngine.migrateToMVPDefaults`, tolerant decoders |
| 14 | Silent / audible / escalating alarms | silent | silent | ✅ | ✅ | silent | Editor › Commitment › Alarm (+ opt-in alert) | IU (C2, C5) | `AlarmMode`, `AudibleSound`, `alert_audible.caf` |
| 15 | Phone or Mac dismissal (Desk Lock) | — | — | ✅ | ✅ | — | Editor › End on; Home "End at your Mac" → `DeskSessionSheet` | IU (DL1–DL10) | `WakeLock/Desk/*`, `Shared/Core/DeskLock.swift`, `DeskMac/*` |
| 15a | Rotating code / QR | — | — | ✅ | ✅ | — | Desk sheet › Scan Mac code | IU (RFC 6238 unit) | `DeskLock` TOTP, `DeskScannerSheet` |
| 15b | Wi-Fi presence | — | — | ✅ | ✅ | — | Automatic while open (`deskPollLoop`) | IU | `DeskLAN.swift`, `DeskServer.swift` |
| 15c | Attendance | — | — | ✅ | ✅ | — | Settings › Desk Lock (`AttendanceView`) | IU | `AttendanceRecord` |
| 15d | Override | — | — | ✅ | ✅ | — | Desk sheet › Emergency override (hold) | IU (C10) | `DeskViews.swift` |
| 16 | Independent work-start alarms (Work Lock) | — | — | ✅ | ✅ | — | Editor › Type: Wake/Work. **Home does not distinguish work sessions** (§4) | IU (scoping unit-tested) | `CommitmentKind` |
| 17 | Sleep scheduling with a circular Apple-style dial | — | — | ✅ `SleepWheel` | **❌ dial not used** | — | Editor: Bedtime toggle + plain time picker | **Left behind** | `Sleep/SleepWheel.swift` (dead code on v1.2) |
| 18 | Adjustable target sleep duration | — | — | — | logic | — | No screen yet | **Implemented (logic), untested, UI pending Figma** | `SleepTarget`, `AlarmEngine+Sleep.sleepTarget/setSleepTarget` |
| 19 | Auto-calculated recommended bedtime from the wake alarm | — | — | — (fixed −8 h default when the editor opens) | logic | — | Engine (reminders, check-in, adherence, blocking) | **Implemented (logic), untested, UI pending Figma** | `SleepPlan.recommendedBedtime`, `BedtimeMode`, `SleepPlan.nextNight`, `SleepTargetTests` |
| 20 | Wind-down and bedtime reminders (+ bedtime countdown Live Activity, 3 Dec) | — | — | ✅ | ✅ | — | Home Wind-down row → Reminders; Settings › Sleep | IU (C7) | `WindDown`, `AlarmEngine+Sleep.scheduleWindDown` |
| 21 | Bedtime check-in (**removed 3 Dec 2026**; Health-only verification) | — | — | ✅ **Home card** | ✅ **Settings only** → removed | — | — (removed; was Settings › Commitments · preview › Sleep `BedtimeCheckInSection`) | Removed by the owner (phone stays outside the bedroom); bedtime via Apple Health only; IU (C8) | `BedtimeVerifier.outcome(bedtime:healthSleepStart:now:)` |
| 22 | Bedtime and wake adherence tracking | — | — | ✅ | ✅ | — | Engine; shown in Consistency | IU | `Adherence`, `BedtimeVerifier`, `recordMissedSessions` |
| 23 | Monthly adherence calendar and streaks | — | — | ✅ **Home strip** → calendar | ✅ **Home streak card** (3 Dec) | — | Home streak card → Sleep record; Settings › Sleep › Sleep record | Restored on Home (3 Dec); IU (C9) | `AdherenceView`, `Adherence.stats/streaks` |
| 24 | Scheduled distraction blocking (FamilyControls) | — | — | ✅ | ✅ | — | Settings › Distraction blocking | IU; needs the capability build (C13) | `BlockingManager`, `WakeLockActivityMonitor` |
| 25 | Health sleep verification | — | — | ✅ | ✅ | — | Settings › Sleep | IU; needs the capability build (C14) | `HealthSleep`, `BedtimeVerifier` |
| 26 | Sleep Focus guidance | — | — | ✅ | ✅ | — | Sleep › Sleep Focus | Guide (no API) | `SleepFocusHelp` |
| 27 | Commitment / promise | — | — | ✅ commitment model | ✅ | — | Editor › Commitment rows; edit-locked while running | IU (C4). **A separate "promise" or pledge screen does not exist on any branch** | `WakeSchedule.kind/endMode/alarmMode` |
| 28 | Subscriptions: annual A$49.99 with 3-day trial, monthly A$9.99, A$29.99 annual exit offer | — | — | — | **—** | ✅ OFF | none | **SB** (`feature/subscriptions`, `isEnabled = false`) | `Subscription.swift`, `SubscriptionStore.swift`, `WakeLock.storekit` |
| 29 | Privacy manifests | — | ✅ app, widget | — | ✅ app, widget, ActivityMonitor, DeskMac | ✅ | — | Done (unverified in ASC) | `*/PrivacyInfo.xcprivacy` |
| 30 | ikarus.online support and privacy links | — | ✅ | — | ✅ | ✅ | Settings › About / Help | Done in code; **site not deployed** | `DesignSystem.swift` ~L1130, `site/wakelock/*` |

**Other agreed or promised items found in branch docs:**

| Item | Source | Status |
|---|---|---|
| Watch checklist ("Check Watch" pill) | RC_HANDOVER §1 | On RC and v1.2 (IU) |
| Coverage line (how far ahead WakeLock is armed, first gap) | RC U1 | On RC and v1.2 |
| Alert "Open" button (`OpenWakeLockIntent`) | REGRESSION_REVIEW #5 | RC and v1.2. Device test #3 pending |
| Escalation delay 2/5/10/15 min | commitments TESTING | v1.2 |
| Time-to-complete average; kept / missed / overridden counts | commitments C9 | v1.2 (`AdherenceView`) |
| Missed and override records | C10, C11 | v1.2 |
| Live Activity "At desk" button (`DeskCheckIntent`) | DESK_LOCK.md §2 | v1.2 (IU, DL3) |
| DeskMac idle check, launch at login | V1_2 §9 | v1.2 (IU) |
| AlarmKit limit probe (L1); Watch mirroring at large counts (L2) | V1_2 §4 | v1.2 DEBUG probe; L2 is a manual test |
| Emergency-disarm App Shortcut | RC_HANDOVER "Not done" | **NB** |
| Notifications result screen | RC_HANDOVER "Not done" | **NB** |
| Final Figma visuals for the commitments screens | V1_2 §5 | **NB** (awaiting approval) |
| Silent sound choice (`SoundPicker`: dither/noise/sub-bass) | commitments Settings | Removed on purpose in the RC (only device-verified `silence.caf` ships). **Not** a regression. |
| Settings "Upcoming" list with per-morning verified counts | v1.0 / commitments Settings | Replaced in the RC by Readiness + coverage line + Device tests › Alarm budget |
| Arm ahead up to 7 mornings | v1.0 / commitments | Narrowed to 1–3 by the 720-pending budget (intentional) |
| Cross-platform (Android, Wear OS, Windows) | commitments ARCHITECTURE.md | Research only, not agreed for build |

## 4. Left behind in the redesign / merge (built, then not carried to the v1.2 UI)

Every item below exists in full on `feature/commitments` (`c9a1022`). The engine and service code behind each one **is** on v1.2. Only the UI entry point or element was dropped when the RC's `HomeView`, `ScheduleEditorView` and `SettingsView` won the merge (`475c26d`).

**Status 3 Dec 2026 (Integrated Home, `docs/HOME_V12.md`).** Built, syntax-checked only and not compiled:

| # | Status |
|---|---|
| L1 | **Restored.** `SleepWheel` (restyled) on Home (moon only) and in the editor (both handles, "Recommended / Your own · Reset", picker fallback). |
| L2 | **Restored.** The dial centre shows the target / "BED IN" / "IF YOU SLEEP NOW". The editor centre shows the planned sleep. |
| L3 | **Superseded.** The check-in was removed by the owner. It is replaced by the wind-down notification, the bedtime countdown Live Activity and Health-only verification. |
| L4 | **Restored.** Streak card (bed and wake streaks, week dots) → Sleep record (86:542). |
| L5 | **Restored.** "Bed 8:45 pm · 8 h" on chips. |
| L6 | **Restored.** Work Lock / Mac / Sound / "Sound after N min" badges on chips. |
| L7 | **Restored.** "I'M HERE" for Work Lock sessions. |
| L8 | **Restored.** "Desk Lock · label" eyebrow; ringing "Get to your desk · ringing for m:ss". |
| L9 | **Restored.** `DeskEndPanel` inline on Home. |
| L10 | **Restored.** Sleep / Distraction blocking / Desk Lock Settings groups. |
| L11 | **Restored.** Settings › Advanced › Device tests. TESTING.md paths fixed. |

The table below is the original audit:

| # | Element | Was on `feature/commitments` | On `feature/v1.2-on-rc` | Effect |
|---|---|---|---|---|
| L1 | **Circular sleep dial** | `ScheduleEditorView.swift` L64–81: `SleepWheel(bedtime:wake:)`, shown when "Sleep schedule" is on. Shows bedtime and wake handles, 5-min snapping, and live "planned sleep" duration in the centre. `Sleep/SleepWheel.swift` (120 lines) | `SleepWheel.swift` is compiled (pbxproj; `add_v12_to_project.rb` L54) but **never instantiated**. The editor's `commitmentRows` (L162–171) has a Bedtime toggle + `DatePicker("Planned bedtime")` | The dial the owner asked for is gone from the app |
| L2 | Planned sleep duration readout | `SleepWheel` centre label (`SleepPlan.describe(durationMinutes)`) and Home row text | Shown **nowhere**: `SleepPlan.describe` has no caller in v1.2 views | You can't see how long you'll sleep |
| L3 | **Bedtime card "I'm in bed"** on Home | `HomeView.bedtimeCard(now:)` L105–123: indigo card with "Bedtime hh:mm · wake hh:mm", from `checkInTarget`, visible until `bedtime + resolveAfter` | Moved to `CommitmentsPreview.swift` `BedtimeCheckInSection` (L86), reached only via Settings › Commitments · preview › Sleep & wind-down | The check-in is three taps deep. The wind-down notification text points to it |
| L4 | **Consistency / streak strip** on Home | `HomeView.consistencyStrip` L125–158: current streak, last-7-day dots, "% this month"; `NavigationLink` → `AdherenceView` | Only `SettingsRow("Consistency", "N day streak")` in `CommitmentsSettingsGroup` (L45) | No streak or adherence on Home |
| L5 | Bedtime line on each alarm | `ScheduleRow` L376–379: "Bed 8:10 PM · 8 hr" in indigo | The RC `AlarmChip` shows time + label/repeat only | You can't see which alarms have a bedtime |
| L6 | Commitment badges on each alarm | `ScheduleRow` L368–371: "Work Lock"/"Wake", "Mac"/"iPhone", "Sound", "Sound after Nm" | Not shown on chips | Audible, escalating, Mac and work alarms look identical to silent wake-ups on Home |
| L7 | Work-session wording | `imUpButton` L72: "I'M HERE" for `kind == .work` | Slide always says wake / "I'M UP"; no "I'M HERE" anywhere | Wording only |
| L8 | Desk Lock hero states | `HeroCard` L213–217: "Get to your desk · ringing for m:ss"; `nextAlarm` L256: "Desk Lock · label" eyebrow on the next alarm | Generic eyebrow; Desk sessions shown through the "End at your Mac" primary action and a notice | An upcoming Desk Lock isn't identified as one on Home |
| L9 | Inline Desk end panel | `HomeView` L22: `DeskEndPanel` inline on Home | Inside `DeskSessionSheet` (CommitmentsPreview L121), opened by "End at your Mac" | One extra tap |
| L10 | Sleep / Blocking / Health / Desk settings at the top level | commitments `SettingsView` L16–19: `WindDownSection`, `BlockingSection`, `HealthSection`, `DeskSettingsSection` directly in Settings | Behind "Commitments · preview" (`SettingsView` L23 → `CommitmentsSettingsGroup`) | Discoverability |
| L11 | Developer tests in Settings › Advanced | commitments `SettingsView` L128–147 | Settings › Advanced › Device tests (`CommitmentTestsScreen`) | TESTING.md C1/C2 paths are now wrong (noted in V1_2 §7) |

**The integration report needs correcting.**
- `docs/V1_2_INTEGRATION.md` §5 lists "Sleep schedule (wheel, weekday/weekend/custom) — Implemented, untested". On this branch the wheel is not reachable, so the row should read "wheel left out; bedtime via time picker".
- It also lists "Home streak strip and bedtime card: Not implemented". They **were** implemented, on commitments. They were left off the RC Home pending Figma approval.

**What was checked and is not missing.**

*Symbol diff of the 11 both-changed files (commitments → v1.2):*
- `Planner`, `Reconciler`, `WakeModels`, `WakeLockApp`: no commitments symbol lost.
- `AlarmEngine`: only commitments' `alarmBudget(now:)` was removed, replaced by `AlarmBudget.compute` (V1_2 §2.4).
- `SoundOption`: the dither, noise, `silenceWav` and `subBass` cases were removed on purpose by the RC (silent legacy names map to `.silence`).
- `SettingsView`: `SoundPicker`, `upcoming` and `advanced` were replaced by RC equivalents or moved as listed above.
- `HomeView`: see L3 to L9.

*Services and hooks.* These are all identical in content on v1.2 (the diff is token styling only):
- `AdherenceView`, `SleepSettingsViews`, `DeskViews`
- `AlarmEngine+Sleep` (`refreshSleep`, `scheduleWindDown`, `resolveBedtimes`, `BlockingManager.sync`, `HealthSleep.refresh`)
- `AlarmEngine+Desk` (`deskPollLoop`, `recordMissedSessions`)

`AlarmEngine` still calls `refreshSleep()` at L247 and L573, and `recordMissedSessions` at L544.

## 5. Never built on any branch

Searched every branch (code and docs) for target/recommended/goal/desired sleep terms. None were found.

1. **Adjustable target sleep duration**: *update 3 Dec 2026:* **implemented (logic), untested, UI pending Figma** on `feature/v1.2-on-rc` (`SleepTarget`, persisted as `sleepTarget.v1`). No screen sets it yet.
2. **Automatically calculated recommended bedtime** (wake − target, for example 4:45 + 8 h → 20:45, updated whenever the wake time or target changes): *update 3 Dec 2026:* **implemented (logic), untested, UI pending Figma** on `feature/v1.2-on-rc` (`SleepPlan.recommendedBedtime`, `BedtimeMode`, `SleepPlan.nextNight`; reminders reschedule on every reconcile and on a target change).
   - Before this, commitments' `SleepWheel` set bedtime and wake **manually** and only *displayed* the resulting duration, and v1.2's time picker set bedtime manually.
3. **A "promise" or pledge commitment screen**: nothing beyond the commitment model (type, end on, alarm mode, locked while running).
4. **Subscriptions on the v1.2 line**: exists only on `feature/subscriptions` (RC-based, OFF). Merging it into v1.2 has not been done.
5. **Emergency-disarm App Shortcut** and **Notifications result screen** (RC_HANDOVER "Not done").
6. **Final Figma visuals** for every v1.2 commitments screen.

## 6. Regression-protection checklist (alarm engine)

Any restoration of L1 to L11 is **UI-only**. It must not change:
- `Shared/Core/{Planner,Reconciler,WakeModels}.swift`
- `WakeLock/AlarmEngine.swift`
- `SoundOption.swift`
- `Shared/StopWakeAlarmIntent.swift`
- `Shared/OpenWakeLockIntent.swift`

Run `swift test` (and `scripts/rc_check.sh`) before and after. The behaviours below must stay identical.

| Behaviour | Covered by (Tests/WakeLockCoreTests) | Gap |
|---|---|---|
| 5 s silent pulses; count per duration; spacing widens only above the cap | `PlannerTests.testShippingDefaultsAre5sFor15MinTwoMorningsAhead`, `testAlarmCountForEveryDurationOptionAt5s`, `testAlarmCountClampsToMinimumInterval`; `V12IntegrationTests.testEffectiveIntervalWidensOnlyWhenTheCapWouldBeExceeded`, `testEveryOptionCombinationStaysWithinBothCapsAndCoversItsDuration`, `testPlannerUsesTheEffectiveSpacing` | |
| Silent only unless opted in; escalation timing | `CommitmentTests.testSilentSequenceHasNoAudibleAlarms`, `testSilentScheduleNeverEscalatesEvenWithStoredDelay`, `testEscalationStartsAudibleExactlyAfterDelay`, `testEscalationBeyondSequenceNeverTurnsAudible`; `V12.testEscalationDelayHoldsAtWidenedSpacing` | *Closed at the logic level (3 Dec):* `EngineRulesTests` cover the arming refusal without `silence.caf` (`AlarmSoundPolicy.mayArm`) and audible → silent fallback (`audibleFallbackFile`). The bundle check itself (`isBundled`) is still device-only |
| Stop ends one pulse only; Open stops only its alert | none (app intents) | **Device only** (T4, T9b, RC device test #3, HOME_V12 H1). No unit coverage of `StopWakeAlarmIntent` / `OpenWakeLockIntent` |
| I'M UP ends only this morning (and only iPhone sequences) and keeps the next | `ReconcilerTests.testImUpEndsOnlyThatMorningAndKeepsTheNext`, `testEndPlanEndsTheMorningAndRecordsItsWindow`, `testEndTargetPrefersRingingOverEarlierRunning`, `testEndTargetEarlyWindowBoundary`, `testMergedOverlappingMorningEndsWithOneImUpAndKeepsFutureMornings`, `testEndPlanAlsoCancelsAReKeyedCopyOfTheSameMorning`; `V12.testImUpEndsOnlyTheWakeUpWhileAWorkSessionRingsToo`, `testReKeyedCopyEndsButAnOverlappingOtherCommitmentDoesNot`; `CommitmentTests.testDismissingWakeDoesNotDismissOverlappingWorkSession` | Hold-to-end rules unit-tested (`HomeV12Tests`, 3 Dec); hold gesture → `endMorning` is UI (HOME_V12 H2) |
| Repeat-press guard; arming race | `testRapidSecondTapIsIgnoredSoASeparateBackupSurvives`, `testRepeatPressGuardNeverBlocksARingingAlarm`, `testArmingPassRacingImUpCannotResurrectTheMorning` | |
| Dismissed morning never re-armed; windows survive key changes | `testDismissedOccurrenceIsNeverRearmed`, `testDismissalSurvivesKeyChange`, `testImUpAfterKeyChangeMidSequenceLeavesNothingArmed`, `testScopedWindowStillEndsALegacyRecordWithoutScheduleIDs`, `CommitmentTests.testLegacyDismissedWindowStillCoversEverything`, `testScheduleAddedAfterEarlyDismissalStillRings` | |
| Untracked ringing alarms can be ended | `testEndPlanForUntrackedRingingCoversItsWindowOnly`, `testUntrackedMorningThatStartedLongAgoIsNotStartedLate`, `V12.testUntrackedRingingWindowIsScopedOrNotRecorded`, `testMacProofEndsOnlyTheDeskSessionAndNeverUntrackedAlarms` | |
| Running sequence never touched or escaped by editing | `testRunningOccurrenceIsNeverTouched`, `testRunningPartialOccurrenceIsToppedUpWithFutureDatesOnly`, `testKeyChangeMidSequenceDoesNotDuplicateRunningAlarms`, `CommitmentTests.testEditingARunningCommitmentDoesNotCreateAnEscapeTwin`, `testEditedTwinOfAnotherScheduleIsStillArmed` | The editor lock (`locked`) is UI |
| No late start of an unarmed morning | `testUntrackedMorningThatStartedLongAgoIsNotStartedLate`, `V12.testUnrelatedRunningSessionDoesNotMakeAWakeUpStartLate` | |
| 2 mornings ahead; budget; next morning first | `testBudgetLimitsHorizonButAlwaysArmsNextMorning`, `testShrinkingBudgetCancelsFurthestOccurrence`, `testTwoMorningsOf180FitThe360BudgetAndAThirdDoesNot`, `testNextMorningOverALearnedLimitIsStillToppedUp`, `testRunningMorningDoesNotCountAgainstTheBudget`, `PlannerTests.testHorizonBudgetNeverExceedsPendingCap`, `testOneMorningAheadBudgetIsOneSequence`; `V12.testArmAheadIsReducedAutomaticallyForLongSequences`, `testBudgetCoversNextMorningsWithinTheHorizon`, `testSixtyMinuteMorningArmsTheNextMorningFullyAndOnlyThat`, `testRunningSequenceReservesItsRemainingAlarms`, `testThirtyMinuteRunningMorningStillLeavesRoomForTomorrow`, `testLearnedLimitLowersTheCap`, `testIndependentWorkStartCountsAgainstTheSameBudget` | |
| Overlap merge (same profile only) | `PlannerTests.testIdenticalSchedulesMergeIntoOneSequence`, `testOverlappingWindowsMergeWithoutDuplicates`, `testBackToBackSchedulesMergeIntoOneLongMorning`, `testScheduleStartingMoreThanOneIntervalLaterStaysSeparate`, `testOverlapOnlyOnSharedDays`; `CommitmentTests.testSameProfileOverlapStillMergesToAvoidDuplicates`, `testDifferentAlarmModesDoNotMerge`, `testWakeAndWorkSessionsAreSeparateSequences`; `DeskLockTests.testPlannerKeepsOverlappingWakeAndDeskIndependent` | |
| Orphans and duplicates; idempotent arming | `testFreshArmSchedulesEverythingThenIsIdempotent`, `testMissingAlarmsAreToppedUp`, `testFutureOrphansAreCancelledButRingingOrphansAreNot`, `testOrphansAreLeftAloneWhileAnythingRings`, `testDuplicateEntriesInAlarmKitListDoNotCauseRescheduling`, `testFiredAlarmsAreForgottenNotRecreated`, `testPartialSchedulingIsToppedUpOnNextReconcile` | |
| Emergency disarm / pause keeps the running morning to the engine | `testPausedPlanCancelsFutureButKeepsTheRunningMorning` | *Logic covered (3 Dec):* `EngineRulesTests` (`EmergencyDisarmRules`: override selection, cancel set when AlarmKit can't be read, dismissed mornings kept). The AlarmKit calls themselves are device-only |
| "Armed" only when truly armed; coverage; permission revoked | `testHealthCountsOnlyAlarmsStillToFire`, `testCoverageReportsArmedThroughAndFirstGap`, `testCoverageStopsAtAPartialMorning`, `testCoverageSkipsDismissedMornings`, `testPermissionRevokedMeansNothingCountsAsArmed` | |
| Not-armed reminder notification | none | **Gap**: scheduling logic is in `AlarmEngine` (~L1120–1140), not unit-tested (D10) |
| DST, time zones, midnight | `testSpringForward…`, `testFallBack…`, `testUSSpringForwardWakeTimeInsideTheGap`, `testUSFallBackRepeatedHourRingsOnce`, `testSequenceSpanning…`, `testTravelToAnotherZoneKeepsLocalWakeTime`, `testTimeZoneChangeReplacesFutureOccurrences`, `testSequenceCrossingMidnightStaysPlannedAfterMidnight`, `CommitmentTests.testBedtimeAcrossDaylightSavingKeepsChosenClockTime` | |
| Upgrade migration (v1.0 / 1.1 / RC → v1.2), keys unchanged, tolerant decoding | `PlannerTests.testLegacyDefaultsAreRecognised`; `CommitmentTests.testV10ScheduleDecodesAsSilentWakeWithIPhoneDismissal`, `testV11DeskScheduleDecodesAsSilentWorkSessionWithMacDismissal`, `testKeysUnchangedForV10AndV11ProfilesSoUpgradeDoesNotReArm`, `testOldLedgerOccurrenceDecodesWithEmptyScheduleIDs`; `ReconcilerTests.testOldLedgerJSONWithoutWindowsDecodes`, `testArmedOccurrenceJSONWithoutOptionalFieldsStillDecodes`; `V12.testLedgerRecordDecodesTolerantlyWithNewFields`; `DeskLockTests.testOldScheduleJSONDecodesAsWake`, `testOldLedgerDecodesAsWake`, `testWakeKeysUnchangedAndDeskKeysDistinct` | *Closed at the logic level (3 Dec):* `EngineRulesTests` (`SettingsMigration`: 45–90 min survive relaunch, legacy 30/3 → 15/2 once with the banner, clamping, waits while a morning runs; `AlarmSoundPolicy.resolveStored`: stale `sound.v1` → silent with one re-arm). Bedtime-mode migration: `SleepTargetTests` |
| Sleep, adherence and Desk rules (the services behind L1–L11) | `CommitmentTests` (sleep, wind-down, verification, streaks, month stats), `DeskLockTests` (TOTP, presence, pairing) | **No UI tests anywhere.** Restoring the Home card or strip is covered only by device tests C8/C9 |

**Device-only behaviours to re-run on any new build:**
- QUICKSTART §2–4: Watch Stop twice, hold I'M UP (was: slide), Open button, emergency hold, upgrade banner, R1–R5, two real nights.
- HOME_V12 §4: H1–H7.
- V1_2 §7: C0–C14, DL1–DL10, L1, L2.

## 7. Recommended next steps (not done here; need the owner's go-ahead)

1. **Fix L1 (dial) first.** In `ScheduleEditorView.commitmentRows`, show `SleepWheel(bedtime: $bedClock, wake: <binding to the wake time>)` when Bedtime is on. Keep the time picker as the accessible fallback. This is UI only, and the file already compiles into the target.
2. **Build the agreed new feature** (§5.1–5.2):
   - a `targetSleepMinutes` setting (for example 6–10 h in 15-min steps, default 8 h);
   - a pure `SleepPlan.recommendedBedtime(wake:target:) -> ClockTime` in `Shared/Core` with unit tests (4:45 + 8 h → 20:45, wrapping midnight, DST);
   - in the editor, bedtime follows wake − target unless the user drags it ("Recommended 20:45 · reset").

   Wind-down, check-in and blocking already key off `schedule.bedtime`, so no engine change is needed.

   *Status 3 Dec:* the target setting, `SleepPlan.recommendedBedtime`, per-schedule recommended/manual mode and tests are done (logic only, `Shared/Core/SleepTarget.swift`). The engine now passes the target to every bedtime calculation. **Still to do, after Figma approval:** the target picker, the "Recommended 20:45 · reset" editor row and the dial wiring.
3. **Restore L3 and L4 on the Signature Home**, below the chips, with existing tokens until the Figma screens are approved. Then L5 and L6 as small chip sub-labels.
4. ~~**Correct `docs/V1_2_INTEGRATION.md` §5** as described in §4.~~ Done 3 Dec.
5. **Add the missing tests** listed under "Gap" in §6 before any further engine change. *Done at the logic level on 3 Dec (`EngineRulesTests`, `SleepTargetTests`); not-armed reminder and app intents remain.*
6. **Decide on subscriptions:** port `feature/subscriptions` onto v1.2 (still OFF) or keep it separate.
