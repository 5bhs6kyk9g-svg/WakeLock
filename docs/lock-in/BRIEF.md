# LOCK IN — WakeLock product evolution (owner brief, 4 Dec 2026, condensed faithfully)

## Objective
WakeLock becomes the ultimate personal discipline, intentional living and execution app for ambitious individuals. Philosophy: LOCK IN — "Decide how you want to live. Lock in. Execute." The app enforces commitments users make to themselves (contract with your future self: decide in advance while clear-headed; the app enforces when willpower drops). Combine the strongest elements of Alarmy (enforced waking), Opal (distraction management), SocialLite (intentional social media via in-app web experiences), Structured (daily scheduling), Apple Clock/Health (sleep scheduling), Freedom (cross-device blocking) — as ONE cohesive product, not six apps stitched together. "The alarm gets you out of bed. The system keeps you committed to the life you chose."

## Critical rules
- Primarily product strategy, UX research and Figma design. Do NOT implement new production UI until owner approves Figma.
- Do not remove existing functionality. Do not overwrite the release candidate (branch design/signature) or any branch. Preserve existing Figma designs (old file kRpPfjkCd5cCK4gwg3o3wq is read-only reference; new work goes in file UbA3K4rpzwdduaT1AcSQWE "LOCK IN — WakeLock Product Evolution").
- Preserve alarm mechanisms, reliability safeguards, scheduling logic, emergency controls.
- Distinguish existing / partially implemented / proposed. Never present technically unvalidated features as operational. Annotate in Figma (labels on canvas, outside phone frames).
- Challenge current decisions; rethink the whole UX architecture; don't just add buttons/cards.
- Never touch /home/user/fitness-ai (MUSCL). No spending, no submissions, no PRs. Never put the owner's email in external requests.
- Do not formally rename the app or change bundle IDs. Explore "WakeLock" (product name) and "LOCK IN" (broader brand).

## Audience
Initial marketing niche: ambitious, predominantly male 18–40; entrepreneurship, financial freedom, self-improvement, Stoicism, fitness, discipline, deep work, building businesses (audience of Alex Hormozi, Dan Martell, Jim Rohn, Brian Tracy, Marcus Aurelius-inspired accounts). They know what to do but don't execute: snooze alarms, scroll instead of working, stay on phones at bedtime, consume instead of create on social media. Product itself must not be gender-exclusive.

## Brand principles
Discipline over motivation. Action over intention. Creation over consumption. Consistency over intensity. Ownership over excuses. Deliberate living over unconscious habits. Commitments over preferences. "Operating system for personal discipline."
Messaging candidates: Become who you said you'd become. Your commitments. Enforced. Create more. Consume less. Own your attention. Win your morning. Protect your day. Decide once. Execute daily. Live deliberately. Make your intentions non-negotiable. Lock in.

## Visual identity
Premium, minimalist, masculine, philosophical; calm, controlled, precise, powerful. Not loud/gimmicky/childish. Inspiration: Apple industrial design, high-end minimalist fitness brands, premium mechanical watches, architectural minimalism, editorial typography, Stoic philosophy, luxury black-and-white branding.
Colour: near-black backgrounds, charcoal surfaces, off-white primary type, muted neutral secondary type WITH sufficient contrast, subtle borders, one restrained accent only where useful, muted green for completed commitments, restrained warning colours. Avoid gradients, heavy shadows, neon/gaming, decorative colour.
Typography is a major part of the identity: large confident numerals, clean sans UI, tabular numerals for times/countdowns, occasional editorial serif for philosophical lines, strong primary/secondary contrast. Never tiny or excessively grey important info.
Motion: meaningful state communication — lock engagement, countdown transitions, schedule progress, haptics, completion states, mode transitions.
Avoid: cartoons, mascots, excessive gamification, confetti, motivational clichés, generic AI productivity look, excessive cards, cluttered dashboards, aggressive alpha imagery, Roman statues, quotes that hinder usability. Philosophy via restraint, typography, language, behaviour.

## Central concept — a locked-in day (example)
7:00 PM Wind Down: bedtime countdown, Live Activity, distracting apps progressively unavailable.
7:30 PM Sleep Lock: selected apps blocked, sleep schedule begins, emergency/essential apps available.
4:00 AM Wake Lock: silent Apple Watch alarm; existing enforcement requires physically getting out of bed; dismiss via configured method.
4:10 AM Desk Lock: reach Mac and confirm work commitment (existing/proposed desktop integration).
4:10–6:00 AM Deep Work: distracting apps blocked; approved work apps available; social blocked or professional-only.
6:00–6:15 AM Creator Mode: Instagram/TikTok via controlled experiences; publish content and selected professional actions; algorithmic scrolling unavailable where feasible.
Rest of day: custom commitments, focus sessions, unrestricted periods, bedtime. Must feel like ONE integrated system.

## Preserve existing functionality (verify real status, don't assume)
Silent wrist alarms; Apple Watch; iPhone alarm backup chains; scheduling; duration/interval; external dismissal; phone dismissal; Mac dismissal/Desk Lock; audible escalation; hold-to-confirm interaction; emergency disarm; sleep schedule; bedtime reminders; bedtime countdown; Lock Screen/Dynamic Island Live Activities; sleep dial; arming ahead; persistence/recovery; reliability safeguards; subscriptions & onboarding work; streaks/adherence. Advanced functionality accessible without overwhelming new users.

## Home — Mission Control
Answers immediately: (1) What should I be doing now? (2) Next commitment? (3) When do I sleep/wake? (4) Am I locked in? Dynamic/contextual: bedtime → sleep countdown; waking → next work commitment; deep work → remaining time; Creator Mode → approved social tools. Don't show every feature at once.
Five GENUINELY different concepts: A Command Centre (current state, next commitment, compact schedule, quick lock controls); B Timeline (vertical day: previous/current/upcoming); C Dial (circular day like Apple Clock/Health integrating sleep, wake, work); D Minimalist (one dominant piece of info, minimal secondary actions); E Hybrid (strongest combination). Compare trade-offs.

## Sleep Lock
Configure: bedtime, wake time, target duration, wind-down duration, bedtime reminders, recurring schedules, weekday vs weekend, apps to block, essential exceptions, strictness, dismissal method, optional audible escalation.
Refined Apple-like sleep dial: bedtime, wake, total sleep opportunity, wind-down start, time to bedtime; adjust bedtime/wake directly; integrated into main sleep experience.
Bedtime active state: calm night experience, e.g. "LIGHTS OUT IN 00:42:18 · Tomorrow's wake time: 4:00 AM · Scheduled sleep: 8h 30m". Clarity without anxiety.

## Wake Lock
Keep/improve alarm. Differentiator: physical action outside the bedroom to dismiss. Visually communicate: armed, next alarm, silent wrist mode, backup alarm status, required dismissal method, phone/Mac connection status, reliability, escalation. Default exceptionally simple: set a wake time and understand exactly what happens. Progressive disclosure for advanced. Never compromise reliability for aesthetics.

## Desk Lock
Schedule time committed to be at computer (wake 4:00, at desk 4:10, deep work). Explore Mac pairing, connection status, scheduled desk commitments, arrival confirmation, optional alarm enforcement, auto transition into focus session, missed commitment handling, Mac menu bar experience, cross-device sync. Morning = one uninterrupted sequence. Don't claim presence/productivity verified beyond what tech establishes.

## Focus Lock
Recurring focus periods (deep work, study, business dev, gym, family time, reading, work hours, Sunday planning). Each: name, start/end, recurrence, days, app restrictions, allowed apps, social access mode, strictness, reminders, optional completion confirmation. Reusable templates, e.g. DEEP WORK (social blocked, entertainment blocked, messages allowed, business tools allowed); CREATOR (native social blocked, controlled social allowed, posting allowed, scrolling disabled where supported); SLEEP (social & entertainment blocked, essentials allowed). Average user shouldn't configure dozens of settings.

## Creator Mode — intentional social media (major new direction)
SocialLite-style architecture: customised web experiences inside our app (WKWebView), not modifying native apps. Access modes: Blocked; Creator (upload/publish posts, videos, carousels, own profile, reply comments, messages, selected analytics); Intentional (followed accounts, DMs, selected search, profiles); Unrestricted (normal use in designated periods).
Instagram controls: create posts, Stories, Reels upload, DMs, comments, following feed, Explore, Reels feed, suggested content, search, profile, ads (where technically & contractually permissible).
TikTok controls: upload videos, photo carousels, own profile, comments, messages, analytics, For You, Following, LIVE, search/discovery.
Experience: radically different from the native app — "CREATE. DON'T CONSUME." Instagram — Publish · TikTok — Publish · Inbox · Manage content. Dedicated publishing workflow without algorithmic feed exposure.
Feasibility research required: SocialLite's real architecture; WKWebView; persistent auth; IG/TikTok web publishing (photo/video/carousel); selective UI element removal; navigation restriction & URL allowlists; official publishing APIs; account eligibility; platform ToS; App Store review; embedded-browser login limitations; security/privacy; maintenance when sites change; native app blocking; preventing bypass via Safari/other browsers; fallbacks. Prefer official/sustainable. Never collect credentials directly; never bypass platform security. Annotate support level in Figma.

## Commitment scheduling system
Unified scheduling that determines which rules apply; NOT a bloated calendar. Views: Today, Tomorrow, Weekly, Recurring routines, Templates, Current active, Upcoming. Creation: name → time → recurrence → restriction preset → strictness → confirm; intelligent defaults; basic recurring block in seconds. Conflict rules: overlaps, conflicting app permissions, sleep crossing midnight, weekday/weekend, time zones, DST, temporary exceptions, missed commitments, editing active commitments, holidays/rest days. "Most restrictive wins" possible default — investigate and propose a predictable model.

## Strictness
Flexible (reminders, optional restrictions, easy adjustment). Committed (scheduled restrictions, deliberate friction to end, changes need confirmation/waiting period where supported). Locked In (strongest technically supported restrictions, more friction, emergency access always available, essentials protected). Never market as impossible to bypass unless true. Research Screen Time APIs (FamilyControls, ManagedSettings, DeviceActivity), entitlements, limits. Accountability, not trapping/punishing.

## Active Lock screen
"LOCKED IN · DEEP WORK · 01:24:36 remaining · Next: Creator Mode · 6:00 AM". Large countdown, progress ring/bar, current & next commitment, approved tools, restriction status, minimal controls, emergency exit. Meditative; no navigating during a session.

## Blocking shield
Avoid shame and generic motivation. e.g. "You chose to focus. Instagram is unavailable until 6:00 AM. Return to your commitment." Explore shield designs within Apple's constraints (ShieldConfiguration limits, shield actions, scheduling reliability, app/category blocking, web blocking, essential exceptions, authorisation, revoked states, emergency access). Align visually where OS permits.

## Performance & adherence
Metrics: wake adherence; bedtime adherence where verifiable; scheduled sleep opportunity; desk adherence; completed focus sessions; scheduled vs completed focus time; early exits; Creator Mode sessions; consistency; weekly trends; streaks. Never invent measurements; never label scheduled time as actual work/sleep; never claim productivity from blocking. Distinguish observed events, user confirmations, estimates. Clean weekly/monthly overview: adherence dots, calendar heatmaps, restrained indicators. e.g. THIS WEEK · Wake commitments 6/7 · Focus commitments 11/12 · Scheduled focus time completed 18h 20m · Commitment adherence 91%. Personal performance report, not a kids' habit tracker.

## Navigation & IA (one of the most important parts)
Explore several: A Today/Schedule/Lock/Performance; B Home/Routine/Focus/Profile; C Today/Plan/Progress. Lock could be a contextual button not a tab. Sleep/wake/desk/creator inside the unified commitment system rather than own tabs. Minimum destinations; contextual actions; no duplication; consistent terms; progressive disclosure; shallow; predictable; fast access to frequent settings. Challenge whether a tab bar is even best, while keeping familiar iOS patterns.

## Onboarding
Introduce philosophy; create a personalised routine without overwhelm; sell the transformation. Questions: working toward? biggest distraction? wake time? sleep target? when meaningful work begins? distracting apps? social media professionally? strictness? Goals: build a business, study, discipline, reduce screen time, morning routine, sleep habits, create more consume less. Generate an editable suggested schedule. Alarm-only users reach the silent alarm quickly; full-system users discover naturally.
Paywall: 3-day trial, recurring subscription (approved: Annual A$49.99/yr with 3-day trial default; Monthly A$9.99/mo; Annual exit offer A$29.99/yr with 3-day trial, renews at A$29.99 — separate product, see feature/subscriptions docs/SUBSCRIPTIONS.md). Integrated value: wake on time, protect sleep, eliminate distractions, create instead of consume, follow through. Transparent pricing/trial/renewal. No invented stats, testimonials, urgency or subscriber counts.

## Widgets & system
iPhone Home Screen: next/current commitment, bedtime countdown, next wake, daily adherence, quick focus action, compact sleep dial. Lock Screen: next commitment, countdown, bedtime status, alarm status. Dynamic Island: active focus, bedtime countdown, alarm state, Creator countdown. Apple Watch: alarm status, wake commitment, next commitment, focus status; deliberate interactions. Mac: Desk Lock status, active commitment, focus countdown, next commitment, connection, future desktop distraction management. Distinguish supported vs future.

## Design system
Colour variables, type styles, spacing, radii, buttons, navigation, time pickers, interactive dials, toggles, schedule blocks, commitment indicators, countdowns, progress, sheets, alerts, empty/error/permission/loading states, blocking shields, social platform controls, subscription components. Components + variants + Auto Layout + tokens; practical for the SwiftUI app. Accessibility, Dynamic Type, contrast, ≥44pt targets, multiple iPhone sizes.

## Figma deliverables
≥5 distinct home concepts; develop strongest two into fuller experiences with: default/morning/bedtime/active focus/active Creator home; daily & weekly schedule; commitment create & edit; sleep schedule; interactive sleep dial; alarm config; alarm armed; active alarm; Desk Lock config; Mac pairing; focus config; active focus; app selection; blocking shield; Creator dashboard; Instagram restricted; TikTok restricted; social restrictions config; performance overview; weekly & monthly adherence; settings; onboarding; paywall; widgets; Watch; Mac; permission & failure states. Representative interactive prototype flows. Prioritise core UX over many superficial screens.

## Competitive research
SocialLite, Opal, One Sec, ScreenZen, Jomo, Freedom, Alarmy, Structured, Apple Clock, Apple Health sleep, others. Onboarding, navigation, pricing, scheduling, blocking, commitment mechanisms, visual identity, user complaints, technical limits, strongest/weakest features, differentiation. Real, current evidence. Don't copy; extract principles.

## Simplicity test for every screen
Need to exist? Merge into existing? Relevant now? Default instead of setting? Hide advanced? Fewer taps? Automate? Visually necessary? Better if removed? Complexity in the system, not the UX. Apple-quality simplicity.

## Technical architecture & roadmap
Classify every major feature: Already implemented / Partially implemented / High-confidence implementation / Requires technical proof of concept / Requires external entitlement or platform approval / Not currently feasible / Future exploration. Focus: alarm reliability, Watch restrictions, Screen Time APIs, entitlement approval, scheduled restriction execution, browser-based social, auth, publishing limits, Mac comms, cross-device enforcement, Live Activity limits, battery, background execution, App Store compliance, security/privacy, maintenance. Staged roadmap that launches & validates the existing product without waiting; the vision must not indefinitely delay release.

## Final deliverables (12)
1 audit of existing product; 2 competitor report; 3 product architecture; 4 alternative navigation structures; 5 ≥5 distinct home concepts in Figma; 6 expanded designs for strongest two; 7 cohesive design system; 8 interactive prototype flows; 9 technical feasibility; 10 phased roadmap; 11 strengths/weaknesses comparison; 12 recommendation & why. Organised Figma links, clearly labelled frames, visually comparable.

## Context (from earlier sessions)
Repo /home/user/wakelock (GitHub 5bhs6kyk9g-svg/WakeLock). Key branches: release/v1.0-overnight-pass (hardware-tested core), design/signature (RC, on owner's phone, old dashboard), feature/v1.2-on-rc (integrated Home: sleep dial, recommended bedtime, wind-down countdown Live Activity, separate streaks, 5-s hold-to-end, Desk Lock, Work Lock, alarm modes, durations 5–90, blocking via FamilyControls, Health bedtime, adherence — NEVER COMPILED), feature/subscriptions (StoreKit layer, off). Audit docs on feature/v1.2-on-rc: docs/FEATURE_AUDIT.md, docs/V1_2_INTEGRATION.md, docs/HOME_V12.md, BLOCKING.md, DESK_LOCK.md, TESTING.md; feature/subscriptions: docs/SUBSCRIPTIONS.md. Old Figma file kRpPfjkCd5cCK4gwg3o3wq pages: 04 Prototype A (Signature), 09 Onboarding Redesign (38:6), 11 Identity Signature vs First Light (69:2917), 12 Integrated Home (83:6).
Status label vocabulary for canvas annotations (extend the brief's): IMPLEMENTED · TESTED (green) / IMPLEMENTED · UNTESTED (amber) / PARTIAL (amber outline) / HIGH-CONFIDENCE (blue) / NEEDS PROOF OF CONCEPT (violet) / NEEDS APPLE APPROVAL (orange) / NOT FEASIBLE (red) / FUTURE (grey).

## ADDENDUM (owner, 4 Dec) — Environmental design & philosophy. DEFINING PRINCIPLE: "Make discipline the default."
- Inspiration: environmental design, behavioural psychology, Atomic Habits, classical philosophy. The product actively shapes the user's digital AND physical environment so desired behaviour is easier and undesired behaviour harder — not just reminders.
- The app = a quiet, intelligent, philosophical companion guiding the day.
- Contextual guidance: short, purposeful, ACTIONABLE guidance woven into home, Live Activities, widgets, alarm experiences, blocking shields, commitment transitions. Every line prompts an immediate practical action that improves the environment. Example: bedtime Live Activity shows countdown to lights out; at bedtime it transitions to "Place me outside your room, plug me in and go to sleep." alongside next wake time and confirmed alarm status.
- Visual: almost entirely monochromatic — deep black, charcoal, graphite, muted grey, warm off-white. Refined editorial serif for philosophical content; clean modern sans for functional info. Subtle borders, generous negative space, restrained motion. Masculine, intellectual, timeless, premium; not aggressive or decorated. (Colour only where it carries state, e.g. muted green done / restrained warning — keep minimal.)
- Daily philosophy (optional, toggle): a changing daily quote integrated naturally into home. Marcus Aurelius, Epictetus, Seneca, Aristotle, Nietzsche, others. Accurately sourced; distinguish original quotations from modern paraphrases; translations must be public domain or licensed. Where appropriate connect the principle to a practical behaviour/commitment in the app. Not a quote app — philosophy complements, never dominates.
- Tone: calm, direct, deliberate, minimal. No excessive encouragement, no exclamation marks, no shame, no childish rewards, no motivational clichés. Discipline is designed into the environment, not summoned by willpower.
- Applies throughout all new Figma concepts; preserve all existing functionality; no implementation until approved.
- Quote library (sourced, PD translations): /tmp/claude-0/-home-user/57fe9548-a8fe-5889-9adc-b5caa2eafac5/scratchpad/lockin/PHILOSOPHY.md (being prepared). Use only quotes from it.

## ADDENDUM 2 (owner, 4 Dec) — decisions & refinements
- APPROVED: unified Commitment architecture (ARCHITECTURE.md) and Today / Plan / Progress navigation (NAVIGATION.md option C).
- Every feature is an expression of one philosophy: alarm gets you out of the bedroom; Desk Lock gets you to your computer; Sleep Lock removes distractions before bed; Focus Lock protects attention; Creator Mode = leverage social without being consumed. "Make discipline the default."
- Aesthetic: exceptionally premium, predominantly black/charcoal/grey/off-white; intellectual masculinity, classical philosophy, restraint, precision, Apple-quality minimalism. Refined serif for philosophy + clean sans for function. Optional changing daily quote, accurately sourced, PD/licensed translations (PHILOSOPHY.md). Not a quote app.
- Owner's guidance lines (use these):
  · Bedtime Live Activity: countdown to bedtime → at bedtime: "Place me outside your room, plug me in and go to sleep." + next wake time + alarm ARMING status (arming is verifiable via AlarmKit's scheduled alarms; Watch delivery/connectivity is NOT verifiable — never imply it).
  · Wind down: "Prepare your environment for tomorrow."
  · Wake: "Feet on the floor. The day has begun."
  · Desk Lock: "You made a commitment. Take your seat."
  · Focus: "One task. Undivided attention."
  · Creator Mode: "Create. Publish. Leave."
  · Blocked app: "You chose something more important."
  · Completed commitment: "Another promise kept."
  · Evening review: "Did your actions reflect your ambitions?"
- Architecture questions to resolve: (1) Is hiding navigation during EVERY active commitment too restrictive? Active alarm vs ordinary focus session may behave differently. (2) Nested commitments & intentional exceptions — e.g. 4 h work commitment containing a 15-min Creator window; the window must NOT unintentionally remove unrelated restrictions (exception = scoped delta on the parent, not a replacement). Emergency access safe and straightforward.
- Design around what actually exists; annotate proposed functionality. Never imply Apple Watch connectivity or wrist delivery is verified.
- Do NOT modify the alarm engine or production branches during the exploration.
- Home must let these coexist WITHOUT clutter via contextual states & progressive disclosure: current commitment; next commitment; sleep schedule + interactive dial; alarm status; contextual guidance; daily philosophy; Creator Mode access; daily adherence. Open app → immediately know what to do now, what's next, and whether the environment is configured to support the intention ("environment readiness"). Challenge the existing layout; don't challenge the simplicity of the philosophy.
