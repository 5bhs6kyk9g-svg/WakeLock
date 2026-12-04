# LOCK IN — Contextual Guidance Copy System

Prepared 4 Dec 2026 for the WakeLock / LOCK IN exploration. **Status: PROPOSED copy.** Nothing here is implemented. The surfaces it targets are a mix of existing, untested and proposed features (see FEASIBILITY.md). The owner's lines from ADDENDUM 2 are the **primary** copy for their moments. Everything else is an alternative or a supporting line.

**Defining principle:** make discipline the default. Guidance does not motivate. It tells the person the one physical or digital change to make to their environment right now, and the system has already done the rest.

Character counts in the tables are computed from the sample text shown, with sample values filled in (times such as `4:00 AM`, app names such as `Instagram`). Budget for the longest realistic value: a time can be `10:30 PM` (8 characters), and app names over 12 characters fall back to "This app".

---

## 1. Style guide

### 1.1 Voice

- **Calm, direct, deliberate, minimal.** Short declarative sentences or imperatives. One idea per line.
- **Second person, present tense.** "Take your seat." not "It's time for you to go and sit down."
- **The phone speaks as an object only once:** at lights out ("Place me outside your room…"). The owner chose this line, and it works because it is rare. Do not spread the "me" voice to other moments.
- **Every line carries an action** the person can take in the next minute, usually a change to their physical surroundings (phone location, lights, desk, water, daylight) or to the digital ones (apps locked, notifications held).
- **No praise inflation.** Completion is acknowledged, not celebrated: "Another promise kept." is the ceiling.
- **No shame.** Missed and broken states state the fact, then the next action. They never use words that judge the person.
- **Truthful.** Only state what the system observed or the person confirmed. Scheduled time is not completed time. Arming is not delivery. Blocking is not productivity.

### 1.2 Mechanics

- Sentence case. Full stops on full sentences, none on labels or buttons.
- **No exclamation marks** anywhere in our copy, and no emoji.
- Use the middle dot ` · ` to join status fragments ("Alarm armed · 4:00 AM").
- Times follow the device locale (12 h or 24 h), with tabular numerals. Use `4:00 AM`, never `4am` or `04:00 hrs`.
- Durations: `1h 24m` in prose and `1:24:36` in countdowns. Never write "mins".
- Names of things are capitalised as proper nouns: **Sleep Lock, Wake Lock, Desk Lock, Deep Work, Creator window, Lights out, Wind down, Evening review**. Strictness levels are **Flexible / Committed / Locked In**.
- Buttons are verbs: `Arm now`, `Hold to end`, `Back to sleep`, `Return to Deep Work`, `Open WakeLock`.

### 1.3 Word list

| Use | Avoid | Why |
|---|---|---|
| commitment, commit | goal, challenge, quest, mission (in UI) | A commitment is a contract with yourself; a "challenge" is a game |
| lock in, locked in | crush it, beast mode, grind, hustle, smash, dominate, savage | Aggression and clichés break the tone |
| lights out | sleep tight, sweet dreams, nap time | Too soft or childish |
| wind down | chill, relax mode | Imprecise |
| take your seat, desk | get to work, no excuses | "No excuses" shames the person |
| complete, kept, done | nailed it, crushed it, legend, 🔥 | Reward inflation |
| missed | failed, broke, slipped up, lazy, weak, cheat day | Shame |
| reset, begin again | streak lost, you lost everything | Loss framing |
| locked, unavailable until 6:00 AM | blocked forever, impossible to open, unbreakable | Must be true (revocation is always possible) |
| armed (iPhone alarm scheduled) | guaranteed, will wake you, Watch ready | Arming is verifiable; delivery and Watch connectivity are not |
| scheduled sleep / sleep opportunity | you slept 8h | Unless Health data actually says so |
| focus time completed (the block ran) | productive hours, deep work done | Blocking does not prove work |
| confirmed on Mac | you are at your desk | Desk Lock verifies a code or presence signal, not a person in a chair |
| emergency exit | cheat, give up, quit | Safety is never framed as failure |
| rest day | day off from discipline, skip day | A rest day is part of the plan |

### 1.4 Truth rules for status copy

| State | Allowed | Never |
|---|---|---|
| iPhone AlarmKit alarm scheduled | "Alarm armed · 4:00 AM" | "Watch alarm ready", "You will wake at 4:00" |
| Watch | "Silent alarm on your wrist if your Watch is nearby" (onboarding/explainer only) | Any live "Watch connected" status (not verifiable) |
| Watch Stop pressed | "Stop silences one pulse. Get up and hold I'M UP." | "Alarm stopped" |
| Desk Lock confirmed (TOTP/QR or signed LAN presence) | "Confirmed on Mac at 4:08" | "You're at your desk", "Working" |
| Restriction window ran to its end | "Deep Work complete · 1h 50m" | "1h 50m of deep work done" |
| Bedtime passed | "Lights out at 10:30 PM. Sleep opportunity 7h 30m" | "You went to bed at 10:30" (unless Health confirms) |
| Screen Time authorization missing | "Blocking is off" | "Blocking paused" (implies it will resume by itself) |

---

## 2. Surfaces and character budgets

Apple specifies sizes in points, not characters. These are working budgets for English, set at roughly 70% of the space so that German and French (about 30% longer) still fit. Check every final line in the largest standard Dynamic Type size.

| Surface | Slot | Budget (chars) | Notes |
|---|---|---|---|
| **Home** (Today) | Hero numeral / state label | 24 | e.g. `LIGHTS OUT IN 0:42:18` |
| | Guidance line | 60 | One line in the sans, below the hero |
| | Daily philosophy | 160 | Serif, optional, from PHILOSOPHY.md only |
| **Live Activity**, Lock Screen | Label (small caps) | 16 | `WIND DOWN` |
| | Headline | 28 | Countdown or state |
| | Guidance | 50 per line, 2 lines max (90) | |
| | Status row | 36 | `Wake 4:00 AM · Alarm armed` |
| **Dynamic Island**, compact | Leading / trailing | 6 each | Glyph plus timer, e.g. moon `0:42` |
| | Minimal | 5 | Glyph or `0:42` |
| **Dynamic Island**, expanded | Leading / trailing | 12 each | |
| | Center | 24 | |
| | Bottom | 45 (1 line) | Guidance |
| **Widget**, small (systemSmall) | Lines | 16 per line, 4 lines | |
| **Widget**, medium | Line | 32; guidance 60 on 2 lines | |
| **Lock Screen widget**, rectangular | Lines | 20 per line, 3 lines | |
| **Lock Screen widget**, inline | Single line | 20 | With an SF Symbol |
| **Lock Screen widget**, circular | Gauge plus 4 characters | 4 | `4:00` or a ring |
| **Notification** | Title | 32 | Avoid a subtitle |
| | Body | 110 | 2–4 visible lines |
| **Alarm alert** (AlarmKit `AlarmPresentation.Alert`) | Title | 24 | Plus a stop button and an optional secondary button |
| | Button labels | 12 | System alert: `Stop` (ends one pulse only) and secondary `Open` (`OpenWakeLockIntent`). `I'M UP` is in-app only, never on the alert |
| **Blocking shield** (`ShieldConfiguration`) | Title | 32 (wraps to 2 lines) | System font only, no custom layout |
| | Subtitle | 110 | |
| | Primary button | 20 | **Two buttons maximum** (primary, secondary) |
| | Secondary button | 20 | On iOS 26.4+ it can open a submenu of up to 3 items |
| | Submenu item | 24 | iOS 26.4+ only; fall back to no submenu |
| **Apple Watch** complication / Smart Stack | Line | 12–16 | |
| **Mac** menu bar | Item | 14 | `Deep 1:24:36` |
| Commitment transition (full-screen, in app) | Headline / line | 28 per line, 2 lines / 60 | |

**Shield note:** the brief mentions "2–3 buttons". `ShieldConfiguration` has exactly two button labels. The "third" choice is only possible as a submenu under the secondary button on iOS 26.4+. All shield copy below uses two buttons, with the submenu marked as optional.

---

## 3. Owner's lines: fit check

The owner's lines are used **verbatim** on every surface where they fit. Where a line is over budget, the table gives the shortest faithful variant, and the variant always keeps the owner's words in the same order.

| Moment | Owner line | Chars | Over budget on | Short variant for that surface |
|---|---|---|---|---|
| Wind down | `Prepare your environment for tomorrow.` | 38 | Notification title (32), inline (20), small widget per line (16) | Notification: title `Wind down`, body = owner line. Inline: `Wind down · 10:30`. Small widget: owner line wrapped over 3 lines (fits 4×16) |
| Lights out | `Place me outside your room, plug me in and go to sleep.` | 55 | DI bottom (45), notification title, small widget, rectangular, LA guidance 1 line (fits on 2) | DI bottom: `Place me outside. Plug me in. Sleep.` (36). Rectangular: `Phone outside` / `Plug in. Sleep.` / `Armed · 4:00 AM` |
| Wake | `Feet on the floor. The day has begun.` | 37 | Alarm alert title (24), notification title | Alert title: `Feet on the floor.` (18); the second sentence goes on the after-wake Live Activity |
| Desk Lock | `You made a commitment. Take your seat.` | 38 | Notification title, DI center (24), inline | Title `Take your seat.` + body `You made a commitment. Desk by 4:10.` Inline: `Desk by 4:10` |
| Focus | `One task. Undivided attention.` | 30 | Inline (20), DI center (24) | `One task.` (9) |
| Creator | `Create. Publish. Leave.` | 23 | Inline (20) | Inline: `Creator · 0:14`. Keep the full line everywhere else |
| Blocked app | `You chose something more important.` | 35 | Shield title (32) by 3 characters | **Recommended:** keep it as the shield title (it wraps to 2 lines) and put the facts in the subtitle. Fallback: title `{App} is locked`, subtitle starts with the owner line |
| Completed | `Another promise kept.` | 21 | None | — |
| Evening review | `Did your actions reflect your ambitions?` | 40 | Notification title, small widget per line | Title `Evening review` + body = owner line |

---

## 4. Environment-design key

Each line in section 5 is tagged with the principle it applies. Concepts from James Clear's *Atomic Habits* are cited **by name only**; the book is copyrighted and is not quoted. Other tags name standard behavioural-science concepts.

| Tag | Principle | Source (by name) | How the copy uses it |
|---|---|---|---|
| **OBV** | Make it obvious (cue design) | Clear, 1st Law | Name the exact next cue: time, place, object |
| **INV** | Make it invisible (cue removal) | Clear, 1st Law inversion | Physically remove the cue: phone out of the room, apps locked |
| **EASY** | Make it easy / prime the environment | Clear, 3rd Law; "prime the environment" | Prepare tonight what tomorrow needs |
| **HARD** | Make it difficult (add friction) | Clear, 3rd Law inversion | Hold-to-end, waiting periods, distance between bed and phone |
| **SAT** | Make it satisfying (immediate completion signal) | Clear, 4th Law; habit tracking | A calm completion line plus a mark, with no confetti |
| **COMMIT** | Commitment device / precommitment | Clear ("commitment device"); Ulysses contract (Elster) | Decide while clear-headed and let the system enforce it later |
| **II** | Implementation intention ("At [time] I will [act] in [place]") | Gollwitzer; Clear's "implementation intention" | Copy names the time and place: "Desk by 4:10." |
| **STACK** | Habit stacking | Clear | "After the alarm: water, daylight, desk." |
| **2MIN** | Two-minute rule / decisive moment | Clear | Reduce the start to one physical act: "Take your seat." |
| **NMT** | Never miss twice | Clear | Missed and broken states point at the very next occurrence |
| **ID** | Identity-based habits | Clear | "Another promise kept." frames each act as evidence |
| **DEF** | Defaults / choice architecture | Thaler and Sunstein (by name) | Suggested schedules and pre-set blocks; decide once |

---

## 5. Moments

Each moment lists: the **trigger** (and its status), the **primary** line, the **alternatives**, copy for each surface, the **action**, and the principle tags.

### 5.1 Home (Today): contextual guidance line

Home shows one hero state, one guidance line and the next commitment, with philosophy optional below. The guidance line changes with state.

| Home state | Hero | Guidance line | Chars | Tags |
|---|---|---|---|---|
| Evening, before wind down | `LIGHTS OUT IN 2:14:00` | `Wind down starts at 9:30 PM. Tomorrow: wake 4:00 AM.` | 21 | OBV, II |
| Wind down | `LIGHTS OUT IN 0:42:18` | `Prepare your environment for tomorrow.` | 21 | EASY |
| Lights out | `LIGHTS OUT` | `Place me outside your room, plug me in and go to sleep.` | 10 | INV, HARD |
| Alarm not armed (any time) | `ALARM NOT ARMED` | `Tomorrow's 4:00 AM alarm is not armed. Arm it now.` | 15 | COMMIT |
| After wake | `DESK BY 4:10` | `Water. Daylight. Desk by 4:10.` | 12 | STACK, II |
| Deep Work | `1:24:36` | `One task. Undivided attention.` | 7 | INV |
| Creator window | `0:14:20` | `Create. Publish. Leave.` | 7 | HARD |
| Free time | `NEXT · 7:00 PM` | `Nothing scheduled until 7:00 PM. Unrestricted.` | 14 | OBV |
| Day done | `ALL KEPT` | `Another promise kept. Wind down at 9:30 PM.` | 8 | SAT, ID |
| Environment readiness (pre-bed check) | `READY FOR TOMORROW` | `Alarm armed · Blocks scheduled · Mac paired` | 18 | OBV, COMMIT |
| Readiness, one item missing | `1 THING NOT READY` | `Mac not paired. Desk Lock cannot confirm 4:10.` | 17 | OBV |

### 5.2 Wind down start

**Trigger:** the start of the wind-down window, e.g. 30–60 minutes before lights out. *Status: bedtime countdown Live Activity IMPLEMENTED · UNTESTED (v1.2); progressive app restriction PROPOSED.*

**Primary (owner):** `Prepare your environment for tomorrow.`
**Alternatives:**
- A: `Dim the lights. Phone charging outside the room in 30 minutes.` (62): Home and LA only (over the DI budget).
- B: `Lay out what tomorrow needs. Then screens down.` (47)
- C: `Set out tomorrow. Then dim the lights.` (38)

| Surface | Copy | Chars |
|---|---|---|
| Notification title | `Wind down` | 9 |
| Notification body | `Prepare your environment for tomorrow. Lights out at 10:30 PM.` | 62 |
| Live Activity label | `WIND DOWN` | 9 |
| Live Activity headline | `Lights out in 0:30:00` | 21 |
| Live Activity guidance | `Prepare your environment for tomorrow.` | 38 |
| Live Activity status | `Wake 4:00 AM · Alarm armed` | 26 |
| DI compact | moon glyph + `0:30` | 4 |
| DI expanded bottom | `Prepare your environment for tomorrow.` | 38 |
| Widget small | `WIND DOWN` / `Lights out` / `10:30 PM` | — |
| Lock Screen inline | `Wind down · 10:30` | 17 |
| Watch | `Wind down · 0:30` | 16 |

**Action:** set out clothes, water and the desk, and dim the lights. Social and entertainment apps get progressively less available (PROPOSED).
**Tags:** EASY (prime the environment), OBV, STACK.
**Optional philosophy pairing:** CF-01, LZ-01, FR-06, EP-06.

### 5.3 Wind down in progress (mid-countdown, optional single nudge at T-10)

| Surface | Copy | Chars | Tags |
|---|---|---|---|
| Notification (T-10) title | `Lights out in 10 minutes` | 24 | OBV |
| Notification body | `Charger goes outside the room. Alarm armed for 4:00 AM.` | 55 | INV, COMMIT |
| LA guidance (T-10) | `Charger outside the room. Lights out at 10:30.` | 46 | INV |
| Alt | `Last messages now. Then the phone leaves the room.` | 50 | HARD |

### 5.4 Lights out transition

**Trigger:** bedtime reached. *Status: countdown LA IMPLEMENTED · UNTESTED; the transition state is PROPOSED. A Live Activity is limited to 8 h active and +4 h on the Lock Screen, so the overnight state must be chained (FEASIBILITY §6).*

**Primary (owner):** `Place me outside your room, plug me in and go to sleep.`
It **must** appear with the next wake time and the **arming** status (AlarmKit scheduled alarm, which is verifiable). Never show Watch delivery or connectivity.

**Alternatives:**
- A: `Phone outside. Charger in. Lights out.` (38)
- B: `Lights out. Phone outside the room.` (35)
- C: `Outside the room. Plugged in. Asleep.` (37)

| Surface | Copy | Chars |
|---|---|---|
| Live Activity label | `LIGHTS OUT` | 10 |
| Live Activity guidance (2 lines) | `Place me outside your room, plug me in and go to sleep.` | 55 |
| Live Activity status | `Wake 4:00 AM · Alarm armed` | 26 |
| Live Activity status (not armed) | `Wake 4:00 AM · Alarm NOT armed` | 30 |
| DI compact | moon glyph + `4:00` | 4 |
| DI expanded center | `Lights out` | 10 |
| DI expanded bottom | `Place me outside. Plug me in. Sleep.` | 36 |
| DI expanded trailing | `Armed 4:00` | 10 |
| Notification title | `Lights out` | 10 |
| Notification body | `Place me outside your room, plug me in and go to sleep. Alarm armed · 4:00 AM.` | 78 |
| Lock Screen rectangular | `Phone outside` / `Plug in. Sleep.` / `Armed · 4:00 AM` | — |
| Widget medium | `Lights out` / `Place me outside your room, plug me in and go to sleep.` / `Wake 4:00 AM · Alarm armed` | — |
| Home | Owner line, plus `Wake 4:00 AM · Alarm armed · Sleep opportunity 5h 30m` | 53 |

**Action:** carry the phone out of the bedroom and plug it in. Its distance from the bed becomes the friction that makes getting up necessary.
**Tags:** INV (the cue leaves the room), HARD (distance between bed and phone), COMMIT.
**Charging check (PROPOSED):** if the phone is not charging 10 minutes after lights out, show `Not charging. Plug me in outside the room.` (42). Charging state is readable. Location ("outside the room") is **not**, so never claim to know it.

### 5.5 Alarm not armed (critical; any time before bedtime)

**Trigger:** the evening readiness check finds no scheduled AlarmKit alarm for the next wake commitment, or the alarm permission is denied. *Status: arming state readable via AlarmKit; check PROPOSED.*

| Surface | Copy | Chars | Tags |
|---|---|---|---|
| Notification title (time-sensitive) | `Alarm not armed` | 15 | OBV |
| Notification body | `Tomorrow's 4:00 AM alarm is not armed. Open WakeLock to arm it.` | 63 | COMMIT |
| Home banner | `Alarm not armed. Arm 4:00 AM now.` | 33 | OBV |
| Button | `Arm now` | 7 | 2MIN |
| LA status (bedtime) | `Wake 4:00 AM · Alarm NOT armed` | 30 | OBV |
| Permission denied variant | `Alarms are off for WakeLock in Settings. Turn on to arm 4:00 AM.` | 64 | OBV |
| Button (permission) | `Open Settings` | 13 | — |

Use warning colour only here. There is no second reminder unless the state is still unresolved at lights out.

### 5.6 Alarm ringing

**Trigger:** the AlarmKit alert fires (silent pulse chain on the wrist; audible escalation optional). *Status: IMPLEMENTED · TESTED (v1.0 silent chain); escalation UNTESTED.*

| Surface | Copy | Chars | Tags |
|---|---|---|---|
| Alert title | `Feet on the floor.` | 18 | 2MIN |
| Alert title alt | `Wake Lock · 4:00 AM` | 19 | OBV |
| Stop button (AlarmKit system alert) | `Stop` | 4 | — · ends this pulse only; the next pulse follows within 5 s |
| Secondary button (AlarmKit system alert) | `Open` | 4 | — · opens WakeLock to the ringing Home (`OpenWakeLockIntent`) |
| In-app end control (ringing Home, not the alert) | `Hold to end · I'M UP` (5 s hold) | 20 | — · I'M UP exists only inside the app |
| LA during alarm, guidance | `Stand up. Walk to your phone. Hold I'M UP.` | 42 | HARD |
| Watch Stop explainer (in-app, onboarding; not live) | `Stop on your Watch silences one pulse. The alarm continues until you hold I'M UP.` | 81 | HARD |
| Escalation pending (if enabled) | `Sound starts at 4:05 if not dismissed.` | 38 | HARD |

Alternatives for the alert title: `Out of bed.` (11), `Stand up.` (9). Do not show philosophy on the alarm alert.

### 5.7 After wake

**Trigger:** I'M UP held (an observed event). *Status: I'M UP IMPLEMENTED · TESTED; the after-wake state is PROPOSED.*

**Primary (owner):** `Feet on the floor. The day has begun.`
**Supporting line (brief example):** `Water. Daylight. Desk by 4:10.`
**Alternatives:** `Out of the room. Lights on.` (27) · `Stand up. Lights on. Leave the room.` (36)

| Surface | Copy | Chars |
|---|---|---|
| Transition headline | `Feet on the floor. The day has begun.` | 37 |
| Transition line | `Water. Daylight. Desk by 4:10.` | 30 |
| LA label | `MORNING` | 7 |
| LA headline | `Desk in 0:10:00` | 15 |
| LA guidance | `Water. Daylight. Desk by 4:10.` | 30 |
| DI compact | sun glyph + `4:10` | 4 |
| DI expanded bottom | `Water. Daylight. Desk by 4:10.` | 30 |
| Rectangular | `Up · 4:01 AM` / `Water. Daylight.` / `Desk by 4:10` | — |
| Notification (only if the app is not opened within 2 min) title | `The day has begun` | 17 |
| Notification body | `Water. Daylight. Desk by 4:10.` | 30 |

**Tags:** STACK (water, then daylight, then desk), II, EASY (the desk was prepared during wind down).
**Pairing:** MA-01, TH-01, FR-04.

### 5.8 Desk Lock

*Status: Desk Lock IMPLEMENTED · UNTESTED (v1.2, never compiled). Confirmation = a TOTP/QR code read from the Mac, or signed LAN presence (DESK_LOCK.md). Copy says "confirmed on Mac", never "at your desk".*

**Pending** (from wake until the desk deadline). **Primary (owner):** `You made a commitment. Take your seat.`
Alternatives: `Desk by 4:10. Confirm on your Mac.` (34) · `Take your seat.` (15)

| Surface | Copy | Chars |
|---|---|---|
| LA headline | `Desk by 4:10` | 12 |
| LA guidance | `You made a commitment. Take your seat.` | 38 |
| DI compact | desk glyph + `4:10` | 4 |
| DI expanded center | `Take your seat.` | 15 |
| Notification title (T-2 min) | `Take your seat.` | 15 |
| Notification body | `You made a commitment. Desk by 4:10. Confirm on your Mac.` | 57 |
| Mac menu bar | `Desk 4:10` | 9 |
| Mac popover | `Confirm you're here to start Deep Work.` | 39 |
| Mac button | `I'm at my desk` | 14 |

**Arrived** (confirmed): `Confirmed on Mac at 4:08. Deep Work begins at 4:10.` (51). Short form: `Confirmed · 4:08` (16). Tags: SAT, ID.

**Missed** (no confirmation by the deadline + grace):
| Surface | Copy | Chars |
|---|---|---|
| Notification title | `Desk commitment missed` | 22 |
| Notification body | `Deep Work still runs to 6:00 AM. Sit down now and confirm on your Mac.` | 70 |
| Home | `Desk commitment missed. Deep Work still runs to 6:00.` | 53 |
| Alt | `Sit down now. 1h 40m of the block remains.` | 42 |

**Tags:** II (place and time), 2MIN (the act is sitting down), NMT. No escalating reminders after the first missed notice.

### 5.9 Deep Work

*Status: Focus/Work Lock with FamilyControls IMPLEMENTED · UNTESTED; needs the distribution entitlement.*

**Primary (owner):** `One task. Undivided attention.`

| Phase | Surface | Copy | Chars | Tags |
|---|---|---|---|---|
| Start | Transition headline | `Deep Work · until 6:00 AM` | 25 | II |
| Start | Transition line | `One task. Undivided attention.` | 30 | INV |
| Start | Restriction summary | `Messages allowed. Social and entertainment locked.` | 50 | INV |
| Start | Alt line | `Name the one task. Everything else waits.` | 41 | 2MIN |
| Start | Notification title (if not in app) | `Deep Work has begun` | 19 | OBV |
| Start | Notification body | `One task. Undivided attention. Until 6:00 AM.` | 45 | INV |
| Running | LA label / headline | `DEEP WORK` / `1:24:36` | — | — |
| Running | LA guidance | `One task. Undivided attention.` | 30 | INV |
| Running | LA status | `Next: Creator window · 6:00 AM` | 30 | OBV |
| Running | DI compact | focus glyph + `1:24` | 4 | — |
| Running | DI expanded bottom | `One task. Undivided attention.` | 30 | — |
| Running | Mac menu bar | `Deep 1:24:36` | 12 | — |
| Running | Watch | `Deep Work · 1:24` | 16 | — |
| Midpoint (LA text only; no notification) | LA guidance | `Halfway. Stay with the same task.` | 33 | OBV |
| Midpoint alt | LA guidance | `Still the same task.` | 20 | — |
| Last 10 min | LA guidance | `Ten minutes. Write down where to resume.` | 40 | EASY |
| End | Transition headline | `Deep Work complete · 1h 50m` | 27 | SAT |
| End | Transition line | `Another promise kept.` | 21 | SAT, ID |
| End | Alt line | `Block complete. Write the next step, then stand up.` | 51 | EASY |
| Early exit | Sheet title | `End Deep Work early?` | 20 | HARD |
| Early exit | Sheet body | `Ending now leaves 48 minutes unused. Social stays locked until 6:00 AM.` | 71 | HARD |
| Early exit | Button | `Hold to end` | 11 | HARD |
| Early exit | Secondary | `Return to Deep Work` | 19 | — |
| Early exit | Reason chips | `Done early` · `Plans changed` · `Not today` | — | — |
| After early exit | Line | `Ended at 5:12 AM. Next: Creator window at 6:00 AM.` | 50 | NMT |
| Emergency exit | Sheet body | `Emergency exit ends this commitment's restrictions now. It is logged.` | 69 | — |
| Emergency exit | Button (hold 5 s) | `Emergency exit` | 14 | — |

"Social stays locked" in the early-exit sheet assumes the "most restrictive wins" or scoped-exception model (ARCHITECTURE.md). Show the line only if it is true for that block.

### 5.10 Creator window

*Status: native-app Creator window (time-boxed un-shield) HIGH-CONFIDENCE; in-app web Creator Mode NEEDS PROOF OF CONCEPT. The window is a scoped exception inside its parent commitment, so it only lifts the shield on the selected social apps (ADDENDUM 2).*

**Primary (owner):** `Create. Publish. Leave.`

| Phase | Surface | Copy | Chars | Tags |
|---|---|---|---|---|
| Start | Transition headline | `Creator window · 15 minutes` | 27 | II |
| Start | Transition line | `Create. Publish. Leave.` | 23 | HARD |
| Start | Notification title | `Creator window open` | 19 | OBV |
| Start | Notification body | `Create. Publish. Leave. Instagram and TikTok open until 6:15 AM.` | 64 | OBV |
| Start | Alt line | `15 minutes. Publish, reply, leave.` | 34 | 2MIN |
| Running | LA label / headline | `CREATOR` / `0:14:20` | — | — |
| Running | DI compact | pen glyph + `0:14` | 4 | — |
| Running | DI expanded bottom | `Create. Publish. Leave.` | 23 | — |
| Running | Inline | `Creator · 0:14` | 14 | — |
| Two minutes left | LA guidance | `Two minutes. Finish the post.` | 29 | OBV |
| End | Transition / notification title | `Creator window closed` | 21 | — |
| End | Body | `Social is locked again until 7:00 PM.` | 37 | INV |
| End, if published (only if the person confirms; we cannot see the post) | Line | `Published. Another promise kept.` | 32 | SAT |
| End alt | Line | `Window closed. Back to Deep Work until 8:00 AM.` | 47 | OBV |

### 5.11 Blocking shields, per mode

`ShieldConfiguration` gives a title, subtitle, primary and secondary button, icon and colours. There are no custom fonts. On iOS 26.4+ the secondary button can open a submenu of up to 3 items. The subtitle can include a time read from the App Group at render time (HIGH-CONFIDENCE; the extension has no network). The **primary** button is always the calm way out (`.close`).

**Owner line on every shield:** `You chose something more important.`

**Sleep Lock shield**
| Field | Copy | Chars |
|---|---|---|
| Title | `You chose something more important.` | 35 |
| Subtitle | `Lights out until 4:00 AM. Put me outside your room and sleep.` | 61 |
| Primary | `Back to sleep` | 13 |
| Secondary | `Emergency access` | 16 |
| Alt subtitle | `Instagram opens again at 4:00 AM. Wake is armed.` | 48 |

**Focus (Deep Work) shield**
| Field | Copy | Chars |
|---|---|---|
| Title | `You chose something more important.` | 35 |
| Subtitle | `Instagram is locked until 6:00 AM. One task. Undivided attention.` | 65 |
| Primary | `Return to Deep Work` | 19 |
| Secondary | `Other options` | 13 |
| Submenu (26.4+) | `Wait 5 minutes` · `End Deep Work` · `Emergency access` | — |
| Alt subtitle (brief) | `You chose to focus. Instagram is unavailable until 6:00 AM.` | 59 |

**Creator window, native app outside the window** (social not part of the current window)
| Field | Copy | Chars |
|---|---|---|
| Title | `You chose something more important.` | 35 |
| Subtitle | `Your next Creator window opens at 6:00 PM. Create. Publish. Leave.` | 66 |
| Primary | `Close` | 5 |
| Secondary | `Open Creator Mode` | 17 |

The secondary button works only where opening our app from a shield is supported (iOS 26.5+, NEEDS PROOF OF CONCEPT). Otherwise use `Close` only.

**Web domain shield (Safari)**: Title `You chose something more important.` · Subtitle `instagram.com is locked until 6:00 AM.` (38)

**Fallback title** (if the owner line is truncated at a large text size): `Instagram is locked` (19), with the subtitle starting `You chose something more important.`

**Tags:** INV, HARD, COMMIT. **Never** use the words "caught", "again?", "really?", or any count of attempts in the shield.

### 5.12 Completed commitment

**Primary (owner):** `Another promise kept.`
Use it for each observed completion (I'M UP, Desk confirmed, block ran to its end). Do not use it for a scheduled block that was not observed.

| Surface | Copy | Chars |
|---|---|---|
| Transition line | `Another promise kept.` | 21 |
| Notification (only if the app is closed) title | `Deep Work complete` | 18 |
| Notification body | `Another promise kept. Next: Creator window at 6:00 AM.` | 54 |
| Widget small | `KEPT` / `3 of 4 today` | — |
| Watch | `Kept · 3/4` | 10 |

Alternatives (rotate rarely): `Kept.` (5) · `Done as decided.` (16)
**Tags:** SAT (immediate, quiet), ID (evidence for the identity).
A muted green mark is the only visual. No confetti, no sound beyond a single haptic.

### 5.13 Missed commitment (no shame; next action)

| Surface | Copy | Chars | Tags |
|---|---|---|---|
| Home line | `Missed 4:10 Desk Lock. Next: Deep Work continues to 6:00 AM.` | 60 | NMT |
| Notification title | `Commitment missed` | 17 | — |
| Notification body | `Deep Work at 9:00 AM is next. Choose a replacement block if you need one.` | 73 | NMT, II |
| Button | `Schedule replacement` | 20 | 2MIN |
| Alt A | `Missed. Next: Deep Work at 9:00 AM.` | 35 | NMT |
| Alt B | `Commitment missed. Choose the next one.` | 39 | NMT |

One notice per missed commitment, never repeated. Adherence copy says "missed", never "failed".

### 5.14 Streak broken

| Surface | Copy | Chars | Tags |
|---|---|---|---|
| Progress line | `Streak reset. The next one counts.` | 34 | NMT |
| Alt | `Begin again tomorrow at 4:00 AM.` | 32 | NMT, II |
| Alt | `12 of the last 14 kept. Next: 4:00 AM.` | 38 | ID (pattern over a single day) |
| Pairing | AR-01, EP-15, MA-17 | — | — |

No notification is sent for a broken streak. It is shown only in Progress and on Home the next morning. The third alternative is preferred, because it shows the long pattern rather than the single break.

### 5.15 Evening review (new moment)

**Trigger:** after the last commitment of the day and before wind down (default 20 minutes before wind down). Optional and off by default for "alarm-only" users. *Status: PROPOSED.*

**Primary (owner):** `Did your actions reflect your ambitions?`
**Alternatives:** `One line. What will you change tomorrow?` (40) · `What did you keep today? What will you keep tomorrow?` (53)

| Surface | Copy | Chars |
|---|---|---|
| Notification title | `Evening review` | 14 |
| Notification body | `Did your actions reflect your ambitions? 3 of 4 commitments kept.` | 65 |
| Review screen headline | `Did your actions reflect your ambitions?` | 40 |
| Review summary (observed only) | `Wake 4:01 · Desk 4:08 · Deep Work complete · Creator ended 6:15` | 63 |
| Review input prompt | `One line for tomorrow.` | 22 |
| Response chips | `Yes` · `Partly` · `Not today` | — |
| After submit | `Noted. Wind down at 9:30 PM.` | 28 |
| Widget small | `REVIEW` / `Did your actions` / `reflect your` / `ambitions?` | — |

**Action:** one line of reflection, then move on to wind down. The review hands off to section 5.2.
**Tags:** SAT (end-of-day tally), ID, II (the "one line for tomorrow" becomes tomorrow's implementation intention).
**Pairing:** SE-13, SE-14, FR-05, CF-02, MA-14. The review is **not** scored. Responses are private and never shown back as a judgement.

### 5.16 Permission revoked or missing

*Revocation can only be detected the next time our code runs (FEASIBILITY). Copy states the consequence and gives one fix.*

| Case | Surface | Copy | Chars |
|---|---|---|---|
| Screen Time access removed | Home banner | `Blocking is off. Screen Time access was removed.` | 48 |
| | Button | `Restore access` | 14 |
| | Notification title | `Blocking is off` | 15 |
| | Notification body | `Screen Time access was removed, so tonight's Sleep Lock will not run. Restore it in WakeLock.` | 93 |
| Alarms permission off | Banner | `Alarms off for WakeLock. Tomorrow's 4:00 AM is not armed.` | 58 |
| Notifications off | Settings row | `Notifications off. Wind down and Desk reminders won't appear.` | 61 |
| Mac unpaired / unreachable | Banner | `Mac not paired. Desk Lock cannot confirm 4:10.` | 46 |
| | Button | `Pair Mac` | 8 |
| Health access off (bedtime data) | Progress note | `Bedtime shows as scheduled only. Health access is off.` | 54 |

Never write "you disabled" or "you removed". Use the passive "was removed", because the cause may be iOS or an update.
**Tags:** OBV, COMMIT.

### 5.17 Weekend / rest day

| Surface | Copy | Chars | Tags |
|---|---|---|---|
| Home line | `Rest day. Sleep schedule holds.` | 31 | DEF |
| Home alt | `Rest day. Bedtime 10:30 PM, wake 7:00 AM.` | 41 | II |
| Wind-down notification body | `Rest day tomorrow. Same lights out, wake 7:00 AM.` | 49 | DEF |
| Morning (no Desk Lock) | `No desk today. Daylight first.` | 30 | EASY |
| Sunday planning prompt | `Plan the week. Twenty minutes.` | 30 | II |
| Pairing | SE-11, CF-05 | — | — |

A rest day is never called a "break from discipline". It is part of the schedule.

### 5.18 Travel / time zone change / DST

| Case | Surface | Copy | Chars | Tags |
|---|---|---|---|---|
| New time zone detected | Banner | `New time zone. Wake time is 4:00 AM local.` | 42 | OBV |
| | Buttons | `Keep local time` · `Keep home time` | — | DEF |
| | Notification title | `Time zone changed` | 17 | OBV |
| | Notification body | `Check tomorrow's wake time: 4:00 AM local. Alarm armed.` | 55 | COMMIT |
| Large shift (≥3 h) | Line | `Large time shift. Consider a later wake for two days.` | 53 | EASY |
| DST change tonight | Line | `Clocks change tonight. Wake stays 4:00 AM local.` | 48 | OBV |
| Pairing | EP-03 | — | — | — |

Always restate the arming status after a time change, because a re-schedule may have occurred.

---

## 6. Notification budget

- **At most 4 guidance notifications a day** in total, excluding the alarm and critical state warnings: wind down, Desk (T-2), evening review, plus one completion if the app is closed.
- Live Activities carry the countdowns. Notifications never repeat what a visible Live Activity already says.
- Midpoint and two-minute lines live **only** in the LA and the DI. They never generate a notification.
- Missed and broken states: one notice, never repeated, never escalated.
- Time-sensitive interruption level is used only for "Alarm not armed" and "Blocking is off" on a night with a Sleep Lock.

---

## 7. Philosophy pairing (optional, from PHILOSOPHY.md only)

| Moment | Suggested entry IDs |
|---|---|
| Wind down | CF-01, LZ-01, FR-06, EP-06, WJ-03 |
| Lights out (Home only, not the LA) | MO-01, SE-16 |
| After wake | MA-01, MA-02, TH-01, TH-02, FR-04 |
| Desk Lock | MA-18, EM-01, WJ-04 |
| Deep Work | MA-06, MA-12, SE-08, SE-P2 |
| Creator window | EP-13, AR-02, NI-04, CF-03, EP-09 |
| Missed / streak | MA-10, MA-17, EP-15, AR-01 |
| Evening review | SE-13, SE-14, FR-05, CF-02, MA-14 |
| Rest day | SE-11, CF-05 |

Philosophy never appears on the alarm alert, a shield, the Dynamic Island, a notification, or the inline or circular Lock Screen widgets.

---

## 8. QA checklist for any new line

1. Does it prompt one physical or digital action in the next minute?
2. Is every factual claim observed or confirmed (arming yes, Watch delivery no, desk presence = "confirmed on Mac")?
3. No `!`, no emoji, nothing from the avoid list, no shame, no praise beyond "Another promise kept."
4. Within the surface budget, with the longest realistic time and app name?
5. If the line uses the owner's wording, is it verbatim, or the documented short variant?
6. Does it still read correctly if the person is not the stereotypical audience (no gendered language in our copy)?
7. Does it name the next occurrence, not the past failure (NMT)?
