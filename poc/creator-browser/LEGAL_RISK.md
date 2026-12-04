# Creator Browser: legal and platform risk

*4 Dec 2026. Written by an engineer, not a lawyer. **This is not legal advice.** Before any public release (TestFlight external testing included), get a written opinion from counsel who knows platform terms and App Store practice. Sources are in `RESEARCH.md`.*

## 1. Bottom line

| Question | Answer |
|---|---|
| Is the PoC itself (internal device testing) a problem? | Low risk. A developer uses their own accounts on their own device and distributes nothing. |
| Can we ship it? | **Unknown, and not insurable.** Comparable apps are live, but we can't meet App Review 5.2.2's "specifically permitted… Authorization must be provided upon request" with anything in writing. |
| Who bears the risk? | **Us:** removal from the App Store, a cease-and-desist letter, or a ban on the developer's personal accounts, as with The OG App. **Users:** account checkpoints or restrictions. The users' risk is the one we must disclose. |
| Recommendation | Build and device-test the PoC (this branch). Run the device matrix. **Decide go/no-go only after** (a) the device results and (b) legal review. Keep Creator Windows (timed native unlock) built and ready as the fallback. |

## 2. Risk register

| # | Risk | Likelihood | Impact | Notes / mitigation |
|---|---|---|---|---|
| R1 | **App Review rejects or removes the app under 5.2.2** (no third-party authorization) | Medium | High: may hit the whole LOCK IN app, not just the feature | Precedents (SocialLite, Awhile, Friendly) suggest reviewers accept web-view wrappers, but takedowns are complaint-driven. Mitigations: ship behind a remote-off flag (data, not code); Review Notes explain the official website, no private API, no credential handling; be ready to remove the feature in a point release. |
| R2 | **Meta or TikTok objects** (complaint to Apple, cease-and-desist letter, account bans) | Low–medium while small; rises with scale and marketing | High | The OG App: Apple removed it within days and the developers' accounts were reportedly banned. That app used a **private API**; we don't. Never market as "Instagram without X" using their marks; describe the user's goal instead. |
| R3 | **Instagram ToU "modify… our products"** applied to local CSS/JS hiding | Unknown (legal question) | Medium | The clause is broad. Our design minimises modification: routes are redirected, not rewritten, and CSS only hides navigation links. We inject no content, change no requests, and never remove ads (a red line: no ad blocking on these sites). |
| R4 | **5.2.1 trademarks** | Low if careful | Medium | Platform names in plain text only (nominative use). No logos, icons or colours. Never in the app name, subtitle or keywords (2.3.7). |
| R5 | **4.2 / 4.2.2 minimum functionality** | Low | Medium | It is one feature of a full alarm, sleep and focus app, not a standalone wrapper. |
| R6 | **User account flagged** (checkpoint loops, lockout, "suspicious login") | Medium | Medium for the user, high for reputation | Only login on the platform page, with no automation. Show a clear warning before first login. Tests A-5 and A-7 measure this. |
| R7 | **Privacy claims** ("we never see your password") turn out untrue | Low by design | Very high | No `evaluateJavaScript`. The only script reads `location.pathname`, enforced by a unit test. Logs hold no URLs. No server. Keep the App Privacy label at "Data Not Collected" only if this stays true. |
| R8 | **SSO circumvention** temptation (e.g. UA spoofing to get Google login working) | — | High: a security bypass | Forbidden. SSO hosts are blocked with an explanation. |
| R9 | **Maintenance and breakage**: selectors and routes drift, and a broken flow looks like our bug | High | Medium | Fail-closed allowlist, versioned rules JSON, validation tests, a debug log without content. Budget about 0.5 engineer-week a month (ROADMAP). |
| R10 | **Remote rule updates** look like downloaded code (2.5.2) | Low if data only | Medium | JSON only, signed, validated, never JavaScript. |
| R11 | **Screen Time conflict**: our own web-domain shield blocks our own web view | Unknown (test S-1) | High for the product design | If yes, use option (a) or (b) in RESEARCH §7. That changes the user promise, not the legality. |
| R12 | **Desktop UA / content mode** for TikTok upload | Low | Low | Same mechanism as Safari's "Request Desktop Website". No security control is bypassed. Never used to dodge login protections. |

## 3. Hard rules (non-negotiable; enforced in code where possible)

1. Never collect, store or transmit social-media credentials, cookies or tokens. Login happens only on the platform's own page.
2. No private APIs, no scraping, and no automated actions (no auto-like, auto-post, auto-reply or bulk anything). Every action is a human tap on the platform's own UI.
3. No circumvention of captcha, 2FA, checkpoints or SSO restrictions. Subframes such as captcha widgets are always allowed to load.
4. No ad blocking or ad hiding on these platforms. Hide only feed-navigation surfaces.
5. No platform logos. Names in plain text only.
6. In-app revoke: "Sign out and delete website data" removes the platform's data store.
7. No analytics on web content. The debug log never holds URLs or content and is never persisted or sent.

## 4. Go / no-go factors for a release (after the PoC)

**Go only if all of these hold:**
- The device matrix passes the PoC criteria in `DEVICE_TESTS.md` §0.
- Legal review gives a written opinion that the residual risk is acceptable, covering at least:
  - Instagram ToU "modify"
  - TikTok ToS
  - Apple 5.2.2
  - trademark use in UI and marketing
  - the user-facing disclosure text
- The owner accepts that the feature can be pulled at any time, and LOCK IN's core value doesn't depend on it.
- There is a kill switch: a remotely fetched data flag, or at minimum a point release that hides the feature.
- Review Notes are drafted with a demo path and the "official website, no credentials, no private API" explanation.

**No-go if any of these happens:**
- Meta or TikTok send any objection, or App Review asks for authorization we can't provide.
- Login is unreliable (checkpoint loops or lockouts in A-5/A-7).
- Neither content mode can publish on Instagram (P-1/P-2 fail), *and* DMs and comments alone aren't worth the risk to the owner.
- Feed leaks can't be closed (L-tests show reachable infinite scroll).

## 5. Fallback if no-go

1. **Creator Windows** (FEASIBILITY §8 phase 1): scheduled, time-boxed un-shielding of the *native* apps, with intent prompts and a countdown Live Activity. Low risk, Apple APIs only. The owner has said this doesn't solve the problem fully, but it is the only zero-ToS-exposure path.
2. **Reduced Creator Browser:** inbox and profile only (no publishing). Publishing moves to a short native window. This has lower legal exposure only if the CSS layer is dropped and the browser relies on route redirects alone, which arguably "modifies" nothing. Legal review to confirm.
3. **Official APIs** for publishing only: Instagram professional accounts and TikTok after an audit. Needs a server, which conflicts with the no-server principle (ROADMAP: not scheduled).

## 6. Questions for counsel

1. Does a user-side web view that redirects some URLs and hides navigation links with local CSS "modify… or create derivative works of" Instagram's or TikTok's products under their current terms?
2. Under Apple 5.2.2, is displaying the official website in a web view "using or displaying content from a third-party service" that needs specific permission? How should we answer an authorization request?
3. Is nominative use of "Instagram" and "TikTok" in feature copy acceptable, and what wording should we avoid?
4. What user disclosure is appropriate, covering account risk, no affiliation, and what the app can't see?
5. Exposure in the EU (DMA interoperability arguments), UK and US: does any jurisdiction materially change the analysis?
