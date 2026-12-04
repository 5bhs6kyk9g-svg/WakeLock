# LOCK IN — Proposed product architecture (deliverable 3)

Date: 4 Dec 2026. **Status: PROPOSED.** Nothing here is built unless it is marked EXISTING; see AUDIT.md for the real status of every existing part.

Labels: **EXISTING** (code on a branch; see AUDIT for test status) · **HIGH-CONFIDENCE** · **NEEDS PoC** · **NEEDS APPLE APPROVAL** · **FUTURE** · **NOT FEASIBLE**.

Design stance in one line: **one object (the Commitment), one resolver (the Day engine), and several sealed executors (alarm, restriction, presence, surfaces).** The UI only ever talks to the resolver, never to an executor directly. That is how six product ideas become one system.

```
              ┌──────────────── Commitments (user intent, decided in advance) ─────────────────┐
              │  Sleep · Wake · Desk · Focus · Creator · Custom   + Exceptions (skip, rest day) │
              └────────────────────────────────────┬───────────────────────────────────────────┘
                                                   ▼
                         Day engine (pure, Shared/Core, unit-tested; NEW)
          expand recurrence → apply exceptions → resolve precedence → timeline + "now" state
                                                   │
          ┌──────────────────┬─────────────────────┼─────────────────────┬──────────────────────┐
          ▼                  ▼                     ▼                     ▼                      ▼
   Alarm executor     Restriction executor   Presence executor     Surface executor       Evidence ledger
   (EXISTING engine:  (DeviceActivity +      (EXISTING Desk Lock:  (Live Activities,      (EXISTING Attendance/
   Planner/Reconciler/ ManagedSettings;      TOTP/QR, signed LAN,  notifications,         Adherence, extended
   Ledger/AlarmKit,   generalises the        DeskMac menu bar)     widgets, Watch, Mac)   to all types)
   UNCHANGED)         EXISTING bedtime                                                    
                      BlockingManager)
```

---

## 1. Core object model

### 1.1 Commitment (NEW wrapper; maps onto the EXISTING `WakeSchedule` for alarms)

```
Commitment
  id: UUID
  type: sleep | wake | desk | focus | creator | custom
  name: String                         // "Deep Work", "Lights out"; defaults from template
  schedule: Schedule
  preset: RestrictionPresetRef?        // what is blocked / allowed (nil = no restrictions)
  strictness: flexible | committed | lockedIn
  enforcement: Enforcement             // how it starts / ends (see 1.4)
  reminders: [Reminder]                // relative offsets; e.g. wind-down −30 min
  linked: [CommitmentID]               // Sleep ↔ Wake pair; Wake → Desk → Focus chain
  respectsRestDays: Bool               // default: true for desk/focus/creator, false for sleep/wake
  isEnabled: Bool
  executorRefs: { alarmScheduleIDs: [UUID], activityNames: [String] }   // bookkeeping only
```

**Types and their defaults.** Every type is a template over the same model; the UI hides the fields a type doesn't use.

| Type | Shape | Default enforcement | Default preset | Maps to executor |
|---|---|---|---|---|
| **Sleep** | window (bedtime → wake) | wind-down reminder, bedtime countdown, restrictions | SLEEP | Restriction executor. Bedtime is also written into the EXISTING `WakeSchedule.bedtime` of the linked Wake, so the sleep code keeps working. |
| **Wake** | point + sequence duration (5–90 min) | alarm sequence, end on iPhone (hold) | none (Sleep ends at wake) | Alarm executor, as a `WakeSchedule(kind: .wake, endMode: .wake)`. |
| **Desk** | point (+ optional window) | alarm sequence, end at Mac; or a reminder only | none | Alarm executor `WakeSchedule(kind: .work, endMode: .desk)` + presence executor. |
| **Focus** | window | restrictions + Live Activity; optional start/finish confirmation | DEEP WORK | Restriction executor. |
| **Creator** | window | restrictions + in-app Creator surface | CREATOR | Restriction executor + Creator surface (NEEDS PoC). |
| **Custom** | window or point | user's choice (reminder only by default) | none | any |

**Wake–Sleep linkage.** A Wake commitment *offers* a linked Sleep commitment, with bedtime = wake − target (the EXISTING `SleepPlan.recommendedBedtime`). The two are edited together on the sleep dial. This keeps the owner's "recommended bedtime" logic and makes sleep a first-class commitment, not an attribute.

### 1.2 Schedule and recurrence

```
Schedule
  start: ClockTime            // floating local clock time (EXISTING semantics)
  end: ClockTime?             // window types; may be < start (crosses midnight)
  days: Set<Weekday> | oneOff(DayStamp)
  variants: [DayVariant]      // e.g. weekend override of start/end (replaces "two alarms" hack)
```

- **Weekday/weekend** become *variants of one commitment*, not two commitments. The adapter still emits two `WakeSchedule`s for the alarm executor, which is invisible to the user. This simplifies the list and the streaks.
- **Occurrence identity:** `(commitmentID, startDay)`, where a window belongs to the day it **starts**. This matches the EXISTING Adherence rule that "00:10 counts for the evening before".

### 1.3 Restriction preset / template

```
RestrictionPreset
  id, name                       // DEEP WORK, CREATOR, SLEEP, + user presets
  blocked: FamilyActivitySelection   // apps, categories, web domains (opaque tokens)
  allowed: FamilyActivitySelection   // explicit exceptions inside blocked categories
  socialMode: blocked | creator | intentional | unrestricted   // per platform (Creator Mode)
  essentials: inherited from the global Safety floor (never editable per preset)
```

- **Ships with 3 templates:**
  - **DEEP WORK:** Social and Entertainment blocked; Messages and Productivity allowed.
  - **CREATOR:** native Instagram/TikTok blocked; the in-app Creator surface allowed; other social blocked.
  - **SLEEP:** Social, Entertainment and Games blocked; essentials allowed.
- The first time a preset is used, the user picks their concrete apps once with `FamilyActivityPicker`. Presets are reused across commitments, so the average user configures apps **once**, not per commitment.
- Technical note: FamilyActivitySelection tokens are opaque and per-device. Presets can't sync their app lists to the Mac or another iPhone (§7).

### 1.4 Enforcement method

```
Enforcement
  start: automatic | confirmOnStart(reminder) | alarm(sequenceDuration, alarmMode)
  end:   automatic(atEnd) | hold(iPhone) | macProof | confirmFinish
  earlyExit: per strictness (§5)
```

The EXISTING alarm features map directly:

| Existing feature | Enforcement field |
|---|---|
| silent / audible / escalate | `alarmMode` |
| End on iPhone / Mac | `end: hold` / `end: macProof` |
| Work Lock | a Desk with `start: alarm` |

### 1.5 Evidence and adherence record (generalises the EXISTING `AttendanceRecord`)

```
EvidenceRecord
  occurrence: (commitmentID, startDay)
  outcome: kept | missed | exitedEarly | overridden | skipped | unverified
  evidence: observed | userConfirmed | estimated       // §8
  source: imUp | macCode | macPresence | health | deviceActivity | appAction | schedule
  times: scheduledStart/End, actualStart/End?, timeToComplete?
```

The EXISTING outcomes (`kept`, `missed`, `override`, `unverified`) and methods carry over. Old records decode with `evidence = observed` (alarm/desk) or `unverified` (bedtime with no Health), so history is preserved.

---

## 2. The Day engine (NEW, pure, `Shared/Core/DayEngine.swift`)

`DayEngine.resolve(now, commitments, exceptions, calendar, timeZone) -> DayState`

**Steps**
1. **Expand.** Generate occurrences for [now − 24 h, now + 48 h] in local time. The EXISTING `Planner` DST rules apply: a skipped time moves to the first valid time; a repeated time uses its first occurrence.
2. **Apply exceptions:** skip-once, rest day, shift-once, an extend/tighten-now action, emergency exit records.
3. **Resolve precedence** for every instant (below) → a list of non-overlapping **segments**, each with one *governing* occurrence plus *shadowed* ones.
4. **Emit plans** for executors:
   - `AlarmPlan` (the WakeSchedule set);
   - `RestrictionPlan` (DeviceActivity schedules + store configs);
   - `NotificationPlan`;
   - `SurfacePlan` (which Live Activity, widget timeline entries).
5. **Emit `NowState`** for Home: current segment, remaining time, next segment, sleep/wake summary, lock status, warnings from executors (e.g. "not armed").

Executors are idempotent and reconcile against these plans, exactly as the EXISTING alarm `Reconciler` already does for alarms.

### 2.1 Precedence model ("one commitment governs at a time")

I recommend against merging rules from several commitments. "Union of blocks + union of allows" produces results nobody can predict. For example, Creator's Instagram allowance would punch a hole in Deep Work. Instead, at any instant exactly **one** occurrence governs restrictions, chosen by a fixed ladder. Its preset applies whole. The others are shown as "paused by Deep Work".

| Rank | Layer | Rule |
|---|---|---|
| 0 | **Safety floor** (always on, not a commitment) | Phone, emergency SOS, the user's essentials list, WakeLock itself and Settings are never blocked by any preset. Emergency exits are always reachable. Nothing outranks this. |
| 1 | **Active alarm** (Wake/Desk sequence ringing or running) | The alarm UI pre-empts everything. Restrictions of the governing window stay applied (Sleep usually ends at wake). Alarm sequences are **independent** of restriction precedence: two overlapping alarms keep the EXISTING engine behaviour (same profile merges; different profiles run separately with scoped ends). |
| 2 | **Sleep window** | If a Sleep occurrence is active, it governs. Focus or Creator overlapping sleep is flagged as a conflict at creation time ("this overlaps your sleep; it will only run after 4:00 AM"). |
| 3 | **Highest strictness** among the remaining active occurrences | Locked In > Committed > Flexible. |
| 4 | **Most restrictive type** at equal strictness | Desk/Focus > Creator > Custom. "Restrictive" is defined by type, not by counting apps, so it stays predictable even though selection tokens are opaque. |
| 5 | **Later start** (more specific intent) | A 9–10 "Calls" block inside a 9–17 "Work hours" block governs during 9–10. |
| 6 | **Most recently edited** | Final deterministic tie-break. |

- **Allow-lists** are honoured only from the governing commitment's preset (plus the Safety floor). They are never unioned across commitments.
- **Block lists** are also only the governor's. A shadowed commitment's blocks are not added. Hand-offs are instant at segment boundaries, which matches DeviceActivity's interval model.

**Why not plain "most restrictive wins"?** Restrictiveness of opaque app selections can't be computed reliably, and users can't predict it. A visible ladder plus a "governed by …" label on Home is explainable in one sentence: *"Sleep beats everything; otherwise the strictest commitment is in charge."*

### 2.2 Rules for the hard cases

| Case | Rule |
|---|---|
| **Overlaps** | Resolved by the ladder. The editor shows the effect on a mini timeline before saving: "Deep Work governs 4:10–6:00; Creator runs 6:00–6:15." |
| **Back-to-back** | A boundary hand-off, with no gap and no "unrestricted" flash. The restriction executor schedules the next store before the current one ends (an overlapping interval of 1 min; NEEDS PoC on extension timing). |
| **Midnight crossing** | An occurrence belongs to its start day. `end < start` means the next day. This is the EXISTING convention for sleep, sequences crossing midnight and adherence. |
| **Weekday / weekend** | `DayVariant` on one commitment. Adherence and streaks count per occurrence, not per variant. |
| **Time zones / travel** | Commitments are **floating local time** (EXISTING planner semantics: "travel keeps local wake time"). Known limit, inherited: already-armed AlarmKit alarms stay at the old absolute time until WakeLock runs (U5). The Day engine raises a "Time zone changed: open to re-arm" warning. DeviceActivity schedules use date components and should float with the device zone (**NEEDS PoC**: verify they re-evaluate on a zone change without the app running). |
| **DST** | Clock times are kept; a night is 1 h shorter/longer. Alarm sequences keep absolute 5 s spacing (EXISTING tests). The remaining-time readout uses real elapsed time. |
| **Temporary exceptions** | `skipOnce`, `shiftOnce(±min)`, `pause(15 min)` (Flexible only), `extendNow`, `tightenNow`. **The ratchet principle: tighten instantly, loosen with friction.** Extending a block or raising strictness always applies immediately. Loosening follows the strictness rules (§5). Skipping a Wake occurrence needs one **additive** engine API (§3.2). |
| **Skip today** | Recorded as `skipped` (neutral: neither kept nor missed). It doesn't break streaks if made **before** the occurrence starts and within an allowance (Committed: 2 per week; Locked In: must be set by the evening before). This prevents "skip" from becoming a snooze. |
| **Missed commitments** | **Wake/Desk:** the sequence ran out → `missed` (EXISTING `recordMissedSessions`). **Focus/Creator/Sleep windows** run automatically, so they can't be "missed". They can be `exitedEarly` or `overridden`. A window with `confirmOnStart` that is never confirmed → `missed`. Sleep with no Health data → `unverified` (EXISTING). |
| **Editing active commitments** | The EXISTING alarm rule stays: kind, dismissal and mode are locked while a sequence runs, and no escape twin is possible. Generalised: an edit to a running window applies **from the next occurrence**, except tightening (applies now). A Flexible commitment may edit now. Deleting a running Committed or Locked In commitment ends it at its scheduled end, not now. |
| **Holidays / rest days** | A **Rest day** is a day-level exception toggled from Plan (or pre-set on the weekly view). It suspends every commitment with `respectsRestDays`. Default: Desk/Focus/Creator suspended; Sleep and Wake kept. It is shown as "Rest" in adherence (neutral). Public-holiday import via EventKit is FUTURE. |
| **Conflicting app permissions** | Resolved by the ladder, never merged. The editor warns when a new preset allows an app that a higher-ranked overlapping commitment blocks. |
| **Desk not reached** | The Desk sequence runs out → `missed`; the next Focus still starts automatically (restrictions don't depend on arrival). Optional: Focus waits for arrival (`start: confirmOnStart` triggered by Mac proof). |

---

## 3. How the existing alarm engine maps in, UNCHANGED, as the Wake Lock executor

### 3.1 The adapter (NEW, one-way)

```
Commitment(type: wake|desk, schedule, enforcement)  ──►  AlarmAdapter  ──►  [WakeSchedule]
                                                          (pure)            via AlarmEngine.upsert/delete/setEnabled
```

- The adapter writes only through the EXISTING public API:
  - `upsert`, `delete`, `setEnabled`, `updateSettings`;
  - `imUp`, `endActive`, `emergencyDisarm`, `resumeArming`, `runQuickTest`.
- These files are not modified: `Planner`, `Reconciler`, `WakeModels`, `AlarmEngine`, `SoundOption`, `StopWakeAlarmIntent`, `OpenWakeLockIntent`.
- `schedules.v1` remains the alarm executor's source of truth. Commitments store `executorRefs.alarmScheduleIDs`.
- **Migration:**
  - each existing `WakeSchedule` becomes a Wake or Desk Commitment;
  - a schedule with a `bedtime` also gets a linked Sleep Commitment (bedtime mode preserved);
  - occurrence keys are untouched, so nothing re-arms on upgrade. That is the property the EXISTING tests pin (`testKeysUnchangedForV10AndV11ProfilesSoUpgradeDoesNotReArm`).
- **Global sequence settings stay global:** interval, duration and arm-ahead. Per-commitment duration would change the budget maths and should wait until L1/L2 are measured.
- All EXISTING safeguards (AUDIT §3) keep working, because nothing below the public API changes. That includes Readiness, coverage, the not-armed reminder and Diagnostics.

### 3.2 The one additive API I'd ask for (owner approval needed)

`AlarmEngine.skip(occurrenceKey:)` records a dismissed window for one future occurrence, using the same `Ledger` dismissal path that early I'M UP already uses, then reconciles. This is **additive**: a new function plus tests, with no behaviour change to existing paths. Without it, "skip tomorrow's wake" means disabling the schedule and remembering to re-enable it, which is a known source of missed mornings. If the owner refuses any engine change, the UI must offer "Turn off until …" instead, implemented through `setEnabled` plus a re-enable reminder.

---

## 4. Other executors

### 4.1 Restriction executor (generalises the EXISTING `BlockingManager`)

| Concern | EXISTING | Proposed | Label |
|---|---|---|---|
| Windows | Bedtime → wake per wake-up, weekly repeating, ≤14 | One `DeviceActivitySchedule` per segment shape from the Day engine | HIGH-CONFIDENCE (API), **NEEDS PoC** for count limits (Apple caps monitored activities; reported ~20) |
| Stores | One named store `wakelock.bedtime` | One store per *role* (`sleep`, `governing`, `next`) so hand-offs don't flash; or one store rewritten at each boundary by the extension | NEEDS PoC |
| Shield | System default | `ShieldConfigurationExtension`: title / subtitle / icon / buttons, in brand copy ("You chose to focus. Instagram is unavailable until 6:00 AM."). `ShieldActionExtension` for "Back to my commitment" | HIGH-CONFIDENCE (public API; limited layout) |
| Selection | One global selection | Per preset (blocked + allowed); picker once per preset | HIGH-CONFIDENCE |
| Web | none | `webDomains` / web content filter in presets, so the Safari bypass of native blocks is closed | HIGH-CONFIDENCE for Safari. **NEEDS PoC**: whether it also hits our own WKWebView (it matters for Creator Mode) |
| Fallback | App re-applies on every run | Same, driven by `RestrictionPlan` | EXISTING pattern |
| Emergency | Hold 3 s, lifts until wake, logged override | Unified Emergency exit (§5) | — |
| Distribution | Dev entitlement only | **Family Controls (Distribution) for app + monitor (+ shield extensions)** | **NEEDS APPLE APPROVAL** (not yet requested) |

### 4.2 Presence executor: Desk Lock (EXISTING, unchanged)

Mac proof is TOTP code / QR (≈95%), signed LAN presence while the app is open (≈85–90%), or the "At desk" intent (experimental). The Day engine adds two things:
- a Desk occurrence can **chain** into the next Focus ("arrived → Deep Work starts", optional);
- Desk evidence is `observed`, with `source = macCode | macPresence`.

Copy must keep the EXISTING honesty: *"proves you reached your unlocked Mac"*, never *"proves you worked"*.

### 4.3 Surface executor

| Surface | Role | Status |
|---|---|---|
| **Alarm Live Activity** | AlarmKit presentation while ringing; tap → ringing Home | EXISTING (RC/v1.2) |
| **Bedtime countdown Live Activity** | Wind-down → bedtime | EXISTING (v1.2), scheduled start NEEDS PoC (H4) |
| **Active-commitment Live Activity** ("LOCKED IN · DEEP WORK · 01:24:36 · Next: Creator 6:00") | One activity per governing segment, `Text(timerInterval:)` (no updates needed) | HIGH-CONFIDENCE when started in the foreground. NEEDS PoC: iOS 26 scheduled start for segments that begin while the app is closed. Push-to-start is ruled out (no server). DeviceActivity extensions likely can't start activities (verify). 8 h cap |
| Priority | AlarmKit alert > active commitment > bedtime countdown (`relevanceScore`) | Pattern EXISTING |
| **Home/Lock Screen widgets** | Now/next, bedtime countdown, armed status, adherence ring | HIGH-CONFIDENCE (WidgetKit timelines from App Group state). NOT IMPLEMENTED |
| **Controls / App Intents** | "Start focus now", "Emergency disarm" shortcut | HIGH-CONFIDENCE. The disarm shortcut is on the RC "not done" list |
| **Watch** | (a) mirrored alarms (EXISTING, system); (b) watchOS app + complications: armed status, next commitment, focus countdown | (b) HIGH-CONFIDENCE for display via WatchConnectivity / shared state. A *native* watch alarm (`WKExtendedRuntimeSession` smart alarm) NEEDS PoC and must never replace the proven iPhone chain |
| **Mac** | DeskMac menu bar (EXISTING): pairing, code window, presence. Proposed: today's timeline, active countdown, next commitment | Display HIGH-CONFIDENCE (data over the existing paired LAN channel). Mac app blocking is FUTURE / NEEDS PoC (Screen Time APIs on macOS vs a NetworkExtension content filter: entitlement and review risk) |

### 4.4 Creator surface (NEW)

A restriction preset (native apps shielded) plus an in-app WKWebView "Publish · Inbox · Manage" with a URL allowlist and `WKContentRuleList` to hide feed elements.
- Entire feature: **NEEDS PoC** (login persistence, publishing via the mobile web, maintenance when sites change, platform ToS, App Review 4.x/5.2).
- Official APIs: Instagram Graph content publishing needs Business/Creator accounts and Meta app review; TikTok Content Posting API needs an audit. Both: **NEEDS PLATFORM APPROVAL**.
- Never collect credentials. Login happens on the platform's own page.

Architecturally it is just `socialMode` on a preset, so the rest of the system doesn't depend on it shipping.

---

## 5. Strictness, mapped to concrete mechanisms

| | **Flexible** | **Committed** (default) | **Locked In** |
|---|---|---|---|
| Restrictions | Optional. Shield includes "Open for 1 min" via ShieldAction (NEEDS PoC: extension writes a temporary unlock) | Shield with no in-shield bypass | Shield with no in-shield bypass |
| End early | One tap | Hold 3 s + reason chip ("Done early", "Plans changed") → `exitedEarly` | Not offered; only Emergency exit |
| Edit or delete today's occurrence | Immediate | Applies from the next occurrence; loosening needs a 60 s wait | Locked for today; changes apply from tomorrow, set by the evening before |
| Skip | Any time | Up to 2/week, before start | Only the day before |
| Alarm end | Hold (iPhone) | Hold (iPhone) or Mac proof | Mac proof or hold; audible escalation suggested |
| App deletion | — | — | `denyAppRemoval` while active (NEEDS PoC with individual authorisation; disclosed up front) |
| **Emergency exit** (all levels) | Always available | Always available | Always available: hold 5 s + confirm, logged as `overridden`, never hidden more than 2 taps from the active screen |

**Escape hatches the app must never hide or claim to remove** (honesty requirement):
- Settings › Screen Time › revoke;
- turning off Alarms for WakeLock;
- deleting the app;
- the physical side button (stops the current pulse).

Marketing says "hard to quit in the moment", never "impossible to bypass".

---

## 6. Data and sync (no server, no accounts)

| Data | Store | Notes |
|---|---|---|
| Commitments, presets (metadata), exceptions, evidence | JSON in the **App Group** container (`group.com.wakelock.app74fca0`, EXISTING entitlement) | Readable by the widget, monitor and shield extensions. Complete-until-first-unlock file protection, mirroring the EXISTING before-first-unlock guard |
| Alarm schedules, ledger | EXISTING `schedules.v1` + ledger file | Unchanged |
| App selections | `FamilyActivitySelection` (opaque tokens), App Group | Per device; not syncable |
| Mac | EXISTING Desk LAN channel (signed JSON over Bonjour) | Extend to send today's timeline and active countdown; Keychain pairing unchanged |
| Second iPhone / iPad / backup | Option A: `NSUbiquitousKeyValueStore` (≤1 MB; config only, not selections). Option B: none (rely on device backup) | A needs the iCloud KVS entitlement but no CloudKit container (the EXISTING decision avoided a permanent container). FUTURE |
| Health | Read-only `sleepAnalysis` (EXISTING) | Never written |

The privacy label stays **"Data Not Collected"**. Subscription status comes from StoreKit only (EXISTING design, fail-open offline).

---

## 7. Evidence taxonomy for performance metrics

| Class | Definition | Examples | UI treatment |
|---|---|---|---|
| **Observed** | The system recorded the event itself | I'M UP hold timestamp (time to get up); Mac code or presence proof (time to desk); Health sleep start (asleep/in bed by); restriction window ran to its end with no early exit or override (detected in-app); emergency override | Solid marks; may drive streaks |
| **User-confirmed** | The person said so | "Finished Deep Work" confirmation; "At the gym" check-in; reason for early exit | Outlined marks; counted only where the commitment asks for confirmation; labelled "confirmed by you" |
| **Estimated / scheduled** | Derived from the plan | Scheduled sleep opportunity (bed → wake); scheduled focus time; "protected time" = minutes a restriction window was active | Text only, labelled "scheduled" or "protected". **Never** "slept" or "worked" |

**Metric rules**
- Wake adherence is observed.
- Bedtime adherence is observed only with Health; otherwise "not verified", which never breaks a streak (EXISTING).
- Desk adherence is observed.
- Focus "completed" means the window ran to the end without early exit, labelled **"Protected 1h50"**, not "worked".
- Creator sessions: count opens of the in-app surface (observed). Publishing success can't be verified unless an official API is used.
- The example from the brief becomes: *THIS WEEK · Wake 6/7 · Focus kept 11/12 · Protected focus time 18h 20m (scheduled) · Commitment adherence 91% (kept ÷ resolved occurrences; unverified and rest excluded).*

---

## 8. Simplicity budget

**Default (first week; visible without opening "More")**
- One wake time.
- Sleep target (8 h) → recommended bedtime.
- Wind-down 30 min.
- **One** Focus template (Deep Work).
- Strictness: Committed.
- Silent wrist alarm, 15 min, ended by a hold.
- Readiness pill.
- Emergency exit.

**Discoverable** (in the commitment editor, behind sensible defaults)
- Desk (if a Mac was paired in onboarding).
- Creator.
- Weekday/weekend variants.
- Reminders.
- Per-commitment strictness.
- Presets.
- Rest days.
- Skip.

**Advanced** (Settings › System or Advanced)
- Pulse interval / duration / arm-ahead.
- Audible / escalation.
- Health verification.
- Sleep Focus guidance.
- Bedtime countdown toggle.
- Mac management.
- Troubleshooting log.
- Test alarms (quick only).
- Device tests and the alarm budget: **DEBUG / TestFlight only**.

Budget rules:
- Home shows **≤ 1 primary action**.
- A commitment can be created in **≤ 5 decisions** (name → time → repeat → preset → strictness), each with a default.
- Every new setting must remove or merge one existing setting, or live under Advanced.

---

## 9. Existing decisions I'd challenge

1. **Hold durations are inverted.** Emergency disarm (3 s) is *quicker* than the honest end (5 s hold). It should never be the path of least resistance.
   - **Proposal:** keep the owner's 5 s "Hold to end" for alarms.
   - Make **every emergency exit 5 s + confirm**: alarm disarm, Desk override, blocking unlock.
   - Make **Committed early exit 3 s + reason**.
   - One component (`Hold`), two tones (neutral, critical), and the same haptics everywhere.
2. **Hold vs slide.** Keep the hold. A slide is easy to complete half-asleep, and a hold is accessible with a VoiceOver action plus confirmation, as already built. But **the hold is not the proof**. The proof is walking to the phone outside the bedroom. Say so in copy, and keep Mac proof for the strictest mornings.
3. **Settings is doing five jobs.** Split it:
   - per-commitment settings go into the commitment editor (Sleep, Desk and blocking rows leave Settings);
   - **System** (permissions, Watch, Mac, Readiness);
   - **Safety** (Emergency exit, Resume);
   - **Account** (subscription, restore);
   - **Help** (support, privacy, troubleshooting log);
   - developer tests out of release builds.
4. **Separate streaks** (bed, wake, desk attendance) fragment the story and reward the wrong thing.
   - **Proposal:** one **Commitment record** with a headline of *days kept* (all resolved commitments kept) plus a rolling 28-day adherence %.
   - Per-type rows (Wake 6/7, Sleep 5/6 verified, Desk 4/5, Focus 11/12).
   - Streak shown secondary.
   - The owner decided "separate bed and wake streaks" on 3 Dec, so this needs an explicit re-decision.
5. **Sleep as an attribute of an alarm** forces "two alarms for weekday/weekend" and blocks a Sleep-only user. Make Sleep a commitment, linked to Wake (§1.1).
6. **Bedtime blocking tied to the wake alarm only.** Under LOCK IN, Sleep restrictions come from the Sleep commitment's preset and strictness.
7. **Two wind-down option sets** (15/30/45/60 vs 5–90 with two reminders). Keep one: a single offset plus "at bedtime".
8. **The overlap merge surprise** ("backup" alarm ≤ one interval later becomes one morning). Under LOCK IN, a second Wake on the same morning should be expressed as *escalation* or a *Desk* chain, not as a second alarm. The editor prevents the merge case instead of explaining it.

---

## 10. Classification summary

| Area | Classification |
|---|---|
| Silent chain, I'M UP, disarm, arm-ahead, reconciler, readiness | Already implemented (core device-tested on the prototype; RC/v1.2 builds untested) |
| Sleep dial, target, wind-down, bedtime LA, Health, adherence, Desk Lock, Work Lock, audible / escalation | Implemented, untested (never compiled on v1.2) |
| Bedtime-only blocking | Partially implemented (generalisation needed) |
| Commitment model, Day engine, adapter, presets, branded shield, widgets, active LA, Watch display app, Mac timeline | High-confidence implementation |
| Multi-store hand-offs, DeviceActivity limits, scheduled LA start, ShieldAction temporary unlock, `denyAppRemoval`, native Watch alarm, web-domain blocking vs WKWebView | Requires proof of concept |
| Family Controls distribution; IG/TikTok official publishing | Requires external approval |
| Guaranteed "impossible to bypass"; Sleep Focus control; detecting the Watch | Not feasible |
| Mac app blocking, cross-platform, EventKit holidays, iCloud KVS sync | Future exploration |

---

## Addendum: active-state navigation, nested commitments, exceptions, emergency access

Date: 4 Dec 2026. Answers the two architecture questions in BRIEF ADDENDUM 2. **Status: PROPOSED**, except where a line is marked EXISTING. Nothing here changes the alarm engine. Where this addendum and an earlier section disagree, this addendum wins. The changed points are:
- NAVIGATION §0 rule 1 ("every active state is a takeover");
- NAVIGATION §0 rule 2 and §9.1 above ("emergency = hold 5 s + confirm").

### A1. Active-state navigation: a policy per state, not one rule

**Principle.** Hide navigation only when the screen has one job and anything else would compete with it. Keep navigation when the user can still legitimately need the rest of the app. Hiding tabs is **not** enforcement: the alarm chain and the Screen Time shields enforce. Trapping the app adds friction without adding protection, and it makes the safety path harder to find. So the takeover is kept for the moments it really helps. Everything else gets a hero state on Today with the tab bar left alone.

| State | Presentation | Tab bar | Primary action | What else is on screen | Why |
|---|---|---|---|---|---|
| **Ringing alarm** (Wake sequence running). EXISTING: v1.2 ringing Home replaces Home in place; `wakelock://ringing`; gear stays visible | **Full-screen takeover.** No tabs, no sheets. Every sheet is closed when ringing starts (EXISTING `AppRouter`) | Hidden | **Hold to end · I'M UP** (5 s, EXISTING on v1.2; the RC uses slide to wake) | Elapsed time and the pulse comb, the Watch notice, the "Last night" card (Health only), **"Emergency"** text button, tomorrow's arming line ("Tomorrow 4:00 · armed" from `status`/`coverage`) | One job. Pulses re-present every 5 s anyway, so browsing is pointless. A single target is easiest at 4 AM, half-asleep. |
| **Desk Lock, sequence ringing** (Desk/Work Lock waiting for Mac proof). EXISTING: inline `DeskEndPanel`, "Get to your desk · ringing for m:ss" | **Full-screen takeover with Minimise.** Minimise collapses it to a pinned bar on Today ("Desk Lock · ringing 2:14 · Show code"). Tapping the bar restores it | Hidden in the takeover; visible when minimised | Scan or type the Mac code (EXISTING). Automatic end on Wi-Fi while open (EXISTING) | Mac connection line (EXISTING presence states), "Emergency" | Desk proof happens **at the Mac**, not on the phone. The phone may be needed (2FA codes, a call) while walking there. The pulses keep going whether minimised or not, so minimising costs no enforcement. |
| **Desk pending without an alarm** (a Desk commitment with `start: confirmOnStart`, reminder only) | Today hero ("Take your seat · 4:10"). No takeover | Visible | "Open code scanner" | Next: Deep Work 4:10 | Nothing is ringing. A takeover would be theatre. |
| **Focus · Flexible** | Today hero: name, large countdown, progress, "Next: …". The Active-commitment Live Activity runs | Visible | "End" (1 tap) | Approved tools, "Governed by Deep Work" line, Emergency | Flexible means reminders and optional restrictions. Hiding the app contradicts the level the user chose. |
| **Focus · Committed** (the default) | Today hero, as for Flexible, but **calmer**: Plan and Progress stay visible, nothing on Today competes with the countdown | Visible | "End early" (hold 3 s + reason chip, §5) | As Flexible | Shields do the work. The user may need Plan to check what's next. Friction sits on *ending*, where it belongs, not on looking. |
| **Focus · Locked In** | **Immersive.** Full-screen countdown ("LOCKED IN · DEEP WORK · 01:24:36 · Next: Creator 6:00"). Tabs collapse behind a deliberate control: a visible "Plan · Progress" button that needs a 1 s press (VoiceOver: a named action plus a confirmation). Not a hidden gesture (see NAVIGATION D: gestures are undiscoverable and conflict with system edges) | Collapsed. Revealed for the rest of the session once opened | None. Ending is not offered (§5); "Emergency" is | Approved tools, restriction status, arming status line, Emergency | Matches the brief's meditative Active Lock. The 1 s press is a speed bump, not a wall: Plan can still be checked, but not by reflex. |
| **Creator window** (sibling commitment or exception, §A2) | Today hero with the **window countdown pinned** above the tab bar (an iOS 26 tab-bar bottom accessory, HIGH-CONFIDENCE, verify; else a pinned bar). "Create. Publish. Leave." | Visible | "Open Instagram" / "Open TikTok" (Phase 1: native apps un-shielded; Phase 2: in-app Creator Browser, NEEDS PoC) | Parent line when nested: "inside Deep Work · 1h 05 left after this" | The user leaves the app to post. The countdown must follow them (Live Activity and Dynamic Island) and be the first thing seen on return. |
| **Wind-down** (bedtime − offset → bedtime). EXISTING v1.2: "BED IN" in the dial, countdown Live Activity | Today in the **evening state**: dial, "BED IN 0:42:18", guidance "Prepare your environment for tomorrow." | Visible | "Review tomorrow" (wake time + arming status) | Tomorrow's wake time, alarm ARMING status | Last chance to fix tomorrow. Plan must be one tap away. |
| **Lights out** (bedtime → wake) | **Calm night mode**: dimmed palette, large "Lights out" or "If you sleep now 6 h 40" (EXISTING edge case), "Place me outside your room, plug me in and go to sleep.", wake time, ARMING status | **Visible but dimmed** (lower contrast, still ≥ 4.5:1 for labels and ≥ 44 pt) | None. Optional "Done for tonight" closes the app | Emergency, arming status | A takeover at night would provoke "let me just check …". A dimmed bar keeps the system honest without inviting use. **Edits to tonight in Plan** follow the ratchet (below). |

**Edits to tonight while in wind-down or lights out** (the ratchet, §2.2 and §5):

| Change | Flexible | Committed | Locked In |
|---|---|---|---|
| Tighten: earlier bedtime, add blocked apps, raise strictness, add an alarm | Immediate | Immediate | Immediate |
| Loosen: later bedtime, later or no wake alarm, lift blocking | Immediate | Confirm sheet stating the effect, then a 60 s wait. It applies if the user is still there after the wait | Not for tonight. It applies from tomorrow; the editor says so |
| Alarm due within 60 s or ringing | Never touched (EXISTING engine rule) | Same | Same |
| Emergency | Always available (§A3) | Same | Same |

**Always reachable, in every state, including takeovers:**
1. **Emergency** (§A3): visible on every takeover and hero (0 taps to see, 1 tap to open), in Settings › Safety, and from the shield's submenu (iOS 26.4+, §4.1).
2. **Arming status:** one line on every state. It is computed only from `status(now:)`/`coverage(now:)` (RC U8), never from schedules alone. When paused it reads "Alarms paused · Resume" and links to Resume arming (EXISTING).
3. **Settings › Safety** (Emergency, Resume arming): reachable via ⚙︎ or the emergency sheet, even in Locked In and lights out.
4. **Outside our control and never blocked:** Phone, emergency calls and Emergency SOS, Control Centre, the Lock Screen's Emergency button and Medical ID (§A3.4).

**Transitions.**
- Ringing pre-empts every other state (ladder rank 1). When it ends, the app returns to whatever state now governs; usually After I'M UP → the morning hero.
- Deep links (`wakelock://ringing|home`, EXISTING) close sheets before showing a takeover.
- When a takeover ends, the user lands on Today, never in a half-dismissed sheet.

### A2. Nested commitments and intentional exceptions

**The problem.** A 4 h work commitment with a 15 min Creator window inside. If the Creator window were an ordinary sibling commitment, the ladder (§2.1) would make one of them govern *whole*. Either Creator's preset replaces Deep Work's for 15 min (Messages, YouTube and news suddenly open), or Deep Work wins and the window does nothing. Neither is what the user meant.

**The model.** An **Exception** is a *scoped delta on a parent commitment*. It inherits everything from the parent and changes only the rules it names.

```
Exception                              // NEW; stored with its parent
  id: UUID
  parent: CommitmentID                 // a window commitment (Focus, Creator, Custom); never Sleep/Wake/Desk
  name: String                         // "Creator window"
  when: Schedule                       // clock times; must lie inside the parent occurrence (validated)
  scope: everyOccurrence | days(Set<Weekday>) | oneOff(parentOccurrenceKey)
  delta: [RuleChange]
  origin: scheduled | adHoc            // adHoc = started now from Today

RuleChange
  allowAdd(selection)                  // un-shield these tokens; no effect unless the parent blocks them
  blockAdd(selection)                  // shield these as well (tightening)
  modeChange(platform, to: SocialMode) // instagram/tiktok: blocked → creator | intentional | unrestricted
```

**Child vs sibling.**

| | Child (exception) | Sibling |
|---|---|---|
| Definition | Lies inside one parent occurrence and changes named rules of that parent | Its own commitment with its own preset, side by side or overlapping |
| Rules during its window | Parent's effective set ⊕ delta | The ladder picks one governor. That governor's preset applies whole |
| Example | Creator window 11:00–11:15 inside Work 9:00–13:00 | The brief's morning: Deep Work 4:10–6:00, then Creator 6:00–6:15 (back to back, hand-off) |
| How it's created | The editor sees that the new window is fully inside a restriction commitment and defaults to "inside Deep Work". "Replace Deep Work for this time" is the secondary choice | Any window not fully inside another, or the user picks "Replace" |

**Delta semantics.** For the governing occurrence `P` with active exceptions `E…`:
- `blocked(t) = P.blocked − ∪ allowAdd(E) + ∪ blockAdd(E)`;
- `mode(platform, t)` = the mode named by an active exception, else `P`'s;
- every rule an exception doesn't name is `P`'s. That covers Messages, other apps, web domains, strictness and the end method.

The shorthand "Creator window inside Deep Work" is `modeChange(instagram → creator)` + `modeChange(tiktok → creator)`. What that means depends on the phase:
- **Phase 1, Creator Windows** (HIGH-CONFIDENCE): `allowAdd` of the Instagram and TikTok tokens the user picked under those slots. We can't verify the tokens (they're opaque), and the native apps open **normally**. Copy must say so: "Instagram and TikTok open normally for 15 min."
- **Phase 2, Creator Browser** (NEEDS PoC): native apps stay shielded, and the in-app surface opens for that platform.

**Precedence integration** (§2.1 ladder unchanged; exceptions are *not* a rung):
1. **Safety floor (rank 0) always wins.** Exceptions can't touch it, and don't need to: it is never blocked.
2. **An exception has effect only while its parent governs.** If a higher rung governs (an alarm, Sleep, or a stricter sibling), the exception is inert. It shows as "Creator window · paused by Sleep".
3. **An exception can only loosen the rules it names, and only inside its parent.** `allowAdd` on an app the parent doesn't block does nothing. The editor warns: "Deep Work doesn't block this app."
4. **A Sleep window can never be loosened by an exception.** Sleep can't be a parent of loosening exceptions; tonight's sleep is loosened only by an edit (ratchet) or Emergency. Sleep may take `blockAdd`-only exceptions. A Focus child can't reach Sleep because Sleep outranks Focus, and physically because the child only rewrites its parent's store (see Implementation).
5. **Tightening is always allowed** (`blockAdd`, ending a window early, skipping it), at once, at any strictness.

**Lifecycle rules.**

| Situation | Rule |
|---|---|
| Parent ends early (Committed early exit, Flexible end) | Children end with it, and nothing outlives the parent. Recorded: parent `exitedEarly`; child "ended with parent" (neutral) |
| Parent ended by Emergency | All restriction stores are lifted (§A3), so children are moot. Recorded: parent `overridden` |
| Child would cross the parent's end | Refused when scheduled (end clamped to the parent end). Ad hoc: clamped, "ends with Deep Work at 13:00". If the clamp leaves < 15 min, the window isn't offered (DeviceActivity's reported ~15 min minimum interval, FEASIBILITY §2.3) |
| Parent extended now (`extendNow`) | The child keeps its own times |
| Parent edited during the child | Parent edits follow §2.2: tightening now, loosening from the next occurrence. A tightening that adds an app the child `allowAdd`s: the child still allows it until the child ends (it is named, decided in advance). A parent edit that stops blocking an app makes that child rule a no-op; the editor offers to delete the child |
| Parent skipped, rest day, deleted | Children follow: skipped or suspended (neutral); on delete, children are deleted after a confirmation that lists them |
| Child skipped ("No Creator window today") | Tightening: allowed any time, immediate, neutral |
| Overlapping exceptions in one parent | The editor refuses overlapping scheduled children. An ad hoc tightening may overlap a scheduled one. Conflicts per token: `blockAdd` beats `allowAdd`. Per platform: stricter mode wins (blocked > creator > intentional > unrestricted) |
| Nesting depth | **1.** An exception can't have exceptions and can't be a parent. Nested exceptions are rejected by the model, not just by the UI |

**Strictness inheritance and the leniency budget.** A child inherits the parent's strictness for edits. Ending a child early is always one tap. Loosening is budgeted per parent occurrence, so exceptions can't hollow out a commitment:

| Parent strictness | Max exception time | Max windows | Ad hoc ("open a window now") |
|---|---|---|---|
| Flexible | 50% of the parent window | Unlimited | Yes, immediate |
| Committed | 20% (e.g. 48 min in 4 h) | 2 | Yes, within budget, after a 60 s wait |
| Locked In | 10% (e.g. 24 min in 4 h) | 1 | **No.** It must be scheduled by the evening before, when you are clear-headed ("decide once") |

Budgets are owner-adjustable defaults; the numbers above are proposals.

**Implementation (DeviceActivity / ManagedSettings).** The Screen Time pieces are **NEEDS APPLE APPROVAL** for distribution and **NEEDS PoC** for the points marked.

- **"Recompute, don't toggle."** The Day engine writes `segments.json` (next 48 h; each segment = governing occurrence + active exceptions + effective store contents) to the App Group. Every monitor callback and every app run recomputes "what should each store contain *now*?" and writes it. A missed callback is corrected by the next one or by the app (the EXISTING BlockingManager fallback pattern, AUDIT §3 #25).
- **Named store per commitment:** `ManagedSettingsStore(named: "lockin.c.<commitmentID>")`. The EXISTING `wakelock.bedtime` stays the Sleep store (migration-safe).
  - Apple combines named stores as a **union** ("the system determines the effective state", FEASIBILITY §2.2). So a store can't subtract another store's shields. An exception therefore **rewrites its parent's store** for the window (`P.blocked − allowAdd + blockAdd`) and restores it at the end. It never creates an "allow" store.
  - The union is also the guarantee: nothing a child does can loosen the Sleep store or another commitment's store.
  - Shadowed siblings' stores are emptied while they're shadowed, per §2.1. At a hand-off the incoming store is filled up to 1 min before the outgoing one is cleared, so nothing flashes open.
- **Activities.**
  - One **daily-repeating** `DeviceActivitySchedule` per distinct clock shape (`lockin.c.<id>`, `lockin.x.<exceptionID>`). The monitor checks today's plan to see whether the shape is active today, rather than registering one activity per weekday (which would exhaust the budget).
  - `intervalDidStart` of a child: write `P − allowAdd`. `intervalDidEnd`: recompute (normally restores `P`).
  - **Fail-closed by design:**
    - a missed **start** leaves the apps shielded (safe). The shield's "Open LOCK IN" path lets the app open the window;
    - a missed **end** is the risk: the apps stay open until the next callback, unlock or app run. Callbacks fire only while the device is in use (DOC), which is also the only time it matters. Device test X1 must measure this.
- **Limits.**
  - About 20 monitored activities [REPORTED] → the Day engine caps distinct shapes at **16**, keeping 4 for ad hoc windows and hand-offs. Past that, the editor refuses: "You've reached the number of scheduled windows iOS allows. Combine or remove one."
  - ≤ 50 app tokens per store.
  - Minimum interval about 15 min [REPORTED/UNVERIFIED] → minimum exception length **15 min**.
  - Monitor memory 6 MB → `segments.json` stays small and pre-computed.
  - Measure the real activity limit like L1 (proposed PoC "DA-L").
- **Ad hoc windows** start in the foreground. The app writes the store at once and registers a one-off activity for the end (≥ 15 min).
- **Shield copy** knows about children. Outside the window: "Instagram opens in your Creator window at 11:00." During the parent with no window: "You chose something more important."

**Adherence accounting** (§7 evidence classes):
- A child window is **not** an early exit. The parent is `kept` if it ran to its end with no early exit or override.
- **Protected time excludes child windows:** "Deep Work · Protected 3 h 45 · Creator window 15 min". We never count the window as protected.
- The child is its own record: `kept` (the window ran; observed) or `closedEarly` (neutral). Phase 2 can also record Creator Browser opens (observed). Publishing is never claimed unless an official API confirms it.
- Ad hoc windows are recorded as `exception · unscheduled`. They are neither kept nor missed, but the weekly report lists them ("2 unscheduled windows"). That is accountability without shame.

**UI language.**
- "Creator window · inside Deep Work".
- Plan: shown as a notch on the parent's bar, indented under it.
- Editor footer: "Deep Work's other blocks stay on. Only Instagram and TikTok change, for 15 min."
- Live Activity: "DEEP WORK · 01:24:36 · Creator window 11:00", then "CREATOR WINDOW · 0:14:12 · back to Deep Work 11:15".
- Never "break", "cheat day" or "reward".

**Worked examples.**

| # | Case | Setup | What happens | Recorded as |
|---|---|---|---|---|
| 1 | Basic nested window | Work 9:00–13:00 (Committed, DEEP WORK). Creator window 11:00–11:15 | 11:00: the Work store is rewritten without the IG/TikTok tokens; Messages, YouTube and news stay as Work set them. 11:15: restored. Live Activity hands back to Work | Work kept · Protected 3 h 45. Window kept |
| 2 | Brief's morning (siblings, not nested) | Deep Work 4:10–6:00, then Creator 6:00–6:15, both standalone | A hand-off at 6:00: the Creator store is filled at 5:59, the Deep Work store cleared at 6:00. Creator's own preset governs whole | Two separate records |
| 3 | Midnight crossing | "Late build" Focus 21:00–00:30 (start day Mon). Window 23:50–00:10 | The child belongs to the parent occurrence (Mon), not to the clock day. It crosses midnight inside the parent: valid | Mon: Late build kept; window kept |
| 4 | DST spring forward | Focus 01:00–04:00 on the change night; window at 02:30 | 02:30 doesn't exist. As in the EXISTING Planner rule, it moves to the first valid time, 03:00–03:15. The parent is 2 real hours long. NEEDS PoC: how DeviceActivity date components behave in the gap | Protected time counts real minutes |
| 5 | DST fall back | The same night in autumn, window at 01:30 | The repeated time uses its first occurrence (EXISTING Planner rule). The window runs once | — |
| 6 | Travel mid-commitment | Work 9:00–13:00 with a window 11:00–11:15, in Sydney. At 10:00 the zone changes to Perth (−3 h in December; 10:00 becomes 07:00 local) | The running occurrence keeps its **absolute** end (10:00 Perth), and its child keeps its absolute times (08:00–08:15 Perth). Future occurrences float to local 9:00. The app, when it runs, rewrites the schedules; until then the "Time zone changed: open to re-arm" warning applies (like alarm U5). NEEDS PoC: DeviceActivity zone behaviour without the app | Normal |
| 7 | Skip today | (a) Skip Work today. (b) Skip only the window | (a) The parent and its child are skipped; neutral; within the skip allowance. (b) Tightening: immediate at any strictness | (a) skipped. (b) Window skipped (neutral) |
| 8 | Missed Desk Lock before focus | Desk 4:10 (Mac proof) missed: the sequence ran out. Deep Work 4:10–6:00 with a window 5:30–5:45 | Deep Work's restrictions still start at 4:10 (fail-closed: they don't depend on arrival), and its window works as planned. If Deep Work was set to "start on arrival", it is `missed`, but **its shields still apply** | Desk missed. Deep Work kept or missed per its start setting |
| 9 | Parent ends early during the window | Committed Work. At 11:05, hold 3 s + "Plans changed" | All Work rules end. The window ends with it; no restriction is left | Work exitedEarly. Window ended with parent |
| 10 | Window would overlap Sleep | Evening study 20:00–22:30. Bedtime 21:30. User adds a Creator window 21:45 | Refused when saved: "Your sleep window starts at 21:30. A Creator window can't open inside it." Sleep outranks Study, so the window would be inert anyway | — |
| 11 | Overlapping exceptions | Scheduled window 11:00–11:15 (IG allow). Ad hoc tightening 11:10–11:40 (block Messages) | 11:10–11:15: IG open, Messages blocked. 11:15–11:40: Work + Messages blocked | Window kept. Tightening noted |
| 12 | Ad hoc near the parent's end | Committed Work ends 13:00. At 12:50 the user asks for a window | 10 min left < 15 min minimum: not offered. Copy: "Deep Work ends at 13:00." | — |
| 13 | Locked In, ad hoc | Locked In Work, no scheduled window | No ad hoc window. Only Emergency (§A3) | Override if used |
| 14 | Parent edited during the window | At 11:05 the user adds TikTok to Work's blocked list (tightening, now). The window allows TikTok | TikTok stays open until 11:15, because it is named by the window; then blocked | — |

### A3. Emergency access: one path, safe and simple

**The finding to fix** (AUDIT headline 5, §9.1). Today there are four holds:
- Hold to end · I'M UP: 5 s (v1.2);
- Emergency disarm: **3 s**, red, behind the gear;
- Desk override: 5 s;
- Blocking emergency unlock: **3 s**.

So the emergency path is *quicker* than the honest path for ending a morning. In a real emergency it must stay easy, but it must never be the convenient way out of a commitment.

**The rule.** Emergency takes **at least as long** as the honest path and carries a consequence the honest path doesn't. It never asks for more than **2 taps and a 3 s hold**, no typing, no waiting period, and it is never gated by strictness, payment or network.

**A3.1 One component, used everywhere**

1. **Entry (0 taps to see, 1 tap to open).** An "Emergency" text button sits on every takeover and every active hero, in Settings › Safety (EXISTING location), and in the shield submenu (iOS 26.4+; it opens the app, see FEASIBILITY POC-S3).
2. **Confirm sheet.** It states the consequence in one plain paragraph for the current state, and always adds: "Phone and emergency calls always work. You don't need this to call for help."
3. **Hold 3 s** on a red (critical-tone) button inside the sheet.
   - The total (tap + read + 3 s) is ≥ the honest 5 s hold, which itself happens only after walking to the phone.
   - VoiceOver: the hold is replaced by a named action plus a system confirmation alert (the EXISTING pattern).
4. **Result screen** with the recovery action first ("Resume arming", "Restrictions back at 6:00 AM").
5. **Recorded as `overridden`** (EXISTING outcome; observed evidence). It appears in the weekly report as "Emergency · Tue 4:03". It breaks the streak (EXISTING rule; owner may revisit). No shaming copy: "Recorded as an emergency."

One component (`Hold`, critical tone) and one name ("Emergency") everywhere. The internal API names stay as they are.

**A3.2 What it does in each state**

| State | Sheet text (summary) | Action | Engine / API |
|---|---|---|---|
| Ringing wake | "Stops this alarm now and **pauses all WakeLock alarms** until you tap Resume. Tomorrow will not ring unless you resume." | Stop all alarms | EXISTING `emergencyDisarm()` (two sweeps, ledger fallback, override record) → `resumeArming()` |
| Desk Lock ringing | "Ends this Desk Lock session. Your other alarms stay armed." Secondary: "Stop all alarms" | End this session | EXISTING Desk override (now 3 s inside the sheet instead of a bare 5 s hold) |
| Focus / Creator / Lights out (restrictions) | "Lifts all LOCK IN app restrictions until 6:00 AM, when Deep Work ends. Alarms are not affected." | Lift restrictions | Generalises the EXISTING blocking emergency unlock (lifts until wake, override). Lifts every LOCK IN store, children included, until the current governing occurrence ends |
| Nothing active | "Pause all alarms" (rarely needed) | Pause | `emergencyDisarm()` |

**Why the consequence matters.**
- Ringing: "pauses all alarms" makes disarming a costly substitute for I'M UP, because you must remember Resume. The paused state is shown on every surface, so it can't be forgotten silently.
- Proposed (needs owner approval, engine-adjacent): an evening notification "WakeLock is paused. Tomorrow's alarm won't ring." The EXISTING engine removes the not-armed reminder on disarm.

**A3.3 Changes from today**

| Path | Today | Proposed |
|---|---|---|
| Hold to end · I'M UP (honest) | 5 s (v1.2); slide (RC) | Unchanged, 5 s |
| Emergency disarm | 3 s bare hold behind ⚙︎ | Tap "Emergency" → sheet → 3 s hold. Visible on the ringing screen, so you don't hunt behind the gear |
| Desk override | 5 s bare hold | The same sheet + 3 s (scoped to the session) |
| Blocking emergency unlock | 3 s `LongPressGesture` in Settings | The same sheet + 3 s |
| Committed early exit (not an emergency) | — | Hold 3 s + reason chip (§5) |
| App Shortcut / Control "Emergency stop" | Not built (RC "not done") | PROPOSED: an App Intent with `requestConfirmation`, for Siri/accessibility. NEEDS PoC (AlarmKit stop from an intent) |

This replaces "hold 5 s + confirm" (§9.1, NAVIGATION rule 2). The sheet supplies the deliberation, so a 5 s hold on top of it only slows down a real emergency.

**A3.4 What Apple guarantees, and what it doesn't**

| Fact | Evidence | Product consequence |
|---|---|---|
| The Phone app can't be shielded: it isn't in the picker, and blocking by bundle ID failed | FEASIBILITY §2.2 [REPORTED] | Copy: "Phone and emergency calls always work." Never "blocks everything" |
| Emergency SOS (side button + volume), the Lock Screen Emergency call and Medical ID are system features. No public API controls them | Absence of any API [UNVERIFIED as a documented guarantee] | We never attempt it. Don't claim Apple "guarantees" this beyond what's documented |
| Apps on the user's Screen Time Always Allowed list (Messages, FaceTime, Maps by default) can't be shielded unless the user removes them there | FEASIBILITY §2.2 [REPORTED] | The essentials story relies on this. Presets say "unless allowed in Screen Time" |
| Our own app is exempt from shields | [DTS] | The Emergency sheet is always reachable |
| A physical button press dismisses all currently alerting alarms. The next pulse comes ≤ 5 s later | AlarmKit FAQ Q8 [DOC] | The side button is an escape for *one* pulse, not the morning. Don't hide it |
| The user can always revoke Screen Time access, turn off Alarms for WakeLock, or delete the app (individual authorisation removes the anti-deletion restriction) | [DOC] | Locked In is friction and accountability, never "impossible" (§5, FEASIBILITY §10) |
| The Settings app: unknown whether it's blockable | [UNVERIFIED] | Never attempt it |
| A phone call during a ringing sequence: unknown how pulses present over a call | No source | Device test (DEVICE_TEST_CHECKLIST E-series). Never test with a real emergency number |
