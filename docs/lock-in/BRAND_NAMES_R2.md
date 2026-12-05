# Brand names, round 2: a masterbrand for the LOCK IN philosophy

Investigation only, 5 Dec 2026. Nothing was renamed, registered, reserved or bought, and no owner details went into any request. Round 1 is in `lockin/BRAND_NAMES.md`. The raw data for this round is in `lockin/names_r2/`:
- `as_r2.json`: App Store screen.
- `tm_r2_*.json`: USPTO screen.
- `as.py` and `tm.py`: copies of the round-1 scripts.

## 0. The short answer

- **Lockhold is still the name to clear first.** On the 5 Dec re-run it had:
  - 0 App Store hits in AU, US or GB, including the spaced form "Lock Hold".
  - 0 USPTO marks, live or dead, in Classes 9/41/42/44 for `lockhold`, `lock hold` or `lokhold`.
  - On the web, only an obscure programming class called `LockHold`.
- **Round 2 found two new names that are clean on every screen I could run:**
  - **Lockstone**: "the stone that holds the lock". It keeps the lock family and adds stone, monochrome and Stoa.
  - **Firmhold**: steadfastness as a noun. It does not depend on the word "lock".
- **The best philosophical wildcard is Horarium.** It is the monastic rule for the hours of the day (rise, work, silence, sleep), which describes the product almost exactly. The USPTO is clean. The App Store has only a school-timetable app with 1 rating. It has two caveats, set out in its shortlist entry.
- **Of the ~60 new names, most real Latin, Greek, material or monastic words were already taken by same-niche indie apps or by Class 9 marks.** Examples: Hexis, Tenax, Gravitas, Ferrum, Basalt, Quench, Matins, Hegemon, Ironwake (a fitness alarm with 252 US ratings), Lockwork (a screen-time app) and Prosoche (a Stoic app, "Prosochê", is live). As in round 1, the clean marks are compounds and coinages.
- **I could not check domains.** RDAP and DNS-over-HTTPS were blocked by this session's network policy: the proxy returned 403 for rdap.verisign.com, rdap.org, pubapi.registry.google, rdap.nic.co, dns.google and cloudflare-dns.com, and `dig` is not installed. **So no domain below is stated as unregistered.** §5 gives the exact names to check at a registrar. To have this re-run, allow those RDAP hosts in the environment's network settings.

---

## 1. Method and sources

| Screen | How | Source |
|---|---|---|
| App Store AU/US/GB | iTunes Search API, top 50 per storefront. **EXACT** means the part of the title before ":" or "-" equals the name. **near** means the name appears as a word in the title. Rating counts are per store | `https://itunes.apple.com/search?term=<NAME>&entity=software&country=<au\|us\|gb>&limit=50` |
| USPTO, Classes 9/41/42/44 | tmsearch backend: phrase, pseudo-mark and substring wildcard, live and dead | `POST https://tmsearch.uspto.gov/prod-stage-v1-0-0/tmsearch` (query body in `names_r2/tm.py`). Browser equivalent: https://tmsearch.uspto.gov/search/search-results |
| Domains | **Blocked**, as described in §0. Not checked | — |
| Web and social signals | Web search only. Instagram and TikTok were not scraped | The searches are cited inline |
| IP Australia | Not queried, because scripted access was refused earlier. Manual steps are in §6 | https://search.ipaustralia.gov.au/trademarks/search/advanced |
| Language and slang | Judgement, covering EN, ES, FR, DE, IT, PT and the Nordic languages | — |

**Web signals cited:**
- Prosochê, a live Stoic attention app: https://apps.apple.com/app/id6777968960
- IronWake: Fitness Alarm: https://apps.apple.com/us/app/ironwake-fitness-alarm/id6756242951
- KeepRule, an investing-principles product: https://www.producthunt.com/products/keeprule/reviews
- Horarium - Timetable (for WebUntis): https://apps.apple.com/ar/app/horarium-timetable/id6758463532
- "lockhold": only a code class, https://anthochamp.github.io/node-essentials/misc-util/classes/LockHold.html
- "lockrule": only API terms (the AWS Recycle Bin LockRule operation), https://docs.aws.amazon.com/goto/WebAPI/rbin-2021-06-15/LockRule
- "lockstone", "lockhouse", "firmhold", "steadkeep", "rulehouse", "ironset", "hard default" and "iron default": no brand, app or company found.

## 2. Screening table

Key:
- **AS** = App Store, given as EXACT / near, with the most relevant namesake and its peak rating count.
- **TM** = USPTO live marks in Classes 9/41/42/44 (identical, then containing), plus the dead count.
- **Risk:** L = low, M = medium, H = high, X = eliminated.

### A. Stoic, Latin and Greek

| Name | AS | TM 9/41/42/44 | Notes (meaning, pronunciation, languages, noise) | Risk |
|---|---|---|---|---|
| Hexis | 4 / 6. **Hexis (H&F) 63 GB**; Hexis: Morning Evening Journal; Habit Tracker: Hexis | 5 live identical (Ethos Group Cl. 42 SaaS, and others) | Aristotle's "settled disposition", a perfect meaning. Reads as "hex" (a curse) | **X** |
| Autark | 0 / 5. Autark 2.0 (productivity, 0) | 0 live, 2 dead | German *autark* means off-grid or self-sufficient. "Autarky" is an economics term | M |
| Autarky | 1. Autarky (utility) 19 US | — | Economic and political connotation | H |
| Firmitas | 0 / 0 | **FIRMITAS Reg. 8177625, Cl. 9 smartwatches** | Vitruvius' "firmness". A Class 9 clash with wearables | **H** |
| Prosoche | 0 / 0 in the API, **but the web shows "Prosochê – A Daily Practice of Attention"** is live | 0 | The same Stoic niche. Hard to say (pro-so-KAY) | **X** |
| Prohaire (from *prohairesis*) | 0 / 0 | 0 | Reads as "pro-hair": haircare or hair loss. Close to the ProAir inhaler | H |
| Constantia | 0 / 0 | **CONSTANTIA Reg. 3181534 (Microsoft, Cl. 9 fonts)** | Also a wine region. Long | M–H |
| Tenax | 3 / 3. Tenax: Habit tracker; two gym apps | 6 live identical | — | **X** |
| Ductus | 1 / 1 (calligraphy) | not run | A medical term (anatomical duct). Weak | M–H |
| Disciplina | 1 / 2. Disciplina: Coach & Nutrition | 42 live containing (university mottoes) | Generic Latin. Spanish and Italian for "discipline" / "subject" | **H** |
| Sophron | 0 / 1 | 0 identical | "Of sound mind". Obscure. SOF-ron | M |
| Melete | 2 / 1 (psychologist app) | not run | Hard to say | H |
| Gravitas | 5 / 11. Gravitas: Charisma & Aura; Guitar Gravitas 4,005 | not run | Crowded | **X** |
| Hegemon | 2 / 4. **HEGEMON: Daily Mental Armor**; Hegemon war game 76 | not run | "Hegemony" is negative. A same-niche namesake | **X** |
| Kathekon *(round 1)* | 0 / 0 | 0 / 0 | Unspellable | M (usability) |

### B. Architecture and fortification

| Name | AS | TM | Notes | Risk |
|---|---|---|---|---|
| Donjon | 0 / 0 | 0 live, 1 dead | The castle keep, but pronounced like "dungeon" | **H** (meaning) |
| Ironkeep | 0 / 0 | 0 live, 1 dead | Reads as a fantasy game. "Iron" is gym-coded | M |
| Stonekeep | 0 / 0 | **STONEKEEP Reg. 7676919 (Interplay, Cl. 9 game)** | A 1995 game franchise | **X** |
| Stonehold | 0 / 0 | **STONEHOLD SN 99410895 (Little Orbit, Cl. 9/41 games)** | — | **H** |
| Castellan | 0 / 4 | **CASTELLAN Reg. 6532386 (Cl. 35/42 business resiliency)** + 6 | Castellano means Spanish (the language) | **H** |
| Barbican | 0 / 2 (the City of London estate) | 0 identical; BARBICANE (Cl. 9/41, new) | A famous London arts centre and estate (brutalist, which is on-brand). Also a non-alcoholic beer brand | M–H |
| Postern | 1 (a game) | not run | Back door. Obscure | M |
| Keepwell | 2 / 1. **Keepwell - Alarm Check-In** | not run | Reads as a wellness or care app | **H** |
| Rulehouse | 0 / 0 | 0 | Weak. "House rules" | M |
| Lockhouse *(round 1)* | 0 / 0 | 0 identical (BLOCKHOUSE Cl. 9, CLOCKHOUSE contain it) | The canal lock-keeper's house. A faint "lock-up" (jail) reading | **L–M** |
| Lockhold *(round 1)* | 0 / 0 (also "Lock Hold") | **0 / 0** (also LOCK HOLD and LOKHOLD) | A hold is a castle's stronghold | **L** |
| Fastness *(round 1)* | 0 / 1 | FASTNESS SN 50091744 (Cl. 25/41, new) | Read as "fast" or "fasting" | M |
| Redoubt *(round 1)* | 2 (a game, a vault utility) | REDOUBT Reg. 7633206 (Cl. 9 batteries); **SN 50114228 / 50126958 (Cl. 9/35/42 agentic-AI OS, new)** | Silent "b". It is getting worse as the new software filings arrive | **M–H** |

### C. Monastic

| Name | AS | TM | Notes | Risk |
|---|---|---|---|---|
| **Horarium** | 1 / 0. Horarium - Timetable for Untis (Education) 1 US | **0 / 0** | The monastic daily schedule of the hours. Spanish/Portuguese *horario* and Italian *orario* mean "timetable" (descriptive-ish there). Possible juvenile "whore-" joke. hor-AIR-ee-um | **M** |
| Compline | 0 / 2 (Dominican Compline 56) | **COMPLINE Reg. 5440991 (Cl. 9/41/42)** + 1 | Night prayer. Religious | **X** |
| Matins | 1. **Matins: Smart Alarm & Sleep** | not run | The same category | **X** |
| Scriptor | 0 / 3 | 0 live identical, 26 dead | Good as an internal name for Creator mode, not as the masterbrand | M |
| Dayrule | 1. Dayrule (Productivity) 1 GB | 0 | A tiny same-category namesake | M |
| Lockrule | 0 / 0 (also "Lock Rule") | **0 / 0** | Lock plus a monastic Rule. The web shows only API terms (AWS LockRule), so developer noise | **L–M** |
| Lockkeeper | 1. "Lock Keeper" (Lifestyle) 0 ratings | 0 live, 1 dead | The canal lock-keeper. 10 letters | M |
| Keeprule | 0 / 0 | 0 | KeepRule exists as an investing product on Product Hunt | M |

### D. Material and forge

| Name | AS | TM | Notes | Risk |
|---|---|---|---|---|
| Ironrule | 1. IronRule: Strength Progression (H&F) 0 | 0 live, 1 dead | Gym-coded | M–H |
| **Ironset** | 0 / 0 | **0 / 0** | Reads "iron set" (as in a weights set). Gym-coded. No web footprint | M |
| Ironwake | 2. **IronWake: Fitness Alarm Clock 252 US** | 0 | A direct alarm competitor | **X** |
| Ironhold | 4 (games; Ironhold: Macro & Gym Tracker) | not run | — | **X** |
| Flintkeep | 1 (castle-defence game) | not run | — | H |
| Ferrum | 3 / 9 (several H&F) | not run | — | **X** |
| Whetstone | 2 / 7 (Whetstone: Bible for Men) | not run | — | **X** |
| Tempered | 2 / 4 (Tempered - Mental Training) | not run | — | **X** |
| Quench | 8 / 14 | not run | Means hydration | **X** |
| Basalt | 4 / 12 (Basalt: Habit Tracker Widget) | not run | — | **X** |
| Graphite | 1 / 8 (Photo to Sketch 8,458) | not run | — | **X** |
| **Lockstone** | 0 / 0 (also "Lock Stone") | **0 / 0** | No web footprint. LOCK-stone. Close to "lodestone" (a positive association) | **L** |
| Daystone | 1. DayStone - Countdown Tracker | not run | — | M |

### E. Coined marks and compounds

| Name | AS | TM | Notes | Risk |
|---|---|---|---|---|
| Vantor | 0 / 2 | **VANTOR Reg. 8505780/82, 8564094 (Cl. 9/41/42, satellite company)** | — | **X** |
| Ostrum | 1 (travel) | 0 identical, 7 containing (ROSTRUM, NOSTRUM) | Means nothing | M |
| Kairn | 3 (trail and hiking apps) | not run | — | **X** |
| Steadkeep | 0 / 0 | 0 / 0 | Clunky. Sounds like "steed keep" | M |
| Daykeep | 3 / 4 | not run | — | **X** |
| **Firmhold** | 0 / 0 (also "Firm Hold") | **0 / 0** | No web footprint. "Firm" can also mean a company. Close to "foothold" and "stronghold" (positive) | **L** |
| Holdfirm | 1. Holdfirm (Productivity) 0 | 0 | A tiny same-category namesake | M |
| Stillhold | 2 (a game, a social app) | not run | — | M–H |
| Keepfast | 0 / 1 (Keepfasting) | 0 | Reads as fasting | M–H |
| Holdline | 4 (games; Holdline: Purchase Pause) | not run | — | **X** |
| Lockmaster | 2 / 1 (Lock Master Photo Album 6,105) | not run | Means locksmith | **X** |
| Lockwork | 1. **lockwork: study screen time** | 0 identical, 19 "clockwork" containing | Same niche | **X** |
| Keepsake | 20 / 23 | not run | — | **X** |
| Ruleset | 0 / 0 | 0 | A generic software term, so it is descriptive and unprotectable | **H** |
| Default Mode | 0 / 0 | 0 identical | The "default mode network" (neuroscience). Generic settings-phrase noise | M–H |
| **Iron Default** | 0 / 0 | **0 / 0** | Two words, which suits a premium-editorial look. "Default" carries the financial and *défaut* negatives. No web footprint | **M** |
| Hard Default | 0 / 0 | 0 | "Hard default" is a sovereign-debt term | H |

### F. Round-1 top 10, re-screened 5 Dec

| Name | AS (5 Dec) | TM (5 Dec) | Change vs round 1 | Risk |
|---|---|---|---|---|
| Lockhold | 0 / 0 | 0 / 0 | none | **L** |
| Lockhouse | 0 / 0 | 0 identical | none | L–M |
| Defaults | 0 / 1 | 0 identical (CUSTOMIZE YOUR DEFAULTS, Cl. 41) | none | M |
| Daylock | 1 (Simdan, 1 GB) | 0 | none | M |
| Redoubt | 2 | 2 live identical + a **new** "REDOUBT … agentic AI" filing | **worse** | M–H |
| Kathekon | 0 / 0 | 0 | none | M |
| Lockform | 0 / 0 | 0 | none | M (weak meaning) |
| Lockway | 0 / 0 | 0 identical (CLOCKWAYS) | none | M |
| Lockset | 0 / 2 (incl. **Gym Workout Tracker: LockSet**) | LOCKSET SN 99511178 (Cl. 9, allowed) | slightly worse | M–H |
| Fastness | 0 / 1 | FASTNESS SN 50091744 (Cl. 25/41) | none | M |

**Coverage:**
- **62 new names** were screened on the App Store, and 37 of them at the USPTO.
- The round-1 top 10 were re-screened on both.
- Spaced variants were checked for the clean compounds.
- **Clean on both screens, new:** Lockstone, Firmhold, Lockrule, Ironset, Horarium (one trivial app), Iron Default, Steadkeep, Rulehouse, Keeprule.

---

## 3. Shortlist (7)

Common to all seven:
- **Taglines:** "Make discipline the default." is the positioning line, and "Lock in." is the sign-off. Neither needs to be exclusive. Keep both out of the app name, the icon and the handles.
- **Character counts:** every store name and subtitle below is 30 characters or fewer, counted.
- **Domains (all seven):** **not verified.** RDAP and DNS were blocked in this session. The options to check are listed in §5.
- **Handles (all seven):** web search found **no** account or brand using the name. Not verified on the platforms themselves; see §5.

### 1. Lockhold: risk **Low** (pending AU, UK and EU)
- **Rationale:** a hold is the stronghold, the innermost part of a castle, built so that holding out is the default. It is the environment you design once and then live inside. It keeps the verb "lock", so modules, tagline and philosophy are one family.
- **Feel:** masculine and architectural without being militaristic, and short.
- **Taglines:** "Lockhold. Make discipline the default." / sign-off "Lock in." Lock appears in both, which is deliberate.
- **Modules:** Wake Lock · Sleep Lock · Desk Lock · Focus Lock · Creator Lock. The whole configured system is "your Hold".
- **Store name:** `Lockhold: Discipline System` (27)
- **Subtitle:** `Commit tonight. Wake on time.` (29) or `Make discipline the default.` (28)
- **Language:** "hold" means "team" in Danish and Norwegian, and *hold* in German means "gracious". Nothing negative.
- **Risks:** a "lock" brand draws some app-locker and password-vault searches. It is not a dictionary word.

### 2. Lockstone: risk **Low**
- **Rationale:** the stone that holds the lock. It works like a keystone: set once, it holds everything above it. The material register (stone) is monochrome and quietly Stoic (the Stoa was a stone colonnade), and it rhymes with "lodestone" (true north).
- **Taglines:** "Lockstone. Make discipline the default." / "Lock in." Line for the onboarding environment: "Your day, set in stone." (23)
- **Modules:** Wake Lock · Sleep Lock · Desk Lock · Focus Lock · Creator Lock. Alternatively, "Stones" for long-term commitments (a streak is a cairn of stones).
- **Store name:** `Lockstone: Discipline System` (28)
- **Subtitle:** `Make discipline the default.` (28) or `Your day, set in stone.` (23)
- **Language:** none negative. A "lock" is also a lock of hair, which is harmless.
- **Risks:** like Lockhold, it is a "lock" term. It is 9 letters.

### 3. Firmhold: risk **Low**
- **Rationale:** a firm hold on your day. It sits in the family of stronghold and foothold. The name means steadfastness itself, not a feature. It is not tied to "lock", so it survives if the module names change, while "Lock in." still reads as its natural instruction.
- **Taglines:** "Firmhold. Make discipline the default." / "Lock in."
- **Modules:** Wake Lock · Sleep Lock · Desk Lock · Focus Lock · Creator Lock (unchanged), or "Holds" (Wake Hold, Sleep Hold), which is weaker.
- **Store name:** `Firmhold: Discipline System` (27)
- **Subtitle:** `Build the day that holds you.` (29)
- **Language:** "firm" also means a company (German *Firma*), so expect a slight "law firm" reading on first glance. Nothing negative.
- **Risks:** less distinctive-sounding than Lockhold. There is a minor phonetic neighbour in "foothold".

### 4. Horarium: risk **Medium** (philosophical wildcard)
- **Rationale:** the horarium is the monastic timetable that tells monks when to rise, work, keep silence and sleep. It is "environmental design" from 1,500 years ago and the most philosophically accurate name in either round.
- **Feel:** premium and editorial, a Latin wordmark in wide caps.
- **Taglines:** "Horarium. Make discipline the default." / "Lock in."
- **Modules:** keep Wake Lock / Sleep Lock, or use the monastic **Hours**: Rising (wake), Work (desk / focus), Scriptorium (creator), Compline (sleep; a name only, not a mark).
- **Store name:** `Horarium: The Disciplined Day` (29)
- **Subtitle:** `Make discipline the default.` (28)
- **Risks:**
  - It is semi-descriptive in Spanish, Portuguese and Italian (*horario* / *orario* mean "timetable"), which matters for an EU mark.
  - It is hard to say (hor-AIR-ee-um).
  - It invites a juvenile "whore-" joke from exactly this audience.
  - A tiny "Horarium - Timetable" school app exists (1 rating), which may block the bare name in App Store Connect.

### 5. Lockhouse: risk **Low–Medium** (round 1, unchanged)
- **Store name:** `Lockhouse: Live by Design` (25)
- **Subtitle:** `Make discipline the default.` (28)
- **Modules:** Locks, presented as rooms in the house. It is the strongest environmental-design metaphor of the seven.
- **Risks:** a faint "lock-up" (jail) reading. It sounds close to BLOCKHOUSE (Cl. 9).

### 6. Lockrule: risk **Low–Medium**
- **Rationale:** a "Rule" is the monastic charter (the Rule of St Benedict). Lockrule means the rules you lock yourself into, which is philosophical and minimalist.
- **Taglines:** "Lockrule. Make discipline the default." / "Lock in."
- **Store name:** `Lockrule: Discipline System` (27)
- **Subtitle:** `Set the rules. Then live them.` (30)
- **Modules:** Wake Lock · Sleep Lock…, or "Rules" (Wake Rule, Sleep Rule).
- **Risks:**
  - Developer noise (AWS `LockRule` and similar).
  - It reads a little like a config setting.
  - The double "l" across "lock-rule" is slightly awkward to say.

### 7. Iron Default: risk **Medium**
- **Rationale:** the tagline turned into the name. It is the most masculine name here and states the thesis directly. A two-word, all-caps wordmark looks premium and editorial.
- **Taglines:** "Iron Default. Lock in." The positioning line becomes redundant, which helps.
- **Store name:** `Iron Default: Discipline App` (28)
- **Subtitle:** `Commit tonight. Wake on time.` (29)
- **Modules:** Wake Lock · Sleep Lock …
- **Risks:**
  - "Default" means financial default, and French *défaut* means "flaw".
  - "Iron" is gym-coded.
  - A two-word name is weaker as a handle (`irondefault`).
  - An examiner may call it suggestive or descriptive, so a stylised mark is probably needed.

**Dropped from the shortlist despite clean screens:**
- **Ironset:** gym-coded.
- **Steadkeep:** clunky.
- **Keeprule:** an existing KeepRule product.
- **Rulehouse:** weak.
- **Defaults, Daylock and Kathekon:** see round 1. Nothing new improves them.
- **Redoubt:** worse now, because of the new agentic-AI software filing.

## 4. Final recommendation

1. **Lockhold.** Clean on every screen two days running. It carries "Lock in." and the module family natively, and it reads premium and masculine without being martial.
2. **Lockstone.** Equally clean, with a more Stoic and material character. It gives the best onboarding line ("Your day, set in stone.").
3. **Firmhold.** Clean, and the hedge if "lock" ever becomes a liability (Omega Labs' "Lock In" or app-locker search noise). The tagline "Lock in." still works under it.

Wildcard: **Horarium**. Take it only if the owner prefers philosophy over memorability. At minimum, use it as the in-app name of the daily schedule ("Your Horarium").

v1 store listing for the #1: `Lockhold: Discipline System` / `Commit tonight. Wake on time.` Keep "silent alarm", "Apple Watch alarm", "sleep schedule" and "bedtime" in the keyword field.

## 5. Domains and handles to check manually (look only; do not buy yet)

Domain availability was **not verified**: RDAP and DNS were blocked in this session on 5 Dec 2026. At any registrar search, or at https://lookup.icann.org (RDAP):
- `lockhold.com`, `lockhold.app`, `lockhold.co`, `getlockhold.com`, `lockhold.com.au`
- `lockstone.com`, `lockstone.app`, `lockstone.co`, `getlockstone.com`
- `firmhold.com`, `firmhold.app`, `firmhold.co`
- `horarium.app`. Expect horarium.com to be taken, since it is a real Latin word.
- `lockhouse.app`, `lockrule.app`, `irondefault.com`

**Handles:** open these logged out:
- `instagram.com/<name>`
- `tiktok.com/@<name>`
- `x.com/<name>`
- `youtube.com/@<name>`
- `threads.net/@<name>`

Fallback forms are `<name>app`, `get<name>` and `<name>.hq`. Web search found no existing account or brand for Lockhold, Lockstone, Firmhold, Lockrule or Iron Default.

## 6. The owner's free definitive checks, in order

1. **App Store Connect name test.**
   - Go to Apps → WakeLock → App Information → Localizable Information, choose English (Australia), set Name to `Lockhold: Discipline System` and click Save.
   - "already being used" means the name is taken. If it saves, your record holds it.
   - Or create a throwaway New App record with that name, then remove it.
   - Test the bare name too (`Lockhold`, `Lockstone`, `Horarium`).
2. **IP Australia** (https://search.ipaustralia.gov.au/trademarks/search/advanced).
   - Words: the candidate. Also run the variants `LOCK HOLD`, `LOKHOLD`, `LOCKSTONE`, `LOCK STONE` and `FIRMHOLD`, plus a "contains" search on `HOLD` / `STONE` with `LOCK`.
   - Classes: 9, 41, 42 and 44 (add 35 and 45).
   - Status: all.
   - Note every live mark covering software, apps, coaching or health.
3. **USPTO** (https://tmsearch.uspto.gov). Search the same words, filter Classes 009/041/042/044, include Live and Dead, and do a pseudo-mark pass. My API runs found 0 results for Lockhold, Lockstone, Firmhold and Lockrule.
4. **TMview** (https://www.tmdn.org/tmview). Search the same words with Nice classes 9/41/42/44 and territories EM, GB, AU, US, CA and NZ.
5. **UKIPO** (https://trademarks.ipo.gov.uk/ipo-tmtext). Same words and classes.
6. **Registrar or RDAP lookups** for the §5 list, plus the handles.

**When to engage a trademark attorney:** after steps 1–6 come back clean for your top one or two names, and before paying for a wordmark, icon or domains, or announcing the name. Ask for:
1. A knockout and an availability opinion for Australia, Classes 9, 42 and 41, with a Madrid extension view for the US, UK and EU.
2. A word-mark filing in Australia.
3. A short opinion on using "Lock in." as a tagline, given the US LOCK IN filings and Omega Labs' common-law use. Round 1 §3 has the details.

Engage one immediately if any step turns up a live software or coaching mark that is identical or one letter away.
