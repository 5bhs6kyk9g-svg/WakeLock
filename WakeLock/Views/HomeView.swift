import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var editing: WakeSchedule?
    @State private var creating = false
    @State private var showSettings = false
    @State private var confirmEarly = false
    @State private var showPermissions = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    header
                    TimelineView(.periodic(from: .now, by: 1)) { context in
                        VStack(spacing: 14) {
                            HeroCard(now: context.date, onAdd: { creating = true }, onSettings: { showSettings = true })
                            ForEach(engine.warnings(now: context.date)) { WarningCard(warning: $0) }
                            // Commitments are independent: a Mac session and an iPhone wake-up
                            // can both be active, each with its own way to end it.
                            let desk = engine.activeDesk
                            let phone = engine.activeOccurrence(now: context.date, matching: { !$0.deskLock })
                            if desk != nil { DeskEndPanel(now: context.date) }
                            if (desk == nil || phone != nil) && imUpVisible(now: context.date) { imUpButton(now: context.date) }
                            consistencyCard
                            linksCard(now: context.date)
                        }
                    }
                    alarmsSection
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 40)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .background(WL.bg.ignoresSafeArea())
            .task { await engine.deskPollLoop() }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(item: $editing) { ScheduleEditorView(schedule: $0, isNew: false) }
            .sheet(isPresented: $creating) { ScheduleEditorView(schedule: .newDefault(), isNew: true) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showPermissions) { PermissionsView().presentationDetents([.large]) }
            .task {
                try? await Task.sleep(for: .seconds(1))
                if !engine.isRinging, await PermissionsView.shouldAutoShow(engine: engine) { showPermissions = true }
            }
            .overlay(alignment: .bottom) { BannerView() }
            .overlay(alignment: .top) { UpdatingPill() }
            .alert("Pair with \(engine.pendingPairing?.macName ?? "this Mac")?",
                   isPresented: Binding(get: { engine.pendingPairing != nil }, set: { if !$0 { engine.pendingPairing = nil } })) {
                Button("Pair") { engine.confirmPendingPairing() }
                Button("Cancel", role: .cancel) { engine.pendingPairing = nil }
            } message: {
                Text("Its codes will be able to end your Desk Lock sessions. Only pair your own Mac.")
            }
        }
    }

    // MARK: Header (v1.3 Obsidian)

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center) {
                Text("WAKELOCK").font(.system(size: 12, weight: .semibold)).tracking(3).foregroundStyle(WL.ink3)
                Spacer()
                circleButton("plus", label: "Add alarm") { creating = true }
                circleButton("gearshape", label: "Settings") { showSettings = true }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(Date().formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                    .font(.system(size: 12, weight: .medium)).tracking(1.6).foregroundStyle(WL.ink2)
                Text(Self.greeting(Date())).font(WL.serif(34, .regular)).foregroundStyle(WL.ink)
            }
            QuoteBlock(quote: Stoic.today(engine.isRinging ? .morning : .any))
        }
        .padding(.top, 8).padding(.bottom, 6)
    }

    static func greeting(_ d: Date) -> String {
        switch Calendar.autoupdatingCurrent.component(.hour, from: d) {
        case 4..<12: return "Good morning."
        case 12..<17: return "Good afternoon."
        case 17..<21: return "Good evening."
        default: return "Rest well."
        }
    }

    private func circleButton(_ icon: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 16, weight: .regular)).foregroundStyle(WL.ink)
                .frame(width: 40, height: 40)
                .background(Circle().fill(WL.surface))
                .overlay(Circle().strokeBorder(WL.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    // MARK: I'M UP

    /// Shown only when it can do something: a sequence is ringing, running or within the hour.
    private func imUpVisible(now: Date) -> Bool {
        engine.activeOccurrence(now: now, matching: { !$0.deskLock }) != nil
            || (engine.isRinging && engine.systemAlarms.contains { $0.isAlerting && !engine.ledger.allIDs.contains($0.id) })
    }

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
                    .font(WL.serif(32, .semibold))
                    .tracking(2)
                Text(engine.isRinging && active == nil ? "End the ringing alarms" : imUpCaption(active: active, early: early))
                    .font(.footnote.weight(.medium))
                    .opacity(0.85)
            }
            .frame(maxWidth: .infinity, minHeight: 108)
            .foregroundStyle(enabled ? Color.black : WL.ink3)
            .background(
                RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(enabled ? AnyShapeStyle(LinearGradient(colors: [WL.accentHi, WL.accent], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(WL.surface2))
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
        if engine.isRinging, active?.kind != .work {
            VStack(spacing: 2) {
                Text("No snooze").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                Text("Counts toward your wake streak").font(.caption2).foregroundStyle(.tertiary)
            }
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
                    Image(systemName: "moon.zzz.fill").font(.title2).foregroundStyle(WL.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("I'm in bed").font(.headline)
                        Text("Bedtime \(b.bedtime.formatted(date: .omitted, time: .shortened)) · wake \(b.wake.formatted(date: .omitted, time: .shortened))")
                            .font(.caption).opacity(0.8)
                    }
                    Spacer()
                }
                .padding(18)
                .foregroundStyle(WL.ink)
                .background(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).fill(WL.surface2))
                .overlay(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).strokeBorder(WL.accent.opacity(0.35), lineWidth: 1))
            }
            .buttonStyle(PressableStyle())
        }
    }

    private var consistencyCard: some View {
        let cal = Calendar.autoupdatingCurrent
        let c = cal.dateComponents([.year, .month], from: Date())
        let today = DayStamp(Date(), calendar: cal)
        let st = Adherence.stats(engine.attendance, category: nil, year: c.year!, month: c.month!, today: today, calendar: cal)
        let recent = (0..<14).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: Date()) }.map { DayStamp($0, calendar: cal) }
        let sums = Adherence.summaries(engine.attendance, days: recent, today: today, calendar: cal)
        return NavigationLink { AdherenceView() } label: {
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    Eyebrow(text: "Consistency")
                    HStack(alignment: .top) {
                        bigStat("\(st.currentStreak)", "day streak")
                        bigStat(st.monthRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–", "this month")
                    }
                    HStack(spacing: 0) {
                        ForEach(sums) { d in DayDot(status: d.overall, size: 12).frame(maxWidth: .infinity) }
                    }
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Consistency: \(st.currentStreak) day streak")
    }

    private func bigStat(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.system(size: 40, weight: .ultraLight)).monospacedDigit().foregroundStyle(WL.ink)
            Text(label).font(.footnote).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Bedtime and month rows (02A).
    @ViewBuilder
    private func linksCard(now: Date) -> some View {
        let cal = Calendar.autoupdatingCurrent
        let c = cal.dateComponents([.year, .month], from: now)
        let today = DayStamp(now, calendar: cal)
        let st = Adherence.stats(engine.attendance, category: nil, year: c.year!, month: c.month!, today: today, calendar: cal)
        let bed = engine.nextBedtime(now: now)
        let bedSchedule = bed.flatMap { b in engine.schedules.first { $0.id == b.scheduleID } }
        Card(padding: 0) {
            VStack(spacing: 0) {
                if let bed {
                    Button { editing = bedSchedule } label: {
                        linkRow(icon: "moon.fill", title: "Bedtime", value: bed.bedtime.formatted(date: .omitted, time: .shortened))
                    }
                    .buttonStyle(.plain)
                    Divider().padding(.leading, 18)
                }
                NavigationLink { AdherenceView() } label: {
                    let counted = st.successDays + st.missedDays + st.overriddenDays
                    linkRow(icon: "calendar", title: now.formatted(.dateTime.month(.wide)),
                            value: counted == 0 ? "No days yet" : "\(st.successDays) of \(counted)")
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func linkRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon).foregroundStyle(WL.accent).frame(width: 22)
            Text(title).font(.body.weight(.medium))
            Spacer()
            Text(value).foregroundStyle(.secondary).monospacedDigit()
            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
        .contentShape(Rectangle())
    }

    // MARK: Alarms

    private var alarmsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Eyebrow(text: "Alarms", color: WL.ink2)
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
        VStack(alignment: .leading, spacing: 12) {
            switch status {
            case .noAlarms:
                VStack(spacing: 10) {
                    Image(systemName: "alarm")
                        .font(.system(size: 44, weight: .light))
                        .foregroundStyle(.secondary)
                    Text("No alarm set").font(.title2.weight(.semibold))
                    Button("Add Alarm", action: onAdd).buttonStyle(.borderedProminent).tint(WL.accent).foregroundStyle(.black)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
            case .ringing:
                ringing
            default:
                if let next {
                    nextAlarm(next, status: status)
                } else {
                    StatusPill(status: status)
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
                .buttonStyle(.borderedProminent).tint(WL.accent).foregroundStyle(.black)
            }
            if case .paused = status {
                Button("Resume Arming") { Task { await engine.resumeArming() } }
                    .buttonStyle(.borderedProminent).tint(WL.accent).foregroundStyle(.black)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(20)
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(WL.surface))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(WL.hairline, lineWidth: 1))
    }

    /// 02A-R1 / 02A-R2: what's ringing, for how long, and how it sounds.
    @ViewBuilder
    private var ringing: some View {
        let occ = engine.activeOccurrence(now: now)
        let desk = occ?.deskLock == true
        let work = occ?.kind == .work
        HStack {
            Label(work ? "Work Lock · ringing" : "Wake · ringing", systemImage: desk ? "laptopcomputer" : "sun.max.fill")
                .font(.footnote.weight(.semibold)).foregroundStyle(WL.accent)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Capsule().fill(WL.accent.opacity(0.16)))
            Spacer()
            Text(occ.map { $0.isTest ? "Test" : (work ? ($0.label.isEmpty ? "Work Lock" : $0.label) : ($0.deskLock ? "Mac" : "iPhone")) } ?? "")
                .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
        }
        Text(desk || work ? "Get to your desk." : "Rise.").font(WL.serif(34, .medium)).foregroundStyle(WL.ink)
        HStack(alignment: .lastTextBaseline, spacing: 10) {
            Text(occ.map { elapsed(since: $0.start) } ?? "–")
                .font(.system(size: 84, weight: .ultraLight)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text("elapsed").font(.title3).foregroundStyle(.secondary)
        }
        if let occ {
            Label(soundLine(occ), systemImage: occ.profile.mode == .silent ? "speaker.slash.fill" : "speaker.wave.2.fill")
                .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func soundLine(_ occ: ArmedOccurrence) -> String {
        let p = occ.profile
        switch p.mode {
        case .silent: return "Silent · vibration only"
        case .audible: return "Audible · \(occ.start.formatted(date: .omitted, time: .shortened))"
        case .escalate:
            guard p.escalateAfterMinutes > 0 else { return "Escalation" }
            let at = occ.start.addingTimeInterval(TimeInterval(p.escalateAfterMinutes * 60))
            return now < at ? "Silent · sound starts in \(elapsed(since: now, to: at))" : "Escalated · sound on"
        }
    }

    @ViewBuilder
    private func nextAlarm(_ next: Occurrence, status: HomeStatus) -> some View {
        let h = engine.health(next, now: now)
        let isWork = next.profile.kind == .work
        HStack(spacing: 8) {
            Eyebrow(text: "Next", color: WL.accent)
            Spacer()
            if case .armed = status {
                chip(text: "Armed", icon: nil, dot: WL.success)
            } else {
                StatusPill(status: status)
            }
            chip(text: next.deskLock ? "Mac" : "iPhone", icon: next.deskLock ? "laptopcomputer" : "iphone", dot: nil)
        }
        ClockText(date: next.start, size: 84, weight: .ultraLight)
            .padding(.vertical, -4)
        VStack(alignment: .leading, spacing: 4) {
            // The commitment's own name when it has one ("GET UP NOW"), else its type.
            let name = engine.sessionLabel(next)
            Text(["Desk Lock", "Wake up"].contains(name) ? (isWork ? "Work Lock" : "Wake") : name)
                .font(WL.serif(24, .medium)).foregroundStyle(WL.ink)
            Text("\(dayWord(next.start)) · \(countdown(to: next.start))")
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(.secondary)
                .contentTransition(.numericText())
            if case .arming(let p) = engine.status(now: now) {
                ProgressView(value: Double(p.done), total: Double(max(p.total, 1))).tint(WL.accent)
                Text("Arming \(p.done)/\(p.total)").font(.caption).foregroundStyle(.secondary)
            } else if !h.isComplete {
                Label("\(h.present)/\(h.expected) armed", systemImage: "exclamationmark.triangle.fill")
                    .font(.caption.weight(.medium)).foregroundStyle(WL.missed)
            }
        }
        if let following = engine.planned.first(where: { $0.start > next.start && $0.start < next.start.addingTimeInterval(18 * 3600) && $0.key != next.key }) {
            Divider().padding(.top, 2)
            HStack(spacing: 10) {
                Image(systemName: following.profile.kind == .work ? "laptopcomputer" : "sun.max.fill").foregroundStyle(WL.accent)
                Text(following.profile.kind == .work ? engine.sessionLabel(following) : "Wake").font(.body.weight(.medium))
                Spacer()
                Text(following.start.formatted(date: .omitted, time: .shortened)).foregroundStyle(.secondary)
            }
        }
    }

    private func chip(text: String, icon: String?, dot: Color?) -> some View {
        HStack(spacing: 5) {
            if let dot { Circle().fill(dot).frame(width: 7, height: 7) }
            if let icon { Image(systemName: icon) }
            Text(text)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(dot ?? .primary)
        .padding(.horizontal, 11).padding(.vertical, 6)
        .background(Capsule().fill(dot.map { $0.opacity(0.14) } ?? WL.surface2))
    }

    private func dayWord(_ d: Date) -> String {
        let cal = Calendar.autoupdatingCurrent
        if cal.isDateInToday(d) { return "Today" }
        if cal.isDateInTomorrow(d) { return "Tomorrow" }
        return d.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    private func dayLine(_ d: Date) -> String {
        let cal = Calendar.autoupdatingCurrent
        let day = d.formatted(.dateTime.weekday(.wide).day().month(.wide))
        if cal.isDateInToday(d) { return "Today · \(day)" }
        if cal.isDateInTomorrow(d) { return "Tomorrow · \(day)" }
        return day
    }

    private func elapsed(since d: Date, to end: Date? = nil) -> String {
        let s = max(0, Int((end ?? now).timeIntervalSince(d)))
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
            .font(.footnote.weight(.semibold))
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background(Capsule().fill(color.opacity(0.14)))
            .accessibilityLabel("Status: \(text)")
    }

    private var info: (String, String, Color) {
        switch status {
        case .noAlarms: return ("Disarmed", "moon.zzz.fill", WL.ink2)
        case .needsPermission: return ("Alarms not allowed", "exclamationmark.octagon.fill", WL.missed)
        case .paused: return ("Paused", "pause.circle.fill", WL.ink2)
        case .arming: return ("Arming…", "hourglass", WL.accent)
        case .ringing: return ("Ringing", "alarm.waves.left.and.right.fill", WL.accent)
        case .armed: return ("Armed", "lock.fill", WL.success)
        case .incomplete: return ("Incomplete", "exclamationmark.triangle.fill", WL.missed)
        case .notArmed: return ("Not armed", "exclamationmark.octagon.fill", WL.missed)
        }
    }
}

private struct WarningCard: View {
    let warning: EngineWarning

    var body: some View {
        let color: Color = warning.severity == .critical ? WL.missed : WL.accent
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
                    .foregroundStyle(schedule.isDesk ? WL.accent : WL.ink2)
                    .labelStyle(.titleAndIcon)
                    if let bed = schedule.bedtime {
                        Text("Bed \(WakeSchedule.referenceDate(hour: bed.hour, minute: bed.minute).formatted(date: .omitted, time: .shortened)) · \(SleepPlan.describe(minutes: SleepPlan.durationMinutes(bedtime: bed, wake: schedule.time)))")
                            .font(.caption).foregroundStyle(.secondary)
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
                .tint(WL.success)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(WL.surface))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(WL.hairline, lineWidth: 1))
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

/// Shown while alarms are being cancelled or armed, so a slow save never looks like a freeze.
struct UpdatingPill: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var visible = false

    var body: some View {
        // Only after 0.4 s, so quick no-op checks (e.g. on every app open) don't flash it.
        Group { if visible { pill } }
            .task(id: engine.updating) {
                if engine.updating {
                    try? await Task.sleep(for: .milliseconds(400))
                    if engine.updating { withAnimation { visible = true } }
                } else {
                    withAnimation { visible = false }
                }
            }
    }

    private var pill: some View {
        Group {
            HStack(spacing: 8) {
                ProgressView().controlSize(.small)
                if let p = engine.progress, p.total > 0 {
                    Text("Arming alarms \(p.done)/\(p.total)").monospacedDigit()
                } else {
                    Text("Updating alarms…")
                }
            }
            .font(.footnote.weight(.semibold))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(.regularMaterial, in: Capsule())
            .padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
            .accessibilityLabel("Updating alarms")
        }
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
                .font(.system(size: size, weight: weight))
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

// MARK: - Stoic quotes (v1.3)

/// Short passages from Marcus Aurelius, Seneca and Epictetus in public-domain translations:
/// Meditations tr. George Long (1862), Moral Letters tr. Richard M. Gummere (1917–25),
/// Epictetus tr. George Long (1877) / T. W. Higginson (1865).
struct Stoic: Identifiable, Hashable {
    enum Mood { case any, morning }
    let text: String
    let author: String
    let source: String
    var morning = false
    var id: String { text }

    static let all: [Stoic] = [
        Stoic(text: "In the morning when thou risest unwillingly, let this thought be present: I am rising to the work of a human being.",
              author: "Marcus Aurelius", source: "Meditations V.1", morning: true),
        Stoic(text: "When thou art roused from sleep with difficulty, remember that it is according to thy constitution and according to human nature to perform social acts.",
              author: "Marcus Aurelius", source: "Meditations VIII.12", morning: true),
        Stoic(text: "Hold every hour in your grasp.", author: "Seneca", source: "Letters I", morning: true),
        Stoic(text: "While we are postponing, life speeds by.", author: "Seneca", source: "Letters I", morning: true),
        Stoic(text: "Begin at once to live, and count each separate day as a separate life.", author: "Seneca", source: "Letters CI", morning: true),
        Stoic(text: "No longer talk at all about the kind of man that a good man ought to be, but be such.",
              author: "Marcus Aurelius", source: "Meditations X.16"),
        Stoic(text: "The universe is transformation: life is opinion.", author: "Marcus Aurelius", source: "Meditations IV.3"),
        Stoic(text: "If thou art pained by any external thing, it is not this thing that disturbs thee, but thy own judgement about it.",
              author: "Marcus Aurelius", source: "Meditations VIII.47"),
        Stoic(text: "The perfection of moral character consists in this, in passing every day as the last.",
              author: "Marcus Aurelius", source: "Meditations VII.69"),
        Stoic(text: "We are more often frightened than hurt; and we suffer more from imagination than from reality.",
              author: "Seneca", source: "Letters XIII"),
        Stoic(text: "It is not the man who has too little, but the man who craves more, that is poor.", author: "Seneca", source: "Letters II"),
        Stoic(text: "Men are disturbed not by things, but by the views which they take of things.", author: "Epictetus", source: "Enchiridion 5"),
        Stoic(text: "First say to yourself what you would be; and then do what you have to do.", author: "Epictetus", source: "Discourses III.23"),
    ]

    /// One quote per day (stable for the whole day); morning quotes while an alarm rings.
    static func today(_ mood: Mood, date: Date = Date()) -> Stoic {
        let pool = mood == .morning ? all.filter(\.morning) : all
        let day = Calendar.autoupdatingCurrent.ordinality(of: .day, in: .era, for: date) ?? 0
        return pool[day % pool.count]
    }
}

struct QuoteBlock: View {
    let quote: Stoic
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Rectangle().fill(WL.accent).frame(width: 2)
            VStack(alignment: .leading, spacing: 10) {
                Text("\u{201C}\(quote.text)\u{201D}")
                    .font(WL.serif(19).italic())
                    .foregroundStyle(WL.ink)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
                Text("\(quote.author.uppercased()) · \(quote.source.uppercased())")
                    .font(.system(size: 11, weight: .semibold)).tracking(1.4).foregroundStyle(WL.ink3)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}
