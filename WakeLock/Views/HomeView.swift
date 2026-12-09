import SwiftUI
import UserNotifications

struct HomeView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var editing: WakeSchedule?
    @State private var creating = false
    @State private var showSettings = false
    @State private var confirmEarly = false
    @State private var showPermissions = false
    @State private var showLockIn = false
    @ObservedObject private var focus = FocusManager.shared

    enum Tab: Hashable { case today, plan, progress }
    @State private var tab: Tab = .today

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                switch tab {
                case .today:
                    if let s = focus.current, !engine.isRinging {
                        TimelineView(.periodic(from: .now, by: 1)) { ctx in
                            LockedInView(session: s, now: ctx.date) { tab = .plan }
                                .onChange(of: ctx.date) { _, d in focus.tick(now: d) }
                        }
                    } else { todayTab }
                case .plan: PlanView(onAdd: { creating = true }, onSettings: { showSettings = true }, onEdit: { editing = $0 })
                case .progress: ProgressView2()
                }
                if !(tab == .today && focus.current != nil && !engine.isRinging) {
                    LockInTabBar(tab: $tab)
                        .padding(.bottom, 8)
                }
            }
            .background(WL.bg.ignoresSafeArea())
            .task { await engine.deskPollLoop() }
            .toolbar(.hidden, for: .navigationBar)
            .onChange(of: engine.isRinging) { _, ringing in if ringing { tab = .today } }
            .sheet(item: $editing) { ScheduleEditorView(schedule: $0, isNew: false) }
            .sheet(isPresented: $creating) { ScheduleEditorView(schedule: .newDefault(), isNew: true) }
            .sheet(isPresented: $showSettings) { SettingsView() }
            .sheet(isPresented: $showPermissions) { PermissionsView().presentationDetents([.large]) }
            .sheet(isPresented: $showLockIn) { LockInSheet() }
            .task {
                try? await Task.sleep(for: .seconds(1))
                if !engine.isRinging, await PermissionsView.shouldAutoShow(engine: engine) { showPermissions = true }
            }
            .overlay(alignment: .bottom) { BannerView().padding(.bottom, 80) }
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

    // MARK: Today (Lock In D2: day dial)

    private var todayTab: some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                let now = context.date
                let model = DayDialModel(engine: engine, now: now)
                VStack(spacing: 16) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(now.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                            .font(.system(size: 12, weight: .semibold)).tracking(1.2).foregroundStyle(WL.ink2)
                        Spacer()
                        Text(keptText(now: now)).font(.system(size: 13)).foregroundStyle(WL.ink2)
                    }
                    .padding(.top, 12)

                    DayDial(model: model)
                        .frame(width: 296, height: 296)
                        .padding(.top, 4)
                        .onTapGesture { tab = .plan }

                    Text(model.guidance)
                        .font(.system(size: 20)).tracking(-0.3).foregroundStyle(WL.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.top, 8)

                    ForEach(engine.warnings(now: now)) { WarningCard(warning: $0) }
                    if engine.paused {
                        primaryButton("Resume arming", icon: "alarm") { Task { await engine.resumeArming() } }
                    }
                    let desk = engine.activeDesk
                    let phone = engine.activeOccurrence(now: now, matching: { !$0.deskLock })
                    if desk != nil { DeskEndPanel(now: now) }
                    if (desk == nil || phone != nil) && imUpVisible(now: now) { imUpButton(now: now) }
                    bedtimeCard(now: now)

                    if let item = model.nextItem {
                        ShortItemRow(item: item, now: now) { editing = engine.schedules.first { $0.id == item.scheduleID } }
                    }

                    if !engine.isRinging && engine.activeDesk == nil {
                        lockInButton
                    }

                    RotatingQuote(mood: engine.isRinging && engine.ringingWording(now: now).style == .wake ? .morning : .any)
                        .padding(.vertical, 4)

                    ReadinessRow(now: now) { showSettings = true }

                    if engine.schedules.isEmpty {
                        primaryButton("Add your first alarm", icon: "plus") { creating = true }
                    }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 110)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .scrollIndicators(.hidden)
    }

    private func keptText(now: Date) -> String {
        let cal = Calendar.autoupdatingCurrent
        let c = cal.dateComponents([.year, .month], from: now)
        let st = Adherence.stats(engine.attendance, category: nil, year: c.year!, month: c.month!,
                                 today: DayStamp(now, calendar: cal), calendar: cal)
        let counted = st.successDays + st.missedDays + st.overriddenDays
        return counted == 0 ? "\(st.currentStreak)-day streak" : "\(st.successDays) of \(counted) kept"
    }

    private func primaryButton(_ title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(WL.bg)
                .background(Capsule().fill(WL.ink))
        }
        .buttonStyle(PressableStyle())
    }

    private var lockInButton: some View {
        Button { showLockIn = true } label: {
            Label("Lock in now", systemImage: "lock")
                .font(.system(size: 17, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 56)
                .foregroundStyle(WL.ink)
                .background(Capsule().fill(WL.surface))
                .overlay(Capsule().strokeBorder(WL.borderStrong))
        }
        .buttonStyle(PressableStyle())
    }

    // MARK: Plan

    private var planTab: some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: 30)) { context in
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .center) {
                        Text("Plan").font(.system(size: 34, weight: .bold)).foregroundStyle(WL.ink)
                        Spacer()
                        circleButton("plus", label: "Add alarm") { creating = true }
                        circleButton("gearshape", label: "Settings") { showSettings = true }
                    }
                    .padding(.top, 12)
                    linksCard(now: context.date)
                    alarmsSection
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 110)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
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
        .accessibilityHint(active?.kind == .work ? "Ends this work session's alarm sequence" : "Ends this morning's alarm sequence")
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
        return engine.wording(for: active).endCaption(early: early)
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
                    HStack(alignment: .firstTextBaseline, spacing: 18) {
                        bigStat("\(st.currentStreak)", "day streak")
                        bigStat(st.monthRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–", "this month")
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(WL.ink3)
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
            Text(value).font(WL.serif(30)).monospacedDigit().foregroundStyle(WL.ink)
            Text(label).font(.caption).foregroundStyle(WL.ink2)
        }
    }

    /// Bedtime row only (the month summary lives in the consistency card).
    @ViewBuilder
    private func linksCard(now: Date) -> some View {
        if let bed = engine.nextBedtime(now: now) {
            let bedSchedule = engine.schedules.first { $0.id == bed.scheduleID }
            Card(padding: 0) {
                Button { editing = bedSchedule } label: {
                    linkRow(icon: "moon", title: "Bedtime", value: bed.bedtime.formatted(date: .omitted, time: .shortened))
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
        Text((occ.map(engine.wording(for:)) ?? .unknown).headline).font(WL.serif(34, .medium)).foregroundStyle(WL.ink)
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
                .tint(WL.kept)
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

    private static func m(_ t: String, _ src: String, morning: Bool = false) -> Stoic { Stoic(text: t, author: "Marcus Aurelius", source: "Meditations " + src, morning: morning) }
    private static func s(_ t: String, _ src: String, morning: Bool = false) -> Stoic { Stoic(text: t, author: "Seneca", source: src, morning: morning) }
    private static func e(_ t: String, _ src: String, morning: Bool = false) -> Stoic { Stoic(text: t, author: "Epictetus", source: src, morning: morning) }

    /// Public-domain translations (Long, Gummere, Higginson), trimmed. Ordered so authors alternate.
    static let all: [Stoic] = [
        m("In the morning when thou risest unwillingly, let this thought be present: I am rising to the work of a human being.", "V.1", morning: true),
        s("Toil summons the best of men.", "Letters XXXI"),
        e("No great thing is created suddenly, any more than a bunch of grapes or a fig.", "Discourses I.15"),
        m("Look within. Within is the fountain of good, and it will ever bubble up, if thou wilt ever dig.", "VII.59"),
        s("Nothing is ours, except time.", "Letters I", morning: true),
        e("How long, then, will you put off thinking yourself worthy of the highest improvements?", "Enchiridion 51", morning: true),
        m("Have I been made for this, to lie in the bed-clothes and keep myself warm?", "V.1", morning: true),
        s("It is a rough road that leads to the heights of greatness.", "Letters LXXXIV"),
        e("First say to yourself what you would be; and then do what you have to do.", "Discourses III.23"),
        m("No longer talk at all about the kind of man that a good man ought to be, but be such.", "X.16"),
        s("Hold every hour in your grasp.", "Letters I", morning: true),
        e("Every habit and faculty is preserved and increased by correspondent actions.", "Discourses II.18"),
        m("That which is an obstacle on the road helps us on this road.", "V.20"),
        s("Fire tests gold, misfortune brave men.", "On Providence V"),
        e("If you would be a good reader, read; if a writer, write.", "Discourses II.18"),
        m("Do not act as if thou wert going to live ten thousand years. While thou livest, while it is in thy power, be good.", "IV.17"),
        s("While we are postponing, life speeds by.", "Letters I", morning: true),
        e("Difficulties are things that show what men are.", "Discourses I.24"),
        m("Such as are thy habitual thoughts, such also will be the character of thy mind; for the soul is dyed by the thoughts.", "V.16"),
        s("No man was ever wise by chance.", "Letters LXXVI"),
        e("No man is free who is not master of himself.", "Fragments"),
        m("Every moment think steadily to do what thou hast in hand with perfect and simple dignity.", "II.5", morning: true),
        s("Begin at once to live, and count each separate day as a separate life.", "Letters CI", morning: true),
        e("It is impossible for a man to learn what he thinks he already knows.", "Discourses II.17"),
        m("Be like the promontory against which the waves continually break; it stands firm.", "IV.49"),
        s("If one does not know to which port one is sailing, no wind is favourable.", "Letters LXXI"),
        e("Make the best use of what is in our power, and take the rest as it naturally happens.", "Discourses I.1"),
        m("Thou lovest not thyself, for if thou didst, thou wouldst also love thy nature and her will.", "V.1"),
        s("What progress have I made? I have begun to be a friend to myself.", "Letters VI"),
        e("Men are disturbed not by things, but by the views which they take of things.", "Enchiridion 5"),
        m("How much time he gains who does not look to see what his neighbour says or does, but only to what he does himself.", "IV.18"),
        s("Associate with those who will make a better man of you.", "Letters VII"),
        m("Never value anything as profitable to thyself which shall compel thee to break thy promise or to lose thy self-respect.", "III.7"),
        s("It is not that we have a short time to live, but that we waste much of it.", "On the Shortness of Life I"),
        m("If it is not right, do not do it; if it is not true, do not say it.", "XII.17"),
        s("He who is everywhere is nowhere.", "Letters II"),
        m("Labour not as one who is wretched, nor as one who would be pitied or admired.", "IX.12"),
        s("We are more often frightened than hurt; and we suffer more from imagination than from reality.", "Letters XIII"),
        m("Confine thyself to the present.", "VII.29", morning: true),
        m("Very little indeed is necessary for living a happy life.", "VII.67"),
        m("Do every act of thy life as if it were the last.", "II.5", morning: true),
    ]

    /// How long each quote stays on Home before the next one fades in.
    static let rotation: TimeInterval = 20 * 60

    /// The quote for a time slot; `skip` advances manually (tap). Morning pool while ringing.
    static func current(_ mood: Mood, date: Date = Date(), skip: Int = 0) -> Stoic {
        let pool = mood == .morning ? all.filter(\.morning) : all
        let slot = Int(date.timeIntervalSince1970 / rotation) + skip
        return pool[((slot % pool.count) + pool.count) % pool.count]
    }
}

/// Rotating Stoic quote: changes every `Stoic.rotation`, tap for the next one.
struct RotatingQuote: View {
    let mood: Stoic.Mood
    @State private var skip = 0

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { ctx in
            let q = Stoic.current(mood, date: ctx.date, skip: skip)
            QuoteBlock(quote: q)
                .id(q.id)
                .transition(.opacity)
                .animation(.easeInOut(duration: 0.8), value: q.id)
        }
        .contentShape(Rectangle())
        .onTapGesture { withAnimation(.easeInOut(duration: 0.6)) { skip += 1 } }
        .accessibilityHint("Tap for another quote")
    }
}

struct QuoteBlock: View {
    let quote: Stoic
    var body: some View {
        VStack(spacing: 6) {
            Text("\u{201C}\(quote.text)\u{201D}")
                .font(WL.editorial(17))
                .foregroundStyle(WL.ink)
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(quote.author) · \(quote.source)")
                .font(.system(size: 13)).foregroundStyle(WL.ink3)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Lock In D2: day dial (Figma UbA3K4rpzwdduaT1AcSQWE 127:133)

struct DialItem: Identifiable, Hashable {
    enum Kind { case wake, work, bedtime }
    var id: String
    var start: Date
    var end: Date
    var title: String
    var kind: Kind
    var scheduleID: UUID?

    var detail: String {
        switch kind {
        case .wake: return "Wake-up · ends with I'M UP on iPhone"
        case .work: return "Work Lock · ends at your Mac"
        case .bedtime: return "Lights out · wind-down starts 30 min before"
        }
    }
}

@MainActor
struct DayDialModel {
    let now: Date
    /// Visible span: next 24 h (Today) or one calendar day (Plan).
    let window: DateInterval
    var sleeps: [(start: Date, end: Date)] = []
    var items: [DialItem] = []
    var nextItem: DialItem?
    var ringing = false
    /// What is ringing (wake-up vs work session), so a work commitment never says "Rise." (9 Dec).
    var ringingWording: CommitmentWording = .unknown
    var focus: FocusSession?

    init(engine: AlarmEngine, now: Date, day: Date? = nil) {
        self.now = now
        let cal = Calendar.autoupdatingCurrent
        if let day {
            let s = cal.startOfDay(for: day)
            window = DateInterval(start: s, duration: 86_400)
        } else {
            window = DateInterval(start: now, duration: 86_400)
        }
        ringing = engine.isRinging
        if ringing { ringingWording = engine.ringingWording(now: now) }
        focus = FocusManager.shared.current
        if day == nil {
            for occ in engine.planned {
                guard let last = occ.fireDates.last, last > now, occ.start < window.end, !engine.ledger.isDismissed(occ) else { continue }
                items.append(Self.item(occ.key, occ.start, last, occ.scheduleIDs, occ.deskLock, engine))
            }
        } else {
            // Plan: build the day straight from the schedules (shows past items too).
            for sched in engine.schedules where sched.isEnabled {
                guard let t = Self.fire(sched, on: window.start, cal: cal) else { continue }
                items.append(Self.item("\(sched.id)-\(Int(t.timeIntervalSince1970))", t, t.addingTimeInterval(30 * 60),
                                       [sched.id], sched.kind == .work, engine))
            }
        }
        for b in SleepPlan.bedtimes(for: engine.schedules, from: window.start.addingTimeInterval(-86_400), to: window.end, calendar: cal)
        where b.wake > window.start && b.bedtime < window.end {
            sleeps.append((b.bedtime, b.wake))
            if b.bedtime >= window.start && (day != nil || b.bedtime > now) {
                items.append(DialItem(id: "bed-\(b.bedtime.timeIntervalSince1970)", start: b.bedtime, end: b.bedtime,
                                      title: "Bedtime", kind: .bedtime, scheduleID: b.scheduleID))
            }
        }
        items.sort { $0.start < $1.start }
        nextItem = items.first { $0.start > now }
    }

    private static func item(_ key: String, _ start: Date, _ end: Date, _ ids: [UUID], _ desk: Bool, _ engine: AlarmEngine) -> DialItem {
        let sched = ids.lazy.compactMap { id in engine.schedules.first { $0.id == id } }.first
        let kind: DialItem.Kind = (sched?.kind == .work || desk) ? .work : .wake
        let label = sched?.label.trimmingCharacters(in: .whitespaces) ?? ""
        return DialItem(id: key, start: start, end: end, title: label.isEmpty ? (kind == .work ? "Work Lock" : "Wake") : label,
                        kind: kind, scheduleID: sched?.id)
    }

    /// When `s` fires on the calendar day starting at `dayStart`, if it does.
    static func fire(_ s: WakeSchedule, on dayStart: Date, cal: Calendar) -> Date? {
        let d = DayStamp(dayStart, calendar: cal)
        if s.days.isEmpty {
            guard s.oneOffDay == d else { return nil }
        } else {
            let wd = cal.component(.weekday, from: dayStart)
            guard s.days.contains(where: { $0.rawValue == wd }) else { return nil }
        }
        return cal.date(bySettingHour: s.hour, minute: s.minute, second: 0, of: dayStart)
    }

    static func countdown(_ s: TimeInterval) -> String {
        let m = max(0, Int(s / 60))
        if m < 60 { return "\(m)m" }
        return m % 60 == 0 ? "\(m / 60)h" : "\(m / 60)h \(String(format: "%02d", m % 60))m"
    }

    private func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

    var eyebrow: String {
        if ringing { return ringingWording.dialEyebrow }
        if let n = nextItem { return "Next · \(n.title)" }
        return "Today"
    }
    var big: String {
        if ringing { return ringingWording.dialBig }
        if let n = nextItem { return Self.countdown(n.start.timeIntervalSince(now)) }
        return "Clear"
    }
    var sub: String {
        if ringing { return ringingWording.howToEnd }
        guard let n = nextItem else { return "No alarms in the next 24 h" }
        if let s = sleeps.first(where: { $0.start > now }), n.kind != .bedtime, s.start != n.start { return "\(time(n.start)) · Bed \(time(s.start))" }
        return time(n.start)
    }
    var guidance: String {
        if ringing { return ringingWording.guidance }
        guard let n = nextItem else { return "Nothing scheduled. Add an alarm in Plan." }
        let wait = n.start.timeIntervalSince(now)
        if wait <= 3600 { return "\(n.title) in \(Self.countdown(wait))." }
        return "Nothing scheduled until \(time(n.start)).\nUnrestricted."
    }
}

/// Angle helpers shared by the dials: 24 h clock, midnight at the top, clockwise.
enum DialGeo {
    static func angle(_ d: Date) -> Angle {
        let c = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute, .second], from: d)
        let m = Double((c.hour ?? 0) * 60 + (c.minute ?? 0)) + Double(c.second ?? 0) / 60
        return .degrees(m / 1440 * 360 - 90)
    }
    static func point(_ c: CGPoint, r: CGFloat, _ a: Angle) -> CGPoint {
        CGPoint(x: c.x + r * CGFloat(cos(a.radians)), y: c.y + r * CGFloat(sin(a.radians)))
    }
    static func arcPath(_ c: CGPoint, r: CGFloat, _ from: Date, _ to: Date) -> Path? {
        guard to > from else { return nil }
        let a1 = angle(from)
        var a2 = angle(to)
        if a2.degrees <= a1.degrees { a2 = .degrees(a2.degrees + 360) }
        if to.timeIntervalSince(from) >= 86_400 { a2 = .degrees(a1.degrees + 359.9) }
        var p = Path()
        p.addArc(center: c, radius: r, startAngle: a1, endAngle: a2, clockwise: false)
        return p
    }
}

struct DayDial: View {
    let model: DayDialModel
    /// Plan mode: the selected item drives the centre and is drawn brighter.
    var selectedID: String? = nil
    var center: (eyebrow: String, big: String, sub: String)? = nil
    var bigSize: CGFloat = 64
    private let ringR: CGFloat = 129
    private let ringW: CGFloat = 20

    var body: some View {
        ZStack {
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let clipFrom = model.window.start, clipTo = model.window.end
                ctx.stroke(Path(ellipseIn: CGRect(x: 0.5, y: 0.5, width: size.width - 1, height: size.height - 1)), with: .color(WL.hairline), lineWidth: 1)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - ringR, y: c.y - ringR, width: ringR * 2, height: ringR * 2)), with: .color(WL.surface2), lineWidth: ringW)
                for h in 0..<24 {
                    let major = h % 6 == 0
                    let a = Angle.degrees(Double(h) * 15 - 90)
                    var p = Path()
                    p.move(to: DialGeo.point(c, r: major ? 107 : 110, a))
                    p.addLine(to: DialGeo.point(c, r: major ? 117 : 115, a))
                    ctx.stroke(p, with: .color(major ? WL.ink2 : WL.borderStrong), lineWidth: major ? 2 : 1)
                }
                for s in model.sleeps {
                    let wd = max(s.start.addingTimeInterval(-1800), clipFrom), ws = min(s.start, clipTo)
                    if let p = DialGeo.arcPath(c, r: ringR, wd, ws) { ctx.stroke(p, with: .color(WL.windDown), lineWidth: ringW) }
                    if let p = DialGeo.arcPath(c, r: ringR, max(s.start, clipFrom), min(s.end, clipTo)) {
                        ctx.stroke(p, with: .color(WL.sleep), lineWidth: ringW)
                    }
                }
                if let f = model.focus, f.end > clipFrom, f.start < clipTo,
                   let p = DialGeo.arcPath(c, r: ringR, max(f.start, clipFrom), min(f.end, clipTo)) {
                    ctx.stroke(p, with: .color(WL.accent), lineWidth: ringW)
                }
                for item in model.items where item.kind != .bedtime {
                    let dim = item.end < model.now || (selectedID != nil && selectedID != item.id)
                    if let p = DialGeo.arcPath(c, r: ringR, item.start, item.end) {
                        ctx.stroke(p, with: .color(dim ? WL.kept.opacity(0.45) : WL.kept), lineWidth: ringW)
                    }
                }
                for item in model.items {
                    let hi = selectedID.map { $0 == item.id } ?? (item.id == model.nextItem?.id)
                    let a = DialGeo.angle(item.start)
                    var p = Path()
                    p.move(to: DialGeo.point(c, r: ringR - 11, a))
                    p.addLine(to: DialGeo.point(c, r: ringR + 11, a))
                    ctx.stroke(p, with: .color(hi ? WL.ink : WL.accent.opacity(selectedID == nil ? 1 : 0.5)),
                               style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                if model.window.contains(model.now) {
                    let na = DialGeo.angle(model.now)
                    var hand = Path()
                    hand.move(to: DialGeo.point(c, r: 94, na))
                    hand.addLine(to: DialGeo.point(c, r: ringR + 12, na))
                    ctx.stroke(hand, with: .color(WL.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    let pv = DialGeo.point(c, r: 94, na)
                    ctx.fill(Path(ellipseIn: CGRect(x: pv.x - 4, y: pv.y - 4, width: 8, height: 8)), with: .color(WL.ink))
                }
            }
            Text("12AM").font(.system(size: 11)).foregroundStyle(WL.ink3).offset(y: -82)
            Text("12PM").font(.system(size: 11)).foregroundStyle(WL.ink3).offset(y: 82)
            let t = center ?? (model.eyebrow, model.big, model.sub)
            VStack(spacing: 4) {
                Text(t.eyebrow.uppercased())
                    .font(.system(size: 12, weight: .semibold)).tracking(1.2)
                    .foregroundStyle(center == nil ? WL.ink2 : WL.accent)
                    .lineLimit(1).minimumScaleFactor(0.7)
                Text(t.big)
                    .font(.system(size: bigSize, weight: center == nil ? .light : .regular)).tracking(-1.5).monospacedDigit().foregroundStyle(WL.ink)
                    .lineLimit(1).minimumScaleFactor(0.5)
                Text(t.sub)
                    .font(.system(size: 13)).foregroundStyle(WL.ink2)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(width: 196)
        }
        .frame(width: 296, height: 296)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(model.eyebrow), \(model.big). \(model.sub)")
    }
}

/// Next item beneath the dial (Figma "LI/Local/D2 Short Item Row").
struct ShortItemRow: View {
    let item: DialItem
    let now: Date
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text(item.start.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 16)).foregroundStyle(WL.ink2)
                    .frame(width: 76, alignment: .trailing)
                RoundedRectangle(cornerRadius: 1.5).fill(WL.ink).frame(width: 3, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(WL.ink).lineLimit(1)
                    Text(item.detail).font(.system(size: 13)).foregroundStyle(WL.ink2).lineLimit(2)
                }
                Spacer(minLength: 4)
                Text("in \(DayDialModel.countdown(item.start.timeIntervalSince(now)))")
                    .font(.system(size: 13)).foregroundStyle(WL.ink2).monospacedDigit()
            }
            .frame(minHeight: 74)
            .overlay(alignment: .bottom) { Rectangle().fill(WL.hairline).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Three knowable facts: alarm armed, blocking, Mac (Figma "LI/Local/D2 Readiness Row"). Tap = Settings.
struct ReadinessRow: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    let now: Date
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack {
                Text(alarmText)
                Spacer(minLength: 6)
                Text(blocking.needsSetup || !blocking.isProvisioned ? "Blocking off" : "Blocking on")
                Spacer(minLength: 6)
                Text(engine.pairings.isEmpty ? "No Mac" : "Mac paired")
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(WL.ink3)
            }
            .font(.system(size: 16)).tracking(-0.3).foregroundStyle(WL.ink)
            .lineLimit(1).minimumScaleFactor(0.8)
            .padding(.leading, 16).padding(.trailing, 12)
            .frame(height: 48)
            .background(Capsule().fill(WL.surface))
            .overlay(Capsule().strokeBorder(WL.hairline, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }

    private var alarmText: String {
        guard let occ = engine.nextOccurrence(now: now) else { return "No alarm" }
        let t = occ.start.formatted(.dateTime.hour().minute())
        let h = engine.health(occ, now: now)
        return h.present >= h.expected && h.expected > 0 ? "Alarm \(t) ✓" : "Alarm \(t) !"
    }
}

/// Floating three-tab bar (Figma "LI/Tab Bar"): active = surface/3 capsule + primary label.
struct LockInTabBar: View {
    @Binding var tab: HomeView.Tab

    var body: some View {
        HStack(spacing: 0) {
            item(.today, "Today", "sun.max")
            item(.plan, "Plan", "list.bullet")
            item(.progress, "Progress", "chart.bar")
        }
        .padding(4)
        .frame(width: 264, height: 64)
        .background(Capsule().fill(.ultraThinMaterial))
        .background(Capsule().fill(WL.surface.opacity(0.85)))
        .overlay(Capsule().strokeBorder(WL.hairline, lineWidth: 1))
    }

    private func item(_ t: HomeView.Tab, _ title: String, _ icon: String) -> some View {
        let on = tab == t
        return Button { tab = t } label: {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 18, weight: .regular))
                Text(title).font(.system(size: 11, weight: .medium)).tracking(0.1)
            }
            .foregroundStyle(on ? WL.ink : WL.ink2)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Capsule().fill(on ? WL.surface3 : .clear))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Lock in now (on-demand focus session; Figma 128:645 "Deep Work · Locked In")

struct FocusSession: Codable, Hashable, Identifiable {
    var id = UUID()
    var label: String
    var start: Date
    var end: Date
    /// Set when the session was ended with Emergency before `end`.
    var endedEarlyAt: Date?
    var kept: Bool { endedEarlyAt == nil }
    var protectedSeconds: TimeInterval { (endedEarlyAt ?? end).timeIntervalSince(start) }
}

/// Runs and remembers "Lock in now" sessions. Blocking (if set up) shields the picked apps for
/// the whole session; there is no early end except Emergency, which is recorded as an early exit.
@MainActor
final class FocusManager: ObservableObject {
    static let shared = FocusManager()
    @Published private(set) var current: FocusSession?
    @Published private(set) var history: [FocusSession] = []
    private let d = UserDefaults.standard
    private let curKey = "focus.current.v1", histKey = "focus.history.v1"

    private init() {
        current = (d.data(forKey: curKey)).flatMap { try? JSONDecoder().decode(FocusSession.self, from: $0) }
        history = (d.data(forKey: histKey)).flatMap { try? JSONDecoder().decode([FocusSession].self, from: $0) } ?? []
        tick()
    }

    func start(label: String, minutes: Int) {
        let now = Date()
        let s = FocusSession(label: label.isEmpty ? "Deep work" : label, start: now, end: now.addingTimeInterval(Double(minutes) * 60))
        current = s
        save()
        BlockingManager.shared.startFocus(until: s.end)
        AlarmEngine.shared.log.log("Focus: locked in \(minutes) min (\(s.label))")
        let content = UNMutableNotificationContent()
        content.title = "Session complete"
        content.body = "\(s.label): \(minutes) min kept."
        let trig = UNTimeIntervalNotificationTrigger(timeInterval: Double(minutes) * 60, repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "focus-\(s.id)", content: content, trigger: trig))
    }

    /// Ends the session early. Counts as an early exit in Progress.
    func emergencyEnd() {
        guard var s = current else { return }
        s.endedEarlyAt = Date()
        finish(s, reason: "focus emergency end")
        UNUserNotificationCenter.current().removePendingNotificationRequests(withIdentifiers: ["focus-\(s.id)"])
    }

    /// Completes the session once its time is up (called every second by the Today screen and on launch).
    func tick(now: Date = Date()) {
        guard let s = current, now >= s.end else { return }
        finish(s, reason: "focus complete")
    }

    private func finish(_ s: FocusSession, reason: String) {
        history.insert(s, at: 0)
        history = Array(history.prefix(400))
        current = nil
        save()
        BlockingManager.shared.endFocus(reason: reason)
        AlarmEngine.shared.log.log("Focus: \(reason) (\(s.label), \(Int(s.protectedSeconds / 60)) min)")
    }

    private func save() {
        d.set(current.flatMap { try? JSONEncoder().encode($0) }, forKey: curKey)
        d.set(try? JSONEncoder().encode(history), forKey: histKey)
    }
}

struct LockInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @ObservedObject private var blocking = BlockingManager.shared
    @State private var label = "Deep work"
    @State private var minutes = 50
    private let options = [25, 50, 90, 120]

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            Text("Lock in").font(.system(size: 34, weight: .bold)).foregroundStyle(WL.ink).padding(.top, 28)
            TextField("What are you working on?", text: $label)
                .font(.system(size: 17)).foregroundStyle(WL.ink)
                .padding(.horizontal, 16).frame(height: 52)
                .background(RoundedRectangle(cornerRadius: 14).fill(WL.surface))
                .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(WL.hairline))
            Text("DURATION").font(.system(size: 12, weight: .semibold)).tracking(1.2).foregroundStyle(WL.ink2)
            HStack(spacing: 8) {
                ForEach(options, id: \.self) { m in
                    Button { minutes = m } label: {
                        Text(m < 60 ? "\(m) min" : (m % 60 == 0 ? "\(m / 60) h" : "\(m / 60)h \(m % 60)"))
                            .font(.system(size: 15, weight: .medium))
                            .frame(maxWidth: .infinity, minHeight: 44)
                            .foregroundStyle(minutes == m ? WL.bg : WL.ink)
                            .background(Capsule().fill(minutes == m ? WL.ink : WL.surface))
                            .overlay(Capsule().strokeBorder(WL.hairline))
                    }
                    .buttonStyle(.plain)
                }
            }
            VStack(alignment: .leading, spacing: 6) {
                Label(blocking.canShield ? "Your blocked apps are shielded until it ends." : "Blocking isn't set up, so nothing is shielded. Set it up in Settings → Blocking.",
                      systemImage: blocking.canShield ? "lock.shield" : "exclamationmark.triangle")
                Label("No early end. Emergency only, and it counts as an early exit.", systemImage: "lock")
            }
            .font(.system(size: 13)).foregroundStyle(WL.ink2)
            Spacer()
            Button {
                FocusManager.shared.start(label: label.trimmingCharacters(in: .whitespaces), minutes: minutes)
                dismiss()
            } label: {
                Label("Lock in for \(minutes) min", systemImage: "lock.fill")
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .foregroundStyle(WL.bg)
                    .background(Capsule().fill(WL.ink))
            }
            .buttonStyle(PressableStyle())
            Button("Cancel") { dismiss() }
                .font(.system(size: 16)).foregroundStyle(WL.ink2).frame(maxWidth: .infinity, minHeight: 44)
        }
        .padding(.horizontal, 24).padding(.bottom, 8)
        .background(WL.bg.ignoresSafeArea())
        .presentationDetents([.large])
    }
}

struct LockedInView: View {
    @EnvironmentObject private var engine: AlarmEngine
    let session: FocusSession
    let now: Date
    let onLeave: () -> Void
    @State private var confirmEmergency = false

    var body: some View {
        let total = max(1, session.end.timeIntervalSince(session.start))
        let elapsed = min(total, max(0, now.timeIntervalSince(session.start)))
        let remaining = max(0, session.end.timeIntervalSince(now))
        let model = DayDialModel(engine: engine, now: now)
        VStack(spacing: 0) {
            HStack {
                Text("LOCKED IN · \(session.label.uppercased())")
                    .font(.system(size: 12, weight: .semibold)).tracking(1.2).foregroundStyle(WL.accent).lineLimit(1)
                Spacer()
            }
            .padding(.top, 20)
            ZStack {
                Canvas { ctx, size in
                    let c = CGPoint(x: size.width / 2, y: size.height / 2)
                    let r: CGFloat = 129
                    ctx.stroke(Path(ellipseIn: CGRect(x: 0.5, y: 0.5, width: size.width - 1, height: size.height - 1)), with: .color(WL.hairline), lineWidth: 1)
                    ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(WL.surface2), lineWidth: 20)
                    for i in 0..<12 {
                        let a = Angle.degrees(Double(i) * 30 - 90)
                        var p = Path()
                        p.move(to: DialGeo.point(c, r: 108, a)); p.addLine(to: DialGeo.point(c, r: 116, a))
                        ctx.stroke(p, with: .color(i == 0 ? WL.ink2 : WL.borderStrong), lineWidth: i == 0 ? 2 : 1)
                    }
                    let end = Angle.degrees(-90 + 360 * elapsed / total)
                    var arc = Path()
                    arc.addArc(center: c, radius: r, startAngle: .degrees(-90), endAngle: end, clockwise: false)
                    ctx.stroke(arc, with: .color(WL.accent), lineWidth: 20)
                    var hand = Path()
                    hand.move(to: DialGeo.point(c, r: r - 14, end)); hand.addLine(to: DialGeo.point(c, r: r + 14, end))
                    ctx.stroke(hand, with: .color(WL.ink), style: StrokeStyle(lineWidth: 2, lineCap: .round))
                }
                VStack(spacing: 4) {
                    Text("REMAINING").font(.system(size: 12, weight: .semibold)).tracking(1.2).foregroundStyle(WL.ink2)
                    Text(Self.hms(remaining)).font(.system(size: 64, weight: .light)).tracking(-1.5).monospacedDigit()
                        .foregroundStyle(WL.ink).lineLimit(1).minimumScaleFactor(0.5)
                    Text("\(session.start.formatted(date: .omitted, time: .shortened)) → \(session.end.formatted(date: .omitted, time: .shortened))")
                        .font(.system(size: 13)).foregroundStyle(WL.ink2)
                }
                .frame(width: 220)
            }
            .frame(width: 296, height: 296)
            .padding(.top, 26)

            Text("One task. Undivided attention.")
                .font(.system(size: 20)).tracking(-0.3).foregroundStyle(WL.ink).padding(.top, 22)
            if let n = model.nextItem {
                Text("Next: \(n.title) · \(n.start.formatted(date: .omitted, time: .shortened))")
                    .font(.system(size: 16)).foregroundStyle(WL.ink2).padding(.top, 10)
            }
            ReadinessLine(now: now).padding(.top, 22)
            Text("Locked In: no early end. Emergency only.")
                .font(.system(size: 13)).foregroundStyle(WL.ink2).padding(.top, 12)
            Spacer(minLength: 24)
            HStack {
                Button("Emergency") { confirmEmergency = true }
                    .font(.system(size: 16)).foregroundStyle(WL.ink2).frame(minHeight: 44)
                Spacer()
                VStack(spacing: 0) {
                    Text("Plan · Progress").font(.system(size: 16)).foregroundStyle(WL.ink)
                    Text("press 1 s").font(.system(size: 11)).foregroundStyle(WL.ink3)
                }
                .frame(width: 160, height: 52)
                .background(Capsule().fill(WL.surface))
                .overlay(Capsule().strokeBorder(WL.hairline))
                .onLongPressGesture(minimumDuration: 1) { onLeave() }
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { onLeave() }
            }
            .padding(.bottom, 12)
        }
        .padding(.horizontal, 24)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .confirmationDialog("End this session early?", isPresented: $confirmEmergency, titleVisibility: .visible) {
            Button("End session (early exit)", role: .destructive) { FocusManager.shared.emergencyEnd() }
        } message: {
            Text("Blocking lifts now. Progress records it as an early exit.")
        }
    }

    static func hms(_ s: TimeInterval) -> String {
        let t = Int(s.rounded(.up))
        return String(format: "%d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
    }
}

/// One-line readiness facts (Locked In screen).
struct ReadinessLine: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var blocking = BlockingManager.shared
    let now: Date
    var body: some View {
        let alarm: String = {
            guard let occ = engine.nextOccurrence(now: now) else { return "No alarm" }
            let h = engine.health(occ, now: now)
            return "Alarm \(occ.start.formatted(.dateTime.hour().minute())) \(h.present >= h.expected && h.expected > 0 ? "✓" : "!")"
        }()
        Text("\(alarm) · \(blocking.isShieldingNow ? "Blocking on" : "Blocking off") · \(engine.pairings.isEmpty ? "No Mac" : "Mac paired")")
            .font(.system(size: 13)).foregroundStyle(WL.ink2)
    }
}

// MARK: - Plan (Figma 127:766)

struct PlanView: View {
    @EnvironmentObject private var engine: AlarmEngine
    let onAdd: () -> Void
    let onSettings: () -> Void
    let onEdit: (WakeSchedule) -> Void
    enum Span: String, CaseIterable { case today = "Today", tomorrow = "Tomorrow", week = "Week" }
    @State private var span: Span = .today
    @State private var selected: String?

    var body: some View {
        ScrollView {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                let now = ctx.date
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("Plan").font(.system(size: 34, weight: .bold)).foregroundStyle(WL.ink)
                        Spacer()
                        roundButton("plus", "Add alarm", onAdd)
                        roundButton("gearshape", "Settings", onSettings)
                    }
                    .padding(.top, 12)
                    LISegmented(options: Span.allCases.map(\.rawValue), selection: Binding(get: { span.rawValue }, set: { span = Span(rawValue: $0) ?? .today; selected = nil }))
                    if span == .week { week(now: now) } else { day(now: now) }
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 110)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private func day(now: Date) -> some View {
        let cal = Calendar.autoupdatingCurrent
        let date = span == .today ? now : cal.date(byAdding: .day, value: 1, to: now)!
        let model = DayDialModel(engine: engine, now: now, day: date)
        let sel = model.items.first { $0.id == selected } ?? model.items.first { $0.start > now } ?? model.items.first
        DayDial(model: model, selectedID: sel?.id,
                center: sel.map { ("\(kindName($0)) · selected", $0.start.formatted(date: .omitted, time: .shortened), centerSub($0)) }
                    ?? ("\(span.rawValue)", "Clear", "Nothing scheduled"),
                bigSize: 34)
            .frame(maxWidth: .infinity)
        Text("Tap a commitment to select it. Tap again to edit it.")
            .font(.system(size: 13)).foregroundStyle(WL.ink2).frame(maxWidth: .infinity).multilineTextAlignment(.center)
        Text("COMMITMENTS · \(date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)).uppercased())")
            .font(.system(size: 12, weight: .semibold)).tracking(1.2).foregroundStyle(WL.ink2).padding(.top, 4)
        VStack(spacing: 0) {
            ForEach(model.items) { item in
                PlanRow(item: item, meta: meta(item), selected: item.id == sel?.id) {
                    if selected == item.id || (selected == nil && item.id == sel?.id) {
                        if let id = item.scheduleID, let s = engine.schedules.first(where: { $0.id == id }) { onEdit(s) }
                    } else { selected = item.id }
                }
            }
            if model.items.isEmpty {
                Text("Nothing on this day.").font(.system(size: 16)).foregroundStyle(WL.ink2).frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
            }
        }
        Button(action: onAdd) { Text("+ Add an alarm").font(.system(size: 16)).foregroundStyle(WL.ink).frame(minHeight: 44) }
            .buttonStyle(.plain)
        Text("Every alarm is 360 silent alarms over 30 min. Only I'M UP, or your Mac for Work Lock, ends it.")
            .font(.system(size: 13)).foregroundStyle(WL.ink3).frame(maxWidth: .infinity).multilineTextAlignment(.center)
    }

    @ViewBuilder private func week(now: Date) -> some View {
        let cal = Calendar.autoupdatingCurrent
        let start = cal.startOfDay(for: now)
        VStack(spacing: 0) {
            ForEach(0..<7, id: \.self) { i in
                let day = cal.date(byAdding: .day, value: i, to: start)!
                let model = DayDialModel(engine: engine, now: now, day: day)
                HStack(alignment: .top, spacing: 14) {
                    MiniDial(sleeps: model.sleeps, arcs: model.items.filter { $0.kind != .bedtime }.map { ($0.start, $0.end, MiniDial.Mark.planned) },
                             window: model.window, size: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(i == 0 ? "Today" : day.formatted(.dateTime.weekday(.wide)))
                            .font(.system(size: 17, weight: .semibold)).foregroundStyle(WL.ink)
                        if model.items.isEmpty {
                            Text("Rest day").font(.system(size: 13)).foregroundStyle(WL.ink2)
                        }
                        ForEach(model.items) { item in
                            Text("\(item.start.formatted(date: .omitted, time: .shortened))  \(item.title)")
                                .font(.system(size: 13)).foregroundStyle(WL.ink2).monospacedDigit()
                        }
                    }
                    Spacer()
                }
                .padding(.vertical, 12)
                .overlay(alignment: .bottom) { Rectangle().fill(WL.hairline).frame(height: 1) }
            }
        }
    }

    private func kindName(_ i: DialItem) -> String {
        switch i.kind { case .wake: return "Wake"; case .work: return "Work Lock"; case .bedtime: return "Bedtime" }
    }

    private func centerSub(_ i: DialItem) -> String {
        guard let id = i.scheduleID, let s = engine.schedules.first(where: { $0.id == id }) else { return "" }
        if i.kind == .bedtime, let w = engine.schedules.first(where: { $0.id == id }) {
            return "Wake \(WakeSchedule.referenceDate(hour: w.hour, minute: w.minute).formatted(date: .omitted, time: .shortened))"
        }
        return "Committed · \(Weekday.describe(s.days).isEmpty ? "once" : Weekday.describe(s.days).lowercased())"
    }

    private func meta(_ i: DialItem) -> String {
        switch i.kind { case .bedtime: return "lights out"; default: return "30 min" }
    }

    private func roundButton(_ icon: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon).font(.system(size: 17)).foregroundStyle(WL.ink)
                .frame(width: 44, height: 44)
                .background(Circle().fill(WL.surface))
                .overlay(Circle().strokeBorder(WL.hairline))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct PlanRow: View {
    let item: DialItem
    let meta: String
    let selected: Bool
    let onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text(item.start.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 16)).foregroundStyle(WL.ink2).frame(width: 76, alignment: .trailing)
                RoundedRectangle(cornerRadius: 1.5).fill(selected ? WL.ink : WL.accent.opacity(0.5)).frame(width: 3, height: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title).font(.system(size: 17, weight: .semibold)).foregroundStyle(WL.ink).lineLimit(1)
                    Text(item.detail).font(.system(size: 13)).foregroundStyle(WL.ink2).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text(meta).font(.system(size: 13)).foregroundStyle(WL.ink2)
            }
            .frame(minHeight: 56)
            .overlay(alignment: .bottom) { Rectangle().fill(WL.hairline).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Segmented control (Figma "Segmented · Today/Tomorrow/Week").
struct LISegmented: View {
    let options: [String]
    @Binding var selection: String
    var body: some View {
        HStack(spacing: 0) {
            ForEach(options, id: \.self) { o in
                Button { selection = o } label: {
                    Text(o).font(.system(size: 15)).tracking(-0.3)
                        .foregroundStyle(selection == o ? WL.ink : WL.ink2)
                        .frame(maxWidth: .infinity, minHeight: 32)
                        .background(RoundedRectangle(cornerRadius: 8).fill(selection == o ? WL.surface3 : .clear))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selection == o ? .isSelected : [])
            }
        }
        .padding(2)
        .background(RoundedRectangle(cornerRadius: 10).fill(WL.surface))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(WL.hairline))
    }
}

/// Small 24 h dial for Progress / Week (Figma "Day dial · Wed 2").
struct MiniDial: View {
    enum Mark { case kept, missed, override, planned }
    let sleeps: [(start: Date, end: Date)]
    let arcs: [(Date, Date, Mark)]
    let window: DateInterval
    var size: CGFloat = 80

    var body: some View {
        Canvas { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2)
            let w = sz.width * 0.12
            let r = sz.width / 2 - w / 2 - 1
            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(WL.surface2), lineWidth: w)
            for s in sleeps {
                if let p = DialGeo.arcPath(c, r: r, max(s.start, window.start), min(s.end, window.end)) {
                    ctx.stroke(p, with: .color(WL.sleep), lineWidth: w)
                }
            }
            for (a, b, m) in arcs {
                guard let p = DialGeo.arcPath(c, r: r, a, max(b, a.addingTimeInterval(20 * 60))) else { continue }
                switch m {
                case .kept: ctx.stroke(p, with: .color(WL.kept), lineWidth: w)
                case .planned: ctx.stroke(p, with: .color(WL.kept.opacity(0.6)), lineWidth: w)
                case .missed: ctx.stroke(p, with: .color(WL.missed), style: StrokeStyle(lineWidth: w * 0.5, dash: [2, 2]))
                case .override: ctx.stroke(p, with: .color(WL.ink2), style: StrokeStyle(lineWidth: w * 0.45))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

// MARK: - Progress (Figma 128:758)

struct ProgressView2: View {
    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var focus = FocusManager.shared
    @State private var span = "Week"

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 16) {
                Text("Progress").font(.system(size: 34, weight: .bold)).foregroundStyle(WL.ink).padding(.top, 12)
                LISegmented(options: ["Week", "Month"], selection: $span)
            }
            .padding(.horizontal, 24)
            if span == "Week" {
                ScrollView { week.padding(.horizontal, 24).padding(.bottom, 110) }.scrollIndicators(.hidden)
            } else {
                AdherenceView().safeAreaPadding(.bottom, 80)
            }
        }
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
    }

    private var week: some View {
        let cal = Calendar.autoupdatingCurrent
        let now = Date()
        let today = cal.startOfDay(for: now)
        let days = (0..<7).reversed().map { cal.date(byAdding: .day, value: -$0, to: today)! }
        let since = days.first!
        let recs = engine.attendance.filter { $0.scheduledStart >= since.addingTimeInterval(-6 * 3600) && $0.outcome != .unverified }
        func count(_ c: AdherenceCategory) -> (Int, Int) {
            let r = recs.filter { $0.category == c && $0.scheduledStart >= since }
            return (r.filter { $0.outcome == .atDesk }.count, r.count)
        }
        let wake = count(.wake), desk = count(.work), bed = count(.bedtime)
        let sessions = focus.history.filter { $0.start >= since }
        let kept = sessions.filter(\.kept).count
        let early = sessions.first { !$0.kept }
        let protected = sessions.reduce(0) { $0 + $1.protectedSeconds } + (focus.current.map { now.timeIntervalSince($0.start) } ?? 0)
        let allKept = wake.0 + desk.0 + bed.0 + kept, allN = wake.1 + desk.1 + bed.1 + sessions.count
        let range = "\(since.formatted(.dateTime.day()))–\(today.formatted(.dateTime.day().month(.abbreviated)))".uppercased()

        return VStack(alignment: .leading, spacing: 0) {
            Text("LAST 7 DAYS · \(range)").font(.system(size: 12, weight: .semibold)).tracking(1.2).foregroundStyle(WL.ink2)
                .padding(.bottom, 12)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 14) {
                ForEach(days, id: \.self) { day in dayCell(day, today: today, cal: cal) }
            }
            legend.padding(.vertical, 14)
            statRow("Wake", "observed · I'M UP", "\(wake.0) / \(wake.1)")
            statRow("Desk", "confirmed on Mac", "\(desk.0) / \(desk.1)")
            statRow("Bedtime", "check-in or Apple Health", "\(bed.0) / \(bed.1)")
            statRow("Focus kept", early.map { "1+ early exit · \($0.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))" } ?? "Lock in now sessions",
                    "\(kept) / \(sessions.count)")
            statRow("Protected focus", "scheduled time, not work", DayDialModel.countdown(protected))
            statRow("Commitment adherence", "\(allKept) of \(allN) kept", allN == 0 ? "–" : "\(Int((Double(allKept) / Double(allN) * 100).rounded()))%")
            Group {
                if let n = engine.nextOccurrence(now: now) {
                    Text("\(allKept) of \(allN) kept this week. Next: \(n.start.formatted(date: .omitted, time: .shortened)).")
                } else {
                    Text("\(allKept) of \(allN) kept this week.")
                }
            }
            .font(.system(size: 16)).foregroundStyle(WL.ink2).frame(maxWidth: .infinity).multilineTextAlignment(.center).padding(.top, 10)
        }
    }

    private func dayCell(_ day: Date, today: Date, cal: Calendar) -> some View {
        let win = DateInterval(start: day, duration: 86_400)
        let recs = engine.attendance.filter { win.contains($0.scheduledStart) && $0.category != .bedtime && $0.outcome != .unverified }
        let sessions = FocusManager.shared.history.filter { win.contains($0.start) }
        let sleeps = SleepPlan.bedtimes(for: engine.schedules, from: day.addingTimeInterval(-86_400), to: win.end, calendar: cal)
            .filter { $0.wake > day && $0.bedtime < win.end && $0.bedtime < Date() }.map { (start: $0.bedtime, end: $0.wake) }
        var arcs: [(Date, Date, MiniDial.Mark)] = recs.map { r in
            (r.scheduledStart, r.scheduledStart.addingTimeInterval(30 * 60), r.outcome == .atDesk ? .kept : r.outcome == .missed ? .missed : .override)
        }
        arcs += sessions.map { ($0.start, $0.endedEarlyAt ?? $0.end, $0.kept ? .kept : .override) }
        let n = recs.count + sessions.count
        let k = recs.filter { $0.outcome == .atDesk }.count + sessions.filter(\.kept).count
        let isToday = day == today
        return VStack(spacing: 4) {
            MiniDial(sleeps: sleeps, arcs: arcs, window: win)
            Text(day.formatted(.dateTime.weekday(.abbreviated).day()))
                .font(.system(size: 13)).foregroundStyle(isToday ? WL.ink : WL.ink2)
            Text(n == 0 ? "Rest day" : isToday ? "\(k) of \(n) so far" : "\(k) of \(n) kept")
                .font(.system(size: 11)).foregroundStyle(WL.ink2)
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            legendItem(Capsule().fill(WL.sleep).frame(width: 14, height: 5), "Sleep")
            legendItem(Circle().fill(WL.kept).frame(width: 9, height: 9), "Kept")
            legendItem(Circle().stroke(WL.missed, style: StrokeStyle(lineWidth: 1.5, dash: [2, 2])).frame(width: 9, height: 9), "Missed")
            legendItem(Circle().stroke(WL.ink2, lineWidth: 1.5).frame(width: 9, height: 9), "Override / early exit")
        }
    }

    private func legendItem(_ glyph: some View, _ t: String) -> some View {
        HStack(spacing: 5) { glyph; Text(t).font(.system(size: 11)).foregroundStyle(WL.ink2) }
    }

    private func statRow(_ title: String, _ detail: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.system(size: 17)).foregroundStyle(WL.ink)
                Text(detail).font(.system(size: 13)).foregroundStyle(WL.ink2)
            }
            Spacer()
            Text(value).font(.system(size: 17, weight: .semibold)).foregroundStyle(WL.ink).monospacedDigit()
        }
        .padding(.vertical, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(WL.hairline).frame(height: 1) }
    }
}
