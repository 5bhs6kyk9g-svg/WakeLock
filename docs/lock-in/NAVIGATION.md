# LOCK IN — Alternative navigation structures (deliverable 4)

Date: 4 Dec 2026. **Status: PROPOSED.** It builds on ARCHITECTURE.md: one Commitment object and one Day engine. So sleep, wake, desk, focus and creator are **types inside one plan**, never their own tabs.

**Today (EXISTING v1.2).** There is no tab bar. One Home (NavigationStack) holds:
- the readiness pill → Readiness sheet;
- the gear → a long Settings scroll;
- alarm chips → the editor sheet;
- the streak card → Sleep record.

Ringing and After-I'M-UP states replace Home in place. See AUDIT §5.

---

## 0. Shared rules for every alternative

**1. Contextual takeover.** Some states own the whole screen. No tabs or navigation are shown, and only the safety exit is offered:
- ringing alarm;
- Desk "get to your desk";
- active Locked In session;
- the bedtime "Lights out" state.

This is the brief's "no navigating during a session". These states are reached from Live Activities, deep links (`wakelock://ringing`, EXISTING) and the app launch.

**2. Safety is never more than 2 taps away from any state.** Emergency exit uses one component (hold 5 s + confirm) and one name everywhere.

**3. One object, one editor.** Every commitment type opens the same editor sheet with type-specific rows. The sleep dial is the editor for Sleep+Wake.

**4. Settings stops being a junk drawer.** It holds only the following:

| Group | Contents |
|---|---|
| System | Permissions, Readiness, Watch, Mac, Test alarm |
| Alarm | Pulse interval, duration, arm-ahead, sound |
| Safety | Emergency exit, Resume arming |
| Account | Subscription, Restore |
| Help | Support, Privacy, Troubleshooting log, Show introduction |

Device tests and the alarm budget appear only in DEBUG / TestFlight builds.

**Top 10 tasks** (from the brief's Home questions and the existing usage paths), plus 3 service tasks:

| # | Task | Frequency |
|---|---|---|
| T1 | "Am I locked in?": armed for tomorrow, what's active | Daily, often several times |
| T2 | End the morning while ringing (hold) | Daily |
| T3 | Change tomorrow's wake time (one-off or permanent) | Weekly |
| T4 | Start a focus session now (ad hoc) | Daily for power users |
| T5 | What's now and next today | Daily |
| T6 | Create a recurring commitment | Setup, then monthly |
| T7 | Adjust sleep target or bedtime | Weekly |
| T8 | Emergency exit from an active lock or alarm | Rare, critical |
| T9 | Review this week's adherence | Weekly |
| T10 | Skip tomorrow / mark a rest day | Weekly |
| S1 | Run a test alarm | Setup, after updates |
| S2 | Manage subscription | Rare |
| S3 | Diagnostics / troubleshooting log | Support only |

Tap counts are measured from the app's default landing screen, counting to the moment the task is done. Gestures (hold, drag) count as 1, and a save counts as 1.

---

## A. Today · Schedule · Lock · Performance (4 tabs)

```
Today ─── now card, next, sleep/wake summary, readiness pill, ⚙︎
 │         └─ ⚙︎ Settings (System · Alarm · Safety · Account · Help)
Schedule ─ Day | Week | Routines (recurring) | Templates (presets)
 │         └─ + New commitment → editor (type, time, repeat, preset, strictness)
Lock ───── Start now (Focus · Creator · custom duration) ; when active: Active Lock screen
Performance ─ Week | Month | Records by type | Evidence legend
```

| Feature | Lives in |
|---|---|
| Wake/Sleep editing, dial | Schedule › routine › editor; Today sleep summary links there |
| Wind-down, bedtime countdown | Sleep commitment editor › Reminders |
| Readiness, test alarm | Today pill → Readiness (Test alarm inside); Settings › System |
| Emergency exit | Takeover screens + Lock tab (active) + Settings › Safety |
| Desk pairing / attendance | Settings › System › Mac / Performance › Desk |
| Focus/Creator presets, app selection | Schedule › Templates |
| Adherence, streaks | Performance |
| Diagnostics | Settings › Help |
| Subscription | Settings › Account |
| Skip / rest day | Schedule › Day (swipe on an occurrence) |

| Task | Taps | Path |
|---|---|---|
| T1 | 0 | Today |
| T2 | 1 | Takeover → hold |
| T3 | 3 | Schedule › Wake row › drag/save |
| T4 | 2 | Lock › Deep Work (starts) |
| T5 | 0 | Today |
| T6 | 2 + 5 | Schedule › + › five decisions |
| T7 | 3 | Today sleep summary › dial drag › done |
| T8 | 2 | Exit › hold |
| T9 | 1 | Performance |
| T10 | 3 | Schedule › occurrence › Skip |
| S1 | 3 | Today pill › Test alarm › start |
| S2 | 3 | ⚙︎ › Account › Manage |
| S3 | 3 | ⚙︎ › Help › Log |

**Strengths**
- Familiar.
- Ad-hoc focus is fastest.
- Performance gets prestige.

**Risks**
- A **Lock tab is empty most of the time.** A tab that becomes a modal state is a known anti-pattern.
- "Lock" duplicates the takeover.
- Four tabs for a tool used a few minutes a day feels heavy.
- "Schedule" invites the bloated-calendar look the brief warns against.
- Today and Schedule overlap (two views of the same occurrences).

---

## B. Home · Routine · Focus · Profile (4 tabs)

```
Home ──── mission control (concept-driven), readiness
Routine ─ Morning (Sleep · Wake · Desk) | Day (Focus · Creator · Custom) | Week
Focus ─── templates, Start now, Creator tools, active session
Profile ─ record/adherence, account/subscription, settings, help
```

| Feature | Lives in |
|---|---|
| Wake/Sleep/Desk | Routine › Morning |
| Focus/Creator | Focus (templates and start) and Routine › Day (schedule) |
| Readiness, test alarm | Home pill; Profile › Settings › System |
| Emergency exit | Takeovers + Profile › Settings › Safety |
| Adherence | Profile › Record |
| Diagnostics, subscription | Profile › Settings › Help / Account |
| Skip / rest | Routine › occurrence |

| Task | Taps |
|---|---|
| T1 | 0 |
| T2 | 1 |
| T3 | 3 |
| T4 | 2 |
| T5 | 0 |
| T6 | 2 + 5 |
| T7 | 3 |
| T8 | 2 |
| T9 | 2 (Profile › Record) |
| T10 | 3 |
| S1 | 3 |
| S2 | 3 |
| S3 | 4 |

**Strengths**
- "Routine" frames the morning as one sequence (wake → desk → deep work), which matches the brief's 4:00–6:15 story.
- Profile is a familiar home for account things.

**Risks**
- **Focus and Routine both own focus commitments.** That is duplication and breaks the "no duplication" rule.
- Burying the record under Profile undercuts "Performance".
- "Profile" is a weak label for a product with no accounts.
- It splits the unified commitment system back into morning vs day.

---

## C. Today · Plan · Progress (3 tabs)

```
Today ──── contextual Mission Control (now, next, sleep/wake, lock status), readiness pill, ⚙︎
 │          ├─ primary action changes with state: Start focus · Wind down · Hold to end
 │          └─ ⚙︎ Settings (System · Alarm · Safety · Account · Help)
Plan ───── Today | Tomorrow | Week   (segmented)  — every commitment type in one list
 │          ├─ Routines (recurring)  ·  Presets (DEEP WORK · CREATOR · SLEEP)
 │          ├─ + New commitment → editor (type · time · repeat · preset · strictness)
 │          └─ Rest day · Skip (on occurrences)
Progress ─ This week (dots per type) | Month (heatmap) | Records by type | How we measure (evidence)
```

| Feature | Lives in |
|---|---|
| Wake time, sleep dial, target, wind-down, countdown | Plan › Sleep & Wake routine (one editor with the dial). Today's sleep summary deep-links to it |
| Desk Lock commitments; Mac pairing | Plan (commitments); Settings › System › Mac (pairing, connection) |
| Focus, Creator, Custom; app selection | Plan (commitments); Plan › Presets (apps once per preset) |
| Strictness | Per commitment (editor), default in Settings › Alarm & Locks |
| Readiness, test alarm | Today pill → Readiness (incl. Test alarm, Watch checklist) |
| Emergency exit, resume arming | Takeover screens (1 tap to reveal + hold); Settings › Safety |
| Adherence, streaks, time-to-up, desk attendance | Progress (one record, per-type rows) |
| Diagnostics, device tests | Settings › Help › Troubleshooting log; tests DEBUG only |
| Subscription | Settings › Account; paywall in onboarding |
| Ad-hoc focus | Today primary action when nothing governs ("Lock in now") |

| Task | Taps | Path |
|---|---|---|
| T1 | 0 | Today (lock status + readiness pill) |
| T2 | 1 | Takeover → hold |
| T3 | 2 | Today wake line → dial drag (sheet, auto-save, "Just tomorrow / Every weekday") |
| T4 | 2 | Today › Lock in now › template |
| T5 | 0 | Today |
| T6 | 2 + 5 | Plan › + › five decisions |
| T7 | 2 | Today sleep summary › dial drag |
| T8 | 2 | Exit › hold |
| T9 | 1 | Progress |
| T10 | 3 | Plan › Tomorrow › occurrence › Skip (2 if swipe) |
| S1 | 3 | Pill › Test alarm › start |
| S2 | 3 | ⚙︎ › Account › Manage |
| S3 | 3 | ⚙︎ › Help › Log |

**Strengths**
- Minimum destinations that still map one-to-one to the three questions a user has: *now*, *what I decided*, *how I'm doing*. "Decide once. Execute daily." is literally Plan → Today.
- No duplication: Today never edits structure, only now-and-tomorrow shortcuts; Plan owns structure.
- The Lock is a contextual action, not a tab.
- The fewest new concepts for alarm-only users: Today plus one routine.

**Risks**
- Today must stay disciplined, or it becomes a dashboard. The simplicity budget applies: ≤ 1 primary action.
- Plan's week view must not turn into a calendar.
- Settings via ⚙︎ on Today only is less discoverable than a tab, but Settings should be rare.

---

## D. No tab bar: a single contextual "Now" surface

```
Now (full screen, always) ─ dominant state: countdown / next commitment / bedtime / ringing
 ├─ pull down  ▸ Plan sheet (Today · Tomorrow · Week · Routines · Presets · + New)
 ├─ swipe up   ▸ Progress sheet (Week · Month · Records)
 ├─ readiness pill ▸ Readiness (Test alarm, Watch, permissions)
 └─ ⚙︎ ▸ Settings
```

| Task | Taps | Path |
|---|---|---|
| T1 | 0 | |
| T2 | 1 | |
| T3 | 2 | Tap wake line → dial |
| T4 | 2 | |
| T5 | 0 | |
| T6 | 1 gesture + 1 + 5 | |
| T7 | 2 | |
| T8 | 2 | |
| T9 | 1 gesture | |
| T10 | 1 gesture + 2 | |
| S1 | 3 | |
| S2 | 3 | |
| S3 | 3 | |

**Strengths**
- The purest expression of "calm, controlled, one dominant piece of information".
- It is what the EXISTING app already is (one Home plus sheets), so it has the lowest migration and build cost.
- It is beautiful in marketing.

**Risks**
- **Gestures are undiscoverable.** Pull-down conflicts with iOS Notification Centre / Search near the top edge. Swipe-up conflicts with the home indicator.
- Sheet-on-sheet stacks (Plan → editor → app picker) get deep.
- VoiceOver needs explicit buttons anyway, which ends up as an invisible tab bar.
- Weak for full-system users who plan weekly.
- Apple HIG favours tab bars for peer top-level areas.

---

## E. Timeline spine (bold alternative)

```
One vertical day timeline is the app:
  scroll up   → past (kept/missed marks = Progress, week/month above)
  "NOW" line  → pinned, large, contextual (countdown, primary action)
  scroll down → upcoming today → tomorrow → week (= Plan; + inserts at a time)
  ⚙︎ and readiness pill in the header
```

| Task | Taps |
|---|---|
| T1 | 0 |
| T2 | 1 |
| T3 | 2 |
| T4 | 2 |
| T5 | 0 |
| T6 | 2 + 4 (time is implied by where you tap) |
| T7 | 2 |
| T8 | 2 |
| T9 | scroll + 1 |
| T10 | 2 |
| S1 | 3 |
| S2 | 3 |
| S3 | 3 |

**Strengths**
- The most distinctive idea, and the brief's Timeline home concept taken to its conclusion.
- Past, now and future in one continuous mental model.
- Creating at a time slot is natural.

**Risks**
- Weekly and monthly patterns read poorly on a 1-D scroll.
- Long scrolls to reach "last month".
- Recurrence editing (the routine, not the occurrence) has no obvious home, so users edit one occurrence when they meant the routine. The classic calendar error.
- Hard to make calm at 4 AM with lots of items.

---

## Comparison

| | A | B | C | D | E |
|---|---|---|---|---|---|
| Top-level destinations | 4 + ⚙︎ | 4 | 3 + ⚙︎ | 1 + 2 sheets + ⚙︎ | 1 + ⚙︎ |
| Duplication | Today ↔ Schedule; Lock ↔ takeover | Focus ↔ Routine | none | none | none |
| Sum of taps T1–T10 (excluding T6) | 15 | 16 | 13 | ~13 (gestures) | ~13 (scrolls) |
| Discoverability | High | High | High | Low | Medium |
| Fit to "one integrated system" | Medium | Low (splits morning/day) | High | High | High |
| Fit to "no navigating during a session" | Lock tab muddles it | OK | Takeover | Native | Takeover |
| Build delta from EXISTING v1.2 | Large | Large | Medium | **Small** | Large |
| Alarm-only user | Sees 3 tabs they don't need | Same | Today + 1 routine | Ideal | Busy timeline |
| Accessibility / HIG | Good | Good | Good | Needs care | Needs care |

---

## Recommendation: **C · Today / Plan / Progress, with D's contextual takeover**

- **Three tabs.** Each answers one question:
  - **Today:** what now, and am I locked in;
  - **Plan:** what I decided;
  - **Progress:** how I'm keeping it.
- **Lock is an action, not a place.** It appears as Today's primary action, and when something is active the app becomes the Active Lock / ringing / lights-out **takeover**, with the tab bar hidden. This brings in D's calm and the brief's meditative session while keeping familiar, discoverable iOS structure for everything else.
- **Sleep, Wake, Desk, Focus and Creator are all rows in Plan,** created with one editor. The sleep dial is the Sleep & Wake editor and is surfaced on Today in the evening.
- **Settings shrinks to five groups** behind ⚙︎ on Today. Device tests are removed from release builds.
- **Alarm-only users** can ignore Plan entirely. Onboarding creates their wake routine, and Today shows it.

**Incremental path that doesn't delay launch**
1. **v1.x ships** today's single-Home structure. It is D-like, so the RC and v1.2 can ship as they are.
2. **LOCK IN v2:**
   - add the tab bar;
   - move chips and the dial into Plan;
   - move the streak card into Progress;
   - keep Home's states as Today.

   None of this touches the alarm engine.

**Open owner decisions:**

| # | Decision |
|---|---|
| (1) | Accept "Lock is not a tab" |
| (2) | One Commitment record vs separate bed/wake streaks |
| (3) | Emergency hold of 5 s + confirm everywhere |
| (4) | Device tests hidden in release builds |

---

## Addendum: active states, exceptions, emergency (4 Dec, after the owner's approval of C)

Full rules: ARCHITECTURE.md › Addendum §A1–A3. This addendum **refines §0 rules 1 and 2**.

**Rule 1, revised: takeover only where the screen has one job.** Hiding tabs isn't enforcement; the alarm chain and the shields are.

| State | Tabs | Note |
|---|---|---|
| Ringing alarm | Hidden (full-screen) | Hold to end + Emergency + tomorrow's arming line |
| Desk Lock ringing | Hidden, with **Minimise** to a pinned bar on Today | Proof happens at the Mac; the pulses continue either way |
| Focus · Flexible / Committed | **Visible.** Today shows the session as the hero | Friction sits on ending, not on looking |
| Focus · Locked In | **Collapsed** behind a visible "Plan · Progress" control (1 s press; VoiceOver action + confirm) | A speed bump, not a wall. No hidden gestures |
| Creator window | Visible; window countdown pinned above the tab bar | "inside Deep Work" line when nested |
| Wind-down | Visible | Plan is one tap away to fix tomorrow |
| Lights out | **Visible, dimmed** (calm night mode) | Edits to tonight follow the ratchet: tighten now; loosen = confirm + 60 s (Committed) or from tomorrow (Locked In) |

**Always reachable from every state:**
- **Emergency:** visible, 1 tap to the sheet.
- The **arming status line**: from engine status only.
- **Settings › Safety:** Emergency and Resume arming.
- Phone, emergency calls and SOS: system features, never blocked.

**Rule 2, revised: one Emergency component.**
1. Tap **Emergency**.
2. A sheet states the consequence. It always adds: "Phone and emergency calls always work."
3. **Hold 3 s** (VoiceOver: action + confirm).
4. The result screen leads with recovery (Resume arming).

It is recorded as an override. That is ≥ the honest 5 s Hold to end in total effort, with a cost: pausing all alarms. It is never more than 2 taps + 3 s, and it has no waiting period or paywall. It replaces the four inconsistent holds (3 s disarm, 5 s Desk override, 3 s blocking unlock, 5 s end).

**Exceptions in Plan.**
- A Creator window inside Deep Work appears as a **notch on the parent's bar**, indented beneath it: "Creator window · inside Deep Work · 11:00–11:15".
- The editor defaults to "inside" when the new window falls fully within a restriction commitment. "Replace for this time" is the secondary option.
- No new destination is needed: exceptions are edited from their parent's row.
