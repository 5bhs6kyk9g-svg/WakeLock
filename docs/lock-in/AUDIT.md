# LOCK IN — Audit of the existing WakeLock product (deliverable 1)

Date: 4 Dec 2026. Method: `git fetch`, then `git show origin/<branch>:<path>`, `git ls-tree`, `git grep` across every remote branch. I read the repo's own docs and then checked them against the code. Figma file `kRpPfjkCd5cCK4gwg3o3wq` was inspected read-only (page list, top-level frames and sections). **No code, branch or Figma node was changed.**

Status vocabulary used below (matches the canvas labels):
- **IMPLEMENTED · TESTED**: code exists and the behaviour was physically verified on the owner's iPhone/Watch/Mac. In practice this means the v0.1 prototype / v1.0 tests of 1 Dec 2026, or the Desk Lock Mac-only checks of 2 Dec.
- **IMPLEMENTED · UNTESTED**: code exists, nothing verified on a device. On `design/signature` (RC) and `feature/v1.2-on-rc` it has not even been compiled.
- **PARTIAL**: some of it exists, or it exists only as logic, as guidance, or on a side branch.
- **NOT IMPLEMENTED**: nothing on any branch.

---

## 0. Headline findings (read this first)

1. **Nothing the owner would see in LOCK IN has been compiled.** `design/signature` (the RC said to be "on the owner's phone") and `feature/v1.2-on-rc` were both written on Linux with no Swift toolchain. RC_HANDOVER: "Nothing on this branch has been compiled, run or rendered. 91 unit tests written, none run." V1_2_INTEGRATION §5: "None of the v1.2 work on this branch has been compiled or run." The only builds that were compiled and installed are:
   - `release/v1.0-overnight-pass` (1 Dec, 34 tests passing);
   - `feature/desk-lock` v1.1 (2) (2 Dec, 49 tests);
   - `feature/commitments` 1.2 (3) (3 Dec, 86 tests). This one was installed but **never launched**.

   So "IMPLEMENTED · TESTED" applies to very little. It covers the 5 s silent AlarmKit chain, Watch mirroring, Stop-doesn't-end, I'M UP on the prototype, and the Desk Lock code/presence protocol on the Mac.
   - **Contradiction found:** QUICKSTART/RC_HANDOVER assume the RC is installed, yet the RC was never compiled. Either the owner built it on the Mac after the handover, or the phone is running an earlier build. **This needs confirming with the owner.** FEATURE_AUDIT §0 also only says "most likely".
2. **There is no distinct "iPhone alarm backup chain".** The "chain" *is* the primary mechanism: a sequence of separate one-shot AlarmKit `.fixed` alarms every 5 s. Each one backs up the previous one, so Stop on the Watch or the Lock Screen ends a single pulse and the next arrives ≤5 s later. Around it sit four re-arming safeguards (§3). These do **not** exist:
   - a separate backup alarm;
   - a recurring backstop alarm (**explicitly rejected** in RELIABILITY_AUDIT_RC §4, because a recurring AlarmKit alarm can't be skipped for one day);
   - an audible fallback alarm that fires if the silent chain fails.

   The only "backup" advice is guidance copy (U4): set a Clock alarm ≥2 min after the WakeLock start. A Clock alarm placed ≤ one interval after another WakeLock schedule is **merged** into the same sequence, so a "backup" WakeLock alarm 30 min later becomes one long morning (RELIABILITY_AUDIT_RC #19).
3. **"Silent wrist alarm / Apple Watch" has no Watch code.** No watchOS target exists on any branch. The wrist experience is entirely AlarmKit's system mirroring of iPhone alarms "if the user allows mirroring" (Apple staff, thread 858200).
   - WakeLock cannot detect the Watch. Readiness asks the user to tick a checklist.
   - Mirroring at >360 pending alarms is unverified (device test L2).
4. **Distraction blocking is bedtime-only, with one app selection.**
   - `BlockingManager` drives one `FamilyActivitySelection`, one named `ManagedSettingsStore` (`wakelock.bedtime`), and windows from bedtime → wake.
   - It is the default Screen Time shield, with no `ShieldConfiguration` extension.
   - It covers no work, focus or creator windows, has no allow-lists, and no per-commitment selections.
   - It is never device-tested, and it needs Apple's Family Controls **distribution** approval before TestFlight/App Store. Nobody has applied.
   - BLOCKING.md says "Implemented and compiled". That was true on `feature/commitments`, not on v1.2-on-rc.
5. **"Hold-to-confirm" now means four different gestures with four durations.**
   - Hold to end · I'M UP: **5 s**, ember (v1.2 only).
   - Emergency disarm: **3 s**, red, Settings.
   - Desk override: **5 s**.
   - Blocking emergency unlock: **3 s**, a destructive button with a `LongPressGesture`.

   The RC still uses **slide to wake**. v1.2 removed the slide, the single-tap I'M UP and double-tap.
6. **Release-build developer UI.** v1.2 Settings › Advanced › Device tests is not `#if DEBUG`; only the limit probe is. This contradicts RC_HANDOVER ("no developer UI visible to users") and is an App Review / user-confusion risk.
7. **Stale docs.**
   - `ARCHITECTURE.md` on v1.2 is the `feature/commitments` version and still mentions the bedtime check-in, which was removed on 3 Dec.
   - FEATURE_AUDIT names tip `516ce09`; the real tip is `f246cea`.
   - BLOCKING.md "compiled" (see 4).
   - RC docs say the exit offer is "A$29.99 first year"; SUBSCRIPTIONS.md (correctly) says it renews at A$29.99 indefinitely.
8. **Subscriptions are not on the v1.2 line.** `feature/subscriptions` is built on the RC, `isEnabled = false`, and has no paywall UI. The gate design is sound: only arming *new* mornings is ever gated, never running/armed mornings, I'M UP, disarm, test or Settings.
9. **The data model is alarm-centric.**
   - A "commitment" is a `WakeSchedule` with `kind: wake | work`, `endMode: wake | desk`, `alarmMode`, an optional `bedtime`, and a `bedtimeMode`.
   - Sleep is an attribute of a wake alarm, not an object. The sleep target is one global value.
   - There is no Focus, Creator or Custom type, and no notion of a restriction preset or strictness.

   LOCK IN needs a new layer *above* this model, not a rewrite of it (see ARCHITECTURE.md).

---

## 1. Branch map (verified tips, 4 Dec 2026)

| Branch | Tip | What it is | Compiled? | Device evidence |
|---|---|---|---|---|
| `release/v1.0-overnight-pass` | `07696b1` 1 Dec | Production v1.0: recurring schedules, self-healing engine, 30 min × 5 s, arm 3 ahead | **Yes**, 0 warnings, 34 tests pass | Prototype T1–T4b, T6, T9, T9b PASS (1 Dec). v1.0 D-tests mostly ⏳; D10 (overnight) unchecked in TESTING.md despite the branch name. RELIABILITY_AUDIT_RC cites "[DEVICE ✓] overnight". **Treat the overnight pass as claimed, not documented.** |
| `main` | `a3ad9d0` | v1.0 code + docs | — | — |
| `audit/reliability`, `mvp/alarm-tuning`, `compliance/privacy-manifest` | 1 Dec | Engineering audit fixes; 15-min tuning and migration; privacy manifests | Contained in RC (except the compliance docs) | — |
| `design/signature-{home,flows,fixes,reliability}` | 2 Dec | Pieces of the Signature UI and the RC reliability audit | Merged into RC | — |
| **`design/signature` (RC)** | `d1c941b` 2 Dec | Signature UI (32 Prototype A screens), 15 min default, 2 ahead, Open button, slide to wake | **Never compiled** (91 tests not run) | None as a build |
| `design/signature-store` | `2b1a3f2` | **Cancelled** lifetime unlock (Store/Entitlement/PaywallView). Do not merge | No | — |
| `feature/desk-lock` | `136f553` 2 Dec | Desk Lock on the v1.0 UI + DeskMac | **Yes**, 49 tests, installed as v1.1 (2) | Mac-side protocol checks only |
| `feature/commitments` | `c9a1022` 3 Dec | Desk Lock + Work Lock, sleep, wind-down, blocking, Health, adherence on the v1.0 UI | **Yes**, 86 tests, installed as 1.2 (3), **never launched** | None |
| **`feature/v1.2-on-rc`** | `f246cea` 3 Dec | RC merged with commitments, plus the Integrated Home (dial, countdown Live Activity, hold to end) | **Never compiled** | None |
| `feature/subscriptions` | `8c87e28` 3 Dec | RC + StoreKit 2 subscription layer, OFF | Never compiled | None |

Source-file counts: v1.0 16 Swift files → RC 22 → commitments 39 → v1.2 ~60, plus the Mac app, monitor extension and widget.

---

## 2. Preserve-list: verified status of every item in the brief

Paths are on `origin/feature/v1.2-on-rc` unless stated otherwise.

| # | Brief item | Status | Branch(es) | Key files / functions | Where it surfaces in UI (v1.2) | Notes / evidence |
|---|---|---|---|---|---|---|
| 1 | **Silent wrist alarms** | **IMPLEMENTED · TESTED** (prototype / v1.0); untested as an RC or v1.2 build | all | `AlarmEngine.apply/configuration` (one `.fixed` alarm per fire date), `SoundOption` (`silence.caf` only; legacy names map to silent), `AlarmSoundPolicy.mayArm` | Home hero/comb; Settings › Sequence › Vibration | T1/T4/T4b/T9b PASS on 1 Dec. Arming is refused if `silence.caf` isn't bundled, and the check runs before every `schedule` call. |
| 2 | **Apple Watch** | **PARTIAL**: system mirroring only; no watchOS app | — | none (AlarmKit mirroring); `WatchChecks` storage key, `WatchNotReadyView` | Readiness › Apple Watch / Silent Mode / Prominent Haptic (hand-ticked); Settings › Setup › Apple Watch setup; Onboarding 06 | T2 partial, T3 PASS. Mirroring setting unknown (P3). Large-count mirroring unknown (L2). Watch off → silent alarm goes to the iPhone in another room (accepted risk). |
| 3 | **iPhone alarm backup chains** | **IMPLEMENTED · TESTED (as the 5 s chain itself)**. A distinct backup chain is **NOT IMPLEMENTED** (a recurring backstop was rejected) | all | `Planner` (sequence = N alarms at `effectiveIntervalSeconds`), `Reconciler` (rolling horizon, top-up), `AlarmBudget.compute` | Home "Mornings · armed through …"; Readiness "Pulses scheduled" | See §3 for the safeguards that keep the chain armed. U4 copy recommends a manual Clock alarm ≥2 min later as the only "backup". |
| 4 | **Scheduling** | **IMPLEMENTED · TESTED** (v1.0 recurring once/daily/weekdays/weekends/custom; unit-tested); v1.2 untested | all | `WakeSchedule{hour,minute,days,oneOffDay,isEnabled,label}`, `Planner` (DST gap/repeat, time zones, midnight crossing) | Home chips → `ScheduleEditorView` | Unit tests cover Sydney and US DST and travel. Device D2/D11 ⏳. |
| 5 | **Duration / interval** | **IMPLEMENTED · UNTESTED** (v1.2: 5–90 min, 5 s default) | v1.0 5–60; RC 5–30; v1.2 5–90 | `SequenceSettings.durationOptions=[5,10,15,20,30,45,60,90]`, `effectiveIntervalSeconds` (90 min widens to 8 s), `AlarmLimits.maxAlarmsPerSequence=720`, `maxPendingAlarms=720` | Settings › Sequence › Vibration (shows "widened from 5 s") | Budget maths unit-tested. 720 is a guess until L1 runs. 15 min is the default since the RC (migration banner). |
| 6 | **External dismissal** (Mac / code) | **IMPLEMENTED · UNTESTED** on iPhone; protocol **TESTED on Mac** | desk-lock, commitments, v1.2 | `Shared/Core/DeskLock.swift` (TOTP HMAC-SHA256 30 s, pairing, PresencePolicy), `AlarmEngine+Desk` (`deskPollLoop`, proof → `endActive`), `DeskLAN`, `DeskStore` (Keychain), `Shared/DeskCheckIntent` | Inline `DeskEndPanel` on the ringing Home; editor "End on: Mac"; Settings › Desk Lock | Mac: code verified, a wrong code rejected, a locked Mac answers "away", loopback 10–18 ms. DL1–DL10 on device ⏳. The "At desk" Live Activity button is experimental (65–80%). |
| 7 | **Phone dismissal** | **IMPLEMENTED · TESTED** (I'M UP button, prototype T6). v1.2 hold pill **UNTESTED** | all | `AlarmEngine.imUp()` → `Reconciler.endTarget/endPlan` (scoped dismissal windows, repeat-press guard 10 s, verify-and-retry), `HoldToEnd` (pure), `HoldToEndPill` | Home bottom pill "Hold to end · I'M UP" / "I'M HERE"; alert "Open" (`OpenWakeLockIntent`) | Early end up to 1 h before ("already awake") with a confirmation. Only iPhone-dismissed sequences can be ended this way. |
| 8 | **Mac dismissal / Desk Lock** | **IMPLEMENTED · UNTESTED** (iPhone); Mac app built and run on the owner's Mac | as 6 | `DeskMac/*` (MenuBarExtra, CodeWindow opens at session start, launch at login, `CGEventSource` idle), Bonjour `_wakelockdesk._tcp` | Mac menu bar; iPhone Settings › Desk Lock › Pair, Attendance | Bonjour never advertised (the Mac was locked at the Local Network prompt). Cheats are possible by design (screen sharing, mouse jiggler for the LAN path only). |
| 9 | **Audible escalation** | **IMPLEMENTED · UNTESTED** | commitments, v1.2 | `AlarmMode{silent,audible,escalate}`, `escalateAfterMinutes` 2/5/10/15, `alert_audible.caf` (4.8 s), `audibleFallbackFile` | Editor › Commitment › Alarm (opt-in alert "Play sound?"); Device tests › Escalation test | C2/C5 ⏳. One iOS 26.5 report: a bundled CAF played the system default instead. Ring/silent switch behaviour unknown. |
| 10 | **Hold-to-confirm interaction** | **PARTIAL**: four variants, all UNTESTED in v1.2 | RC: slide + 3 s disarm hold; v1.2: 5 s end hold | `HoldToEnd.swift`, `HoldToEndPill.swift`, `HoldToConfirm` (DesignSystem), `DeskViews.holdSeconds=5`, `SleepSettingsViews` `LongPressGesture(3)` | See headline 5 | RC U7: the hold control redraws at 10 Hz while visible (battery). VoiceOver path: "End morning" + confirmation alert. |
| 11 | **Emergency disarm** | **IMPLEMENTED · UNTESTED** (v1.0 D7 ⏳; RC T7 ⏳); rules unit-tested | all | `AlarmEngine.emergencyDisarm()` + `EmergencyDisarmRules` (two sweeps, falls back to ledger + last-known IDs when AlarmKit is unreadable, keeps dismissals, records overrides), `resumeArming()` | Settings › Safety › Emergency disarm (red, hold 3 s) → Disarmed → Resume; Home link under the pill after a failed I'M UP; the gear stays visible while ringing | Other escape hatches: the Desk override (5 s), the blocking emergency unlock (3 s), turning off Alarms for WakeLock in iOS Settings, deleting the app (footer copy). The **emergency-disarm App Shortcut is not built.** |
| 12 | **Sleep schedule** | **IMPLEMENTED · UNTESTED** | commitments, v1.2 | `WakeSchedule.bedtime/bedtimeMode`, `SleepTarget` (6–10 h, 15-min steps, default 8 h), `SleepPlan.recommendedBedtime/nextNight`, `AlarmEngine+Sleep.refreshSleep` | Home dial (moon drag), Sleep target sheet, editor dial; Settings › Sleep | A bedtime belongs to a wake alarm; weekday/weekend means separate alarms. "Tonight" ignores Work Lock sessions. Bedtimes are clock times across DST. |
| 13 | **Bedtime reminders** | **IMPLEMENTED · UNTESTED** | commitments, v1.2 | `WindDown`, `scheduleWindDown` (≤48 pending notifications), offsets 15/30/45/60 (new) or 5–90 with two reminders (old Settings screen) | Home Wind-down row → Reminders sheet; Settings › Sleep › Wind-down & reminders | C7 ⏳. **Two inconsistent option sets coexist** (HOME_V12 vs SleepSettingsViews). |
| 14 | **Bedtime countdown** | **IMPLEMENTED · UNTESTED**; key API uncertain | v1.2 only | `BedtimeCountdown.decide` (pure, start ≤4 h / schedule at wind-down / end), `BedtimeActivityController`, `BedtimeActivityAttributes`, `WakeLockWidget/BedtimeCountdownLiveActivity` | Lock Screen "BED IN 1:05:12"; Dynamic Island moon + timer; Home dial "BED IN" | The iOS 26 scheduled `Activity.request(…start:)` is unverified (H4). The fallback is the wind-down notification → open the app → start. 8 h activity cap. A stale countdown can linger (H3). |
| 15 | **Lock Screen / Dynamic Island Live Activities** | **PARTIAL**: alarm LA (AlarmKit presentation) plus bedtime LA; **no Home Screen or Lock Screen widgets** | RC (alarm), v1.2 (both) | `WakeLockAlarmLiveActivity` (title "open WakeLock and hold to end", `widgetURL wakelock://ringing`), `BedtimeCountdownLiveActivity`, `AppRouter` | System | The `WidgetBundle` contains only these two Live Activities. Whether `.widgetURL` works on an AlarmKit alert is unknown (H1). No focus or desk Live Activity exists. |
| 16 | **Sleep dial** | **IMPLEMENTED · UNTESTED** (restored 3 Dec) | commitments (`SleepWheel`), v1.2 (restyled) | `WakeLock/Sleep/SleepWheel.swift`, `HomeSleepViews.swift` | Home (moon only, tap → target), editor (both handles, "Recommended / Your own · Reset", picker fallback) | Was dead code on v1.2 until 3 Dec. VoiceOver adjustable ±5 min. |
| 17 | **Arming ahead** | **IMPLEMENTED · UNTESTED** at 2; v1.0 at 3 was the device-installed default | all | `armAheadOptions=[1,2,3]`, `effectiveArmAhead`, `AlarmBudget` (reserves running pulses, next morning first, never partial at the next morning's expense) | Settings › Mornings kept armed "N (chosen M)"; Home coverage line | "2 mornings" = the next 2 **occurrences**, not days. 60 min → 1 ahead. |
| 18 | **Persistence / recovery** | **IMPLEMENTED**; AlarmKit persistence is documented, the app side is UNTESTED | all | Ledger JSON (saved every 20 alarms), `ensureStateLoaded` (no action before first unlock), tolerant decoders, BGAppRefresh `wakelock.refresh` (≥3 h), observers on time zone / significant time change, `reconcile` serialised, `beginBackgroundTask` | Settings › About › Troubleshooting log (Diagnostics) | D7 / T3 (restart before unlock) ⏳. Force-quit stops background top-ups. |
| 19 | **Reliability safeguards** | **IMPLEMENTED** (logic, unit-tested); device-untested beyond the core chain | RC + v1.2 | see §3 | Readiness, coverage line, warnings | — |
| 20 | **Subscriptions** | **PARTIAL**: StoreKit layer + pure logic + tests, OFF, no UI, not on v1.2 | `feature/subscriptions` | `Shared/Core/Subscription.swift` (`SubscriptionAccess.resolve`, `AccessGate`, `ExitOfferGate`, `TrialReminder`, `PaywallCopy`), `SubscriptionStore`, `WakeLock.storekit` | none | Products: annual A$49.99 + 3-day trial, monthly A$9.99, annual offer A$29.99 + 3-day trial (separate product, renews at A$29.99). Nothing created in App Store Connect. Paywall designs exist in Figma 09 §6. |
| 21 | **Onboarding work** | RC/v1.2 onboarding: **IMPLEMENTED · UNTESTED** (9 pages). Redesigned 30-screen onboarding: **Figma only** | RC, v1.2 | `OnboardingView` pages welcome, how, alarms, notifications, watch, iphone, firstAlarm, test, done | First launch; Settings › About › Show introduction again | Figma 09 has W-01…W-30, conditional branches, a short A/B variant and a "promise to yourself" screen (W-28). None are built. |
| 22 | **Streaks / adherence** | **IMPLEMENTED · UNTESTED** | commitments, v1.2 | `Adherence` (kept / missed / overridden / unverified; day status; streak rules), `AttendanceRecord` (wake / work / bedtime; methods), `BedtimeVerifier` (Health only), `recordMissedSessions`, `AdherenceView` (Sleep record) | Home streak card (separate bed and wake streaks, week dots) → Sleep record; Settings › Sleep › Sleep record; Settings › Desk Lock › Attendance (a separate desk streak) | **Three streak notions** (bed, wake, desk attendance) plus a day-level "successful day". An unverified bedtime never breaks a streak. Tests aren't counted. |

**Also present** (not on the brief list):
- Readiness check (`ReadinessView`): permission, pulses scheduled, Watch checklist, notifications, "Verify now".
- Test alarm (quick test, 12 pulses / about 1 min).
- Upgrade migration with banner.
- Health bedtime verification (`HealthSleep`, read-only `sleepAnalysis`).
- Sleep Focus guidance (no API exists).
- Work Lock (`kind = .work`, "I'M HERE").
- Privacy manifests for all four targets.
- Deep links `wakelock://ringing|home|pair|desk`.

---

## 3. What keeps the alarm chain alive: reliability safeguards (complete list)

**Arming and coverage**
1. **Separate `.fixed` AlarmKit alarm per pulse** (5 s; widened only when a sequence would exceed 720). Stop on the Watch or Lock Screen ends one pulse only. *[DEVICE ✓ prototype]*
2. **Rolling horizon re-armed by** (strongest first):
   - (a) I'M UP / Mac proof each morning;
   - (b) any launch, foreground, edit, or time-zone / significant-time change;
   - (c) `BGAppRefreshTask` (≥3 h, opportunistic; not in Low Power Mode or after a force-quit);
   - (d) the **not-armed reminder**: a silent local notification 10 h before the first wanted occurrence that isn't fully armed (`updateReminder`). It is rescheduled on every reconcile, and its text changes if the Alarms permission is off. *Not unit-tested (D10 ⏳).*
3. **Alarm budget** (`AlarmBudget.compute`):
   - reserves the remaining pulses of a running sequence;
   - always arms the next morning first;
   - never arms a later morning partially;
   - caps at 720 pending.
4. **Learned iOS limit**: on `maximumLimitReached` the engine learns the capacity, degrades to fewer mornings, and the learned value **expires after 24 h** so it can't ratchet down for good.
5. **Partial next morning kept and topped up**, never rolled back; partial later mornings are rolled back.

**Truthful status**
6. **"Armed" only when true** (`status(now:)`):
   - no arming pass running, nothing ringing, permission authorised, not paused;
   - every future fire date of the next occurrence is verified by ID against AlarmKit's list.
7. **Permission revocation detection**: health counts 0 when not authorised, then an immediate reconcile and the reminder with permission copy.
8. **AlarmKit read failure** → `systemReadFailed` and an `"unverified"` warning, instead of stale "Ready".
9. **Coverage line**: "Armed through … Open WakeLock before … to keep it going" (U1), plus the `"gap"` warning.

**Silence**
10. **Silent-file gate** before every `schedule` call. Legacy test-sound names are re-armed onto silence, so an old alarm can never ring loud. An audible sound requires explicit opt-in.

**Scheduling integrity**
11. **Idempotent reconciler with a ledger**:
    - orphans are cancelled, except while anything rings or within 60 s;
    - duplicates in AlarmKit's list are ignored;
    - fired alarms are forgotten, not recreated;
    - a corrupt ledger entry doesn't poison the ledger.
12. **Running or imminent sequence never touched by edits.** Within 60 s, even delete leaves it alone. Editing a running commitment can't create an "escape twin" (kind, dismissal and mode are locked while running).

**Ending the morning**
13. **I'M UP hardening**:
    - a repeat-press guard of 10 s that never blocks a ringing alarm;
    - it ends only that morning and keeps the next;
    - it ends re-keyed copies;
    - it can end untracked ringing alarms;
    - a quick test records no dismissal window;
    - verify-after-end, with a retry, then "use Emergency disarm".
14. **Arming race guard**: after every awaited `schedule`, arming aborts if the morning was dismissed or paused, and cancels what it just created.
15. **Scoped dismissal windows**: a wake I'M UP can't silence an overlapping Work Lock, and Mac proof can't end untracked or iPhone alarms.
16. **Emergency disarm robustness**:
    - two sweeps;
    - falls back to the ledger plus last-known IDs;
    - keeps dismissals;
    - records overrides in adherence.

**Startup, migration and time**
17. **Before-first-unlock guard** (`stateLoaded`): no cancel or arm until saved state is readable.
18. **Migration**:
    - v1.0/1.1 → 1.2 decoding with unchanged occurrence keys (no re-arm on upgrade);
    - legacy 30/3 → 15/2 once, with a banner, never while a morning runs;
    - 45–90 min choices survive.
19. **DST / time zone / midnight crossing**: each morning resolves in its own offset; skipped times move forward; repeated times ring once; a 23:50 sequence stays planned after midnight.
20. **No late start** of a morning that was never armed.

**Background work and diagnostics**
21. **Background task** keeps an arming pass alive; its expiration handler ends the task (suspend, not kill).
22. **Diagnostics**: Troubleshooting log (alarms in iOS, tracked, armed mornings, last check, time zone, Low Power Mode, version, log, clear).
23. **Device tests screen**: Quick / Escalation / Desk / Overlap tests, plus an Alarm budget readout (spacing, pulses, mornings, cap, held, in iOS, learned limit).
24. **AlarmKit limit probe** (DEBUG only): silent alarms 30 days ahead until refused; its ledger record cleans up a crashed probe.

**Blocking and Desk Lock**
25. **Blocking fallback**: the app re-applies or clears the shield on every run, because DeviceActivity extensions are reported to misfire. The extension keeps the shield if another window is active.
26. **Desk Lock security**:
    - each code is single-use;
    - lockout after 5 wrong codes;
    - signed nonce requests with replay and stale rejection;
    - pairing needs in-app confirmation and is refused mid-session;
    - only a cryptographically verified proof cancels;
    - AlarmKit is re-read to confirm.

**Known holes, not covered by any safeguard**

| Hole | Why it isn't covered |
|---|---|
| A morning beyond the armed horizon when WakeLock never runs | Re-arming needs the app to run (see 2) |
| Watch off or out of range | Silent pulses go to a phone in another room |
| Same-minute Clock alarm | Non-deterministic which alarm wins; may leave WakeLock "alerting with no sound" (P2) |
| WakeLock hidden or locked with Face ID | Alarms silently fail |
| Travel without opening the app | Armed alarms ring at the old absolute time |

---

## 4. Hidden or advanced functionality not obvious in the UI

| Function | Where | Visibility risk |
|---|---|---|
| Troubleshooting log / Diagnostics | Settings › About WakeLock › Troubleshooting log | Two levels deep; useful for support |
| Device tests (quick, escalation, desk, overlap, alarm budget) | Settings › Advanced › Device tests | **Visible in release builds.** It should be gated or renamed "Test alarms" with only the quick test public |
| AlarmKit limit probe | Device tests, DEBUG only | OK |
| Learned iOS limit | Device tests › Alarm budget | Invisible otherwise |
| Ledger, reconciler, orphan cleanup | Engine only; summarised in the log | — |
| Not-armed reminder | Notification only | Untested |
| Migration banner (15 min) | One-time Home banner | — |
| Early end (≤1 h before) with "End early?" | Home pill in the hour before | Discoverable only at that time |
| Untracked-ringing end path | Home pill appears even without a tracked occurrence | — |
| Emergency disarm link after a failed I'M UP | Under the pill, temporarily | — |
| Emergency override (Desk), emergency unlock (Blocking) | Desk sheet / Settings › Distraction blocking | Inconsistent durations |
| `wakelock://` deep links (ringing, home, pair, desk) | URL scheme | Pair links need in-app confirmation |
| Health-only bedtime verification; "Not verified" never breaks a streak | Settings › Sleep › Apple Health | Rules only in copy |
| Sleep Focus guidance (no API) | Settings › Sleep › Sleep Focus | — |
| Edit lock while a commitment runs | Editor greys out fields | — |
| Overlap merge rule (≤ 1 interval) | Editor note U6 | Surprises users who set "backup" alarms |
| Show introduction again | Settings › About | — |
| Subscription debug launch args | DEBUG only, `feature/subscriptions` | — |

---

## 5. Current UI structure (v1.2), for the navigation work

There is no tab bar. Everything sits on a single NavigationStack Home, with a gear for Settings, a readiness pill and sheets:

- **Home:** readiness pill (→ Readiness), gear (→ Settings), dial (→ Sleep target), Wind-down row (→ Reminders), coverage line, alarm chips (→ editor, + → new), streak card (→ Sleep record), hold pill. Ringing, After I'M UP and Desk states are swapped in place.
- **Settings** (one long scroll):
  - **Sequence:** Vibration, Mornings kept armed
  - **Readiness:** Readiness, Test alarm
  - **Setup:** Alarms, Notifications, Apple Watch setup
  - **Sleep:** target, wind-down & reminders, bedtime countdown, sleep record, Apple Health, Sleep Focus
  - **Distraction blocking**
  - **Desk Lock**
  - **Safety:** Resume, Emergency disarm, About
  - **Help:** Support, Privacy
  - **Advanced:** Device tests
  - Footer escape copy

Observations:
- Settings mixes configuration, status, safety, history and developer tools.
- "Sleep record" lives in both Home and Settings.
- Desk attendance is separate from the Sleep record.

---

## 6. Old Figma file `kRpPfjkCd5cCK4gwg3o3wq` (read-only inventory)

| Page | Id | Contents |
|---|---|---|
| 00 · Read Me & Recommendation | 0:1 | Read Me frame: Shackle Clock icon, "Wake up. Not your partner.", the recommendation (Ship D Signature / Prototype A; B Monolith as plan B; slide-to-wake rationale), a page index and open decisions (status colour, Watch screenshot honesty, the audit branch needing a build). |
| 01 · Foundations | 2:2 | One "Foundations" board: principles, colour variables, SF Pro type ramp, spacing, radius, motion. |
| 02 · Components | 2:3 | iOS Chrome, Icons (21), Components: Status, Readiness, Button, Toggle, Icon Button, I'M UP (Idle / Available / Ringing), Alarm Row, List Row, Day Chip. |
| 03 · Home Concepts | 2:4 | Four armed-state concepts with scorecards: A Refined 15/20, B Monolith 16.5, C Performance 13 (night arc, readiness tiles, weekly bars), D Signature 17.5 ("Locked in", comb of 360 pulses, slide to wake). |
| 04 · Prototype A (Signature) | 2:5 | 56 nodes; flows Onboarding / Home / Morning.<br>Components: Comb, Slide to wake, Alarm chip, Add chip, Header status, Check row, Segment, Time wheel, Hold to confirm, I'M UP text button.<br>32 screens:<br>• Onboarding 01–10<br>• Home 01–06 (armed, arming, no alarms, all off, needs permission, partial)<br>• Morning 01–05 (wake window, early confirm, ringing, slide, you're up)<br>• Alarm add/edit<br>• Settings 01–06 (settings, vibration, readiness, emergency disarm, hold, disarmed)<br>• Errors 01–03 (alarms denied, Watch not ready, Silent Mode off)<br>**This is what the RC implements.** |
| 05 · Prototype B (Monolith) | 2:6 | 40 nodes: B1.x onboarding, B2.x home states (incl. Disarmed), B3.x morning, alarms, settings / readiness / emergency, errors. |
| 06 · App Icon | 2:7 | 8 concepts with size tests, home-screen mockups, shortlist, identity panel. |
| 07 · App Store | (listed in Read Me) | Positioning, subtitles, copy, listing mock, 7 screenshots at 1320×2868. Screenshot 02 shows a fictional Watch face, flagged for replacement. |
| 08 · Monetisation (SUPERSEDED) | 36:6 | M1–M5 lifetime-unlock paywall frames (trial available/ended, onboarding trial, Home "Trial 2 days left", Settings lifetime row) under SUPERSEDED banners. |
| 09 · Onboarding Redesign | 38:6 | Sections:<br>1. Erly reference screenshots (83)<br>2. Erly funnel analysis<br>3. Onboarding architecture & analytics (7 acts, KPIs, privacy)<br>4/4b. High-fidelity onboarding W-01…W-30 with analytics labels and build-status notes (questions; insight "195 hours"; explainers; W-16 Win the morning (streaks); W-17 Typical alarm vs WakeLock; W-18 Watch; W-19 Mac; W-20 wake time; W-21 days; …; W-28 "A promise to yourself"; W-30 reveal)<br>5. Conditional branches B1–B5 (wakes alone, no Watch, no Mac, alarms denied, notifications denied)<br>6. Subscription funnel P-1 Value, P-2 No payment today, P-3 Plan selection (+ monthly variant), P-4 Exit offer, StoreKit notes<br>7. Naming concepts (WakeLock, Stillrise, Firstlight, Morrow, Quietrise, Daylock, Rise & Grind)<br>8. Prototype flows<br>9. Short onboarding A/B (12 screens)<br>10. Visual identity exploration (First Light, Instrument, Signature+ mood boards with sample screens) |
| 11 · Identity: Signature vs First Light | 69:2917 | Header plus rows: Welcome, Personalised insight, Sleep schedule wheel, Commitment signature, Morning protocol reveal, Main dashboard, Monthly adherence, Subscription paywall, App icon; Coherence board comparing the two identities. |
| 12 · Integrated Home (sleep dial) | 83:6 | IH 01 Evening (+ First Light variant), 02 Wind-down, 03 Ringing, 03b Hold-to-end states, 04 After I'M UP, 05 Sleep target sheet, 06 Reminders sheet, 07 Adherence detail, 08a–e edge cases (different wake time, no alarm, bedtime passed, wake + work start, midnight wrap), 09a–e Lock Screen / Dynamic Island (wind-down notification, bedtime countdown LA, alarm ringing LA). Annotation group. **This is what v1.2 Home implements.** |

Also referenced in repo docs (a different file, not audited here): `Jhl9R7aQ6mf8zPaWU7k0XQ` ("Desk Lock — Proposed", 13 frames; "WakeLock V2 — Proposed").

---

## 7. Implications for LOCK IN (carried into ARCHITECTURE.md)

1. **Ship-path first.** The fastest honest launch is v1.0 or the RC, compiled and device-tested. LOCK IN design must not block that (brief: "vision must not delay release").
2. **The alarm engine is the crown jewel and is well-protected by tests.** Treat `Planner`, `Reconciler`, `WakeModels`, `AlarmEngine`, `SoundOption` and the two intents as a sealed executor (FEATURE_AUDIT §6).
3. **Blocking must be generalised** from one bedtime selection to per-commitment presets. That needs:
   - multiple named `ManagedSettingsStore`s or one merged store;
   - more `DeviceActivitySchedule`s (Apple limits apply);
   - a `ShieldConfiguration` extension for branded shields;
   - the distribution entitlement.

   None exists today.
4. **Creator Mode, Focus commitments, Home Screen widgets, a Watch app and Mac distraction blocking** are all **NOT IMPLEMENTED** anywhere.
5. **Unify the gestures and the streaks**, and move developer tools out of release Settings (see ARCHITECTURE.md §9).
