<!--
Markdown copy of site/wakelock/privacy/index.html (same text). DRAFT for owner review. Not deployed.
Scope: WakeLock v1.2 capability build (Health + Screen Time enabled) and the WakeLock Desk Mac companion.
Evidence for every statement: docs/privacy/DATA_AUDIT.md.

BEFORE DEPLOYING
1. Replace [support email] and [Effective date].
2. If v1.2 ships WITHOUT the capability build (no Family Controls approval yet), keep the Health
   and Screen Time sections. They are marked "if you turn it on" and stay true: the toggles
   simply say the capability is unavailable.
3. If subscriptions are not live at launch, keep the Purchases section. It says "if you subscribe".

HOW TO UPDATE WHEN NEW FEATURES SHIP (see "Features not yet released" at the end):
- Focus Lock / Creator Windows (Screen Time): move the bullet from "Not yet released" into
  "Screen Time"; state where commitments and their history are stored and how long they are kept
  (DATA_AUDIT R9).
- Creator Browser: add a section "Websites you open inside WakeLock". It must say that Instagram
  and TikTok receive your traffic directly under their own policies, that their cookies stay in a
  separate store per site, that WakeLock never reads passwords or page content, and how to sign out
  and delete website data. Add camera, microphone and photo access (used only by the website's
  upload button) to "Permissions". Re-check the App Store privacy label.
- Audible fallback / wrist confirmation: add one line to "What WakeLock stores".
- Any server, analytics, crash reporting, remote rule updates or third-party SDK: rewrite the
  opening statement and the App Store privacy label before shipping it.
Always update the Effective date and add a line to "Changes".
-->

# WakeLock Privacy Policy

**Effective date:** [Effective date] · IKARUS PTY LTD

**Short version:** WakeLock has no servers, no accounts, no analytics, no advertising and no tracking. Everything WakeLock stores stays on your devices. We (the developer) never receive your data, and we never sell or share it.

This policy covers the WakeLock iPhone app and the optional WakeLock Desk app for Mac. It describes the current release. Features that haven't been released yet are listed separately at the end.

## What WakeLock stores on your iPhone
WakeLock keeps the following only on your iPhone, inside the app's private storage:
- **Alarms and schedules:** times, repeat days, the labels you type, bedtime and sleep target, and settings.
- **A record of past commitments:** for each wake-up, bedtime and Desk Lock session, whether it was kept, missed, not verified or overridden. If you connect Apple Health, the record also includes the time Health says you went to bed (see below). WakeLock keeps the most recent 400 entries; older ones are deleted automatically.
- **Desk Lock pairings:** the name of each Mac you pair and a secret key, stored in your iPhone's Keychain (this device only).
- **Screen Time choices:** the apps, categories and websites you chose to block, as anonymous tokens (see below).
- **A troubleshooting log** (see Diagnostics).

This data is included in your iPhone's iCloud or computer backup, like other app data. It is never sent to us.

## Apple Health (optional)
If you turn on **Verify bedtime with Health**, WakeLock asks for permission to **read** your **sleep data** (in-bed and asleep periods) from Apple Health. It never writes to Health.
- **Use:** WakeLock reads the last four days of sleep periods to check whether you went to bed by your planned bedtime. The raw Health data is kept only in memory while the app runs.
- **What is kept:** the result for each bedtime (kept or missed) and the time you went to bed, as part of the record of past commitments above.
- **What WakeLock never does with it:** it doesn't send Health data off your device, use it for advertising or marketing, or share it with anyone.
- **To stop:** turn the option off in WakeLock, or go to Settings › Health › Data Access & Devices › WakeLock. Without Health, bedtimes show as "not verified", never "missed".

## Screen Time (optional)
If you turn on distraction blocking, WakeLock asks for Screen Time access **for your own iPhone** (Apple's "individual" authorization, confirmed with Face ID, Touch ID or your passcode).
- **What you choose:** which apps, app categories and websites to block, using Apple's own picker, and the bedtime window when they are blocked.
- **What WakeLock sees:** Apple gives WakeLock only anonymous tokens for your choices. **WakeLock can't see the names of the apps or websites you picked**, and it doesn't receive your Screen Time usage or browsing history.
- **Where it's stored:** your choices stay on your iPhone and are never sent to us or anyone else.
- **What it never blocks:** Phone and emergency calls are never blocked by WakeLock.
- **To stop:**
  - turn off blocking in WakeLock;
  - use the emergency unlock (hold 3 seconds), which lifts blocking until your wake-up time;
  - or remove WakeLock's access in Settings › Screen Time › Apps With Screen Time Access, or Settings › Apps › WakeLock. iOS then removes WakeLock's blocks and invalidates the tokens.

## Desk Lock and WakeLock Desk for Mac (optional)
Desk Lock ends a work-start alarm when you prove you are at your Mac.
- **Pairing.** The Mac app creates a random identifier and a secret key and shows them as a QR code. You scan it with your iPhone's camera. The camera is used only to read the code; no photo or video is saved.
- **On the local network.** When your iPhone and Mac are on the same network, your iPhone asks the Mac whether you are there, and the Mac answers.
  - The iPhone sends your upcoming Desk Lock sessions (times and labels) so the Mac knows when to show its code.
  - The Mac answers whether its screen is locked and how long since the keyboard or mouse was last used.
  - Messages go directly between your own devices, never through the internet or us. They are signed with your pairing key so they can't be forged, **but they are not encrypted**. Someone monitoring the same network could read the session times and labels. Avoid sensitive labels on shared networks.
- **On the Mac.** WakeLock Desk stores its identifier, secret key, your upcoming sessions and a log in the folder `~/Library/Application Support/WakeLockDesk`.

## Live Activities, alarms and notifications
- **Alarms:** WakeLock schedules your alarms with iOS (AlarmKit), which may show them on your Apple Watch.
- **Bedtime countdown:** an optional countdown shows your bedtime and wake time on the Lock Screen.
- **Notifications:** all are created on your iPhone (reminders, wind-down, trial ending). None come from a server.
- Lock Screen content is visible to anyone holding your phone, according to your iOS settings.

## Diagnostics
WakeLock keeps a troubleshooting log on your iPhone (Settings › About › Troubleshooting log).
- **What's in it:** app and iOS version, alarm times and labels, permission changes, Desk Lock events including your Mac's name, and sleep-schedule events. It contains no Health data and no names of blocked apps.
- **Size:** it is limited to about 2 MB, and older entries are removed automatically.
- **Sharing:** it leaves your iPhone only if you tap **Share** and choose where to send it. If you send it to us for support, we use it only to help you and delete it when the request is resolved.
- **Clearing:** you can clear it at any time.

## Purchases
If you subscribe, payment is handled entirely by Apple through your Apple Account. WakeLock never sees your payment details. The app checks your subscription status with Apple's StoreKit on your device. We receive only the standard sales reports Apple gives developers, which do not identify you. Manage or cancel in Settings › Apple Account › Subscriptions.

## Sharing, selling and tracking
- We don't sell or rent your data, and we don't share it with anyone, because we never receive it.
- WakeLock contains no third-party analytics, advertising or tracking code, and does not track you across other companies' apps or websites.
- **Apple** provides the system services WakeLock uses (Health, Screen Time, AlarmKit, notifications, App Store payments). Apple handles that data under Apple's Privacy Policy.

## Your choices and deleting your data
- **Revoke Health:** Settings › Health › Data Access & Devices › WakeLock.
- **Revoke Screen Time:** Settings › Screen Time › Apps With Screen Time Access (or Settings › Apps › WakeLock).
- **Other permissions** (alarms, notifications, camera, local network): Settings › Apps › WakeLock.
- **Delete data:** delete individual alarms in WakeLock, clear the troubleshooting log, and unpair Macs in Desk Lock.
- **Delete everything:** first unpair your Macs in WakeLock, then delete the app. This removes WakeLock's data, alarms, notifications and blocks from your iPhone. The Desk Lock pairing key is kept in the iOS Keychain, which iOS may not clear when an app is deleted, so unpair first.
- **On a Mac:** quit WakeLock Desk, move it to the Trash, and delete `~/Library/Application Support/WakeLockDesk`.
- Data in older backups is removed when those backups are deleted or replaced.

Because we hold no data about you, there is nothing for us to access, correct or delete on our side. You can still contact us with any privacy question or request.

## Children
WakeLock is intended for adults (17+). It is not directed at children, does not use Screen Time's parental (child) controls, and we do not knowingly receive any data from anyone, including children.

## Features not yet released
These are planned, not in the current release. This policy will be updated before any of them ships:
- **Focus Lock** and **Creator Windows**: more Screen Time schedules, using the same on-device, anonymous-token approach described above.
- **A creator browser** for using social websites inside WakeLock.

## Changes
We will update this page and its effective date whenever WakeLock's data practices change, and update it before any new feature that handles personal data is released. Significant changes will also be noted in the app's release notes.

## Contact
IKARUS PTY LTD · Melbourne, Australia · [support email]
