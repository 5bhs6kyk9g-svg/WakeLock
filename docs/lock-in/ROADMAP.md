# LOCK IN: feasibility master table and phased roadmap (deliverable 10)

Date: 4 Dec 2026. **Docs only.** No code, branch or Figma node was changed to write this. The repo (`/home/user/wakelock`) was read with `git show origin/<branch>:…` only.

Inputs: BRIEF.md (with Addenda 1 and 2), AUDIT.md, FEASIBILITY.md, ARCHITECTURE.md (with its Addendum), NAVIGATION.md (with its Addendum), COMPETITORS.md, DEVICE_TEST_CHECKLIST.md, and `origin/feature/subscriptions:docs/SUBSCRIPTIONS.md`. Where this document says "§", it points to a section in one of those files.

---

## 0. The position in five lines

1. **Nothing has shipped, and the two most advanced branches have never been compiled.** `design/signature` (RC) and `feature/v1.2-on-rc` were written without a Swift toolchain (AUDIT headline 1). The only proven code is the v1.0 silent AlarmKit chain. Everything in LOCK IN sits on top of a product that does not yet exist in the App Store.
2. **So the first release is the alarm and sleep product that is already written.** It ships with subscriptions and no dependency on Apple's Family Controls approval, Meta, TikTok, a server, a Watch app or a new navigation model.
3. **The binding external constraint is the Family Controls distribution entitlement.** Every blocking, shield, Focus-enforcement and Creator Window feature waits on it. It has no SLA, so **request it this week** and design every phase so a delay changes the *contents* of a release, never its *date*.
4. **Creator Mode ships as Creator Windows (timed native unblock).** The Creator Browser (WKWebView) stays a proof of concept behind legal review. Official Instagram and TikTok APIs need a backend and two third-party reviews, and they conflict with the no-server principle. They are not on the roadmap.
5. **Scope discipline is the main risk.** The vision lists about 30 major features (79 rows once split by class in §1). A solo-scale team can ship roughly one meaningful release every 6–8 weeks. Every phase below has an explicit "out" list, and nothing moves forward because it is exciting; it moves forward because the previous phase's exit criteria are met.

---

## 1. Feature feasibility master table

### 1.1 Classification rules

Each feature has **exactly one** class (the brief's seven). When a feature has parts in different classes, it is split into rows.

| Class | Meaning here |
|---|---|
| **Already implemented** | Code exists on a branch. The **Test** column says whether it was device-verified (T), unit-tested only (U), or never compiled (NC). |
| **Partially implemented** | Some of it exists; the rest is design or logic only. |
| **High-confidence implementation** | Not built. It uses public APIs we understand, with no approval or unknown in the way. |
| **Requires technical proof of concept** | Not built. At least one behaviour is undocumented or contested and must be measured on a device first. |
| **Requires external entitlement or platform approval** | Cannot ship without Apple, Meta or TikTok saying yes, even if the code is simple. |
| **Not currently feasible** | No public API, or the platform forbids it. Don't design for it. |
| **Future exploration** | Feasible in principle, but cost, review risk or a standing principle (no server, no accounts) keeps it off the committed roadmap. |

**Effort** is for one experienced iOS engineer, including tests, not including App Review time: **S** ≤ 1 week · **M** 1–3 weeks · **L** 3–6 weeks · **XL** > 6 weeks or open-ended maintenance. Figures are rough and assume the code compiles; the v1.2 branch adds unknown compile-fix time (DEVICE_TEST_CHECKLIST B2).

**Risk** is delivery plus product risk: **Low / Med / High**.

**Branch codes:** v1.0 = `release/v1.0-overnight-pass` · RC = `design/signature` · v1.2 = `feature/v1.2-on-rc` · subs = `feature/subscriptions`.

### 1.2 Wake Lock and existing safeguards

| Feature | Class | Test | Evidence | Dependency | Effort | Risk | Phase |
|---|---|---|---|---|---|---|---|
| Silent wrist alarm (AlarmKit `.fixed` pulses every 5 s, `silence.caf`, silent-file gate) | Already implemented | T (v1.0 T1/T4/T4b/T9b); NC on RC/v1.2 | AUDIT §2 #1; FEASIBILITY §4 | B1 compile; L1 (real pending-alarm limit unknown, 720 cap is a guess) | S (re-verify) | Med: compile; L1 | 0–1 |
| Watch delivery = system mirroring of iPhone alarms | Already implemented (system behaviour, no watchOS code) | T partial (T2 partial, T3 pass) | AUDIT §2 #2 | User's mirroring setting; L2 (mirroring at 720 pulses) | — | Med: cannot detect Watch | 1 |
| Phone dismissal (I'M UP; v1.2 Hold to end 5 s; RC slide to wake) | Already implemented | T (prototype I'M UP); NC (hold, slide) | AUDIT §2 #7, #10 | D2/D3 device tests | S | Low | 1 |
| Scheduling (once/daily/weekdays/weekends/custom; DST, time zone, midnight) | Already implemented | U (Sydney/US DST tests); device D2/D11 pending | AUDIT §2 #4 | — | S | Low | 1 |
| Duration/interval 5–90 min, arm-ahead 1–3, alarm budget, learned iOS limit | Already implemented | U | AUDIT §2 #5, #17; §3 #3–5 | L1 probe | S | Med: 720 cap unverified | 1 |
| Reliability safeguards (rolling horizon, BGAppRefresh, not-armed reminder, truthful "Armed", permission-revocation detection, ledger/reconciler, race guards, before-first-unlock guard, migration) | Already implemented | U; not-armed reminder has **no** test (RG15) | AUDIT §3 #1–24 | N1–N13 overnight tests; BG3/BG4 | S (testing) | Med | 0–1 |
| Emergency disarm + Resume arming | Already implemented | U (rules); D7/T7 device pending | AUDIT §2 #11 | D8, E1–E3 | S | Low | 1 |
| **Hold inversion fix** (emergency 3 s is quicker than honest 5 s end) | Partially implemented (four inconsistent holds exist) | NC | AUDIT headline 5; ARCHITECTURE §9.1, A3 | Owner decision D-11 | S (confirm alert) / M (unified sheet) | Low | 0 (alert) / 2 (sheet) |
| Audible escalation (opt-in, 2/5/10/15 min) | Already implemented | NC (C2/C5 pending; one iOS 26.5 report of bundled CAF ignored) | AUDIT §2 #9 | C2/C5, ring/silent switch test | S | Med | 1 if C2/C5 pass, else hidden |
| Desk Lock dismissal (TOTP/QR code, signed LAN presence; DeskMac menu bar app) | Already implemented | Protocol T on Mac; iPhone NC (DL1–DL20 pending) | AUDIT §2 #6, #8; FEASIBILITY §5 | DeskMac distribution (Developer ID notarised or Mac App Store) as a **separate product to review** | M (distribution + tests) | Med: Local Network prompt, Bonjour never advertised in testing | 1 dark → 3 |
| Work Lock (`kind = .work`, "I'M HERE") | Already implemented | NC | AUDIT §2 "also present" | DL16/DL17 | S | Med | 3 (becomes Desk commitment) |
| Readiness check, test alarm, Diagnostics log | Already implemented | NC (RC/v1.2) | AUDIT §2, §4 | — | S | Low | 1 |
| Device tests screen out of release builds | Partially implemented (limit probe is `#if DEBUG`; the rest is not) | NC | AUDIT headline 6; DEVICE_TEST B6 | — | S | **Med: App Review / user confusion** | **0** |
| Emergency-disarm App Shortcut / Control | High-confidence implementation (AlarmKit stop from an intent needs a check) | — | ARCHITECTURE A3.3 | App Intents | S | Low | 2 |
| Separate audible backup alarm / recurring backstop | Not currently feasible as designed (recurring AlarmKit alarm can't skip one day; explicitly rejected) | — | AUDIT headline 2; RELIABILITY_AUDIT_RC §4 | — | — | — | Never |
| Detect Watch presence or verify wrist delivery | Not currently feasible | — | AUDIT headline 3; BRIEF Addendum 2 | — | — | — | Never claim |

### 1.3 Sleep Lock

| Feature | Class | Test | Evidence | Dependency | Effort | Risk | Phase |
|---|---|---|---|---|---|---|---|
| Sleep schedule, target (6–10 h), recommended bedtime | Already implemented | NC (v1.2) | AUDIT §2 #12 | S1–S4 | S | Low | 1 |
| Interactive sleep dial (Home moon drag; editor both handles, Reset) | Already implemented | NC (restored 3 Dec) | AUDIT §2 #16 | S2; visual pass RG19 | S | Med: never rendered | 1 |
| Wind-down reminders | Already implemented (two inconsistent option sets) | NC | AUDIT §2 #13; ARCHITECTURE §9.7 | Pick one set (D-13) | S | Low | 1 |
| Bedtime countdown Live Activity (Lock Screen + Dynamic Island) | Partially implemented: LA exists; iOS 26 scheduled start unverified (H4), stale-countdown issue (H3), 8 h cap | NC | AUDIT §2 #14; FEASIBILITY §6 | LA2–LA9 | S | Med | 1 (fallback: start from notification tap) |
| Lights-out guidance ("Place me outside your room, plug me in and go to sleep." + wake time + arming status) | Partially implemented: v1.2 has a "Bedtime · Lights out" state; owner copy and the arming line are not wired | NC | DEVICE_TEST §1; GUIDANCE §5.4; BRIEF Addendum 2 | Arming line must come from `status(now:)` only (RC U8) | S (copy) | Low | 1 (copy-only) |
| Health bedtime verification (read-only `sleepAnalysis`) | Already implemented | NC | AUDIT §2 "also present" | HealthKit capability; S5 | S | Low | 1 |
| Bedtime app blocking (one selection, `wakelock.bedtime` store, monitor extension, default shield) | Requires external entitlement or platform approval (code exists, bedtime-only) | NC (compiled only on `feature/commitments`) | AUDIT headline 4; FEASIBILITY §2.7 | **Family Controls distribution** for app + monitor; BL1–BL11 | S (to enable) | Med: DeviceActivity misfires reported | 1.1 point release when granted |
| Progressive wind-down restriction ("apps progressively unavailable") | Requires external entitlement or platform approval (plus multi-store design) | — | BRIEF "Central concept"; ARCHITECTURE §4.1 | Entitlement; multi-store hand-off PoC (P-7) | M | Med | 2b |
| Sleep Focus control | Not currently feasible (no API; guidance copy only) | — | AUDIT §2 "also present" | — | — | — | Never |
| "Live Activity all night" (> 8 h) | Not currently feasible (8 h active + 4 h Lock Screen) | — | FEASIBILITY §6 | — | — | — | Never claim |

### 1.4 Desk Lock and Mac

| Feature | Class | Test | Evidence | Dependency | Effort | Risk | Phase |
|---|---|---|---|---|---|---|---|
| Desk Lock productised (Desk as a Commitment, chain "arrived → Deep Work starts", missed handling, attendance in Progress) | High-confidence implementation | — | ARCHITECTURE §4.2, A2 example 8 | Commitment model (Phase 2a); DL tests | M (2–3 wk) | Med | 3 |
| Mac menu bar (pairing, code window, presence) | Already implemented | Built and run on owner's Mac | AUDIT §2 #8 | Distribution | — | Med | 1 dark → 3 |
| Mac menu bar: today's timeline, active countdown, next commitment | Partially implemented (menu bar app and signed LAN channel exist; timeline payload does not) | — | FEASIBILITY §5; ARCHITECTURE §4.3 | Day engine; LAN channel extension | M (2 wk) | Low | 3 |
| Mac distraction blocking via Screen Time APIs | Not currently feasible (FamilyControls is iOS-only; Catalyst auth fails) | — | FEASIBILITY §5 [DTS] | Apple | — | — | Never (via Screen Time) |
| Mac blocking via Network Extension content filter (system extension) | Future exploration | — | FEASIBILITY §5; TN3134 | New Mac app, user approval in System Settings, review | XL | High: easy to disable, review | 4+ |
| Mac app-launch watcher (`NSWorkspace` hide/terminate) | Future exploration (soft, easily bypassed) | — | FEASIBILITY §5 | Sandbox limits | M | Med | 4+ |

### 1.5 Focus Lock, strictness, shields, exceptions

| Feature | Class | Test | Evidence | Dependency | Effort | Risk | Phase |
|---|---|---|---|---|---|---|---|
| Focus Lock scheduling, editor, reminders, completion confirmation, active hero on Today | High-confidence implementation | — | ARCHITECTURE §1, §2; NAVIGATION C | Commitment model; Figma approval | M (2–3 wk) | Low | 2b |
| Focus Lock **enforcement** (per-commitment shields via DeviceActivity + named ManagedSettings stores) | Requires external entitlement or platform approval | — | ARCHITECTURE §4.1; FEASIBILITY §2.2–2.3 | Entitlement (app + monitor + shield extensions); ~20 activity limit (P-6) | L (3–5 wk, restriction executor) | Med: misfires, 50-token cap | 2b |
| Focus templates / presets (DEEP WORK, CREATOR, SLEEP) | High-confidence implementation | — | ARCHITECTURE §1.3 | Picker once per preset; tokens opaque | S | Low | 2b |
| Strictness levels (Flexible / Committed / Locked In) as in-app friction | High-confidence implementation | — | ARCHITECTURE §5; FEASIBILITY §0.2 | Commitment model | M (2 wk) | Med: must never be marketed as unbreakable | 2b |
| Prevent revocation or deletion under individual authorisation (`denyAppRemoval`) | Not currently feasible (Apple docs: individual auth removes the anti-deletion restriction) | — | FEASIBILITY §2.1 [DOC] | — | — | — | Never claim |
| Nested exceptions (Creator window inside Deep Work as a scoped delta; leniency budget) | Requires technical proof of concept (store-rewrite timing, missed-end behaviour, ~15 min minimum interval, activity budget) | — | ARCHITECTURE A2 | P-6, P-7, P-8 | M–L (2–4 wk) | Med | 2b (only if PoCs pass; else siblings only) |
| Ratchet edits / skip / rest day | High-confidence implementation; **skip of a Wake occurrence needs one additive engine API** | — | ARCHITECTURE §2.2, §3.2 | Owner decision D-14 | M | Med: engine-adjacent | 2a |
| Branded shield (`ShieldConfiguration`: icon, title, subtitle, colours, 2 buttons) | Requires external entitlement or platform approval (API is high-confidence; each extension bundle ID needs distribution approval) | — | FEASIBILITY §2.4, §2.7 | Entitlement for the shield extensions | S–M | Low | 2b |
| Shield submenu (≤ 3 items, e.g. "Emergency access") | High-confidence implementation (iOS 26.4+) | — | FEASIBILITY §2.4 | Shield action extension; fallback below 26.4 | S | Low | 2b |
| Shield button opens LOCK IN (`.openParentalControlsApp`) | Requires technical proof of concept (iOS 26.5; may be `.child`-only) | — | FEASIBILITY §2.4, POC S3 | P-3 | S | Med | 2b if P-3 passes |
| Shield "5 more minutes" temporary unlock | Requires technical proof of concept (extension writes unlock, `.defer`, 6 MB cap) | — | FEASIBILITY POC S7 | P-5 | S | Med | 2b if P-5 passes |
| Safari web-domain blocking for chosen sites | Requires external entitlement or platform approval (mechanism high-confidence) | — | FEASIBILITY §2.6 | Entitlement; ≤ 50 domains | S | Low | 2b |
| Blocking in Chrome/Firefox/other in-app browsers | Requires technical proof of concept | — | FEASIBILITY POC S2 | P-2; fallback = shield the browser apps | S | Med | 2b |
| Shortcuts-automation intercept (One Sec style intention prompt) | High-confidence implementation (as a nudge, not a block) | — | FEASIBILITY §2.8 | User builds one automation per app | S | Low | Fallback only if entitlement is refused |
| Unified Emergency (tap → consequence sheet → 3 s hold → recovery screen; logged override) | Partially implemented (four holds exist) | NC | ARCHITECTURE A3 | Figma approval | M | Low | 2a |
| Blocking Phone, emergency calls, Settings | Not currently feasible (and not wanted) | — | FEASIBILITY §2.2 | — | — | — | Never |

### 1.6 Creator Mode

| Feature | Class | Test | Evidence | Dependency | Effort | Risk | Phase |
|---|---|---|---|---|---|---|---|
| **Creator Windows** (scheduled, time-boxed unshield of the user-picked native Instagram/TikTok apps; countdown LA; "post, then leave" end reminder) | Requires external entitlement or platform approval (mechanism high-confidence, Apple APIs only) | — | FEASIBILITY §0.6, §8 phase 1; COMPETITORS §1.4 (SocialLite's own "Post Mode" is a native unlock) | Entitlement; tokens are opaque so we can't verify the user picked IG/TikTok | M (1–2 wk on top of the restriction executor) | Low | 2b |
| Creator Browser (instagram.com / tiktok.com in WKWebView; route allowlist; Publish · Inbox · Profile; no scripts on auth pages) | Requires technical proof of concept (plus legal review) | — | FEASIBILITY §3, POCs CB-1…CB-6, S1 | P-1, CB-1…CB-6, legal review of Instagram/TikTok terms, App Review 5.2.2 | XL (6–10 wk + ~0.5 wk/month maintenance as sites change) | **High, uninsurable** (ToS "modify" clause; Meta enforcement precedent; login checkpoints; SSO blocked in WKWebView) | 4 beta, flagged |
| Instagram official publishing API | Requires external entitlement or platform approval (professional accounts only; Meta App Review + Business Verification; images at a public URL) | — | FEASIBILITY §3.6 [DOC*] | **Backend** (contradicts no-server principle) | XL | High | Not scheduled |
| TikTok Content Posting API | Requires external entitlement or platform approval (audit; unaudited = private-only, ≤ 5 users/day; `client_secret` server-side) | — | FEASIBILITY §3.6 [DOC*] | Backend; TikTok audit | XL | High | Not scheduled |
| Instagram DMs as a personal inbox via API | Not currently feasible (business messaging, 24 h window) | — | FEASIBILITY §3.6 | — | — | — | Never |
| TikTok comments/DM API for creators | Not currently feasible (no public API found) | — | FEASIBILITY §1 Creator table | — | — | — | Never |
| Hide Explore/Reels/For You "everywhere, guaranteed" | Not currently feasible (route guards can leak; SPA changes) | — | FEASIBILITY §3.4, §10.8 | — | — | — | Never claim |

### 1.7 System model, navigation, progress, guidance

| Feature | Class | Test | Evidence | Dependency | Effort | Risk | Phase |
|---|---|---|---|---|---|---|---|
| Unified Commitment model + one-way AlarmAdapter + migration (keys unchanged) | High-confidence implementation | — | ARCHITECTURE §1, §3; owner-approved (BRIEF Addendum 2) | Alarm engine sealed; U4-style upgrade test | L (3–4 wk) | **Med-High: the migration is the biggest risk to alarm reliability** | 2a |
| Day engine (pure resolver: expand, exceptions, precedence ladder, plans, NowState) | High-confidence implementation | — | ARCHITECTURE §2 | Unit tests incl. DST/travel | M–L (2–4 wk) | Med | 2a |
| Today / Plan / Progress navigation (Lock as contextual action; per-state takeover policy) | High-confidence implementation | — | NAVIGATION C + Addendum; owner-approved | Figma approval of the strongest home concept | L (4–6 wk) | Med: rebuilds every screen | 2a |
| Performance/adherence with evidence taxonomy (observed / user-confirmed / scheduled) | Partially implemented (`Adherence`, `AttendanceRecord`, `BedtimeVerifier`, three separate streaks exist; taxonomy and one record are proposed) | NC | AUDIT §2 #22; ARCHITECTURE §7, §9.4 | Owner re-decision on streaks (D-12) | M (2–3 wk) basic in 2a; L for weekly/monthly reports in 3 | Med: never label scheduled as actual | 2a basic / 3 full |
| Evening review moment ("Did your actions reflect your ambitions?") | High-confidence implementation | — | GUIDANCE §5.15 | Notification budget (GUIDANCE §6) | S | Low | 3 |
| Screen Time usage figures inside our metrics | Not currently feasible (DeviceActivityReport data can't leave its extension; DPLA 3.3.3) | — | FEASIBILITY §1 compliance, §7 | — | — | — | Never |
| Daily philosophy (optional, toggle; PD translations only) | High-confidence implementation | — | PHILOSOPHY.md (library and licensing rule ready) | Today surface | S (≤ 1 wk) | Low (misattribution, handled by PHILOSOPHY §5) | 2a |
| Contextual guidance system (owner lines across Today, LAs, shields, transitions) | High-confidence implementation (copy system exists in GUIDANCE.md; surfaces partly exist) | — | GUIDANCE.md; BRIEF Addendum 2 | Each line ships with the surface it lives on | S per surface | Low | 1 (existing surfaces, copy-only) → 2 |
| Onboarding (existing 9 pages: welcome → alarms → notifications → Watch → first alarm → test) | Already implemented | NC | AUDIT §2 #21 | — | — | Low | 1 (+ paywall step) |
| Onboarding v3 (philosophy, goals quiz, generated editable schedule, alarm-only fast path, paywall) | High-confidence implementation | — | AUDIT §2 #21 (Figma 09 W-01…W-30 designed, not built); BRIEF "Onboarding" | Commitment model; Figma approval | L (3–4 wk) | Med: long funnels lose users | 2a |
| Subscriptions (StoreKit 2 layer, AccessGate, exit offer, trial reminder, disclosure copy, tests) | Partially implemented (code + tests, `isEnabled = false`, **no paywall UI**, built on the RC not v1.2, nothing in App Store Connect) | NC | AUDIT §2 #20; SUBSCRIPTIONS §6–§9 | Merge onto ship candidate; paywall Figma approval; ASC products, Paid Apps Agreement, **Small Business Program** | M (2–3 wk) | Med: 3.1.2(a), 2.3.1 | **1** |
| iCloud key-value sync of commitments/presets (config only) | Future exploration (high-confidence API; not needed for single-device users) | — | FEASIBILITY §5; ARCHITECTURE §6 | iCloud KVS entitlement | M | Low | 4 |
| CloudKit private-database sync | Future exploration (container is permanent once created) | — | FEASIBILITY §5 [REPO] | Owner decision D-17 | L (3–4 wk) | Med | 4 |
| Sync of Screen Time selections/usage across devices | Not currently feasible (tokens device-scoped; DPLA) | — | FEASIBILITY §5 | — | — | — | Never |

### 1.8 System surfaces and Watch

| Feature | Class | Test | Evidence | Dependency | Effort | Risk | Phase |
|---|---|---|---|---|---|---|---|
| Alarm Live Activity (AlarmKit presentation; tap → ringing Home) | Already implemented | NC; `.widgetURL` on AlarmKit alert unknown (H1) | AUDIT §2 #15 | LA1, D7 | S | Med | 1 |
| Dynamic Island | Partially implemented (alarm + bedtime LAs present; no focus/Creator countdown) | NC | AUDIT §2 #14–15 | — | — | Low | 1 → 2b |
| Active-commitment Live Activity ("LOCKED IN · DEEP WORK · 01:24:36 · Next: Creator 6:00") | High-confidence implementation when started in the foreground; scheduled start for segments beginning while the app is closed needs P-9 | — | ARCHITECTURE §4.3; FEASIBILITY §6 | ActivityKit; no push (no server) | M (1–2 wk) | Med: 8 h cap | 2b |
| Home Screen widgets (now/next, bedtime countdown, next wake, adherence, quick focus, compact dial) | High-confidence implementation | — | ARCHITECTURE §4.3 (none exist; `WidgetBundle` holds only the two LAs) | App Group state; Day engine | M (2 wk) | Low | 2b |
| Lock Screen widgets (next commitment, countdown, bedtime, alarm armed) | High-confidence implementation | — | As above | Arming status from `status(now:)` only | S | Low | 2b |
| Control Center control ("Start Deep Work") | High-confidence implementation for "open app / start LA"; writing ManagedSettings from the intent with the app closed needs P-10 | — | FEASIBILITY §6, POC W1 | iOS 18+ ControlWidget | S | Low | 2b |
| Watch complications / Smart Stack widgets (status display) | Future exploration (high-confidence API, but a new watchOS target for display only) | — | FEASIBILITY §6 | watchOS widget target; WatchConnectivity or App Group | M | Low | 4 |
| Watch app (alarm status, next commitment, focus status) | Future exploration | — | AUDIT headline 3 (no watchOS target anywhere) | New target | L (3–5 wk) | Med | 4 |
| Native Watch alarm (`WKExtendedRuntimeSession` smart alarm) | Requires technical proof of concept, and it must **never** replace the proven iPhone chain | — | ARCHITECTURE §4.3 | — | L | High | 4 at earliest |
| Watch blocking control | Not currently feasible (no Screen Time APIs on watchOS, unverified but assumed) | — | FEASIBILITY §6 | — | — | — | Never |

### 1.9 Tally

| Class | Count (rows) | What it tells us |
|---|---|---|
| Already implemented | 18 | Enough for a complete, differentiated 1.0, once it compiles and passes device tests |
| Partially implemented | 9 | Mostly "finish and verify", not "invent" |
| High-confidence implementation | 19 | The LOCK IN system is buildable with Apple APIs; it is a staffing question |
| Requires technical proof of concept | 6 | All are cheap device experiments; run them in parallel now |
| Requires external entitlement or platform approval | 8 | **One Apple request unlocks most of them.** Meta/TikTok rows stay unscheduled |
| Not currently feasible | 13 | Mostly claims to avoid, not features to lose |
| Future exploration | 6 | Phase 4 or later, each needs a separate go/no-go |

---

## 2. Phased roadmap

### 2.1 Overview

| Phase | Name | Ships | Target length | Gated by | External dependency allowed to block it? |
|---|---|---|---|---|---|
| **0** | Prove it builds | Nothing to the public; a verified build on the owner's phone | 1–2 weeks | Device release gate | No |
| **1** | **WakeLock 1.0** | Wake Lock + Sleep (schedule, dial, wind-down, countdown, lights-out guidance) + subscriptions + existing onboarding with paywall | 3–5 weeks after Phase 0 | App Review | **No.** Blocking and Desk Lock ship dark if not ready |
| 1.1 | Point release | Bedtime blocking (existing code) and/or Desk Lock, each only if its own gate passes | When ready | Entitlement; DL tests | Yes, but only for that point release |
| **2a** | **Lock In 1.5 "Structure"** | Commitment model + Day engine + Today/Plan/Progress + unified Emergency + onboarding v3 + daily philosophy + basic one-record progress | 6–8 weeks | Figma approval; migration gate | No |
| **2b** | **Lock In 1.6 "Focus"** | Focus Lock + presets + strictness + branded shields + Creator Windows + active LA + widgets + Lock Screen widgets + Control | 6–8 weeks | **Entitlement granted** | Yes. If refused, 2b ships as reminders-and-LA only (see kill criteria) |
| **3** | Lock In 2.0 "Desk & Report" | Desk Lock productised (chain into Focus) + Mac menu bar timeline + weekly/monthly performance reports + evening review | 6–8 weeks | Phase 2 retention data | No |
| **4** | Exploration track | Creator Browser beta (flagged), Watch app/complications, Mac blocking, iCloud sync | Each item separately | Each item's own go/no-go | Yes, by design |

The owner's proposed shape is kept, with two changes:
1. **Phase 2 is split into 2a and 2b.** The Commitment migration is the single riskiest change to alarm reliability since v1.0. It must ship and soak alone, with no new enforcement on top, so that if mornings break we know why. 2b is also the release that depends on Apple's entitlement, and 2a must not wait for it.
2. **Desk Lock is "dark in 1.0, productised in 3", not "absent until 3".** The code exists and must not be removed; it ships in 1.x only behind its own gate (DL tests plus a notarised DeskMac). It is not a launch message because it needs a Mac, a second app and a second review.

### 2.2 Phase 0: prove it builds (now, 1–2 weeks)

**Scope**
1. **Record what's on the owner's phone** before installing anything (DEVICE_TEST U0). The audit could not establish it.
2. **Compile both candidates** (B1/B2): RC first, then v1.2. Compile fixes only, no behaviour change, each listed with file:line.
3. **Run the device release gate** (DEVICE_TEST §17) on each build that compiles: B1; U1–U4; D1, D2, D3 (v1.2), D6, D8; R1, R2; FR1; E1–E3; N1, N2, N5. Plus L1 (alarm limit probe, DEBUG) and L2 (Watch mirroring at full count) once.
4. **Apply for Family Controls distribution** (developer.apple.com/contact/request/family-controls-distribution) for every bundle ID that will ever need it, in one go: the app, the DeviceActivityMonitor, and the planned ShieldConfiguration and ShieldAction extensions. Update BLOCKING.md's draft accordingly. Answer the DPLA data-sharing question "no". (Submitting the request is an owner action; it costs nothing.)
5. **Enrol in the App Store Small Business Program** and complete Agreements, Tax and Banking (SUBSCRIPTIONS §5, §7). This is free and changes commission from 30% to 15%.
6. **Fix the audit issues that are release blockers or review risks**, on a new branch cut from the chosen candidate (never on the RC itself):
   - Device tests out of release Settings: wrap in `#if DEBUG` (or TestFlight-only); keep the public "Test alarm" quick test (AUDIT headline 6; B6).
   - **Hold inversion:** at minimum, put a confirmation alert that states the consequence ("Pauses all WakeLock alarms until you tap Resume. Phone and emergency calls always work.") in front of the 3 s emergency-disarm hold, and make Desk override and blocking unlock use the same alert. This needs no new screen. The unified sheet waits for 2a (D-11).
   - One wind-down option set (D-13).
   - Exit-offer copy: "A$29.99/year", never "first year" (AUDIT headline 7; SUBSCRIPTIONS §2).
   - Trial reminder lead time 36 h instead of 24 h (SUBSCRIPTIONS §4, §10) (D-16).
   - Stale docs (ARCHITECTURE.md bedtime check-in, FEATURE_AUDIT tip, BLOCKING "compiled").
   - Replace App Store screenshot 02 (fictional Watch face) (AUDIT §6, page 07).
7. **Decide the ship candidate** (D-10) using the rule in 2.2.1.

**2.2.1 Ship-candidate rule**
- If **v1.2 passes the gate** within Phase 0 → ship v1.2 with blocking and Desk Lock dark. It contains the Sleep product that differentiates 1.0.
- If v1.2 fails any S1 test that can't be fixed in ≤ 3 days, **but the RC passes** → ship the RC as 1.0 (alarm-only), and move v1.2's sleep features to 1.1. Do not let v1.2 hold the release.
- If **both fail** → fall back to `release/v1.0-overnight-pass` (the only build with real device evidence) as the base and re-plan. This is the kill switch for the "RC is ready" assumption.

**Exit criteria (all measurable)**
- B1 passes (`swift test` all green; device build with 0 errors) for the chosen candidate.
- Every release-gate test above is ✔ with **no open S1**.
- **5 consecutive real nights** (N1-style, iPhone in another room) with the alarm felt within 10 s of the scheduled start every night, ended on the iPhone, and the next morning still armed. A backup Clock alarm is set on the first 2 nights and never needed.
- L1 real pending-alarm limit recorded; the 720 cap kept or lowered.
- Family Controls request submitted (date logged); SBP enrolment submitted.
- D-10 decided and written down.

**Explicitly out:** any LOCK IN UI, any Figma-dependent UI except the paywall, Creator anything, widgets, new navigation, Commitment model.

**Risks:** compile fixes reveal logic bugs in never-run code; the owner's phone build is unknown; L1 shows a much lower limit than 720 (then lower arm-ahead or duration defaults, as the budget already supports).

**Kill/pivot:** see 2.2.1. If Phase 0 runs past 3 weeks, stop and ship the RC or v1.0 base, alarm-only.

### 2.3 Phase 1: WakeLock 1.0 (3–5 weeks after Phase 0)

**Scope**
- **Wake Lock** exactly as built and tested: silent chain, hold to end (v1.2) or slide (RC), emergency disarm with the new confirm alert, Readiness, test alarm, coverage line, Diagnostics. Audible escalation only if C2/C5 pass; otherwise hidden in Advanced as "untested" is not acceptable, so hide it.
- **Sleep** (if v1.2 is the candidate): target, recommended bedtime, dial, one wind-down option set, bedtime countdown Live Activity with the notification-tap fallback, Health verification.
  - **Naming:** don't call it "Sleep Lock" in 1.0 if nothing locks. Use "Sleep" or "Sleep schedule" until bedtime blocking ships. "Lock" must mean something is enforced.
- **Lights-out guidance** on surfaces that already exist (copy-only): "Place me outside your room, plug me in and go to sleep." + next wake + arming status from `status(now:)`. "Prepare your environment for tomorrow." at wind-down. "Feet on the floor. The day has begun." after wake. No new screens.
- **Subscriptions:** merge `feature/subscriptions` onto the candidate; paywall UI from approved Figma (old file page 09 §6 P-1…P-4, or the new file's paywall frame); create the three products, one group, one level; run SUBSCRIPTIONS §8 test plan rows 1–16 in StoreKit testing and sandbox; then flip `isEnabled`. Gate only "arming a new morning"; never running or armed mornings, I'M UP, emergency, test or Settings (existing `AccessGate`, with its test).
- **Onboarding:** the existing 9 pages plus one paywall step after the first test alarm. This *is* the alarm-only fast path: wake time → permissions → test → paywall → armed. No goals quiz yet.
- **Ship dark** (compiled in, hidden in release UI, code untouched): Distraction blocking (until entitlement + BL tests), Desk Lock/Work Lock (until DL tests + notarised DeskMac).
- App Store listing with no claims from §3; Review Notes covering AlarmKit use (2.5.4), subscription value (3.1.2(a)), how to reach the exit offer (2.3.1).

**Exit criteria**
- Approved on the App Store and live in at least AU.
- 14-day TestFlight soak before submission with ≥ 5 testers including the owner, and no S1 alarm failure.
- Crash-free sessions ≥ 99.5% in the first 30 days (Xcode Organizer / App Store Connect metrics; no third-party SDK, so the privacy label stays "Data Not Collected").
- **Zero confirmed missed-alarm reports** attributable to WakeLock in the first 30 days (support inbox log).
- **Trial → paid tracked** from App Store Connect subscription reports (trial starts, conversions, exit-offer take-up, refunds). No in-app analytics needed. Record a baseline after the first 100 trial starts.
- Point release 1.1 decision taken for blocking and Desk Lock, each on its own gate.

**Explicitly out:** Commitment model, Today/Plan/Progress, Focus Lock, shields, Creator anything, widgets, onboarding v3, daily philosophy, Mac menu bar changes, Watch app, any server.

**Dependencies:** Phase 0 exit; paywall Figma approval (owner); App Store Connect setup (owner).

**Risks**
- Paywall Figma approval becomes the critical path. Mitigation: approve the existing P-1…P-4 designs as-is for 1.0.
- App Review 2.5.4 on pre-registered sibling alarms (DTS: "probably not the intended use"). Mitigation: Review Notes; if rejected, appeal with the user-safety rationale, and in parallel test a wider pulse interval.
- 3.1.2(a) "ongoing value" for a subscription alarm app. Mitigation: the public roadmap is real; Sleep is included.

**Kill/pivot criteria**
- If App Review rejects twice on 2.5.4, pause LOCK IN design work and solve the alarm mechanism first; it is the foundation of everything.
- If trial → paid is below **10% after 300 trial starts** (owner-adjustable target, not a benchmark), fix onboarding and paywall *before* investing in Phase 2b. Phase 2a can proceed because it is also the onboarding v3 vehicle.
- If missed-alarm reports appear, freeze all feature work until a fix ships.

### 2.4 Phase 1.1: point releases (as gates pass)

| Item | Gate | Not a gate |
|---|---|---|
| Bedtime blocking (existing `BlockingManager`, default shield) | Entitlement granted for app + monitor; BL1–BL11 pass on device (BL9 on a spare device only); copy follows §3 | Branded shields (they wait for 2b) |
| Desk Lock (existing) | DL1–DL20 pass; DeskMac notarised (Developer ID) or approved on the Mac App Store; Local Network rationale string reviewed | Mac timeline (Phase 3) |

Each ships as its own point release with a 7-day TestFlight soak. Neither touches the alarm engine.

### 2.5 Phase 2a: Lock In 1.5 "Structure" (6–8 weeks)

**Scope**
- Commitment model + one-way AlarmAdapter + Day engine (ARCHITECTURE §1–§3). Existing schedules migrate with unchanged occurrence keys; the existing test `testKeysUnchangedForV10AndV11ProfilesSoUpgradeDoesNotReArm` must still pass, plus new migration tests.
- Today / Plan / Progress, with the per-state takeover policy (NAVIGATION Addendum; ARCHITECTURE A1). Built from the approved Figma concept.
- Unified Emergency (ARCHITECTURE A3) replacing the Phase 0 alert.
- Skip / rest day / ratchet edits. Skip of a Wake occurrence only if the owner approves the additive `AlarmEngine.skip(occurrenceKey:)` (D-14); otherwise "Turn off until …".
- Progress basic: one Commitment record with per-type rows and the evidence labels (if D-12 approves; otherwise keep separate streaks in the new layout).
- Onboarding v3 with the alarm-only fast path preserved as the first branch (≤ 6 screens to an armed alarm).
- Daily philosophy (toggle, PHILOSOPHY.md only) and guidance lines on Today.
- Settings split into System · Alarm · Safety · Account · Help.

**Exit criteria**
- Upgrade from the shipped 1.x build on a device with armed mornings: **no re-arm, no lost schedule, DIAG count unchanged** (U4 pattern) on 3 devices/data sets.
- Full release gate + 2 real nights on the new build before TestFlight; 14-day TestFlight soak.
- Day engine unit tests cover every row of ARCHITECTURE §2.2 and A2 examples 3–7.
- Crash-free ≥ 99.5%; no regression in missed-alarm reports vs 1.x.
- Median time from first launch to first armed alarm in onboarding v3 ≤ the 1.0 flow (measured in usability sessions, not analytics).

**Explicitly out:** any new enforcement (shields, Focus blocking, Creator Windows), widgets, Mac, Watch.

**Dependencies:** Figma approval of the strongest home concept and the Plan/Progress screens; D-12, D-14.

**Risks:** migration corrupts or duplicates alarms (mitigated by the sealed engine, keys unchanged, the adapter writing only through the public API); Today turns into a dashboard (simplicity budget: ≤ 1 primary action).

**Kill/pivot:** if the migration can't pass the upgrade gate in 2 attempts, ship the new navigation over the *old* model (Plan lists alarms and sleep only) and defer the Commitment layer to 2b.

### 2.6 Phase 2b: Lock In 1.6 "Focus" (6–8 weeks)

**Scope (if the entitlement is granted)**
- Restriction executor generalising `BlockingManager`: one named store per commitment, recompute-don't-toggle, daily-repeating activities capped at 16 shapes (ARCHITECTURE A2 Implementation).
- Focus Lock + presets (DEEP WORK, CREATOR, SLEEP) + strictness levels.
- Sleep commitment blocking moves from "per wake alarm" to the Sleep preset (existing `wakelock.bedtime` store kept).
- Branded shields; shield submenu (26.4+); "Open LOCK IN" only if P-3 passes; "5 more minutes" only if P-5 passes.
- **Creator Windows** (native unshield, countdown LA, end reminder). Nested exceptions only if P-6/P-7/P-8 pass; otherwise Creator windows are siblings only.
- Active-commitment Live Activity, Home Screen widgets, Lock Screen widgets, Control Center control.

**Scope (if the entitlement is refused or still pending at 2b code-complete)**
- Ship Focus Lock as **Flexible-only**: schedule, reminders, active LA, widgets, completion confirmation, plus the optional Shortcuts intercept. No shields, no Creator Windows, no strictness above Flexible. Copy says "reminders", never "blocks". Re-apply with a revised use description.

**Exit criteria**
- P-4 (shield boundaries, 7 nights, locked phone, reboot, low power) passes.
- BL tests re-run against the generalised executor; Phone and emergency calls verified never blocked (E-series).
- Missed-end measurement (P-8) documented and copy matches it ("when you next use your phone").
- Release gate + 2 nights + 14-day TestFlight.
- Crash-free ≥ 99.5%; monitor extension never exceeds 6 MB in Instruments.

**Explicitly out:** Creator Browser, official APIs, Mac blocking, Watch app, iCloud sync.

**Risks:** DeviceActivity misfires (mitigated by in-app reconcile); 50-token cap; user picks the wrong apps (opaque tokens; onboarding copy instructs).

**Kill/pivot:** if P-4 fails (shields wrong more than once in 7 nights), ship Focus Lock Flexible-only and keep the bedtime blocking that already shipped; don't sell Committed/Locked In until fixed.

### 2.7 Phase 3: Lock In 2.0 "Desk & Report" (6–8 weeks)

**Scope:** Desk as a Commitment with "arrived → Deep Work" chaining; missed-Desk handling; Mac menu bar timeline, countdown and next commitment over the existing LAN channel; weekly and monthly performance reports (adherence dots, heatmap, evidence labels); evening review.

**Exit criteria:** DL1–DL20 re-run on the chained flow; reports reproduce a hand-computed week exactly (no scheduled time labelled as worked or slept); 2-night gate; crash-free ≥ 99.5%.

**Out:** Mac blocking, Watch app, sync.

**Kill/pivot:** if fewer than ~10% of active subscribers have paired a Mac by Phase 3 start (the owner can count pairing support requests or survey; there's no analytics), cut Desk to maintenance and spend the phase on reports and onboarding instead.

### 2.8 Phase 4: exploration track (each item separately)

| Item | Precondition to start | Go/no-go to ship |
|---|---|---|
| **Creator Browser beta** (flag, default off) | P-1, CB-1…CB-6 pass; **written legal review** of Instagram and TikTok terms vs Apple 5.2.2 (the owner may need a lawyer; that's a spend decision) | App Review accepts; 30-day beta with no account lockouts; maintenance budget ~0.5 wk/month accepted. Pull it the day Meta or TikTok object, and keep Creator Windows |
| Watch complications / app | 1.x users ask for it; Watch status can be shown honestly (no "connected") | Display only; never replaces the iPhone chain |
| Mac blocking (NE content filter) | Desk adoption justifies it | Review + user-approval friction accepted |
| iCloud KVS (config) → CloudKit | Multi-device demand | D-17 (CloudKit container is permanent) |
| Official IG/TikTok APIs | **Owner accepts running a backend and accounts** (reverses a standing principle) | Meta App Review + Business Verification + TikTok audit pass. Not on the roadmap until then |

### 2.9 Proofs of concept to run in parallel (start in Phase 0)

All PoCs run in a **throwaway project or `poc/*` branch** with the Family Controls *development* entitlement (no approval needed for development signing). PoC code is never merged into a release branch; findings are written up and re-implemented.

| ID | Source | Test | Pass | Fail → consequence | Needed by |
|---|---|---|---|---|---|
| P-1 | FEAS S1 | Shield instagram.com via `webDomains` and via `blockedByFilter`; load it in **our** WKWebView | Our view loads while Safari is blocked | Creator Browser sessions must lift web blocking (Safari opens too during the window) | Phase 4 |
| P-2 | FEAS S2 | Same shields in Chrome, Firefox, another app's in-app browser | All blocked | Locked In shields browser apps; copy says "Safari" | 2b |
| P-3 | FEAS S3 | `.openParentalControlsApp` under `.individual` on iOS 26.5 | LOCK IN opens to the right screen | No "Open LOCK IN" shield button; notification fallback | 2b |
| P-4 | FEAS S4 | 3 windows/night, locked phone over boundaries, reboot inside a window, airplane, low power, 7 nights | Correct within 1 min of next unlock, every case | More in-app reconcile; copy "when you next use your phone"; Committed/Locked In not sold | 2b |
| P-5 | FEAS S7 | Shield submenu "5 more minutes" → `.defer` → re-shield; extension < 6 MB | 10/10 | Single secondary button only | 2b |
| P-6 | ARCH "DA-L" | Real monitored-activity limit | ≥ 20 confirmed | Lower the 16-shape cap; fewer windows per day | 2b |
| P-7 | ARCH §2.2 | Back-to-back hand-off between named stores (1 min overlap) | No unshielded flash at the boundary | Single rewritten store per role | 2b |
| P-8 | ARCH A2 "X1" | Missed `intervalDidEnd` of an exception: how long do apps stay open? | Measured and bounded | Nested exceptions not shipped; siblings only | 2b |
| P-9 | FEAS §6; H4 | iOS 26 scheduled `Activity.request(…start:)` for bedtime and focus segments, app closed | Starts on time 7/7 | Notification → tap → start (existing fallback) | 1 (bedtime), 2b |
| P-10 | FEAS W1 | Control Center control writes the store and starts the LA, app closed | Both within 2 s | Control opens the app instead | 2b |
| P-11 | FEAS S5/S6 | Revocation (26.3 vs 26.5, with/without Screen Time passcode); deletion with active shield (spare device) | Detected on next launch; shields cleared after deletion or reinstall | Support doc for stuck shields; copy states the exact friction | 1.1 |
| P-12 | ARCH §2.2, A2 ex. 4/6 | DeviceActivity schedules across a time-zone change and a DST gap without the app running | Float with local time | App-run rewrite + "Time zone changed: open to re-arm" warning | 2b |
| P-13 | AUDIT H1 | `.widgetURL` on the AlarmKit alert Live Activity | Opens ringing Home | Rely on the "Open" button intent | 1 |
| P-14 | FEAS CB-1…CB-6 | Creator Browser login (7 days), route guard (0 leaks in 50), IG post photo/carousel/Reel, TikTok Studio upload, SSO detection, 500 MB upload memory | All pass | Creator Browser stays unscheduled; Creator Windows only | Phase 4 |
| P-15 | Existing L1/L2 | AlarmKit pending limit; Watch mirroring at 720 pulses | Limit recorded; every pulse taps | Lower caps; widen spacing | **0** |

### 2.10 Decision log

**Decided by the owner**

| # | Date | Decision | Source |
|---|---|---|---|
| D-1 | 2 Dec | Subscriptions only; lifetime unlock cancelled (`design/signature-store` must not be merged) | SUBSCRIPTIONS; AUDIT §1 |
| D-2 | ≤ 3 Dec | Prices: Annual A$49.99/yr with 3-day trial (default); Monthly A$9.99/mo; exit offer A$29.99/yr with 3-day trial as a separate product that renews at A$29.99 | BRIEF "Onboarding"; SUBSCRIPTIONS §3 |
| D-3 | 2 Dec | RC defaults: 15 min sequences, 2 mornings ahead | AUDIT §1 |
| D-4 | 3 Dec | Hold to end 5 s replaces slide, single-tap I'M UP and double-tap (v1.2) | AUDIT headline 5 |
| D-5 | 3 Dec | Separate bed and wake streaks (challenged, see D-12) | ARCHITECTURE §9.4 |
| D-6 | 3 Dec | Bedtime check-in removed | AUDIT headline 7 |
| D-7 | 4 Dec | Unified Commitment architecture approved | BRIEF Addendum 2 |
| D-8 | 4 Dec | Today / Plan / Progress navigation approved | BRIEF Addendum 2 |
| D-9 | 4 Dec | Guidance lines approved; daily philosophy optional, accurately sourced, PD or licensed translations only | BRIEF Addenda 1–2 |
| — | standing | No production UI before Figma approval; don't modify the alarm engine during exploration; don't overwrite the RC or any branch; don't rename the app or change bundle IDs; no spending, submissions or PRs without the owner; never imply Watch connectivity or wrist delivery is verified | BRIEF "Critical rules", Addendum 2 |
| — | engineering, accepted | Recurring backstop alarm rejected (can't skip one day) | RELIABILITY_AUDIT_RC §4 |
| — | standing principle | No server, no accounts; privacy label "Data Not Collected" | FEASIBILITY §0.5; ARCHITECTURE §6 |

**Open, needed by the phase shown**

| # | Decision | Recommendation | Needed by |
|---|---|---|---|
| D-10 | Ship candidate: v1.2 (blocking/Desk dark) vs RC vs v1.0 base | Rule in 2.2.1 | End of Phase 0 |
| D-11 | Emergency model | Phase 0: confirm alert before the 3 s hold everywhere. 2a: unified sheet + 3 s (ARCHITECTURE A3) | Phase 0 / 2a |
| D-12 | One Commitment record vs separate streaks | One record, streak secondary | 2a |
| D-13 | Wind-down options | One offset (15/30/45/60) + "at bedtime" | Phase 0 |
| D-14 | Additive `AlarmEngine.skip(occurrenceKey:)` | Approve; it's additive and tested | 2a |
| D-15 | Family Sharing on subscriptions | Off at launch (off → on possible later, not on → off) | Phase 1 |
| D-16 | Trial reminder lead | 36 h | Phase 1 |
| D-17 | CloudKit container (permanent) | Don't create until Phase 4; KVS first | Phase 4 |
| D-18 | Desk Lock in 1.x: dark vs beta | Dark unless DL gate + notarised DeskMac | Phase 1 |
| D-19 | Paywall design for 1.0 | Approve existing P-1…P-4 as-is | Phase 1 |
| D-20 | Leniency budgets for exceptions (50/20/10%) | Accept as defaults | 2b |
| D-21 | Creator Browser legal review (spend) | Only after P-1/P-14 pass | Phase 4 |
| D-22 | Backend for official IG/TikTok APIs | No | Not scheduled |
| D-23 | "Sleep Lock" name in 1.0 without blocking | Use "Sleep" until blocking ships | Phase 1 |

### 2.11 Scope creep: what I'm pushing back on

1. **Five home concepts → build one.** The comparison happens in Figma. Code only the winner.
2. **Onboarding v3 (30 screens) is not a 1.0 feature.** The 9-page onboarding plus paywall is enough to test conversion. A long quiz before the first alarm will lose alarm-only buyers.
3. **Creator Mode is not a launch pillar.** The only Creator feature with low risk is Creator Windows, and it needs the entitlement. Market "Create. Publish. Leave." only once 2b ships.
4. **Watch app, Mac blocking, sync and official APIs are not "later phases"; they are separate bets.** Each needs its own evidence of demand.
5. **Strictness above Flexible is only as strong as the entitlement and P-4.** Don't design marketing around "Locked In" until both are true.
6. **Every new setting must remove or merge one** (ARCHITECTURE §8). The vision adds about 40 configurable things; the default user should see fewer than 10.
7. **The 3-day trial** is shorter than the 7-day category norm (COMPETITORS §7). It's approved and defensible for a wake product (3 mornings). Revisit only with ASC conversion data, not opinion.

---

## 3. What we will not claim, and the App Review risk register

### 3.1 Claims we will not make (from FEASIBILITY §10, extended)

| # | Never say | Why | Say instead |
|---|---|---|---|
| 1 | "Impossible to bypass", "can't be turned off", "no way out" | User can revoke Screen Time access or delete the app (individual authorisation) | "Hard to quit in the moment. Emergency access always works." |
| 2 | "Blocks Instagram/TikTok everywhere / on every browser" | Third-party browsers only partly covered | "The apps and websites you choose" |
| 3 | "Blocks everything except essentials" | Phone, emergency, Always Allowed apps can't be blocked | "Phone and emergency calls always work." |
| 4 | "Verified at your desk", "proves you worked", "productive hours" | Desk Lock proves a code was read from the paired Mac, or the Mac was unlocked and in use | "Confirmed at your Mac" |
| 5 | "Hours slept", "sleep tracked" | We hold schedules plus Health-reported sleep start where available | "Scheduled sleep 8 h 30" / "In bed by 21:40 (Apple Health)" |
| 6 | Any statistic, testimonial, subscriber count or "productivity up X%" we don't have | Invented | Nothing |
| 7 | "Official Instagram/TikTok integration", "partner"; platform logos anywhere | No relationship; 5.2.1 | Plain-text nominative names only |
| 8 | "Post Stories/Reels from LOCK IN"; "no feed, ever" | Unproven (CB-3/CB-4); route guards can leak | "Instagram and TikTok open normally for 15 minutes" (Creator Windows) |
| 9 | "Secure login" / "encrypted login" as our feature | We never handle credentials; it's the platform's page | "You sign in on Instagram's own page. LOCK IN never sees your password" (only if the code truly never injects into auth pages) |
| 10 | "Exact-time enforcement", "starts at 9:00:00" | Callbacks fire when the device is next in use; misfires reported | "Applies when you next use your phone" |
| 11 | "Works on Apple Watch on its own", "Watch alarm app", "Watch connected", "delivered to your wrist" | iPhone AlarmKit alerts mirrored by iOS; we can't detect the Watch | "Mirrored to your Apple Watch if mirroring is on" |
| 12 | "Live Activity all night" | 8 h + 4 h cap | "Countdown to bedtime" |
| 13 | "Mac blocking", "blocks distractions on your Mac" | Not built; not possible through Screen Time | — |
| 14 | "Synced Screen Time data", "usage across devices" | Not allowed or possible | — |
| 15 | "Guaranteed to wake you" | Engineered and tested, not guaranteed | "Built to keep going until you're out of bed" |
| 16 | "A$29.99 for the first year" | Exit offer renews at A$29.99/yr | "A$29.99/year" |
| 17 | "Armed" derived from schedules | Only `status(now:)` verifies against AlarmKit | Arming status from the engine only |
| 18 | "Locked In" Focus or "Sleep Lock" before shields ship | Nothing is locked in 1.0 | "Sleep" / "Focus reminders" |
| 19 | A quote as an original when it's a paraphrase or misattributed | PHILOSOPHY §5 | Source line as written in PHILOSOPHY.md |

### 3.2 App Review risk register

| # | Guideline | Risk | Phase | Likelihood | Impact | Mitigation |
|---|---|---|---|---|---|---|
| R1 | 2.5.4 (intended API use) | Hundreds of pre-registered sibling AlarmKit alarms; DTS called it "probably not the intended use" | 1 | Med | **Critical** (no product) | Review Notes explaining user safety and the separate-pulse design; ALARMKIT_COMPLIANCE.md; fallback: wider interval |
| R2 | 2.3 / 2.1 (completeness, no dev UI) | Device tests screen visible in release | 1 | High if unfixed | Med | `#if DEBUG` in Phase 0 |
| R3 | 3.1.2(a) (ongoing value) | Subscription on an on-device alarm app | 1 | Med | High | Sleep in 1.0; regular updates; Review Notes |
| R4 | 2.3.1(a) | Exit-offer product only shown on paywall dismissal | 1 | Med | Med | Review Notes say how to reach it; reset the once-flag for review builds |
| R5 | 3.1.2(a)/(c), 5.6 | Disclosure, bait-and-switch, manipulative offer | 1 | Low | High | `PaywallCopy` tests; no countdowns or fake scarcity; billed price most prominent; trial words only when eligible |
| R6 | 2.3.3 (accurate screenshots) | Screenshot 02 shows a fictional Watch face | 1 | Med | Low | Replace in Phase 0 |
| R7 | 5.1.1 / 5.1.3 (permissions, Health) | HealthKit and Local Network purpose strings | 1 / 1.1 | Low | Med | Specific purpose strings; Health read-only |
| R8 | Family Controls distribution | Entitlement refused or delayed per extension | 1.1 / 2b | Med | High | Request in Phase 0 for every bundle ID; 2b has a Flexible-only fallback |
| R9 | Screen Time review notes | Reviewer can't see blocking without setup | 1.1 / 2b | Med | Med | Demo path; state individual authorisation, emergency access, Phone never blocked |
| R10 | 2.5.4 (background modes) | Temptation to add audio/location to keep the app alive | any | Low | High | Never add them; enforcement comes from system frameworks |
| R11 | 5.2.2 (third-party service terms) | Creator Browser must be "specifically permitted" by IG/TikTok terms | 4 | **High** | **High** (removal) | Legal review first; beta flag; pull on complaint; Creator Windows stay |
| R12 | 4.2 / 4.2.2 (web wrapper) | Creator Browser looks like a repackaged website | 4 | Low | Med | It's one feature of a larger app |
| R13 | 5.2.1 / 2.3.7 (trademarks, metadata) | Instagram/TikTok names or logos in icon, name, subtitle, screenshots, shields | 2b / 4 | Med | Med | Nominative plain text only; never in name/subtitle |
| R14 | 5.1.1(v) (social sign-in revocation) | Creator Browser login must be revocable in-app | 4 | Low | Med | Logout deletes the per-platform data store |
| R15 | Mac App Store / notarisation | DeskMac is a second product with its own review or notarisation | 1.1 / 3 | Med | Med | Developer ID notarised download first; MAS later |
| R16 | Privacy label | "Data Not Collected" must stay true | all | Low | High | No third-party SDKs; Creator Browser collects nothing; metrics from our own on-device events only |

---

## 4. Release-protection rules

### 4.1 Branches

1. **Never rewrite, rebase, force-push or delete an existing branch.** That includes `design/signature` (RC), `release/v1.0-overnight-pass` (the fallback), `feature/v1.2-on-rc`, `feature/subscriptions`, `feature/commitments` and `feature/desk-lock`.
2. **Tag before touching anything** (owner action): `rc/1.0-signature-d1c941b`, `fallback/v1.0-07696b1`, `v1.2-candidate-f246cea`, `subs-8c87e28`. Tags make the preserved states findable forever.
3. **New work always starts on a new branch** cut from a tag:
   - `release/1.0` from the D-10 candidate. Only compile fixes, the Phase 0 audit fixes and the subscriptions merge land here, each through review and the release gate.
   - `develop/lockin` from the `1.0` App Store tag, for Phases 2a onward. Feature branches merge into it.
   - `poc/*` for every PoC. **Never merged** anywhere.
   - Fixes flow **forward** (release → develop) by merge. Nothing flows from develop into a shipped release branch except a cherry-picked fix that passes the full gate.
4. `design/signature-store` (cancelled lifetime unlock) is never merged.
5. `main` moves only to an App Store-approved tag.

### 4.2 The sealed executor

The files `Planner`, `Reconciler`, `WakeModels`, `AlarmEngine`, `SoundOption`, `StopWakeAlarmIntent` and `OpenWakeLockIntent` are sealed (AUDIT §7.2; ARCHITECTURE §3.1).
- Any diff touching them needs **explicit owner approval in writing**, the full release gate and **2 extra real nights**.
- New features talk to the engine only through its public API (`upsert`, `delete`, `setEnabled`, `updateSettings`, `imUp`, `endActive`, `emergencyDisarm`, `resumeArming`, `runQuickTest`).
- The only additive change currently proposed is `skip(occurrenceKey:)` (D-14).

### 4.3 Regression gates (every build that leaves the owner's Mac)

| Gate | Applies to | Rule |
|---|---|---|
| G1 Compile | every commit on `release/*` and `develop/*` | Builds with 0 errors; `swift test` all green. **No build is called a candidate unless it has been compiled and run on a device.** Two branches were written uncompiled; never again |
| G2 Unit | every PR | Existing tests never deleted or weakened; occurrence-key test; `AccessGate` "never gate armed/running mornings, I'M UP, emergency, test, Settings" test; `PaywallCopy` "no 'free'/'trial' when ineligible" test |
| G3 Device release gate | every TestFlight build | DEVICE_TEST §17 set (B1, U1–U4 as applicable, D1, D2, D3, D6, D8, R1, R2, FR1, E1–E3, N1, N2, N5) ✔, no open S1 |
| G4 Upgrade | every release | Install over the previous **shipped** build with armed mornings: no re-arm, no lost schedules, DIAG unchanged |
| G5 Overnight | engine-adjacent or migration releases | ≥ 2 real nights (Phase 2a: ≥ 5) on the release build |
| G6 Soak | every App Store release | TestFlight ≥ 7 days (engine-adjacent or migration: ≥ 14) with no S1 |
| G7 Release hygiene | every archive | No developer UI outside `#if DEBUG` (grep check for Device tests, probes, debug launch args); privacy manifests present for all targets; claims checked against §3.1 |
| G8 Feature flags | new features | Compiled default **off** in release until their own gate passes. There's no server, so a flag can't be flipped remotely: turning a shipped feature off needs an app update. That is why gates come before shipping, not after |
| G9 Provenance | every TestFlight/App Store build | Release notes record branch, commit hash, Xcode and iOS versions, and the gate results file |

### 4.4 Release behaviour

- **The release date is fixed by the gates, not by the roadmap.** If a feature misses a gate it ships dark or moves to the next point release; the release does not slip for it.
- **Alarm failures stop the line.** Any credible missed-alarm report freezes feature work until it is reproduced or ruled out.
- **One risky change per release.** Migration (2a) and new enforcement (2b) never ship together.
- **Rollback path:** keep the previous approved build's archive. App Store can't roll back, so the fix is an expedited review of the previous code under a new build number. The fallback branch (`release/v1.0-overnight-pass`) stays buildable and tagged.
