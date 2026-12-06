# Settings audit: what could go (4 Dec 2026)

**Update 6 Dec 2026:** steps 1–3 are done (S1–S3, S5–S10, S12, D3–D5, E7, W2–W3). The values these controls set are now fixed: 5 s, 30 min, 3 mornings, Silent, escalation after 5 min, and wind-down at 30 min before plus at bedtime. Step 4 is done too: Type now sets where an alarm is dismissed ("Wake · iPhone" / "Work Lock · Mac"), and Repeat is day chips plus an "Every day" button, with no days meaning it rings once. E6 (dropping Audible) has not been done.

**Originally (4 Dec): nothing removed yet.** This lists every setting and option in WakeLock v1.2 (`feature/commitments` at 18299b4), with a call on each one.

- **Remove:** overkill.
- **Merge:** two controls that are really one decision.
- **Keep:** still needed.

## Summary
| | Controls today | After the proposals below |
|---|---|---|
| Settings screen | 22 | 9 |
| Alarm editor | 9 | 6 |
| Wind-down screen | 6+ (one per reminder) | 3 |
| **Total** | **≈ 37** | **≈ 18** |

## Settings screen
| # | Control | Options | Call | Why |
|---|---|---|---|---|
| S1 | Vibration → Every | 5, 10, 15, 20, 30, 60 s | **Remove** (fix at 5 s) | The design depends on 5 s. At that spacing the alarms stack on the Watch into one continuous buzz. Any other value makes it easier to sleep through. |
| S2 | Vibration → For | 5–60 min (7 options) | **Remove** (fix at 30 min) | 30 min is the tested value. Longer uses up the iOS alarm budget; shorter defeats the point. |
| S3 | Upcoming → Keep armed ahead | 1, 2, 3, 5, 7 mornings | **Remove** (fix at 3) | The iOS alarm budget caps this at about 3 anyway, and every I'M UP tops it up. |
| S4 | Upcoming → per-morning list | read-only rows | **Merge** into one status line, e.g. "Next 3 mornings armed ✓" | The rows repeat what the Home hero already says. |
| S5 | Advanced → Silent sound | 5 silent variants | **Remove** (always "Silent") | All five are silent. Only "Silent (recommended)" has been verified on your iPhone and Watch. The others were early experiments. |
| S6 | Permissions section (Alarms, Reminders, Open iOS Settings) | 3 rows | **Remove** | Duplicates the new Sleep → Permissions screen, which covers all four permissions. |
| S7 | Run Quick Test | button | **Merge** into one "Test alarm" menu | Five separate test buttons (S7–S10, D4) are developer tools. |
| S8 | Run Escalation Test | button | **Merge** into the test menu | |
| S9 | Run Overlap Test | button | **Remove** (or keep in the menu) | Only used to verify the engine on 3 Dec. |
| S10 | Verify Alarms Now | button | **Remove** | The app already re-checks alarms on every launch, foreground and I'M UP. |
| S11 | Diagnostics | link | **Keep**, but move to the bottom under "Developer" | Needed when something goes wrong. |
| S12 | Resume Arming | button (only when paused) | **Remove from Settings** | Home already shows it in the same state. |
| S13 | Emergency Disarm | button + confirm | **Keep** | Safety. |
| S14 | Sleep → Wind-down / Blocking / Permissions | 3 links | **Keep** | New hub. Permissions could hide once everything is granted. |

## Desk Lock (in Settings)
| # | Control | Call | Why |
|---|---|---|---|
| D1 | Paired Mac rows (swipe to unpair) | **Keep** | |
| D2 | Pair a Mac / Pair another Mac | **Keep** | |
| D3 | Check Mac connection | **Remove** | The app checks the Mac automatically whenever sessions change, and during a Desk Lock. |
| D4 | Run Desk Lock Test | **Merge** into the test menu (S7) | |
| D5 | Attendance link | **Remove** | Same data as Home → Consistency → All records (07A), which has a Work filter. |

## Alarm editor
| # | Control | Options | Call | Why |
|---|---|---|---|---|
| E1 | Type | Wake / Work Lock | **Merge with E4** | You only ever use Wake + iPhone or Work Lock + Mac. Wake ended at the Mac, or Work ended on the iPhone, makes no sense. One choice can set both. |
| E2 | Time | time picker | **Keep** | |
| E3 | Sleep schedule toggle + wheel | wake-ups only | **Keep** | It drives wind-down, blocking and the Live Activity. |
| E4 | Dismiss on | iPhone / Mac | **Merge into E1** | See E1. |
| E5 | Repeat | segmented (every day / weekdays / custom), then day chips for custom | **Merge**: day chips only, with an "Every day" shortcut | Two controls for one decision. |
| E6 | Alarm | Silent / Audible / Escalation | **Keep**, but consider dropping Audible | Escalation (silent, then sound) covers "make noise if I don't get up". Plain Audible has no use case you've mentioned. |
| E7 | Escalate after | 2 / 5 / 10 / 15 min | **Remove** (fix at 5 min) | One number you'll never change. |
| E8 | Name | text | **Keep** | ("GET UP NOW") |
| E9 | Delete alarm | button | **Keep** | |

## Wind-down screen
| # | Control | Call | Why |
|---|---|---|---|
| W1 | Wind-down reminders on/off | **Keep** | |
| W2 | Reminder rows: change minutes, remove, add (up to 3) | **Remove** (fixed 30 min before + at bedtime) | That's the default you already have. Editable offsets are rarely touched. |
| W3 | At bedtime toggle | **Merge into W1** | |
| W4 | Bedtime countdown (Live Activity) on/off | **Keep** or make always-on | It works and you liked it. One toggle is cheap. |
| W5 | Sleep Focus help link | **Keep** | It's guidance, not a setting. |
| W6 | Verify with Apple Health | **Keep** | |

## Blocking screen (just redesigned, already lean)
These are fine as they are: the master toggle, Apps & categories, the read-only schedule and the hold-to-unlock.

## Home
These all stay: + (add alarm), gear, the per-alarm enable toggle, I'M UP, "End it, I'm already up", and the Bedtime and Consistency links.

## Suggested order if you approve
1. **Quick wins, no behaviour change:** S6, S10, S12, D3, D5.
2. **Fix values you never change:** S1, S2, S3, S5, E7, W2/W3. Existing alarms keep working; the hidden values just stop being editable.
3. **Fold the tests into one menu:** S7–S9, D4.
4. **Simplify the editor:** E1+E4 and E5. This touches the editor UI and the schedule model's defaults, so do it last.
