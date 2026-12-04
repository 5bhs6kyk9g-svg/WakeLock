# Brand names: a masterbrand to replace WakeLock and carry "Lock in."

Investigation only, 4 Dec 2026. Nothing renamed, registered, reserved or bought. No owner details were sent in any request. The raw data is in `scratchpad/lockin/names/` (`all.json` is the App Store screen, `uspto_*.json` the USPTO screen, and `screen2.py` / `uspto.py` are the scripts).

**Method.** Every candidate was run through:

1. **The App Store (iTunes Search API).** I queried the AU, US and GB storefronts, 50 results each. A hit is **EXACT** when the part of the listing title before the first ":" or "-" equals the candidate, ignoring case and spaces. It is **near** when the candidate appears as a word inside a longer title. Rating counts are per storefront.
2. **The USPTO (the tmsearch.uspto.gov backend).** I looked for wordmarks that match the candidate as a phrase, as a pseudo-mark or as a substring, in **Classes 9, 41, 42 and 44**. Results are split into live and dead marks.
3. **IP Australia.** Scripted search returned HTTP 403, so I did not try to get around it. Australian status is **unverified** apart from what a web search of the register surfaced. The manual steps are in §6.
4. **Web search** for domain and social-handle signals. I made no WHOIS or registrar lookups.
5. **Judgement calls:** descriptiveness, pronunciation and negative meanings.

**Source query patterns**
- App Store: `https://itunes.apple.com/search?term=<NAME>&entity=software&country=<au|us|gb>&limit=50`
- USPTO: `POST https://tmsearch.uspto.gov/prod-stage-v1-0-0/tmsearch` with body `{"query":{"bool":{"must":[{"bool":{"should":[{"match_phrase":{"WM":{"query":"<name>"}}},{"match_phrase":{"wordmarkPseudoText":{"query":"<name>"}}},{"wildcard":{"wordmark":{"value":"*<NAME>*"}}}]}},{"query_string":{"query":"009 OR 041 OR 042 OR 044","fields":["internationalClass"]}}]}},"size":100}`. In the browser, the same search is https://tmsearch.uspto.gov/search/search-results with the wordmark and the class filters set.
- IP Australia (manual): https://search.ipaustralia.gov.au/trademarks/search/advanced

---

## 0. The short answer

- **"LOCK IN" is worse than the last memo said.** A single incumbent now dominates it. **Omega Labs' "Lock In - Reset Your Life"** (Health & Fitness) has **27,817 ratings in the US, 4,550 in AU and 3,575 in GB**. It is a large app in exactly our audience's self-improvement niche. On top of that there are about 30 more apps whose names start with "Lock In"/"LockIn", plus a live **USPTO Class 9 "LOCK IN" application for a screen-time management app** (SN 99637424) and a registered **LOCK IN** mark in Class 41 for fitness coaching (Reg. 7120278). Omega's own Class 9 application is now abandoned, but with roughly 36k ratings it has strong **common-law** rights in the US. **Any "Lock In ___" name will lose brand search to Omega and could draw a demand letter.**
- **Most real English or Latin words are taken by small indie apps**: Keel, Kept, Vigil, Ordo, Stoa, Oath, Vow, Tenet, Telos, Arete, Threshold, Sanctum, Citadel, Bastion and Monk Mode all have same-category namesakes, often "X: App Blocker". Real words are only clean when compounded or coined.
- **Recommended masterbrand to clear first: _Lockhold_.** It had **zero** App Store hits in AU, US and GB, **zero** USPTO marks (live or dead) in Classes 9/41/42/44, and no web, domain or handle footprint found. It keeps the "lock" verb, so "Lock in.", Wake Lock and Sleep Lock all fit natural under it. It means *the hold you lock yourself into*: a hold is the strongest part of a castle (as in stronghold), which is environmental design as architecture.
  - Runner-up: **Lockhouse**. It is equally clean and leans more on environment.
  - Philosophical wildcard: **Defaults**. It is the best fit for "make discipline the default", but it is a weaker trademark with more noise in search.
- **v1 store listing:** "Lockhold: Discipline System" with the subtitle "Sleep on time. Wake silently." It states the broad brand and is honest about what v1 does.

---

## 1. Screening table

Key: **AS** = App Store (EXACT and near counts, deduplicated across AU, US and GB, with the largest same-category namesake and its peak rating count). **TM** = USPTO live marks in Classes 9/41/42/44 (identical, then containing) and dead marks. Risk is L (low), M (medium), H (high) or X (eliminated).

### A. LOCK IN derivatives

| Name | AS EXACT / near; biggest relevant namesake | USPTO 9/41/42/44 | Other notes | Risk |
|---|---|---|---|---|
| Lock In | 34 / 28; **Lock In - Reset Your Life (Omega Labs, H&F) 27,817 US**; Lock In: 75 Hard Challenge 79; Reload: Reset Life & Lock In 1,392 | Live identical marks: LOCK IN Reg. 7120278 (Cl. 41 fitness); SN 99637424 (Cl. 9 **screen-time app**, Lokin Ltd. Co., someone has requested more time to oppose it); SN 99509314 Under Technologies (Cl. 35/36/41/42). About 51 dead marks, including Omega 99342220 and HYBRD 99276351 (both abandoned) | Slang: Merriam-Webster lists it. lockin.com is the smart-lock company. Descriptive | **X** |
| Lockin / LOCKIN. | 30 / 12; the same set as above, plus Lockin Smart and Lockin Home (Lockin Intl smart locks) | **LOCKIN Reg. 6584395** (Cl. 9, Yunding/Lockin) and **SN 50077038** (Cl. 9 alarms, Lockin Intl, new); LOCKIN Cl. 41 (pending, suspended) | Stylising "LOCKIN." does not change how it sounds, which is how confusion is judged | **X** |
| Lock In Daily | 1 / 0; "Lock In Daily - Habit Tracker" (H&F) | Inherits the LOCK IN marks | Same-niche namesake | **X** |
| Lockin Studio | 0 / 0 | Inherits LOCKIN Reg. 6584395. "Studio" adds nothing distinctive | "Studio" sounds like an agency. It still collides with Omega on search | **H** |
| Locked | 3 / 18; Locked: Less Screen Time (SocialMate Pty Ltd, AU) | not run | Generic. An Australian screen-time namesake | **X** |
| Lockday / Lock Day | 2 / 0; **LockDay: To-Do List & Planner, 115 US** | 0 | Same category, with traction | **X** |
| Daylock | 1 / 0; Daylock: shape your day (productivity, 1 rating GB) | 0 | A tiny same-category namesake. Reads as a "day-lock" planner | **M** |
| Lockstep | 4 / 3; games and one H&F app | 5 live identical marks, including LOCKSTEP Reg. 7623890 (Cl. 9 apps) | Connotes conformity | **X** |
| Lockdown | 4 / 10; Lockdown: Block Apps & Focus | not run | COVID connotation | **X** |
| Inlock | 2 / 0; inLock - Privacy & App Control | not run | Reads like an app-locker utility | **H** |
| Lockwell | 1 / 1; Lockwell (cybersecurity, 5 ratings) | not run | Security company | **H** |
| Lockfast | 1 / 0; LockFast (H&F) | not run | "Fast" suggests fasting | **M** |
| Lockline | 1 / 0 (business) | 0 live, 3 dead | Weak meaning | **M** |
| Lockset | 0 / 2 | **LOCKSET** SN 99511178 (Cl. 9 eyewear, allowed) | Generic door-hardware term, so search is full of hardware. The pun "a set of locks" is nice | **M** |
| Lockward | 0 / 0 | **LOCKWARD Reg. 7783404** (Cl. 41 musician) | A "lock ward" was a Victorian venereal-disease ward (lock hospitals) | **H** |
| Lockway / Lockyard / Lockform | 0 / 0 each | 0 identical. Only CLOCKWAYS and BLOCKYARD contain the string | Clean but weak meaning. Lockyard sounds like a prison yard | M / M / M |
| **Lockhold** | **0 / 0** | **0 live, 0 dead** | No web, domain or handle footprint found. Pronounced LOCK-hold | **L** |
| **Lockhouse** | **0 / 0** | 0 identical. Only BLOCKHOUSE and CLOCKHOUSE contain the string | A canal "lock house". A faint "lock-up" (jail) echo. No web footprint found | **L–M** |

### B. Environment and architecture

| Name | AS EXACT / near; biggest relevant namesake | USPTO 9/41/42/44 | Notes | Risk |
|---|---|---|---|---|
| Keel *(previous memo)* | 16 / 11; Keel: Your work habits; Keel: Daily AI Planner (H&F) | **KEEL Reg. (SN 99828620) Keel Health, Cl. 9 health-tracking app**; 4 live identical | Nautical. Conflicts with the Class 9 health app | **X** |
| Bastion *(previous memo)* | 3 / 28; Bastion (Supergiant game, 1,542 US); **Bastion: Screen Time Control**; Bastion: Block Adult Content | 9 live identical, including Cl. 9/41/42 | Famous video game | **X** |
| Threshold | 17 / 21; **Threshold: AI App Blocker**; Threshold: Screen Time Pause | 12 live identical | Crowded | **X** |
| Room / Cell | 0 EXACT in the top 50, about 70 near | not run | Generic, so it cannot be found by search. "Cell" means prison | **X** |
| Cloister | 1 / 6; **Cloister: App & Site Blocker** | 0 identical | A blocker namesake. Monastic and religious | **H** |
| Citadel | 4 / 23; **Citadel: Focus & App Blocker**; Citadel: Stoic Widgets; Citadel FCU bank 26,762 | not run | Finance noise (Citadel LLC) | **X** |
| Sanctum | 18 / 24; Sanctum: Screen Time Control; Sanctum: Focus, Sleep | not run | Crowded | **X** |
| Plinth | 5 / 6 (off-category) | not run | Weak meaning | M |
| Monolith | 7 / 10; **Monolith: Study Focus Timer**; MONOLITH: Daily Philosophy | 15 live identical, including Warner Bros. | Crowded | **X** |
| Keystone | 3 / 42 | 22 live identical | Generic | **X** |
| Bedrock | 1 / 14 | not run | Minecraft Bedrock drowns search | **H** |
| Redoubt | 2 / 0 (a game and a vault utility) | 2 live identical: REDOUBT Reg. 7633206 (Cl. 9 batteries); SN 50114228 (Cl. 9/35/42 data processing, new) | A fortified retreat. Hard to spell (silent "b") | **M** |
| Fastness | 0 / 1 | 1 live identical (Cl. 25/41 apparel) | Archaic word for stronghold. Read as "fast" or "fasting" | **M** |
| Bulwark | 1 / 7 (a game) | 3 live identical, including Bulwark Security SaaS (Cl. 42) | Sounds defensive or militaristic | **M–H** |
| Rampart | 1 / 12 (an SMS filter) | 6 live identical, including a Cl. 41 coaching mark | Militaristic. Rampart LAPD scandal | **H** |
| Garrison / Hermitage / Enclave / Atrium / Quarters | Hermitage 0 / 12; Garrison 0 / 19; Enclave 6 (a local AI app with 1,143 ratings); Atrium 5; Quarters 5 (one is a "15m Focus Tracker") | not run | Generic, or carrying other meanings (the Hermitage museum) | M–X |
| Studiolo | 4 / 1 (one productivity app, 0 ratings) | not run | Long. Sounds Italian and arty, which suits Creator mode but not discipline | M |

### C. Discipline and Stoic

| Name | AS EXACT / near | USPTO 9/41/42/44 | Notes | Risk |
|---|---|---|---|---|
| Tenet *(previous memo)* | 4 / 10 | 6 live identical, including Tenet LLC (Cl. 42) and Jus Mundi (Cl. 9/42) | Nolan film. Tenet Healthcare | **X** |
| Ordo *(previous memo)* | 20 / 24; Ordo: Brain Dump & Planner and other planners | **ORDO Reg. 7540339** (Cl. 9/42 access control); ORDO SN 99513738 (Cl. 41 coaching, allowed) | Catholic liturgical calendar | **X** |
| Stoa *(previous memo)* | 7 / 12; 5 Stoic journals | 3 live identical | Generic Stoic word | **X** |
| Kept *(previous memo)* | 40 / 23; Kept: Task & Habit Tracker | 2 live identical (new, Cl. 9) | Extremely crowded | **X** |
| Vigil *(previous memo)* | 20 / 40; Vigil: Can't Sleep at Night | 4 live identical | Also suggests a funeral vigil | **X** |
| Deadbolt *(previous memo)* | 2 / 0; **Deadbolt: Phone Lockdown**; **Deadbolt: Dumb Phone & Detox** | DEADBOLT Reg. 5120666 (Cl. 9 game) | Two blocker namesakes | **X** |
| Holdfast *(previous memo)* | 14 / 8; Holdfast: App & Site Blocker | HOLDFAST Reg. 8036173 (Cl. 9/41/42 game) | Crowded | **X** |
| Ironclad *(previous memo)* | 3 / 11; Ironclad App Block: Focus | 9 live identical, including **Ironclad Inc.** (Cl. 9/42) | Large contract-software company | **X** |
| Rule / Regula | Rule 3 / 36 (finance); Regula 1 / 15 | Regula: 3 live identical (forensic software) | Generic. "Regula" is a document-forensics company | H |
| Askesis | 5 / 0; **askesis: Stoic Habit Tracker**; Askesis: 75 Hard | 0 | Hard to say (ASK-ee-sis). Same-niche namesakes | **H** |
| Kathekon | **0 / 0** | **0** | Stoic term for "appropriate action". Hard to say and spell (kath-AY-kon). Nobody will type it | **M** (usability) |
| Agoge | 2 / 5; **AGOGE: Discipline** | 0 live identical, 12 dead | Spartan training, the "alpha" register the brief rejects. Pronunciation is disputed | **H** |
| Praxis / Arete / Telos | 7 / 11 / 5 EXACT, many habit trackers | Telos: 11 live identical (Telos Corp.) | Crowded Stoic vocabulary | **X** |
| Precept | 1 / 4; Precept: Decide by Your Rules | 4 live identical (Precept Ministries; a door-lock hardware mark) | Religious | **H** |
| Covenant / Oath / Vow | 3 / 11 / 10 EXACT, including Oath - Discipline Reimagined and VOW: App Blocker | not run | Religious or marital. Crowded | **X** |
| Monk Mode / Spartan / Ascetic / Austere | 14 / 2 / 1 / 1 EXACT | Austere: 2 live identical | Monk Mode is saturated. Austere and Ascetic read as joyless | X / X / H / H |
| Mast (Ulysses tied to the mast, i.e. precommitment) | 4 / 10; MAST: Muslim Parental Controls | 8 live identical, including MAST Reg. 7516949 (Cl. 44 wellness) | A great story, but a weak, crowded word. Ulysses itself is out: Ulysses writing app, 2,183 ratings | **H** |
| Ordain / Hardline / Unbent / Dictum / Mandate | Ordain 0 / 0; Hardline 2; Unbent 2; Dictum 2; Mandate 8 | Ordain 0 identical; Hardline 5 | Ordain is clerical. Hardline is political. Mandate is political or legal | M–H |

### D. Intentional living

| Name | AS EXACT / near | USPTO 9/41/42/44 | Notes | Risk |
|---|---|---|---|---|
| Default | 1 / 6 (a real-estate CRM) | DEFAULT Reg. 2840853 (Cl. 9/41, a band) | Search for "default" is pure noise (settings, finance) | **H** |
| **Defaults** | **0 / 1** | 0 live identical; 1 containing, 1 dead | The direct statement of "make discipline the default". Negatives: financial default; French *défaut* means "flaw"; ordinary-word noise ("macOS defaults") | **M** |
| Intent | 7 / 14; **Intent: Habit & Focus Tracker 218 US** | INTENT Reg. 5699306 (Cl. 9 diet and exercise software) | Taken in our category | **X** |
| Deliberate | 2 / 5; Deliberate: Patience & Focus | 2 live identical | Long. An adjective | **H** |
| Resolve | 10 / 17; Resolve: Habit Tracker 340 US | not run | Taken. DaVinci Resolve | **X** |
| Decided | 2 / 5 (decision-maker apps) | not run | Weak | H |
| Steadfast / Tether / Locus / Setpoint / Regimen | 8 / 12 / 10 / 7 / 3 EXACT, including Locus: Focus & App Blocker, Steadfast: Recovery & Focus, Regimen 628 | Locus: 7 live identical | Crowded | **X** |

**Coverage: 67 names screened on the App Store; 58 checked at the USPTO.**
- **Clean or near-clean on both: Lockhold, Lockhouse, Lockform, Lockway, Lockyard, Kathekon, Defaults.**
- **Clean in the store but not at the USPTO, or the reverse: Daylock, Lockset, Lockward, Fastness, Redoubt, Ordain.**

**"WakeLock" itself:** an app called "WakeLock" by Cuong Sam Manh (Productivity, 0 ratings) is live in **AU**, now confirmed by the API. That makes the bare "WakeLock" name almost certainly unavailable in App Store Connect. USPTO has **no** WAKELOCK or WAKE LOCK mark in Classes 9/41/42/44. The name still has heavy developer-term noise: Android `PowerManager.WakeLock`, the W3C Screen Wake Lock API, and the Flutter `wakelock` package.

---

## 2. Shortlist (6)

All store names and subtitles are 30 characters or fewer, counted. Subtitles are honest about v1 (sleep plus a silent alarm) without making it "a silent alarm app".

### 1. Lockhold (recommended): risk **Low** (pending AU, EU and UK checks)
- **Rationale:** a *hold* is the keep of a castle, the room built so that holding out is the default (stronghold, foothold, household). Lockhold is the environment you design once and then live inside. It keeps the verb "lock", so the module system and "Lock in." read as one family. It is not slang, not descriptive of focus software, and no one else uses it. That makes it both ownable and searchable.
- **Store name:** `Lockhold: Discipline System` (27). Alternative: `Lockhold: Wake, Sleep, Lock In` (30).
- **Subtitle:** `Sleep on time. Wake silently.` (29) or `Decide tonight. Rise silently.` (30).
- **Modules:** Wake Lock · Sleep Lock · Desk Lock · Focus Lock · Creator Lock. Scheduled sessions are "a lock"; the whole configured day is "your Hold".
- **With the tagline:** "Lockhold. **Lock in.**" The repetition helps: "lock" appears in both, and the tagline reads as the instruction the brand gives. Lockup: LOCKHOLD in wide-tracked caps, with "Lock in." set in the editorial serif.
- **Risks:**
  - "Lock" brand terms draw some app-locker and password-vault searches. The subtitle fixes this.
  - "Hold" is Danish and Norwegian for "team" and archaic German for "gracious". Neither is harmful.
  - "Lockhold" is not an English word, so expect a little "Lock-hold?" on first hearing.

### 2. Lockhouse: risk **Low–Medium**
- **Rationale:** environmental design made literal: *the house you lock in*. It suits the "make discipline the default" story (you design the house, the house shapes you), and it sits well with the architectural-minimalism visual direction.
- **Store name:** `Lockhouse: Live by Design` (25). **Subtitle:** `Bedtime lock & silent alarm` (27).
- **Modules:** the same Locks. They could also be framed as rooms (Wake Lock is the doorway, Sleep Lock the bedroom, Desk Lock the study), which is a strong onboarding metaphor.
- **With the tagline:** "Lockhouse. Lock in." works.
- **Risks:** it is slightly longer. There is a faint "lock-up" (jail) reading. It is close to BLOCKHOUSE (Cl. 9, registered) in sound, though the goods differ, so a lawyer should look at that.

### 3. Defaults: risk **Medium**
- **Rationale:** the purest statement of the philosophy, "make discipline the default." The product's job is to change your defaults before you are tired. It is very editorial and fits a monochrome identity.
- **Store name:** `Defaults: Discipline by Design` (30). **Subtitle:** `Sleep on time. Wake silently.` (29).
- **Modules:** keep the Locks ("Defaults. Wake Lock. Sleep Lock."), or rename them as defaults ("Your Wake default"), which is weaker.
- **With the tagline:** "Defaults. Lock in." works well. The pair reads as an argument: set your defaults, then lock in.
- **Risks:**
  - It is an ordinary word, so expect a "suggestive" or descriptiveness argument from an examiner. A stylised mark is probably needed.
  - Web, SEO and handle availability will be poor.
  - It has negative senses: financial default, French *défaut* ("flaw"), and "defaulting on a commitment", which is the opposite of the brand promise.

### 4. Daylock: risk **Medium**
- **Rationale:** "lock in the day." It spans the whole locked-in day from Sleep Lock to Wake Lock, and it is short and easy to say.
- **Store name:** `Daylock: Discipline by Default` (30). **Subtitle:** `Silent Watch alarm & bedtime` (28).
- **Risks:**
  - A live App Store namesake exists, "Daylock: shape your day" (Simdan Online, productivity, 1 rating in GB). It is tiny, but it shares the category and was there first.
  - It is close to "LockDay" (115 ratings). There is no USPTO mark.

### 5. Redoubt: risk **Medium**
- **Rationale:** a redoubt is a fortified place you fall back to. It describes the commitment you retreat into when willpower fails, and it has a Stoic "inner citadel" feel.
- **Store name:** `Redoubt: Discipline by Default` (30). **Subtitle:** `Decide tonight. Rise silently.` (30).
- **Risks:**
  - The silent "b" will be misspelled.
  - USPTO has REDOUBT in Class 9 (batteries, registered) and a new Class 9/35/42 data-processing application.
  - It is military in tone.

### 6. Kathekon: risk **Medium** (legal risk low, usability risk high)
- **Rationale:** the Stoic term for *appropriate action*, the duty proper to your role. It is fully coined in English, with 0 apps and 0 marks.
- **Store name:** `Kathekon: Discipline Daily` (26).
- **Risks:** nobody can spell or say it, and word of mouth (the podcast/creator audience) dies on it. Use it only as an edition, ritual or journal name inside the product, not as the masterbrand.

---

## 3. Can any "LOCK IN" variant be owned? Bluntly, no.

| Variant | Verdict |
|---|---|
| **LOCK IN / LOCKIN. (stylised)** | **No.** A 36k-rating "Lock In" app (Omega Labs) sits in the same self-improvement niche, with about 30 more "Lock In:" apps beside it. There is a live Class 9 "LOCK IN" screen-time application and a registered Class 41 LOCK IN. LOCKIN is registered in Class 9 for smart-lock software. A full stop or stylisation changes neither the sound nor the meaning, and those are what confusion is judged on. |
| **Lock In Daily** | **No.** It is already an App Store app (habit tracker), and it inherits everything above. |
| **Lockin Studio / Lockin Labs / Lockin HQ** | **No.** The distinctive part is still "Lockin", which already belongs to others. LOCKIN LABS and LOCKIN AI were filed at the USPTO (see the previous memo). "Studio" also misleads, because it sounds like an agency. |
| **"The Lock In", "Locked In", "LockedIn"** | **No.** All three are App Store apps already, and "LockedIn: Phone Management" has 445 ratings. |
| **"Lock in." as a tagline** | **Yes, and recommended.** Taglines don't need to be exclusive. Using an ordinary phrase as copy beside your own mark is low risk. Do not put it in the app name or the icon, and do not use it as a handle. Use it in a sentence-case serif so it reads as a phrase, not a logo. |

**Correction to the previous memo:** it said "every one of these apps is small… nobody owns 'Lock In'." The iTunes API shows that is **wrong**. Omega Labs' "Lock In - Reset Your Life" has **27,817 US ratings**. Its USPTO application (99342220) is now **abandoned**, so the USPTO register will not block us. Omega's use in commerce, though, is extensive, earlier than ours, and in the same niche. Brand-search fights or a demand letter are realistic.

---

## 4. Recommendation

1. **Masterbrand: Lockhold**, provided the AU, EU and UK checks in §5 come back clean. Fallback order: Lockhouse, then Defaults.
2. **v1 store listing:**
   - Name: `Lockhold: Discipline System`
   - Subtitle: `Sleep on time. Wake silently.`
   - Home-screen name: `Lockhold`
   - Inside the app: "Wake Lock" and "Sleep Lock" are the modules, and "Lock in." is the line.
   - Keep "silent alarm", "Apple Watch alarm" and "sleep schedule" in the keyword field. Those are what v1 ranks on.
3. **Do not rename anything yet** (as the brief says). Bundle ID `com.wakelock.app74fca0`, product IDs and the entitlement stay. The rename touch-list is in BRAND_LAUNCH.md §8.
4. **Before any money is spent on identity work** (icon, wordmark, domains), run the free checks in §5 and then book one paid trademark-attorney knockout search for the chosen name.

## 5. The checks the owner must run (all free except the attorney)

**App Store Connect: test and reserve the name.**
- **If the WakeLock app record already exists** (it does in this project):
  1. Go to appstoreconnect.apple.com, then **Apps**, then the WakeLock app.
  2. In the sidebar, under **General**, choose **App Information**.
  3. Next to **Localizable Information**, pick **English (Australia)**.
  4. Change **Name** to the candidate (for example "Lockhold: Discipline System") and click **Save** (top right).
  5. If Apple shows *"The app name you entered is already being used"*, the name is taken. If it saves, the name is now held by your record.
  6. Repeat for the en-US and en-GB localisations if you add them. Changing it back is just another edit before submission.
- **To test a name without touching that record:** click **Apps**, then **+**, then **New App**. Choose iOS, enter the Name, set the primary language to English (Australia), pick any bundle ID, give a SKU and click **Create**. The same "already being used" error appears if the name is taken. Then delete the test record (App Information, scroll to the bottom, **Remove App**).
- **Caveats:**
  - A name tied to a record that never ships can be released after a time [UNVERIFIED current policy].
  - Whether matching ignores case and punctuation is untested.
  - This step does not replace a trademark search.

**IP Australia** (this is the market you file in first)
1. Go to https://search.ipaustralia.gov.au/trademarks/search/advanced.
2. In **Words**, enter `LOCKHOLD`, and tick the "similar" or phonetic option if it is offered.
3. Under **Classes**, enter `9, 41, 42, 44`. Add **35** and **45** to be thorough.
4. Set **Status** to *All*, including pending, lapsed and refused.
5. Repeat with `LOCK HOLD`, `LOKHOLD`, `LOCKHOUSE` and `DEFAULTS`, and also run a "Words contains" search for `HOLD` together with `LOCK`.
6. Write down every live mark covering software, apps, coaching or health.
- The web search for this memo surfaced **"Locked In" (2470114), registered in Class 35**. Note it, but it does not block Lockhold.

**USPTO**
1. Go to https://tmsearch.uspto.gov.
2. Run the wordmark searches `lockhold`, `lock hold` and `lokhold`.
3. Filter **International Class** to 009, 041, 042 and 044, with status Live and Dead.
4. Also do a pseudo-mark or "sounds like" pass.
5. My API run found 0 results for all of these.

**EU and UK**
- EU: https://www.tmdn.org/tmview, with the same words, classes 9/41/42/44, territories EM, GB and AU.
- UK: https://trademarks.ipo.gov.uk/ipo-tmtext.

**Domains and handles** (look only, don't buy yet)
- Use any registrar search for `lockhold.com`, `lockhold.app` and `getlockhold.com`.
- Visit instagram.com/lockhold, tiktok.com/@lockhold, x.com/lockhold and youtube.com/@lockhold.
- Web search found **no** existing use of "lockhold" or "lockhouse".

**Trademark attorney: when**
- Book them **after** the free searches above come back clean and **before** commissioning the wordmark or icon, buying domains or announcing.
- Ask for:
  1. A knockout plus full availability opinion for **Australia** (Classes 9, 41, 42, 44), with a note on how it would extend to the US, UK and EU through **Madrid**.
  2. A filing of the **word mark** (not only a logo) in Australia, Class 9 (downloadable software) and Class 42 (SaaS), adding Class 41 (coaching or educational content) if Creator or programmes are planned.
  3. A one-paragraph view on whether "Lock in." as a tagline next to the mark creates any exposure to the US "LOCK IN" filings (SN 99637424, Reg. 7120278, Under Technologies 99509314) and to Omega Labs' common-law use.
