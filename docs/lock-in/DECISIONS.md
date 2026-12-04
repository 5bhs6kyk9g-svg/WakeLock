# Owner decisions — 4 Dec 2026 (preliminary, pending owner review of Figma)

Status: preliminary. **No redesigned production UI until explicit owner approval.** Nothing renamed. All existing branches and functionality preserved.

| # | Topic | Decision |
|---|---|---|
| 1 | Strictness exits | Locked In: Emergency only. Flexible: tap + confirm. Committed: reason + 3-s hold. Locked In "5-min wait" (Option B, frame 56:3591) rejected. |
| 2 | Free tier | None initially. 3-day trial (annual) + recurring subscriptions (annual default, monthly). |
| 3 | Emergency disarm scope | Default: stop the **current** alarm (this morning) and preserve future commitments. Separate, explicit option: disable future alarms. Engine change — validate on an isolated branch first. |
| 4 | Audible fallback | Configurable. Clear warnings and safeguards for users who have not confirmed wrist delivery via a test alarm. Engine change — validate first. |
| 5 | Settings | Hides the tab bar. Approved. |
| 6 | Daily philosophy | ON by default, subtle, one-tap disable. Part of product identity. (Supersedes the earlier opt-in recommendation.) |
| 7 | Creator Mode | Prioritise a technical proof of concept for the Creator Browser. Timed native unlock (Creator Windows) does not solve the owner's problem; it remains a fallback only. |
| 8 | Family Controls | Prepare the full distribution-entitlement application package and exact submission steps. |
| 9 | Exit offer | Pricing deferred until the standard subscription strategy is settled. |
| 10 | Brand | Re-examine launching as LOCK IN from day one (little WakeLock equity). Investigation only; do not rename or change bundle IDs. |

## Validation work in progress
- Alarm engine: emergency scope + audible fallback (logic + tests on an isolated branch; device tests).
- Family Controls: development-entitlement proof of concept + device tests; distribution application package.
- Creator Browser: WKWebView proof of concept + legal/ToS analysis + device test matrix.

## Validation status (4 Dec 2026)
| Work | Branch | Status |
|---|---|---|
| Emergency scope + audible fallback (logic, debug hooks, device protocol V1–V12) | `validation/alarm-engine` | Core: 242/244 tests pass on Linux Swift 6.1.3 (2 = harness path artefact). App code syntax-checked only; needs Xcode build + device tests. Production emergency button unchanged. |
| Family Controls application package + dev PoC + DT-01–DT-14 | `validation/family-controls` | Core 16/16 tests pass. App/extensions uncompiled. Owner submits. Privacy policy must be corrected first. |
| Creator Browser PoC + legal risk + ~70 device tests | `poc/creator-browser` | Kit 31/31 tests pass. App uncompiled. Go/no-go after device tests + written legal opinion. |
| Brand at launch | `docs/lock-in/BRAND_LAUNCH.md` | Recommendation: not "LOCK IN" as the name; "WakeLock" alone likely taken on the App Store. |

Pending owner decisions: emergency "this morning" scope (wake-up only vs all ringing commitments); audible default before Watch confirmation; include `.activityreport` in the Family Controls request.

## Owner decisions — round 2 (4 Dec 2026)
| # | Topic | Decision |
|---|---|---|
| 11 | Emergency disarm scope | Stops the current **wake alarm only**. Future alarms and unrelated commitments (Desk Lock, Focus, bedtime blocking) are preserved. Every other active restriction keeps its own accessible emergency exit. |
| 12 | Audible fallback default | Approved: audible after 5 min for users who have not confirmed wrist delivery — only if clearly explained and explicitly authorised during setup. |
| 13 | Screen Time report extension | Include `.activityreport` in the Family Controls request if it supports planned functionality and suits the application. |
| 14 | Brand | Explore broader names around LOCK IN, environmental design, discipline and intentional living; do not position the product as only a silent alarm. Nothing renamed yet. |
| 15 | Creator Browser | Preliminary technical feasibility before legal spend. No bypassing platform security or restrictions. |
Philosophy unchanged: **Make discipline the default.**
