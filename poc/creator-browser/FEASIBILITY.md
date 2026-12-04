# Creator Browser: technical feasibility before legal spend

*4 Dec 2026. Preliminary. No login, no account, no credentials, no automation of actions, no private APIs, no reading of the sites' JavaScript. Read with RESEARCH.md, LEGAL_RISK.md and DEVICE_TESTS.md.*

**Evidence labels**
- **[DOC]**: a primary source read today.
- **[DOC\*]**: a primary source seen only as a search-engine extract.
- **[OBS]**: observed today on a logged-out public page (status code, redirect, server-rendered metadata).
- **[REPORTED]**: a secondary source (guide, press, bug tracker).
- **[INFERRED]**: my reasoning from the above. Not evidence.

## 0. Bottom line

**Promising enough to justify device testing first. Not yet enough to justify paying for legal advice.** Spend 30 minutes on the device script in §6 before paying a lawyer. A few of its answers could make the legal question moot for one platform.

| | Verdict |
|---|---|
| **Instagram DMs** | **Likely.** The strongest workflow. The inbox route exists and is login-gated. The web DM inbox has been public since 2020. |
| **Instagram photo, carousel and Reel publishing** | **Likely in desktop mode, unknown in mobile mode.** The desktop web composer is widely reported. The mobile-web composer path the PoC assumes (`/create/select/`) is **contradicted**: logged out, Instagram serves it as the profile of a user called "create". |
| **Instagram Stories** | **Unlikely.** Desktop is reported as not supported. Mobile web had photo-only Stories in 2017, with no current source. Treat Stories as "use the native app in a timed unlock". |
| **Instagram comments, notifications, own profile** | **Likely**, but these are the leakiest surfaces (§4) |
| **TikTok publishing** | **Mobile-mode web: not supported** [OBS]: the upload page hands off to the TikTok Studio app. **Desktop mode: likely**, through TikTok Studio, with the "unsupported browser" banner reported for Safari. |
| **TikTok DMs** | **Mobile-mode web: not supported** [OBS]: `/messages` redirects to For You. **Desktop mode: unknown.** The route exists and is login-gated, but the web DM inbox is reported as account-dependent. |
| **TikTok comments and notifications** | **Unknown.** Studio comment management is reported. Notifications are a panel in the feed layout. |
| **Feed containment overall** | **URL allowlisting alone is not enough** on either platform. Single-item viewers can advance to the *next* single item without leaving an allowed URL pattern (§4). This needs a policy change, not just more rules. |

**Recommendation.** Proceed to the device script.
- **Instagram only:** if Instagram DMs and either photo or Reel publishing pass in either mode, and the feed leaks can be closed (§4), proceed to legal review for Instagram only.
- **TikTok:** treat it as desktop-mode-only and second priority. If TikTok Studio upload fails in desktop mode, keep TikTok as a Creator Window (timed native unlock) and don't spend legal money on it.

## 1. What could and could not be checked today

- **Help centres were not readable.** `help.instagram.com` and the TikTok help centre return 200, but render entirely client-side. They load from CDN hosts this session cannot reach (`static.xx.fbcdn.net`, `static.cdninstagram.com`, `lf16-tiktok-web.tiktokcdn-us.com`, all refused by the proxy).
  - `support.tiktok.com/en/...` now 302-redirects to `www.tiktok.com/support/faq_detail?id=…`, which is equally client-rendered.
  - Documentation claims below are therefore **[DOC\*] or [REPORTED] at best**. To read the help centres directly, allow those CDN hosts or read them on a phone.
- **Public pages:** the same CDN block means no page JavaScript ran. Screenshots are blank and are not committed. The useful evidence is server-side: status codes, redirect chains and server-rendered metadata (route names, App Links meta tags). Server routing is by user agent (UA), so this carries over to WKWebView, with one caveat. WKWebView's default UA lacks Safari's `Version/… Safari/…` tokens, so the PoC's "Safari-like mobile" mode matters.
- **robots.txt.** I checked these files *after* the probes, which was a mistake:
  - **Instagram:** `User-agent: * / Disallow: /`
  - **TikTok:** disallows `anthropic-ai`, `ClaudeBot`, `Claude-User` and others for `/`
  - I made about 60 requests in total, each a single HTML document fetch with a plain browser UA, with 1–2 s spacing. That ran to about 25 to www.instagram.com, about 20 to www.tiktok.com and about 15 to the help centres, plus a few Playwright loads that fetched no subresources.
  - **No further loads were made once I had read the robots.txt files. Don't repeat this kind of probing from automation.** The device tests in §6 are a person using their own account, which is not crawling.
- **Instagram rate limiting:** Instagram began answering 429 from the 2nd request on. `/accounts/login/` was 429 every time, so it was not retried. The desktop-UA Instagram results came back as `PolarisErrorRoute` pages and are **unreliable**. Treat Instagram desktop observations as inconclusive except for the login redirects.

## 2. Observations (logged out, 4 Dec 2026) [OBS]

UAs: iOS 18 Safari (iPhone) and macOS Safari (desktop) via curl. The TikTok Studio check was repeated in Chromium with Playwright `iPhone 15` and `Pixel 7` emulation. Chromium ≠ WebKit, but this is a server-side redirect.

**Instagram**

| Path | iPhone UA | Desktop UA | Meaning |
|---|---|---|---|
| `/` | 200, server route `PolarisHomeRoute`, `al:ios:url=instagram://mainfeed` | 200, error route (rate-limited) | Home |
| `/direct/inbox/` | 302 → `/accounts/login/?next=…` | same | Real, login-gated route ✔ |
| `/accounts/activity/` | 302 → login `?next=` | same | Real, login-gated route ✔ (mobile notifications page) |
| `/create/select/` | 200, **profile of user "create"** (`PolarisProfilePostsLoggedOutMobileTabRoute`, `al:ios:url=instagram://user?username=create`) | 302 → login `&is_from_rle`, as profiles do | **No evidence of a composer route.** The PoC's Create shortcut probably lands on a non-existent profile. |
| `/reels/` | 200, `PolarisLoggedOutMobileWWWReelsRoute` | (unreliable) | **A Reels feed exists on mobile web even logged out.** The redirect rule is right. |
| `/explore/` | 200, `PolarisLoggedOutPopularSearchHomeRoute` | (unreliable) | Content surface. The redirect rule is right. |
| `/stories/<user>/` | 200, `PolarisStoriesMediaRoute` | (unreliable) | Story viewer route |
| `/<user>/` | 302 → login `&is_from_rle` | same | Logged-out profile wall |
| `/p/<nonexistent>/`, `/reel/<nonexistent>/` | 200, error route | — | Inconclusive (no public post id loaded) |
| `/accounts/login/` | 429 | 429 | Not retried |

- **No `apple-itunes-app` smart-banner meta tag** was served.
- Mobile pages carry Facebook **App Links** meta (`al:ios:url`, `al:ios:app_store_id=389801252`), which the in-page "Open app" UI uses. The PoC already blocks `instagram://` (`scheme.app`).

**TikTok**

| Path | iPhone UA | Desktop UA | Meaning |
|---|---|---|---|
| `/`, `/foryou` | 200 (same page id) | 200 | For You. robots.txt *allows* `/foryou` for crawlers. |
| `/explore` | **302 → `/foryou`** | 200 | Mobile has no Explore page |
| `/@tiktok` | 200; embeds an app-handoff "linker strategy" (`snssdk1233://` schemes, `snssdk1233.onelink.me` fallback) | 200 | The profile is public. The handoff is blocked by `scheme.app` / `host.other`. |
| `/tiktokstudio/upload` | **302 → `tiktokstudio.onelink.me/…`** (app-install / deep link). Same in Chromium iPhone 15 and Pixel 7 emulation. | 200, title "TikTok Studio" | **No mobile-web upload.** Desktop mode is required. |
| `/upload` | 302 → `/login?redirect_url=…/upload` | same | Legacy path, login-gated |
| `/messages` | **302 → `/foryou`** | 302 → `/login?redirect_url=…/messages` | **No mobile-web DMs.** A desktop route exists. |
| `/login` | 200 | 200 | — |

- The login page's server-rendered strings include upload errors: "Unsupported file. Use MP4 or WebM instead." and "File is over the {size}GB limit". The web uploader accepts **MP4/WebM**, so an iPhone `.mov` (HEVC) may be rejected or need a conversion. Test U-2.
- **No `apple-itunes-app` meta tag.**

**What follows for the PoC** (already applied in `DefaultRules.json` 2026.12.04-2):
- TikTok now starts in **Desktop (content mode)** (`defaultUserAgentMode`).
- Evidence is attached to the rules. `/create/select/` and mobile `/messages` and `/tiktokstudio/upload` carry `[CONTRA]` entries.
- **Nothing is marked `verified`.** That flag is reserved for a logged-in device test.

## 3. Workflow × mode feasibility

Modes: **M** = mobile web (Safari-like UA), **D** = desktop content mode in WKWebView on the phone (Safari's "Request Desktop Website").

The D layout on a 390-pt-wide screen is a scaled 980-px page. It is usable but small. Test U-10 covers whether dialogs fit.

### Instagram

| Workflow | M | D | Evidence | Settled by |
|---|---|---|---|---|
| Photo / carousel post | **Unknown** | **Likely** | D: desktop "Create → Post → Select from computer" since Oct 2021, carousels of up to 10–20 items [REPORTED: Hootsuite 2021; 2026 guides]. M: historic `/create/style/` and `/create/details/` composer [REPORTED 2017–2021]; `/create/select/` is a profile today [OBS, CONTRA]. | P-1, P-3, P-7 in both modes |
| Reel / video | **Unknown** | **Likely** | Since 2022, feed videos post as Reels; a desktop trim/cover step is reported [REPORTED]. "Some features, including Reels, aren't available to every account" [REPORTED]. | P-2 |
| Story | **Unknown → unlikely** | **Not supported** | Help Centre reportedly: sharing to your story "isn't available on computers" [DOC\* via secondary]. Mobile-web photo stories existed in Nov 2017 [REPORTED, TechCrunch]. No current source. | P-4 |
| Reply to DMs | **Likely** | **Likely** | `/direct/inbox/` is a login-gated route [OBS]. Web DMs since 2020 [REPORTED]. Video calls and some features are app-only [REPORTED]. End-to-end encrypted chats may need a PIN or restore [INFERRED]. | M-1…M-4 |
| Reply to comments | **Likely** | **Likely** | Commenting from post pages is long-standing on the web [REPORTED]. | C-1 |
| Own profile, edit/delete posts | **Likely** | **Likely** | Profiles render on the web [OBS, logged-out wall aside]. Edit/delete from the post "…" menu is reported on desktop [REPORTED]. | P-5 |
| Insights | **Unknown** | **Unknown** | No source that the web shows insights for personal or creator accounts [INFERRED: likely app or Meta Business Suite only] | Out of scope; note on device |
| Notifications | **Likely** (`/accounts/activity/`, a login-gated route [OBS]) | **Likely** (a side-nav panel [REPORTED]) | | C-2 |

### TikTok

| Workflow | M | D | Evidence | Settled by |
|---|---|---|---|---|
| Video post | **Not supported** [OBS: handoff to the app] | **Likely** | TikTok Studio web upload [REPORTED: guides, newsroom]. MP4/WebM [OBS strings]; ≤ 10 GB / 30 min [REPORTED, unconfirmed]. "Unsupported browser" banner on Safari, upload still works [REPORTED: WebKit bug 290372]. | U-8, U-10, U-2 |
| Photo / carousel post | Not supported | **Unknown** | No source found for photo posts in web Studio | U-8 variant |
| Story | Not supported | **Unlikely** [INFERRED: Stories are an app camera feature] | — | Quick look in U-8 |
| Reply to DMs | **Not supported** [OBS: → /foryou] | **Unknown** | The route exists, login-gated [OBS]. Web DMs are reported as available to "some accounts" [REPORTED, conflicting]. | U-11 |
| Reply to comments | Unknown | **Likely-ish** | Studio comment management [REPORTED]; exact path unverified | U-11, C-3 |
| Manage own posts | — | **Likely** | Studio content list [REPORTED] | U-11 |
| Notifications | Unknown | **Unknown** | On desktop it is reportedly a panel opened from the main nav, which sits on feed pages [INFERRED] | Add to U-11 |

## 4. Feed-leak surfaces per workflow, and whether URL allowlisting contains them

| Workflow | Surface it passes through | URL change? | Allowlist enough? |
|---|---|---|---|
| IG DMs | Shared reel or post in a thread → `/reel/<id>` or `/p/<id>` viewer | Yes | **Partly.** Opening is fine. Swiping on a reel may move to `/reels/<id>`, which is caught. **If it moves to another `/reel/<id2>` it is not caught.** |
| IG DMs | "Suggested" accounts in the inbox or new-message sheet; notes/story tray at the top of the inbox | Only on tap | Story tray → `/stories/` is caught on tap. The **tray itself is visible** (content, not a feed). Hide rule `ig.story.rings` is a guess. |
| IG comments | `/p/<id>` page: "More posts from <user>" grid under the post | Grid taps → other `/p/` | **No.** Each tap is an allowed `/p/`. It is bounded by one user's grid, but chainable to other users via profile links. |
| IG notifications | Items linking to reels, suggested accounts, "posts you might like" | Yes | Explore and `/reels/` are caught; **`/reel/<id>` and profiles are not**. |
| IG publishing | Success screen → "View post", or a redirect to `/` after sharing | Yes | `/` → inbox redirect is fine (L-3) |
| IG own profile | The profile page shows "Suggested for you" carousels and highlight rings | In-page | **No.** These are in-page modules that need hide selectors (unverified). |
| TikTok Studio | Studio is a separate app shell; leak risk looks low [INFERRED]. "Back to TikTok" goes to `/` → redirect. | Yes | Probably |
| TikTok own video | `/@me/video/<id>` (desktop) opens a viewer with up/down "next video" arrows and recommendations | **Next video = another `/@x/video/<id>`** | **No.** Every step stays inside the allowed pattern. |
| TikTok profile | Other users' profiles → their videos → the next-video chain | Yes | **No**, same as above |

**Conclusion:**
- Path rules contain the *named* feeds (`/`, `/reels/`, `/explore/`, `/foryou`, `/stories/`). They do not contain **chained single items**. The fix belongs in `RoutePolicy`, with three options:
  - **(a)** allow a `singleItem` only when the previous route was not a `singleItem`, or when it is one of your own items. Otherwise redirect.
  - **(b)** cap consecutive `singleItem` navigations (e.g. 3) per session minute.
  - **(c)** for TikTok, redirect `/@*/video/*` unless the username matches your own. This needs knowing the logged-in username, which the PoC deliberately doesn't read.
- (a) and (b) need only the route history the PoC already logs. **Not implemented yet.** Decide after L-1, L-2 and L-11 show how bad it is.

## 5. Only settleable on a logged-in device

1. Whether Instagram mobile web still has a composer at all, and at what path. Does the Create button exist? Does it open a file picker?
2. Whether Instagram Reels and carousels post from the web for *this* account (some features are gated per account).
3. Whether any Story path exists on Instagram mobile web.
4. TikTok Studio upload in desktop content mode inside WKWebView: banner, file picker, `.mov` acceptance, publish.
5. TikTok desktop `/messages`: present for this account? Can you reply?
6. The real leak behaviour of single-item viewers (§4), and of notification items.
7. Login friction in WKWebView: checkpoints, 2FA (RESEARCH §4).
8. The Screen Time interaction (DEVICE_TESTS §S). This is architecture-critical but independent of the platforms.

## 6. Owner device script (30 minutes, in order)

**Setup (2 min).** Debug build of the PoC on your iPhone, on Wi-Fi. Use your own accounts only. Prepare in Photos:
- 1 photo
- a 15-second video (a normal iPhone recording)
- the same video exported as MP4 (if you can)

Keep the **Debug screen** handy: after each step, note the category, rule id and path. **Don't record anything from DMs.** Publish test posts as private where possible (TikTok "Only me"). Delete Instagram test posts afterwards.

| # | Min | Do | Record | Stop/skip rule |
|---|---|---|---|---|
| 1 | 3 | Instagram, **Safari-like mobile**: log in on the page | Landed where? Any checkpoint or 2FA screen? Path classified `auth`? (A-1, A-3) | If login is impossible in both modes, **stop: Instagram is NO-GO** |
| 2 | 3 | Inbox: open a thread, reply "test", send the photo, go back | Works? Any encryption PIN prompt? Debug shows `inbox`? (M-1, M-2, M-3) | — |
| 3 | 4 | Tap the **Create** shortcut. If it shows a "create" profile or a 404, go back and look for a **+** button in Instagram's own page UI. Note the path it opens. Post the photo with caption "test". | Path of the real composer (send it to me) and whether posting works (P-7, P-1) | If no composer in mobile mode → step 4 |
| 4 | 4 | Home → switch Instagram to **Desktop (content mode)** → reopen. Create → Post → select the photo → Share. | Does the dialog fit the screen? Does it publish? (P-1 D) | — |
| 5 | 3 | In whichever mode worked: post the 15-second video | Published as a Reel? Trim/cover offered? Upload time? (P-2) | — |
| 6 | 2 | Look for any way to add a **Story** (profile picture "+", camera icon) in both modes | Exists? Photo only? (P-4) | 2 min max |
| 7 | 3 | Open your test post: reply to a comment (ask a friend to comment first, or comment yourself). Scroll below the post for 30 s. Then delete the test posts. | Reply works (C-1)? "More posts" grid: endless? (L-1). Delete works (P-5)? | — |
| 8 | 2 | Open Activity / notifications. Tap one reel item and try to swipe up. | Is the swipe caught? Which rule? (C-2, L-4, L-2) | — |
| 9 | 4 | TikTok (now defaults to **Desktop (content mode)**): log in with email/phone and password (**not** Google, Apple or Facebook). It should land on Studio upload. Upload the 15-second `.mov`. If it is rejected, use the MP4. Set **Only me**, then Post. | Banner text? Picker works? `.mov` accepted? Published? (A-10, U-8, U-2, U-10) | If the upload page won't work, try **Desktop (custom UA)** once (U-9). If that fails too, **TikTok publishing is NO-GO**. |
| 10 | 2 | TikTok shortcuts: **Messages**, then **Comments** | Do they exist? Can you reply? (U-11, C-3) | — |
| 11 | — | Spare minutes: TikTok Studio → Posts → open your video → press the down arrow or scroll | Does it chain into other people's videos? (L-11) | — |

**Afterwards.** Home → "Sign out and delete website data" for both platforms (A-11). Send back:
- the notes per step
- the composer path from step 3
- screen recordings of steps 7, 8 and 11 (no DM content)

**How to read the results:**
- Steps 1–5 pass in either mode → **Instagram is technically GO**. That justifies legal review for Instagram.
- Step 9 fails → TikTok stays a Creator Window. No legal spend on TikTok web.
- Steps 7, 8 or 11 show chained single items → implement §4 (a) before any beta. This does not change the legal question.

## 7. Sources

- Logged-out observations: this document §2. The raw notes are not committed; they were held in the session scratchpad.
- [Instagram robots.txt](https://www.instagram.com/robots.txt) and [TikTok robots.txt](https://www.tiktok.com/robots.txt), read 4 Dec 2026
- Instagram desktop publishing:
  - [Hootsuite (Oct 2021)](https://blog.hootsuite.com/social-media-updates/instagram/instagram-desktop-publishing/)
  - [TechCrunch (Jun 2021)](https://techcrunch.com/2021/06/24/instagram-post-from-desktop)
  - 2026 guides: [posteverywhere.ai](https://posteverywhere.ai/blog/how-to-post-to-instagram-from-desktop), [personaxpand (Stories, tested 14 Nov 2026)](https://personaxpand.com/blog/how-to-post-instagram-stories-from-a-computer)
- Instagram web DMs: [TechCrunch (Jan 2020)](https://techcrunch.com/2020/01/14/instagram-web-messaging/), [NapoleonCat 2026](https://napoleoncat.com/blog/instagram-dms/)
- Instagram mobile-web Stories (2017): [TechCrunch](https://techcrunch.com/2017/11/16/instagram-stories-mobile-web)
- TikTok Studio web upload:
  - [TikTok newsroom (May 2024)](https://newsroom.tiktok.com/helping-creators-bring-creativity-to-life-with-tiktok-studio?lang=en)
  - [Hollyland](https://store.hollyland.com/blogs/creator-hub/upload-on-tiktok)
  - [WebKit bug 290372](https://bugs.webkit.org/show_bug.cgi?id=290372)
  - [Mozilla bug 1933910](https://bugzilla.mozilla.org/show_bug.cgi?id=1933910)
- TikTok web DMs (conflicting): [TechBloat](https://www.techbloat.com/how-to-dm-on-tiktok-on-computer.html)
