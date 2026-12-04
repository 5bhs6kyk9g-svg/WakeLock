# D2 Onboarding and paywall

The Direction 2 first-run setup. It replaces the v1.2 `OnboardingView` when `UIFlags.direction2` is on. Nothing from v1.2 is lost; see the parity table below.

Pure logic lives in `Shared/Core/D2/OnboardingFlow.swift` and `Shared/Core/D2/OnboardingPaywall.swift`. Both are tested in `Tests/WakeLockCoreTests/D2OnboardingTests.swift`.

## Entry view

```swift
D2OnboardingView(
    audibleConsent: D2AudibleConsentProvider? = nil,   // nil or flag OFF: the step is skipped
    onFinish: ((D2OnboardingExit) -> Void)? = nil      // .today or .plan, called after `onboarded = true`
)
```

- **Environment objects:** it needs `AlarmEngine` and `SubscriptionStore`; `RootView` already injects both.
- **Finishing:** it sets `@AppStorage("onboarded") = true` itself, exactly like v1.2, so `RootView` switches to the shell on its own.
- **`D2AudibleConsentProvider`:** `(_ onDone: @escaping () -> Void) -> AnyView`. The provided view records the decision and calls `onDone`.

## Screens and Figma frames

| Step (`OnboardingStep`) | Figma frame | File |
|---|---|---|
| welcome | OB-00 51:1227 | D2OnboardingView+Start.swift |
| choose | OB-01 51:1275 | D2OnboardingView+Start.swift |
| goal | B1 | D2OnboardingView+Questions.swift |
| distraction | B2 | D2OnboardingView+Questions.swift |
| wakeTime | A1 51:1318 / B3 | D2OnboardingView+Start.swift |
| sleepTarget | B4 | D2OnboardingView+Questions.swift |
| workStart | B5 | D2OnboardingView+Questions.swift |
| answers | B6 | D2OnboardingView+Questions.swift |
| distractingApps | B7 | D2OnboardingView+Questions.swift |
| creator | B8 | D2OnboardingView+Questions.swift |
| strictness | B9 (strictness explainer per GLOSSARY) | D2OnboardingView+Questions.swift |
| dayReveal | B10, D2 6a 55:5018 (SE check 6b 55:5100) | D2OnboardingDayReveal.swift |
| contract | B11 | D2OnboardingView+Questions.swift |
| permissions | A2 51:1393 / B12 53:1954 | D2OnboardingView+Start.swift |
| test | A3 51:1443 / B13 53:2025, with the Watch question | D2OnboardingView+Finish.swift |
| audibleConsent | DECISIONS #12 (Alarm area view) | D2OnboardingView+Finish.swift |
| readiness | B14 53:2060 | D2OnboardingView+Finish.swift |
| paywall | PW-A 54:2958 (revised), PW-B 54:4845, PW-M 54:3036, PW-I 54:3110, PW-1 54:3184, SE 54:5050 | D2OnboardingPaywallView.swift |
| exit offer | PW-X 54:4994 (flag `exitOffer`, OFF) | D2OnboardingPaywallView.swift |
| done | A4 52:386 / B15 53:2129 | D2OnboardingView+Finish.swift |

The bottom buttons for every step are in `D2OnboardingView+Footer.swift`. Shared pieces (wordmark, top bar, titles, option cards, permission rows) are in `D2OnboardingComponents.swift`.

### Paths

- **Fast path:** welcome, choose, wakeTime, permissions, test, [audibleConsent], [paywall], done.
- **Full path:** welcome and choose, then the questions (flagged ones are skipped), then dayReveal, contract, permissions, test, [audibleConsent], readiness, [paywall], done.
- **Frozen features:** the step list is fixed when the person picks a path (`frozen` features).

### When the schedule is saved

Saving follows `OnboardingCommit.timing`:

| Paywall | Fast path | Full path |
|---|---|---|
| Off | Saves after the wake time | Saves at "Lock in this day" |
| On | Saves after the paywall | Saves after the paywall |

With the paywall on:

- **Purchase or restore:** the alarm is saved armed.
- **Close:** after a confirmation that states the consequence, the alarm is saved with `isEnabled = false`. "Alarm not armed" is therefore literally true, even though the engine does not gate arming on subscription yet.

## v1.2 parity

| v1.2 onboarding did | D2 does it in |
|---|---|
| AlarmKit authorization (denied: warning and Open Settings) | permissions step, Allow Alarms footer |
| Notifications permission | permissions step |
| Screen Time authorization | permissions step, full path, when `BlockingManager.shared.isProvisioned` |
| Health (optional) | permissions step, full path, when `HealthSleep.shared.isAvailable` |
| First schedule through `engine.upsert(_, askForNotifications: false)` | `commit(armed:)` |
| Quick test with the I'M UP hold (`runQuickTest`, `imUp`) | test step |
| Watch settings checklist | sheet from the test step ("Check your Watch settings") |
| Skip with a stated consequence | top bar Skip and an alert |
| `onboarded` set at the end | `finish(_:)` |

## Flags

| Flag | Where | Default | Effect |
|---|---|---|---|
| `UIFlags.direction2` | existing | ON | Shows `D2OnboardingView` instead of `OnboardingView` (integrator wires it) |
| `UIFlags.audibleFallbackConsent` | existing | OFF | Consent step shown only if ON, a provider is passed, and the person was never asked |
| `UIFlags.focusCommitments` | existing | OFF | Strictness question; the distraction copy says "focus reminders" only when ON |
| `UIFlags.creatorWindows` | existing | OFF | Creator question |
| `SubscriptionStore.isActive` | existing | OFF | Paywall shown only when ON and the person has no subscription |
| `D2OnboardingFlags.exitOffer` | new, in this folder | OFF | PW-X once on paywall close. Move to `UIFlags.exitOffer` (`static let exitOffer = false`) and update the one reference in `D2OnboardingView.liveFeatures` |
| `D2OnboardingFlags.paywallPreview` | new, DEBUG only | OFF | Launch argument `-WakeLockD2PaywallPreview YES` walks the paywall with reference prices. Nothing can be bought, and a "Preview" chip shows |

The daily philosophy uses `PhilosophyLibrary.enabledKey`. It is ON by default and turned off with one switch on the done screen.

## Integration

### 1. `WakeLock/WakeLockApp.swift`, `RootView`

Replace `OnboardingView()` with:

```swift
if direction2 {
    D2OnboardingView(
        audibleConsent: UIFlags.audibleFallbackConsent
            ? { done in AnyView(D2AudibleFallbackConsentView(source: .onboarding, onDone: done)) }
            : nil,
        onFinish: { exit in
            if exit == .plan { UserDefaults.standard.set("plan", forKey: "d2.pendingTab") }   // step 3
        })
        .transition(.opacity)
} else {
    OnboardingView()
        .transition(.opacity)
}
```

`D2OnboardingView` is presented as the root view, full screen, not as a sheet.

### 2. Alarm area

Provide `D2AudibleFallbackConsentView(source: AudibleFallbackConsent.Source, onDone: @escaping () -> Void)`:

- It records the decision with `engine.recordAudibleFallbackConsent(granted:source:)`.
- It calls `onDone` after the person answers or chooses to decide later.
- It should not draw its own Continue for the whole flow; onboarding's footer is empty on that step.

### 3. Shell (`D2RootView`)

The `.plan` exit ("Design the rest of my day", fast path only) needs a way to open on the Plan tab. One option: in `D2RootView.onAppear`, read the one-shot `d2.pendingTab` key, set `tab = .plan`, and remove the key. Without it, `.plan` lands on Today, which is harmless.

### 4. Xcode project

Run `ruby scripts/add_d2_to_project.rb`. It picks up every file under `WakeLock/D2/**` and `Shared/Core/D2/**`.

## APIs not compiled here (Linux, `swiftc -parse` only)

Check these on the first Xcode build:

- `.familyActivityPicker(isPresented:selection:)` on the distracting-apps step.
- `Path.addArc(... clockwise: false)` direction on the 6a dial. It should draw clockwise on screen. If the arcs mirror, flip it.
- `.accessibilityAdjustableAction` on the sleep target stepper.
- `.fullScreenCover` hosting the exit offer from inside the paywall step.
- Canvas signature drawing with `DragGesture(minimumDistance: 0)`.
- `.fontWeight` after `.liFont` on the 6a bold title.
- `Product.SubscriptionInfo.introductoryOffer?.paymentMode == .freeTrial` together with `isEligibleForTrial`.
- `TimelineView` in both the test step and its footer, which use two separate timelines.

## Device tests

1. **Fresh install, fast path, paywall off:**
   - Allow Alarms, then Notifications.
   - Start the test and wear the Watch: 12 pulses over about 1 min.
   - End with the I'M UP hold; "Yes, I felt it" records the confirmation.
   - The done screen shows "Locked in." with the right day and time.
   - The schedule is visible in Plan.
2. **Alarms denied:**
   - The warning and Open Settings are shown on the permissions, test and done screens.
   - Nothing claims it is armed.
3. **Full path with Screen Time provisioned:**
   - The app picker saves its selection.
   - Bedtime blocking turns on only after the "Lock in this day" commit.
4. **VoiceOver:**
   - The dial is replaced by the list.
   - The signature switches to typing your name.
   - The hold has an accessible end with a confirmation.
   - Plan cards read their full label.
5. **Accessibility text sizes:** the welcome display wraps, and no footer button is clipped.
6. **Paywall, sandbox account, `SubscriptionStore.isEnabled` ON:**
   - The trial text shows only when eligible.
   - The charge date is correct.
   - Close gives the confirmation, and the alarm is saved disabled.
   - Purchase saves it armed.
   - Restore works.
   - Ask to Buy and pending purchases show the store notice.
7. **Exit offer:** with the exit-offer flag ON and an `.annualOffer` product, PW-X appears once only.
8. **Replaying the introduction (Settings, About):** it adds one new alarm and leaves earlier alarms untouched. The wake-time screen says how many already exist, and going back within one run edits the same schedule.
9. **iPhone SE (6b):** the dial, rows and footer fit, and only the content scrolls.
