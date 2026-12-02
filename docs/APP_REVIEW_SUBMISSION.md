# App Review submission pack (copy-paste ready)

Fill the `{{…}}` placeholders. Everything else matches the release-candidate build on `design/signature` (5 s spacing × 30 min, 2 mornings ahead, ≤ 720 pending alarms). **Re-check these numbers against the final build before pasting.**

## App information
| Field | Value |
|---|---|
| Name | WakeLock |
| Subtitle (≤ 30) | Wake up. Not your partner. |
| Primary category | Utilities |
| Secondary category | Lifestyle |
| Age rating | 4+ (no objectionable content) |
| Price | {{decide}} |
| Copyright | © {{year}} IKARUS PTY LTD |
| Privacy Policy URL | `https://{{IKARUS_DOMAIN}}/wakelock/privacy` |
| Support URL | `https://{{IKARUS_DOMAIN}}/wakelock/support` |
| Marketing URL (optional) | `https://{{IKARUS_DOMAIN}}/wakelock` |

## Promotional text (≤ 170)
> Silent pulses on your Apple Watch that keep coming until you're out of bed and press I'M UP on your iPhone. You get up. Your partner sleeps on.

## Description
> Wake up. Not your partner.
>
> WakeLock wakes you with silent vibrations on your Apple Watch, so the person next to you keeps sleeping. And it doesn't let you drift back off. Dismiss a vibration on your wrist and another arrives seconds later. Your morning ends when you get up, walk to your iPhone and press I'M UP.
>
> HOW IT WORKS
> • Silent on your wrist. Your alarm vibrates on your Apple Watch with no sound in the room.
> • Keeps going. A new vibration arrives every few seconds for up to 30 minutes, or until you press I'M UP.
> • Ends on your iPhone. Keep your phone outside the bedroom. Getting up to press I'M UP is the point.
>
> BUILT FOR REAL MORNINGS
> • Weekday, weekend and one-off alarms
> • Works with Sleep Focus and Silent Mode
> • A readiness check confirms your next mornings are set
> • A quick test so you know it works before you rely on it
> • Emergency disarm in Settings whenever you need it
>
> PRIVATE BY DESIGN
> No account. No tracking. Your alarms stay on your iPhone.
>
> Requires iOS 26 and an Apple Watch paired to your iPhone for silent wrist alarms. If your Watch is not connected, alarms vibrate on your iPhone instead.

**Before pasting:** confirm the last sentence on a device (DEVICE_TEST_PLAN T4). If T4 shows something different, change it to match.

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
> WakeLock is a silent alarm for people who share a bed with someone who wakes at a different time.
>
> HOW IT WORKS
> WakeLock uses AlarmKit. For each wake-up, it schedules a sequence of individual alarms 5 seconds apart for 30 minutes, using a bundled silent sound file, so the alert is vibration-only. With a paired Apple Watch, the system mirrors these alerts to the Watch, so the user feels a near-continuous vibration on the wrist without sound in the room. WakeLock keeps at most two upcoming mornings scheduled (no more than 720 alarms in total) and runs no background audio or continuous background processing.
>
> HOW IT ENDS
> Each individual alert can be stopped normally with the system controls. Stopping one alert stops only that alert, so the next one arrives a few seconds later. The sequence ends when the user opens WakeLock on their iPhone and taps I'M UP. This cancels all remaining alarms for that morning and leaves later mornings scheduled. It is the product's core purpose: the user keeps the iPhone outside the bedroom, so ending the alarm requires getting up. The app explains this during onboarding, before any alarm is scheduled.
>
> HOW TO STOP EVERYTHING AT ANY TIME
> 1. In WakeLock: Settings → Emergency disarm. This stops any ringing alarm and cancels all WakeLock alarms.
> 2. In iOS Settings: WakeLock → turn off Alarms.
> 3. Deleting the app removes all its alarms.
> If the sequence is ignored, it ends by itself after 30 minutes.
>
> TO TEST QUICKLY
> Open WakeLock → Settings → Quick test. A short silent test sequence starts in about 15 seconds. Then tap I'M UP. Without an Apple Watch, the vibration is felt on the iPhone. The attached video shows the Watch.
>
> No account is required and no data is collected.

**Before pasting:** confirm every behavioural claim against the final build:
- the duration
- the two-morning cap
- Quick test timing
- that Emergency disarm stops a ringing alarm
- iPhone-only behaviour (T4)

## Screen recording script (attach to the review)
1. Home with an alarm set: "Locked in" / Armed (3 s).
2. Settings → Quick test (2 s).
3. Cut to the Watch on a wrist, vibrating. Tap **Stop** on the Watch. Another vibration arrives within 5 s (15 s).
4. Pick up the iPhone → WakeLock → **I'M UP** → the vibration stops (8 s).
5. Settings → **Emergency disarm** → confirm (5 s).

**No narration needed.** Caption the steps on screen.

## Screenshots
Use the 7 frames on Figma page "07 · App Store" (1320×2868). **Replace screenshot 02** with a real photo or capture of the WakeLock alert on Apple Watch; the current one is illustrative. Show only the approved visual design.

## Pre-submission checklist
- [ ] `mvp/alarm-tuning` passed DEVICE_TEST_PLAN (T1, T2, T3, T7, T8 minimum) and was merged.
- [ ] `compliance/privacy-manifest` merged; the archive contains `PrivacyInfo.xcprivacy` in the app and widget.
- [ ] Only one silent sound file shipped; developer-only sound options removed.
- [ ] Privacy and Support pages live at the URLs above.
- [ ] Bundle ID and the App Store Connect record created under IKARUS PTY LTD's developer account.
- [ ] Version 1.0, build number incremented; archive uploaded with Xcode Organizer.
- [ ] Review notes and the video attached.
