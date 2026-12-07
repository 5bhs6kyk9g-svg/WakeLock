# Pre-compile audit (before the first Xcode build of `fix/dismissal-lifecycle`)

Branch `fix/precompile-audit`, cut from `origin/fix/dismissal-lifecycle` (`4aaf419`) on 7 Dec 2026.
There was no Mac and no iOS SDK. Each Apple API call below was checked against Apple's
documentation (the DocC JSON behind `developer.apple.com/documentation/...`: declarations and
availability), Swift Evolution, and the code itself. Nothing here has been type-checked by a
real compiler. The point is to make the first Xcode session shorter, not to replace it.

**Baseline used.** `TESTING.md` records that `feature/commitments` at `c9a1022` (v1.2 (3),
3 Dec 2026) compiled with 0 errors for the app and the activity-monitor extension. Code that is
unchanged since `c9a1022` is treated as *compiled*. The audit therefore focused on everything
added since then: the Signature RC UI, subscriptions, Integrated Home, D2, and the dismissal
lifecycle. Those changes come to about 31.5k added lines in 150 files.

**Project facts that shape the verdicts.** `SWIFT_VERSION = 5.0` (Swift 5 language mode with
minimal concurrency checking, so most Sendable findings are warnings, not errors), the
deployment target is iOS 26.1 on every target, and there are 3 targets (WakeLock,
WakeLockWidget, WakeLockActivityMonitor). No build flags were changed.

## 1. Changes made on this branch

| # | File:line | Change | Why |
|---|---|---|---|
| F1 | `WakeLock/AlarmEngine.swift:18` | Added `import AppIntents`. | `secondaryIntent(desk:alarmID:) -> (any LiveActivityIntent)?` (line 748) names `LiveActivityIntent`, and this file did not import AppIntents. That code is new since the compiled baseline. In the baseline, the file only passed intents as arguments, so it never named the protocol. `LiveActivityIntent` is declared in AppIntents ([docs](https://developer.apple.com/documentation/appintents/liveactivityintent)), and Apple does not document AlarmKit as re-exporting AppIntents. Without the import, the likely error is *Cannot find type 'LiveActivityIntent' in scope*. The import does not change behaviour. |
| F2 | `WakeLock/D2/Today/TodayScreenView.swift:554` | "press 1 s" now uses `LI.Colors.textSecondary` instead of `textTertiary`. | This is the Locked In reveal-tabs capsule, which is filled with `surface2` (`surface3` while pressed). Measured with WCAG 2.x relative luminance, `textTertiary` (#7C7872) scores 3.79:1 on `surface2` and 3.35:1 on `surface3`, against 4.19:1 on `surface1`. All are below 4.5:1. The existing token `textSecondary` (#A19D96, "the floor for anything a person must read") scores 6.16:1 on `surface2` and 5.44:1 on `surface3`. In Daylight it scores 5.48:1 on `surface2`. No new colour was added. |

Nothing else was edited. Every other doubt is listed as UNSURE below, with the fix to apply if the compiler objects.

## 2. API table

Verdicts:
- **OK**: the call matches the documented declaration and availability (iOS 26.1 target).
- **FIXED**: the call was changed on this branch.
- **UNSURE**: the call is probably fine, but only the compiler can settle it. The likely fix is given.

"Base" means the code is unchanged since `c9a1022`, which compiled.

### AlarmKit

| API (where) | Verdict | Source | Note / likely fix |
|---|---|---|---|
| `AlarmPresentation.Alert(title:secondaryButton:secondaryButtonBehavior:)` (`AlarmEngine.swift:729`, `Dev/AlarmEngine+LimitProbe.swift:83`) | OK | https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct/init(title:secondarybutton:secondarybuttonbehavior:) | Introduced in iOS 26.1, which matches the 26.1 deployment target. The `stopButton:` init is deprecated. A ternary between two `AlarmButton`s is fine. |
| `AlarmPresentation.Alert.SecondaryButtonBehavior.custom` | OK | https://developer.apple.com/documentation/alarmkit/alarmpresentation/alert-swift.struct/secondarybuttonbehavior-swift.enum | Cases are `.countdown` and `.custom`. |
| `AlarmButton(text:textColor:systemImageName:)` | OK | https://developer.apple.com/documentation/alarmkit/alarmbutton/init(text:textcolor:systemimagename:) | `text` is a `LocalizedStringResource`, so string literals work. |
| `AlarmAttributes<WakeMetadata>(presentation:metadata:tintColor:)` | OK | https://developer.apple.com/documentation/alarmkit/alarmattributes/init(presentation:metadata:tintcolor:) | `metadata` is `Metadata?`. The widget reads `context.attributes.metadata` as optional (`WakeLockWidget.swift:56`), which matches. |
| `AlarmManager.AlarmConfiguration<WakeMetadata>(countdownDuration:schedule:attributes:stopIntent:secondaryIntent:sound:)` | OK | https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmconfiguration/init(countdownduration:schedule:attributes:stopintent:secondaryintent:sound:) | `stopIntent` and `secondaryIntent` are `(any LiveActivityIntent)?`, and `sound` is `AlertConfiguration.AlertSound`. |
| `secondaryIntent(...) -> (any LiveActivityIntent)?` (`AlarmEngine.swift:748`) | FIXED (F1) | https://developer.apple.com/documentation/appintents/liveactivityintent | Missing `import AppIntents`. |
| `WakeMetadata: AlarmMetadata` (`Shared/WakeMetadata.swift`) | OK (base) | https://developer.apple.com/documentation/alarmkit/alarmmetadata | `AlarmMetadata : Decodable, Encodable, Hashable, Sendable`. A struct of two `Int`s synthesizes all four. |
| `Alarm.Schedule.fixed(_:)`, `if case .fixed(let d)? = a.schedule` | OK (base) | https://developer.apple.com/documentation/alarmkit/alarm/schedule-swift.enum | |
| `AlarmManager.alarms` (throws), `alarmUpdates`, `authorizationUpdates`, `authorizationState`, `requestAuthorization()`, `stop(id:)`, `cancel(id:)` | OK (base) | https://developer.apple.com/documentation/alarmkit/alarmmanager | Present at `c9a1022`. The explicit `[SystemAlarm]` annotation on the `try manager.alarms.map` (`AlarmEngine.swift:1260`) is fine. |
| `AlarmManager.AlarmError.maximumLimitReached` (catch pattern) | OK | https://developer.apple.com/documentation/alarmkit/alarmmanager/alarmerror | |
| `AlarmManager.AuthorizationState` (`.authorized` / `.denied` / `.notDetermined`) in switches | OK | https://developer.apple.com/documentation/alarmkit/alarmmanager/authorizationstate-swift.enum | |
| `AlertConfiguration.AlertSound.named(_:)` (`SoundOption.swift:22,36`) | OK (base) | https://developer.apple.com/documentation/activitykit/alertconfiguration/alertsound | |
| `.orange` / `.white` `Color` in `AlarmEngine+LimitProbe.swift`, which imports only Foundation and AlarmKit | UNSURE (low) | https://developer.apple.com/documentation/alarmkit/alarmattributes/init(presentation:metadata:tintcolor:) | The type is inferred from AlarmKit's `Color` parameters, so it should resolve. **If** you get *cannot infer contextual base* or *type 'Color' has no member*, add `import SwiftUI` to that file. |

### ActivityKit / WidgetKit (bedtime countdown and alarm Live Activity)

| API (where) | Verdict | Source | Note / likely fix |
|---|---|---|---|
| `Activity.request(attributes:content:pushType:style:alertConfiguration:start:)` (`BedtimeActivityController.swift:84`) | OK | https://developer.apple.com/documentation/activitykit/activity/request(attributes:content:pushtype:style:alertconfiguration:start:) | iOS 26.0. `style:` and `alertConfiguration:` are required (no default), and both are passed. A sibling `startDate:` variant also exists. |
| `Activity.request(attributes:content:pushType:)` | OK | https://developer.apple.com/documentation/activitykit/activity | |
| `AlertConfiguration(title:body:sound:)` with an interpolated `body` | OK | https://developer.apple.com/documentation/activitykit/alertconfiguration/init(title:body:sound:) | Takes `LocalizedStringResource`, which accepts string interpolation. |
| `ActivityState.pending` and a `switch` with `default` | OK | https://developer.apple.com/documentation/activitykit/activitystate | Cases: active, dismissed, pending, stale, ended. |
| `ActivityContent(state:staleDate:relevanceScore:)` | OK | https://developer.apple.com/documentation/activitykit/activitycontent/init(state:staledate:relevancescore:) | |
| `activity.end(nil, dismissalPolicy: .immediate)` | OK | https://developer.apple.com/documentation/activitykit/activity | |
| `ActivityAuthorizationInfo().areActivitiesEnabled` | OK | https://developer.apple.com/documentation/activitykit/activityauthorizationinfo/areactivitiesenabled | |
| `ActivityConfiguration(for:)` with `dynamicIsland:`, `.keylineTint`, `.widgetURL`, `.activityBackgroundTint`, `.activitySystemActionForegroundColor`, `context.isStale` | OK | https://developer.apple.com/documentation/widgetkit/activityconfiguration | |
| `Text(timerInterval:countsDown:showsHours:)` | OK | https://developer.apple.com/documentation/swiftui/text/init(timerinterval:pausetime:countsdown:showshours:) | `pauseTime:` defaults to nil. |
| `WidgetBundle` containing two `ActivityConfiguration`s | OK | https://developer.apple.com/documentation/widgetkit/widgetbundle | |

### AppIntents

| API (where) | Verdict | Source | Note / likely fix |
|---|---|---|---|
| `LiveActivityIntent` (Stop, Open and Desk intents) | OK | https://developer.apple.com/documentation/appintents/liveactivityintent | |
| `static let title: LocalizedStringResource` | OK (base) | https://developer.apple.com/documentation/appintents/appintent/title | |
| `static let description = IntentDescription(...)`, where the requirement is `IntentDescription?` | OK (base) | https://developer.apple.com/documentation/appintents/appintent/description | Same form as v1.0, which compiled. |
| `static let isDiscoverable = false` | OK | https://developer.apple.com/documentation/appintents/appintent/isdiscoverable | iOS 17. |
| `static let openAppWhenRun = true` (`OpenWakeLockIntent`) | OK (may warn) | https://developer.apple.com/documentation/appintents/appintent/openappwhenrun | Not marked deprecated in the docs. In the iOS 26 SDK it may produce a "use supportedModes" deprecation **warning**. Ignore it, because changing it would change behaviour. |
| `static let supportedModes: IntentModes = .background` (`DeskCheckIntent`) | OK (base) | https://developer.apple.com/documentation/appintents/intentmodes | iOS 26. |
| `static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed` | OK (base) | https://developer.apple.com/documentation/appintents/appintent/authenticationpolicy | |
| `@Parameter(title:) var alarmID: String` with `init()` | OK (base) | https://developer.apple.com/documentation/appintents/parameter | |
| `nonisolated(unsafe) static var handler: (@Sendable (String) async -> Void)?` (`StopIntentBridge`, `DeskIntentBridge`) | OK | https://github.com/swiftlang/swift-evolution/blob/main/proposals/0412-strict-concurrency-for-global-variables.md | `DeskIntentBridge` has the same form and was in the base. The `await AlarmEngine.shared.handleStopIntent(alarmID:)` closure in `WakeLockApp.init` matches the base `handleDeskIntent` closure. |

### StoreKit 2 (`WakeLock/Store/SubscriptionStore.swift`, `SubscriptionStore.isEnabled = false`)

| API | Verdict | Source | Note |
|---|---|---|---|
| `Product.products(for:)`, `product.purchase()`, `Product.PurchaseResult` (`.success(.verified/.unverified)`, `.userCancelled`, `.pending`, `@unknown default`) | OK | https://developer.apple.com/documentation/storekit/product/purchaseresult | |
| `Transaction.updates`, `.currentEntitlements`, `.all`, `transaction.finish()` | OK | https://developer.apple.com/documentation/storekit/transaction/updates | `SubscriptionStore.swift` does not import SwiftUI, so `Transaction` is not ambiguous there. |
| `Product.SubscriptionInfo.status` (async throws), `.state`, `.renewalInfo`, `RenewalState` cases | OK | https://developer.apple.com/documentation/storekit/product/subscriptioninfo/renewalstate | |
| `isEligibleForIntroOffer` (async get) | OK | https://developer.apple.com/documentation/storekit/product/subscriptioninfo/iseligibleforintrooffer | |
| `Transaction.offer?.type == .introductory`, `offer?.paymentMode == .freeTrial` | OK | https://developer.apple.com/documentation/storekit/transaction/offer-swift.property | iOS 17.2. |
| `RenewalInfo.gracePeriodExpirationDate`, `.willAutoRenew`, `.autoRenewPreference`; `transaction.ownershipType == .familyShared`, `.revocationDate`, `.expirationDate` | OK | https://developer.apple.com/documentation/storekit/product/subscriptioninfo/renewalinfo | |
| `AppStore.sync()`, `catch StoreKitError.userCancelled` | OK | https://developer.apple.com/documentation/storekit/appstore/sync() | |
| `product.priceFormatStyle`, `displayPrice`, `subscription?.introductoryOffer?.paymentMode == .freeTrial` | OK | https://developer.apple.com/documentation/storekit/product/priceformatstyle | |
| `.manageSubscriptionsSheet(isPresented:)` (`D2SettingsPages.swift:226`) | OK | https://developer.apple.com/documentation/storekit/view/managesubscriptionssheet(ispresented:) | The file imports StoreKit. |
| `nonisolated(unsafe) private var updatesTask` and `deinit { updatesTask?.cancel() }` in a `@MainActor` class | OK | https://github.com/swiftlang/swift-evolution/blob/main/proposals/0412-strict-concurrency-for-global-variables.md | |

### HealthKit, UserNotifications, FamilyControls / ManagedSettings / DeviceActivity, UIKit

| API | Verdict | Source | Note |
|---|---|---|---|
| `HKHealthStore.requestAuthorization(toShare:read:)`, `HKSampleQueryDescriptor(predicates: [.categorySample(...)], sortDescriptors:)`, `HKCategoryValueSleepAnalysis.awake` | OK (base) | https://developer.apple.com/documentation/healthkit/hksamplequerydescriptor | |
| `UNUserNotificationCenter.notificationSettings()` (async), `add(_:)` (async), `UNCalendarNotificationTrigger`, `UNTimeIntervalNotificationTrigger` | OK | https://developer.apple.com/documentation/usernotifications/unusernotificationcenter | |
| `AuthorizationCenter.shared.requestAuthorization(for: .individual)` | OK (base) | https://developer.apple.com/documentation/familycontrols/authorizationcenter/requestauthorization(for:) | |
| `.familyActivityPicker(isPresented:selection:)` (Sleep, Onboarding, D2 sleep settings) | OK | https://developer.apple.com/documentation/familycontrols/familyactivitypicker | `@MainActor`, used from View bodies. |
| `ManagedSettingsStore(named:)`, `shield.applicationCategories = .specific(...)`, `shield.webDomainCategories`, `FamilyActivitySelection` Codable | OK (base) | https://developer.apple.com/documentation/managedsettings/shieldsettings | |
| `DeviceActivityMonitor.intervalDidStart/End(for:)` | OK (base) | https://developer.apple.com/documentation/deviceactivity/deviceactivitymonitor | |
| `UIApplication.beginBackgroundTask(withName:expirationHandler:)` with `MainActor.assumeIsolated { }` inside (`AlarmEngine.swift:620, 1383`) | OK (may warn) | https://developer.apple.com/documentation/uikit/uiapplication/beginbackgroundtask(withname:expirationhandler:) | The SDK declares the handler `@MainActor @Sendable`, so `assumeIsolated` is redundant but legal. **If** Xcode reports an error there, replace the inner block with a direct call (`self?.endArmingTask()` / `self?.endSweepTask(key)`). |
| `.backgroundTask(.appRefresh(_:))` | OK (base) | https://developer.apple.com/documentation/swiftui/scene/backgroundtask(_:action:) | |
| `UIContentSizeCategory(DynamicTypeSize)`, `UIFontMetrics.scaledValue(for:compatibleWith:)` (`LITokens.swift:228`) | OK | https://developer.apple.com/documentation/uikit/uicontentsizecategory/init(_:)-abz4 | iOS 15 SwiftUI overlay init. |

### SwiftUI (the D2_IMPLEMENTATION §8 step 2 list, items 1–24, plus others found)

| # | API | Verdict | Source | Note / likely fix |
|---|---|---|---|---|
| 1 | `@Environment(\.accessibilityVoiceOverEnabled)` | OK | https://developer.apple.com/documentation/swiftui/environmentvalues/accessibilityvoiceoverenabled | iOS 15. |
| 2 | `.coordinateSpace(.named(_:))`, `DragGesture(minimumDistance:coordinateSpace: .named)`, `SpatialTapGesture(coordinateSpace:)` | OK | https://developer.apple.com/documentation/swiftui/view/coordinatespace(_:) | iOS 17 `NamedCoordinateSpace`. |
| 3 | `LISheet(... @ViewBuilder footer: () -> Footer = { EmptyView() })` (`LIChrome.swift:16`) | **UNSURE** | https://github.com/swiftlang/swift-evolution/blob/main/proposals/0347-type-inference-from-default-exprs.md | SE-0347 (Swift 5.7) allows a default expression to infer a type's generic parameter, but the proposal does not cover closure-typed parameters. **If** the error is *cannot convert value of type 'EmptyView' to closure result type 'Footer'* or *generic parameter 'Footer' could not be inferred*: delete the `= { EmptyView() }` default and add `extension LISheet where Footer == EmptyView { init(_ title: String, subtitle: String? = nil, onClose: @escaping () -> Void, @ViewBuilder content: () -> Content) { self.init(title, subtitle: subtitle, onClose: onClose, content: content, footer: { EmptyView() }) } }`. |
| 4 | `.sensoryFeedback(.selection, trigger:)` on `ClockTime`, `.impact(weight: .light)`, `sensoryFeedback(_:trigger:condition:)`, `sensoryFeedback(trigger:_:)` | OK | https://developer.apple.com/documentation/swiftui/view/sensoryfeedback(_:trigger:) | `ClockTime` is `Hashable` (so also `Equatable`). |
| 5 | `onChange(of:initial:_:)` with private `Equatable` structs (`RunKey`, `HoldOutcome?`, `PlanDaySelection`) | OK | https://developer.apple.com/documentation/swiftui/view/onchange(of:initial:_:) | All the values are `Equatable`. |
| 6 | `LongPressGesture.sequenced(before:)` with `case .second(true, let drag?)`; `onLongPressGesture(minimumDuration:perform:onPressingChanged:)`; `.gesture(_:including:)` | OK | https://developer.apple.com/documentation/swiftui/view/onlongpressgesture(minimumduration:perform:onpressingchanged:) | |
| 7 | `.accessibilityAdjustableAction`; `accessibilityRepresentation { Toggle(isOn: configuration.$isOn) ... }` | OK | https://developer.apple.com/documentation/swiftui/view/accessibilityrepresentation(representation:) | |
| 8 | `Canvas` | OK | https://developer.apple.com/documentation/swiftui/canvas | |
| 9 | `Path.addArc(... clockwise:)` direction | OK (compile) / runtime check | https://developer.apple.com/documentation/swiftui/path/addarc(center:radius:startangle:endangle:clockwise:transform:) | This only affects the visual result. Check it on the simulator. |
| 10 | `.fontWeight(_:)`, `Font.width(.expanded)`, `Font.italic()`, `.monospacedDigit()` | OK | https://developer.apple.com/documentation/swiftui/font/width(_:) | |
| 11 | Generic views with `@ViewBuilder let content` and memberwise inits (`D2Card`, `D2SleepRow`, `LIDayDial<Centre>`) | UNSURE (low) | https://docs.swift.org/swift-book/documentation/the-swift-programming-language/attributes/#resultBuilder | A memberwise init for a `@ViewBuilder let` property takes a builder closure (Swift 5.4+). **If** Xcode says *extra trailing closure*, write an explicit `init(@ViewBuilder content: () -> Content)`. |
| 12 | `navigationDestination(item:destination:)`, `navigationDestination(for:destination:)` given a method reference, `navigationDestination(isPresented:)` | OK | https://developer.apple.com/documentation/swiftui/view/navigationdestination(item:destination:) | |
| 13 | `.sheet(item:)`, nested sheets, `.fullScreenCover`, `.interactiveDismissDisabled` | OK | https://developer.apple.com/documentation/swiftui/view/fullscreencover(ispresented:ondismiss:content:) | |
| 14 | `.familyActivityPicker(isPresented:selection:)` | OK | (see FamilyControls) | |
| 15 | `TextField(_:text:axis:)` and `.lineLimit(1...3)` | OK | https://developer.apple.com/documentation/swiftui/textfield/init(_:text:axis:) | |
| 16 | `.alert(_:isPresented:actions:message:)` with a `String` title, and an `if let` inside `message:` | OK | https://developer.apple.com/documentation/swiftui/view/alert(_:ispresented:actions:message:) | The `StringProtocol` overload covers computed `String` titles. |
| 17 | `switch` on an `Optional` in `@ViewBuilder`; `if let x` shorthand | OK | https://github.com/swiftlang/swift-evolution/blob/main/proposals/0345-if-let-shorthand.md | |
| 18 | `ForEach` over tuples `id: \.0`, `Array(enumerated())` with `id: \.offset` / `\.element`, `ArraySlice` | OK | https://developer.apple.com/documentation/swiftui/foreach | `\.element` needs `Hashable` elements. |
| 19 | `Path.strokedPath(_:)`, `Circle().inset(by:)` | OK | https://developer.apple.com/documentation/swiftui/path/strokedpath(_:) | |
| 20 | `TimelineView(.everyMinute)` / `.periodic` | OK | https://developer.apple.com/documentation/swiftui/timelineview | |
| 21 | StoreKit `manageSubscriptionsSheet`, `introductoryOffer?.paymentMode == .freeTrial` | OK | (see StoreKit) | |
| 22 | `presentationCornerRadius`, `presentationBackground`, `preferredColorScheme(.dark)`, `ViewThatFits`, `.contentTransition(.numericText())` / `.symbolEffect(.replace)`, `#Preview(_:traits: .fixedLayout(width:height:))`, `ListFormatter.localizedString(byJoining:)`, `r.method == .health` (Optional vs. case) | OK | https://developer.apple.com/documentation/swiftui/view/presentationcornerradius(_:) · https://developer.apple.com/documentation/foundation/listformatter/localizedstring(byjoining:) | |
| 23 | `.onChange(of: D2EngineAdapter.deskTakeoverApplies(engine, now: now))` in a `TimelineView`; `AnyView` slots | OK | https://developer.apple.com/documentation/swiftui/view/onchange(of:initial:_:) | `D2EngineAdapter` is `@MainActor`, and View bodies are `@MainActor`. |
| 24 | Exhaustive `switch`es over `AttendanceRecord.Outcome` (6 cases incl. `.skipped`, `.rest`), `DayStatus` (9 cases), `AlarmReadiness` (8 cases incl. `.unverified`, `.permissionNotAsked`) | OK | — | A script listed every `switch` in WakeLock/ and Shared/, and each one was read. These are all exhaustive or use `default`: `HomeSleepViews.swift:552`, `HomeView.swift:1038`, `DeskViews.swift:316,330`, `AdherenceView.swift:10,21`, `D2EngineAdapter+Today.swift:28`, `D2SettingsView.swift:188`. |
| 25 | `.scrollBounceBehavior`, `.scrollClipDisabled`, `.toolbarBackground(_:for:)`, `.matchedGeometryEffect`, `.safeAreaInset`, `.submitLabel`, `.scrollDismissesKeyboard`, `.symbolEffect(.variableColor.iterative, isActive:)` | OK | https://developer.apple.com/documentation/swiftui/view/scrollclipdisabled(_:) · https://developer.apple.com/documentation/swiftui/view/symboleffect(_:options:isactive:) | |
| 26 | `.accessibilityAction(named: Text(...), action)` | OK | https://developer.apple.com/documentation/swiftui/view/accessibilityaction(named:_:) | The `Text` overload has existed since iOS 13. |

### Concurrency (Swift 5 mode)

| Item | Verdict | Note |
|---|---|---|
| Synchronous use of `@MainActor` state (`AlarmEngine`, `BlockingManager`, `HealthSleep`, `BedtimeActivityController`, `SubscriptionStore`, `D2EngineAdapter`/`D2SleepActions`/`D2AlarmAdapter`/`D2MoreActions`/`PlanTime`/`D2FocusTimes`/`D2BedtimeUnlock`, `UIFlags.paywall`) from non-isolated code | OK | A script checked every top-level non-View type and free function in WakeLock/. Every caller is a View (which is `@MainActor` in the iOS 18+ SDK), is itself marked `@MainActor` (`HomeModel.init`, `WatchReminder.schedule`, `UIFlags.paywall`), or is an extension of a `@MainActor` type. There were no hits outside those. |
| `StopIntentBridge` / `DeskIntentBridge` handlers (`@Sendable` async closures calling MainActor methods with `await`) | OK | The same form as the base. |
| `DiagnosticLog` (`@unchecked Sendable`, static `DateFormatter`) | OK (may warn) | |

### Imports

A script mapped each framework symbol to the imports of its file, for WakeLock/, Shared/ and the extensions. The only real gap was F1. One other hit was a false positive: `DesignSystem.swift` uses `Transaction`, which is SwiftUI's `Transaction`, not StoreKit's. Files that import both SwiftUI and StoreKit (`D2OnboardingView.swift`, `D2OnboardingView+Finish.swift`, `D2SettingsPages.swift`) never write the bare name `Transaction`, so it cannot be ambiguous there.

## 3. Target membership (`WakeLock.xcodeproj`, read with xcodeproj 1.28.1)

| Target | Sources | Findings |
|---|---|---|
| WakeLock (app) | 136 | It holds every `.swift` under `WakeLock/` and `Shared/` **except** `Shared/Core/PlatformAlarmBackend.swift`. That file is intentional: it is a documentation-only protocol with no users, which `swift test` still compiles. No duplicate build files. No file is missing from disk. |
| WakeLockWidget | 8 | `WakeLockWidget/WakeLockWidget.swift`, `WakeLockWidget/BedtimeCountdownLiveActivity.swift`, `Shared/WakeMetadata.swift`, `Shared/DiagnosticLog.swift`, `Shared/StopWakeAlarmIntent.swift`, `Shared/OpenWakeLockIntent.swift`, `Shared/DeskCheckIntent.swift`, `Shared/BedtimeActivityAttributes.swift`. Every type these files reference is in the same target: `DiagnosticLog`, the bridges, `WakeMetadata` and `BedtimeActivityAttributes`. None of them use `Shared/Core` or the app. |
| WakeLockActivityMonitor | 2 | `ActivityMonitor.swift` and `Shared/Blocking/BlockingShared.swift`, with FamilyControls, ManagedSettings and DeviceActivity linked. They are self-contained. |

- **Dual membership is correct.** The intents, `WakeMetadata`, `DiagnosticLog` and `BedtimeActivityAttributes` are in both the app and the widget, as `LiveActivityIntent` and `ActivityAttributes` require. `BlockingShared` is in both the app and the monitor.
- **No duplicate top-level type names** within any target. Private types were checked against internal ones too.
- **Resources:** 7 sound files, `Assets.xcassets` and `PrivacyInfo.xcprivacy` are in the app. Each extension has its own `PrivacyInfo.xcprivacy`.
- **Info.plist (app):** `NSAlarmKitUsageDescription`, `NSSupportsLiveActivities`, `NSHealthShareUsageDescription` (read-only; no `NSHealthUpdateUsageDescription` is needed because `toShare: []`), `NSCameraUsageDescription`, `NSLocalNetworkUsageDescription` with `NSBonjourServices`, `BGTaskSchedulerPermittedIdentifiers` = `wakelock.refresh` with `UIBackgroundModes` = `fetch`, the URL scheme `wakelock`, and `WakeLockAppGroup`. These match the frameworks used.
- **Info.plist (widget):** `com.apple.widgetkit-extension`. **(Monitor):** `com.apple.deviceactivity.monitor-extension`, with principal class `$(PRODUCT_MODULE_NAME).ActivityMonitor` (the class name matches).
- **Entitlements:** `Config/WakeLock.entitlements` (Family Controls, App Group, HealthKit) and `Config/ActivityMonitor.entitlements` (Family Controls, App Group) match the capabilities used. They are applied only when `WAKELOCK_*_ENTITLEMENTS` is uncommented in `Config/Signing.xcconfig`. That is the documented capability build; without it, blocking and Health report "capability not enabled" by design. AlarmKit and Live Activities need no entitlement.

## 4. Checks re-run on this branch

- `run_core_tests.sh precompile <worktree>`: **510 tests, 2 failures**. Both failures are the known harness path artefact `EngineRulesTests.testPolicyFileNamesExistInTheAppBundleSources` (`silence.caf`, `alert_audible.caf`).
- `swiftc -parse -swift-version 5` (Swift 6.1.3, Linux chroot) on **all 166** tracked `.swift` files: 0 failures. `parse_decide.sh` (files changed vs `feature/d2-ui`): 8/8 ok.
- `scripts/swift_syntax_check.py` (tree-sitter): 166 OK, 0 failures.

## 5. Cheat sheet for the Mac session ("if Xcode says X, do Y")

| Xcode says… | Where | Do |
|---|---|---|
| *Cannot find type 'LiveActivityIntent' in scope* | anywhere | Add `import AppIntents` to that file. F1 already did this for `AlarmEngine.swift`. |
| *Cannot convert value of type 'EmptyView' to closure result type 'Footer'* / *generic parameter 'Footer' could not be inferred* | `LIChrome.swift:16` and callers with no `footer:` | Apply the `extension LISheet where Footer == EmptyView` init from row 3. |
| *Extra trailing closure passed in call* / *missing argument for parameter 'content'* | `D2Card`, `D2SleepRow`, `LIDayDial` call sites | Give the struct an explicit `init(..., @ViewBuilder content: () -> Content)` that stores `content()`. |
| *Type 'Color' has no member 'orange'* / *cannot infer contextual base* | `Dev/AlarmEngine+LimitProbe.swift` | Add `import SwiftUI`. |
| *'init(title:stopButton:secondaryButton:secondaryButtonBehavior:)' was deprecated* | anywhere | Nothing in the app uses it any more. If it appears, use `Alert(title:secondaryButton:secondaryButtonBehavior:)` (iOS 26.1). |
| *'openAppWhenRun' was deprecated… use supportedModes* (warning) | `OpenWakeLockIntent.swift` | Leave it. It is a warning, and switching to `supportedModes = .foreground` is a behaviour decision. |
| *Call to main actor-isolated … in a synchronous nonisolated context* | a helper enum or free function | Put `@MainActor` on that helper (the pattern used by `D2EngineAdapter`, `PlanTime`, `D2FocusTimes`). Do not use `nonisolated(unsafe)`. |
| *Main actor-isolated property … can not be referenced from a Sendable closure* / `assumeIsolated` complaint | `AlarmEngine.swift:621, 1384` | Replace `MainActor.assumeIsolated { … }` with the direct call. The SDK already makes the handler `@MainActor`. |
| *'Transaction' is ambiguous for type lookup* | a file that imports both SwiftUI and StoreKit | Write `StoreKit.Transaction`. |
| *Switch must be exhaustive* | after adding an enum case | See §2 row 24 for the switches that already handle `.skipped` and `.rest`. Add the case and do not add `default`, so that future cases are still caught. |
| *Referencing initializer 'init(_:content:)' on 'ForEach' requires that '…' conform to 'Identifiable'* | `ForEach(Array(x.enumerated()), id: \.element)` | Use `id: \.offset`. |
| *Type '…' does not conform to protocol 'AlarmMetadata'* | a new metadata type | Make it a `struct` whose fields are all `Codable & Hashable & Sendable`. |
| Widget target: *Cannot find 'X' in scope* for an app type | `WakeLockWidget` | Do not add the app file to the widget. Move the small shared piece into `Shared/` and add only that file to both targets, as was done for `WakeMetadata`. |
| `PlatformAlarmBackend` not found | — | It is not meant to be in the app target. It is unused. |
