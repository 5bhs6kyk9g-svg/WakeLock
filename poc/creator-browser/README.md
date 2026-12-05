# Creator Browser: proof of concept

The goal is an in-app `WKWebView` that lets a creator **publish, reply and manage** on Instagram and TikTok **without the feeds**: no home feed, Reels tab, Explore or For You. The native apps stay shielded by Screen Time.

The owner made this the Creator Mode priority on 4 Dec 2026 (strategy/lock-in `docs/lock-in/DECISIONS.md` #7). Timed native unlocks ("Creator Windows") remain the fallback only.

This folder is a **standalone iOS app**. It has its own XcodeGen project, its own bundle id and a local Swift package. It does not touch `WakeLock.xcodeproj` or any WakeLock code.

| File | What it is |
|---|---|
| `STRATEGY.md` | **Start here.** Executive summary, SocialLite teardown, web vs API vs hybrid, risk register, roadmap with gates, the 20-minute owner script |
| `RESEARCH.md` | Findings with sources: precedents, terms, App Review, web capabilities, login, cookies, Screen Time |
| `LEGAL_RISK.md` | Honest risk assessment, go/no-go factors, fallback. **Get legal review before any release.** |
| `DEVICE_TESTS.md` | Numbered device-test matrix and the go/no-go criteria for this PoC |
| `project.yml` | XcodeGen spec for the app |
| `App/Sources/` | SwiftUI + WebKit app: browser, debug screen, Shield lab |
| `CreatorBrowserKit/` | Pure-Swift package: `RoutePolicy`, `ChainGuard` (item-to-item leaks), `RestrictionProfile` (user switches, time windows, caps), `Publishing/` (official-API `PublishingPlan`, no network), rules, content-rule JSON, route log, observer script, with unit tests |

## Build on a Mac

Requirements: Xcode 26 (iOS 26 SDK; the app deploys to iOS 17+), Homebrew, and a paid Apple developer team for device installs.

```sh
brew install xcodegen
cd poc/creator-browser
xcodegen generate
open CreatorBrowserPoC.xcodeproj
```

Then, in Xcode:

1. **Signing & Capabilities:**
   - Pick your team.
   - Change the bundle id from `com.example.creatorbrowserpoc.app` to one you own.
   - Keep **Family Controls** if you want to run the Shield lab tests (S-1, S-2). The development capability is self-serve. If you can't add it, delete `App/Sources/ShieldLab.swift`, its `NavigationLink` in `HomeScreen.swift`, and the `entitlements` and `sdk:` lines in `project.yml`.
2. Run on a **real iPhone**. The Simulator is useful for layout only: Screen Time, the camera and real login checkpoints need a device.
3. Debug builds set `webView.isInspectable = true`. On the Mac, open Safari → Develop → *your iPhone* → the page, and inspect the DOM to check the hide selectors. This is the tool for the selector tests (H-1…H-3).

### Unit tests (pure logic)

```sh
cd poc/creator-browser/CreatorBrowserKit
swift test
```

The package has no WebKit or UIKit dependency, so the tests run on macOS, and on Linux with a Swift toolchain. **Status at commit (5 Dec 2026):** 77 of 77 tests passed with Swift 6.1.3 on Linux. That is the 33 earlier tests plus 15 `ChainGuardTests`, 12 `RestrictionProfileTests` and 17 `PublishingPlanTests`. **The iOS app target (`App/Sources`) has never been compiled**: there was no Xcode or iOS SDK available. Expect a few small compile fixes. The symbols most likely to need attention are listed at the end of this file.

## How it works

```
             ┌───────────────────────── RoutePolicy (pure Swift, rules JSON) ─────────────────────────┐
navigation ─▶│ decidePolicyFor navigationAction   → allow │ redirect to landing │ block + explain        │
pushState  ─▶│ KVO on WKWebView.url               → same decision (SPA route changes)                 │
pushState  ─▶│ RouteObserverScript (isolated world, posts location.pathname only) → same decision     │
             └─────────────────────────────────────────────────────────────────────────────────────────┘
second layer: WKContentRuleList css-display-none on nav links to /reels, /explore, /foryou …
native cover: hides the web view while loading and while a redirect is in flight
```

- **Allowlist first, fail closed.** Every platform has an ordered list of path rules. A path that matches nothing gets `defaultAction = redirect`. When a site adds a new surface, it is hidden until someone classifies it. Validation rejects `defaultAction: allow`.
- **Three observers, one policy.**
  - `decidePolicyFor` sees full loads only.
  - Instagram and TikTok are single-page apps, and `history.pushState` route changes don't reach it. Two observers cover those: KVO on `WKWebView.url`, and a tiny script.
  - The debug log records which observer caught each change. That tells us on a device whether we can drop one.
- **Redirect, don't break.** A redirected route loads the platform's landing page: Instagram `/direct/inbox/`, TikTok `/tiktokstudio/upload`. A native cover hides the swap, and a loop guard stops after 5 redirects in 3 s.
- **Blocked:** third-party SSO hosts (Google, Apple, Facebook, X), custom app schemes (`instagram://`, `snssdk1233://`, `intent://`, `itms-apps://`), other websites, and top-level `data:` documents. Each shows a short native explanation.
- **Chain guard:** path rules can't see item-to-item chains: the next reel, "More posts", TikTok's next-video arrow, item → author → their item. `ChainGuard` counts single items since the last *anchor* (inbox, notifications, composer, Studio, settings or a native shortcut). Profiles don't reset the count. It refuses items beyond the cap (default 1) and enforces a rolling budget (10 per 10 min). A refused item sends the view **back**. It stores only in-memory hashes, never paths. See STRATEGY §4.3.
- **Restriction profiles:**
  - Per-platform switches: Publish, Messages, Comments, Notifications, Profiles, Manage, and Open shared posts.
  - Presets: `publishOnly`, `messagesOnly`, `creator` and `full`.
  - Time windows, session and daily caps, and a cooldown.
  - `ProfiledRoutePolicy` can only make the base rules stricter. Auth and settings are always reachable.
  - Chosen on the home screen (in memory only, for the PoC).
- **Second layer:** a `WKContentRuleList` with `css-display-none` on **href/data-attribute selectors** (e.g. `a[href^="/reels/"]`), never on obfuscated class names. It removes the buttons that lead to feeds; the route guard catches anything that still navigates there.
- **Browser modes**, chosen per platform on the home screen:
  - WKWebView default
  - Safari-like mobile UA (`applicationNameForUserAgent`)
  - Desktop content mode (`preferredContentMode = .desktop`, the same mechanism as Safari's "Request Desktop Website")
  - Desktop custom UA, as a last resort

  This is the TikTok upload experiment (U-7…U-9).
- **File upload:** WebKit handles `<input type="file">` on iOS by itself. It offers Photo Library, Take Photo or Video, and Choose File. The app only provides the camera, microphone and photo usage strings.
- **Sessions:** one persistent `WKWebsiteDataStore(forIdentifier:)` per platform (iOS 17+). "Sign out and delete website data" removes that store. This is the in-app revoke control that App Review 5.1.1(v) asks for.
- **Debug screen:** tap the category chip at the top right. It shows:
  - the current category, action and rule id
  - the rules version and browser mode
  - the content-rule compile status
  - the Screen Time flag (iOS 26)
  - the last navigation error (domain and code only)
  - redirect counts and a log

  The log can't contain URLs, usernames, thread ids or content: entries hold only our own rule ids and enums.

## Official-API composer (design only)

`CreatorBrowserKit/Sources/CreatorBrowserKit/Publishing/` plans Instagram (Instagram API with Instagram Login) and TikTok (Content Posting API) posts:
- the request sequence, with `{placeholders}`
- media validation, with on-device fixes
- TikTok chunking and its mandatory composer UX rules
- rolling-window quota accounting
- the server capabilities each plan needs

**There are no network calls, no credentials and no server.** STRATEGY §5 covers the minimal backend a real implementation would need.

## Privacy guarantees (enforced in code and tests)

- The app never calls `evaluateJavaScript`. It never reads cookies, form fields, page titles or content.
- The only injected script (`RouteObserverScript`) reads **only** `location.pathname`. It runs in an isolated content world, the page can't see it, and it posts the path to native code. A unit test fails if the script source contains any of 22 forbidden tokens (`document.`, `cookie`, `input`, `form`, `localStorage`, `fetch(` …).
- Login happens on the platform's own page. We never see the password, and we never store it or any token.
- No analytics and no server. Nothing leaves the device except the web view's own traffic to Instagram and TikTok.

## Updating rules (selectors and URLs drift)

All volatile data lives in `CreatorBrowserKit/Sources/CreatorBrowserKit/Resources/DefaultRules.json`:
- route patterns, hosts and shortcuts
- hide selectors

Each route and hide rule has a `verified` flag, and **all start `false`**: they are informed guesses until a device test confirms them. Notes on each rule mark the ones that are pure guesses (e.g. `ig.auth.platform`, `tt.messages`, `tt.recommend`). Some rules also have an optional `evidence` list, with each entry labelled `[DOC]`, `[DOC*]`, `[OBS]`, `[REPORTED]` or `[CONTRA]` (see FEASIBILITY.md). Evidence never sets `verified`. A platform's optional `defaultUserAgentMode` sets the starting browser mode; TikTok's is `desktopContentMode`.

Workflow when a site changes:
1. Reproduce on a device with the debug screen open. Look for an unexpected `unknown → redirect`, or a feed that wasn't caught.
2. Inspect with Safari Web Inspector.
3. Edit the JSON and bump `rulesVersion`. The content-rule-list identifier includes the version, so WebKit recompiles.
4. Run `swift test`. `RuleSet.validate()` catches redirect loops, dead shortcuts, duplicate ids and fail-open defaults.
5. When you confirm a rule on a device, set `verified: true` and update `testEverythingStartsUnverified`.

**Remote updates (later, note only).** A production version could fetch a newer copy of the same JSON. The rules would be:
- **signed** (e.g. an Ed25519 signature checked against a key in the app)
- **data only**, never JavaScript (App Review 2.5.2)
- passed through `validate()`, falling back to the bundled copy on any failure
- hosted on a static host

That is the only server-like dependency, and it is optional. Without it, a selector fix ships as an app update, which App Review takes about 1–2 days to approve.

## Symbols to double-check when first compiling the app

These are written from documentation without a compiler:
- `WKWebView.isBlockedByScreenTime` (iOS 26). It is guarded by `#available`; delete the block if the name differs.
- `WebContentSettings.FilterPolicy.specific(_:except:)` in `ShieldLab.swift`
- the async `WKNavigationDelegate` and `WKUIDelegate` method signatures. If Xcode warns "nearly matches", WebKit will not call the method. Fix the signature.
- `WKWebsiteDataStore.remove(forIdentifier:)` (async, iOS 17)
