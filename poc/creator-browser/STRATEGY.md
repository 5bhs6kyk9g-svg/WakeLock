# Creator Browser: strategy

*5 Dec 2026. Builds on README, RESEARCH, FEASIBILITY, LEGAL_RISK and DEVICE_TESTS in this folder, and on `strategy/lock-in` docs/lock-in/{COMPETITORS, FEASIBILITY, DECISIONS}.md. Written by an engineer. **This is not legal advice.***

**Evidence labels used here**

| Label | Meaning |
|---|---|
| **VERIFIED-DOC** | Read in official documentation (Apple, WebKit, Meta, TikTok) |
| **DOC\*** | Official documentation, seen only as a search-engine extract. `developers.facebook.com` and `developers.tiktok.com` were unreachable from this machine (the proxy refused both, so their robots.txt couldn't be read either). Nothing was fetched from them directly |
| **REPORTED** | A credible third party: App Store listings, press, developer guides, vendor blogs |
| **OBSERVED** | The logged-out observations of 4 Dec 2026 in FEASIBILITY.md §2. No new probing of instagram.com or tiktok.com was done for this document |
| **THEORETICAL** | My reasoning. Not evidence |

---

## 1. Executive summary (blunt)

1. **Nobody ships in-app publishing that works well.** SocialLite is the category leader: 4.7★ from about 20K US ratings, iOS 17+, subscription only. It hides feeds in a web view, but for posting it falls back to **"Post Mode": a 10-minute unlock of the native app**. Users report they can't post Stories, video posts, music or Close Friends inside it [REPORTED: App Store listing and reviews]. Awhile, the other live web-view wrapper, doesn't mention posting at all [REPORTED]. **If we ship web publishing that actually works, we would be ahead of the market. It is also the part most likely not to work.**
2. **The web path is plausible, unproven, legally uninsurable and expensive to keep alive.** Every part that matters is still unknown until a logged-in device test:
   - Instagram mobile-web composer: the PoC's path is contradicted [OBSERVED]
   - TikTok Studio upload in desktop mode
   - login stability
   - Screen Time (S-1)

   Comparable apps survive on the App Store, but Apple 5.2.2 needs authorization we can't produce. Competitors ship fixes every 2–4 weeks, many for login and breakage [REPORTED].
3. **The official APIs are the only way to publish with zero feed exposure and zero ToS risk.** A native composer never loads a feed, so there is nothing to hide. The costs:
   - **Instagram:** a professional (Creator or Business) account; Meta App Review plus Business Verification for other users; images at a public URL
   - **TikTok:** an audit. Until then, posts are **private-only, for ≤ 5 users a day**
   - **Both:** a small backend for token exchange, which breaks the no-server principle
   - **Neither** gives a personal DM inbox [DOC\*]
4. **Recommendation: hybrid.**
   - **Publishing:** a native composer on the official APIs. This is where the owner's "publish without the feed" need is actually met.
   - **DMs and comments:** a restricted web view, with this PoC's route policy plus the new chain guard. For TikTok, use a Creator Window.

   Make the web view a **removable** add-on, so that a takedown costs a feature, not the app.
5. **Tonight:** run the 20-minute script in §9. Two answers decide most of the roadmap: does Instagram DM + reply work in the web view, and does the chain guard hold (L-15…L-19)? **Don't spend on legal until those pass.**

## 2. Verified vs theoretical

| Claim | Status | Source |
|---|---|---|
| SocialLite hides feeds in an in-app web version and shields the native apps with Screen Time | REPORTED | [App Store listing](https://apps.apple.com/us/app/sociallite-block-reels-shorts/id6757661674), COMPETITORS §3.1 |
| SocialLite's posting = timed native unlock ("Post Mode", 10 min) | REPORTED | listing version history; COMPETITORS §3.1 |
| SocialLite also hides **ads and sponsored posts** | REPORTED | listing description. We do not, by design (LEGAL_RISK §3 rule 4) |
| Awhile: real instagram.com in its own browser, local filters; v1.4.1 "sessions survive a restart"; v1.5.1 "more reliable login… when Instagram stops loading" | REPORTED | [App Store id6763551826](https://apps.apple.com/us/app/id6763551826) |
| Friendly Social Browser: multi-network web containers, ad blocking and media download, 4.6★ from ~84K ratings, still updated (8.9.59) | REPORTED | [App Store id400169658](https://apps.apple.com/us/app/id400169658) |
| The OG App was removed under 5.2.2 (private API) | REPORTED | RESEARCH §1 |
| Instagram web: photo and carousel posting from desktop | REPORTED | FEASIBILITY §3 |
| Instagram web: Reels from desktop | REPORTED, conflicting | [Sked](https://skedsocial.com/blog/how-to-post-videos-on-instagram-from-pc-mac), [Kapwing](https://www.kapwing.com/resources/how-to-post-a-long-video-on-instagram-feed-live-igtv/) |
| Instagram web: Stories from desktop | REPORTED, conflicting ("inconsistent across accounts"; a mobile-emulation workaround) | [stackinfluence](https://stackinfluence.com/blog/how-to-post-on-instagram-from-desktop-in-2026), [Agorapulse](https://www.agorapulse.com/blog/instagram-stories/publish-instagram-stories-from-the-desktop/), [Hootsuite](https://blog.hootsuite.com/how-to-post-on-instagram/) |
| Instagram mobile-web composer at `/create/select/` | **Contradicted** (served as a profile) | OBSERVED |
| TikTok mobile-web upload and DMs | Not available (hands off to the app or For You) | OBSERVED |
| TikTok desktop web upload via TikTok Studio, MP4/WebM | REPORTED + OBSERVED (strings) | FEASIBILITY §2 |
| TikTok web upload size: 60 min / up to 30 GB vs 4 GB via API | REPORTED, conflicting | [Postminion](https://postminion.com/blog/tiktok-video-length-and-size-limits), [mundobytes](https://mundobytes.com/en/How-to-upload-large-videos-to-TikTok-from-your-browser-and-optimize-them/) |
| IG API: professional accounts only; Advanced Access needs App Review and Business Verification for non-role users | DOC\* | [Meta App Review for Instagram API](https://developers.facebook.com/docs/instagram-platform/app-review), [Access Verification](https://developers.facebook.com/docs/development/release/access-verification/) |
| IG API: `image_url` must be public (Meta fetches it); video via resumable upload to `rupload.facebook.com` | DOC\* | [Content Publishing](https://developers.facebook.com/docs/instagram-platform/content-publishing/), [Resumable uploads](https://developers.facebook.com/documentation/instagram-platform/content-publishing/resumable-uploads) |
| IG API: Stories via `media_type=STORIES` | DOC\* | [Meta blog 2023](https://developers.facebook.com/blog/post/2023/05/16/introducing-stories-publishing-to-the-content-publishing-api-on-instagram/) |
| IG API: 100 posts / 24 h (the page also says 50), a carousel counts as 1; 400 containers / 24 h | DOC\* / REPORTED | [dev.to](https://dev.to/dominic_frei_73028ac46c47/social-media-api-posting-limits-in-2026-every-platform-1okf), [lots.social](https://blog.lots.social/instagram-api-publishing-limits-and-requirements), [noobclaw](https://noobclaw.com/blog/instagram-publishing-limit-100-or-50-2026/) |
| IG API media: JPEG ≤ 8 MB, 4:5…1.91:1; Reels 3 s–15 min, 300 MB (or 1 GB); carousel 10 (or 20) | REPORTED, partly conflicting | [outstand](https://www.outstand.so/blog/instagram-graph-api), [invisibleapi](https://invisibleapi.ai/blog/post-to-instagram-api/), [postzen](https://www.postzen.dev/blog/instagram-api-integration-guide) |
| Business Verification can stall for weeks | REPORTED | [Meta community forum, Nov 2026](https://communityforums.atmeta.com/questions-and-discussions-26/business-verification-in-review-since-oct-1-2026-22-business-days-blocking-advanced-access-for-an-instagram-publishing-app-181550) |
| TikTok: unaudited clients post SELF_ONLY only, ≤ 5 users / 24 h, and accounts must be private | DOC\* | [Content Sharing Guidelines](https://developers.tiktok.com/docs/en/content-sharing-guidelines) |
| TikTok composer rules: query `creator_info` fresh; show the nickname; privacy has **no default**; Comment/Duet/Stitch start unchecked and are greyed out if the creator disabled them; commercial-disclosure toggle with "Your brand" / "Branded content"; branded content can't be private | DOC\* + REPORTED | [postpeer](https://www.postpeer.dev/blog/best-tiktok-posting-api), [skedcast](https://skedcast.com/resources/guides/tiktok-content-posting-api), [postzen](https://www.postzen.dev/blog/tiktok-api) |
| TikTok video: FILE_UPLOAD chunks from the device, or PULL_FROM_URL from a verified domain; MP4/WebM/MOV ≤ 4 GB, 360–4096 px, 23–60 fps | DOC\* / REPORTED | [Media transfer guide](https://developers.tiktok.com/docs/en/content-posting-api-media-transfer-guide), [zernio](https://zernio.com/blog/tiktok-posting-api), [socialync](https://www.socialync.io/tools/video-specs/tiktok) |
| TikTok photo posts: `content/init`, **PULL_FROM_URL only**, ≤ 35 images | DOC\* | [Photo post reference](https://developers.tiktok.com/docs/en/content-posting-api-reference-photo-post) |
| TikTok: ~15 posts per creator per day across all clients; 6 inits per minute per token | REPORTED | [postzen](https://www.postzen.dev/blog/tiktok-api), [skedcast](https://skedcast.com/resources/guides/tiktok-content-posting-api) |
| ITP caps **script-written** cookies at 7 days; server-set first-party cookies are uncapped | REPORTED (WebKit maintainer statements) | [WebKit ITP 2.1](https://webkit.org/blog/8613/intelligent-tracking-prevention-2-1/), [Apple forum 805375](https://developer.apple.com/forums/thread/805375) |
| WKWebView, ASWebAuthenticationSession and SFSafariViewController each keep separate cookie jars (only ASWebAuthenticationSession shares Safari's) | REPORTED | [Apple forum 774380](https://developer.apple.com/forums/thread/774380), [Okta](https://developer.okta.com/blog/2022/01/13/mobile-sso) |
| Our own `shield.webDomains` blocks our own WKWebView? | **Unknown** (S-1 / DT-11) | RESEARCH §7 |
| Chain guard closes item-to-item leaks | THEORETICAL (unit-tested logic; the device test is L-15…L-19) | `ChainGuard.swift` |
| Meta sends cease-and-desist letters to feed-altering tools (Unfollow Everything 2021); the 2024 declaratory suit was dismissed as unripe, not on the merits | REPORTED | [Engadget](https://www.engadget.com/social-media/researchers-unfollow-everything-lawsuit-against-meta-gets-dismissed-133051131.html), [Knight Institute](https://knightcolumbia.org/content/federal-judge-says-challenge-in-zuckerman-v-meta-cannot-go-forward-yet) |

## 3. SocialLite teardown (and the rest of the field)

**SocialLite – Block Reels & Shorts** (Sociallite LLC, id6757661674)

- **Listing** [REPORTED, App Store US, read today]:
  - 4.7★, about 20K ratings; Productivity #35; 197.7 MB; iOS 17+
  - first version 1.0 on 29 Jan (year not shown; the id range suggests 2026). Current version 3.1.8; the 3.1.x releases came every 2–4 weeks from July to November
  - free download, but every feature needs a subscription: IAPs from $6.99 to $47.90. Reference prices are $9.99/mo or $29.99/yr (COMPETITORS §3.1)
  - privacy label lists Identifiers "used to track you", which is at odds with its no-tracking copy
- **Mechanism** [REPORTED]: the platforms' websites inside its own web view, with CSS (and probably JS) hiding of short-form video, Explore and recommendations. The description says it also hides **ads and sponsored posts**. The native apps are shielded through Screen Time, and the shield sends you into SocialLite. On Android it uses an Accessibility service instead.
- **Platforms** [REPORTED]: Instagram and YouTube are mature; TikTok, Snapchat, X, Facebook, LinkedIn and Reddit are listed, with several marked beta.
- **What you can do:** DMs, profiles you visit, content friends send you. A DM-shared video plays, but "you can't scroll to the next one". That is the same chain policy as our `ChainGuard`, so SocialLite independently confirms the item-to-item problem and the fix.
- **Posting:** "Post Mode" unlocks the native app for 10 minutes. Reviews say:
  - "If I want to upload a story or a post, I need to go to real Instagram"
  - no music, no Close Friends
  - DM notifications stop while blocking is on
- **Breakage and login** [REPORTED]:
  - release notes include an "improved login flow" (2.1.3), a login fix for Home-button iPhones (1.2.1), and "Instagram blocking changes"
  - earlier research (COMPETITORS §3.1) found reviews about CAPTCHA loops, "Instagram flagged the login", forced password resets and one suspension
  - a competitor-run analysis says about ⅓ of negative reviews mention slow loading, logouts or broken features
- **App Review or legal trouble:** none found. It has been live for about 10 months at scale with no reported removal.
- **No founder interview, Reddit or HN thread** turned up in search. That gap stays open.

**What this means for us** [THEORETICAL]:
1. The web-view-wrapper model is commercially proven and has so far been tolerated by Apple and Meta at 20K-rating scale.
2. Even the leader didn't crack in-app publishing.
3. Its weak spots are login flags, slow web, missing features and notifications. These are inherent to the web path, not to SocialLite's execution.
4. Its ad hiding is a legal risk we avoid.

**Others**

| App | Mechanism | Relevance |
|---|---|---|
| **Awhile: Mindful Browsing** (ARCKONE SRL) | instagram.com in its own browser with local filters: hide Feed, Reels, Explore, Stories. "Messages Only" and "Following Only" modes. 13 releases between May and December 2026, several for login and session persistence | Closest to our design. Instagram only; the developer "could not promise" TikTok [REPORTED] |
| **Friendly Social Browser** | Multi-network web containers, plus ad blocking and media download. About 84K ratings | Proof that a web wrapper can survive about 15 years, even with riskier features [REPORTED] |
| **UNDOOMED**, LoomWeb, Scrolless, Unscroll | In-app browsers or wrappers that filter feeds | Mechanism details not verified [REPORTED/unverified] |
| **ScreenZen, one sec** | Friction before opening the *native* app (pause, intention) | No feed removal. They show the "redirect" pattern our shield copies (COMPETITORS §3.3–3.4) |
| **Opal, Freedom** | Block whole apps and domains through the Screen Time API | All-or-nothing: no creator nuance |
| Browser extensions (IGPlus, Reels Off …) | CSS/JS hiding on desktop web | Evidence of selector drift: IGPlus 3.1.0 (Jan 2026) fixed "stories and Explore hiding options not working properly" [REPORTED] |

## 4. Technical findings

### 4.1 Web publishing in 2026

| | Instagram (mobile web) | Instagram (desktop mode) | TikTok (mobile web) | TikTok (desktop mode) |
|---|---|---|---|---|
| Photo | Unknown: no composer path confirmed [OBSERVED contra] | Likely [REPORTED] | No [OBSERVED] | Unknown |
| Carousel | Unknown | Likely: 10, some guides say 20 [REPORTED] | No | Unknown |
| Video / Reel | Unknown | Likely, account-dependent [REPORTED, conflicting] | No | Likely, MP4/WebM [REPORTED + OBSERVED] |
| Story | Unlikely | Inconsistent [REPORTED] | No | Unlikely |
| DMs | Likely [REPORTED] | Likely | No [OBSERVED] | Unknown, account-dependent |
| Comments | Likely | Likely | Unknown | Likely, in Studio [REPORTED] |

Formats and limits on the web are reported inconsistently: Instagram desktop feed video up to 60 min / 4 GB for some accounts; TikTok web up to 60 min and somewhere between 1 and 30 GB. **The device script decides.** An iPhone HEVC `.mov` may be rejected by TikTok web (it accepts MP4/WebM) [OBSERVED strings].

### 4.2 Persistent login in WKWebView

- **Store:** `WKWebsiteDataStore(forIdentifier:)` (iOS 17+), one per platform. It persists across launches [DOC\*]. Reports of custom-store data not persisting exist (forum 777676) → test A-6.
- **ITP:**
  - script-written (`document.cookie`) cookies are capped at 7 days
  - server-set first-party cookies are not capped [REPORTED, WebKit maintainer]
  - Whether Instagram's and TikTok's session cookies are server-set and HttpOnly is **THEORETICAL** (likely, not checked; we must not read cookies to find out)
  - A third-party article says WKWebView keeps its own ITP day counter [REPORTED]. Don't rely on it.
- **Competitor evidence:** Awhile shipped "sessions survive a restart" in August and Friendly shipped "Fixed IG session stability". So persistence is solvable, but it needs work [REPORTED].
- **Checkpoints:** expect `challenge_required` / "suspicious login" on the first login from a new WebKit fingerprint. Repeated login attempts extend lockouts [REPORTED, low-quality sources]. SocialLite users reported forced password resets and one suspension. **The PoC must never retry logins automatically**, and it doesn't.
- **Passkeys:** a third-party WKWebView can't use another relying party's passkeys (no associated domain). Expect a password fallback [REPORTED].
- **2FA:**
  - code methods (TOTP, SMS) should work [THEORETICAL → A-3]
  - "approve on another device" needs the shielded native app [THEORETICAL → A-4]
- **SSO:** Google blocks embedded web views (403 `disallowed_useragent`). Meta discourages Facebook Login in embedded browsers. Both are blocked by design [DOC\*].

### 4.3 Feed removal and the chaining leak (implemented)

The three layers, in order of robustness:
1. **Route policy** (fail-closed allowlist). Contains every *named* feed: `/`, `/reels/`, `/explore/`, `/foryou`, `/stories/`.
2. **Chain guard** (new: `ChainGuard.swift`). Contains *chained single items*, which a path allowlist can't see:
   - **Anchors** (inbox, notifications, composer, Studio, settings, native shortcuts) start a chain.
   - Each *new* single item since the last anchor counts, and items beyond `maxItemsPerChain` are refused with `recovery = .goBack`. The default is 1: you can open what you were sent, but nothing after it.
   - **Profiles are neutral**: they don't reset the chain. That closes the cross-user hop (item → author → their item).
   - A **rolling budget** (default 10 items per 10 min) stops "anchor, item, anchor, item" from becoming a slow feed.
   - Re-visiting an item already counted (back swipe) is free.
   - A single item with no anchor in the session is refused.
   - It stores no paths, only in-memory `Hasher` values for de-duplication across the three observers.
3. **CSS hiding** (`WKContentRuleList`, attribute selectors). Cosmetic only. It is the most legally exposed layer and the most likely to drift. **It can be dropped** if counsel prefers "redirect only" (LEGAL_RISK §5 option 2), because layers 1–2 do the containment.

**Residual leaks** [THEORETICAL]. These are in-page modules that never change the URL:
- the story tray at the top of the inbox
- "Suggested for you" carousels
- autoplaying previews inside a single post

These need hide selectors, or acceptance. `mediaTypesRequiringUserActionForPlayback = .all` already stops autoplay.

### 4.4 Configurable restrictions (implemented)

`RestrictionProfile` (Codable, on-device) → `ProfiledRoutePolicy`:

- **Surfaces**, switchable per platform:
  - Publish, Messages, Comments, Notifications, Profiles, Manage, Open shared posts
  - Mapping: comments → single-post pages (Instagram) and the Studio comment manager (TikTok)
- **Always allowed:** auth and settings. Sign-in, 2FA and sign-out must always work.
- **Presets:** `publishOnly`, `messagesOnly`, `creator` (the default), `full`.
- **Stricter only.** A profile can only make the base rules stricter; a test asserts it never turns a redirect into an allow.
- **Landing page:** the platform's landing if still allowed, else the first allowed shortcut (publish-only → composer). Validation rejects profiles with nowhere to land.
- **Time:** weekly windows (including ones that cross midnight), a session cap, a daily cap and a cooldown. `access(…)` returns `open(until:)` with the earliest end; the controller closes the browser then.
- **Per platform:** each platform can be switched off entirely.
- **Not built (product decision):** in Committed / Locked In strictness, profile edits should only take effect from the next window. Same pattern as ScreenZen's settings lock.

### 4.5 Embedded-browser options

| | WKWebView | SFSafariViewController | ASWebAuthenticationSession |
|---|---|---|---|
| App can observe and cancel navigations | Yes | **No**: browsing activity stays private to the view [DOC\*: Apple SafariServices docs, from earlier reading, not re-read today] | No |
| Inject CSS / content rules | Yes | Only the user's own Safari content blockers [REPORTED] | No |
| Cookies | Own store(s) | Own store, not Safari's (since iOS 11) [REPORTED] | Shared with Safari |
| `<input type=file>` (Photos, camera) | Yes [REPORTED] | Yes | n/a |
| Background upload | **No**: an upload dies if the app is suspended [THEORETICAL → U-4] | No | n/a |
| Fit | **The only option for a restricted browser** | Useless for containment: full URL bar, unrestricted | **The right tool for the API path's OAuth login** |

Other constraints:
- **Memory:** large video uploads can terminate the content process (handled, F-3).
- **User agent:** desktop content mode is needed for TikTok.
- **App Review 2.5.6:** satisfied by WebKit.
- **Screen Time:** the web shield's effect on our own view is **unknown** (S-1 / DT-11). If it blocks our view, the design falls back to RESEARCH §7 option (a) or (b).

### 4.6 Long-term maintenance

Evidence of drift [REPORTED]:
- SocialLite ships every 2–4 weeks. Its notes cite "Instagram blocking changes" and login fixes.
- Awhile shipped 13 releases in 7 months, at least three for login, sessions or loading.
- IGPlus fixed hiding selectors in January 2026.
- Friendly fixed IG session stability.

**Budget about 0.5–1 engineer-day a week while live** [THEORETICAL; ROADMAP said 0.5 engineer-week a month]. Mitigations:
- **Signed remote rules** (data only; already designed in README). This cuts a fix from a 1–2-day App Review cycle to hours.
- **Fail-closed defaults.** A new surface is hidden, not leaked. Breakage shows as "redirected to inbox", which is annoying but safe.
- **Canary.** A weekly manual run of DEVICE_TESTS §L on the owner's phone, plus the debug screen's redirect counts. Automated logged-in monitoring is **not** acceptable: it would be automated access, which both platforms forbid.
- **API path.** Versioned APIs with deprecation notice. Much cheaper to maintain [THEORETICAL].

## 5. The official-API path

### 5.1 Instagram (Instagram API with Instagram Login) [DOC\* unless noted]

- **Accounts:** professional only (Creator or Business). Switching is free and reversible in the app [REPORTED]. Personal accounts are excluded.
- **Access:**
  - **Standard Access** works for accounts with a role on our Meta app, so the owner can use it for their own account with **no App Review**.
  - **Advanced Access**, for the public, needs App Review per permission **and Business Verification** of a legal entity. Reported stalls run to 22+ business days.
  - Permissions: `instagram_business_basic` and `instagram_business_content_publish`. Optionally `instagram_business_manage_comments`, plus `_manage_messages` for the business-messaging inbox with its 24-hour reply window (not a personal inbox).
- **Media:** image (JPEG), Reels, carousel (≤ 10, conflicting reports of 20), Stories. The constraints are encoded in `InstagramLimits` with labels.
- **Flow:** container → (video: resumable upload from the device to `rupload.facebook.com`) → poll `status_code` → `media_publish`. **Images need a public URL**, so they need hosting. **Videos don't.**
- **Rate limits:** 100 posts per rolling 24 h (a carousel counts as 1); the docs also say 50, so read `content_publishing_limit`. About 400 containers per 24 h [REPORTED].
- **Cost:** no API fee found [REPORTED]. The costs are the backend, the reviews and time.

### 5.2 TikTok Content Posting API [DOC\* unless noted]

- **Modes:**
  - **Direct Post** (`video.publish`)
  - **Upload to inbox** (`video.upload`): a draft the creator finishes *in the TikTok app*. With the native app shielded, that means a Creator Window.
- **Audit:** unaudited clients post **SELF_ONLY** only, for ≤ 5 creators per 24 h, and the accounts must be private. **For the owner's real public posting, TikTok via the API is useless until the audit passes.** The audit reviews the posting UX, and a demo video is reportedly required.
- **Mandatory UX:** fresh `creator_info`; show the nickname; privacy picker with no default; interaction toggles start off and are greyed out per `creator_info`; max duration from `creator_info`; commercial disclosure; policy declaration; user-initiated posting only. Encoded in `TikTokPlanner.validateDirectPost` and `TikTokComposerAttestation`.
- **Media:**
  - **Video** by FILE_UPLOAD chunks straight from the device (5–64 MB chunks, last ≤ 128 MB, ≤ 1000 chunks; implemented as `TikTokChunkPlan`). No hosting needed.
  - **Photos are PULL_FROM_URL only**, from a **verified domain**, so they need hosting.
- **Limits:** about 15 posts per creator per day; 6 init calls per minute [REPORTED].
- **No comment-reply or DM API** for creators was found [DOC\* absence].

### 5.3 `PublishingPlan` PoC (implemented, no network)

`Publishing/` contains:
- `InstagramPlanner`, `TikTokPlanner`: build the exact request sequence with `{placeholders}`.
- `MediaAsset` validation with on-device fixes: convert to JPEG, transcode, crop, trim, compress.
- `TikTokChunkPlan`.
- `RollingQuota` / `PublishLedger`: rolling-window accounting that adopts server-reported usage conservatively.
- `serverNeeds` on every plan, so the UI and docs can say what a backend would have to do.

Tests (17) assert:
- request shapes
- every constraint
- TikTok's UX rules
- chunk tiling
- quota maths
- that plans never contain tokens or on-device ids

### 5.4 The minimal backend this would need (not built; owner decision)

| Need | Why | Minimal design |
|---|---|---|
| `tokenExchange` | Instagram's code → token exchange uses the app secret. TikTok's token endpoint takes `client_secret` [DOC\*] | One stateless HTTPS function. It holds the app secrets as environment variables, exchanges the code, returns the token to the device and **stores nothing**. Login runs in `ASWebAuthenticationSession`; tokens live in the device Keychain (App Review 5.1.1(v): "may not store … tokens … off of the device") |
| `tokenRefresh` | TikTok refresh also needs `client_secret`. Instagram long-lived tokens refresh with the token alone [DOC\*, THEORETICAL for IG] | Same function |
| `publicMediaURL` | Instagram images are fetched by Meta from a public URL | A pre-signed PUT to object storage, with a random unguessable key, deleted right after `media_publish` plus a 1-hour lifecycle rule. **Only photos**: videos go device → Meta directly |
| `verifiedDomainMedia` | TikTok photo posts pull from a domain verified in the developer portal | Same bucket, behind our own verified domain |

**Consequences**:
- App Privacy changes from "Data Not Collected" to at least "User Content – Photos", transiently.
- A privacy policy update.
- A domain (about $10/yr) and a registered business for Meta Business Verification.
- Free tiers of the usual serverless and object-storage providers would cover one creator [THEORETICAL]. Nothing was bought or signed up for.

**A video-only MVP needs only `tokenExchange`/`tokenRefresh`** [THEORETICAL]. That's the smallest server footprint that still delivers Reels and TikTok video.

## 6. Web vs API vs hybrid

| | Web (this PoC) | Official API | Hybrid (recommended) |
|---|---|---|---|
| Feed exposure while publishing | Low after the guards. Some in-page residue (§4.3) | **None** | None for publishing; low for DMs/comments |
| Instagram photo / carousel / Reel | Likely (desktop mode), device-unproven | Yes (professional account) | API |
| Instagram Stories | Unlikely | Yes (account-type caveat) | API |
| TikTok video | Likely (desktop mode), unproven | Private-only until audit; then yes | API after audit; web or Creator Window before |
| DMs (personal inbox) | Instagram likely; TikTok unknown | **No** | Web (Instagram); Creator Window (TikTok) |
| Comments | Likely | Instagram yes (`manage_comments`); TikTok no | Instagram via API or web; TikTok via web Studio |
| Account requirement | Any | Instagram: professional; TikTok: any | — |
| Server | None | Token exchange + photo hosting | Same as API |
| Third-party approval | None (that's the problem: 5.2.2 "authorization upon request") | Meta App Review + BV; TikTok audit | Both, but the web part is smaller and removable |
| ToS / legal | Uninsurable ("modify" clause, 5.2.2) | Compliant by construction | The risk is confined to an optional DM/comment view |
| Login risk | Checkpoints, flags | OAuth on the official page (ASWebAuthenticationSession) | Same split |
| Maintenance | High (weekly drift) | Low (versioned) | Medium |
| Background upload | No | Yes (`URLSession` background) | Yes for publishing |
| Time to first value | Tonight (device script) | Days for the owner's own account (Standard Access; TikTok private only); weeks to months for the public | Staged |

**Recommendation.**
- Build toward the **hybrid**.
- Keep this web PoC as the **fastest way to learn** and the only DM path.
- Put publishing on the official APIs, because only that fully meets "publish without exposure". It is also the only part Apple and Meta can't object to.
- **Don't** spend legal money on web publishing. Spend it, if at all, on the narrower question: "a restricted web view for Instagram DMs and comments, with redirects and no ad changes".

## 7. Platform terms and App Store: risk register

| # | Risk | Path | Likelihood | Impact | Precedent / mitigation |
|---|---|---|---|---|---|
| T1 | **Apple 5.2.2**: no third-party authorization for displaying Instagram or TikTok in our web view | Web | Medium | High: can hit the whole app | SocialLite, Awhile and Friendly are live; OG App removed (private API). Ship the web view as a remote-switchable add-on. API path: authorization exists (approved app) |
| T2 | **Instagram ToU** "can't modify… or create derivative works" applied to CSS hiding | Web | Unknown | Medium | Drop CSS and keep redirects plus the chain guard; never hide ads (SocialLite does) |
| T3 | **Meta / TikTok cease-and-desist or account action** | Web | Low while small; rises with marketing | High | Unfollow Everything 2021 C&D; OG App bans. No platform names in the app name or keywords; nominative use only |
| T4 | **Meta Platform Terms / Developer Policies** | API | Low | Medium | Compliant use; must honour data-deletion callbacks, privacy policy, BV |
| T5 | **TikTok Developer Terms + Content Sharing Guidelines**: UX non-compliance fails the audit | API | Medium (first audit) | Medium: blocks public posting | `TikTokPlanner` encodes the rules; record a demo |
| T6 | **Apple 4.2 / 4.2.2** minimum functionality | Both | Low | Medium | One feature of a full app |
| T7 | **Apple 5.1.1(v)** token handling and revoke | Both | Low | High | Web: delete the data store. API: Keychain only, server stores nothing, in-app disconnect |
| T8 | **Apple 2.5.2** downloaded code | Web | Low | Medium | Remote rules are data only, signed |
| T9 | **Apple 5.2.1** trademarks | Both | Low | Medium | Plain-text names, no logos |
| T10 | **Apple 5.2.3** (audio/video download) | — | n/a | — | We never download media |
| T11 | **Privacy label drift** (server hosts photos) | API | Certain if built | Medium | Update the label and policy; transient storage only |
| T12 | **User account flags** (checkpoints, suspension) | Web | Medium | Medium for the user, high for reputation | Pre-login warning; no automation; SocialLite reviews show it happens |
| T13 | **Screen Time conflict** (S-1) | Web | Unknown | High for design | Options (a)/(b) in RESEARCH §7 |
| T14 | **Business Verification delays** | API | Medium | Schedule | Start early; Standard Access for the owner meanwhile |

## 8. Roadmap with gates

| Phase | What | Gate to pass before the next phase | Cost |
|---|---|---|---|
| **0. Tonight** | §9 script on the owner's iPhone | G-0: Instagram login + DM reply work; L-15…L-19 hold; S-1 answered | 20 min |
| **1. Device matrix** | Full DEVICE_TESTS (A, P, U, M/C, L, Q, S, F) over 7 days | DEVICE_TESTS §0 G1–G8 | Owner time |
| **2. API spike (owner's own accounts)** | Meta app in dev mode + Standard Access on the owner's Creator account. TikTok sandbox, private posts. Implement the network layer for `PublishingPlan` for **video only** (no hosting) + a stateless token function | A Reel and a private TikTok published from a native composer; owner accepts a backend (DECISIONS) | Free tiers; no spend authorised yet |
| **3. Legal** | Counsel on: (a) restricted web view for Instagram DMs/comments, redirect-only vs CSS; (b) API terms; (c) disclosure text | Written opinion; owner accepts the residual risk | Legal fee (owner decision) |
| **4. Platform approvals** | Meta Business Verification + App Review (`content_publish`, optionally `manage_comments`). TikTok audit with the composer demo | Advanced Access granted; TikTok audited | Weeks |
| **5. Apple** | TestFlight external → App Review. Review Notes: official APIs for publishing; optional web view for messages; no credentials; revoke controls | Approved; kill switch for the web view tested | — |
| **6. Live** | Signed remote rules; weekly manual canary; quota UI | — | 0.5–1 day/week |

Exit at any gate to the fallback: **Creator Windows** (timed native unlock) for whatever didn't pass.

## 9. What the owner can test tonight (≤ 20 min, once the Mac is available)

Prep, not counted: `brew install xcodegen`, then `cd poc/creator-browser && xcodegen generate`, open the project, set your team and bundle id, and run on the iPhone (README "Build on a Mac"). Optionally run `swift test` in `CreatorBrowserKit` first: 77 tests should pass. Use your own accounts. Keep the debug screen open (tap the category chip). Record no DM content.

| # | Min | Do | Look for |
|---|---|---|---|
| 1 | 3 | Home → Restrictions **creator** → Instagram (Safari-like mobile) → log in with password | Lands on the inbox? Any checkpoint or 2FA? (A-1/A-3) **Stop if login fails in both modes** |
| 2 | 2 | Open a DM thread, reply "test" | Sent? (M-1) |
| 3 | 2 | In a thread, open a shared reel → swipe up for the next one | Banner "Moving from post to post is turned off", rule `chain.cap`, the view goes back (L-15) |
| 4 | 2 | Activity → open a post → tap a "More posts" tile, then the author's name → one of their posts | Both refused (`chain.cap`) (L-16, L-17) |
| 5 | 3 | Tap **Create**. If it lands on a "create" profile, switch to Desktop (content mode), reopen, Create → Post → pick a photo. Don't share | Where is the real composer? Does the picker open? (P-7, P-1) Send the path |
| 6 | 2 | Close → Restrictions **publishOnly** → Instagram | Opens on the composer; Inbox and Activity shortcuts gone; links into the inbox redirect (Q-1) |
| 7 | 4 | TikTok (desktop mode by default) → log in by email/phone → Studio upload → pick the 15-s video → **Only me** → stop before Post (or post and delete) → Studio → Posts → your video → next-video arrow | Upload page works? `.mov` accepted? (U-8, U-2). Next video refused (L-19) |
| 8 | 2 | Shield lab → shield instagram.com (S-1) → reopen the Instagram browser | Does our own shield block our own view? **The architecture question** |

Afterwards: Home → "Sign out and delete website data" for both platforms. Send back:
- a pass/fail per step
- the composer path from step 5
- a screen recording of steps 3, 4 and 7

**Reading it:**
- Steps 1–4 pass → the hybrid's DM/comment web view is viable. Proceed to phase 2 (API spike), not legal yet.
- Step 3 or 4 leaks → send the rule ids; the chain guard needs a tweak, not a redesign.
- Step 8 blocks our view → the web part needs RESEARCH §7 option (b).

## 10. Sources

Apple and WebKit:
- [App Review Guidelines](https://developer.apple.com/app-store/review/guidelines/) (5.2.2, 5.2.1, 5.2.3, 5.1.1(v), 4.2, 2.5.2, 2.5.6)
- [WebKit ITP 2.1](https://webkit.org/blog/8613/intelligent-tracking-prevention-2-1/)
- Apple forums [805375](https://developer.apple.com/forums/thread/805375), [774380](https://developer.apple.com/forums/thread/774380), [750904](https://developer.apple.com/forums/thread/750904), [657506](https://developer.apple.com/forums/thread/657506), [134224](https://developer.apple.com/forums/thread/134224)
- [Okta: mobile SSO](https://developer.okta.com/blog/2022/01/13/mobile-sso)

Meta (search extracts):
- [Content Publishing](https://developers.facebook.com/docs/instagram-platform/content-publishing/)
- [IG User Media](https://developers.facebook.com/docs/instagram-platform/instagram-graph-api/reference/ig-user/media)
- [Resumable uploads](https://developers.facebook.com/documentation/instagram-platform/content-publishing/resumable-uploads)
- [App Review for Instagram API](https://developers.facebook.com/docs/instagram-platform/app-review)
- [Access Verification](https://developers.facebook.com/docs/development/release/access-verification/)
- [Stories publishing (2023)](https://developers.facebook.com/blog/post/2023/05/16/introducing-stories-publishing-to-the-content-publishing-api-on-instagram/)
- [Business Verification delay thread](https://communityforums.atmeta.com/questions-and-discussions-26/business-verification-in-review-since-oct-1-2026-22-business-days-blocking-advanced-access-for-an-instagram-publishing-app-181550)

TikTok (search extracts):
- [Content Sharing Guidelines](https://developers.tiktok.com/docs/en/content-sharing-guidelines)
- [Photo post reference](https://developers.tiktok.com/docs/en/content-posting-api-reference-photo-post)
- [Direct post reference](https://developers.tiktok.com/docs/en/content-posting-api-reference-direct-post)
- [Media transfer guide](https://developers.tiktok.com/docs/en/content-posting-api-media-transfer-guide)

Third-party API guides (REPORTED):
- [dev.to limits 2026](https://dev.to/dominic_frei_73028ac46c47/social-media-api-posting-limits-in-2026-every-platform-1okf)
- [lots.social](https://blog.lots.social/instagram-api-publishing-limits-and-requirements)
- [noobclaw](https://noobclaw.com/blog/instagram-publishing-limit-100-or-50-2026/)
- [outstand](https://www.outstand.so/blog/instagram-graph-api)
- [invisibleapi](https://invisibleapi.ai/blog/post-to-instagram-api/)
- [postzen IG](https://www.postzen.dev/blog/instagram-api-integration-guide)
- [postzen TikTok](https://www.postzen.dev/blog/tiktok-api)
- [skedcast](https://skedcast.com/resources/guides/tiktok-content-posting-api)
- [postpeer](https://www.postpeer.dev/blog/best-tiktok-posting-api)
- [zernio](https://zernio.com/blog/tiktok-posting-api)
- [socialync](https://www.socialync.io/tools/video-specs/tiktok)
- [dev.to TikTok photos](https://dev.to/alex97po/tiktok-content-publishing-api-videos-photo-carousels-the-async-publishing-dance-12g3)

Competitors (REPORTED):
- [SocialLite App Store](https://apps.apple.com/us/app/sociallite-block-reels-shorts/id6757661674)
- [Awhile App Store](https://apps.apple.com/us/app/id6763551826)
- [Friendly App Store](https://apps.apple.com/us/app/id400169658)
- [IGPlus versions](https://addons.mozilla.org/cs/firefox/addon/igplus-extension/versions)
- habitdoom SocialLite review (competitor-run; via COMPETITORS §3.1, unreachable today)

Web publishing guides (REPORTED):
- [Sked](https://skedsocial.com/blog/how-to-post-videos-on-instagram-from-pc-mac)
- [Kapwing](https://www.kapwing.com/resources/how-to-post-a-long-video-on-instagram-feed-live-igtv/)
- [stackinfluence](https://stackinfluence.com/blog/how-to-post-on-instagram-from-desktop-in-2026)
- [Agorapulse](https://www.agorapulse.com/blog/instagram-stories/publish-instagram-stories-from-the-desktop/)
- [Hootsuite](https://blog.hootsuite.com/how-to-post-on-instagram/)
- [Postminion](https://postminion.com/blog/tiktok-video-length-and-size-limits)
- [mundobytes](https://mundobytes.com/en/How-to-upload-large-videos-to-TikTok-from-your-browser-and-optimize-them/)

Legal precedent (REPORTED):
- [Engadget](https://www.engadget.com/social-media/researchers-unfollow-everything-lawsuit-against-meta-gets-dismissed-133051131.html)
- [Knight Institute](https://knightcolumbia.org/content/federal-judge-says-challenge-in-zuckerman-v-meta-cannot-go-forward-yet)
- OG App: RESEARCH §1

**Not accessed:** instagram.com, tiktok.com and their help centres (robots.txt; hard rule). developers.facebook.com and developers.tiktok.com (proxy-refused; robots.txt unreadable, so search extracts only). habitdoom.com and sociallite.app (not reachable from this session).
