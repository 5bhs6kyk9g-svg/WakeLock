import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var editing: WakeSchedule?
    @State private var creating = false
    @State private var showSettings = false
    @State private var confirmEarly = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(spacing: 20) {
                            HeroCard(now: context.date, onAdd: { creating = true }, onSettings: { showSettings = true })
                            ForEach(engine.warnings(now: context.date)) { WarningCard(warning: $0) }
                            // Commitments are independent: a Mac session and an iPhone wake-up
                            // can both be active, each with its own way to end it.
                            let desk = engine.activeDesk
                            let phone = engine.activeOccurrence(now: context.date, matching: { !$0.deskLock })
                            if desk != nil { DeskEndPanel(now: context.date) }
                            if desk == nil || phone != nil { imUpButton(now: context.date) }
                            bedtimeCard(now: context.date)
                            consistencyStrip
                        }
                    }
                    alarmsSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .task { await engine.deskPollLoop() }
            .navigationTitle("WakeLock")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showSettings = true } label: { Image(systemName: "gearshape") }
                        .accessibilityLabel("Settings")
                }
            }
            .sheet(item: $editing) { ScheduleEditorView(schedule: $0, isNew: false) }
            .sheet(isPresented: $creating) { ScheduleEditorView(schedule: .newDefault(), isNew: true) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .overlay(alignment: .bottom) { BannerView() }
            .alert("Pair with \(engine.pendingPairing?.macName ?? "this Mac")?",
                   isPresented: Binding(get: { engine.pendingPairing != nil }, set: { if !$0 { engine.pendingPairing = nil } })) {
                Button("Pair") { engine.confirmPendingPairing() }
                Button("Cancel", role: .cancel) { engine.pendingPairing = nil }
            } message: {
                Text("Its codes will be able to end your Desk Lock sessions. Only pair your own Mac.")
            }
        }
    }

    // MARK: I'M UP

    @ViewBuilder
    private func imUpButton(now: Date) -> some View {
        let active = engine.activeOccurrence(now: now, matching: { !$0.deskLock })
        let untrackedRinging = engine.isRinging && engine.systemAlarms.contains { $0.isAlerting && !engine.ledger.allIDs.contains($0.id) }
        let enabled = active != nil || untrackedRinging
        // Ending a sequence that hasn't started always asks first (even while another commitment
        // rings), so I'M UP can't silently pre-end a wake-up.
        let early = active.map { now < $0.start } ?? false
        Button {
            if early { confirmEarly = true } else { Task { await engine.imUp() } }
        } label: {
            VStack(spacing: 4) {
                Text(active?.kind == .work ? "I'M HERE" : "I'M UP")
                    .font(.system(size: 34, weight: .heavy, design: .rounded))
                    .tracking(1)
                Text(engine.isRinging && active == nil ? "End the ringing alarms" : imUpCaption(active: active, early: early))
                    .font(.footnote.weight(.medium))
                    .opacity(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 108)
            .foregroundStyle(enabled ? Color.white : Color.secondary)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(enabled ? AnyShapeStyle(Color.green.gradient) : AnyShapeStyle(Color(.tertiarySystemFill)))
            )
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .sensoryFeedback(.success, trigger: engine.banner)
        .accessibilityHint("Ends this morning's alarm sequence")
        .confirmationDialog("End the \(active.map { $0.start.formatted(date: .omitted, time: .shortened) } ?? "") alarm before it starts?",
                            isPresented: $confirmEarly, titleVisibility: .visible) {
            Button("End it, I'm already up") { Task { await engine.imUp() } }
        }
    }

    private func imUpCaption(active: ArmedOccurrence?, early: Bool) -> String {
        guard let active else { return "Available from an hour before your alarm" }
        if active.isTest { return "End the quick test" }
        return early ? "Already awake? End it before it starts" : "End this morning's alarm"
    }

    // MARK: Bedtime and consistency

    @ViewBuilder
    private func bedtimeCard(now: Date) -> some View {
        if let b = engine.checkInTarget(now: now), !engine.hasCheckedIn(b), now < b.bedtime.addingTimeInterval(BedtimeVerifier.resolveAfter) {
            Button { engine.checkInForBed() } label: {
                HStack {
                    Image(systemName: "moon.zzz.fill").font(.title2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("I'm in bed").font(.headline)
                        Text("Bedtime \(b.bedtime.formatted(date: .omitted, time: .shortened)) · wake \(b.wake.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).opacity(0.8)
                    }
                    Spacer()
                }
                .padding(18)
                .foregroundStyle(.white)
                .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.indigo.gradient))
            }
            .buttonStyle(PressableStyle())
        }
    }

    private var consistencyStrip: some View {
        let cal = Calendar.autoupdatingCurrent
        let c = cal.dateComponents([.year, .month], from: Date())
        let today = DayStamp(Date(), calendar: cal)
        let st = Adherence.stats(engine.attendance, category: nil, year: c.year!, month: c.month!, today: today, calendar: cal)
        let last7 = (0..<7).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: Date()) }.map { DayStamp($0, calendar: cal) }
        let sums = Adherence.summaries(engine.attendance, days: last7, today: today, calendar: cal)
        return NavigationLink { AdherenceView() } label: {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(st.currentStreak)").font(.system(.title, design: .rounded).weight(.semibold)).monospacedDigit()
                    Text("day streak").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                HStack(spacing: 6) {
                    ForEach(sums) { d in
                        Circle().fill(d.overall.color)
                            .overlay(Circle().stroke(Color.secondary.opacity(d.overall == .unscheduled ? 0.3 : 0)))
                            .frame(width: 9, height: 9)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(st.monthRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–").font(.system(.title3, design: .rounded).weight(.semibold))
                    Text("this month").font(.caption).foregroundStyle(.secondary)
                }
            }
            .padding(18)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Consistency: \(st.currentStreak) day streak")
    }

    // MARK: Alarms

    private var alarmsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Alarms").font(.title3.weight(.semibold))
                Spacer()
                Button { creating = true } label: {
                    Image(systemName: "plus").font(.body.weight(.semibold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(.secondarySystemGroupedBackground)))
                }
                .accessibilityLabel("Add alarm")
            }
            .padding(.top, 8)

            if engine.schedules.isEmpty {
                Text("No alarms yet. Add one for each wake time, for example weekdays and weekends.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }
            ForEach(engine.schedules) { s in
                ScheduleRow(schedule: s) { editing = s }
            }
        }
    }
}

// MARK: - Hero

private struct HeroCard: View {
    @EnvironmentObject private var engine: AlarmEngine
    let now: Date
    let onAdd: () -> Void
    let onSettings: () -> Void

    var body: some View {
        let status = engine.status(now: now)
        let next = engine.nextOccurrence(now: now)
        VStack(spacing: 14) {
            StatusPill(status: status)

            switch status {
            case .noAlarms:
                VStack(spacing: 10) {
                    Image(systemName: "alarm")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("No alarm set").font(.title2.weight(.semibold))
                    Button("Add Alarm", action: onAdd).buttonStyle(.borderedProminent).tint(.orange)
                }
                .padding(.vertical, 12)
            case .ringing:
                if let desk = engine.activeOccurrence(now: now), desk.deskLock {
                    Text("Get to your desk").font(.system(size: 44, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                    Text("\(desk.label.isEmpty ? "Desk Lock" : desk.label) · ringing for \(elapsed(since: desk.start))")
                        .foregroundStyle(.secondary).monospacedDigit()
                } else {
                    Text("Wake up").font(.system(size: 56, weight: .bold, design: .rounded))
                    Text("Press I'M UP below to end it.").foregroundStyle(.secondary)
                }
            default:
                if let next {
                    nextAlarm(next)
                } else {
                    Text("Nothing upcoming").font(.title2.weight(.semibold))
                }
            }

            if case .needsPermission = status {
                Button(engine.authorization == .notDetermined ? "Allow Alarms" : "Open Settings") {
                    if engine.authorization == .notDetermined {
                        Task { await engine.reconcile(reason: "permission button") }
                    } else if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                }
                .buttonStyle(.borderedProminent).tint(.orange)
            }
            if case .paused = status {
                Button("Resume Arming") { Task { await engine.resumeArming() } }
                    .buttonStyle(.borderedProminent).tint(.orange)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 28)
        .padding(.horizontal, 20)
        .background(RoundedRectangle(cornerRadius: 32, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
    }

    @ViewBuilder
    private func nextAlarm(_ next: Occurrence) -> some View {
        let h = engine.health(next, now: now)
        VStack(spacing: 6) {
            if next.deskLock {
                Label("Desk Lock · \(engine.sessionLabel(next))", systemImage: "desktopcomputer")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            }
            ClockText(date: next.start, size: 84, weight: .thin)
            Text(dayLine(next.start))
                .font(.headline)
                .foregroundStyle(.secondary)
            Text(countdown(to: next.start))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
        }
        HStack(spacing: 8) {
            Label("\(engine.settings.intervalSeconds) s · \(engine.settings.durationMinutes) min", systemImage: "waveform.path")
            Text("·").foregroundStyle(.tertiary)
            if case .arming(let p) = engine.status(now: now) {
                Text("Arming \(p.done)/\(p.total)")
            } else if h.isComplete {
                Label("\(h.present) silent alarms verified", systemImage: "checkmark.seal.fill").foregroundStyle(.green)
            } else {
                Label("\(h.present)/\(h.expected) armed", systemImage: "exclamationmark.triangle.fill").foregroundStyle(.red)
            }
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.secondary)
        .labelStyle(CompactLabelStyle())
        if case .arming(let p) = engine.status(now: now) {
            ProgressView(value: Double(p.done), total: Double(max(p.total, 1))).tint(.orange)
        }
    }

    private func dayLine(_ d: Date) -> String {
        let cal = Calendar.autoupdatingCurrent
        let day = d.formatted(.dateTime.weekday(.wide).day().month(.wide))
        if cal.isDateInToday(d) { return "Today · \(day)" }
        if cal.isDateInTomorrow(d) { return "Tomorrow · \(day)" }
        return day
    }

    private func elapsed(since d: Date) -> String {
        let s = max(0, Int(now.timeIntervalSince(d)))
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    private func countdown(to d: Date) -> String {
        let s = max(0, Int(d.timeIntervalSince(now)))
        let days = s / 86_400, h = (s % 86_400) / 3600, m = (s % 3600) / 60, sec = s % 60
        if days > 0 { return "in \(days) d \(h) h" }
        if h > 0 { return "in \(h) h \(m) min" }
        return String(format: "in %d min %02d s", m, sec)
    }
}

private struct StatusPill: View {
    let status: HomeStatus

    var body: some View {
        let (text, icon, color) = info
        Label(text, systemImage: icon)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 14).padding(.vertical, 7)
            .background(Capsule().fill(color.opacity(0.14)))
            .accessibilityLabel("Status: \(text)")
    }

    private var info: (String, String, Color) {
        switch status {
        case .noAlarms: return ("Disarmed", "moon.zzz.fill", .secondary)
        case .needsPermission: return ("Alarms not allowed", "exclamationmark.octagon.fill", .red)
        case .paused: return ("Paused", "pause.circle.fill", .secondary)
        case .arming: return ("Arming…", "hourglass", .orange)
        case .ringing: return ("Ringing", "alarm.waves.left.and.right.fill", .orange)
        case .armed: return ("Armed", "lock.fill", .green)
        case .incomplete: return ("Incomplete", "exclamationmark.triangle.fill", .red)
        case .notArmed: return ("Not armed", "exclamationmark.octagon.fill", .red)
        }
    }
}

private struct WarningCard: View {
    let warning: EngineWarning

    var body: some View {
        let color: Color = warning.severity == .critical ? .red : .orange
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: warning.severity == .critical ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(color)
                .font(.title3)
            VStack(alignment: .leading, spacing: 3) {
                Text(warning.title).font(.subheadline.weight(.semibold))
                Text(warning.detail).font(.footnote).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(color.opacity(0.12)))
    }
}

private struct ScheduleRow: View {
    @EnvironmentObject private var engine: AlarmEngine
    let schedule: WakeSchedule
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: onEdit) {
                VStack(alignment: .leading, spacing: 2) {
                    ClockText(date: schedule.timeDate, size: 44, weight: .light)
                    HStack(spacing: 8) {
                        Label(schedule.kind == .work ? "Work Lock" : "Wake", systemImage: schedule.kind == .work ? "briefcase.fill" : "sun.max.fill")
                        Label(schedule.isDesk ? "Mac" : "iPhone", systemImage: schedule.isDesk ? "desktopcomputer" : "iphone")
                        if schedule.alarmMode == .audible { Label("Sound", systemImage: "speaker.wave.2.fill") }
                        if schedule.alarmMode == .escalate { Label("Sound after \(schedule.escalateAfterMinutes)m", systemImage: "speaker.wave.1.fill") }
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(schedule.isDesk ? .orange : .secondary)
                    .labelStyle(.titleAndIcon)
                    if let bed = schedule.bedtime {
                        Text("Bed \(WakeSchedule.referenceDate(hour: bed.hour, minute: bed.minute).formatted(date: .omitted, time: .shortened)) · \(SleepPlan.describe(minutes: SleepPlan.durationMinutes(bedtime: bed, wake: schedule.time)))")
                            .font(.caption).foregroundStyle(.indigo)
                    }
                    Text(subtitle)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Toggle("Enabled", isOn: Binding(get: { schedule.isEnabled },
                                            set: { engine.setEnabled(schedule.id, $0) }))
                .labelsHidden()
                .tint(.green)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color(.secondarySystemGroupedBackground)))
        .opacity(schedule.isEnabled ? 1 : 0.55)
        .accessibilityElement(children: .combine)
    }

    private var subtitle: String {
        var parts = [schedule.isOneOff ? oneOffText : schedule.repeatDescription]
        if !schedule.label.isEmpty { parts.insert(schedule.label, at: 0) }
        return parts.joined(separator: " · ")
    }

    private var oneOffText: String {
        guard let d = schedule.oneOffDay,
              let date = Calendar.autoupdatingCurrent.date(from: DateComponents(year: d.year, month: d.month, day: d.day))
        else { return "Once" }
        let cal = Calendar.autoupdatingCurrent
        if cal.isDateInToday(date) { return "Once, today" }
        if cal.isDateInTomorrow(date) { return "Once, tomorrow" }
        return "Once, \(date.formatted(.dateTime.weekday(.abbreviated).day().month()))"
    }
}

struct BannerView: View {
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        if let text = engine.banner {
            Text(text)
                .font(.subheadline.weight(.medium))
                .multilineTextAlignment(.center)
                .padding(.horizontal, 18).padding(.vertical, 12)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, 12).padding(.horizontal, 20)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: text) {
                    try? await Task.sleep(for: .seconds(5))
                    withAnimation { engine.banner = nil }
                }
                .onTapGesture { withAnimation { engine.banner = nil } }
        }
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

private struct CompactLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 4) { configuration.icon; configuration.title }
    }
}

extension WakeSchedule {
    static func newDefault() -> WakeSchedule {
        WakeSchedule(hour: 6, minute: 30, days: Weekday.weekdays)
    }

    var timeDate: Date { Self.referenceDate(hour: hour, minute: minute) }

    /// hour:minute on a fixed day with no daylight-saving transition, for display and pickers
    /// (using "today" could shift a time that doesn't exist today, e.g. 02:30 on spring-forward day).
    static func referenceDate(hour: Int, minute: Int) -> Date {
        Calendar.autoupdatingCurrent.date(from: DateComponents(year: 2001, month: 1, day: 15, hour: hour, minute: minute)) ?? Date()
    }
}

/// Clock-app style time: large digits, smaller AM/PM (only in 12-hour locales).
struct ClockText: View {
    let date: Date
    let size: CGFloat
    let weight: Font.Weight

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: size * 0.06) {
            Text(digits)
                .font(.system(size: size, weight: weight, design: .rounded))
                .monospacedDigit()
            if Self.uses12Hour {
                Text(Calendar.autoupdatingCurrent.component(.hour, from: date) < 12
                     ? Self.formatter.amSymbol : Self.formatter.pmSymbol)
                    .font(.system(size: size * 0.36, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.6)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(date.formatted(date: .omitted, time: .shortened))
    }

    /// The locale's short time without its AM/PM marker, e.g. "6:30" or "18:30".
    private var digits: String {
        var t = date.formatted(date: .omitted, time: .shortened)
        for symbol in [Self.formatter.amSymbol, Self.formatter.pmSymbol] where !(symbol ?? "").isEmpty {
            t = t.replacingOccurrences(of: symbol!, with: "")
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{202F}\u{00A0}")))
    }

    private static let formatter = DateFormatter()
    private static var uses12Hour: Bool {
        (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
    }
}
