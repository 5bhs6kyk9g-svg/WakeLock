# Creator Browser: research notes

*Research date: 4 Dec 2026. This file builds on `origin/strategy/lock-in:docs/lock-in/FEASIBILITY.md` §3 and `COMPETITORS.md` §3.1. It does not repeat them. Read those first.*

**Labels**
- **[DOC]**: a primary source fetched today.
- **[DOC\*]**: a primary source seen only as a search-engine extract.
- **[REPORTED]**: a secondary source.
- **[UNVERIFIED]**: plausible, no source found.

**Network limits.** The session proxy blocked `help.instagram.com`, `www.tiktok.com`, `www.instagram.com`, `sociallite.app`, `habitdoom.com`, `download.swift.org` and `github.com`. As a result:
- Instagram and TikTok terms are quoted from search extracts.
- The optional Playwright check of logged-out pages **was skipped**: both sites refused the CONNECT tunnel (HTTP 403).
- No route or selector in `DefaultRules.json` has been checked against the live sites.

**Update (later on 4 Dec 2026):** a limited logged-out check was done afterwards. See `FEASIBILITY.md` §1–2. Key results: TikTok's mobile-UA upload and messages pages hand off to the app or to For You, and Instagram serves `/create/select/` as a profile. Rule evidence is in `DefaultRules.json` (`evidence`). Nothing is `verified` yet.

---

## 1. Precedents on the App Store

| App | Mechanism | Status | Source |
|---|---|---|---|
| **SocialLite – Block Reels & Shorts** (id6757661674) | In-app web versions of each platform with CSS hiding. Native apps shielded through Screen Time, with a shield that redirects into SocialLite. "Post Mode" is a timed *native* unlock. | Live. No reports of rejection or removal found. A review notes that about a third of negative reviews mention slow loading, being logged out or features not working. | [App Store](https://apps.apple.com/us/app/socialliteapp/id6757661674), [habitdoom review](https://habitdoom.com/blog/sociallite-review) (competitor-run) [REPORTED] |
| **Awhile: Mindful Browsing** (id6763551826) | "Works only inside its own in-app browser. It loads instagram.com in a WebView and applies local CSS and JavaScript rules." Hides Reels, Feed, Explore and Stories, and blocks "Open in the Instagram app" prompts. Says it is "not affiliated with… Meta". | Live | [App Store](https://apps.apple.com/app/id6763551826), [Product Hunt](https://www.producthunt.com/products/awhile-2) [DOC\*] |
| **UNDOOMED** | In-app privacy-first browser with visual filters for Instagram, Reddit, Facebook, X, YouTube and LinkedIn | Live [DOC\*] | search extract |
| **Friendly Social Browser** (id400169658) | A long-lived multi-network web wrapper | Live, version 8.9.x. A sibling "Friendly Plus" appears delisted; no reason is known. | [App Store](https://apps.apple.com/app/apple-store/id400169658), [chrome-stats](https://chrome-stats.com/d/id382011064) [REPORTED] |
| Others: No Reel For Instagram, Nope, ScrollGuard, Scrollout, Less Is More – Hide Reels | Mechanism not checked; some are probably Safari web extensions | Live | App Store links in search results [UNVERIFIED mechanism] |
| **The OG App** (2022) | A native Instagram client built on Instagram's **reverse-engineered private API** | **Removed by Apple within days under 5.2.2** ("unauthorized access of Instagram's services"). Meta said it broke its rules, and the developers' personal accounts were reportedly banned. Google Play removed it about a week later. | [TechCrunch](https://techcrunch.com/2022/09/29/meta-says-ad-free-instagram-client-the-og-app-breaks-its-rules/embed/), [9to5Mac](https://9to5mac.com/2022/09/29/instagram-og-app-removed-from-app-store/), [Engadget](https://www.engadget.com/meta-cracks-down-on-og-app-instagram-client-005949126.html) [REPORTED] |
| Opal, Freedom, ScreenZen | Opal blocks whole apps and sites through the Screen Time API. No evidence any of them ships an Instagram-specific feed-free browser. | — | [Opal listing](https://apps.apple.com/app/1497465230) [DOC\*] |

**Reading.** Several **web-view wrappers that hide feed elements with CSS/JS are live** in late 2026: SocialLite, Awhile, UNDOOMED, Friendly. The one well-documented takedown, The OG App, was a **private-API** client that also stripped ads. Our design uses the official website only, with no private API, no scraping and no ad removal by design. That puts us in the surviving group, but survival is not permission. Enforcement under 5.2.2 is complaint-driven and discretionary.

Instagram has had a web-wrapper ecosystem for years, and TikTok has a smaller one; that alone doesn't make it allowed. [REPORTED/UNVERIFIED]

## 2. Terms

### Instagram Terms of Use [DOC\*]

Source: [help.instagram.com/581066165581870](https://help.instagram.com/581066165581870); the page was blocked, so this comes from search extracts and court exhibits.
- "You can't modify, translate, create derivative works of, or reverse engineer our products or their components."
- "You can't attempt to create accounts or access or collect information in unauthorized ways." This includes "creating accounts or collecting information in an automated way without our express permission."

### Meta Platform Terms [DOC\*]

Source: [developers.facebook.com/terms](https://developers.facebook.com/terms). "Except as expressly licensed herein, you will not use, access, integrate with, modify, translate, create derivative works of, reverse engineer, or otherwise exploit Platform or any aspect thereof."
- These terms bind **developers using Meta's Platform** (APIs and SDKs). The PoC uses no Meta API or SDK.
- Whether "Platform" covers the consumer website rendered in a web view is a legal question. Our reading: it probably does not. The Instagram ToU's "modify… our products" clause is the more relevant one. [Legal review]

### TikTok Terms of Service [DOC\*]

Source: [tiktok.com/legal/page/us/terms-of-service/en](https://www.tiktok.com/legal/page/us/terms-of-service/en), blocked.
- An August 2024 printed copy prohibits making "unauthorized copies… modify… the Services" and reverse engineering ([GMU law reading](https://www.law.gmu.edu/assets/files/academics/schedule/2024/fall/law102_r04_first_reading_part_two.pdf)).
- FEASIBILITY reports a ban on automated extraction or scraping without written approval.
- **No "frame" or "mirror" language was found.** [UNVERIFIED for the current version]

### Is local CSS or JS on the user's own device "modifying the product"?

Unresolved, and the core legal question.
- **Arguments it isn't:** it is the user's own rendering choice, like a content blocker or reader mode. Nothing is redistributed. No request to Meta or TikTok is altered.
- **Arguments it is:** the clause is broad. Meta has acted against feed-altering tools before (Unfollow Everything, 2021, per FEASIBILITY [REPORTED]). Apple 5.2.2 asks the *developer* to be "specifically permitted", and silence in the terms isn't permission.

## 3. Apple App Review Guidelines [DOC]

Source: [developer.apple.com/app-store/review/guidelines](https://developer.apple.com/app-store/review/guidelines/), fetched today.

- **5.2.2:** "If your app uses, accesses, monetizes access to, or displays content from a third-party service, ensure that you are specifically permitted to do so under the service's terms of use. Authorization must be provided upon request." *This is the main risk.* We cannot produce written authorization from Meta or TikTok.
- **4.2:** the app must be "beyond a repackaged website". **4.2.2:** apps shouldn't primarily be "web clippings, content aggregators, or a collection of links". This is mitigated because the Creator Browser is one feature inside LOCK IN's alarm, sleep and focus app.
- **2.5.6:** "Apps that browse the web must use the appropriate WebKit framework and WebKit JavaScript." `WKWebView` complies.
- **5.1.1(v):** apps "must also include a mechanism to revoke social network credentials and disable data access… from within the app" and "may not store credentials or tokens to social networks off of the device". This is covered by "Sign out and delete website data" and by having no server.
- **5.2.1:** no third-party trademarks without permission. Use the names as plain text, nominatively; no logos.
- **5.2.3:** audio/video downloading from third-party sources. Not applicable: we never download media.

## 4. Login inside WKWebView

| Method | Expected behaviour | Evidence |
|---|---|---|
| Instagram username + password on instagram.com | Works in practice (SocialLite, Awhile) | [REPORTED] |
| Instagram "Continue with Facebook" | Meta stopped Facebook Login in **Android** embedded browsers from Oct 2021. iOS has no official WKWebView ban, but third parties report review rejections, and Meta's guidance favours the system browser. **We block facebook.com and explain.** | [Meta blog](https://developers.facebook.com/blog/post/2021/06/28/deprecating-support-fb-login-authentication-android-embedded-browsers/) [DOC\*], [community thread](https://developers.facebook.com/community/threads/195638179128499/) |
| Google sign-in (TikTok) | **Blocked** with 403 `disallowed_useragent` for WKWebView since 30 Sep 2021. Reports say a UA change "has no effect". **We block it and explain.** We must not try to evade it. | [Google Developers Blog](https://developers.googleblog.com/en/upcoming-security-changes-to-googles-oauth-20-authorization-endpoint-in-embedded-webviews/) [DOC\*], [Apple forum 808734](https://developer.apple.com/forums/thread/808734) |
| Sign in with Apple (TikTok) | Unreliable in embedded views. Blocked in the PoC. | [REPORTED] |
| Passkeys | Instagram passkey support appears limited to accounts linked to a Facebook/Meta account; standalone support is unconfirmed as of Apr 2026. Third-party WKWebView generally can't use passkeys for another relying party (no associated domains). Expect a password fallback. | [Meta passkeys help](https://www.meta.com/help/meta-account/1991801474748071/), [Corbado: passkeys in in-app browsers](https://www.corbado.com/blog/passkeys-in-app-browsers) [REPORTED] |
| 2FA (SMS / TOTP / WhatsApp code) | Page forms; should work | [UNVERIFIED] → test A-3 |
| 2FA "approve on another device" | Needs the native app, which is shielded. The user may need a brief native unlock, or a code method instead. | [UNVERIFIED] → test A-4 |
| Suspicious-login checkpoint, captcha | Expected on first login from a new WebKit fingerprint. We allow `/challenge/**` and all subframes (captcha widgets). We **never** automate or bypass them. | [REPORTED] → test A-5 |
| `ASWebAuthenticationSession` | Shares cookies with Safari, **not** with our WKWebView, so it can't be used to log the web view in. Not used. | [Apple docs](https://developer.apple.com/documentation/authenticationservices/aswebauthenticationsession) [UNVERIFIED wording] |

## 5. What the websites support (2026)

| Capability | Evidence | Confidence |
|---|---|---|
| Instagram: post photo or carousel from the **desktop** web | Rolled out to all users in Oct 2021: Create → Post → Select from computer. | [REPORTED: Brandwatch, Shopify, Captions guides] |
| Instagram: Reels from the **desktop** web | 2026 guides: Create → Post with a video becomes a Reel. "Some features, including Reels, aren't available to every account yet." | [REPORTED: [Sked 2026](https://skedsocial.com/blog/post-instagram-reels-from-pc.md)] |
| Instagram: post from the **mobile** web | Historically yes: photo upload since 2017; the `/create/style/` and `/create/details/` composer. **No 2025–26 source found.** | [UNVERIFIED] → tests P-1, P-2 in both content modes |
| Instagram: Stories from the **mobile** web | Photo stories only, launched Nov 2017 (no video, no AR). "Only available from browsers on a mobile device." No current source found. | [REPORTED 2017: [TechCrunch](https://techcrunch.com/2017/11/16/instagram-stories-mobile-web)] → test P-4 |
| Instagram: DMs on the web | Yes since 2020; a 2026 guide confirms the inbox "on both mobile and web". Photo send yes, capture no. | [REPORTED: [Setapp 2026](https://setapp.com/how-to/instagram-direct-messages-on-mac)] |
| Instagram: E2EE DMs on the web | If chats are end-to-end encrypted by default, the web may need a PIN or a restore step | [UNVERIFIED] → test M-3 |
| TikTok: upload on the **desktop** web | TikTok Studio, `tiktok.com/tiktokstudio/upload`. A WebKit bug says Safari gets an "unsupported browser" banner "even though the upload is working". Firefox hides the banner with a UA override. | [WebKit bug 290372](https://bugs.webkit.org/show_bug.cgi?id=290372), [Mozilla bug 1933910](https://bugzilla.mozilla.org/show_bug.cgi?id=1933910), [Hollyland](https://store.hollyland.com/blogs/creator-hub/upload-on-tiktok) [REPORTED] |
| TikTok: upload on the **mobile** web | Unclear; the site pushes the app. A reported 287.6 MB mobile cap versus 10 GB on desktop. | [REPORTED, unverified] → tests U-7…U-9 |
| TikTok: comments and messages on the web | The desktop web has an inbox and Studio comment management | [UNVERIFIED for paths] |

**Desktop UA: does it violate anything?**
- `preferredContentMode = .desktop` is the exact mechanism behind Safari's "Request Desktop Website". Mozilla ships UA overrides for TikTok Studio in Firefox.
- No term found prohibits requesting the desktop site, and it bypasses no security control.
- We will **not** use a UA to get past Google's embedded-webview OAuth block. That would be circumventing a security control.
- Assessment: low risk. [Legal review to confirm]

## 6. Restricting the UI

- `decidePolicyFor` isn't called for `history.pushState`. SPA routes need an observer.
- `WKWebView.url` is KVO-compliant and, in practice, updates on same-document navigations [UNVERIFIED: test R-2].
- A script in an isolated `WKContentWorld` can't wrap the page's `history.pushState`, because the worlds are separate JS globals. It observes `popstate`, the Navigation API and `pathname` polling instead. We prefer this to a page-world script because the page can't see or tamper with it, and it touches nothing but `location.pathname`.
- `WKContentRuleList` with `css-display-none`:
  - "Any element matching the selector list has its display property set to none."
  - "Every selector supported by WebKit is supported for content extensions."
  - `if-domain` matches the main document's domain.
  - `if-domain` and `unless-domain` can't be combined in one rule.

  Sources: [WebKit content blockers intro](https://webkit.org/blog/3476/content-blockers-first-look/), [WebKit bug 226076](https://lists.webkit.org/pipermail/webkit-unassigned/2021-May/979726.html). Rule lists are compiled up front, so selectors can't be route-scoped for SPA navigations. Only use selectors that are safe on every page.
- Selector strategy: `a[href^="/reels/"]`, `a[href^="/explore"]` and `[data-e2e^="recommend"]`, not class names (both sites obfuscate them). **All are guesses until H-1…H-3.**

## 7. Screen Time and our own WKWebView (key unknown)

- iOS 26 adds `WKWebView.isBlockedByScreenTime`. An Apple engineer says it reflects **App Limits** for websites, not Content & Privacy restrictions. In the same thread, a developer saw `didFailProvisionalNavigation` **error 105** (and reportedly 104) when Content & Privacy blocked a site, while the property stayed `false`. [Apple forum 810534](https://developer.apple.com/forums/thread/810534) [DOC\*]
- So system Screen Time web restrictions **do reach third-party WKWebViews**.
- What remains **undocumented**: whether a restriction set by **our own app** through `ManagedSettingsStore.shield.webDomains` (tokens) or `webContent.blockedByFilter` (strings) also blocks **our own** WKWebView. Apple describes `webDomains` only as sites "the system covers with a shielding view" ([docs](https://developer.apple.com/documentation/managedsettings/shieldsettings/webdomains-swift.property)). No forum thread answers it. [UNVERIFIED]
- A 2025 forum answer says WKWebView loads through URLSession and should honour an `NEURLFilter` network extension. [Apple forum 815498](https://developer.apple.com/forums/thread/815498). The NE URL filter needs a PIR server and is out of scope.
- Third-party apps can't customise the block page shown inside a WKWebView ([WebKit bug 281416](https://bugs.webkit.org/show_bug.cgi?id=281416)).
- **The PoC includes a Shield lab** (`ShieldLab.swift`) so this can be measured inside the same app that owns the web view (tests S-1…S-4).
- If our shield blocks our own view, the production design must use one of two options:
  - **(a)** shield the native apps only and leave the Safari domains open (weaker)
  - **(b)** lift the web-domain shield while a Creator Browser session is open, accepting that Safari is open for that window too

## 8. Cookies and sessions

- `WKWebsiteDataStore(forIdentifier:)` (iOS 17+) creates multiple persistent stores. The default and non-persistent stores have no identifier. `remove(forIdentifier:)` deletes one. Source: [WebKit blog: Building Profiles with new WebKit API](https://webkit.org/blog/14423/building-profiles-with-new-webkit-api/) [DOC\*].
- A March 2025 forum post reports custom-store session data "not persisted as expected" ([Apple forum 777676](https://developer.apple.com/forums/thread/777676)). Test A-6 covers this.
- Per-platform stores keep the Instagram and TikTok cookies apart. They also keep them apart from Safari, so the user must log in once inside the app.

## 9. Official-API alternative (unchanged from FEASIBILITY §3.6)

- Instagram publishing API: professional accounts only, with App Review, and a server.
- TikTok Content Posting: audit required, private-only until audited, and a server.
- Neither offers a personal DM inbox.
- So official APIs can't replace this PoC for "reply to DMs/comments", and they break the no-server principle.
