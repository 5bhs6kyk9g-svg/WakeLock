# App Review submission pack (copy-paste ready)

Fill the `{{…}}` placeholders. Everything else matches the release-candidate build on `design/signature-fixes` (iOS 26.1+, defaults 5 s spacing × 15 min (30 min optional), 2 mornings ahead: 360 pending by default, ≤ 720 at most, one bundled `silence.caf`). **Re-check these numbers against the final build before pasting.**

The in-app Support and Privacy Policy rows open the URLs in `AppLinks` (`WakeLock/Views/DesignSystem.swift`), which point to `https://ikarus.online/wakelock/support/` and `https://ikarus.online/wakelock/privacy/`. The pages are prepared in `site/wakelock/` but not deployed.

## App information
| Field | Value |
|---|---|
| Name | WakeLock |
| Subtitle (≤ 30) | Wake up. Not your partner. |
| Primary category | Utilities |
| Secondary category | Lifestyle |
| Age rating | 4+ (no objectionable content) |
| Price | Free download (Tier 0). With payments on: in-app purchases "3-Day Trial" ($0) and "WakeLock Lifetime" (US$9.99), see below. |
| Copyright | © {{year}} IKARUS PTY LTD |
| Privacy Policy URL | `https://ikarus.online/wakelock/privacy/` (same as `AppLinks.privacy`) |
| Support URL | `https://ikarus.online/wakelock/support/` (same as `AppLinks.support`) |
| Marketing URL (optional) | Leave blank (there is no `site/wakelock/index.html`) |

## Promotional text (≤ 170)
> Silent pulses on your Apple Watch that keep coming until you're out of bed and press I'M UP on your iPhone. You get up. Your partner sleeps on.

## Description
> Wake up. Not your partner.
>
> WakeLock wakes you with silent vibrations on your Apple Watch, so the person next to you keeps sleeping. And it doesn't let you drift back off. Dismiss a vibration on your wrist and another arrives seconds later. Your morning ends when you get up, walk to your iPhone and press I'M UP.
>
> HOW IT WORKS
> • Silent on your wrist. Your alarm vibrates on your Apple Watch with no sound in the room.
> • Keeps going. A new vibration arrives every few seconds for 15 minutes (up to 30 if you choose), or until you slide to end it.
> • Ends on your iPhone. Keep your phone outside the bedroom. Getting up to press I'M UP is the point.
>
> BUILT FOR REAL MORNINGS
> • Weekday, weekend and one-off alarms
> • Works with Sleep Focus and Silent Mode
> • A readiness check confirms your next mornings are set
> • A test alarm so you know it works before you rely on it
> • Emergency disarm in Settings whenever you need it
>
> PRIVATE BY DESIGN
> No account. No tracking. Your alarms stay on your iPhone.
>
> Requires iOS 26.1 or later, and an Apple Watch paired to your iPhone for silent wrist alarms.

Don't add a sentence about what happens without a Watch until DEVICE_TEST_PLAN T4 has been run on a device.

## Keywords (≤ 100)
`silent,vibrate,watch,wake,partner,couple,snooze,quiet,haptic,sleep,morning,get up,wrist,bedroom`

## What's New (v1.0)
> First release.

## App Privacy
- **Data collection:** No, we do not collect data from this app.
- **Tracking:** No.

## App Review Information
| Field | Value |
|---|---|
| Sign-in required | No |
| Contact | {{name}}, {{phone}}, {{support email}} |
| Attachment | Screen recording, 30–60 s (see the script below) |

### Notes (paste exactly)
Pick the bracketed variant that matches the device tests, and delete the other.

> WakeLock is a silent wake-up alarm for people who share a bed with someone who wakes at a different time.
>
> HOW IT WORKS
> WakeLock uses AlarmKit. For each wake-up it schedules a sequence of individual one-time alarms, by default one every 5 seconds for 15 minutes (the user can choose 5–60 seconds and 5–30 minutes). Each alarm uses a bundled silent sound file, so the alert is vibration-only. With a paired Apple Watch that mirrors iPhone alerts, the user feels a near-continuous vibration on the wrist with no sound in the room. WakeLock keeps at most two upcoming mornings scheduled (360 alarms with the default settings, never more than 720). It uses no background audio. Its only background work is a Background App Refresh task (UIBackgroundModes "fetch") that tops up the next mornings' alarms. Nothing in WakeLock runs at wake time; every alert is delivered by the system. Requires iOS 26.1 or later.
>
> HOW IT ENDS
> Each alert can be stopped with the normal system Stop control, and Stop works: it stops that alert. Because the user chose a repeating sequence, the next alert arrives a few seconds later. Each alert also has an "Open" button that opens WakeLock directly. The morning ends when the user opens WakeLock on the iPhone and slides to end (or taps I'M UP). This cancels the rest of that morning and leaves later mornings scheduled. This is the purpose of the app: the user keeps the iPhone outside the bedroom, so ending the alarm means getting up. Onboarding explains this (step 1, "How it works") before the first alarm is set. If nobody responds, the sequence ends by itself at the end of the chosen duration (30 minutes at most).
>
> HOW TO STOP EVERYTHING
> 1. In WakeLock, at any time (including while an alarm is ringing): tap the gear (top right of Home) → Emergency disarm → press and hold "Hold to disarm" for 3 seconds. This stops any ringing alert, cancels every WakeLock alarm and pauses arming until "Resume arming" is tapped. If ending a morning ever fails, an "Emergency disarm" link also appears right under the slider.
> 2. If WakeLock won't open: turn off Alarms for WakeLock in iOS Settings (Settings › Apps › WakeLock), or delete the app.
>
> TO TEST (about 2 minutes; no Apple Watch needed)
> 1. Open WakeLock. Skip or complete onboarding (it asks for Alarms permission; tap Continue, then Allow).
> 2. On Home, tap the gear (top right) → in the "Readiness" group, tap "Test alarm". Settings closes and Home counts down.
> 3. After about 15 seconds, 12 silent alerts arrive 5 seconds apart. Tap Stop on one: the next one still arrives a few seconds later. Tap "Open" on an alert: WakeLock opens.
> 4. On Home, slide "Slide to end the alarm" (or tap I'M UP below it). All remaining test alerts are cancelled.
> 5. Optional: gear → Emergency disarm (hold 3 seconds), then "Resume arming".
> On an iPhone without a Watch, [the alert appears on screen and vibrates silently / the alert appears on screen silently: CONFIRM WITH DEVICE_TEST_PLAN T4]. The attached video shows the same test on an Apple Watch.
>
> No account is required and no data is collected. The app makes no network connections; the Support and Privacy Policy rows in Settings open web pages in Safari.

**Before pasting:** confirm every behavioural claim against the final build:
- the defaults and ranges (5 s × 15 min default; 5–60 s, 5–30 min, 2 mornings)
- Test alarm timing (15 s lead-in, 12 alerts, about 1 min)
- that Emergency disarm stops a ringing alarm, and the 3 s hold
- the "Open" button on the alert (iOS 26.1+)
- iPhone-only behaviour (T4)

### In-app purchases (only when `Store.isEnabled` is true; see MONETISATION.md §8 and §10)
| | 3-Day Trial | WakeLock Lifetime |
|---|---|---|
| Product ID | `com.wakelock.app74fca0.trial3d` | `com.wakelock.app74fca0.lifetime` |
| Type | Non-consumable | Non-consumable |
| Price | Free (Price Tier 0) | US$9.99 |
| Display name | 3-Day Trial | WakeLock Lifetime |
| Description | Try WakeLock free for 3 days. Nothing is charged automatically. | Unlock WakeLock for life. One payment, no subscription. |
| Family Sharing | Off | On (irreversible) |
| Review screenshot | Onboarding trial page with "Start 3-day free trial", the price and the terms | Paywall with "Unlock for life · $9.99" |

Submit both IAPs with the app version. Add this paragraph to the review notes above, after HOW TO STOP EVERYTHING:

> PURCHASES
> WakeLock is free to download with a 3-day free trial, then a one-time US$9.99 lifetime unlock. Both are non-consumable IAPs; there is no subscription and nothing is ever charged automatically. The trial is a free non-consumable named "3-Day Trial", as Guideline 3.1.1 describes for non-subscription apps. Before it starts, the app shows its duration (3 days), what stops when it ends (arming new mornings) and the one-time price.
> When the trial ends without a purchase, only arming NEW mornings stops. Alarms already scheduled still ring, and I'M UP, Emergency disarm, the test alarm and all settings keep working, so nobody is ever left unable to stop an alarm.
> To review: finish or skip onboarding. Its last page offers "Start 3-day free trial" (free in the sandbox), "Unlock for life" and "Restore purchase". The same options are in Settings › WakeLock Lifetime. No account or login is needed.

With payments on, also change "The app makes no network connections" in the notes to "The app makes no network connections of its own; purchases go through Apple's StoreKit."

The guideline relied on (App Review Guideline 3.1.1):
> "Non-subscription apps may offer a free time-based trial period before presenting a full unlock option by setting up a Non-Consumable IAP item at Price Tier 0 that follows the naming convention: "XX-day Trial." Prior to the start of the trial, your app must clearly identify its duration, the content or services that will no longer be accessible when the trial ends, and any downstream charges the user would need to pay for full functionality."

## Screen recording script (attach to the review)
1. Home with an alarm set: "Locked in" / Ready (3 s).
2. Gear → Settings → **Test alarm** (2 s).
3. Cut to the Watch on a wrist, vibrating. Tap **Stop** on the Watch. Another vibration arrives within 5 s (15 s).
4. Pick up the iPhone → tap **Open** on the alert (or open WakeLock) → slide to end → the vibration stops (8 s).
5. Gear → **Emergency disarm** → hold 3 s → "Disarmed." (5 s).
6. **Resume arming** (2 s).

**No narration needed.** Caption the steps on screen.

## Screenshots
Use the 7 frames on Figma page "07 · App Store" (1320×2868). **Replace screenshot 02** with a real photo or capture of the WakeLock alert on Apple Watch; the current one is illustrative. Show only the approved visual design.

## Pre-submission checklist
- [ ] `mvp/alarm-tuning` passed DEVICE_TEST_PLAN (T1, T2, T3, T7, T8 minimum) and was merged.
- [ ] `compliance/privacy-manifest` merged; the archive contains `PrivacyInfo.xcprivacy` in the app and widget.
- [x] Only one silent sound file shipped (`silence.caf`); developer-only sound options removed.
- [x] In-app Privacy Policy and Support rows (Settings › Help and About).
- [x] Gear (Emergency disarm) visible while a morning is ringing.
- [x] Deployment target iOS 26.1; alert uses the 26.1 initializer with an "Open" button.
- [ ] `AppLinks` set to the real IKARUS domain; the same URLs entered in App Store Connect.
- [ ] Privacy and Support pages live at the URLs above, with every `{{…}}` placeholder filled; each URL opened in a private browser window.
- [ ] Device tests D10 (Alarms permission off) and T4 (iPhone without a Watch) run, and the notes/support copy updated to match.
- [ ] Tested on the current iOS release.
- [ ] Bundle ID and the App Store Connect record created under IKARUS PTY LTD's developer account.
- [ ] Version 1.0, build number incremented; archive uploaded with Xcode Organizer.
- [ ] Review notes and the video attached.
- [ ] Payments on only: both IAPs created and attached to the version, Paid Apps agreement active, the PURCHASES paragraph added to the notes, sandbox-tested (start trial, unlock, restore, reinstall keeps the trial date).
