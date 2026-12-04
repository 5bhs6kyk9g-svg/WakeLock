# Family Controls PoC: device test plan

Branch `validation/family-controls`. PoC: `poc/family-controls/`. It uses the **development** entitlement only, needs no Apple approval, and costs nothing.

**Compile status: NOT COMPILED.** This environment has no Swift toolchain or Xcode.
- What was checked: every Swift file passes a tree-sitter **syntax** check (`python3 scripts/swift_syntax_check.py poc/family-controls`), and `project.yml` parses as YAML.
- Expect a few fixes on first build. API spellings that come from memory and docs, not from a compiler: `WebContentSettings.FilterPolicy.specific(Set<WebDomain>)`, KVO on `isBlockedByScreenTime`, `ShieldConfiguration` initializer labels, `.systemThickMaterialDark`.
- The pure logic in `Core/` is covered by unit tests (`swift test` in `poc/family-controls`). They have not been run here either.

## Setup (once, about 10 minutes)
1. On a Mac with Xcode 26+, install XcodeGen (free) and generate the project:
   ```
   brew install xcodegen
   cd poc/family-controls
   swift test
   xcodegen generate
   open FCPoC.xcodeproj
   ```
   `swift test` runs the Core unit tests first; all should pass.
2. Xcode → Settings → Accounts: sign in with a member of team `U3SZLD2NU2`. `Config/PoC.xcconfig` already sets the team and the PoC bundle IDs (`com.wakelock.fcpoc74fca0.*`, separate from WakeLock's).
3. Choose the iPhone (iOS 26.x; ideally 26.4+ for the shield-submenu era, and also a 27.x device if available) → Run. Automatic signing registers the four PoC App IDs with Family Controls (Development) and the App Group `group.com.wakelock.fcpoc74fca0`.
4. On the iPhone, install Instagram and TikTok, and visit instagram.com once in Safari so it appears in the picker's website list.
5. Throughout: the PoC screen's **Log** section shows entries from the app *and* the three extensions, tagged `[fcpoc74fca0]`, `[monitor]`, `[shieldconfig]` and `[shieldaction]`. **Copy log** after each test and paste it into the result.

## Recording results
For each test write **Pass / Fail / Partial**, the iOS build (Settings › General › About), the device and the time, plus the pasted log. Put results in a new `DEVICE_RESULTS.md` next to this file.

---

## A. Authorization and revocation

**DT-01 Authorization flow (individual)**
1. Fresh install. Open the PoC. "Provisioned (App Group)" must say **yes**; if not, the signing setup failed.
2. Tap **Request authorization (.individual)**.

Expected:
- The system sheet appears and is confirmed with Face ID or the passcode.
- Status becomes `approved`, and the log shows `AUTH granted`.
- Denying instead gives `denied` and an error logged; the app keeps working.

Record: the sheet's wording, and whether it says "parental".

**DT-02 Revoke in Settings, app in background**
1. With a schedule active and shields up (do DT-04 first), go to Settings › Screen Time › Apps With Screen Time Access (on some builds, Settings › Apps › FC PoC) and turn the PoC off.
2. Note what Settings asks for: Face ID, passcode, or the Screen Time passcode.
3. Without opening the PoC, open a shielded app.

Expected:
- **Unverified:** shields drop when access is revoked; "the system no longer enforces restrictions" (`revokeAuthorization` docs). Record whether the shield disappears immediately.
- Open the PoC: the log shows `AUTH revoked … seen by app foreground`, and "Last result" shows the REVOKED message.

**DT-03 Re-authorize after revocation**
- Re-request authorization, then open the picker.
- Expected: the old selections no longer shield anything, because tokens are voided on revocation [DOC]. The picker may show nothing selected.
- Record whether `FamilyActivitySelection` decoded from the App Group is empty or stale.

## B. Schedules, the nested exception and stores

**DT-04 Schedule start and end with the app killed**
1. Work block: pick 3+ apps, including Instagram, TikTok and one other (e.g. YouTube), plus a category (e.g. Social) and instagram.com under websites. Creator: pick Instagram, TikTok and instagram.com. **Save selections.**
2. Set Starts in 2 min · Work block 30 min · Creator after 10 min · Creator 15 min. **Start schedule.**
3. Swipe the PoC away in the app switcher (killed). Lock the phone.
4. At the start time, unlock and open YouTube.

Expected:
- **Start:** the shield is shown. The log, read later, has `[monitor] … start poc.c.work` followed by `recompute … work store apps=…`.
- **End:** at 30 min, with the app still killed, unlock: all apps open. The log shows `end poc.c.work … CLEARED`.
- Note the documented caveat: callbacks run only "when the device is in use" [DOC], so a boundary passed while the phone is locked fires on the next unlock. Record the delay between the boundary and the log timestamp.

**DT-05 Nested exception restores correctly (the 4-h case)**
1. Same selections as DT-04. Starts in 2 min · Work block **240** min · Creator after **10** min · Creator **15** min. **Start schedule** and kill the app.
2. **Before the window** (minute 5): Instagram, TikTok, YouTube and instagram.com in Safari are all shielded.
3. **In the window** (minute 12):
   - Instagram and TikTok open normally;
   - YouTube and other picked apps are still shielded;
   - another app in the Social category, if any, is still shielded (only the allowed tokens are exempt);
   - instagram.com opens in Safari.
4. **After the window** (minute 26): Instagram and TikTok are shielded again; YouTube is still shielded.
5. If you have time, check at minute 240: everything is open.

Expected log: `start poc.x.creator … [creator window]` with `exceptApps=2`, then `end poc.x.creator … apps=<original>`.

**Failure modes to watch:**
- Instagram stays open after the window: the exception end callback was missed. Check whether opening the PoC (recompute on foreground) fixes it.
- Everything opens at the window: the store was cleared instead of rewritten.

**DT-05b Union rule (second store)**
- During a Creator window, turn on **"'Other' store shields the Creator apps"**.
- Expected: Instagram and TikTok become shielded even though the work store allows them. A store can't subtract another store's shields. Turn it off: they open again.

**DT-06 Activity limit (~20 reported)**
1. **Stop all.** Tap **Probe activity limit (register up to 25)**.
2. Record the count and error, e.g. "Registered 20 dummies; … dummy 20 refused: excessiveActivities".
3. Tap **Remove dummy activities**.

Expected: around 20 [REPORTED]. Record the exact number and the error. The product budget assumes ≤ 20, including the plan's own 2 activities.

**DT-07 Minimum interval (15 min reported)**
- Tap **Try a 14-min schedule**, then **Try a 15-min schedule**.
- Expected: 14 is refused (`intervalTooShort`), 15 is accepted [REPORTED/UNVERIFIED]. Record both messages.
- Also try a 5-min Creator window via DT-05 (set Creator 5 min). Record whether iOS refuses the exception activity: the log shows `poc.x.creator FAILED`.

**DT-08 Recompute fallback (missed callback)**
- Start a schedule (Starts in 2 min, Work 30). Put the phone in Airplane mode and leave it locked past the start.
- Unlock, open a shielded app, then open the PoC.
- Expected: either the extension fired on unlock, or the PoC's foreground `recompute` applies the shield. Record which (log order).

## C. Shield UI

**DT-09 Shield appearance and buttons**
1. During DT-04 or DT-05, open YouTube (an app) and instagram.com in Safari (a website).
2. The shield should show:
   - lock icon;
   - title **"You chose something more important."**;
   - subtitle "YouTube is unavailable until ‹work end›." For Instagram before the window: "Instagram opens in your Creator window at ‹time›.";
   - primary button "Back to my commitment" (orange);
   - secondary button "Emergency access".
3. Tap **Back to my commitment**. Expected: the app or tab closes; the log shows `shield primary … → close`.
4. Reopen, tap **Emergency access**. Expected: the shield disappears (`.defer` redraw) and the log shows `EMERGENCY: all PoC stores cleared by shield secondary`. This proves the ShieldAction extension can write stores.

Also record:
- whether a custom title appears for **web** shields in Safari;
- whether category-shielded apps get the custom shield;
- any case where the system's default shield shows instead (e.g. first draw after install).

## D. Web domains (Safari and WKWebView)

**DT-10 Safari web-domain blocking**
- (a) **Token route:** with instagram.com in the work selection's websites, and inside the work block outside the window, open https://www.instagram.com in Safari. Expected: our shield.
- (b) **String route:** **Stop all**, turn on **Web filter: instagram.com, tiktok.com**. Open both in Safari. Expected: Safari's restriction page (not our shield). Private Browsing should be unavailable while the filter is on [DOC]. Turn the filter off.
- Record subdomains (m.instagram.com, help.instagram.com) and whether `tiktok.com` covers `www.tiktok.com`.

**DT-11 CRITICAL: does our own web shield block our own WKWebView?** (Creator Browser decision)

Run each case, then open **Open WKWebView probe** → instagram.com, and also example.com as the control. Record the page shown, `isBlockedByScreenTime`, and any `didFail…` error code for each.

| Case | Setup | Question |
|---|---|---|
| 11a | Token route: instagram.com in the work selection, work block active, outside the Creator window | Does the PoC's own WKWebView load instagram.com? |
| 11b | Same, **inside** the Creator window (instagram.com in the Creator allow list) | Does it load now (and Safari too)? |
| 11c | String route: Web filter on, no schedule | Does the WKWebView load instagram.com? |
| 11d | Settings › Screen Time › App Limits › Websites (a system limit, not ours) on instagram.com, reached | Control: Apple says `isBlockedByScreenTime` reports this case (DTS, forum 810534) |
| 11e | Like 11a, but also put the **PoC app itself** in the shield selection (if the picker offers it) | Does an app shield on our own app behave differently? |

Interpretation for the Creator Browser:
- **11a/11c blocked:** we can't shield instagram.com in Safari while using it in-app. The product must lift the web shield for the whole Creator session (Safari opens too), as FEASIBILITY §3.5 already plans.
- **11a/11c load:** our web shields don't reach our own WKWebView. Safari can stay blocked while the Creator Browser works, which is the best case.

Record whether `isBlockedByScreenTime` changes without a reload, i.e. whether the KVO line appears in the log or only the poll line.

## E. System events

**DT-12 Reboot**
1. Start DT-05 with Work 240. Inside the work block, outside the window, restart the iPhone.
2. Before unlocking the first time, check nothing: the App Group may be unavailable before first unlock.
3. Unlock: is YouTube shielded without opening the PoC?
4. Then reboot again **inside** the Creator window, and once **across** the window end (power off at minute 24, power on at minute 27).

Expected:
- Shields persist across reboot [REPORTED, forum 802242].
- A boundary passed while powered off is applied on the next unlock, or at the latest by the PoC's foreground recompute [REPORTED, forum 720178].
- Record each outcome.

**DT-13 Time-zone change**
1. Start a schedule (Starts in 5 min, Work 60, Creator after 10).
2. Settings › General › Date & Time → turn off Set Automatically → change the time zone 2 h west, then 2 h east.

Expected (to verify):
- One-off schedules use wall-clock `DateComponents` interpreted in the current time zone (Core test `testWallClockComponentsFollowCalendarTimeZone`), so the boundaries may move.
- The PoC's `plan` is stored in absolute time. A mismatch shows up as the extension firing at the new local wall time while the planner uses absolute times, and the forced flags make the callback win.
- Record when the start and end callbacks actually fire, and whether the shield state matches what's expected after the app's foreground recompute.

Restore automatic time afterwards.

**DT-14 App deletion with shields up** (last test)
- With shields active, delete the PoC.
- Expected: shields should disappear. Reports say they can persist after uninstall [REPORTED, forum 802242].
- If they persist: reinstall, authorize, tap **Stop all**, and record whether that clears them.
- Important for production support docs.

---

## Exit criteria (PoC passes → build the production extensions)
- DT-01, DT-04, DT-05, DT-09 pass.
- DT-06 and DT-07 numbers are recorded.
- DT-11 has a clear answer for 11a and 11c.
- DT-12 shows shields reappear correctly on unlock or through the app fallback.

Then add `.shieldconfig` and `.shieldaction` targets to `WakeLock.xcodeproj` with an xcodeproj-gem script (BUNDLE_IDS.md), reusing `Core/NestedShieldPlanner.swift`.
