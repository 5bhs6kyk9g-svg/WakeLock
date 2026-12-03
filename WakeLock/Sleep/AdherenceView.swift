// Monthly adherence: a calendar of small dots, streaks and month statistics. Functional
// placeholder layout on the Signature tokens; the polished design waits for Figma approval. Rules: Shared/Core/Adherence.swift.
import SwiftUI

extension DayStatus {
    var color: Color {
        switch self {
        case .success: return .statusArmed
        case .missed: return .statusCritical
        case .overridden: return .statusWarning
        case .unverified: return .textTertiary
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
        let today = DayStamp(Date(), calendar: cal)
        let days = Adherence.days(year: comps.year!, month: comps.month!, calendar: cal)
        let records = engine.attendance
        let sums = Adherence.summaries(category.map { c in records.filter { $0.category == c } } ?? records,
                                       days: days, today: today, calendar: cal)
        let stats = Adherence.stats(records, category: category, year: comps.year!, month: comps.month!, today: today, calendar: cal)
        List {
            Section {
                Picker("Show", selection: $category) {
                    Text("All").tag(AdherenceCategory?.none)
                    ForEach(AdherenceCategory.allCases) { Text($0.title).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(stats.currentStreak)").font(.system(size: 44, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text(stats.currentStreak == 1 ? "day streak" : "day streak").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(stats.monthRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–")
                            .font(.system(size: 28, weight: .semibold, design: .rounded)).monospacedDigit()
                        Text("this month").font(.caption).foregroundStyle(.secondary)
                    }
                }
                monthHeader
                calendarGrid(sums)
                legend
            }
            Section("This month") {
                LabeledContent("Kept days", value: "\(stats.successDays)")
                LabeledContent("Missed days", value: "\(stats.missedDays)")
                LabeledContent("Overridden days", value: "\(stats.overriddenDays)")
                LabeledContent("Not verified", value: "\(stats.unverifiedDays)")
                LabeledContent("Longest streak", value: "\(stats.longestStreak) days")
                if let s = stats.averageSecondsToComplete {
                    LabeledContent(category == .work ? "Avg. time to desk" : "Avg. time to complete", value: "\(s / 60)m \(s % 60)s")
                }
            }
            Section {
                NavigationLink("All records") { AttendanceView() }
            } footer: {
                Text("A day is kept when every commitment on it was completed. Bedtime counts from a check-in or Apple Health in-bed data, never from your phone being locked. Days with nothing scheduled, and unverified bedtimes, don't break a streak.")
            }
        }
        .navigationTitle("Consistency")
        .wlForm()
    }

    private var monthHeader: some View {
        HStack {
            Button { shift(-1) } label: { Image(systemName: "chevron.left") }.buttonStyle(.borderless)
            Spacer()
            Text(month.formatted(.dateTime.month(.wide).year())).font(.headline)
            Spacer()
            Button { shift(1) } label: { Image(systemName: "chevron.right") }.buttonStyle(.borderless)
        }
    }

    private func calendarGrid(_ sums: [DaySummary]) -> some View {
        let first = sums.first.flatMap { cal.date(from: DateComponents(year: $0.day.year, month: $0.day.month, day: 1)) } ?? Date()
        let lead = (cal.component(.weekday, from: first) + 5) % 7      // Monday-first
        let cols = Array(repeating: GridItem(.flexible(), spacing: 4), count: 7)
        return LazyVGrid(columns: cols, spacing: 10) {
            ForEach(Weekday.mondayFirst) { Text($0.initial).font(.caption2).foregroundStyle(.secondary) }
            ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 30) }
            ForEach(sums) { d in
                VStack(spacing: 3) {
                    Text("\(d.day.day)").font(.caption2).foregroundStyle(d.overall == .future ? .tertiary : .secondary)
                    Circle()
                        .fill(d.status(category).color)
                        .overlay(Circle().stroke(Color.lineStrong.opacity(d.status(category) == .unscheduled ? 0.25 : 0), lineWidth: 1))
                        .frame(width: 9, height: 9)
                }
                .frame(height: 30)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(d.day.day): \(d.status(category).label)")
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            ForEach([DayStatus.success, .missed, .overridden, .unverified], id: \.self) { s in
                HStack(spacing: 4) { Circle().fill(s.color).frame(width: 7, height: 7); Text(s.label) }
            }
        }
        .font(.caption2).foregroundStyle(.secondary)
    }

    private func shift(_ n: Int) { month = cal.date(byAdding: .month, value: n, to: month) ?? month }
}
