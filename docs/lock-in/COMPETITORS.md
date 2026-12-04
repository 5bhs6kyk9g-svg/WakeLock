# LOCK IN / WakeLock: Competitor Report

Prepared 4 Dec 2026 for the LOCK IN product evolution (BRIEF.md, "Competitive research").
Scope: SocialLite, Opal, One Sec, ScreenZen, Jomo, Freedom, Alarmy, Structured, Apple Clock alarms, Apple Health/Clock sleep schedule. Extra products chosen for relevance: **Brick** (physical blocker, with Unpluq noted), **Clearspace** (effort-based unlock), **BePresent** (accountability and social), **Rise** (sleep and energy scheduling).

## Method and evidence caveats (read first)

- **Direct page fetching was blocked in this session.** apps.apple.com, habitdoom.com and other hosts did not resolve, so App Store listings could not be opened directly. All findings come from web-search result extracts of the cited pages, all accessed **4 Dec 2026**. Any figure taken from a search extract is marked as reported. Before any number goes into marketing or the paywall, open the App Store listing in the AU storefront and confirm it.
- **Many third-party review sites are run by competing apps** (for example habitdoom, unhookd, tryfoco, stilltabs, minulo and getfaithlock all sell blockers). Their verdicts are treated as directional. Vendor-owned pages are labelled **(vendor)**.
- **Prices are USD unless marked A$.** AUD figures were rarely findable. Where none was found, the entry says "AUD not found".
- **[UNVERIFIED]** means a single source, conflicting sources, or an inference.
- **No Reddit thread could be retrieved directly.** Reddit sentiment comes second-hand through aggregators (for example unscroll.io, which claims to summarise 377 Reddit comments on Opal) and is labelled that way.

---

## 1. Executive summary: 10 points

1. **Pre-commitment is the strongest proven pattern, and no product connects it to waking up.** Opal's Deep Focus (a session that cannot be ended early) is the feature reviewers praise most. Alarmy's mission-to-dismiss is the proven pattern for waking. No competitor chains *wake enforcement → desk arrival → blocked deep work → sleep lock* into one commitment. **That chain is the gap LOCK IN can own.**
2. **iOS blocking is not truly unbreakable, and honest competitors say so.** Opal, Freedom and Jomo can all be undone by revoking Screen Time access in Settings. Freedom's own support documentation reportedly says Locked Mode cannot prevent this unless a separate Screen Time passcode is set. Brick's physical tag is the only mechanism reviewers treat as genuinely hard. Our "Locked In" tier should be worded as *maximum friction plus an honest emergency path*, never as "impossible to bypass".
3. **Friction tools stop working as the novelty fades.** ScreenZen's and One Sec's pauses can be waited out, and reviewers say tapping through becomes automatic after a few weeks. Commitment beats nudging for this audience. Pauses still fit Flexible mode.
4. **SocialLite shows that the "feed-less social" demand is real** (it reportedly has roughly 19k US ratings at about 4.7). Its architecture is fragile: CSS hiding inside in-app web views, Instagram login flags and CAPTCHAs, slow loading, and a FAQ stating that posting is "limited by Instagram". **SocialLite has no real in-app publishing.** Its "Post Mode" temporarily unblocks the *native* app. LOCK IN's Creator Mode should be built on the same honest fallback (a timed native-app unlock window), with web or API publishing only where it is proven.
5. **Opal sets the premium bar for visual polish and onboarding.** Its onboarding is a roughly 12-step personal quiz with a "years of your life" projection shown before a soft paywall with a 7-day trial. Adopt the structure: personal answers lead to a personal plan, then the paywall. Do not adopt the guilt statistics; the brief forbids invented statistics, and that tone does not fit the brand.
6. **Gamification is a known irritant for an adult audience.** Opal's gems and score are called "bloat" by some reviewers, and BePresent's leaderboards suit a younger audience. A restrained adherence report (6/7 wakes kept, 11/12 focus blocks kept) will feel more premium to an ambitious 18 to 40 audience.
7. **The scheduling and blocking split is an opportunity.** Structured is the best visual day planner but blocks nothing. Opal and Jomo block on schedules but are not day plans. Apple's Sleep schedule ties wind-down and Sleep Focus to the alarm but enforces nothing. **One timeline where each block carries its own rules** is unclaimed territory.
8. **Desktop is weak almost everywhere except Freedom.** Opal's Mac app is reportedly a "lighter port", and one source cites an unfixed bypass bug. Freedom leads across devices but its iOS app is called "an afterthought". A Mac Desk Lock that *confirms arrival* is unique; no competitor found does it.
9. **Billing trust is a recurring complaint category** (Opal auto-renewal after trial, Freedom refunds and billing, Clearspace's hard-to-find cancel page, BePresent's signup and cancel confusion, Alarmy's subscription prompt on launch). Transparent trial and renewal wording is a differentiator in itself, and the brief already requires it.
10. **Alarm apps moved to Apple's AlarmKit in iOS 26.** It gives Clock-equal alarms that break through Silent mode and Focus, with Live Activity countdowns. Alarm reliability alone is no longer a moat. The moat is *what the alarm unlocks*: waking up proves the morning commitment, and the system carries it forward.

---

## 2. Comparison table

Legend for blocking strength: **None** < **Nudge** (pause, dismissible) < **Soft** (Screen Time shield, ending is easy) < **Committed** (cannot end the session in-app, but OS access can be revoked) < **Physical** (needs an external object). Prices are USD per year unless noted, as reported. **(R)** = reported by third parties [UNVERIFIED].

| Product | Price (reported) | Platforms | Blocking strength | Scheduling | Social-media handling | Alarm | Sleep | Mac |
|---|---|---|---|---|---|---|---|---|
| **SocialLite** | $29.99/yr, $9.99/mo (vendor, Nov 2026); older (R) ranges $19.99–$47.90/yr; no free tier for new signups; no lifetime found | iOS, Android | Soft (Screen Time redirect from native apps) | Limited (Post Mode timer) [UNVERIFIED for more] | **Core:** in-app web versions with Reels, Explore and feeds hidden; DMs and Stories kept | No | No | No |
| **Opal** | $99.99/yr, $19.99/mo, $399 lifetime (R); AU storefront shows "Yearly Plan $129.99" and "Opal Pro Yearly $103.99" (currency unlabelled) | iOS, Android, Mac, Chrome ext. (R) | Committed (Deep Focus, Pro only) | Recurring rules, sessions; free tier = 1 rule (R) | App or category block only | No | Opal Score folds in sleep (R) | Yes, "lighter port" (R) |
| **One Sec** | Free for 1 app; Pro $19.99/yr in one US listing (R); other figures $25–$50/yr; lifetime $50–$99.99 (conflicting) | iOS, Android, Mac, browser ext. (R) | Nudge (breathing pause, "open anyway") | Minimal | Pause before opening; no content filtering | No | No | Yes (R) |
| **ScreenZen** | Free, donation-supported (R) | iOS, Android | Nudge to Soft (pause, open limits, strict blocks, settings lock) | Time ranges, open counts | App-level only | No | No | No [UNVERIFIED] |
| **Jomo** | Free tier; annual ~$29.99 (R); conflicting $14.99 figure | iOS, Mac (Apple-only) (R) | Soft to Committed ("Strict Mode" paid) | Routines, templates, budgets | App-level only | No | Apple Health integration (paid) (R) | Yes (R) |
| **Freedom** | $39.99/yr, $8.99/mo, lifetime $99.50–$199 (conflicting) (R); AU anecdote "$63 AUD/yr" | Mac, Win, iOS, Android, ChromeOS, browsers | Committed (Locked Mode, Premium); iOS gap (see §4.6) | Recurring sessions, cross-device sync | Website and app blocklists | No | No | **Yes (strongest)** |
| **Alarmy** | ~$59.99/yr, ~$7/mo, 7-day trial (R); App Store IAP range $4.99–$69.99 (R) | iOS, Android | Not a blocker (alarm missions) | Alarm schedules | None | **Yes, mission-to-dismiss** | Sleep sounds and insights (Premium) (R) | No |
| **Structured** | Free core; Pro yearly $9.99–$49.99, lifetime $99.99 (US, Nov 2026) (R); AU A$11.99/mo (price tracker, Sep 2026) | iOS, Android, Mac, Web | None | **Best-in-class timeline**, inbox, recurrence | None | Task notifications only | No | Yes |
| **Apple Clock (AlarmKit era)** | Free | iOS, watchOS | None | Alarms, sleep schedule | None | Yes; Silent and Focus break-through | Linked to sleep schedule | No |
| **Apple Health / Sleep Focus** | Free | iOS, watchOS | Notification filtering only (Sleep Focus) | Weekday/weekend schedules, 15 min–3 h wind-down | Notifications filtered; apps not blocked | Wake alarm | **Schedule, Sleep Score (watchOS 26)** | No |
| **Brick** | $59 one-off device, no subscription; Brick Night $129 (R) | iOS, Android + NFC tag | **Physical** (5 emergency unbricks) | Schedules (R) | App-level only | No | Brick Night (bedroom) | No (phone only) |
| **Clearspace** | $44.99/yr, $6.99/mo; 1 app free; students free (R) | iOS (R) | Nudge to Soft (push-ups, delay, strict mode) | Schedules (R) | App-level only | No | No | No [UNVERIFIED] |
| **BePresent** | $59.99/yr, 1-week trial (R); $79/yr outlier | iOS (Android waitlist) (R) | Soft to Committed ("Beast Mode") (R) | Goals, streaks | App-level only | No | No | No |
| **Rise** | $69.99/yr, 7-day trial (vendor) | iOS, Android | None | Circadian energy schedule | None | Smart alarm (R) | **Sleep debt, melatonin window** | No |

---

## 3. Per-product sections

### 3.1 SocialLite (priority: feeds the Creator Mode feasibility study)

**Positioning and audience.** "Block Reels and Shorts, keep your DMs." The pitch is *social media without the addictive parts*: algorithmic feeds, Reels, Shorts and endless recommendations ([sociallite.app](https://sociallite.app/), vendor). It runs separate tracks for students ([/students](https://sociallite.app/students/)) and parents ([/parents](https://sociallite.app/parents/)).

**Architecture (most important finding).**
- **iPhone:** "opens optimized in-app versions of each platform and hides the short-form sections with CSS" ([sociallite.app/for-apple](https://sociallite.app/for-apple/), [FAQ](https://sociallite.app/faq/), vendor). This is a web-view wrapper that injects CSS (and probably JS) into the mobile websites. It does **not** modify the native apps. As the FAQ notes, iOS doesn't let any app change what happens inside another app.
- **Native-app redirect:** SocialLite requests Screen Time (FamilyControls) permission and shields the native Instagram, YouTube and other apps. Opening them shows a SocialLite shield with a button to open the platform inside SocialLite instead. One reviewer calls this "the core of how it works on iPhone" ([habitdoom review](https://habitdoom.com/blog/sociallite-review), competitor-run). The student page says to "turn on native app blocking so tapping Instagram on your home screen cannot pull you back into Reels."
- **Android works differently:** it uses the Accessibility permission to detect Reels, Shorts or Spotlight inside the *native* apps and block them on the spot (vendor FAQ). Apple offers no equivalent API on iOS.
- **Platforms:** Instagram and YouTube are mature. The FAQ says "TikTok, Snapchat, LinkedIn, X and Facebook are still in beta and may have some rough edges" (vendor). One third-party guide says the US App Store description does not mention TikTok ([minulo](https://minulo.app/en/sociallite-tiktok.html), competitor) [UNVERIFIED either way]. A parents page describes a TikTok mode that "opens into their messages with no For You feed" and a "posting block" that removes the record and upload button ([/parents/platforms](https://sociallite.app/parents/platforms/)).
- **Login:** the FAQ says users sign in directly with each platform and that "credentials go directly to the social media platform; they never pass through SocialLite's servers" (vendor). Technically, though, the password is typed into a page rendered by SocialLite's own WKWebView, which can in principle read it. Users have to trust this claim.
- **Posting:** the FAQ says posting to Instagram through SocialLite "is limited by Instagram, not by us". The workaround is **Post Mode**: it "unlocks your apps for an amount of time you set, so you can post, then brings you back into SocialLite." A version note describes a 10-minute unlock ([search extract of FAQ and version history](https://sociallite.app/faq/)). The listed limitations include sending videos, viewing photos in DMs, interacting with polls on Stories, and music on some posts, Stories and Notes. One user review says you cannot post with music or to a Close Friends Story.
- **Feasibility takeaway:** SocialLite's real "creator" path is a **timed native-app unlock**, not in-app publishing. This is the most important evidence for our feasibility study.

**Reviews about breakage and logins.**
- Repeated CAPTCHAs at Instagram login. Instagram "suspected someone logging into my account". Forced password changes. A reported suspension. The developer replied that "Instagram flagged the login" ([App Store reviews via search](https://apps.apple.com/us/app/sociallite-block-reels-shorts/id6757661674)).
- One analysis of 349 App Store reviews (Nov 2026) found about a third of the *negative* ones mention slow loading, getting logged out, or features not working, and 3 that mention Instagram flagging the login ([habitdoom](https://habitdoom.com/blog/sociallite-review), competitor-run) [UNVERIFIED].
- An update note mentions fixing login failures on iPhones with a Home button. The FAQ tells users to reset their password, change 2FA method, or force-quit and re-login.
- **Naming confusion:** listings exist under id6757661674 ("SocialLite-Block Reels&Shorts", also "SocialLiteApp"), plus an older listing [UNVERIFIED which is canonical]. Rating snapshots conflict: about 19,291 US ratings averaging 4.7 ([snowscroll](https://snowscroll.com/sociallite-alternative)); the vendor claims "4.8, 55K+"; one listing shows 2.3 from 86 ratings [UNVERIFIED, possibly a regional or copycat listing].

**Onboarding.** Pick apps in Apple's FamilyActivityPicker, match each to SocialLite's platform list, grant Screen Time, and the paywall comes after the subscription prompt. A reviewer reports about 4 minutes of setup after purchase (habitdoom). Paywall: subscription is required for new signups and "a free trial is not guaranteed" (vendor terms, updated 16 Nov 2026, via [stilltabs](https://stilltabs.com/compare/is-sociallite-legit)).

**Navigation and IA.** A platform launcher, then a per-platform web view with per-feature toggles (hide feed, hide Reels, hide Explore, block feed but keep Stories). Exact tab structure [UNVERIFIED].

**Pricing.** US$9.99/mo or US$29.99/yr reference prices (vendor, via [dev.to](https://dev.to/ayumu_kitabayashi_8e0de96/cyber-monday-a-get-button-then-a-plan-screen-is-sociallite-free-on-iphone-and-which-price-will-3jom)). Older range $6.99–$17.99/mo, $19.99–$47.90/yr (checked Oct 2026) [UNVERIFIED]. No lifetime option found. AUD not found.

**Strongest:** keeps the useful parts (DMs, Stories, search) while removing the feed, and the native-app redirect closes the obvious bypass. **Weakest:** slow web versions, login flags, missing features (video DMs, music, Close Friends), beta platforms, required subscription. **Technical limits:** it cannot touch native apps on iOS, so the whole iPhone product depends on mobile-web parity and on Meta, TikTok and others not blocking embedded web views. Google OAuth is blocked in WKWebView (see §4.2), which affects "Continue with Google" logins.

**Opportunity for LOCK IN:** make the time-boxed unlock a *scheduled commitment* ("Creator window 6:00–6:15"), not an ad-hoc escape. Use official publishing APIs where eligible, and never claim feature parity with the native apps.

### 3.2 Opal

**Positioning:** a premium "screen time for focus" app with heavy brand polish. Reviewers repeatedly call it "polished" or "premium" ([lifestack](https://lifestack.ai/blog/opal-focus-app), [monktag](https://monktag.com/en/blogs/recursos/opal-app-review)).

**Onboarding:** about 12 steps ([César Álvarez on X](https://x.com/cesaralvarezll/status/2032513612497969591)). A chat-style quiz asks for name, goals, age, "what best describes you" and daily screen time ([retention.blog](https://www.retention.blog/p/chat-based-onboarding)). That feeds the payoff "Opal will get you back five years of your life", or "on track to spend 17 years of your life looking down at your phone" ([retention.blog hook](https://www.retention.blog/p/does-your-onboarding-have-a-hook)). Then a custom pre-prompt, the Screen Time permission, the FamilyActivityPicker, and a soft paywall: yearly plan with about a 58% discount framing and a 7-day trial. Closing it reportedly leads to a weekly-plan offer ([Stan Koval](https://stankoval.substack.com/p/onboarding-growth-analysis-opal-app)). The founder says the paywall should be "as early as possible… but not too early" and talks about running 121 A/B tests ([SubClub](https://subclub.com/episode/lessons-from-121-ab-tests-kenneth-schlenker-opal)).

**Scheduling:** recurring rules (schedule, time limit, open limit) plus on-demand sessions. The free tier gets 1 rule (R). **Blocking:** Deep Focus means sessions "you genuinely cannot end until the timer runs out" (Pro). Bypass: revoke Screen Time access in Settings ([tryhugo](https://www.tryhugo.app/blog/opal-app-review-2026), [floviu](https://floviu.com/blog/opal-app-review/)).

**Visual identity:** dark, gem and score motifs, polished. **Gamification:** Opal Score and Focus Gems, which some reviewers call "bloat" (makeheadway via unscroll).

**Pricing:** $19.99/mo, $99.99/yr, $399 lifetime (R, Jul–Sep 2026 sources) ([unhookd](https://unhookd.app/blog/opal-pricing-is-it-worth-99)). The AU storefront extract lists "Yearly Plan $129.99" and "Opal Pro Yearly $103.99" ([apps.apple.com/au](https://apps.apple.com/au/app/opal-screen-time-control/id1497465230)), likely A$ [UNVERIFIED].

**Complaints:** core features sit behind the paywall; auto-billing after the trial (anecdotal); occasional bugs when adding apps; Mac bypass bug reportedly unfixed since 2025 ([tryhugo](https://www.tryhugo.app/blog/opal-app-review-2026)) [UNVERIFIED]; aggregated Reddit and review sentiment at [unscroll.io](https://www.unscroll.io/alternatives-to/opal-screen-time-app).

**Strongest:** brand, onboarding, Deep Focus. **Weakest:** price, gamification, weak Mac app, no alarm or sleep enforcement, no social nuance (all or nothing). **Opportunity:** match Opal's craft with an adult tone, at half the price, adding wake and desk commitments.

### 3.3 One Sec

**Positioning:** evidence-led friction, a breathing pause before opening an app. It cites a Max Planck and Heidelberg study reporting a 57% reduction in opens ([tryhugo](https://www.tryhugo.app/blog/one-sec-app-review-2026)); that figure comes from the vendor's own claim. **Mechanism:** historically Shortcuts automations; now also the Screen Time API. Shortcuts automations can be disabled, and the pause has a continue button ([blok](https://www.blok.so/resources/one-sec-app-review-does-adding-friction-actually-reduce-screen-time)).

**Technical limits (first-party):** the One Sec developer has posted on Apple Developer Forums about iOS 26 problems: DeviceActivity not firing, impossible usage data, unpredictable shield tokens, and no API to reopen the target app after an intervention ([forum thread 819997](https://developer.apple.com/forums/thread/819997), [riedel.wtf](https://riedel.wtf/state-of-the-screen-time-api-2024/)).

**Pricing:** free for one app; Pro reportedly $19.99/yr in the US with lifetime $99.99 ([detox.so](https://detox.so/blog/one-sec-review)); other sources give $25–$50 [conflicting]. **Weakest:** "open anyway" means a determined user always gets through; no time limits. **Lesson:** the pause works as *Flexible* strictness and for moments outside a commitment, not as the core.

### 3.4 ScreenZen

**Positioning:** a free, donation-supported friction tool: pause plus intention prompt, delays that grow with each open, open limits, strict blocks, and a lock on its own settings ([App Store via search](https://apps.apple.com/us/app/-/id1541027222), [tryfoco](https://www.tryfoco.com/screenzen-review/)). Ratings about 4.7–4.9 (R).

**Complaints:** "after a few weeks, tapping through the pause becomes automatic" ([lifestack](https://lifestack.ai/blog/screenzen-review)). After one update the generic Apple "restricted" screen appeared instead of the branded shield ([justuseapp](https://justuseapp.com/en/app/1541027222/screenzen-screen-time-control/reviews)), which shows how fragile shield customisation can be.

**Strongest:** free, a thoughtful *settings lock* (friction on changing the rules themselves). **Lesson:** "commit to the rules, then the rules are locked" is the right pattern for Committed mode. Free competitors set price anchors, so LOCK IN has to justify payment through the integrated wake, desk and sleep system, not through blocking alone.

### 3.5 Jomo

**Positioning:** an Apple-only blocker with routines, templates, screen-time budgets, open limits, Apple Health integration, reports and "Squads" ([itechguides](https://www.itechguides.com/products/jomo/), [screentimeindex](https://screentimeindex.com/posts/jomo-app-review/)). Strict Mode: "no bypass" from the shield, but turning Jomo off via Settings › Screen Time remains possible, so it is "a friction tool rather than a true lock".

**Pricing:** free tier (1 session, 1 limit, 1 budget); annual about $29.99 adds Strict Mode, Health integration and multiple budgets (R); conflicting $14.99 figure ([rtriv](https://rtriv.io/en/blog/jomo-app-review)). About 4.8 stars, 5k+ reviews (R).

**Strongest:** reusable *templates and routines*, closest to our Focus Lock presets. **Weakest:** thin analytics vs Apple's; few recent complaints found. **Lesson:** templates prove the "preset → strictness" model; ours should ship opinionated presets (DEEP WORK, CREATOR, SLEEP).

### 3.6 Freedom

**Positioning:** the cross-device veteran (since 2011) covering Mac, Windows, iOS, Android and browsers ([Wikipedia](https://en.wikipedia.org/wiki/Freedom_(application))). Sessions sync across devices; Locked Mode (Premium) allows "one minute to undo, then the session cannot be ended". One source instead says a locked session can be ended once every 7 days [conflicting].

**iOS gap:** according to [getfaithlock](https://www.getfaithlock.com/resources/freedom-app-blocker-guide) (competitor), Freedom's own support documentation says Locked Mode does not prevent disabling Freedom's Screen Time permission unless a Screen Time passcode is set [UNVERIFIED primary]. Reddit quote via review: "The iOS app feels like an afterthought."

**Pricing:** $39.99/yr, $8.99/mo, 7-day trial; lifetime $99.50 (sale) to $199 [conflicting]. An Australian user anecdote says "$63 AUD for the year" ([Freedom AU listing extract](https://apps.apple.com/au/app/freedom-block-distractions/id1269788228)) [UNVERIFIED].

**Complaints:** Trustpilot reviews cite refund and billing opacity and desktop bypass workarounds ([lockinmcp](https://www.lockinmcp.com/blog/freedom-app-blocker-guide), [blok](https://www.blok.so/resources/freedom-app-review-does-blocking-websites-and-apps-actually-work)).

**Lesson:** cross-device sync is valued, but Freedom's IA is utilitarian. LOCK IN's Mac role should be *arrival confirmation plus status*, with desktop blocking as a later phase.

### 3.7 Alarmy

**Positioning:** "the world's most annoying alarm". Missions to dismiss: photo, math, shake, QR or barcode, household-item hunt, typing, walking, squats, memory tiles, chainable ([alar.my](https://alar.my/en/blog/best-alarm-apps-2026-compared), vendor). Premium adds Wake Up Check (a post-dismissal check that you are still awake), walking and squat missions, chaining, louder sound, and removes ads ([wakeupbroo](https://www.wakeupbroo.com/blog/is-alarmy-free), competitor). Its business is bootstrapped and large: a reported ₩46bn in revenue ([review-rounds](https://review-rounds.com/alarmy-business-model-bootstrapped-alarm-app/)).

**Onboarding and paywall:** the subscription "pops up first thing when opening the app" (review via [justuseapp](https://justuseapp.com/en/app/1163786766/alarmy-morning-alarm-clock)). The Adapty paywall library has an example ([adapty](https://adapty.io/paywall-library/alarmy/)).

**Pricing:** about $59.99/yr, about $7/mo, 7-day trial (R). AUD not found (an old "Alarmy Pro" paid app showed A$12.99).

**Technical:** on iOS 26 with the Alarm permission, alarms reportedly ring even after a force-quit, but with a *default* sound ([wakeupbroo](https://www.wakeupbroo.com/blog/how-does-alarmy-work)) [UNVERIFIED secondary]. An AlarmKit regression in an iOS 26.2 beta was reported on [Apple forums](https://developer.apple.com/forums/thread/809398).

**Complaints:** features moved behind the paywall (barcode, steps, photo), aggressive subscription prompts, ads.

**Strongest:** proven willingness to pay for enforced waking. **Weakest:** loud and gimmicky identity; nothing happens after waking. **Lesson:** WakeLock's silent wrist alarm plus "leave the bedroom" dismissal is a calmer, more premium version of the same need; carry the momentum into the next commitment.

### 3.8 Structured

**Positioning:** a visual day planner with a single vertical timeline, colour-coded tasks, and an inbox for untimed tasks you drag onto the timeline ([lifestack](https://lifestack.ai/blog/structured-app-review)). About 4.8 from about 169k ratings (R).

**IA:** Structured 4.0 brought a bottom tab bar (Inbox · Timeline views · Structured AI · Settings). On iOS 26 the tab bar floats with the add button beside it ([structured.app/blog/4-0](https://structured.app/blog/4-0), [/ios26](https://structured.app/blog/ios26), vendor). There is an Energy Monitor driven by manual ratings.

**Pricing:** free core; Pro yearly $9.99–$49.99 (regional and tiered) and $99.99 lifetime, US Nov 2026 ([notchowl](https://www.notchowl.com/blog/structured-app-review)). The lifetime price rose from $29.99 to $99.99 (R). AU: A$11.99/mo (price tracker, Sep 2026, [subpriced](https://subpriced.com/es/service/structured/australia)).

**Complaints:** recurring tasks are limited on the free tier; feature gaps across platforms; lifetime price increases. **Weakest (for us):** no enforcement at all. **Lesson:** the timeline spine plus "inbox → drag to time" is the benchmark interaction for our Schedule view; each block should *also* carry a lock preset.

### 3.9 Apple Clock alarms (iOS 26 / AlarmKit)

Clock offers alarms and the sleep-schedule wake alarm. Since WWDC25, **AlarmKit** gives third-party apps alarms that break through Silent mode and Focus with a full-screen or banner alert, a Stop button, an optional snooze or custom button, a custom countdown Live Activity on the Lock Screen and Dynamic Island, and app code that runs on a button tap. It requires user authorisation (`NSAlarmKitUsageDescription`), which users can revoke in Settings ([WWDC25 session 230](https://developer.apple.com/videos/play/wwdc2025/230/), [wwdcnotes](https://wwdcnotes.com/documentation/wwdc25-230-wake-up-to-the-alarmkit-api/)). AlarmKit reportedly keeps no store of fired alarms [UNVERIFIED].

**Lesson:** the reliability parity that third-party alarm apps used to lack is now available. Our edge has to be dismissal design (physical action, Watch-first silence) and continuity into the day.

### 3.10 Apple Health / Clock sleep schedule (Wind Down, Sleep Focus)

Set up in Health › Sleep › Full Schedule & Options. You get weekday and weekend schedules, a wind-down of 15 min to 3 h before bedtime, and Sleep Focus that "turns on at the beginning of the wind down period". Sleep Focus filters notifications and calls, and can tell others you are unavailable. Wind Down can show selected shortcuts on the Lock Screen ([Apple Support](https://support.apple.com/guide/iphone/set-up-a-sleep-schedule-iphaf56dceb4/ios), [Apple Support 108906](https://support.apple.com/en-in/108906)). Sleep Score in watchOS 26 is based on duration, consistency and interruptions; it needs Apple Watch data ([livity](https://livity-app.com/en/blog/apple-sleep-score-explained)) [UNVERIFIED components].

**Strongest:** free, system-level, Watch integration, the famous bedtime and wake dial. **Weakest:** no app *blocking* (only notification filtering), one schedule per day, no enforcement or adherence framing. **Lesson:** keep the dial metaphor users already understand. LOCK IN adds what Apple will not do: real restrictions during wind-down and sleep, and honest adherence numbers.

### 3.11 Brick (and Unpluq)

A $59 NFC "Brick" with no subscription; you tap the phone to lock or unlock app sets. There are 5 emergency unbricks, reset on request within about 2 business days, though sources disagree on this. Brick Night costs $129 ([cybernews](https://cybernews.com/reviews/brick-phone-blocker-review/), [lifestack](https://lifestack.ai/blog/brick-app-review), [digitalfengshuiguide](https://www.digitalfengshuiguide.com/blog/brick-vs-unpluq-physical-phone-blocker)).

**Complaints:** leaving home with the phone bricked burns emergency unlocks; one Reddit user reported a settings or restart bypass [UNVERIFIED]; phone only; the Phone app cannot be blocked. **Unpluq** is a subscription with a tag included in Premium, plus "digital barriers"; no 2026 pricing found.

**Lesson:** *physical presence* is the most trusted commitment device, and WakeLock already uses it for waking (leave the bedroom). A **limited number of emergency exits** is a clear, humane strictness model to adopt for Locked In.

### 3.12 Clearspace

Effort-based unlock (push-ups, delay timer, optionally maths or typing), group challenges ([unhookd](https://unhookd.app/blog/clearspace-app-review-2026)). Priced at $6.99/mo or $44.99/yr, 1 app free, students free (R); Family tier $79.99 (R). About 4.7 from about 9k reviews. **Complaints:** lag, a hard-to-find cancellation path, and strict mode bypassable on the free tier (R). **Lesson:** "earn access with effort" fits the discipline audience but can turn gimmicky. Our analogue is "earn Creator Mode by completing Deep Work", which is optional and Future.

### 3.13 BePresent

Screen Time API blocking plus streaks, daily goals, weekly leaderboards, friend challenges, a "Beast Mode" lock, and an accountability partner who gets a text if you exceed your goal ([pluggedin](https://www.pluggedin.com/blog/bepresent-screen-time-app-review/), [getenough](https://www.getenough.app/blog/top-5-screen-time-apps)). Priced at $59.99/yr after a 1-week trial (R). About 4.8 from about 58k US ratings (Jul 2026, R).

**Complaints:** repeated Screen Time permission prompts; confusing signup and cancellation. **Lesson:** accountability partners are powerful, but leaderboards conflict with our "not a kids' habit tracker" principle. An *optional private accountability partner* who gets a weekly adherence report could fit later (Future).

### 3.14 Rise

A sleep-debt and circadian "energy schedule" with a melatonin window and smart alarm. Priced at $69.99/yr with a 7-day trial (vendor, [risescience.com](https://www.risescience.com/blog/rise-app-review)); older reports say $59.99. **Lesson:** a sleep-debt framing based on the user's own data, written honestly, is valued. Our "scheduled sleep opportunity" stays honest about measuring *scheduled* time, not *actual* sleep, unless Health data exists.

---

## 4. Technical limitations observed across competitors (input to feasibility)

1. **Screen Time APIs** (FamilyControls, ManagedSettings, DeviceActivity):
   - **Shield cap of 50 tokens:** Apple's ShieldSettings documentation reportedly caps a shield at **50 application tokens**, and the same applies to web domains and categories. Developers report that going over 50 silently shields *nothing* ([forum 733361](https://developer.apple.com/forums/thread/733361), [Medium](https://medium.com/@yosshi4486/limitations-of-screen-time-related-apis-3ebf7c371962)).
   - **Store cap:** up to 50 named ManagedSettingsStores per process ([WWDC22](https://developer.apple.com/videos/play/wwdc2022/110336/)).
   - **Shield UI:** the shield can only change its text, icon and colours plus limited button actions.
   - **Reliability:** DeviceActivity callbacks are unreliable at times (One Sec forum thread; a non-repeating interval not re-locking per [forum 820956](https://developer.apple.com/forums/thread/820956)). Tokens can change silently.
   - **Monitor memory:** a 6 MB extension memory limit is reported [UNVERIFIED].
   - **Revocable authorisation:** the user can revoke authorisation in Settings, so every competitor's "strict" mode is bypassable this way, unless the user sets a Screen Time passcode they do not know.
   - **Clock bypass:** changing the date and time manually can bypass Screen Time limits ([forum 809318](https://developer.apple.com/forums/thread/809318)).
2. **Embedded-web login:** Google blocks OAuth in WKWebView (`disallowed_useragent`) ([Google Developers blog](https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/)). TikTok's "Continue with Google" and similar logins will fail inside a web view; that flow would need `ASWebAuthenticationSession`, which does not share cookies with a WKWebView by default [inference]. Instagram flags embedded-browser logins as suspicious (SocialLite reviews).
3. **Instagram official publishing:** through the Instagram API, professional (Business or Creator) accounts only: feed images, carousels, Reels, and Stories with restrictions (no link, poll or question stickers via API; Stories reportedly business accounts only). The publishing cap is reportedly **100 posts per rolling 24 h** (50 cited for carousels in one source) ([lots.social](https://blog.lots.social/instagram-api-publishing-limits-and-requirements), [outstand](https://www.outstand.so/blog/instagram-reels-stories-api)) [check against developers.facebook.com]. Requires Meta app review. Personal accounts cannot use it.
4. **TikTok official publishing:** Content Posting API Direct Post; **unaudited clients can post only privately**, and the account itself must be private ([TikTok docs](https://developers.tiktok.com/docs/en/content-posting-api-reference-direct-post)). Third parties report up to 5 users per 24 h for unaudited clients [UNVERIFIED]. "Upload to inbox" (drafts finished in the TikTok app) reportedly needs no audit [UNVERIFIED].
5. **Instagram web upload:** desktop instagram.com supports feed photos, carousels and Reels. Mobile-Safari posting is **unconfirmed** ([hopperhq](https://www.hopperhq.com/blog/how-to-post-to-instagram-from-desktop/)). A WKWebView with a desktop user-agent may expose the uploader, but that is fragile and needs a proof of concept [UNVERIFIED].
6. **Platform terms:** Meta has sued operators of automated clients and clone sites ([Meta newsroom](https://about.fb.com/news/2020/06/automation-software-lawsuits/)). Instagram's terms prohibit collecting other people's credentials. No ruling was found on "user-operated web views with CSS hiding". Treat this as a legal and ToS risk requiring counsel, not as cleared.
7. **AlarmKit:** requires authorisation, which is revocable. A regression was reported in an iOS 26.2 beta.

---

## 5. Patterns to adopt / avoid

### Adopt (as principles, not copies)
- **Decide-in-advance commitment** (Opal Deep Focus, Freedom Locked Mode, Brick): the lock is chosen while clear-headed and cannot be cancelled in the moment, with a defined emergency path.
- **A limited, visible emergency budget** (Brick's 5 unbricks): it is humane and honest, and it makes every use meaningful.
- **A rules lock** (ScreenZen's settings lock, Freedom's 1-minute undo window): changing a commitment while it is active needs a waiting period.
- **Native-app shield → controlled alternative redirect** (SocialLite): the shield offers the *approved* path ("Open Creator Mode"), not just a dead end.
- **A time-boxed native unlock for posting** (SocialLite Post Mode): the honest fallback for creation, which we can turn into a scheduled Creator window.
- **Personal-quiz onboarding → generated plan → paywall** (Opal): with the brief's questions, producing an editable schedule, without guilt statistics.
- **Timeline spine plus inbox-to-time** (Structured): the benchmark for the Schedule view. Add a lock preset badge on each block.
- **Apple's sleep dial and wind-down semantics** (Health/Clock): use the vocabulary users already know (bedtime, wake, wind-down), then add enforcement.
- **Templates and presets** (Jomo): opinionated defaults (DEEP WORK / CREATOR / SLEEP) so users do not configure dozens of settings.
- **A custom permission pre-prompt** before the system Screen Time and AlarmKit prompts (Opal).

### Avoid
- **"Impossible to bypass" claims.** Settings revocation and time changes defeat every Screen Time app.
- **Gems, scores, leaderboards and confetti** (Opal, BePresent). They read as "bloat" and childish to our audience.
- **Guilt projections and invented statistics** ("17 years of your life") in onboarding.
- **A subscription prompt on every launch, and hidden cancellation** (Alarmy, Clearspace, Freedom, BePresent complaints).
- **Feature parity promises for web-wrapped social.** Expect slow loading, logouts, missing video, music and Close Friends.
- **Pure friction as the core** (ScreenZen, One Sec). Habituation sets in within weeks.
- **A loud, gimmicky alarm identity** (Alarmy). Use a calm, silent wrist alarm with physical enforcement instead.
- **Desktop as an afterthought** (Opal, and Freedom's iOS app). Whichever platform is secondary must still feel first-class within its narrower scope.
- **A shield that silently fails when more than 50 apps are selected.** Validate the selection and fall back to categories.

---

## 6. Where LOCK IN wins (positioning)

**The category gap:** every competitor owns one slice:

- Alarmy: get up.
- Opal, Freedom, Jomo: don't get distracted.
- SocialLite: social without the feed.
- Structured: see your day.
- Apple: sleep on schedule.

**Nobody connects them into a single commitment that starts the night before and carries through the morning.**

**LOCK IN's position:** *"Decide once. Execute daily."* LOCK IN is the only app where:
1. **The night enforces the morning.** Wind Down progressively restricts apps (beyond Apple's notification-only Sleep Focus), so you actually get to bed on time.
2. **Waking requires physical action, and that action starts the day.** It is a silent Watch alarm, not a loud phone, and dismissing it leads into Desk Lock and then a Deep Work lock. Alarmy stops at dismissal.
3. **The desk is a checkpoint.** Mac arrival confirmation is something no competitor offers; describe it honestly as "confirmed at your Mac", not "verified productive".
4. **Social is scheduled, not banned.** A Creator window uses official publishing APIs where eligible, a timed native unlock otherwise, and a feed-free web view only after a proof of concept. Competitors are either all-or-nothing (Opal) or feed-free but always-on (SocialLite).
5. **One timeline, one set of rules.** Each block of the day carries its lock preset and strictness (Structured's clarity plus Opal's enforcement).
6. **Adult, honest accountability:** wake 6/7, focus 11/12, scheduled versus completed time, and observed versus confirmed events clearly separated. No gems.
7. **Price advantage:** A$49.99/yr covers what would otherwise be Opal plus Alarmy plus SocialLite (each US$30–100/yr).

**Audience fit:** the self-improvement and entrepreneur niche already pays for Opal and Alarmy and for "brick"-style devices. Our identity (black, typographic, calm, mechanical-watch precision) stands apart from Opal's gem aesthetic and Alarmy's loudness.

**Risks to be honest about:** Screen Time revocation; the 50-token shield cap; DeviceActivity reliability; Meta and TikTok terms and login flags for any web-view approach; API publishing limited to professional accounts (Instagram) and private-only until audit (TikTok).

---

## 7. Pricing benchmark: sanity check for A$49.99/yr and A$9.99/mo

FX is not verified. As an indicative conversion only, A$1 ≈ US$0.65 [UNVERIFIED assumption, check before use], so A$49.99 ≈ US$32/yr and A$9.99 ≈ US$6.50/mo. App Store AU tiers usually sit *above* a straight FX conversion (for example Opal's AU storefront shows $129.99 against US$99.99) [inference].

| Product | Annual (USD, reported) | Monthly (USD) | Lifetime | Trial | AUD found |
|---|---|---|---|---|---|
| Opal Pro | 99.99 | 19.99 | 399 | 7-day (annual) | "Yearly Plan $129.99" / "Pro Yearly $103.99" on the AU listing [currency unlabelled] |
| Alarmy Premium | ~59.99 | ~7 | n/a found | 7-day | not found |
| BePresent | 59.99 | n/a | n/a | 7-day | not found |
| Rise | 69.99 | n/a [conflicting] | reported | 7-day | not found |
| Clearspace | 44.99 | 6.99 | n/a | n/a | not found |
| Freedom Premium | 39.99 | 8.99 | 99.50–199 | 7-day | anecdote "$63 AUD/yr" |
| SocialLite | 29.99 | 9.99 | none found | "not guaranteed" | not found |
| Jomo | ~29.99 [conflicting] | n/a | n/a | 3-day (R) | not found |
| Structured Pro | 9.99–49.99 (tiered) | 2.99–7.99 | 99.99 | n/a | A$11.99/mo (tracker) |
| One Sec Pro | 19.99–~50 [conflicting] | n/a | 50–99.99 | n/a | not found |
| ScreenZen | free (tips) | — | — | — | — |
| Brick | one-off device $59 | — | — | — | not found |
| **LOCK IN (proposed)** | **A$49.99 ≈ US$32** | **A$9.99 ≈ US$6.50** | none | 3-day | — |

**Read-out:**
- **Annual A$49.99 is at the low end** for a multi-function premium app. It is about a third of Opal, about half of Alarmy or BePresent, and roughly level with SocialLite (US$29.99) and Freedom (US$39.99). It is defensible and, if anything, *conservative* given we bundle alarm, blocking, sleep and social. There is room to test higher later (e.g. A$59.99–A$79.99) once value is proven; do not change it now, since the owner has approved the price.
- **Monthly A$9.99** sits in the middle (Freedom $8.99, Clearspace $6.99, SocialLite $9.99, Opal $19.99). Annual costs about 5 months of monthly (A$49.99 vs A$119.88/yr), a 58% saving, which strongly nudges people to annual, similar to Opal's reported "58% discount" framing.
- **Exit offer A$29.99/yr** roughly matches SocialLite's and Jomo's annual price. It is a reasonable floor; make sure the renewal price is stated plainly.
- **Trial:** 3 days is shorter than the 7-day norm (Opal, Alarmy, Freedom, BePresent, Rise). It is acceptable for a wake-centred product, since users experience 3 mornings. Note that this is a deliberate deviation.
- **No lifetime option** is consistent with SocialLite. Opal ($399) and Structured ($99.99) show lifetime demand exists; this could be a future test, not a launch item.

---

## Sources (all accessed 4 Dec 2026, via web-search extracts; direct fetch blocked in this session)

SocialLite: https://sociallite.app/ · https://sociallite.app/faq/ · https://sociallite.app/for-apple/ · https://sociallite.app/students/ · https://sociallite.app/parents/platforms/ · https://sociallite.app/is-sociallite-legit/ · https://apps.apple.com/us/app/sociallite-block-reels-shorts/id6757661674 · https://habitdoom.com/blog/sociallite-review · https://stilltabs.com/compare/is-sociallite-legit · https://minulo.app/en/sociallite-tiktok.html · https://snowscroll.com/sociallite-alternative · https://dev.to/ayumu_kitabayashi_8e0de96/cyber-monday-a-get-button-then-a-plan-screen-is-sociallite-free-on-iphone-and-which-price-will-3jom
Opal: https://unhookd.app/blog/opal-pricing-is-it-worth-99 · https://www.tryhugo.app/blog/opal-app-review-2026 · https://floviu.com/blog/opal-app-review/ · https://www.unscroll.io/alternatives-to/opal-screen-time-app · https://stankoval.substack.com/p/onboarding-growth-analysis-opal-app · https://www.retention.blog/p/chat-based-onboarding · https://www.retention.blog/p/does-your-onboarding-have-a-hook · https://x.com/cesaralvarezll/status/2032513612497969591 · https://subclub.com/episode/lessons-from-121-ab-tests-kenneth-schlenker-opal · https://apps.apple.com/au/app/opal-screen-time-control/id1497465230 · https://lifestack.ai/blog/opal-focus-app
One Sec: https://detox.so/blog/one-sec-review · https://www.tryhugo.app/blog/one-sec-app-review-2026 · https://www.blok.so/resources/one-sec-app-review-does-adding-friction-actually-reduce-screen-time · https://developer.apple.com/forums/thread/819997 · https://riedel.wtf/state-of-the-screen-time-api-2024/
ScreenZen: https://www.tryfoco.com/screenzen-review/ · https://lifestack.ai/blog/screenzen-review · https://justuseapp.com/en/app/1541027222/screenzen-screen-time-control/reviews
Jomo: https://www.itechguides.com/products/jomo/ · https://rtriv.io/en/blog/jomo-app-review · https://screentimeindex.com/posts/jomo-app-review/
Freedom: https://www.getfaithlock.com/resources/freedom-app-blocker-guide · https://www.lockinmcp.com/blog/freedom-app-blocker-guide · https://www.blok.so/resources/freedom-app-review-does-blocking-websites-and-apps-actually-work · https://apps.apple.com/au/app/freedom-block-distractions/id1269788228
Alarmy: https://alar.my/en/blog/best-alarm-apps-2026-compared · https://www.wakeupbroo.com/blog/is-alarmy-free · https://www.wakeupbroo.com/blog/how-does-alarmy-work · https://justuseapp.com/en/app/1163786766/alarmy-morning-alarm-clock · https://adapty.io/paywall-library/alarmy/ · https://review-rounds.com/alarmy-business-model-bootstrapped-alarm-app/
Structured: https://structured.app/blog/4-0 · https://structured.app/blog/ios26 · https://www.notchowl.com/blog/structured-app-review · https://lifestack.ai/blog/structured-app-review · https://subpriced.com/es/service/structured/australia
Apple: https://support.apple.com/guide/iphone/set-up-a-sleep-schedule-iphaf56dceb4/ios · https://support.apple.com/en-in/108906 · https://developer.apple.com/videos/play/wwdc2025/230/ · https://wwdcnotes.com/documentation/wwdc25-230-wake-up-to-the-alarmkit-api/ · https://developer.apple.com/forums/thread/809398 · https://livity-app.com/en/blog/apple-sleep-score-explained
Others: https://cybernews.com/reviews/brick-phone-blocker-review/ · https://lifestack.ai/blog/brick-app-review · https://www.digitalfengshuiguide.com/blog/brick-vs-unpluq-physical-phone-blocker · https://unhookd.app/blog/clearspace-app-review-2026 · https://www.pluggedin.com/blog/bepresent-screen-time-app-review/ · https://www.getenough.app/blog/top-5-screen-time-apps · https://www.risescience.com/blog/rise-app-review
Technical / platform: https://developer.apple.com/forums/thread/733361 · https://medium.com/@yosshi4486/limitations-of-screen-time-related-apis-3ebf7c371962 · https://developer.apple.com/videos/play/wwdc2022/110336/ · https://developer.apple.com/forums/thread/820956 · https://developer.apple.com/forums/thread/809318 · https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/ · https://blog.lots.social/instagram-api-publishing-limits-and-requirements · https://www.outstand.so/blog/instagram-reels-stories-api · https://developers.tiktok.com/docs/en/content-posting-api-reference-direct-post · https://www.hopperhq.com/blog/how-to-post-to-instagram-from-desktop/ · https://about.fb.com/news/2020/06/automation-software-lawsuits/
