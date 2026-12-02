# WakeLock: release-candidate handover (Signature v1)

**Branch:** `design/signature` @ `f0a1308` (GitHub 5bhs6kyk9g-svg/WakeLock)
**Hardware-tested fallback:** `release/v1.0-overnight-pass`, untouched.
**`main`:** untouched; it holds the working code plus docs.

**Honesty note:**
- Nothing on this branch has been compiled, run or rendered. The build environment is Linux with no Xcode, Swift toolchain or Apple hardware.
- Verification is limited to: a tree-sitter syntax check of every Swift file (0 issues), Xcode project structure checks (`xcodeproj` gem), audio-file checks (ffprobe), and five independent code-reading reviews.
- The 91 unit tests are written but **not run**. Start with `docs/QUICKSTART.md` and `./scripts/rc_check.sh device`.

## 1. What's implemented
- **Signature v1 UI**, all 32 Prototype A screens plus extra states (paused, not armed, unverified, check Watch, quick-test end states):
  - onboarding
  - Home in every state
  - morning: wake window, ringing, slide-to-wake with an I'M UP button and a VoiceOver action, early-end confirmation, "You're up"
  - add/edit alarm
  - settings: Vibration, mornings kept armed, permissions, Watch checklist, Help links, About and Troubleshooting log
  - readiness
  - emergency disarm (3 s hold → Disarmed → Resume)
  - three guidance screens
- **App icon:** Shackle Clock, 1024 RGB with no alpha.
- **Design system:** `WakeLock/Views/DesignSystem.swift` and `FlowComponents.swift`. Tokens match Figma; tertiary text is lightened to 5:1 contrast.
- **Alarm mechanism (unchanged in spirit):**
  - silent `silence.caf` alarms every 5 s × **15 min by default** (30 min optional)
  - 2 mornings ahead: **360 pending by default**, ≤ 720 only at 30 min
  - overlapping schedules merge into one morning; one I'M UP ends it and leaves future mornings armed
  - only I'M UP ends a morning
  - the system Stop button ends one pulse only
- **New on the alarm alert:** an "Open" button (opens WakeLock, stops nothing) and the title "WakeLock · open WakeLock and slide to end".
- **Reliability fixes** (`docs/ENGINEERING_AUDIT.md`, `docs/RELIABILITY_AUDIT_RC.md`):
  - duplicate-sequence prevention
  - an unreadable-state guard after restart
  - harder I'M UP: retries, rapid-tap guard, no ending of unrelated mornings
  - emergency disarm falls back when the alarm list can't be read
  - silent-file check before every alarm is scheduled
  - "armed" is shown only when iOS really holds every future alarm of the next morning and permission is granted
  - permission revocation is detected
  - sequences that cross midnight are handled
  - legacy settings are clamped
  - stale test sounds are re-armed onto `silence.caf`
- **Compliance:**
  - privacy manifests for the app and widget
  - `ITSAppUsesNonExemptEncryption = NO`
  - an honest purpose string
  - in-app Privacy Policy and Support links (placeholder URLs, see §9)
  - iOS 26.1 minimum, so the 26.1 alert API is used and the 26.0 custom-sound bug is avoided
  - only one sound file ships; no developer UI is visible to users

## 2. Screen checklist (Figma → SwiftUI)
**Implemented**
- **Onboarding 01–10:** 01, 02, 03, 05, 06, 07, 08, 09, 10. Frame 04 is the real system alert.
- **Home 01–06:** armed, arming, no alarms, all off, needs permission, partial; paused and not-armed use the same layouts.
- **Morning 01–05.**
- **Alarm 01–02.**
- **Settings 01–06.**
- **Errors 01–03.**

**Deliberate deviations** (all in `docs/DESIGN.md`):
- native time wheel and alerts
- Watch checks ticked by hand (the app can't detect the Watch)
- honest copy where the Figma copy over-promised
- 3 s hold
- "Pulses may stop early" instead of a computed stop time

**Visual fidelity is inferred from code, not seen on a screen.**

## 3. Reviews run, and what was fixed
| Reviewer | Findings | Outcome |
|---|---|---|
| A, iOS engineer | 0 blocker, 0 high, 4 med, 10 low | All med and most low fixed |
| B, Product designer | 3 high, 11 med, 15 low | All high and med fixed, most low |
| C, Reliability engineer | 44 new tests; 6 engine bugs | Fixed (see above) |
| D, App Store reviewer | 6 confirmed requirements, 7 likely risks | 5 of 6 fixed; real URLs pending you |
| E, First-time customer | 3 S1, 7+ S2 | All S1 and S2 fixed |

**Not done:**
- **Emergency-disarm App Shortcut:** too risky without a compiler.
- **Notifications result screen:** low priority.
- **Real domain and email:** needs you.

## 4. Automated tests
`swift test` covers the scheduling core: planner, reconciler, DST and time zones, duplicates, dismissal windows, partial top-up, the cap, persistence, and the I'M UP decision logic. **91 tests are written; none have been run.** First action on the Mac: `swift test`.

## 5. Install (Mac, about 10 min)
1. `git clone https://github.com/5bhs6kyk9g-svg/WakeLock.git && cd WakeLock && git checkout design/signature` (or `git fetch && git checkout design/signature` if you already have a clone).
2. `swift test`. If anything fails, send me the output.
3. Open `WakeLock.xcodeproj` in **Xcode 26.1 or later**. Signing uses `Config/Signing.xcconfig` (your paid team, bundle ID `com.wakelock.app74fca0`).
4. Plug in the iPhone (iOS 26.1+), select it, and press ⌘R.
5. **If it doesn't compile, check these first:**
   - `AlarmEngine.swift:604` (26.1 `Alert` init and `.custom`)
   - `OpenWakeLockIntent.swift:12` (`openAppWhenRun` may only produce a deprecation warning)
   - `HomeView.swift:56` (`confirmationDialog(presenting:)`)
   - in `DesignSystem.swift`:
     - `sensoryFeedback(trigger:condition:)`
     - `TimelineView(.animation(minimumInterval:paused:))`
     - `@ScaledMetric` in `SlideToWake`
   - `SettingsView.swift`: `AppLinkRows` and `import Combine`

   Paste me the errors and I'll fix them quickly.
6. Installing over the old build keeps your alarms. The engine migrates them: 2 mornings ahead, `silence.caf` only.

## 6. Device testing, in priority order (about 1 h plus 2 nights)
Detail is in `docs/DEVICE_TEST_PLAN.md` and `docs/RELIABILITY_AUDIT_RC.md` §6.
1. **Smoke test.** Onboarding end to end (allow everything), then the quick test with the Watch on. Expect continuous vibration, no sound, and the Open button on the alert opens WakeLock. Slide to end → "You're up".
2. **T8 core rule.** Set a one-off alarm 3 min ahead. Stop it twice on the Watch: it keeps going. Slide on the iPhone: it ends within 5 s, and tomorrow stays "Locked in".
3. **T7 emergency.** While ringing, use the gear → Emergency disarm → hold 3 s. Everything stops. Then Resume.
4. **T3 restart.** Alarm 5 min ahead, then restart the iPhone without unlocking it. Does it fire? Record the result.
5. **T2 force-quit.**
6. **P2 Clock clash.** A Clock alarm in the same minute: does WakeLock keep pulsing afterwards?
7. **P3 Watch mirroring.** Find which Watch setting controls mirroring.
8. **T4 Watch disconnected.** Record where it vibrates.
9. **D10.** Turn off Alarms for WakeLock in iOS Settings: are pending alarms removed?
10. **P4 permission revoked** → Home shows "Not armed".
11. **Nights 1–2.** A real alarm with Sleep Focus and Low Power Mode on. On night 2, don't open the app: it should still fire.
12. **Visual pass** on your iPhone plus one large Dynamic Type size.

## 7. App Store readiness
**Done:**
- privacy manifests, encryption key, purpose strings
- in-app policy and support links (placeholder URLs)
- single silent asset, no debug UI
- honest copy
- review notes, reviewer steps and recording script (`docs/APP_REVIEW_SUBMISSION.md`)
- privacy and support pages (`site/wakelock/`)
- App Store copy, keywords and screenshot plan (`docs/APP_STORE.md`, Figma page 07)

**Remaining before submission:**
- real domain and email (§9)
- device tests, especially D10, T4 and P2–P3
- a real Watch photo for screenshot 02 (flagged red in Figma)
- the Watch demo video
- confirm every bracketed claim in the review notes

**Main review risks:**
- **Medium:** Stop deliberately doesn't end the morning (2.5.9). Mitigations: the "Open" button, emergency disarm always reachable, and honest notes.
- **Low–medium:** hundreds of AlarmKit alarms (2.5.1; Apple engineer: "not the intended design").
- **Medium:** a reviewer without a Watch (2.1). Mitigation: quick test plus video.
- **Speculative only:** the silent sound file. No rule against it.

## 8. Commercial
See `docs/COMMERCIAL.md`. The recommendation:
- **Target:** Apple Watch owners aged 25–45 who share a bed.
- **Price (owner decision 2 Dec, proposed, pending approval):** subscription. Annual **A$49.99/yr** with a 3-day free trial (the default). Monthly **A$9.99/mo**. Exit offer: **A$29.99 for the first year**. The earlier lifetime recommendation is withdrawn.
- **Not built:** payments, accounts and analytics. That needs your approval.

## 9. Since the last handover (2 Dec, part 2)
- **Duration:** 15 min is the default, and 30 min is still available. Existing installs move to the new default with a one-time banner. The move never happens while a morning is running.
- **ikarus.online:** pages prepared at `/wakelock/`, `/wakelock/privacy/` and `/wakelock/support/` (`site/`). Not deployed. The in-app links point to them. Email: `wakelock@ikarus.online`.
- **Regression review against `release/v1.0-overnight-pass`** (`docs/REGRESSION_REVIEW.md`). Fixes:
  - silent copies under the removed test-sound names, so an old armed alarm can never ring loud
  - the alert's **Open** button stops only its own alert, so no alert is left stuck ringing
  - a morning that started long ago and was never armed is never started late
  - I'M UP also ends a re-keyed copy of the same morning
  - the stale project generator now refuses to run
- **StoreKit 2:** prepared on **`design/signature-store`**, OFF (`Store.isEnabled = false`), and deliberately **not merged** into the RC until the RC compiles. It's kept up to date with the RC.
  - ⚠️ That branch was built for a cancelled **lifetime** model. See `docs/MONETISATION_FLAG.md` on that branch. It must be rebuilt as auto-renewable subscriptions after pricing approval. Do not merge it.
  - Restore via `AppStore.sync`, with entitlements from verified `currentEntitlements`.
  - When locked, only *new* mornings stop arming. Full design: `docs/MONETISATION.md` on that branch.

## 10. Needs your approval or input
1. **Deploy the ikarus.online pages** and create `wakelock@ikarus.online` (see `site/README.md`).
2. **StoreKit:**
   - Approve the subscription prices and the paywall funnel (Figma page 09, section 6). Then the StoreKit layer gets rebuilt as a subscription group.
   - Then activate, following that doc's checklist.
3. **Known limit:** the pending-alarm budget counts alarms, not days. With two separate alarms per day, only the next day is armed ahead, and the Home "Armed through …" line shows it. Changing this is possible, but it costs more pending alarms.
4. **Merging:** after the device tests pass, merge `design/signature` → `main` and tag it. Fallback: `release/v1.0-overnight-pass`.

## 11. Readiness scores (evidence-based, out of 100)
| Area | Score | Why |
|---|---|---|
| Visual quality | 72 | Closely matched to Figma and reviewed by a designer, but never rendered. Unknown spacing/clipping issues likely. |
| Functional completeness | 85 | Every screen and control is wired to the real engine and reviewed for dead ends. Minus: the Shortcut, placeholder URLs, and the notification result screen. |
| Engineering quality | 70 | Clean separation, 91 tests, a regression review against the hardware-tested release, five reviews, but **uncompiled**. Expect a handful of compile fixes, and the tests haven't run. |
| Alarm reliability | 70 | The core mechanism is device-proven (v0.1/v1.0). The new engine fixes are logically reviewed but not device-tested. Open unknowns: restart-before-unlock, Clock-alarm clash, Watch disconnect. |
| User experience | 78 | The full journey has been reviewed as a first-time customer and its S1/S2 issues fixed. Not yet felt on a real morning. |
| App Store readiness | 60 | Compliance work done; blocked on real URLs, a real Watch screenshot, the video and device-verified claims. Medium 2.5.9 risk remains. |
