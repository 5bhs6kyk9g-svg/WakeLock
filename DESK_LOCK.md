# Desk Lock: feasibility, architecture, status

*Branch `feature/desk-lock`, 2 Dec 2026. Not merged into `main`.*

**Concept:** a work-session alarm that doesn't stop until you're at your Mac.

**Labels used below:**
- **[DOC]**: Apple documentation
- **[DTS]**: Apple engineer or DTS forum reply
- **[REPORTED]**: a developer forum anecdote
- **[TESTED-MAC]**: run here, on this Mac
- **[UNIT]**: covered by `swift test`
- **[DEVICE ⏳]**: needs your iPhone, Watch and Mac

## 1. Feasibility findings

| Question | Finding | Evidence |
|---|---|---|
| Can anything cancel AlarmKit alarms without WakeLock's own code running? | **No.** Only `AlarmManager` inside the app process can. There's no server-side or remote cancel API. | [DOC] AlarmKit API surface |
| Mac → silent push (APNs / CloudKit) → iPhone cancels | **Unreliable.** Silent pushes are "not guaranteed", throttled to a few an hour, and dropped after force-quit. No entitlement bypasses this. | [DOC] "Pushing background updates to your App"; [DTS] forum 803102; QA1917 |
| Button on the ringing alarm runs app code | **Supported.** A `secondaryButton` with `.custom` behaviour plus a `secondaryIntent` LiveActivityIntent runs in the app process, launched in the background. But some devices reportedly never call `perform()` from the lock screen or Dynamic Island. The time budget isn't documented, and whether the Watch's Stop runs it is unknown. | [DOC] LiveActivityIntent; WWDC25 session 230; [REPORTED] 855611, 807710, 815064 |
| Network I/O from that intent | Not forbidden but undocumented. | — |
| iPhone → Mac over the local network | Works once **Local Network** permission is granted in the foreground. While it's still undetermined, background requests are silently denied. | [DOC] TN3179 |
| Mac presence detection | Public APIs: `CGEventSource.secondsSinceLastEventType` (idle time) and `CGSessionCopyCurrentDictionary` (console session and lock state). The `com.apple.screenIsLocked` notifications are "implementation details, not API". A sleeping Mac runs no app code. | [DTS] 850327 |
| Bluetooth proximity | Not restored after force-quit, and proximity is fuzzy. Rejected. | [DOC] TN3115 |
| QR or rotating code from the Mac | Needs no network or server and doesn't depend on background execution. The app is in the foreground when you scan, so iOS always runs the cancellation. | Same pattern as Alarmy's barcode mission |
| Mac switched on vs. a real person at it | Distinguished by requiring the screen to be **unlocked** and either **keyboard/mouse input within 15 s** or a click on **"I'm at my desk"** within 2 min. Being switched on isn't enough. A mouse-jiggler could fake idle time, but not the rotating code. | [UNIT] PresencePolicy; [TESTED-MAC] a locked Mac answers "away" |
| Infrastructure and recurring cost | **None.** No server, no CloudKit container (which would be permanent), no APNs key. Everything is peer-to-peer or offline. | — |
| App Store risk | No guideline targets hard-to-dismiss alarms. But DTS called "preregistering sibling alarms" (WakeLock's 5 s chain) "probably not the intended use", so expect scrutiny under 2.5.4. The Local Network prompt needs a clear purpose string. This matters only if WakeLock is ever submitted. | [DTS] 852856 |

### Feasibility rating per architecture

| Architecture | Rating | Estimated reliable operation | Decision |
|---|---|---|---|
| **D. Rotating code or QR on the Mac, scanned or typed in WakeLock** | High | ~95%. Fails only if the Mac is off or broken, which the override covers. | **Primary path, built** |
| **C. WakeLock open on the phone polls the Mac over Wi-Fi and ends the session when you're present** | Medium-High | ~85–90%. Needs the same network, a granted permission, and WakeLock open. | **Built** (automatic finish) |
| **B. "At desk" button on the ringing alarm → background intent → Wi-Fi check** | Medium | ~65–80% | **Built as experimental.** Never relied on. |
| A. Mac → silent push → automatic cancel | Low | ~30–50% | Not built. It would need a permanent iCloud container or an APNs key, and Apple says delivery isn't guaranteed. |
| E. Bluetooth | Low | ~30–50% | Not built |

**Untested idea worth one experiment later:** a *visible* push to a Notification Service Extension that calls `AlarmManager.cancel`. NSEs run even after force-quit, but whether AlarmKit can be used from one is unknown (forum 848412). It needs an APNs key, and it is not needed for this MVP.

**Key principle:** a successful network request is never treated as cancellation. Only a cryptographically verified proof (code or signed presence) leads WakeLock to cancel. It then re-reads AlarmKit to confirm the alarms are gone (the same verify-and-retry as I'M UP). Attendance is recorded only when that check passes.

## 2. Architecture

```
iPhone (WakeLock)                                   Mac (WakeLock Desk, menu bar)
─────────────────                                   ─────────────────────────────
Desk Lock schedule → same 5 s silent sequence        Pairing: 256-bit secret, shown once as QR
  (keys suffixed "-desk"; wake keys unchanged)          wakelock://pair?m=<macID>&n=<name>&s=<secret>
I'M UP refuses desk sessions                         Rotating code: HMAC-SHA256(secret, 30 s step),
                                                        6 digits (RFC 6238 truncation), QR =
End paths:                                              wakelock://desk?m=<macID>&c=<code>
 1 Scan QR / type code (in-app or Camera app) ──────▶ verified OFFLINE on the iPhone (±2/+1 steps)
 2 App open: every 3 s, signed request ── Wi-Fi ───▶ Bonjour _wakelockdesk._tcp, answers only
   (HMAC over nonce + sessions)          ◀── signed ─   authenticated requests; reply is
                                                       HMAC(secret, nonce|present|locked|idle|ts)
 3 "At desk" alarm button → DeskCheckIntent → path 2 from the background
 ⚠ Emergency override: hold 3 s (was 5 s; owner decision 5 Dec 2026) → always ends it; logged, breaks the streak
Attendance: atDesk(method, time-to-desk) / override / missed (sequence ran out)
                                                     Sessions synced from the iPhone → code window
                                                     opens automatically when a session starts
```

**Files**
- `Shared/Core/DeskLock.swift`: codes, pairing, protocol, presence policy, attendance. Pure logic, unit-tested.
- `WakeLock/Desk/`
  - `AlarmEngine+Desk.swift`: end paths, polling, intent handler, attendance
  - `DeskLAN.swift`: Network.framework client
  - `DeskStore.swift`: Keychain (after first unlock, this device only) and attendance store
  - `DeskViews.swift`: the screens
- `Shared/DeskCheckIntent.swift`: the "At desk" alarm button.
- `DeskMac/`: macOS companion app.
  - Its project is generated by `scripts/generate_mac_project.rb`.
  - It has a separate bundle ID, `com.wakelock.desk.mac74fca0`, and is signed with your Apple Development certificate.
  - It is not sandboxed. Its identity lives in `~/Library/Application Support/WakeLockDesk/identity.json` (mode 0600).
- `Tools/desk_probe_main.swift`: test harness that runs the iPhone's real network client on the Mac.

**What is unchanged for wake schedules:**
- the alarm engine, sound, interval and duration
- the reconciler and ledger
- I'M UP
- the v1.0 key format

Regression tests cover this: old schedule and ledger JSON decode as wake, wake keys are byte-identical, and switching mode re-arms only that occurrence.

## 3. Test results so far

| Check | Result |
|---|---|
| `swift test` | **49 tests, 0 failures.** 34 existing plus 15 Desk Lock, including RFC 6238 SHA-256 vectors, one-time codes, replay, forgery, stale-answer, request freshness and presence-policy checks, and the regression tests. |
| Independent code review | 11 findings. Fixed: <br>• pairing links need in-app confirmation and are refused during a session<br>• automatic paths end only a session that is ringing or has started, never an upcoming one<br>• proof and override end only the Desk Lock session they target<br>• I'M UP never silences desk alarms<br>• missed sessions are recorded before reconcile drops them<br>• emergency disarm is recorded as an override<br>• one shared in-flight Mac check<br>• Keychain updated in place and reloaded on foreground<br>• attendance history never overwritten by an unreadable file<br>• each code works once, with lockout after 5 wrong codes<br>• the Mac rejects stale or replayed requests<br>• listener leak fixed<br>Not fixed (documented): Bonjour rename on name collision; presence faked by screen sharing or synthetic input; possible new-key twin while editing a running session. |
| iOS build, simulator and device | Succeeded. Installed on the iPhone as **v1.1 (build 2)** and launched. |
| Mac app build | Succeeded, signed "Apple Development: LIAM P M GLEESON", team U3SZLD2NU2. Installed at `/Applications/WakeLock Desk.app` and running. |
| [TESTED-MAC] Code from the running Mac app, verified with the iPhone verification code | VERIFIED. A wrong code was REJECTED. |
| [TESTED-MAC] iPhone network client → running Mac server, over loopback | Signed answer in **10–18 ms**. A forged secret got no answer. Unauthenticated requests were logged as rejected. Sessions synced to the Mac. |
| [TESTED-MAC] Presence while the Mac was locked, even after "I'm at my desk" | Correctly answered **away (locked, idle 385 s)**. |
| Bonjour advertisement | **Pending.** The Mac didn't advertise because your Mac was locked when it ran, so macOS's Local Network prompt for WakeLock Desk couldn't be answered. Allow it when you see it. |
| Simulator | Couldn't be used: AlarmKit authorization fails in the simulator (logged error), and the simulator tool wasn't approved. |
| Everything on real hardware | **Not verified.** See TESTING.md, tests DL1–DL9. |

## 4. Remaining blockers and risks

1. **macOS Local Network permission:** you must click Allow once on the Mac. Without it the phone can't find the Mac over Wi-Fi, though code/QR still works.
2. **iOS Local Network permission:** asked when you pair. If you deny it, only code/QR works.
3. **"At desk" alarm button:** may never run on your device (reported on iOS 27). That's why it is experimental (test DL6).
4. **Sleeping or locked Mac:** it can't answer. You wake and unlock it, then it answers or shows the code. That is by design.
5. **Self-cheating that remains possible** (this is an accountability tool, not a security boundary):
   - pairing a fake "Mac" outside a session with an authenticator app holding the secret
   - Screen Sharing or Universal Control input counting as presence
6. **Bonjour name collision:** if two instances run, or after some sleep cases, the Mac's service may be renamed and Wi-Fi checks fail. The code still works.
7. **Cheating:**
   - Screen-sharing to the Mac from bed would defeat it.
   - So would a photo of the code, but only within about 90 s.
   - A mouse-jiggler fakes Wi-Fi presence but not the code.
8. **Background launch of WakeLock for the intent:** this relies on SwiftUI `App.init` setting the bridge, which is unverified.
9. **The physical escape hatch still exists:** a physical button stops the *current* alert, and the next one comes 5 s later. Deleting the app, or turning off its Alarms permission, ends everything. This is intended: you're never trapped.

## 5. Design (Figma, awaiting your approval)

[WakeLock — Desk Lock](https://www.figma.com/design/Jhl9R7aQ6mf8zPaWU7k0XQ), page "Desk Lock — Proposed". It has 13 frames:
- cover
- Home, dark and light
- ringing, dark (waiting) and light (Mac sees you)
- scanner
- schedule editor
- Settings → Desk Lock
- attendance
- override
- Mac menu-bar popover
- Mac full-screen code
- Mac pairing

The current in-app screens are functional MVP UI, built before design approval per the brief. They will be restyled to the approved frames.

**Proposals to decide:**
- a "Show code on Mac" toggle
- a per-schedule "one-tap end on Wi-Fi" option
- the override's confirm step after the hold
- how long before a session counts as "missed" (currently: when the 30 min sequence runs out)

## 6. Commercial assessment (brief)

Prices are from aggregator snapshots; check them before use.

- **Direct competition:**
  - None found that needs you at a *computer*.
  - The closest are scan-to-dismiss alarms: Alarmy (barcode mission, about $42–60 a year, reportedly about $22M revenue in 2024), Kiwake, ScanStop and BarLock. All of them use a static sticker.
- **Adjacent products:**
  - Focusmate ($8–12 a month)
  - Opal ($99.99 a year)
  - one sec ($19 a year)
  - Freedom ($39.99 a year, or a lifetime option)
  - Structured
  - Beeminder and stickK
- **Differentiation:**
  - It proves you started *working*, not just that you got out of bed.
  - A rotating code can't be beaten with a photo of a sticker.
  - It's solo, with no booking, unlike Focusmate.
  - It acts before distraction blockers, at the moment of starting.
- **Target customer:** a solo founder, indie developer or student with an iPhone and a Mac and a fixed deep-work ritual, who likely already pays for focus tools.
- **Willingness to pay:** the evidence is indirect. People pay $20–100 a year for enforced behaviour change (Alarmy, Opal, Focusmate). There is **no direct evidence of demand** for a desk-presence alarm: no Reddit threads, waitlist or search data found. A missing competitor ≠ demand.
- **The Mac requirement:** CIRP estimates about 36% of US Apple customers own a Mac. It is probably higher among founders and developers, but that is unverified.
- **Packaging:**
  - Make it a **premium tier of WakeLock**, not a standalone app.
  - Suggested pricing: about $4.99 a month or $29.99 a year, a 7-day trial, and a possible $59.99 founder lifetime.
  - Spin it out only if usage proves it.
- **Cheaper ways to test demand first:** a landing page or waitlist, or a "static desk QR" lite mode that needs no Mac.
- **Hooks:**
  - "Your alarm doesn't stop until you're at your desk."
  - "The alarm that clocks you in."
  - "Show up. Literally."
  - "Snooze is not a work ethic."
- **Video concepts:**
  - 4 AM real-time walk to the desk, then scan
  - "I tried to cheat my own alarm"
  - Day 1 vs Day 30 streak
  - couch vs desk at 5:30 PM
  - close-up of the rotating menu-bar code

Not market-validated.
