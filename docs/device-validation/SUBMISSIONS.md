# Privacy policy publication and the Family Controls (Distribution) request: one checklist

Prepared 5 Dec 2026 on branch `docs/device-validation`. **Docs only. Nothing has been deployed or submitted.**

The source material is on `origin/validation/family-controls` @ `c1e12ba`:
- `docs/privacy/PRIVACY_POLICY.md`
- `docs/privacy/DATA_AUDIT.md`
- `docs/privacy/APP_STORE_PRIVACY.md`
- `docs/validation/family-controls/APPLICATION.md`
- `docs/validation/family-controls/BUNDLE_IDS.md`
- `docs/validation/family-controls/DEVICE_TESTS.md`
- `site/`

This file puts them in order and adds what the D2 build changes. It doesn't repeat the copy-paste answers: they stay in APPLICATION.md §4.

**Order matters.** The privacy policy must be live **before** the Family Controls request, because the reviewer may open it (APPLICATION.md P6).

**No personal details** go in this repo, the form text or the forums. The form takes contact details from the signed-in account. Team, company and domain values already sit in `Config/Signing.xcconfig`, `site/README.md` and the policy files; read them there rather than copying them anywhere new.

---

## Part 1: publish the corrected privacy policy

### 1.1 Where the corrected policy is

| File | Branch | State |
|---|---|---|
| `site/wakelock/privacy/index.html` | **`origin/validation/family-controls`** | **Corrected** (rewritten from the DATA_AUDIT code audit, findings D1–D15). This is the file to deploy |
| `docs/privacy/PRIVACY_POLICY.md` | `origin/validation/family-controls` | Markdown copy of the same text, plus an HTML comment with "before deploying" and "how to update" instructions |
| `site/wakelock/privacy/index.html` | `origin/feature/d2-ui`, `main` lineage | **Old RC policy. Do not deploy.** It says WakeLock doesn't access health data or the camera and omits Screen Time, Health, the local network, the Keychain, Live Activities and the Mac companion (DATA_AUDIT D1, "Critical") |
| `site/wakelock/index.html`, `site/wakelock/support/index.html` | both | Marketing and support pages, unchanged on both branches |

Get the corrected files without switching your working branch:

```bash
cd ~/Developer/wakelock && git fetch origin
mkdir -p ~/Desktop/wakelock-site && git archive origin/validation/family-controls site/wakelock | tar -x -C ~/Desktop/wakelock-site
# ~/Desktop/wakelock-site/site/wakelock/{index.html,privacy/index.html,support/index.html}
```

### 1.2 Fill the placeholders

| Placeholder | Where | What to put |
|---|---|---|
| `[Effective date]` | `privacy/index.html` line "Effective date: …" (and the `.md` copy) | The date you deploy, written like the rest of the site (e.g. "7 December 2026") |
| `[support email]` | `privacy/index.html` footer (and the `.md` copy) | A **role mailbox that exists and that you read**, not a personal address (DATA_AUDIT D10) |
| The support page's mailbox | `support/index.html` (a `mailto:` link) | **The same address** as the policy. The support page currently names a mailbox that `site/README.md` says may not exist yet. Create it, or change both pages |
| The HTML comment "Before deploying: replace …" | `privacy/index.html` near the top | Delete it once filled |

Check that nothing is left:

```bash
grep -rn "\[support email\]\|\[Effective date\]" ~/Desktop/wakelock-site/site/wakelock && echo "STILL HAS PLACEHOLDERS"
```

### 1.3 One content decision before you deploy (new with D2)

The corrected policy describes v1.2. The D2 build stores three more kinds of local data that the policy doesn't mention:
- **Evening reviews:** free text you type. `UserDefaults` `d2.eveningReviews.v1`, at most 120 evenings, each deletable, plus "Delete all reviews". Not in the App Group, not iCloud, no network (Progress README).
- **Your Watch test answer:** "It reached my Watch", with the date, iOS version and app build (`wrist.confirmation.v1`), treated as stale after 30 days.
- **Your sound-backup choice:** granted or declined, the date and the copy version (`audible.fallback.consent.v1`). Only once the consent flag ships.

The policy's own instructions say to add a line to "What WakeLock stores" when these ship. Choose one:
- **(a) Recommended:** deploy now as it is (it is accurate for v1.2 and for the Family Controls request). Add the three bullets in the same edit that ships D2 / v1.2 to the App Store. Change the effective date and add a line to "Changes".
- (b) Add them now under "Features not yet released".

Either way the App Store label stays **Data Not Collected**: nothing leaves the device to the developer (APP_STORE_PRIVACY §1).

### 1.4 Where and how to deploy

**What the repo contains** (inspected 5 Dec 2026):
- `site/README.md` and three static pages. Each page is an `index.html` in its own folder. There are no dependencies, no build step, no tracking and no cookies.
- **No hosting configuration at all:** no `CNAME`, `netlify.toml`, `vercel.json`, `wrangler.toml`, `_redirects` or `.github/workflows` on any branch. Nothing is set up for GitHub Pages or Netlify.

The intended host is the **existing website of the domain named in `site/README.md`**. The app already links there: `AppLinks.privacy` and `AppLinks.support` in `WakeLock/Views/DesignSystem.swift`, ending in `/wakelock/privacy/` and `/wakelock/support/`. **The URL path is fixed by the shipped app**, so deploy to exactly those paths.

Steps (from `site/README.md` "Deploy"):
1. Upload **only the `wakelock/` folder** to that site's web root, so it becomes `/wakelock/`. Don't touch any other path or site on that host.
2. For the Family Controls request alone, `wakelock/privacy/` is enough (APPLICATION.md P6). Deploying all three pages is fine if you approve the marketing page too.
3. Any static host works, because of the folder-per-page layout and trailing-slash URLs: the existing host's file manager or SFTP, or a static host pointed at that domain. If you ever move it to GitHub Pages or Netlify, publish from a **separate** repo or branch: this repo is private and contains far more than the site.
4. Use HTTPS only. App Store Connect rejects a non-HTTPS privacy URL in practice.

### 1.5 Verify

- [ ] Open the privacy URL in Safari on the iPhone and on the Mac. The new text appears, with headings for Health, Screen Time, Desk Lock and Diagnostics. The effective date is filled, and there is no `[` placeholder.
- [ ] `curl -sI <privacy URL>` → `HTTP/2 200` (no redirect loop); `curl -s <privacy URL> | grep -c "Screen Time"` → ≥ 1.
- [ ] The trailing-slash URL and the no-slash URL both work (or the no-slash one redirects).
- [ ] From the app: D2 Settings › About & help › Help & privacy › Privacy Policy opens it; the support link opens the support page.
- [ ] Send a test message to the support mailbox and receive it.
- [ ] Screenshot the live page with the date visible. Keep it with the team's records, **not in this repo**.

---

## Part 2: Family Controls (Distribution) request

**Who:** the team's **Account Holder** only. An Admin can register IDs but can't request (APPLICATION.md §1).

**Where:**
- **Route A (preferred):** Certificates, Identifiers & Profiles › Identifiers › the ID › **Capability Requests** tab.
- **Route B:** the form at https://developer.apple.com/contact/request/family-controls-distribution.
- **One route per bundle ID, never both.**

### 2.1 The four bundle IDs (one request each, same App Apple ID, in this order)

| # | Bundle ID | Target | Exists in `WakeLock.xcodeproj`? | "Extension role" sentence (APPLICATION.md §4) |
|---|---|---|---|---|
| 1 | `com.wakelock.app74fca0` | WakeLock app | Yes | Main app: requests authorization, shows FamilyActivityPicker, schedules DeviceActivity and applies shields |
| 2 | `com.wakelock.app74fca0.activitymonitor` | DeviceActivityMonitor | Yes | Applies and removes the user's shields at the start and end of their scheduled windows while WakeLock isn't running |
| 3 | `com.wakelock.app74fca0.shieldconfig` | ShieldConfiguration (planned; proven in `poc/family-controls`) | No | Draws WakeLock's shield for the apps and websites the user chose |
| 4 | `com.wakelock.app74fca0.shieldaction` | ShieldAction (planned; PoC) | No | Handles the shield's buttons: close, or emergency access |

**Not requested:**
- `.activityreport`: no planned feature uses it (DECISIONS #13; APPLICATION.md §2.4);
- `.widget`: doesn't use Family Controls;
- DeskMac: macOS, not applicable.

**Don't mention the Creator Browser** unless the form explicitly asks for all planned features. If it does, use the single sentence in APPLICATION.md §2.2.

### 2.2 Pre-flight (free; APPLICATION.md §5)

- [ ] **P0** The privacy policy is live and verified (Part 1). **Blocking.**
- [ ] **P1** Confirm the set: the 4 IDs above.
- [ ] **P2** Sign in as Account Holder at https://developer.apple.com/account; check Account › Membership details.
- [ ] **P3** Register the App Group `group.com.wakelock.app74fca0` if missing (Identifiers › + › App Groups).
- [ ] **P4** Register or verify each explicit App ID with its capabilities. The capability build (BUILD_ON_MAC §3.2) may already have created #1 and #2 automatically.

  | App ID | Family Controls | App Groups | HealthKit |
  |---|---|---|---|
  | `com.wakelock.app74fca0` | ✓ | ✓ | ✓ |
  | `.activitymonitor` | ✓ | ✓ | — |
  | `.shieldconfig` | ✓ | ✓ | — |
  | `.shieldaction` | ✓ | ✓ | — |

  Then open each ID › App Groups › Configure › tick the group › Save.
- [ ] **P5** Create the App Store Connect record (Apps › + › New App; iOS; Bundle ID `com.wakelock.app74fca0`; SKU `wakelock-ios`; Full access). Copy **App Information › General Information › Apple ID**: this is the App Apple ID.
- [ ] **P6** = Part 1.
- [ ] **P7** Re-read APPLICATION.md §4 and replace `‹number from P5›`. Make sure nothing claims more than the built/planned table in §2.1 allows: Sleep Lock is **built** (development entitlement); Focus Lock, Creator Windows and the shield extensions are **planned**.
- [ ] **P8** (recommended, not blocking) Run the PoC device tests DT-01, DT-04, DT-05, DT-09 and DT-11 (`docs/validation/family-controls/DEVICE_TESTS.md`). If the form asks for a video, you then have one: consent sheet, picker, a shielded app at bedtime, the emergency unlock. No personal notifications or contacts on screen.

### 2.3 Submit (APPLICATION.md §6)

1. Identifiers › `com.wakelock.app74fca0` › **Capability Requests** › Family Controls (Distribution) › **Request**.
2. Paste the answers from APPLICATION.md §4: App Apple ID; bundle ID; description; "how will your app use" (long version, or the short one if limited); why; consent; reversal; data handling; audience; the main-app sentence; additional information. "Business model" only if asked.
3. Submit. **Screenshot** the confirmation and record the date and any request ID.
4. Repeat for `.activitymonitor`, `.shieldconfig`, `.shieldaction`, **the same day**, with the same App Apple ID, changing only the bundle ID and the extension sentence.
5. Store the four screenshots and dates with the team's records, **not in this repo**.
6. If the form differs (a single account-level form, character limits, extra questions): follow the playbook in APPLICATION.md §7. If anything is unexpected: **stop, screenshot, and don't guess at legal declarations.**

### 2.4 After submitting

- **Weekly:** each ID › Capability Requests › Status. Approval shows **Assigned**.
- **No change at about 3 weeks:** Developer Support (Development and Technical › entitlements) with the Team ID, the four IDs and the dates. **Never post team or personal details on the forums.**
- **When Assigned:**
  1. (i) › Provisioning Support lists Development, Ad Hoc and App Store.
  2. Uncomment the entitlement lines in `Config/Signing.xcconfig` (plus the shield targets, once they exist).
  3. Archive.
  4. Run `codesign -d --entitlements - WakeLock.app` and the same for each `PlugIns/*.appex`. Each must show `com.apple.developer.family-controls = true`.
  5. Run `security cms -D -i embedded.mobileprovision`.
  6. Upload to TestFlight.
- **An automated 2.5.1 rejection** ("not submitted with the Family Controls entitlement", reported Jul–Nov 2026): reply with the four IDs, their Assigned status and the `codesign` output.
- **Not on this checklist** (code, later): adding the `.shieldconfig` / `.shieldaction` targets to `WakeLock.xcodeproj` with an idempotent xcodeproj script, entitlements and privacy manifests (BUNDLE_IDS.md "When production targets #3 and #4 are added"). Do it after DT-09/DT-11 pass on the PoC.

---

## Part 3: code fixes to schedule before v1.2 ships

These come from DATA_AUDIT §4 and its recommendations R1–R9. **None are done on any branch.** They are code changes for a separate task, not for this docs branch. Each one changes what the policy may say, so ship the fix and the policy edit together.

| # | Fix | DATA_AUDIT | Why before v1.2 | Size (estimate) | Done when |
|---|---|---|---|---|---|
| F1 | **"Delete history" control**: Settings › Data › "Delete history" (attendance, `attendance.json`) and "Delete all WakeLock data" (schedules, attendance, evening reviews, consent and wrist records, diagnostics; unpair first) | D4, R3 | Health-derived sleep-onset times are kept for up to 400 records with **no in-app delete**. The policy can only say "delete the app" today | Small–medium: UI in D2 Settings plus an engine method that writes an empty store and reconciles | The policy's "Your choices" section names the control; a unit test confirms an empty attendance after delete; Progress shows empty states |
| F2 | **Encrypt Desk Lock LAN messages**: ChaChaPoly with a key derived from the pairing secret (HKDF), or TLS-PSK | D5, R4 | Labels, session times and the Mac's locked/idle state are **readable by anyone on the same Wi-Fi** (authenticated with HMAC but cleartext) | About 1 day across `DeskLAN.swift`, `DeskServer.swift`, `Shared/Core/DeskLock.swift`; bump the protocol version; re-check export compliance (still exempt) | DL device tests pass (RELIABILITY_PLAN DL-5); a captured packet shows no labels; the policy drops "not encrypted" |
| F3 | **Keychain cleanup on a fresh install**: if no `onboarded` flag exists, delete the `com.wakelock.desk.pairings` item | D6, R5 | Keychain items can **outlive app deletion**, so "delete the app to remove everything" isn't strictly true | Small | Delete, reinstall: no stale "Paired with …"; the policy can drop the "unpair first" caveat (keep it until verified on a device) |
| F4 | **Cap the Mac's `desk.log`** like the iPhone log (2 MB → trim to 1 MB), and add "Reset and remove data" to the Mac menu | D7, R6 | `desk.log` grows **without limit**; the Mac secret is a 0600 file, not the Keychain; data survives moving the app to the Trash | Small | The log stays capped; the menu item removes `~/Library/Application Support/WakeLockDesk` |
| F5 | **"No network" sentences** in the submission docs: replace "The app makes no network connections" (`docs/APP_REVIEW_SUBMISSION.md`) and "The app does no networking" (`docs/COMPLIANCE_MATERIALS.md`) with "No internet connections. Desk Lock talks only to the user's own paired Mac on the local network." | D2, R2 | False for v1.2 (Bonjour + TCP); App Review notes must be true | Docs only | Both files corrected on the release branch |
| F6 (optional) | Redact Mac names in log lines ("Mac 1a2b") | D8, R7 | The log often contains the owner's first name via the Mac name | Small | — |
| F7 (optional) | Concealed, expiring pasteboard for the Mac pairing link | D15, R8 | The 256-bit secret can reach other devices via Universal Clipboard | Small | — |
| F8 (before Focus/Creator) | Retention cap for commitment evidence (400 records or 12 months) | R9 | The policy must state retention | — | — |

**Suggested order:** F5 (minutes) → F1 → F3 → F4 → F2. Each fix gets a unit test where the logic is pure, and a device check from RELIABILITY_PLAN. After each fix, update `docs/privacy/PRIVACY_POLICY.md` and `site/wakelock/privacy/index.html` together, change the effective date, add a "Changes" line, and redeploy.

---

## Part 4: one-page checklist

- [ ] Corrected policy fetched from `origin/validation/family-controls` (§1.1)
- [ ] `[Effective date]` and `[support email]` filled; support page mailbox matches; the mailbox exists (§1.2)
- [ ] D2 data bullets decision made (§1.3)
- [ ] `wakelock/privacy/` (or all of `wakelock/`) uploaded to the app's existing paths on HTTPS (§1.4)
- [ ] Verified in Safari, `curl` and from the app (§1.5)
- [ ] Account Holder signed in; App Group and four App IDs registered (§2.2 P2–P4)
- [ ] App Store Connect record created; App Apple ID copied (P5)
- [ ] APPLICATION.md §4 answers re-read, App Apple ID inserted (P7)
- [ ] Four requests submitted the same day; screenshots stored off-repo (§2.3)
- [ ] Weekly status check scheduled; escalate at about 3 weeks (§2.4)
- [ ] F1–F5 scheduled as code tasks before v1.2 ships (Part 3)
