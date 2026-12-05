# Milestone plan: Creator Browser (the next major milestone)

Prepared 5 Dec 2026 on branch `docs/device-validation`. **A plan, not an implementation.** Nothing here changes code or flags.

Sources:
- the PoC on `origin/poc/creator-browser`, in `poc/creator-browser/`: README, FEASIBILITY.md (the 30-min device script), DEVICE_TESTS.md (gates G1–G8), LEGAL_RISK.md, RESEARCH.md §7;
- `docs/validation/family-controls/DEVICE_TESTS.md` DT-11 on `origin/validation/family-controls`;
- the D2 status: `UIFlags.creatorWindows` OFF, with "Creator Browser not implemented" in D2_IMPLEMENTATION §3, §6 and §11.

---

## 1. Goal and success criterion

**Goal.** A creator can **publish to Instagram or TikTok without scrolling**. They open WakeLock's Creator Browser from a Creator countdown on Today, post their photo or Reel (or TikTok video), reply to their DMs and comments, and leave without ever seeing a feed. The native apps and the feed sites stay shielded around it.

**The milestone is done when all of these hold on a real device:**

| # | Criterion | Measured by |
|---|---|---|
| SC1 | **Publish without scrolling:** an Instagram photo **and** a Reel (and, if TikTok is in scope, a TikTok video in desktop content mode) can be published from inside the Creator Browser, starting from Today's Creator entry, with **zero feed items rendered** on the way | Screen recording; the debug route log shows no `feed`-category route reached and no redirect needed on the publish path; `G5`, P-1, P-2 (U-8 for TikTok) |
| SC2 | **No infinite feed reachable:** a tester actively trying for 2 minutes per platform can't reach endless scrolling. Single items are acceptable; **chained single items are not** | `G6`, L-1…L-12, after the RoutePolicy single-item rule (FEASIBILITY §4 option (a) or (b)) |
| SC3 | **Login is stable:** password login survives relaunch and reboot; no lockout over 7 days on a new and an established test account; at least one 2FA method works | `G1`, `G2` (A-1…A-7) |
| SC4 | **DMs and comments:** read, reply and send a photo in Instagram DMs; reply to comments on your own post | `G3`, `G4` |
| SC5 | **Screen Time coherence:** the shield design works as promised: native apps shielded; Safari's feed domains shielded, or knowingly open for the session only | `G7` (S-1…S-6) + DT-11 |
| SC6 | **Stable:** no content-process crash through a 3-min 1080p upload; cold start to inbox < 4 s | `G8` (F-1…F-3) |
| SC7 | **Privacy claims still true:** no credentials, cookies or page content read or stored; no URLs in logs; App Store label still **Data Not Collected**; the policy has its "Websites you open inside WakeLock" section | Code review against LEGAL_RISK §3 hard rules; `docs/privacy/PRIVACY_POLICY.md` update notes |
| SC8 | **Kill switch:** the feature can be turned off without an App Store review cycle (a signed data flag), or at minimum by a point release that hides it | Tested on a TestFlight build |

---

## 2. Gates (each must pass before spending on the next phase)

| Gate | What | Pass | Fail → |
|---|---|---|---|
| **GATE 1: device feasibility** (cheapest, first) | The owner's **30-minute device script**, FEASIBILITY.md §6 steps 1–11, on the PoC Debug build with the owner's own accounts. Then the fuller matrix in DEVICE_TESTS.md | **Instagram technically GO** if steps 1–5 pass in either content mode: login, DMs, a composer path found and a photo published, Reel/video published. TikTok: step 9 passes (TikTok Studio upload in **desktop** content mode, `.mov` or MP4). **Today's evidence:** IG desktop publishing "likely"; the IG mobile composer path `/create/select/` is **contradicted** (it serves a profile called "create"); TikTok mobile web **not supported** (hands off to the app); TikTok desktop "likely" | Login impossible → **Instagram NO-GO**. TikTok upload fails in every mode → **TikTok stays a Creator Window** (timed native unlock), and no legal spend on TikTok |
| **GATE 2: Screen Time interaction** (architecture) | **DT-11** (Family Controls PoC, 11a–11e) and **S-1…S-6** (Creator Browser PoC Shield lab): does a web-domain shield set by **our own app** (token route `shield.webDomains`, or string route `webContent.blockedByFilter`) also block **our own** `WKWebView`? This is undocumented by Apple (RESEARCH §7) | Clear answers for 11a/11c and S-1/S-2. **If our shield doesn't reach our web view:** best case; Safari stays blocked while the Creator Browser works. **If it does:** choose RESEARCH §7 option **(a)**, shield only the native apps and leave the Safari domains open (weaker), or **(b)**, lift the web shield only while a Creator session is open, so Safari is open for that window too (S-6). Either is a product promise change, not a legal one | No design keeps the promise honest → reduce the scope to Creator Windows |
| **GATE 3: legal opinion** (spend only after gates 1 and 2) | A **written opinion** from counsel who knows platform terms and App Store practice, covering the LEGAL_RISK §6 questions: Instagram ToU "modify…"; TikTok ToS; **Apple 5.2.2** (third-party content, "authorization upon request"); nominative trademark use; the user-facing disclosure text; EU/UK/US differences | The residual risk is acceptable **in writing**, with the conditions recorded (e.g. route redirects only, no CSS hiding) | NO-GO → fallback (§5) |
| GATE 4: platform prerequisites | **Family Controls (Distribution)** approved for the app and extensions (SUBMISSIONS.md Part 2): the Creator Browser itself is plain WebKit, but the surrounding Creator Windows and shields need it outside development builds | All four IDs **Assigned** | Internal testing only; no TestFlight beyond the team |
| GATE 5: release go/no-go | LEGAL_RISK §4 "Go only if all of these hold": device matrix pass, legal opinion, owner accepts the feature can be pulled any time, kill switch exists, Review Notes drafted | All hold | Any no-go trigger (an objection from Meta or TikTok, unreliable login, unclosable leaks) → pull it or don't ship |

---

## 3. Phases

| Phase | Content | Depends on | Exit |
|---|---|---|---|
| **0. Feasibility on device** (about 1–2 weeks of owner time, part-time) | Build the PoC (`poc/creator-browser`, XcodeGen `project.yml`, Debug); run the 30-min script; then DEVICE_TESTS A, M, C, P, U, L, S, F; run DT-11 in the Family Controls PoC; record results next to each DEVICE_TESTS file | — | GATE 1 + GATE 2 answers written down |
| **1. Decide scope and design** | Pick the platforms (Instagram only, or + TikTok desktop) and the shield design (none / (a) / (b)). Implement the RoutePolicy single-item rule in the PoC (FEASIBILITY §4 (a) or (b)) and re-run L-tests. Draft the user disclosure and Review Notes. Brief counsel | Phase 0 | A 1-page decision for the owner; a legal brief ready |
| **2. Legal review** | Counsel's written opinion (GATE 3) | Phase 1 | Go with conditions, or no-go |
| **3. Product integration** (behind `UIFlags.creatorWindows`, OFF) | Move `CreatorBrowserKit` (rules JSON, RoutePolicy, path observer, validation) into the app as its own module. A D2 entry from the Creator window on Today (1g `53:428`, Creator view C1a `51:1496` / C5 `53:1523`), with the pinned countdown. Per-platform `WKWebsiteDataStore(forIdentifier:)`; "Sign out and delete website data". Signed, data-only remote rules + kill switch (no JavaScript). Privacy policy section and Info.plist camera, microphone and photo strings (for the sites' upload buttons). Creator Windows (timed native unlock) built as the fallback in the same phase | Phase 2 go; Day engine / Focus commitments for the window itself (ROADMAP 2b) | Internal build passes SC1–SC7 |
| **4. Internal TestFlight** | Team-only TestFlight with the shields (needs GATE 4). Run SC1–SC8 on 2+ devices and both test accounts for 7 days | GATE 4 | SC1–SC8 ✔ |
| **5. Limited beta → release** | A small external beta with disclosure; monitor for checkpoints and objections; App Review with Review Notes ("official website, no credentials, no private API") | GATE 5 | Ship, or pull |

---

## 4. Risks (most important first)

| # | Risk | Likelihood / impact | Mitigation / what to watch |
|---|---|---|---|
| R1 | **App Review 5.2.2** (no written authorization from Meta or TikTok): rejection or later removal, possibly of the whole app | Medium / High | Ship behind a data-only kill switch; Review Notes; the feature must be removable in a point release; the core value must not depend on it (LEGAL_RISK R1) |
| R2 | **Platform objection** (complaint, cease-and-desist letter, account bans, as with The OG App) | Low–medium while small, rising with scale / High | No private APIs, no automation, no ad hiding, no logos; never market as "Instagram without X" (R2, R4) |
| R3 | **"Modify our products"** terms read to cover local CSS hiding | Unknown / Medium | Prefer route redirects over CSS; ask counsel whether redirects alone are safer (LEGAL_RISK §5 option 2) |
| R4 | **Feed leaks through chained single items** (`/reel/<id>` → `/reel/<id2>`, TikTok next-video arrows) | High without a fix / High for the promise | RoutePolicy single-item rule; SC2 is a hard gate |
| R5 | **Instagram mobile web composer may not exist**; desktop content mode on a 390-pt screen is small; Stories unsupported on the web | Likely / Medium | Desktop content mode for publishing; Stories via a short native Creator Window |
| R6 | **TikTok publishing is desktop-only**; Safari "unsupported browser" banner; `.mov` (HEVC) may be rejected (MP4/WebM only) | Likely / Medium | TikTok second priority; test U-2 with the MP4 export; fall back to a Creator Window |
| R7 | **Screen Time conflict:** our own web shield blocks our own web view (DT-11/S-1) | Unknown / High for the design | Decide after GATE 2: option (a) or (b), stated honestly in copy |
| R8 | **Account checkpoints and lockouts** for users (new devices, web-view login) | Medium / Medium–High | Login only on the platform's page; warning before first login; A-5/A-7 over 7 days |
| R9 | **Maintenance:** routes and selectors drift; breakage looks like our bug | High / Medium | Fail-closed allowlist; versioned, validated rules JSON; budget about 0.5 engineer-week a month |
| R10 | **Privacy claims** stop being true (e.g. someone adds `evaluateJavaScript`) | Low / Very high | Unit test enforcing the single path-only script; logs without URLs; a policy section before release; re-check the label |
| R11 | **4.10** if a paywall sells "apps unlocked for posting" | Low–medium / Medium | Sell WakeLock's own system, never "Pro blocking" (APPLICATION.md §2.3) |
| R12 | **Family Controls (Distribution) delay** blocks TestFlight of the shield side | Medium / Medium | The request goes in now (SUBMISSIONS.md); Phases 0–3 don't need it |

---

## 5. Fallback if any gate fails (LEGAL_RISK §5)

1. **Creator Windows:** scheduled, time-boxed un-shielding of the **native** apps, with an intent prompt and a countdown Live Activity. Apple APIs only, zero terms-of-service exposure. The owner has said it doesn't solve the problem fully, but it's always shippable once Family Controls (Distribution) is approved.
2. **Reduced Creator Browser:** inbox and profile only (no publishing), with redirects only (no CSS). Publishing goes through a short native window.
3. **Official APIs** for publishing only (Instagram professional accounts; TikTok after an audit). Needs a server, which conflicts with the no-server principle. Not scheduled.

## 6. Immediate next actions

1. Owner: run the FEASIBILITY §6 30-minute script on the PoC (needs a Mac build; BUILD_ON_MAC.md §8 lets Claude fix compile errors). Send back the per-step notes, the composer path found in step 3, and screen recordings of steps 7, 8 and 11 (no DM content).
2. Owner: run DT-11 (11a–11e) in the Family Controls PoC during the same session. It needs the same capability setup.
3. Claude (after the results): write the Phase 1 decision page and the legal brief from LEGAL_RISK §6.
4. In parallel: submit Family Controls (Distribution) (SUBMISSIONS.md). It is on the critical path for Phase 4, not for Phases 0–3.
