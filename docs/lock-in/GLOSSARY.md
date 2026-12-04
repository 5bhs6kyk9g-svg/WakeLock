# LOCK IN — glossary & canonical sample data (fix pass, binding for all screens)

## Terms
- **Commitment** — any scheduled block (Sleep, Wake, Desk, Focus, Creator, Custom).
- **Creator window** — the timed 15-min access block. "Creator Mode" = only the Phase 4 Creator Browser concept. Never "Creator Mode" for Phase 1.
- **Bedtime** — the time setting (e.g. 7:30 PM). **Lights out** — the state/screen once bedtime arrives. **Wind down** — the 30 min before.
- **Sleep opportunity** — bedtime→wake span. Never "sleep" unless Health-observed.
- **Blocking** — user-facing word for Screen Time shields (never "Shields" in UI copy; "shield" only for Apple's shield screen itself).
- **I'M UP** — in-app 5-s hold that ends the morning. Alarm alert buttons are **Stop** (ends one pulse) and **Open**.
- Wordmark on alarm surfaces: **WakeLock** (product name unchanged until owner approves rename); "LOCK IN" is the philosophy/brand line, not the app name on system surfaces.

## Strictness — ending early (one rule everywhere)
| Level | End early |
|---|---|
| Flexible | Tap End → one confirm alert |
| Committed | Reason chip + 3-s hold |
| Locked In | **No early end. Emergency only** (recommended; ARCHITECTURE §5). Alternative "5-min wait" kept ONLY on 18c labelled "OPTION B · owner decision". |
Emergency (any level): tap → consequence sheet → 3-s hold → logged override. No wait.

## Holds
End morning (I'M UP) 5 s · End early (Committed) 3 s · Emergency 3 s. Use LI/Hold to Confirm Purpose variants.

## Readiness row (one format)
`Alarm 4:00 ✓ · Blocking on · Mac paired`
- ✓ only on alarm (arming is verifiable). Blocking: "on" / "off" / "needs approval". Mac: "paired" (never ✓; presence only checked at desk time). Never a Watch item.

## Countdowns
Under 1 h: "25 min" (with seconds in small text only while active: "24:59" allowed ONLY inside a ringing/active session timer with a "min" label). Never a bare "25:00" next to a time of day.

## Alarm copy
"Pulses every 5 s for up to 15 min (until 4:15). If you don't hold I'M UP, the morning is recorded as missed."

## Canonical sample data (Tue 8 Dec 2026)
Wind down 7:00 PM · Bedtime 7:30 PM · Wake 4:00 AM (to 4:15) · Desk 4:10 (Mac "Studio") · Deep Work 4:10–6:00 Committed · Creator window 6:00–6:15 (Instagram, TikTok) · Gym 6:30–7:30 · Work 9:00–1:00 PM Committed (nested Creator window 11:00–11:15) · Evening review 6:45 PM.
Deep Work allowed apps: **Notes, Calendar, Music, Phone**. Blocked: Social (Instagram, TikTok, X, YouTube), Games.
Week so far (SAMPLE): wake 5 of 6 kept, bedtime 4 of 6 (Health), commitments 17 of 20 kept.

## Lights out & the silent alarm (reviewer blocker)
The owner line "Place me outside your room, plug me in and go to sleep." shows only when the user has CONFIRMED a test alarm reached their Watch (user-confirmed evidence; we cannot verify it). Otherwise Lights out shows: "Your alarm is silent and relies on your Watch. Run a test alarm before you leave your phone outside." with action "Run test alarm". Audible fallback = owner decision (not in current engine).

## Emergency scope (reviewer major)
Current engine: emergency disarm stops all WakeLock alarms (existing — unchanged). Proposed (needs engine change + owner approval): default "Stop this morning only", with tomorrow re-armed automatically. Show both clearly; label the proposed one PROPOSED · ENGINE CHANGE.

## Tone
"Another promise kept." only on commitment completion (S19 / evening summary), max once per screen flow. Owner lines are verbatim and stay (incl. "Did your actions reflect your ambitions?").
