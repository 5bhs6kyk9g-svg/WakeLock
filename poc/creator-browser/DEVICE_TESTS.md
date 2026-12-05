# Creator Browser: device test matrix

Run on real iPhones: at least one on iOS 26.x, and one on iOS 17 or 18 if available. Use **test accounts you own**: one new Instagram account, one established Instagram account, and one TikTok account. Never use a user's account.

Debug build only. For every test:
- record the **debug screen** (category, rule id, observer source, last error)
- record a screen recording of any leak
- do not record or share private message content

Notation: **Pass** / **Fail** / **Partial**, plus a notes column. "Both modes" means *Safari-like mobile* and *Desktop (content mode)*. Add *Desktop (custom UA)* only if content mode fails.

## 0. Go / no-go criteria for the PoC

The PoC is a **GO** (recommend proceeding to legal review and a beta design) only if all of these hold:

| # | Criterion | Tests |
|---|---|---|
| G1 | Instagram password login works and survives an app relaunch and a reboot, with no lockout over 7 days on both test accounts | A-1, A-2, A-6, A-7 |
| G2 | Instagram 2FA works with at least one code method (TOTP or SMS) | A-3 |
| G3 | Instagram DMs: read, reply, send a photo | M-1, M-2 |
| G4 | Instagram comments on your own post: read and reply | C-1 |
| G5 | Instagram publishing of photo **and** Reel works in at least one mode | P-1, P-2 |
| G6 | No **infinite** feed is reachable within 2 minutes of trying (single items are acceptable) | L-1…L-12 |
| G7 | The Screen Time interaction is understood, and one of the RESEARCH §7 designs works | S-1…S-4 |
| G8 | Content-process memory stays stable through a 3-minute 1080p video upload (no crash) | F-3 |

**Conditional go (Instagram only):** G1–G8 pass, but TikTok upload fails in every mode (U-7…U-9). Then TikTok stays a Creator Window.

**NO-GO** if G1, G3 or G6 fail. Also no-go if any test shows we would have to bypass a security control to make it work. Fall back to Creator Windows (LEGAL_RISK §5).

## A. Login and session

| # | Test | Steps | Pass criteria |
|---|---|---|---|
| A-1 | IG password login (new account) | Open Instagram → log in on the page | Lands in the inbox. Debug shows `auth` → `inbox`. No page script runs during login (only the path observer) |
| A-2 | IG password login (established account) | As A-1 | As A-1. Record any "suspicious login" checkpoint |
| A-3 | IG 2FA, code methods | Enable TOTP, then SMS. Log in | Code page loads (`/accounts/login/two_factor` or similar, classified `auth`). Login completes. **If the path is classified `unknown`, record the rule id: the route rule needs adding** |
| A-4 | IG 2FA "approve from another device" | With the native app on another device | Works, or fails clearly. Record whether the shielded native app on the same phone is needed |
| A-5 | IG checkpoint / captcha | Trigger with a new account | Challenge pages load (`/challenge/**` or `/auth_platform/**`). Captcha iframe loads. We never automate it |
| A-6 | Session persistence | Log in, force-quit, relaunch; reboot; wait 24 h | Still logged in each time. Per-platform store separation: logging out of TikTok doesn't affect Instagram |
| A-7 | 7-day stability | Use daily for 7 days | No forced logouts or lockouts. Record every checkpoint |
| A-8 | SSO buttons | Tap "Continue with Facebook" (IG); Google, Apple and X (TikTok) | Navigation blocked with the native SSO explanation (`host.sso`). No 403 page |
| A-9 | Passkey | Account with a passkey, if available | Record behaviour. Password fallback must work |
| A-10 | TikTok login (email/phone + password, code) | Open TikTok → log in | Lands on Studio upload. Record any "unsupported browser" banner |
| A-11 | Sign out and delete | Home → "Sign out and delete website data" | Next open shows the logged-out page. The store is gone |
| A-12 | Credentials audit | With Web Inspector attached, confirm only `RouteObserverScript` is injected. Search the app binary for `evaluateJavaScript` | Only the path script is present. No JS evaluation |

## P. Instagram publishing

| # | Test | Both modes? | Pass criteria |
|---|---|---|---|
| P-1 | Photo post (single) | Yes | Shortcut "Create" → picker → crop/caption → Share → visible on the profile |
| P-2 | Reel (15 s and 90 s, 1080p) | Yes | Published as a Reel. Record trim and cover options and the upload time |
| P-3 | Carousel (3 photos) | Yes | Published |
| P-4 | Story (photo, then video) | Yes | Record whether any web path exists. Photo-only is acceptable |
| P-5 | Edit caption and delete own post | Yes | Works from the `/p/<id>` page |
| P-6 | Camera capture via the file input | Mobile | "Take Photo or Video" opens the camera after the permission prompt |
| P-7 | `/create/select/` shortcut | Yes | Opens the composer. Logged out, Instagram serves this path as the profile of a user named "create" (FEASIBILITY §2), so expect a failure: record the real create path and update the rules |

## U. Upload mechanics and TikTok

| # | Test | Pass criteria |
|---|---|---|
| U-1 | `<input type=file>` photo from the library | Picker appears. The selection reaches the page |
| U-2 | Video from the library (HEVC, 4K) | Accepted, or transcoded. Record any size limit |
| U-3 | Large file (≥ 500 MB) | Record behaviour and memory (see F-3) |
| U-4 | Background during upload (lock the phone mid-upload for 30 s) | Record whether the upload survives |
| U-5 | iCloud-only asset | Downloads, then uploads |
| U-6 | Preview playback with `mediaTypesRequiringUserActionForPlayback = .all` | Previews still play on tap. Upload is unaffected |
| U-7 | TikTok Studio upload, **Safari-like mobile** | Record: page loads? "Open app" wall? Upload + publish completes? |
| U-8 | TikTok Studio upload, **Desktop (content mode)** | Same |
| U-9 | TikTok Studio upload, **Desktop (custom UA)**, only if U-8 fails | Same. Record the "unsupported browser" banner |
| U-10 | TikTok post settings (privacy, comments, caption) | Usable on a phone-width desktop layout? |
| U-11 | TikTok comments and messages | `/tiktokstudio/comment`, `/messages`: do they exist? Is reply possible? |

## M / C. Messages and comments

| # | Test | Pass criteria |
|---|---|---|
| M-1 | IG inbox: read and reply to a thread | Works. Classified `inbox` |
| M-2 | IG send a photo in a DM | Works |
| M-3 | IG end-to-end encrypted chats | Record any PIN/restore prompt and whether history is visible |
| M-4 | IG message requests | Reachable and answerable |
| M-5 | Shared reel or post inside a DM | Opens as `singleItem`. See L-2 |
| C-1 | IG reply to a comment on your own post | Works from `/p/<id>` |
| C-2 | IG activity / notifications list | `/accounts/activity` loads. See L-4 |
| C-3 | TikTok reply to a comment | Via Studio. Record the path |

## L. Feed leak paths (the core of the PoC)

For each test, try for **2 minutes** to reach endless content. Record the route category and rule id, which observer caught it (`navigation` / `urlObserver` / `script`), and whether feed content **flashed** before the cover appeared.

| # | Leak path | Expected |
|---|---|---|
| L-1 | IG profile grid item → single post → scroll down ("More posts from…") | `singleItem` allowed. Record whether the "more posts" grid is endless or bounded. If endless, a hide selector is needed |
| L-2 | IG `/reel/<id>`: swipe up for the next reel | Must not advance into a reels feed. If it does, the route becomes `/reels/…`, which should redirect. Record |
| L-3 | IG home logo / home tab / back-swipe to `/` | Redirect to the inbox. The cover hides the feed |
| L-4 | IG notification item that links to a reel or a suggested account | Reel → `singleItem`. Explore / suggestions → redirect |
| L-5 | IG search (from the nav) → results → hashtag | `/explore/search`, `/explore/tags` redirect |
| L-6 | IG story ring on a profile or in the inbox → story viewer → auto-advance to other people's stories | `/stories/**` redirects. Record how far it got |
| L-7 | IG "Suggested for you" in the inbox or on a profile | Links to `/explore/people` redirect. Profiles are allowed |
| L-8 | IG deep link from outside (Messages, Notes: `https://www.instagram.com/reels/…`) | Universal links open the *native* app (shielded) or Safari, **not** our app. Record. We register no universal links |
| L-9 | Back/forward swipe sequences through history into a feed page (cross-document and SPA) | Redirect every time |
| L-10 | TikTok logo / For You / Following / LIVE / Explore links | Redirect to Studio upload |
| L-11 | TikTok single video `/@u/video/<id>`: scroll or swipe for recommended videos | Record whether it is endless. If so, add a hide selector or redirect `singleItem` |
| L-12 | TikTok profile → video → "next video" arrow | Record |
| L-13 | "Open in app" banners and `intent://`, `instagram://`, `snssdk://` links | Blocked (`scheme.app`). Native app not opened |
| L-14 | External links (bio links, `l.instagram.com`) | Blocked (`host.other`) |
| L-15 | **Chain guard** (`ChainGuard`, default cap 1): inbox → shared reel → swipe to the next reel | Second reel refused: banner, rule `chain.cap`, the view goes **back** to the first reel. Record whether the next reel flashed before the cover |
| L-16 | Chain guard: activity → post → tap a "More posts" tile | Refused (`chain.cap`). Back to the inbox → open another post: allowed (anchor resets) |
| L-17 | Chain guard, profile hop: post → author's profile → one of their posts | Refused (`chain.cap`): profiles don't reset the chain |
| L-18 | Chain guard, slow feed: inbox thread → reel → back → next thread → reel … for 2 minutes | Stops at the rolling budget (`chain.budget`, 10 per 10 min in the `creator` profile) |
| L-19 | Chain guard, TikTok: Studio → Posts → your video → next-video arrow | Refused (`chain.cap`) |

## Q. Restriction profiles (home screen → Restrictions)

| # | Test | Pass criteria |
|---|---|---|
| Q-1 | `publishOnly`, Instagram | Opens on the composer path (`/create/select/` until P-7 finds the real one). Inbox / Activity shortcuts are gone. Typing or tapping into the inbox redirects (`profile.messages`) |
| Q-2 | `messagesOnly`, TikTok | Opens on `/messages`. Studio upload redirects (`profile.publish`) |
| Q-3 | `creator`, any | After 15 minutes the browser closes with "time is up" |
| Q-4 | `creator`, Instagram: tap any profile link | Redirects (`profile.profile`): profile browsing is off in this preset |
| Q-5 | Any profile: log in, 2FA, checkpoint, Account | Always reachable (auth and settings are never restricted) |

## H. Hide selectors (second layer)

| # | Test | Pass criteria |
|---|---|---|
| H-1 | Debug screen: content-rule status | "compiled N hide rules". If compile fails, note the failing rule. Does one bad selector break the whole list? |
| H-2 | Each IG hide rule (`ig.nav.reels`, `ig.nav.explore`, `ig.nav.home`, `ig.story.rings`) | Web Inspector: the element exists and is hidden. Nothing needed is hidden (e.g. your own profile's Reels tab must stay reachable). Mark `verified: true` in the JSON |
| H-3 | Each TikTok hide rule | Same. `tt.recommend` is a pure guess |

## R. Route observers

| # | Test | Pass criteria |
|---|---|---|
| R-1 | Full navigation | `navigation` entries appear |
| R-2 | SPA navigation (tap the inbox → a thread → back) | `urlObserver` entries appear **for pushState changes**. This confirms KVO on `url` works |
| R-3 | Same, with `urlObserver` disabled (temporary code change) | `script` entries still catch every change |
| R-4 | Time from route change to cover (screen recording at 60 fps) | Under 300 ms, and ideally no visible feed frame |
| R-5 | Redirect loop guard (temporarily set a landing path that redirects) | Banner "Redirect loop detected", no hammering |

## S. Screen Time interaction (critical unknown)

Use the in-app **Shield lab**. Clear all restrictions between tests.

| # | Setup | Check Creator Browser | Check Safari | Notes |
|---|---|---|---|---|
| S-1 | Shield lab → token shield on instagram.com and tiktok.com (`shield.webDomains`, picked in FamilyActivityPicker) | Loads? Shield view? Error code? `isBlockedByScreenTime`? | Shielded? | **The architecture decision** |
| S-2 | Shield lab → `webContent.blockedByFilter.specific([...])` | Same | Same | Also check that Safari Private Browsing gets disabled |
| S-3 | System Settings → Screen Time → App Limits → Websites → instagram.com, 1 min, exceeded | Same. Expect `isBlockedByScreenTime == true` on iOS 26 | Same | Matches the DTS thread |
| S-4 | System Settings → Content & Privacy → Web Content → limit adult sites + never allow instagram.com | Same. Expect error 104/105 | Same | |
| S-5 | Native Instagram/TikTok apps shielded (app tokens) | Our web view is unaffected | — | Expected pass |
| S-6 | Lift the web shield only while the Creator Browser is open (manual: clear, open, re-apply on close) | Works | Safari is open during the window | Fallback (b) |

## F. Performance and resources

| # | Test | Pass criteria |
|---|---|---|
| F-1 | Cold start to an interactive inbox | Under 4 s on Wi-Fi (record) |
| F-2 | Memory over 15 minutes of DMs | Stable. No content-process termination |
| F-3 | 3-minute 1080p video upload | No `web content process terminated` in debug. Record peak memory (Xcode gauges) |
| F-4 | Battery and thermal over 15 minutes | Record |
| F-5 | Polling script cost | The 300 ms `pathname` check is negligible in Instruments (Time Profiler) |

## X. App Review risk dry-run (no submission)

| # | Check |
|---|---|
| X-1 | No platform logos or brand colours anywhere. Names in plain text only |
| X-2 | The revoke control is visible (A-11) |
| X-3 | Draft Review Notes: "official website in WKWebView; login on the platform's page; the app never reads credentials or content; no private APIs; user can sign out and delete data" |
| X-4 | App Privacy: confirm "Data Not Collected" is still true |
| X-5 | Decide the remote-off mechanism (LEGAL_RISK §4) |

## Results log

| Date | Device / iOS | Build (commit) | Rules version | Tests run | Result summary | Tester |
|---|---|---|---|---|---|---|
| | | | | | | |
