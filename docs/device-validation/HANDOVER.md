# Tonight — what needs you (5 Dec 2026)

Only what requires your hands, eyes or judgement, in order. Everything else is done and pushed.
Nothing is merged to production; the RC (`design/signature`), v1.2 and v1.0 fallbacks are untouched.

## 1. Before anything (5 min)
- [ ] **Set a normal Clock alarm for tomorrow morning.** Every D2 night until N10 passes runs with a backup alarm.
- [ ] **Back up the app's data:** Xcode › Devices › WakeLock › Download Container. (D2 installs over the current app and keeps its data — that *is* the upgrade test; the backup is your undo.)

## 2. Get D2 on your iPhone (≈10 min of you, then I iterate)
- [ ] Mac: Claude desktop app › Settings › Claude Code › **Remote Control** → share the WakeLock folder. Tell me when it's on; I'll request it, build `feature/d2-ui` (43fdf56), and fix compile errors on your Mac. Expect several rounds — none of the UI has ever met the iOS SDK.
- [ ] Phone plugged in, unlocked, Developer Mode on. Approve the install.
- If you'd rather drive: `docs/device-validation/BUILD_ON_MAC.md`.

## 3. Day 0 smoke test (≈20 min) — `RELIABILITY_PLAN.md` Day 0
- [ ] App opens on D2; your existing alarms, schedules and history survived the upgrade.
- [ ] Arm a test alarm 3 min out; Watch on wrist. Does it tap your wrist? Hold **I'M UP** (5 s).
- [ ] Emergency disarm (3-s hold) on a second test alarm: current alarm stops, **tomorrow's alarm still listed**.
- [ ] Settings › About › Interface: the **Classic interface** and **Classic ringing screen** switches exist (your fallback).

## 4. Night 1 setup (5 min) — then sleep
- [ ] Sleep Focus on, ringer **Silent**, Low Power Mode, charging, phone in **another room**, Watch on.
- [ ] Morning: note what fired, when, on which device; screenshot Today. Send me the result + Troubleshooting log.
- Remaining nights N2–N10 are in `RELIABILITY_PLAN.md` (≈2 weeks; only N1→N2 and the weekend block need to be consecutive).

## 5. Visual check against Figma (≈30 min, any evening)
- [ ] Walk Today, Plan, Sleep, Alarm, Progress, onboarding/paywall against Figma page 06. Screenshot anything that feels cheap, cramped or off. That list is my next work order. (Full list: `VISUAL_QA.md`.)
- [ ] In Figma, check whether the D2 section is **51:1153 or 51:1157** (docs disagree).

## 6. Creator Browser test (20 min, needs Mac) — `poc/creator-browser/STRATEGY.md` §9
- [ ] Build the PoC (separate app, own accounts). Run the 8 steps; send pass/fail per step, the Instagram composer path from step 5, and a screen recording of steps 3, 4, 7.
- Steps 1–4 pass → proceed to an official-API spike. **No legal spend until then.**

## 7. Privacy policy (≈20 min) — `SUBMISSIONS.md` Part 1
- [ ] Choose a **support mailbox** that exists and you read (role address, not personal). Same address on the support page.
- [ ] Fill `[Effective date]` and `[support email]` in the corrected policy from **`validation/family-controls`** — *not* the copy on `feature/d2-ui`, which is the old, false one.
- [ ] Upload to the existing site at the paths the app already links to. Open it in Safari to confirm.

## 8. Family Controls — 4 requests (≈30 min) — `SUBMISSIONS.md` Part 2
- [ ] As Account Holder: register the App Group + 4 App IDs (`…app74fca0`, `.activitymonitor`, `.shieldconfig`, `.shieldaction`).
- [ ] Create the App Store Connect record → copy the App Apple ID into the answers in `validation/family-controls/docs/validation/family-controls/APPLICATION.md` §4.
  - ⚠ **Decision first:** the record's app name is reserved by Apple. Use the current name unless you want to reserve a brand candidate now (see 9c).
- [ ] Submit all four the same day; screenshot each confirmation. Check weekly; chase at ~3 weeks.

## 9. Decisions (reply with letters/numbers)

**a. Audible-fallback consent wording — approve or edit.** Exactly as shipped (copy v1):

> **If your Watch doesn't wake you**
> WakeLock alarms are silent. They tap your wrist through your Apple Watch. You haven't yet confirmed that a test alarm reached your Watch, so WakeLock can add sound as a backup.
> If you allow sound:
> • Your alarm starts silent, as usual.
> • If you haven't held I'M UP after 5 minutes, the rest of that alarm plays a sound from your iPhone until you do. Stopping a single pulse on your Watch doesn't prevent this; only I'M UP does.
> • The sound comes from your iPhone's speaker. Anyone in the room will hear it.
> • When you confirm that a test alarm reached your Watch, your alarms go back to fully silent. If that confirmation is more than 30 days old, or iOS has updated since, the sound backup comes back until you confirm again.
> • Desk Lock and work sessions never use this sound.
> Who will hear it: anyone in the room or nearby, such as a partner, family or housemates.
> You can change this any time in an alarm's Sound settings.
> [Allow sound after 5 minutes] [Keep silent]

The Silent-switch sentence is deliberately absent until device test V4 shows what actually happens.

**b. Skip/rest days — known limits (flag stays OFF until tests S1–S10 pass).** A skip currently cancels the alarm only; that night's bedtime blocking still applies and Today's dial still draws the commitment. Accept for first test, or fix before testing?

**c. Brand.** Shortlist: **Lockhold** (rec.), Lockstone, Firmhold. Nothing checked yet for domains, IP Australia or the App Store Connect name test — those are yours (free). Do you want to run the name test now, or keep the name decision parked?

**d. Creator Browser direction.** Recommended: hybrid — official APIs for publishing (needs a small backend + Meta/TikTok approvals), restricted web view only for Instagram DMs/comments. Decide after tonight's 20-min test.

**e. Lifetime membership.** Designs + economics are in progress; separate review when ready. Nothing to do tonight.

## Watch out for
- If you grant the sound backup while testing a flag build, **clear it before returning to the normal build** — the engine honours a stored consent even with the flag off (RELIABILITY_PLAN AF-10).
- Never claim Watch delivery works until N1–N10 pass. Software can only prove the alarm was *armed*.

## Where things are (only if you want to look)
| Branch | What |
|---|---|
| `feature/d2-ui` 43fdf56 | D2 app + tonight's 6 decisions (new engine behaviour behind OFF flags) |
| `docs/device-validation` | this file, BUILD_ON_MAC, RELIABILITY_PLAN, VISUAL_QA, SUBMISSIONS, CREATOR_BROWSER_MILESTONE |
| `validation/family-controls` | corrected privacy policy, application wording |
| `poc/creator-browser` 472bb27 | isolated PoC (77 tests) + STRATEGY.md |
| `strategy/lock-in` | MARKETING.md, BRAND_NAMES_R2.md |
