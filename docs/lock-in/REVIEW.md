# LOCK IN / WakeLock: independent customer review

File UbA3K4rpzwdduaT1AcSQWE · reviewer read only the flow index (63:274) and the screens. No designer reports were read. Nothing in Figma was edited.

**What I looked at (about 50 frames at 1x):**
- D1 Today: 01–08
- D1 Plan: 09
- D1 Sleep: S01
- D1 Alarm and Emergency: S07, S08, S09a, S09b
- D1 Desk Lock: S12, S13, S14
- D1 Focus: S17, S18b, S18c, S19
- D1 Failures and readiness: F3, F5, S3
- D1 Creator: C1a, C5
- D1 Progress and review: P1, P5
- D1 Onboarding: OB-00, OB-01, A1, A2, A3, A4, B6, B9, B10, B11, B14, B15
- D1 Paywalls: PW-A, PW-M, PW-B, PW-X
- D2: 1a, 1b, 1c, 1d, 1e, 1f, 1g, 2a, 2d, 2g, 4c, 5a

**What I did not look at:**
- D1: C1b–C4, C6, S02–S06, S10, S11, S15, S16, P2–P4, S1, S2, F1, F2, F4, F6, Create 13–22, and B1–B5, B7, B8, B12, B13
- D2: 2b, 2c, 2e, 2f, 2h, 3a–3c, 4a, 4b, 4d, 5b, 6a
- SE size checks

## Verdict in one paragraph
The writing is unusually honest. S19's evidence card ("Not measured: what you worked on, or how well"), B6's "Not a forecast, and not time worked", B9's "Nothing here is unbreakable", S3's Watch disclaimer and C5's "We can't see your posts" make me trust the product more than most apps in this space. The Today screens in D1 answer "what now / what next" within 3 seconds in most states. Trust breaks in three places:
1. **The setup can fail to wake me.** The app tells me to put my phone outside the room, but the alarm is silent.
2. **The paywall promises what B14 just told me is off.** It sells locked apps right after B14 says blocking is off.
3. **The rules contradict each other.** Strictness rules, hold lengths, app lists and readiness wording differ from one screen to the next.

Fix those and I would pay for the annual plan.

## Top 15 issues (ranked)

| # | Sev | Frame (node) | Problem | Fix |
|---|---|---|---|---|
| 1 | Blocker | D1 04 Lights out (54:1794), D2 1d (52:1468), OB-A4 (52:386) | "Place me outside your room, plug me in" / "Charge your phone outside the bedroom". The alarm is **silent**: haptic pulses only. Without a Watch, or with mirroring off (S3 admits "LOCK IN can't check this"), a phone in another room wakes no one. This is the one way the core promise fails, and the app itself tells me to set things up that way. | Make the instruction depend on the Watch: "With your Watch on: phone outside the room." Without a confirmed Watch test, do not suggest it, or offer an audible fallback. Make "Watch felt it" a step in the test alarm (A3/B13). |
| 2 | Blocker | OB-PW-B (54:4845), OB-PW-A (54:2958), right after OB-B14 (53:2060) | B14 shows "Screen Time · Waiting for approval · Blocking is off". The very next screen sells "Eliminate distractions · Social and video locked during Deep Work". The 01 Welcome screen (51:1227) also says "Locks remove distractions before they start". This promises something the app may not ship, at the moment I pay. | When blocking is not approved, the paywall row says "Focus reminders now · app locking when Apple approves". Change "Eliminate" to "Reduce". |
| 3 | Blocker | S17 Active focus · Locked In (55:5566), S18c (56:3591) vs D1 06 (54:3247) and OB-B9 (52:2128) | B9: "Locked In: No early end." D1 06: "Ending early isn't offered at Locked In." But S17 shows an **End early** link, and 18c gives a 5-minute wait. The strictness level I chose does not behave the way the app described it. | Decide on one rule. My preference as a customer: keep the 5-minute wait, because a no-exit lock scares me off at onboarding. Then rewrite B9 as "End early only after a 5-minute wait" and remove the copy on D1 06. |
| 4 | Major | D2 1e Deep Work Committed (53:233) | The button reads "Hold 3 s to end early" and also shows "5 s" on the right. Two durations on one control. | Use 3 s everywhere for Committed, and show the counter as 3 s. |
| 5 | Major | F3 Reminders-only (55:4307) vs OB-B9 (52:2128) | B9 says Flexible = "End any time with one tap". F3 (Flexible in flow 7c) shows "Hold to end early · 3 s", the same as Committed. Friction does not rise with strictness. | Flexible: one tap and a confirm (18a). Committed: 3 s hold plus a reason. Locked In: a wait. Show the strictness name on each focus screen. |
| 6 | Major | S07 Active alarm (54:5419), S08 (54:5645) vs OB-A1 (51:1318) | S07: "The alarm continues until you hold I'M UP". But the bar ends at 4:15 with "of 180" pulses, and A1 says "up to 15 minutes". What happens at 4:15 if I sleep through? Is it recorded as a miss? | Write "Pulses until you hold I'M UP, for up to 15 minutes (until 4:15)". Show what happens after: "Then recorded as missed." |
| 7 | Major | S09a Emergency (54:5873), S09b (54:6117) | Emergency at 4 AM stops this alarm **and pauses every future alarm**: "Tomorrow will not ring unless you resume". S09b offers "Not now", and it costs the wake streak. If I am half-asleep or ill, I will forget to resume and oversleep the next day too. D2 4c (54:7516) gets this right: "Alarms are not affected." | Default to "Stop this morning only". Make "Pause all alarms" a separate, explicit choice. If alarms stay paused, warn me again at wind down. |
| 8 | Major | Readiness chip on every Today: 01, 02, 03 "Shields set · Mac"; 04, 05 "Shields on · Mac"; S12 "Shields 4:10 · Mac"; C1a "Shields 6:15 · Mac 4:08"; OB-A4 "Notifications on"; D2 1a "Set · Mac 8:51 PM" | The status I am supposed to glance at uses a different format on almost every screen. "Mac" with a check suggests the Mac is ready, but S3 says it is "checked only at desk time". D2 "Mac 8:51 PM" at 2:30 PM is unreadable, and D2's "Set" next to a shield icon is cryptic. | Use one format: "Alarm 4:00 ✓ · Blocking ✓ · Mac paired". Use "Blocking" or "Shields" consistently (prefer "Blocking", since "Shields" is jargon). Never put a check next to something the app has not verified. |
| 9 | Major | C5 Creator window ending (53:1523) | "Instagram and TikTok lock again at 6:15". C1a and D1 07 honestly say the apps "open normally", and blocking may be off (B14, B15). A Phase-1 user will find the apps are not locked. | "Instagram and TikTok reminders end at 6:15", or show this line only when blocking is active. |
| 10 | Major | OB-PW-A (54:2958) in the fast path | The fast-path user chose "Just the silent alarm", yet the headline says "Keep the day you just designed". No paywall says what I keep for free if I close it, and the next screen tells me my alarm is not armed (F5). For someone coming from WakeLock, that feels like a bait-and-switch on the alarm. | Fast-path headline: "Keep your 4:00 AM." Add one line: "Without a plan: tests only, no scheduled alarm", or keep the basic alarm free. Add the trial timeline from PW-B and PW-X ("Today nothing charged · Thu 10 Dec A$49.99"). |
| 11 | Major | D1 03 Bedtime (54:1651), D2 1c (52:1336), F5 (55:4448) | "LIGHTS OUT IN 25:00" in a huge clock font reads as a time of day (25 o'clock) or 25 hours. | "25 min" or "Lights out in 25 min · 7:30 PM". |
| 12 | Major | D2 2d Draw an arc (54:2814) | The centre label "1h 30m · snaps to 5 min" overlaps the 12PM tick label and the drag handle. The fit card's last line ("overlaps.") is clipped at the bottom. | Move the duration label above the time range. Give the card auto-height. |
| 13 | Major | D2 5a Progress week (55:803); D2 dials generally (52:1088, 53:233) | Seven unlabeled mini-rings with green, grey and orange arcs and no legend. A first-time user cannot read them. The Today dial has the same problem: green and grey arcs are never named. | Add a legend (Sleep / Focus / Missed), or label the arcs on long-press. On Progress, show a small kept/total count under each day. |
| 14 | Major | D1 09 Plan · Today (54:5116) | The default Plan view shows the Evening review row half-swiped and clipped ("ening review", "minder · 5 min"). On first open it looks broken. | Show the swipe only as a pressed state. Draw the resting row in the default frame. |
| 15 | Minor (systemic) | D1 05 (54:1892) "Allowed · Messages · Notes · Xcode"; S17 (55:5566) "Xcode · Notes · Mail"; D2 1e "Mail · Notion · Xcode · Messages"; D2 1f "Mail · Notion · Xcode · Phone". Also S17 "Next: Creator **Mode**" vs "Creator window" elsewhere, and S01 "Bedtime" vs Today "Lights out" | The same Deep Work block allows different apps on different screens, and the same things go by different names. | Use one sample data set and one glossary: Creator window, Lights out, Blocking, Kept/Missed. |

## Other issues (not ranked)

**Numbers and times**
- **Kept counter doesn't add up (minor).** D1 05 (54:1892) says "2 of 2 kept so far", but D1 08 (54:3421) lists three kept rows at the same time (Last night, Wake, Desk). Count the same events on both.
- **Deep Work start time differs (minor).** S13 (54:7914) says Deep Work "4:08–6:00 · started on arrival". D1 05 and S14 say "4:10–6:00". S14 (54:7995) calls the desk "missed at 4:15" when the commitment was "by 4:10", and the 5-minute grace is never explained. Write "Desk by 4:10 (5 min grace)".
- **Countdown disagrees with itself (minor).** D2 1g (53:428) shows 10:00 in the centre and "9:59 left" in the bottom pill. It also says "open normally for 15 min" when 10 minutes are left.
- **Time format (minor).** S17 uses "01:24:36" with a leading zero. Everywhere else uses "1:15:00".
- **Fill doesn't match the hold (minor).** OB-A3 (51:1443): the hold fill is about 60% at "3 s" left of a 5 s hold, which should be 40%. The flow index says "hold 3 s" but the screen says 5 s. The screen is right; fix the index.
- **Step count (minor).** OB-01 (51:1275) says "Eight short questions", but the full path has B1–B9 plus a summary. The progress bar on B6 reads "5 of 8".
- **Adherence total isn't explained (minor).** P1 (54:3609): 91% does not obviously follow from 6/7, 11/12 and 5/6 (22/25 = 88%). "Kept ÷ resolved" is jargon. "12 Creator windows, 7 marked published" is confusing. Show the total, or link to how it is worked out. D1 P1 and D2 5a give different Desk and Focus counts for the same week.

**Affordance and controls**
- **Primary actions look like captions (minor).** "Done for tonight" (D1 04, D2 1d) and "Close the window now" (D1 07) are plain text. Give them a button outline and at least a 44 pt target.
- **Emergency is weaker than the rules it overrides (minor).** In D2 it is grey text with no icon (1d, 1e, 1f). Keep the icon, and keep the target at least 44 pt.
- **Unexplained icon (minor).** D2 1f (53:365) has a circular icon top-right that reads as a loading spinner.
- **Unclear ring (minor).** The ring in S17 and D2 1f is labelled "REMAINING", but it is unclear whether the arc shows elapsed or remaining time.
- **"Lock in now" is undefined (major-ish).** It is the primary CTA in free time on D1 01 (53:1666), B15 (53:2129) and D2 1a (52:1088), but the screen never says what it locks or for how long. Write "Lock in for 1 hour" or "Start a focus block".
- **Notifications row (minor).** OB-A2 (51:1393): the "Allow" pill crowds the description, and Alarms shows "Allowed" before I have done anything.

**Truncation**
- D2 1a: "Did your actions reflect your…"
- D2 1b: "Instagram · TikTok · 1…"
- D2 1c: "first commitment tomorr…"
- F5: "Mac 6:12…"

**Paywall details**
- The close X and Restore are small. Restore appears twice.
- The legal text is about 11 pt and grey.
- No savings line. "Save 58% vs monthly" is factual, not hype.
- PW-X's "offered once" is acceptable. It is not countdown pressure.

**Copy**
- "Another promise kept." appears three times in one morning (S13, S19 and the "Published" state). It becomes a slogan. Vary it, or drop it after the first.
- P5's question "Did your actions reflect your ambitions?" leans toward judgement at 6:45 PM. Prefer "How did today go?"
- "CREATE. DON'T CONSUME." (C1a) and "No way round a lock in the moment" (B9) are slightly preachy or awkward.
- "You made a commitment. Take your seat." (S12) is borderline guilt. "Desk by 4:10. Take your seat." keeps the firmness without the guilt.
- There are two quotes (Franklin on D1 01, James on 01 Welcome, Seneca on D2 1a). One is tasteful. On Today it is clutter the user dismisses daily. Show it only on the morning screen, or drop it.
- **Brand mismatch.** S07 says "WAKE LOCK", S09 says "WakeLock alarms", and onboarding and the paywall say "LOCK IN". Choose one name for the app; "WakeLock" can be the alarm feature.
- **Gym label.** Gym is "reminder only" (D1 07) but "essentials only" (C1a).

## Answers to the brief

**1. Three-second test on Today**
- **D1 passes on:** 01, 02, 05, 07, S12, S14 and F5. One big number, one sentence, one button, then the timeline.
- **D1 fails on:**
  - 03 and F5: "25:00" (issue 11).
  - 04: the "Done for tonight" affordance.
  - The readiness chip on every screen, whose wording is not reliable (issue 8).
- **D2 is slower.** The 24-hour ring takes a few seconds to decode at 4 AM, the arcs are unlabeled, and the readiness pill uses icon-only shorthand ("Set", "On", "6:15"). The centre number still works.

**2. Confusion and inconsistency.** See issues 3–5, 8, 11 and 15. Hold durations are mostly consistent: 5 s for I'M UP, 3 s for Emergency and Committed. The exceptions are D2 1e (3 s and 5 s on one control) and F3.

**3. Over-promising.**
- **Watch:** handled well (S3, A1, A3).
- **Sleep:** handled well ("sleep opportunity", "8h 30m scheduled", "Bedtime: not verified").
- **Work:** handled well (S19, B6).
- **Blocking:** over-promises on PW-A, PW-B, the Welcome screen and C5 (issues 2 and 9).
- **The silent-alarm setup:** the "phone outside the room" instruction undermines the alarm itself (issue 1).

**4. Onboarding and paywall.**
- **Trust:** I would trust it. The contract screen's "A signature … doesn't enforce anything" and B14's honest readiness list are good.
- **What would make me quit:**
  - Finding out that closing the paywall leaves my alarm unarmed (F5).
  - Seeing "Eliminate distractions" right after "Blocking is off".
  - Nine questions before I see value. The fast path is good; keep it as the default.
- **Pricing:**
  - The prices are clear and correct: A$49.99 ≈ A$0.96/wk; A$9.99 ≈ A$2.31/wk; A$29.99 ≈ A$0.58/wk; the trial charges on Thu 10 Dec.
  - Show the charge date on PW-A too.
  - Say what is free.

**5. Would I use D1 or D2 daily?** D1. It reads as a calm list: what now, then the next three things. That fits 4 AM and a glance between tasks. D2's dial is beautiful for Plan and Sleep (drag to resize, conflict while dragging in 2g is excellent), but as the Today screen it is decoration I have to decode. My recommendation is D1 for Today, with D2's dial in Plan › Sleep and Plan › Today (D1's S01 already does this).

**6. Tone.**
- No exclamation marks. No shame copy in failure states: S14's "records a late arrival, not a miss" is exemplary.
- Clichés to trim: "Another promise kept" repeated; the quotes; "Feet on the floor. The day has begun."; "One task. Undivided attention." on every focus screen.
- "Make discipline the default" and the copy in general are on-brief.
