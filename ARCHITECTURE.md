# WakeLock architecture (v1.2, `feature/commitments`)

## One engine, independent commitments
```
WakeSchedule  (a "commitment": wake-up or Work Lock)
  kind: wake | work
  dismissal: iPhone (endMode .wake) | Mac (endMode .desk)
  alarmMode: silent | audible | escalate (+ escalateAfterMinutes 2/5/10/15)
  bedtime: ClockTime?          (sleep schedule, wake-ups only)
        │
        ▼
Planner  ──►  Occurrence (one sequence; profile = kind+dismissal+mode; key = start+shape+profile suffix)
        │     Only same-profile overlaps merge. Different commitments stay separate even if they overlap.
        ▼
Reconciler ──► plan: cancel / schedule / keep running. A started sequence is never replaced by an edited twin.
        │
        ▼
AlarmEngine (iOS, AlarmKit) ──► one .fixed alarm per fire date; per-alarm sound (silent file / audible file)
        │
        ├─ I'M UP           ends only the active iPhone-dismissed sequence
        ├─ Mac proof        ends only the active Desk Lock sequence (code/QR/LAN/intent)
        └─ Override/disarm  ends any; recorded as override
        ▼
AttendanceRecord (category wake/work/bedtime) ──► Adherence (day status, streaks, month stats)

SleepPlan (bedtimes from wake schedules) ──► WindDown notifications, bedtime check-in / Health, blocking window
```

The sleep schedule is **not** a second alarm system. A wake-up schedule carries an optional bedtime. Its wake time is armed by the same Planner, Reconciler and AlarmKit path as every other commitment.

## Independence guarantees (unit-tested in `CommitmentTests`)
- Wake-ups and work sessions are separate sequences, even when they overlap.
- An I'M UP dismissal records a dismissed window scoped to that commitment's schedule IDs, so it can't suppress a later or overlapping work session. Legacy windows with no IDs still match everything, and they expire within 24 h.
- `endActive` stops and cancels only the target sequence's alarms. Alarms of every other tracked sequence are protected. Untracked orphan alarms can only be ended by I'M UP or the override.
- While a commitment's sequence is running, the engine refuses to change its kind, dismissal or alarm mode. The Reconciler also skips any edited twin for the same schedule, so the original sequence keeps running and can't be escaped by editing, disabling or deleting it.

## Migration
- v1.0 schedules decode as silent wake-ups dismissed on iPhone.
- v1.1 Desk Lock schedules decode as silent work sessions dismissed on the Mac.
- Old ledger entries and attendance records decode with defaults: attendance becomes `.work`.
- Occurrence keys for those profiles are unchanged, so upgrading re-arms nothing.

## Limits and battery
- **Alarm budget:** every sequence starting within the arm-ahead horizon, capped by the learned iOS limit. Several commitments a day multiply the alarm count. For example, three 30-minute sequences at 5 s are 1,080 alarms a day. If iOS refuses, the existing learn-and-degrade logic keeps the next sequence and arms fewer days ahead.
- **Battery:** nothing runs in the background except AlarmKit itself. The Mac LAN poll runs only while WakeLock is open during a started Desk Lock session.
- **Wind-down** uses at most 48 pending local notifications, within iOS's 64 limit, refreshed on every reconcile.

## Platform boundary (for future Android, Wear OS and Windows engines)
- `Shared/Core` is pure Foundation with no AlarmKit, UIKit or SwiftUI:
  - Planner, Reconciler and Ledger
  - Adherence, SleepPlan, WindDown and BedtimeVerifier
  - Desk Lock crypto and protocol
- `PlatformAlarmBackend` documents the 4-call contract a platform engine needs: list, schedule with an audible flag, cancel, stop.
- The Desk Lock wire protocol (TOTP and signed JSON lines over Bonjour TCP) is platform-neutral, so a Windows companion could implement it as-is.

## Cross-platform feasibility (research only, 3 Dec 2026)
This summary came from a research agent working from its own knowledge of the docs, without fetching pages in this run. **Treat it as unverified until the cited docs are checked.** No Android or Windows work has started.

| Platform | Verdict | How | Hardest blocker | Est. reliability |
|---|---|---|---|---|
| Android phone | Feasible | `AlarmManager.setAlarmClock()` (Doze-exempt) wakes a foreground service that loops a `VibrationEffect` with alarm usage until an in-app action; no 5 s chain needed. Re-register on `BOOT_COMPLETED`. | OEM battery killers (Samsung, Xiaomi, Huawei); exact-alarm and full-screen-intent grants; Android 14+ lets users swipe away ongoing notifications (FGS keeps running) | ~90% Pixel, ~75% Samsung, ~55% Xiaomi/Huawei without setup |
| Wear OS (Pixel, Galaxy Watch) | Partial | Companion watch app: phone sends a Data Layer message, watch runs a foreground service, Ongoing Activity and a vibrate loop. Bridged notifications are the fallback (throttled; Android 15 notification cooldown) | Watch background limits; extra watch-app install | 60–75% |
| Garmin (Connect IQ) | Partial, low | Mirrored phone notifications only. `Attention.vibrate()` only in foreground; background service ~30 s and at most every 5 min | No persistent vibration API | ~40% |
| Fitbit | Not feasible | Third-party SDK wound down; mirroring only | No platform | — |
| Huawei (HarmonyOS) | Partial, low | Wear Engine phone↔watch messaging; HMS and AppGallery needed | Ecosystem and review | low |
| Amazfit (Zepp OS) | Partial, low | Mini-program with a Vibrator API, heavy background limits; else notification forwarding | Background limits | ~35% |
| Silent → audible on Android | Feasible | Vibrate-only, then audio with `USAGE_ALARM` (alarm stream, passes DND "alarms" exception) | Total-silence DND | ~90% |
| Desk verification on Android | Feasible | `NsdManager` (mDNS); Android 16 local-network permission coming. TOTP/QR always works | AP isolation on some Wi-Fi | LAN ~80%, code ~99% |
| Windows desk companion | Feasible | `GetLastInputInfo` (idle), `WTSRegisterSessionNotification` (lock/unlock), native `DnsServiceRegister` (mDNS, Windows 10+), HKCU Run key for launch at login | Code-signing cost (~$10/month Azure Trusted Signing where eligible, or $200–600/year OV/EV) and SmartScreen reputation; **paid, so needs your approval** | ~90% |

**Recommendation:** if WakeLock ever goes beyond Apple, do an Android phone engine plus a Wear OS companion first, and don't promise Garmin, Fitbit, Huawei or Amazfit. A Windows companion is cheap to build because the protocol already exists; signing is the only real cost.

## Apple feasibility findings (3 Dec 2026)
| Question | Finding | Status |
|---|---|---|
| Silent → audible escalation in AlarmKit | Each alarm has its own sound, so later alarms in the chain use `alert_audible.caf`. **Feasible.** Custom sounds play once and don't loop, so the file is 4.8 s for the 5 s spacing. One iOS 26.5 report says a bundled CAF played the system default instead [A3], so this must be heard on device (C2) | Implemented, unverified |
| Dismissing one alarm ends the sequence? | No. Every alarm is separate, which is unchanged from v1.0 and device-verified on the prototype | Verified (v0.1) |
| Turn Apple's Sleep Focus on or off | **No public API.** Alternatives: Health's Sleep Schedule turns on Sleep Focus itself, or a Shortcuts personal automation at bedtime with "Set Focus". WakeLock shows both and never calls its own state Sleep Focus | Guidance implemented |
| Distraction blocking | FamilyControls (individual) + ManagedSettings + DeviceActivity. Development needs a paid team plus an explicit App ID; distribution needs Apple approval per bundle ID. See BLOCKING.md | Implemented, needs capability build |
| Health sleep data | HealthKit read of `sleepAnalysis`. Apple hides whether read access was denied, so no data counts as "not verified" | Implemented, needs capability build |
| Bedtime "asleep" claim | Never inferred from a locked phone or blocked apps. Only check-in (self-reported) or Health | By design |
| Alarms after reboot or force-quit | AlarmKit persists them; alarms break through Focus [A1] | Apple DTS |
| Late alarms when locked | Reports of alarms 20 s to 4 min late, or missing, on 26.5 [A4] | Watch on device |

[A1] https://developer.apple.com/forums/thread/797158 · [A2] https://developer.apple.com/forums/thread/802620 · [A3] https://developer.apple.com/forums/thread/836432 · [A4] https://developer.apple.com/forums/thread/825427

## Proposed designs (awaiting approval)
Figma page "WakeLock V2 — Proposed": https://www.figma.com/design/Jhl9R7aQ6mf8zPaWU7k0XQ?node-id=8-2. The in-app screens are functional placeholders until a concept is approved.
