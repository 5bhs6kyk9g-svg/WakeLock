// Sleep record / adherence detail (Figma 86:542, opened from the Home streak card): Both /
// Bedtime / Wake-up, separate bed and wake streaks, on-time rate, average times, this week, a
// month calendar with a moon and a sun dot per day, legend, all records.
// Rules: Shared/Core/Adherence.swift. Bedtime is verified only from Apple Health (no check-in).
import SwiftUI

extension DayStatus {
    var color: Color {
        switch self {
        case .success: return .statusArmed
        case .missed: return .statusCritical
        case .overridden: return .statusWarning
        case .unverified: return .textTertiary
        case .rest, .skipped: return .textQuaternary
        case .pending: return .textQuaternary
        case .unscheduled, .future: return .clear
        }
    }
    var label: String {
        switch self {
        case .success: return "Kept"
        case .missed: return "Missed"
        case .overridden: return "Overridden"
        case .unverified: return "Not verified"
        case .rest: return "Rest day"
        case .skipped: return "Skipped"
        case .pending: return "Today"
        case .unscheduled: return "Nothing scheduled"
        case .future: return "Upcoming"
        }
    }
}

struct AdherenceView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var category: AdherenceCategory?
    @State private var month = Date()
    private var cal: Calendar { .autoupdatingCurrent }

    var body: some View {
        let comps = cal.dateComponents([.year, .month], from: month)
        let now = Date()
        let today = DayStamp(now, calendar: cal)
        let days = Adherence.days(year: comps.year!, month: comps.month!, calendar: cal)
        let records = engine.attendance
        let sums = Adherence.summaries(records, days: days, today: today, calendar: cal)
        let stats = Adherence.stats(records, category: category, year: comps.year!, month: comps.month!, today: today, calendar: cal)
        let bed = Adherence.streaks(records, category: .bedtime, today: today, calendar: cal)
        let wake = Adherence.streaks(records, category: .wake, today: today, calendar: cal)
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                HStack(spacing: 8) {
                    SegmentButton(title: "Both", selected: category == nil) { category = nil }
                    SegmentButton(title: "Bedtime", selected: category == .bedtime) { category = .bedtime }
                    SegmentButton(title: "Wake-up", selected: category == .wake) { category = .wake }
                }
                HStack(alignment: .top, spacing: 12) {
                    if category != .wake {
                        statTile("Bed streak", "\(bed.current)", bed.current == 1 ? "night · best \(bed.longest)" : "nights · best \(bed.longest)")
                    }
                    if category != .bedtime {
                        statTile("Wake streak", "\(wake.current)", wake.current == 1 ? "morning · best \(wake.longest)" : "mornings · best \(wake.longest)")
                    }
                    statTile("On time", stats.monthRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–", "this month")
                }
                averages
                VStack(alignment: .leading, spacing: 12) {
                    Eyebrow(text: "This week", color: .textSecondary)
                    let week = WeekDots.days(now: now, calendar: cal)
                    WeekDots(summaries: Adherence.summaries(records, days: week, today: today, calendar: cal), today: today)
                }
                VStack(alignment: .leading, spacing: 12) {
                    monthHeader
                    calendarGrid(sums, today: today)
                    legend
                }
                VStack(alignment: .leading, spacing: 0) {
                    row("Kept days", "\(stats.successDays)")
                    row("Missed days", "\(stats.missedDays)")
                    row("Overridden days", "\(stats.overriddenDays)")
                    row("Not verified", "\(stats.unverifiedDays)")
                    if let s = stats.averageSecondsToComplete, category != .bedtime {
                        row(category == .work ? "Avg. time to desk" : "Avg. time to I'M UP", "\(s / 60)m \(s % 60)s")
                    }
                    NavigationLink { AttendanceView() } label: {
                        HStack {
                            Text("All records").foregroundStyle(Color.textPrimary)
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(Color.textTertiary)
                        }
                        .frame(minHeight: 48)
                    }
                }
                Text("Bedtime counts only from Apple Health sleep data: asleep or in bed by bedtime + 15 min is on time. Without Health data a night is “Not verified”, which never breaks a streak. Wake-ups count when you hold I'M UP. Bed and wake streaks are separate.")
                    .font(.footnote).foregroundStyle(Color.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, WL.margin)
            .padding(.vertical, 20)
        }
        .background(Color.bgBase.ignoresSafeArea())
        .navigationTitle("Sleep record")
        .navigationBarTitleDisplayMode(.inline)
        .preferredColorScheme(.dark)
    }

    private func statTile(_ title: String, _ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(text: title, color: .textSecondary)
            Text(value).font(.system(size: 34, weight: .thin)).monospacedDigit().foregroundStyle(Color.textPrimary)
            Text(caption).font(.caption).foregroundStyle(Color.textTertiary).lineLimit(2)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.bgRaised))
        .accessibilityElement(children: .combine)
    }

    /// Average asleep time (Health-verified nights) and average I'M UP time, this month.
    @ViewBuilder
    private var averages: some View {
        let comps = cal.dateComponents([.year, .month], from: month)
        let inMonth = engine.attendance.filter {
            let d = Adherence.day(of: $0, calendar: cal)
            return d.year == comps.year && d.month == comps.month
        }
        let bedTimes = inMonth.filter { $0.category == .bedtime && $0.method == .health }.compactMap(\.endedAt)
        let wakeTimes = inMonth.filter { $0.category == .wake && $0.outcome == .atDesk }.compactMap(\.endedAt)
        HStack(spacing: 12) {
            if category != .wake { avgTile("Avg. asleep", Self.averageClock(bedTimes, calendar: cal, aroundMidnight: true)) }
            if category != .bedtime { avgTile("Avg. up", Self.averageClock(wakeTimes, calendar: cal, aroundMidnight: false)) }
        }
    }

    private func avgTile(_ title: String, _ value: String?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Eyebrow(text: title, color: .textSecondary)
            Text(value ?? "–").font(.title2.weight(.light)).monospacedDigit().foregroundStyle(Color.textPrimary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    /// Mean clock time; bedtimes are averaged around midnight (23:50 and 00:10 → 00:00).
    static func averageClock(_ dates: [Date], calendar: Calendar, aroundMidnight: Bool) -> String? {
        guard !dates.isEmpty else { return nil }
        let mins = dates.map { d -> Int in
            let c = calendar.dateComponents([.hour, .minute], from: d)
            var m = (c.hour ?? 0) * 60 + (c.minute ?? 0)
            if aroundMidnight && m < 12 * 60 { m += 1440 }
            return m
        }
        let avg = mins.reduce(0, +) / mins.count
        return ClockTime(minutes: avg).display
    }

    private func row(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).foregroundStyle(Color.textPrimary)
            Spacer()
            Text(value).monospacedDigit().foregroundStyle(Color.textSecondary)
        }
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.lineHairline).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }

    private var monthHeader: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }
                .buttonStyle(.plain).foregroundStyle(Color.textSecondary)
                .accessibilityLabel("Previous month")
            Spacer()
            Text(month.formatted(.dateTime.month(.wide).year())).font(.headline).foregroundStyle(Color.textPrimary)
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }
                .buttonStyle(.plain).foregroundStyle(Color.textSecondary)
                .accessibilityLabel("Next month")
        }
    }

    private func calendarGrid(_ sums: [DaySummary], today: DayStamp) -> some View {
        let first = sums.first.flatMap { cal.date(from: DateComponents(year: $0.day.year, month: $0.day.month, day: 1)) } ?? Date()
        let lead = (cal.component(.weekday, from: first) + 5) % 7      // Monday-first
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(Weekday.mondayFirst) { Text($0.initial).font(.caption2.weight(.semibold)).foregroundStyle(Color.textTertiary) }
            ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 36) }
            ForEach(sums) { d in
                VStack(spacing: 4) {
                    Text("\(d.day.day)").font(.caption2)
                        .foregroundStyle(d.day == today ? Color.ember : (d.overall == .future ? Color.textQuaternary : Color.textSecondary))
                    HStack(spacing: 3) {
                        if category != .wake { DayDot(status: d.status(.bedtime), isToday: d.day == today, size: 6) }
                        if category != .bedtime { DayDot(status: d.status(.wake), isToday: d.day == today, size: 6) }
                    }
                }
                .frame(height: 36)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(d.day.day): bedtime \(d.status(.bedtime).label), wake-up \(d.status(.wake).label)")
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            ForEach([DayStatus.success, .missed, .overridden, .unverified], id: \.self) { s in
                HStack(spacing: 4) { DayDot(status: s, size: 7); Text(s.label) }
            }
        }
        .font(.caption2).foregroundStyle(Color.textTertiary)
        .accessibilityElement(children: .combine)
    }

    private func shift(_ n: Int) { month = cal.date(byAdding: .month, value: n, to: month) ?? month }
}
