# Home concepts — shared brief (Phase 2)

Read first: BRIEF.md (incl. ADDENDUM + ADDENDUM 2), ARCHITECTURE.md, NAVIGATION.md (approved: Today / Plan / Progress; Lock = contextual action on Today), AUDIT.md (what actually exists), FEASIBILITY.md (support levels), COMPETITORS.md (patterns), GUIDANCE.md + PHILOSOPHY.md if present (use only quotes from PHILOSOPHY.md; if absent use bracketed placeholders "[Quote from PHILOSOPHY.md]"). Folder: /tmp/claude-0/-home-user/57fe9548-a8fe-5889-9adc-b5caa2eafac5/scratchpad/lockin/

Figma file UbA3K4rpzwdduaT1AcSQWE, session 77638fac-96d9-4b06-a69d-e0ac77475311. Design system on page "01 · Design System" (2:72): variables collection VariableCollectionId:2:81 (bind fills/strokes/spacing to variables), text styles LI/*, components LI/* — ids in ds-state.json. USE these components/variables; extend locally only if needed (name "LI/Local/…"). Annotation · Status 6:127 for canvas labels (outside phone frames only).

## Shared scenario (same data in every concept, so they compare fairly)
User: founder, trains, creates content. Tuesday 8 Dec 2026.
- Wind down 7:00 PM · Lights out 7:30 PM (sleep opportunity 8 h 30 m) · Wake 4:00 AM (silent on Watch, 15 min of pulses, ends on iPhone by 5-s hold) · Desk Lock 4:10 AM (Mac "Studio") · Deep Work 4:10–6:00 AM (Committed) containing nothing · Creator window 6:00–6:15 AM (IG + TikTok: Creator mode) · Gym 6:30–7:30 · Work 9:00–1:00 PM (Committed) containing a nested Creator window 11:00–11:15 · free afternoon · Evening review 6:45 PM.
- Adherence today so far / this week: sample data only (label SAMPLE DATA on canvas).
- Environment readiness (what we can actually know): alarm ARMED for tomorrow (verifiable via AlarmKit schedule), notifications allowed, Screen Time authorised (needs Apple approval — annotate), Mac paired (last seen time; presence only at check-in), blocking schedule set. NEVER show "Watch connected" or "wrist delivery verified".

## States every concept must show (6 phone frames 393×852 each, same order)
S1 4:03 AM — just woke (morning ended via hold at 4:02): next = Desk Lock 4:10 countdown, guidance "Feet on the floor. The day has begun." → then desk.
S2 4:45 AM — Deep Work active: remaining time, next = Creator 6:00, approved tools, "One task. Undivided attention.", emergency/end path.
S3 6:05 AM — Creator window active: countdown 10:00 left, Instagram — Publish / TikTok — Publish / Inbox, "Create. Publish. Leave." (Creator features NEEDS PROOF OF CONCEPT; Creator Windows = timed native unblock is HIGH-CONFIDENCE — annotate which the screen depicts).
S4 2:30 PM — free time / default: what's next (Evening review 6:45, wind down 7:00), daily adherence, daily philosophy (optional), quick Lock action, environment readiness summary.
S5 7:05 PM — wind down: countdown to lights out 25:00, "Prepare your environment for tomorrow.", tomorrow's wake 4:00 + alarm armed, sleep dial (bedtime/wake adjustable inline).
S6 7:30 PM — lights out: "Place me outside your room, plug me in and go to sleep." + next wake 4:00 AM + alarm armed. Calm night mode.
Plus 1 extra frame per concept showing its signature interaction (e.g. dial drag, timeline expand, pull-down to Plan).

## Each concept must answer instantly: what now · what next · sleep/wake · am I locked in · is my environment ready. Coexist WITHOUT clutter via contextual states & progressive disclosure: current commitment; next commitment; sleep schedule + interactive dial; alarm status; contextual guidance; daily philosophy; Creator access; daily adherence. Not everything visible at once.

## Canvas layout per concept (on page "04 · Home Concepts (A–E)", id 2:75)
A Section per concept titled "Concept X — Name", containing: a one-paragraph thesis; the 7 frames in a row (labels above each frame: state + time; status annotations below); a trade-off card (strengths, weaknesses, best for, risk, implementation cost vs existing SwiftUI app, how each of the 8 elements is placed/disclosed, simplicity test answers). Keep everything in the concept's own section. Screenshot every batch; fix clipping/overlap/contrast; ≥44 pt targets; Dynamic Type sanity (note a large-text frame for one state per concept).

Tone: calm, direct, deliberate, minimal; no exclamation marks, shame, confetti, mascots, statues, clichés. Monochrome; serif only for philosophy/rare editorial lines; tabular numerals for times. Use Tab Bar (Today/Plan/Progress) with active-state behaviour per ARCHITECTURE addendum if present (alarm full-screen; Locked In immersive; Committed focus keeps tabs).
