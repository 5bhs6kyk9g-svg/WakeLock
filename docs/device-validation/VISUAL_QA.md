# Direction 2 visual QA: device walkthrough against Figma

Prepared 5 Dec 2026 on branch `docs/device-validation`, for `feature/d2-ui` @ `5112a01` or later. **Docs only.**

Compare the CAP build (BUILD_ON_MAC.md, RELIABILITY_PLAN §0.1) with the approved Direction 2 design:
- **Figma file** `UbA3K4rpzwdduaT1AcSQWE`;
- **Page 06 · Direction 2** (`2:77`), section **`51:1153`**. The Today README cites section `51:1157`; one may be a sub-section, so confirm which in Figma;
- **Page 05 · Direction 1** for the shared screens. The shared-screens board is **`55:4954`**;
- **Page 01 · Design System** (`2:72`): variables `VariableCollectionId:2:81`, modes Dark `2:2` and Daylight `2:3`, components `LI/*`, `LI/Hold to Confirm` `5:123`.

Frame IDs below come from each area's README on `feature/d2-ui` (`WakeLock/D2/*/README.md`). Figma rate limits stopped several areas before every frame was re-checked (D2_IMPLEMENTATION §10 #24). Those are marked **⚑ re-check copy**: Today annotations and the 5a legend; Sleep board `55:4954`; Alarm `54:7457`, `54:7628`, S07 `54:5419`; Progress 5b, 5c; Onboarding LI/Mark; More everything after S1.

**Time:** about 2 hours for one pass at the default size, plus about 45 min for the accessibility and size passes (§11–§12).

---

## 0. Setup

1. **Device:** the iPhone with the CAP build. Also an **iPhone SE (3rd gen) simulator** in Xcode (375 × 667 pt) for §12. The simulator is fine for layout and copy, but not for alarms.
2. Turn on Settings › Display & Brightness › **Appearance: Dark**. Dark is Figma's primary mode; Daylight is §10.
3. Text size at the default (Settings › Accessibility › Display & Text Size › Larger Text **off**, middle notch).
4. 12-hour time first; 24-hour in §12.
5. **Figma side:** open the frame and set the viewport to 100 %. Or export the frame at 3× (iPhone 15/16 Pro sizes are 393 × 852 pt) for a side-by-side overlay. Figma frames are drawn at 393 pt wide unless the frame says SE 375.
6. **Screenshots:** side + volume up. Name them `VQ-<area>-<frame>-<mode>.png` (for example `VQ-today-1a-dark.png`). Keep a Figma export with the same name plus `-figma`.
7. **Record:** for each row, ✔ matches · ◐ minor difference (note it) · ✘ wrong · — not reachable (say why). Give each finding a severity: **V1** wrong information or a broken control; **V2** layout or hierarchy clearly off; **V3** spacing or type a few points off; **V4** polish.

### 0.1 How to reach states that need time or data

**There is no on-device sample or state override in the code.** The only sample hooks are:
- **Xcode Previews** in `WakeLock/D2/Today/TodaySamples.swift` (DEBUG), one per frame: "1a · free · SAMPLE", "1b · morning", "1c · wind down", "1d · lights out", "1d-b · test not confirmed", "1e · Committed (flag)", "1f · Locked In (flag)", "1g · Creator window (flag)", "1h · large text", and "1i · SE 375" with a fixed 375 × 667 layout. Open the file in Xcode › Editor › Canvas;
- `#Preview`s in `D2OnboardingPaywallView.swift`;
- the launch argument **`-WakeLockD2PaywallPreview YES`** (DEBUG): walks the onboarding paywall with reference prices; nothing can be bought; a "Preview" chip shows;
- **`-WakeLockSubscriptionsDebug YES`** (DEBUG) + the scheme's StoreKit configuration `WakeLock.storekit`: turns the real StoreKit layer on against local test products.

Everything else is reached with real data, as below. A real-data state is better evidence than a preview, because it exercises the resolver. Use previews only for the flagged frames (1e, 1f, 1g) that the device can't show.

| State | How to reach it on the device | Clean up |
|---|---|---|
| **1a free** | Daytime, nothing in the next hour, e.g. 2:30 PM with a wake-up tomorrow | — |
| "ALL KEPT" (`.dayDone`) | Every commitment today kept (a real I'M UP, Desk confirmed) | — |
| **1b morning** | A real **Once** alarm 3 min ahead → hold I'M UP. Quick tests are never recorded, so they don't produce 1b. Lasts 60 min, or until a pending Desk Lock starts. With a Desk Lock 10 min later: "Desk Lock in N min", "Scan code at your Mac" | Delete the Once alarm if it stayed |
| **1c wind down** | Wind down 30 min (Sleep › Reminders); make bedtime 20 min away: a wake alarm at **now + 8 h 20 min** with an 8-h target (recommended bedtime). Or Plan › Sleep › My own bedtime = now + 20 min | Restore your bedtime and alarm |
| **1d-b lights out, not confirmed** | Bedtime just passed (a wake alarm at **now + 7 h 50 min**, target 8 h). Device tests › Engine validation › **Clear Watch confirmation** | — |
| **1d lights out, confirmed** | Same, then Today › "Run test alarm" → answer **It reached my Watch** (or Device tests › It reached my Watch) | — |
| Alarm problem: **paused** | Settings › Emergency & safety › Emergency › hold 3 s | **Resume arming** |
| Alarm problem: **not allowed** | iOS Settings › Apps › WakeLock › Alarms off | Turn back on, open WakeLock |
| Alarm problem: **never asked** ("Allow alarms") | Fresh install only (RELIABILITY_PLAN UP-6), skipping Alarms in onboarding | — |
| **Ringing takeover** | Device tests › Quick test (12 pulses), or a Once alarm 3 min ahead | Hold I'M UP |
| Desk takeover / confirmed / missed (More 12–14) | Settings › Desk Lock › Test Desk Lock (Mac needed); missed: let a real session run out | — |
| Failure banners F1–F6 | F1/F2: revoke Alarms; F4: a Desk session with the Mac off the network; F6: change the time zone in iOS Settings (RELIABILITY_PLAN TZ-1); F3: not reachable (needs a build without Family Controls **and** a locking feature on) | Restore |
| Bedtime blocking Emergency | Capability build; Block at bedtime with one harmless app; bedtime 5 min ahead | Unlock, turn off |
| Onboarding | Settings › About & help › About › Interface › **Show introduction again** (adds one alarm at the end; earlier alarms untouched) | Delete the extra alarm |
| Paywall | Launch argument `-WakeLockD2PaywallPreview YES`, then Show introduction again | Untick the argument |
| Progress with history | Upgrade data from the RC / v1.2, or a few days of real use | — |
| 1e / 1f / 1g, Focus 15–19, Creator C1a/C5 | **Previews only.** On the device, the flagged surfaces show "not available" notices, which is correct with the flags off | — |

---

## 1. Today (page 06, section 51:1157 / 51:1153)

| # | Check | Figma | ✔ ◐ ✘ | Notes |
|---|---|---|---|---|
| T1 | **24-h dial geometry**: midnight at the top, clockwise; hour ticks; 12AM/12PM labels; bezel and track widths; the now hand at the right angle for the current time | 1a `52:1088` | | Check arcs run clockwise (D2 §8 item 2.9: `Path.addArc` direction risk) |
| T2 | **Marks**: arcs for items ≥ 30 min, ticks for shorter ones, notches; sleep band; wind-down arc; colours from tokens (monochrome first; accent only where Figma uses it) | 1a | | |
| T3 | **Legend line** under the dial shows only what is drawn ("Sleep · 30 min+ · Under 30 min"); tap or long-press the ring → "Reading the dial" explains each mark with times | 1a + annotations ⚑ | | Long-press in the empty ring area |
| T4 | **Ordered list** under the dial: next item first, time column aligned, `LIShortItemRow` | 1a | | |
| T5 | **Readiness row**: "Alarm 4:00 ✓" in the success tone; the warning tone with "· not verified"; never ✓ when not armed | 1a | | |
| T6 | **Daily philosophy**: serif editorial style; source line; the × hides it with one tap; Settings › Daily philosophy brings it back. Shown in free states only | 1a | | Spot-check the text against the printed edition (D2 §10 #25) |
| T7 | **1b morning**: "MORNING · ENDED h:mm"; the next Desk Lock; owner line | 1b `52:1211` | | |
| T8 | **1c wind down**: "LIGHTS OUT IN 25 min" countdown (tabular); owner line; moon/sun handles visible and 44 pt; drag the moon → the band and arc follow live, snap to 5 min, selection haptic; release saves; sun drag opens the editor prefilled | 1c `52:1336` | | |
| T9 | **1d lights out, confirmed**: tab bar dimmed; owner line; "You confirmed a test alarm on your Watch · <date>" (deliberately not Figma's "Test alarm felt on your Watch", D2 §10 #15); readiness row replaced by the alarm-armed line; "Done for tonight" collapses details | 1d `52:1468` | | |
| T10 | **1d-b lights out, not confirmed**: the GLOSSARY warning + **Run test alarm**; **never** the owner line | 1d-b `68:6194` | | **V1** if the owner line shows without a confirmation |
| T11 | **Alarm problem** takes the dial centre with its one action (Resume arming / Open Settings / Allow alarms) | (GLOSSARY) | | |
| T12 | Cards under the hero: Desk card, Tonight card; hidden at lights out | S04 `54:1555` (Tonight) | | |
| T13 | Emergency link visible when something rings, when blocking applies, or when the model asks for it; never otherwise | A3 | | |
| T14 | Gear top right on every tab (kept although Figma omits it on Today, D2 §10 #16); "Classic Home" ghost button | — | | |
| T15 | 1e / 1f / 1g in **Xcode Previews** only; the device shows nothing for them | 1e `53:233`, 1f `53:365`, 1g `53:428` | | Compare the preview canvas with Figma |

## 2. Plan and sleep editing (page 06)

| # | Check | Figma | ✔ ◐ ✘ | Notes |
|---|---|---|---|---|
| P1 | Today edit: dial in edit mode, **44-pt handles**, grip; short-items list; "+ Add a short item" | 2a `54:2398` | | |
| P2 | Tomorrow: moon and sun handles; readiness row; "Make tomorrow a rest day" (**disabled with reason** while `oneDaySkips` is off) | 2b `54:2513` | | |
| P3 | Week: seven rows with mini dials; the week starts Monday (D2 §10 #10) | 2c `54:2662` | | |
| P4 | Draw an arc: long-press the empty ring, drag; 5-min snap; "Fits between …" | 2d `54:2814` | | |
| P5 | Create sheet: name, type chips, time pickers, repeat, strictness (window types only) | 2e `54:4414`; SE 2i `54:4797` | | |
| P6 | Confirm: dial preview, GLOSSARY summary lines, "Commit" with the lock icon, "More alarm options" | 2f `54:4514` | | |
| P7 | Conflict while dragging: "Overlaps Work · 30 min", the ladder explanation, resolution buttons, "Nothing changes until you choose." | 2g `54:4593` | | |
| P8 | Staged drag bar: Save / Cancel; nothing saved until Save | — | | |
| P9 | Commitment sheet: summary rows, "Edit time, repeat and alarm", On/Off, **Sound and arming** push | D1 20 `55:4640` | | |
| P10 | Skip/rest sheet | D1 22 `55:4779` | | |
| P11 | Nested window sheet: flag only, so the device shows a preview notice | 2h `54:4705` | | |
| S1 | **Sleep screen**: "‹ Plan", "Sleep", Weekdays/Weekend segmented; dial; tiles Wind down · Bedtime · Wake; group: Sleep target (−/+) · Wind down › · Bedtime reminder · WakeLock (Silent · 15 min) › | 3a `54:6406`; D1 S01 `52:2288`, S03 `54:1361` | | ⚑ shared board |
| S2 | **Sleep dial editing**: moon/sun handles 44 pt; inner wind-down band; sleep-opportunity arc; other alarms as marks; dashed ghost while dragging; centre "Wake · keeps 8h 30m"; "Release to review" | 3b `54:6538`; S02 `54:1167` | | |
| S3 | **Wake review**: old → new rows (Wake, Bedtime, Wind down); a warning card per alarm that now starts before the new wake; Save / Cancel | 3b / S02 | | The 3b ratchet line is deliberately absent (Sleep README) |
| S4 | Weekend variant | 3c `54:6652` | | |
| S5 | More section: Bedtime mode, Bedtime countdown, Bedtime blocking, Apple Health, Sleep Focus help | S01b `52:2482` | | |
| S6 | Reminders sheet: Off / 15 / 30 / 45 / 60, At bedtime, countdown, "No check-in", notification preview | 3a "Wind down" row | | |
| S7 | Last night row (Health only) | v1.2 `85:183` | | |
| S8 | Bedtime unlock: hold control matches `LI/Hold to Confirm` (Emergency) | `5:123` | | |

## 3. Bedtime countdown, Live Activities and the Dynamic Island

These are system surfaces, not Figma frames. Compare them with the v1.2 design intent (HOME_V12) and the GLOSSARY countdown rules.

| # | Check | ✔ ◐ ✘ | Notes |
|---|---|---|---|
| L1 | Lock Screen: "BED IN 0:59:…" with tabular digits; moon glyph; legible in Dark and on the dimmed Sleep Focus Lock Screen | | RELIABILITY_PLAN LA-2, FS-5 |
| L2 | Dynamic Island compact (moon + timer), minimal (two activities), expanded (long-press): alignment, no truncation | | |
| L3 | At bedtime: "Bedtime · Lights out", no red | | LA-4 |
| L4 | Ringing alarm Live Activity: title "… hold to end", Open button; the alarm wins the Island | | LA-1, LA-5 |
| L5 | Tapping the countdown opens Today; tapping the alarm opens the takeover | | |

## 4. Alarm surfaces (D2 4a/4c; D1 S05–S09 on page 05)

| # | Check | Figma | ✔ ◐ ✘ | Notes |
|---|---|---|---|---|
| A1 | Takeover: clock (numeralsXL, tabular), "Ringing 42 s · pulses every 5 s until 4:15", pulse comb, owner line "Feet on the floor.", GLOSSARY alarm copy, Emergency top right, forced dark | 4a `54:7395`; S07 `54:5419` ⚑, S08 `54:5645` | | |
| A2 | **Hold to end · I'M UP**: fill animation, light haptic at start, **"Ending…"** until the engine reports, success haptic; grows up to 96 pt at AX sizes | `LI/Hold to Confirm` `5:123` | | |
| A3 | After I'M UP: "Feet on the floor. / The day has begun.", summary, readiness, next alarm, "Locked in ahead" | S08b `68:7094` | | |
| A4 | Emergency hub: consequence sheet layout; 3-s hold; flag OFF shows one action with honest copy | S09a `54:5873`, S09a′ `69:3797`, 09c `69:3860`; 4c `54:7516` (layout) | | |
| A5 | Paused: "All WakeLock alarms are paused." Resume arming is the only prominent action; "Not now" quiet | S09b `54:6117` | | Pulse count shows 181, not Figma's 180 (D2 §10 #5) |
| A6 | Test alarm: "Feel for 12 taps on your Watch."; the wrist question | S06b `68:7031` | | |
| A7 | Alarm config: "What will happen", duration 5–90 with the auto-widen explanation, mornings ahead, sound options with safeguards | S05 `54:4155`, S05b `54:4231` | | |
| A8 | Armed detail: "Armed for …", pulses present of expected, "What WakeLock can't confirm" | S06 `54:4344` | | |
| A9 | 4b / 4d / 4e (Locked In / Deep Work): not built; nothing to compare | `54:7457` ⚑, `54:7567`, `54:7628` ⚑ | — | |

## 5. Commitment creation and editing

Covered by P5–P10 and A7. Also check:
- The existing `ScheduleEditorView` (v1.2 style) opened from "More alarm options" / "Edit time, repeat and alarm". Is the style jump acceptable inside D2? Note it as a design debt if not.
- Desk Lock creation with no Mac: the warning copy.

## 6. Progress (page 06)

| # | Check | Figma | ✔ ◐ ✘ | Notes |
|---|---|---|---|---|
| G1 | Week: seven evidence dials, a count per day, legend, per-type rows, footer, exceptions | 5a `55:803` | | Marks drawn at least 40 min wide; "Half tone · emergency", "Dot · not verified" (D2 §10 #17) |
| G2 | Month: heat map in opacity steps, missed marker, ‹ › at 44 pt, separate streaks | 5b `55:933` ⚑ | | |
| G3 | SE: four columns, 72-pt dials | 5c `55:1112` ⚑ | | |
| G4 | "How we measure" legend; the privacy line "Private. Kept on this iPhone and never sent anywhere. Never scored." | D1 P1/P2 | | |
| G5 | Empty states (new install): "No records yet" + Plan hint | — | | |
| G6 | Evening review card and sheet; save, edit, delete, delete all | D1 P5 (board `55:4954`) | | |
| G7 | No "time worked", "slept" or "failed" anywhere; "sleep opportunity" only | — | | **V1** if any appears |

## 7. Settings, readiness and Desk Lock (page 05)

| # | Check | Figma | ✔ ◐ ✘ | Notes |
|---|---|---|---|---|
| M1 | Settings: five groups (Commitment defaults · Permissions & readiness · Emergency & safety · About & help, plus Account & subscription), tab bar hidden | S1 `54:6893` | | |
| M2 | Subscription row: "Not offered yet" (store off) | S2 `54:6995` ⚑ | | |
| M3 | Permissions & readiness list: "Title, state. Detail." rows with fixes | S3 `54:7041` ⚑ | | |
| M4 | Desk Lock configuration / pairing / pending / scanner / confirmed / missed | 10 `54:7682`, 11 `54:7766`, 12 `54:7819`, 12b `69:3945`, 13 `54:7914`, 14 `54:7995` ⚑ | | |
| M5 | Failure banners F1–F6 and on SE | `55:4138` … `55:4539`, SE `55:4823` ⚑ | | |
| M6 | Focus 15–19, Creator C1a/C5: flag notices only on the device | `55:5270` … `56:3638`; `51:1496`, `53:1523` | — | |

## 8. Onboarding (page 06 6a/6b; D1 onboarding on page 05)

| # | Check | Figma | ✔ ◐ ✘ | Notes |
|---|---|---|---|---|
| O1 | Welcome: wordmark (an **SF Symbol stand-in**, D2 §10 #23), display type wraps | OB-00 `51:1227` | | ⚑ LI/Mark |
| O2 | Choose path | OB-01 `51:1275` | | |
| O3 | Wake time | A1 `51:1318` / B3 | | |
| O4 | Day reveal dial (not draggable) and its SE check | 6a `55:5018`, 6b `55:5100` | | |
| O5 | Permissions | A2 `51:1393` / B12 `53:1954` | | |
| O6 | Test step with the Watch question | A3 `51:1443` / B13 `53:2025` | | |
| O7 | Readiness | B14 `53:2060` | | |
| O8 | Done: "Locked in.", day and time, philosophy switch | A4 `52:386` / B15 `53:2129` | | |
| O9 | Signature (Canvas) draws smoothly; with VoiceOver it switches to typing your name | B11 contract | | |

## 9. Paywall (DEBUG preview)

Launch with `-WakeLockD2PaywallPreview YES`, then Settings › About & help › About › Interface › Show introduction again.

| # | Check | Figma | ✔ ◐ ✘ | Notes |
|---|---|---|---|---|
| W1 | Paywall layout, reference prices, "Preview" chip, nothing purchasable | PW-A `54:2958` (revised), PW-B `54:4845`, PW-M `54:3036`, PW-I `54:3110`, PW-1 `54:3184` | | |
| W2 | SE layout | `54:5050` | | |
| W3 | Exit offer: not shown (`exitOffer` off) | PW-X `54:4994` | — | |
| W4 | **4.10 copy check:** no row sells Screen Time blocking ("Eliminate distractions · Social and video locked…" must not ship as a paid feature; SUBMISSIONS.md §3) | PW-A/PW-B | | Flag to the owner if present |

---

## 10. Monochrome, Dark and Daylight

- **Monochrome first.** Colour carries state only:
  - accent where Figma uses it;
  - success / warning / critical only for readiness, banners and Emergency;
  - no decorative colour.

  Grayscale test: Settings › Accessibility › Display & Text Size › Color Filters › Grayscale. Every state must still read through its icon, copy or weight.
- **Daylight:** switch Appearance to Light and repeat T1–T10, A3–A8, G1 and M1. The token modes are Dark `2:2` and Daylight `2:3`. The takeover stays forced dark (`preferredColorScheme(.dark)`).
- **Increase Contrast** on: borders and secondary text stay legible.

## 11. Dynamic Type and VoiceOver (run on every area)

| # | Check | ✔ ◐ ✘ |
|---|---|---|
| X1 | **AX5** (Larger Text max): ordered lists replace every dial (Today 1h `53:561`, Plan, Sleep, Progress, onboarding 6a); nothing clips; footer buttons stay reachable; the hold grows up to 96 pt | |
| X2 | AX3: the same switch to lists happens at accessibility sizes (`DialListModel.prefersList`) | |
| X3 | **VoiceOver**: the readiness row reads "Alarm 4:00, armed. …"; the tab bar announces the selected tab; dial handles "Bedtime, 7:30 PM. Drag to change."; adjustable rows (swipe up/down stages ±5 min, Save reachable); holds have named actions with confirmations (End morning, Confirm emergency, Unlock, Override now) | |
| X4 | Progress rows read e.g. "Today, Tuesday 8 December. 2 of 2 so far. Wake 4:03 AM, kept, observed." | |
| X5 | Reduce Motion on: the dial handle doesn't scale up; onboarding uses fades | |
| X6 | Bold Text on: no truncation | |

## 12. Sizes and clock formats

| # | Check | ✔ ◐ ✘ |
|---|---|---|
| Z1 | **iPhone SE 375 × 667** (simulator): Today dial ≈ 240 pt (1i `53:635`), Plan dial (max 320) and sheets (2i), Sleep (3d `54:6778`), Progress four dials per row (5c), onboarding 6b, paywall SE, banners SE. Nothing clipped | |
| Z2 | Largest phone (Pro Max width): the dial doesn't stretch past its design maximum; margins 24 pt (`LI.Space.margin`) | |
| Z3 | **24-hour time** (Settings › General › Date & Time): dial labels "00"/"12"; times "19:30" everywhere, including Live Activities and notifications | |

---

## 13. Premium-feel rubric

Score each 1–5 per area (Today, Plan, Sleep, Alarm, Progress, Settings, Onboarding). A **3** is acceptable for v1; anything **≤ 2** becomes a finding.

| Dimension | 5 looks like | Check how |
|---|---|---|
| **Motion** | Every change is purposeful, about 150–250 ms, ease-out; numbers roll (`.contentTransition(.numericText())`) instead of jumping; sheets and pushes use system timing; nothing bounces gratuitously; Reduce Motion respected | Screen-record at 60 fps and step frame by frame |
| **Haptics** | Selection ticks at each 5-min snap on the dial; a light impact when a hold starts; success at its end; none on ordinary taps; never while VoiceOver adjusts | Feel through each drag and hold |
| **Hit targets** | Every control ≥ 44 × 44 pt (`LI.Space.hit`), including dial handles, ‹ ›, chips, the philosophy ×, and the info/legend tap; no near-miss mis-taps | Accessibility Inspector (Xcode › Open Developer Tool) › Audit, on the simulator |
| **Alignment** | One left margin (24 pt) per screen; list time columns align; dial centred; baselines align in rows; icons optically centred | Overlay the screenshot on the Figma export at 50 % opacity |
| **Numerals** | All times, countdowns and counts **tabular** (no width jitter as digits change): countdownL/M/S, numeralsL/XL use `monospacedDigit()` | Watch a countdown tick; compare widths of "1:11" and "0:00" |
| **Typography and hierarchy** | One clear focal point per screen (the dial, or the countdown); titleL 34 Bold, headline, body, caption as in tokens; editorial serif only for philosophy and owner lines; label caps for eyebrows; no orphaned single words in titles | Compare the type ramp with Design System `2:72` |
| **Spacing** | The 4-pt scale (`LI.Space.s*`) throughout; equal gaps between sibling cards; no cramped footers | Overlay |
| **Copy tone** | Calm, factual, second person, no exclamation marks; never claims more than is verified ("armed" only when counted; "You confirmed …", not "felt"); GLOSSARY terms (Lights out, Sleep opportunity, Emergency, I'M UP); the owner lines verbatim from GUIDANCE | Read every string aloud once |
| **States** | Empty, loading ("Arming…", "Ending…"), error and success designed, not default; no spinner without a label | Provoke each |
| **Consistency** | The same component looks the same everywhere (LIButton variants, LISheet, chips); v1.2 screens reached from D2 (editor, Classic Home) are noted as the known style seams | Walk every route once |

---

## 14. Screenshot capture list (side by side with Figma)

Capture each in **Dark** at the default size unless the row says otherwise. File: `VQ-<area>-<frame>-<mode>.png`, with the Figma export beside it as `…-figma.png`.

| # | Screen / state | Figma frame (page) | Extra variants |
|---|---|---|---|
| 1 | Today · free | 1a `52:1088` (06) | Daylight; 24-h |
| 2 | Today · morning after I'M UP | 1b `52:1211` (06) | with a Desk Lock pending |
| 3 | Today · wind down (mid-drag on the moon) | 1c `52:1336` (06) | — |
| 4 | Today · lights out, confirmed | 1d `52:1468` (06) | Daylight |
| 5 | Today · lights out, not confirmed | 1d-b `68:6194` (06) | — |
| 6 | Today · large text / VoiceOver list | 1h `53:561` (06) | AX5 |
| 7 | Today · SE | 1i `53:635` (06) | simulator |
| 8 | Today · "Reading the dial" | 1a annotations (06) ⚑ | — |
| 9 | Today · alarm problem (paused) | — (GLOSSARY) | — |
| 10 | Plan · Today edit | 2a `54:2398` (06) | — |
| 11 | Plan · Tomorrow | 2b `54:2513` (06) | — |
| 12 | Plan · Week | 2c `54:2662` (06) | — |
| 13 | Plan · drawing an arc | 2d `54:2814` (06) | — |
| 14 | Plan · create sheet | 2e `54:4414` (06) | SE 2i `54:4797` |
| 15 | Plan · confirm | 2f `54:4514` (06) | — |
| 16 | Plan · conflict while dragging | 2g `54:4593` (06) | — |
| 17 | Plan · commitment sheet | D1 20 `55:4640` (05) | — |
| 18 | Plan · skip/rest | D1 22 `55:4779` (05) | — |
| 19 | Sleep · weekdays | 3a `54:6406` (06) | Daylight |
| 20 | Sleep · dragging the sun / review | 3b `54:6538` (06), S02 `54:1167` (05) | — |
| 21 | Sleep · weekend | 3c `54:6652` (06) | — |
| 22 | Sleep · SE | 3d `54:6778` (06) | simulator |
| 23 | Sleep · More section | S01b `52:2482` (05) | — |
| 24 | Today · Tonight card | S04 `54:1555` (05) | — |
| 25 | Takeover · ringing | 4a `54:7395` (06); S07 `54:5419` (05) | AX5 |
| 26 | Takeover · hold in progress ("Ending…") | `5:123` (01) | — |
| 27 | After I'M UP | S08b `68:7094` (05) | — |
| 28 | Emergency hub · consequence | S09a `54:5873` (05); 4c `54:7516` (06) | — |
| 29 | Paused | S09b `54:6117` (05) | — |
| 30 | Test alarm + wrist question | S06b `68:7031` (05) | — |
| 31 | Alarm config | S05 `54:4155`, S05b `54:4231` (05) | — |
| 32 | Armed detail | S06 `54:4344` (05) | — |
| 33 | Progress · week | 5a `55:803` (06) | Daylight |
| 34 | Progress · month | 5b `55:933` (06) | — |
| 35 | Progress · SE | 5c `55:1112` (06) | simulator |
| 36 | Evening review | P5 on `55:4954` (05) | — |
| 37 | Settings | S1 `54:6893` (05) | Daylight |
| 38 | Readiness list | S3 `54:7041` (05) | one revoked row |
| 39 | Desk pending / confirmed / missed | 12 `54:7819`, 13 `54:7914`, 14 `54:7995` (05) | — |
| 40 | Failure banner (F6 time zone) | `55:4138` … `55:4539` (05) | SE `55:4823` |
| 41 | Onboarding · welcome | OB-00 `51:1227` (06) | AX5 |
| 42 | Onboarding · day reveal | 6a `55:5018`, 6b `55:5100` (06) | — |
| 43 | Onboarding · permissions / test / done | A2 `51:1393`, A3 `51:1443`, A4 `52:386` (06) | — |
| 44 | Paywall preview | PW-A `54:2958`, SE `54:5050` (06) | — |
| 45 | Bedtime countdown · Lock Screen + Island compact/expanded | — (system) | Sleep Focus dimmed |
| 46 | Bedtime unlock sheet | `5:123` Emergency (01) | — |

**Hand-off:** put the pairs in one folder. Each finding gets one line: `#, screen, frame, severity, what differs, screenshot names`. That list can go straight to the session fixing `feature/d2-ui`.
