// First-run setup (Figma: Onboarding 01–10; 04 is the real iOS alert, not built here).
// Welcome → how it works → Alarms → notifications → Watch → iPhone placement → first alarm
// → test → it works. Every step can be skipped; permissions use the real iOS prompts.
import SwiftUI
import AlarmKit
import UserNotifications

struct OnboardingView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @AppStorage("onboarded") private var onboarded = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var page: Page = .welcome
    @State private var firstTime = WakeSchedule.referenceDate(hour: 6, minute: 30)
    @State private var firstMode: ScheduleEditorView.RepeatMode = .weekdays
    @State private var busy = false
    @State private var testStarted = false
    @State private var testPassed = false
    @State private var ending = false
    @ScaledMetric(relativeTo: .largeTitle) private var displaySize: CGFloat = 44

    enum Page: Int, CaseIterable {
        case welcome, how, alarms, notifications, watch, iphone, firstAlarm, test, done
    }

    private let stepCount = 8

    var body: some View {
        VStack(spacing: 0) {
            if page != .welcome { topBar }
            GeometryReader { geo in
                ScrollView {
                    pageContent
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(minHeight: page == .welcome ? geo.size.height : 0,
                               alignment: page == .welcome ? .center : .top)
                        .padding(.horizontal, WL.margin)
                        .padding(.bottom, 24)
                        .id(page)
                        .transition(.opacity)
                }
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
                .padding(.horizontal, WL.buttonMargin)
                .padding(.top, 12)
                .padding(.bottom, 8)
                .background(Color.bgBase)
        }
        .wlScreen()
        .overlay(alignment: .top) { BannerView() }
    }

    // MARK: Navigation

    private func go(_ p: Page) {
        withAnimation(reduceMotion ? nil : Animation.easeOut(duration: 0.3)) { page = p }
    }

    private func next() {
        if let p = Page(rawValue: page.rawValue + 1) { go(p) } else { finish() }
    }

    private func back() {
        if let p = Page(rawValue: page.rawValue - 1) { go(p) }
    }

    private func finish() { onboarded = true }

    private var topBar: some View {
        HStack(spacing: 12) {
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
                .font(.footnote.monospacedDigit())
                .foregroundStyle(Color.textTertiary)
                .accessibilityLabel("Step \(page.rawValue) of \(stepCount)")
            if page != .done {
                Button("Skip") { finish() }
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
                    .frame(minHeight: 44)
                    .accessibilityHint("Skips setup and opens WakeLock")
            }
        }
        .padding(.leading, 8)
        .padding(.trailing, WL.margin)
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
        case .test: test
        case .done: done
        }
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Image(systemName: "lock").foregroundStyle(Color.ember)
                Text("WAKELOCK")
                    .font(.subheadline.weight(.semibold))
                    .tracking(3)
                    .foregroundStyle(Color.textPrimary)
                Spacer()
                Button("Skip") { finish() }
                    .font(.footnote)
                    .foregroundStyle(Color.textSecondary)
                    .frame(minHeight: 44)
                    .accessibilityHint("Skips setup and opens WakeLock")
            }
            .accessibilityElement(children: .contain)
            Spacer(minLength: 120)
            Text("Wake up.\nNot your partner.")
                .font(.system(size: displaySize, weight: .light))
                .foregroundStyle(Color.textPrimary)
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
                .font(.caption)
                .foregroundStyle(Color.textTertiary)
                .padding(.top, 10)
            Spacer(minLength: 120)
        }
    }

    private var how: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(text: "How it works").padding(.top, 24)
            VStack(spacing: 0) {
                howStep("01", "Silent pulses on your wrist",
                        "At wake time your Watch taps you every \(engine.settings.intervalSeconds) s. No sound, so your partner sleeps on.")
                howStep("02", "The pulses keep coming",
                        "Stopping one on the Watch only stops that pulse. The next one comes anyway, for up to \(engine.settings.durationMinutes) min.")
                howStep("03", "I'M UP on your iPhone",
                        "Your iPhone stays outside the bedroom. Walking to it and sliding to wake ends the morning.")
            }
            .padding(.top, 16)
        }
    }

    private func howStep(_ number: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(number)
                .font(.footnote.monospacedDigit().weight(.semibold))
                .foregroundStyle(Color.ember)
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.headline).foregroundStyle(Color.textPrimary)
                Text(body).font(.subheadline).foregroundStyle(Color.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 20)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.lineHairline).frame(height: 1) }
        .accessibilityElement(children: .combine)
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
            if engine.authorization == .denied {
                Text("Alarms are off for WakeLock. Turn them on in Settings › Apps › WakeLock, or continue and do it later.")
                    .font(.footnote)
                    .foregroundStyle(Color.statusWarning)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 24)
            }
        }
    }

    private var notifications: some View {
        VStack(alignment: .leading, spacing: 0) {
            intro(glyph: "bell.badge", title: "Quiet heads-ups",
                  message: "Silent notifications tell you when something could stop tomorrow's alarm: a missing permission or an incomplete schedule.")
            Text("No sounds. No marketing.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .padding(.top, 16)
        }
    }

    private var watch: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(text: "Set up your Watch").padding(.top, 24)
            Text("Four settings make the pulses reliable and keep them silent. Tick each one once you've checked it.")
                .font(.body)
                .foregroundStyle(Color.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 8)
            WatchChecklist().padding(.top, 16)
        }
    }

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
            Text("WakeLock never claims you can't stop it. If you need to, Emergency disarm is in Settings.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 40)
        }
    }

    private func placeNode(icon: String, title: String, detail: String, highlighted: Bool = false) -> some View {
        VStack(spacing: 6) {
            GlyphCircle(icon: icon, tint: highlighted ? .ember : .textPrimary, filled: highlighted)
            Text(title).font(.subheadline.weight(.medium)).foregroundStyle(Color.textPrimary)
            Text(detail).font(.caption).foregroundStyle(Color.textTertiary).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var placeLink: some View {
        Image(systemName: "chevron.right")
            .font(.footnote)
            .foregroundStyle(Color.textQuaternary)
            .frame(height: 56)
    }

    private var firstAlarm: some View {
        VStack(alignment: .leading, spacing: 0) {
            ScreenTitle(text: "Set your first alarm").padding(.top, 24)
            DatePicker("Wake time", selection: $firstTime, displayedComponents: .hourAndMinute)
                .datePickerStyle(.wheel)
                .labelsHidden()
                .frame(maxWidth: .infinity)
                .padding(.top, 16)
            Eyebrow(text: "Repeat").padding(.top, 24)
            FlowLayout(spacing: 8) {
                ForEach([ScheduleEditorView.RepeatMode.once, .daily, .weekdays, .weekends]) { m in
                    Button { firstMode = m } label: {
                        SegmentChip(title: m.rawValue, selected: firstMode == m)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(firstMode == m ? .isSelected : [])
                }
            }
            .padding(.top, 12)
            Text(firstAlarmNote)
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, 20)
        }
    }

    private var firstAlarmNote: String {
        let s = engine.settings
        var note = "Pulses every \(s.intervalSeconds) s for up to \(s.durationMinutes) min. You can change this later."
        if !engine.schedules.isEmpty {
            note += " You already have \(engine.schedules.count == 1 ? "1 alarm" : "\(engine.schedules.count) alarms"); this adds another."
        }
        return note
    }

    private var test: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let active = engine.activeOccurrence(now: now)
            let testOcc = (active?.isTest ?? false) ? active : nil
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 4) {
                    Eyebrow(text: "15-second test")
                    if let t = testOcc {
                        let p = engine.pulseInfo(for: t, now: now)
                        let left = now < t.start ? t.start.timeIntervalSince(now) : t.end.timeIntervalSince(now)
                        HeroText(text: String(format: "0:%02d", max(0, min(59, Int(left.rounded(.up))))))
                        Text(p.index > 0 ? "Pulse \(p.index) of \(p.total) · every \(p.interval) s" : "First pulse in \(p.nextIn) s")
                            .font(.subheadline)
                            .foregroundStyle(Color.textSecondary)
                    } else {
                        HeroText(text: "0:15", dimmed: true)
                        Text(testStarted ? "The test didn't start. Check Alarms permission, then try again." : "A few pulses, 5 s apart, starting 15 s after you tap Start.")
                            .font(.subheadline)
                            .foregroundStyle(testStarted ? Color.statusWarning : Color.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(.top, 40)
                CombView(style: testComb(testOcc, now: now))
                    .padding(.top, 40)
                Text("Feel it on your wrist? End it the way you will each morning.")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 10)
            }
        }
    }

    private func testComb(_ occ: ArmedOccurrence?, now: Date) -> CombView.Style {
        guard let occ else { return .off }
        if now < occ.start { return .armed }
        return .ringing(engine.pulseInfo(for: occ, now: now).fraction)
    }

    private var done: some View {
        let now = Date()
        let next = engine.nextOccurrence(now: now)
        return VStack(alignment: .leading, spacing: 0) {
            intro(glyph: "checkmark", tint: .statusArmed, filled: true,
                  title: testPassed ? "It works." : "You're set.",
                  message: testPassed
                    ? "Your Watch pulsed and you ended it on your iPhone."
                    : "You can run a quick test any time from Settings.")
            VStack(spacing: 0) {
                CheckRow(status: engine.authorization == .authorized ? .ok : .warn,
                         title: "Alarms", subtitle: "iOS Alarms permission",
                         value: WakeText.alarmsPermission(engine.authorization))
                CheckRow(status: engine.notificationsAllowed ? .ok : .pending,
                         title: "Notifications", subtitle: "Silent heads-ups",
                         value: WakeText.notifications(engine.notificationStatus))
                if let next {
                    let h = engine.health(next, now: now)
                    CheckRow(status: h.isComplete ? .ok : .pending, title: "Next alarm",
                             subtitle: h.isComplete ? "Locked in" : "Arming",
                             value: WakeText.dayTime(next.start))
                } else {
                    CheckRow(status: .pending, title: "Next alarm", subtitle: "Add one from Home", value: nil)
                }
            }
            .padding(.top, 24)
        }
    }

    // MARK: Footer

    @ViewBuilder
    private var footer: some View {
        switch page {
        case .welcome:
            Button("Get started") { next() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        case .how, .iphone:
            Button("Continue") { next() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        case .alarms:
            VStack(spacing: 8) {
                if engine.authorization == .notDetermined {
                    Text("Next, iOS will ask you to confirm.")
                        .font(.footnote)
                        .foregroundStyle(Color.textTertiary)
                }
                Button("Continue") {
                    if engine.authorization == .notDetermined {
                        busy = true
                        Task {
                            await engine.requestAlarmsPermission()
                            busy = false
                            next()
                        }
                    } else {
                        next()
                    }
                }
                .buttonStyle(WLButtonStyle(kind: .primary))
                .disabled(busy)
            }
        case .notifications:
            VStack(spacing: 8) {
                if engine.notificationStatus == .notDetermined {
                    Button("Allow notifications") {
                        busy = true
                        Task {
                            await engine.requestNotificationPermission()
                            busy = false
                            next()
                        }
                    }
                    .buttonStyle(WLButtonStyle(kind: .primary))
                    .disabled(busy)
                    Button("Not now") { next() }
                        .buttonStyle(WLButtonStyle(kind: .outline))
                } else {
                    Button("Continue") { next() }
                        .buttonStyle(WLButtonStyle(kind: .primary))
                }
            }
        case .watch:
            VStack(spacing: 8) {
                Text("WakeLock can't see your Watch. Keep it charged, worn and connected to this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(Color.textTertiary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Button("Continue") { next() }
                    .buttonStyle(WLButtonStyle(kind: .primary))
            }
        case .firstAlarm:
            VStack(spacing: 8) {
                Button("Set alarm") { saveFirstAlarm() }
                    .buttonStyle(WLButtonStyle(kind: .primary))
                Button("Not now") { next() }
                    .buttonStyle(WLButtonStyle(kind: .outline))
            }
        case .test:
            testFooter
        case .done:
            Button("Done") { finish() }
                .buttonStyle(WLButtonStyle(kind: .primary))
        }
    }

    private var testFooter: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let active = engine.activeOccurrence(now: context.date)
            let running = active?.isTest ?? false
            VStack(spacing: 12) {
                if running {
                    SlideToWake(mode: .ringing("Slide to end the alarm")) { endTest() }
                        .disabled(ending)
                    ImUpTextButton(enabled: !ending) { endTest() }
                } else {
                    Button("Start test") { startTest() }
                        .buttonStyle(WLButtonStyle(kind: .primary))
                        .disabled(busy)
                    Button("Skip test") { next() }
                        .buttonStyle(WLButtonStyle(kind: .outline))
                }
            }
        }
    }

    // MARK: Actions

    private func saveFirstAlarm() {
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: firstTime)
        let days: Set<Weekday>
        switch firstMode {
        case .once: days = []
        case .daily: days = Weekday.everyDay
        case .weekdays: days = Weekday.weekdays
        case .weekends: days = Weekday.weekend
        case .custom: days = Weekday.weekdays
        }
        engine.upsert(WakeSchedule(hour: c.hour ?? 6, minute: c.minute ?? 30, days: days))
        next()
    }

    private func startTest() {
        busy = true
        Task {
            await engine.runQuickTest()
            testStarted = true
            busy = false
        }
    }

    private func endTest() {
        guard !ending else { return }
        ending = true
        Task {
            let ok = await engine.imUp()
            ending = false
            if ok {
                testPassed = true
                go(.done)
            }
        }
    }
}
