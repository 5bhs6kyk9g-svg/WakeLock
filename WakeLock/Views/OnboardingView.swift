// First-run setup (Figma: Onboarding 01–10; 04 is the real iOS alert, not built here).
// Welcome → how it works → Alarms → notifications → Watch → iPhone placement → first alarm
// → test → it works. Every step can be skipped; permissions use the real iOS prompts, the first
// alarm is a real schedule and the test is the engine's real quick test.
import SwiftUI
import UIKit
import AlarmKit
import UserNotifications

struct OnboardingView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @EnvironmentObject private var store: Store
    @AppStorage("onboarded") private var onboarded = false
    /// Figma M3: the trial disclosure page before Home. Only ever true when `Store.isEnabled`.
    @State private var showTrialOffer = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page: Page = .welcome
    @State private var forward = true
    @State private var firstTime = WakeSchedule.referenceDate(hour: 6, minute: 30)
    @State private var firstMode: RepeatChoice = .weekdays
    @State private var firstDays: Set<Weekday> = Weekday.weekdays
    /// The schedule this onboarding created, so going back and saving again edits it.
    @State private var createdID: UUID?
    @State private var busy = false
    @State private var test: TestState = .idle
    @State private var testPassed = false
    @State private var testButtonHaptic = 0
    @State private var ending = false
    @ScaledMetric(relativeTo: .largeTitle) private var displaySize: CGFloat = 48
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    enum Page: Int, CaseIterable {
        case welcome, how, alarms, notifications, watch, iphone, firstAlarm, test, done
    }

    enum TestState: Equatable {
        case idle
        /// Armed at this time (pulses start ~15 s later).
        case armed(Date)
        /// runQuickTest returned without arming (permission or sound missing).
        case failed
    }

    private let stepCount = Page.allCases.count - 1

    var body: some View {
        VStack(spacing: 0) {
            topBar
            ZStack {
                GeometryReader { geo in
                    ScrollView {
                        pageContent
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .frame(minHeight: page == .welcome ? geo.size.height : 0,
                                   alignment: page == .welcome ? .center : .top)
                            .padding(.horizontal, WL.margin)
                            .padding(.bottom, 24)
                    }
                    .scrollBounceBehavior(.basedOnSize)
                }
                .id(page)
                .transition(pageTransition)
            }
            .clipped()
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
                .padding(.horizontal, WL.buttonMargin)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(Color.bgBase)
                .animation(reduceMotion ? nil : Animation.easeOut(duration: 0.2), value: page)
        }
        .wlScreen()
        .overlay {
            if showTrialOffer {
                TrialOfferView(store: store) { onboarded = true }
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) { BannerView() }
        .sensoryFeedback(.selection, trigger: page)
        .sensoryFeedback(.success, trigger: testButtonHaptic)
    }

    private var pageTransition: AnyTransition {
        if reduceMotion { return .opacity }
        // Only the incoming page slides; the outgoing one fades, so the direction can't go stale.
        return .asymmetric(insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                           removal: .opacity)
    }

    // MARK: Navigation

    private func go(_ p: Page) {
        forward = p.rawValue >= page.rawValue
        withAnimation(reduceMotion ? Animation.easeOut(duration: 0.15) : Animation.spring(response: 0.42, dampingFraction: 0.9)) {
            page = p
        }
        // Move VoiceOver to the new page.
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    private func next() {
        if let p = Page(rawValue: page.rawValue + 1) { go(p) } else { finish() }
    }

    private func back() {
        if let p = Page(rawValue: page.rawValue - 1) { go(p) }
    }

    /// Payments off: identical to the RC. Payments on and no trial or unlock yet: one more page
    /// (Figma M3) with the 3.1.1 disclosure before Home.
    private func finish() {
        if Store.isEnabled, !showTrialOffer, store.state == .trialAvailable || store.state == .expired {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.3)) { showTrialOffer = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                UIAccessibility.post(notification: .screenChanged, argument: nil)
            }
            return
        }
        onboarded = true
    }

    @ViewBuilder
    private var topBar: some View {
        if page == .welcome {
            HStack(spacing: 8) {
                Image(systemName: "lock.fill")
                    .font(.footnote)
                    .foregroundStyle(Color.ember)
                    .accessibilityHidden(true)
                Text("WAKELOCK")
                    .font(.subheadline.weight(.semibold))
                    .tracking(3)
                    .foregroundStyle(Color.textPrimary)
                    .accessibilityLabel("WakeLock")
                Spacer()
                QuietTextButton(title: "Skip") { finish() }
                    .accessibilityHint("Skips setup and opens WakeLock")
            }
            .padding(.leading, WL.margin)
            .padding(.trailing, WL.margin - 8)
            .frame(minHeight: 44)
        } else {
            HStack(spacing: 4) {
                Button(action: back) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                Spacer()
                Text("\(page.rawValue) of \(stepCount)")
                    .font(.caption.monospacedDigit().weight(.medium))
                    .foregroundStyle(Color.textTertiary)
                    .accessibilityLabel("Step \(page.rawValue) of \(stepCount)")
                if page != .done {
                    QuietTextButton(title: "Skip") { finish() }
                        .accessibilityHint("Skips the rest of setup and opens WakeLock")
                }
            }
            .padding(.leading, 8)
            .padding(.trailing, page == .done ? WL.margin : WL.margin - 8)
            .frame(minHeight: 44)
        }
    }

    // MARK: Pages

    @ViewBuilder
    private var pageContent: some View {
        switch page {
        case .welcome: welcome
        case .how: how
        case .alarms: alarms
        case .notifications: notifications
        case .watch: watch
        case .iphone: iphone
        case .firstAlarm: firstAlarm
        case .test: testPage
        case .done: done
        }
    }

    // 01 Welcome
    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            Spacer(minLength: 40)
            Text("Wake up.\nNot your partner.")
                .font(.system(size: displaySize, weight: .light))
                .foregroundStyle(Color.textPrimary)
                .lineLimit(dynamicTypeSize.isAccessibilitySize ? nil : 2)
                .minimumScaleFactor(0.6)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            Text("Your wrist wakes you. Your phone gets you out of bed.")
                .font(.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
            CombView(style: .armed)
                .padding(.top, 48)
            Text("An alarm you can't simply snooze away.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .padding(.top, 10)
            Spacer(minLength: 40)
        }
    }

    // 02 How it works
    private var how: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(text: "How it works").padding(.top, 24)
            VStack(spacing: 0) {
                HowStepRow(number: "01", icon: "applewatch", title: "Silent pulses on your wrist",
                           message: "At wake time your Watch taps you every \(engine.settings.intervalSeconds) s. No sound, so your partner sleeps on.")
                HowStepRow(number: "02", icon: "waveform", title: "The pulses keep coming",
                           message: "Stopping one on the Watch only stops that pulse. The next one comes anyway, for up to \(engine.settings.durationMinutes) min.")
                HowStepRow(number: "03", icon: "iphone", title: "I'M UP on your iPhone",
                           message: "Your iPhone stays outside the bedroom. Walking to it and sliding to wake ends the morning.")
            }
            .padding(.top, 16)
        }
    }

    private func intro(glyph: String, tint: Color = .textPrimary, filled: Bool = false,
                       title: String, message: String) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            GlyphCircle(icon: glyph, tint: tint, filled: filled)
            ScreenTitle(text: title)
            Text(message)
                .font(.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.top, 40)
    }

    // 03 Allow Alarms (04 is the real iOS alert)
    private var alarms: some View {
        VStack(alignment: .leading, spacing: 0) {
            intro(glyph: "bell", title: "Allow Alarms",
                  message: "WakeLock uses iOS Alarms to start the silent sequence on time, even in Sleep Focus.")
            VStack(alignment: .leading, spacing: 14) {
                IconLine(icon: "moon", text: "Works through Sleep Focus")
                IconLine(icon: "speaker.slash", text: "Vibration only. No sound")
                IconLine(icon: "checkmark.shield", text: "Turn it off anytime in Settings")
            }
            .padding(.top, 24)
            switch engine.authorization {
            case .authorized:
                IconLine(icon: "checkmark.circle.fill", text: "Alarms are allowed.", color: .statusArmed)
                    .padding(.top, 28)
            case .denied:
                VStack(alignment: .leading, spacing: 4) {
                    Text("Alarms are off for WakeLock. Nothing can ring until you turn them on in Settings › Apps › WakeLock.")
                        .font(.footnote)
                        .foregroundStyle(Color.statusWarning)
                        .fixedSize(horizontal: false, vertical: true)
                    QuietTextButton(title: "Open Settings", color: .textPrimary) { WL.openSystemSettings() }
                        .accessibilityHint("Opens WakeLock in the Settings app.")
                }
                .padding(.top, 28)
            default:
                EmptyView()
            }
        }
    }

    // 05 Notifications
    private var notifications: some View {
        VStack(alignment: .leading, spacing: 0) {
            intro(glyph: "bell.badge", title: "Quiet heads-ups",
                  message: "Silent notifications tell you when something could stop tomorrow's alarm: a missing permission or an incomplete schedule.")
            Text("No sounds. No marketing.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .padding(.top, 16)
            if engine.notificationStatus != .notDetermined {
                IconLine(icon: engine.notificationsAllowed ? "checkmark.circle.fill" : "minus.circle",
                         text: engine.notificationsAllowed ? "Notifications are allowed." : "Notifications are off. You can turn them on later in Settings.",
                         color: engine.notificationsAllowed ? .statusArmed : .textSecondary)
                    .padding(.top, 28)
            }
        }
        .task { await engine.refreshNotificationStatus() }
    }

    // 06 Watch setup
    private var watch: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(text: "Set up your Watch").padding(.top, 24)
            Text("These settings make the pulses reliable and keep them silent. WakeLock can't see your Watch, so tick each one once you've checked it.")
                .font(.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            WatchChecklist().padding(.top, 16)
            Text("Check them in the Watch app on your iPhone and on the Watch itself. Don't hide WakeLock or lock it with Face ID: iOS silently turns off alarms for hidden or locked apps.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
    }

    // 07 iPhone outside
    private var iphone: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(text: "Put your iPhone outside the bedroom").padding(.top, 24)
            Text("Charge it in the hall or kitchen. Your wrist wakes you. Walking to your iPhone gets you up.")
                .font(.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            HStack(alignment: .top, spacing: 0) {
                placeNode(icon: "applewatch", title: "Your wrist", detail: "In bed")
                placeLink
                placeNode(icon: "door.left.hand.open", title: "Door", detail: "A few steps")
                placeLink
                placeNode(icon: "iphone", title: "iPhone", detail: "Charging outside", highlighted: true)
            }
            .padding(.top, 48)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Your wrist in bed, a few steps through the door, iPhone charging outside.")
            Text("You can always stop WakeLock: Emergency disarm is in Settings.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 40)
        }
    }

    private func placeNode(icon: String, title: String, detail: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 6) {
            GlyphCircle(icon: icon, tint: highlighted ? .ember : .textPrimary, filled: highlighted)
            Text(title).font(.footnote).foregroundStyle(Color.textPrimary)
                .multilineTextAlignment(.center)
            Text(detail).font(.caption.weight(.medium)).foregroundStyle(Color.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
    }

    private var placeLink: some View {
        Image(systemName: "chevron.right")
            .font(.footnote)
            .foregroundStyle(Color.textQuaternary)
            .frame(height: 56)
    }

    // 08 First alarm
    private var firstAlarm: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(text: "Set your first alarm").padding(.top, 24)
            WakeTimeWheel(time: $firstTime)
                .padding(.top, 8)
            RepeatPicker(mode: $firstMode, days: $firstDays, time: firstTime)
                .padding(.top, 16)
            Text(firstAlarmNote)
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 12)
        }
    }

    private var firstAlarmInvalid: Bool { firstMode == .custom && firstDays.isEmpty }

    private var firstAlarmButtonTitle: String { createdID == nil ? "Set alarm" : "Update alarm" }

    private var firstAlarmNote: String {
        let s = engine.settings
        var note = "Pulses every \(s.intervalSeconds) s for up to \(s.durationMinutes) min. You can change this later."
        let others = engine.schedules.filter { $0.id != createdID }.count
        if others > 0 {
            note += " You already have \(others == 1 ? "1 alarm" : "\(others) alarms"); this adds another."
        }
        return note
    }

    // 09 Test alarm
    private var testPage: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let occ = testOccurrence(now: now)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: "Quick test · about 1 min")
                    if let t = occ {
                        let p = engine.pulseInfo(for: t, now: now)
                        let left = now < t.start ? t.start.timeIntervalSince(now) : t.end.timeIntervalSince(now)
                        HeroText(text: String(format: "0:%02d", max(0, min(59, Int(left.rounded(.up))))))
                            .accessibilityLabel(Text(verbatim: now < t.start ? "Starts in \(Int(left.rounded(.up))) seconds" : "\(Int(left.rounded(.up))) seconds left"))
                        Text(p.index > 0 ? "Pulse \(p.index) of \(p.total) · every \(p.interval) s" : "First pulse in \(p.nextIn) s")
                            .font(.footnote.weight(.medium))
                            .monospacedDigit()
                            .foregroundStyle(Color.textSecondary)
                    } else {
                        HeroText(text: "0:15", dimmed: true)
                            .accessibilityHidden(true)
                        Text(idleTestText)
                            .font(.subheadline)
                            .foregroundStyle(test == .failed ? Color.statusWarning : Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        if test == .failed && engine.authorization != .authorized {
                            QuietTextButton(title: "Open Settings", color: .textPrimary) { WL.openSystemSettings() }
                                .accessibilityHint("Opens WakeLock in the Settings app.")
                        }
                    }
                }
                .padding(.top, 40)
                CombView(style: testComb(occ, now: now), tickCount: 36)
                    .padding(.top, 40)
                Text(verbatim: occ == nil && testEnded ? "No I'M UP needed now. Each morning, only I'M UP on your iPhone ends the sequence."
                     : "Feel it on your wrist? End it the way you will each morning.")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
    }

    /// The engine's quick test, while it's armed or running.
    private func testOccurrence(now: Date) -> ArmedOccurrence? {
        guard case .armed = test, let a = engine.activeOccurrence(now: now), a.isTest else { return nil }
        return a
    }

    /// The test was armed and has since finished on its own (nobody pressed I'M UP).
    private var testEnded: Bool {
        if case .armed = test { return true }
        return false
    }

    private var idleTestText: String {
        switch test {
        case .failed:
            return engine.authorization == .authorized
                ? "The test didn't start. Try again, or skip it and run one later from Settings."
                : "The test needs Alarms permission. Allow Alarms in Settings, then try again."
        case .armed:
            return "The test ended on its own. Run it again, or continue."
        case .idle:
            return "Wear your Watch. 12 silent pulses, 5 s apart, start 15 s after you tap Start. About 1 min in all."
        }
    }

    private func testComb(_ occ: ArmedOccurrence?, now: Date) -> CombView.Style {
        guard let occ else { return .off }
        if now < occ.start { return .armed }
        return .ringing(engine.pulseInfo(for: occ, now: now).fraction)
    }

    // 10 It works
    private var done: some View {
        let now = Date()
        let next = engine.nextOccurrence(now: now)
        let s = engine.settings
        let health = next.map { engine.health($0, now: now) }
        let ready = engine.authorization == .authorized && (health?.isComplete ?? false)
        let allowed = engine.authorization == .authorized
        var message = testPassed
            ? "Your Watch pulsed and you ended it on your iPhone."
            : "You can run a test any time from Settings."
        if !allowed {
            message = "Allow Alarms in Settings › Apps › WakeLock so WakeLock can wake you."
        } else if ready, let next {
            message += " You're locked in for \(WakeText.dayTime(next.start))."
        } else if engine.progress != nil {
            message += " WakeLock is still scheduling your alarm."
        }
        let title: String
        if !allowed {
            title = "Not armed yet."
        } else if testPassed {
            title = "It works."
        } else if ready {
            title = "You're set."
        } else {
            title = "Almost there."
        }
        let good = allowed && (testPassed || ready)
        return VStack(alignment: .leading, spacing: 0) {
            intro(glyph: good ? "checkmark" : (allowed ? "lock" : "bell.slash"),
                  tint: good ? Color.statusArmed : (allowed ? Color.textPrimary : Color.statusCritical),
                  filled: good || !allowed,
                  title: title,
                  message: message)
            if !allowed {
                QuietTextButton(title: "Open Settings", color: .textPrimary) { WL.openSystemSettings() }
                    .padding(.top, 8)
                    .accessibilityHint("Opens WakeLock in the Settings app.")
            }
            VStack(spacing: 0) {
                if let next, let health {
                    let label = engine.schedule(for: next).map { WakeText.repeatText($0) } ?? ""
                    let weekday = next.start.formatted(.dateTime.weekday(.abbreviated))
                    CheckRow(status: health.isComplete ? .ok : .pending, title: "Next alarm",
                             subtitle: label.isEmpty ? weekday : "\(weekday) · \(label)",
                             value: ClockFormat.short(next.start))
                } else {
                    CheckRow(status: .pending, title: "Next alarm", subtitle: "Add one from Home", value: nil)
                }
                CheckRow(status: .ok, title: "Sequence",
                         subtitle: "Every \(WakeText.seconds(s.intervalSeconds)) for \(s.durationMinutes) min",
                         value: "\(s.alarmCount) pulses")
                readinessRow(health: health)
            }
            .padding(.top, 24)
            Text(ReliabilityCopy.rearm(armAhead: s.armAhead))
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 16)
        }
    }

    @ViewBuilder
    private func readinessRow(health: OccurrenceHealth?) -> some View {
        if engine.authorization != .authorized {
            CheckRow(status: .fail, title: "Readiness", subtitle: "Alarms aren't allowed yet", value: "Not ready")
        } else if let p = engine.progress {
            CheckRow(status: .pending, title: "Readiness", subtitle: "Scheduling pulses", value: "\(p.done)/\(p.total)")
        } else if let health, health.isComplete {
            CheckRow(status: .ok, title: "Readiness",
                     subtitle: engine.lastReconcile.map { "Checked at \(ClockFormat.short($0))" } ?? "Checked",
                     value: "Ready")
        } else if let health {
            CheckRow(status: .warn, title: "Readiness", subtitle: "Only \(health.present) of \(health.expected) pulses scheduled. Open Readiness from Home.",
                     value: "Partial")
        } else {
            CheckRow(status: .pending, title: "Readiness", subtitle: "Nothing to arm yet", value: nil)
        }
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        switch page {
        case .welcome:
            Button("Get started") { next() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        case .how:
            Button("Continue") { next() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        case .iphone:
            Button("Got it") { next() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        case .alarms:
            VStack(spacing: 8) {
                if engine.authorization == .notDetermined {
                    Text("Next, iOS will ask you to confirm.")
                        .font(.footnote)
                        .foregroundStyle(Color.textTertiary)
                }
                Button {
                    allowAlarms()
                } label: {
                    if busy { ProgressView().tint(Color.bgBase) } else { Text("Continue") }
                }
                .buttonStyle(WLButtonStyle(kind: .primary))
                .disabled(busy)
                .accessibilityHint(Text(verbatim: engine.authorization == .notDetermined ? "Shows the iOS Alarms permission prompt." : ""))
            }
        case .notifications:
            Button {
                if engine.notificationStatus == .notDetermined { allowNotifications() } else { next() }
            } label: {
                if busy { ProgressView().tint(Color.bgBase) } else { Text("Continue") }
            }
            .buttonStyle(WLButtonStyle(kind: .primary))
            .disabled(busy)
            .accessibilityHint(Text(verbatim: engine.notificationStatus == .notDetermined ? "Shows the iOS notifications prompt." : ""))
        case .watch:
            Button("Continue") { next() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        case .firstAlarm:
            VStack(spacing: 4) {
                Button(firstAlarmButtonTitle) { saveFirstAlarm() }
                    .buttonStyle(WLButtonStyle(kind: .primary))
                    .disabled(firstAlarmInvalid)
                QuietTextButton(title: createdID == nil ? "Not now" : "Keep it as it is") { next() }
            }
        case .test:
            testFooter
        case .done:
            Button("Go to WakeLock") { finish() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        }
    }

    private var testFooter: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let running = testOccurrence(now: context.date) != nil
            VStack(spacing: 12) {
                if running {
                    SlideToWake(mode: .ringing("Slide to end the alarm")) { endTest(fromButton: false) }
                        .disabled(ending)
                    ImUpTextButton(enabled: !ending) { endTest(fromButton: true) }
                } else if testEnded {
                    Button("Continue") { go(.done) }
                        .buttonStyle(WLButtonStyle(kind: .primary))
                    Button("Run again") { startTest() }
                        .buttonStyle(WLButtonStyle(kind: .outline))
                        .disabled(busy)
                } else {
                    Button {
                        startTest()
                    } label: {
                        if busy { ProgressView().tint(Color.bgBase) } else { Text(verbatim: test == .failed ? "Try again" : "Start test") }
                    }
                    .buttonStyle(WLButtonStyle(kind: .primary))
                    .disabled(busy)
                    .accessibilityHint("Arms 12 silent pulses starting in 15 seconds.")
                    if busy, let p = engine.progress {
                        Text(verbatim: "Finishing your \(firstAlarmText) alarm first · \(p.done) of \(p.total)")
                            .font(.footnote)
                            .monospacedDigit()
                            .foregroundStyle(Color.textTertiary)
                    }
                    Button("Skip test") { go(.done) }
                        .buttonStyle(WLButtonStyle(kind: .outline))
                }
            }
        }
    }

    // MARK: Actions

    private func allowAlarms() {
        guard engine.authorization == .notDetermined else { next(); return }
        busy = true
        Task {
            await engine.requestAlarmsPermission()
            busy = false
            // Denied: stay here so the warning and Open Settings are seen; Continue then moves on.
            if engine.authorization == .authorized || AlarmManager.shared.authorizationState == .authorized { next() }
        }
    }

    private func allowNotifications() {
        busy = true
        Task {
            await engine.requestNotificationPermission()
            busy = false
            next()
        }
    }

    private func saveFirstAlarm() {
        guard !firstAlarmInvalid else { return }
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: firstTime)
        let id = createdID ?? UUID()
        let existing = engine.schedules.first { $0.id == id }
        var schedule = existing ?? WakeSchedule(id: id, hour: 6, minute: 30, days: [])
        schedule.hour = c.hour ?? 6
        schedule.minute = c.minute ?? 30
        schedule.days = firstMode == .once ? [] : firstDays
        schedule.isEnabled = true
        // Onboarding already had its own notifications step: don't ask again here.
        engine.upsert(schedule, askForNotifications: false)
        createdID = id
        next()
    }

    private func startTest() {
        guard !busy else { return }
        busy = true
        Task {
            await engine.runQuickTest()
            let armed = engine.activeOccurrence(now: Date())?.isTest ?? false
            test = armed ? .armed(Date()) : .failed
            busy = false
        }
    }

    private func endTest(fromButton: Bool) {
        guard !ending else { return }
        ending = true
        Task {
            let ok = await engine.imUp()
            ending = false
            if ok {
                if fromButton { testButtonHaptic += 1 }
                testPassed = true
                go(.done)
            }
        }
    }

    /// "6:30", the first alarm's time, for the test page.
    private var firstAlarmText: String { ClockFormat.short(firstTime) }
}
