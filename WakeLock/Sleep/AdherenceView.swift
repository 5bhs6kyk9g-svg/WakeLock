// Monthly adherence, Figma concept 07A "Month grid": a calendar of status dots, streak and month
// tiles, outcome counts and average time to complete. Rules: Shared/Core/Adherence.swift.
import SwiftUI

/// Design tokens. v1.4 "Lock In" monochrome (Figma UbA3K4rpzwdduaT1AcSQWE, Direction 2):
/// near-black, warm off-white ink, ivory accent, SF Pro everywhere except editorial quotes.
/// (Light values equal dark: the app forces dark appearance.)
enum WL {
    static let bg = Color(light: 0x0A0A0B, dark: 0x0A0A0B)
    static let surface = Color(light: 0x141416, dark: 0x141416)       // surface/1
    static let surface2 = Color(light: 0x1C1C1F, dark: 0x1C1C1F)      // surface/2
    static let surface3 = Color(light: 0x28282C, dark: 0x28282C)      // surface/3 (active tab)
    static let hairline = Color(light: 0x2A2A2E, dark: 0x2A2A2E)      // border/subtle
    static let borderStrong = Color(light: 0x626269, dark: 0x626269)
    static let ink = Color(light: 0xF2EFE9, dark: 0xF2EFE9)
    static let ink2 = Color(light: 0xA19D96, dark: 0xA19D96)
    static let ink3 = Color(light: 0x7C7872, dark: 0x7C7872)
    static let accent = Color(light: 0xE9E1D0, dark: 0xE9E1D0)        // ivory
    static let accentHi = Color(light: 0xF2EFE9, dark: 0xF2EFE9)
    static let sleep = Color(light: 0x6C6C78, dark: 0x6C6C78)         // dial sleep arc
    static let windDown = Color(light: 0x3A3A41, dark: 0x3A3A41)
    static let kept = Color(light: 0xCFC7B6, dark: 0xCFC7B6)          // dial commitment arcs
    static let success = Color(light: 0x86AE8A, dark: 0x86AE8A)
    static let missed = Color(light: 0xC0584A, dark: 0xC0584A)
    static let overridden = Color(light: 0x9C8FC4, dark: 0x9C8FC4)
    static let cardRadius: CGFloat = 22

    /// Headings use SF Pro (the design's type); name kept so existing call sites compile.
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight) }
    /// Editorial serif (Newsreader in Figma; New York here) for Stoic quotes only.
    static func editorial(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .serif) }
}

extension Color {
    init(light: UInt32, dark: UInt32) {
        func c(_ v: UInt32) -> UIColor {
            UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        }
        self.init(UIColor { $0.userInterfaceStyle == .dark ? c(dark) : c(light) })
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 18
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).fill(WL.surface))
            .overlay(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).strokeBorder(WL.hairline, lineWidth: 1))
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color = .secondary
    var body: some View {
        Text(text.uppercased()).font(.system(size: 12, weight: .semibold)).tracking(1.6).foregroundStyle(color)
    }
}

extension DayStatus {
    var color: Color {
        switch self {
        case .success: return WL.success
        case .missed: return WL.missed
        case .overridden: return WL.overridden
        case .unverified: return Color.secondary
        case .pending: return Color.secondary.opacity(0.35)
        case .future: return Color.secondary.opacity(0.2)
        case .unscheduled: return Color.secondary.opacity(0.5)
        }
    }
    var label: String {
        switch self {
        case .success: return "Done"
        case .missed: return "Missed"
        case .overridden: return "Override"
        case .unverified: return "Unverified"
        case .pending: return "Today"
        case .unscheduled: return "Off"
        case .future: return "Ahead"
        }
    }
}

/// One status dot: filled (done / missed), ring (override), dashed ring (unverified),
/// tiny dot (nothing scheduled), dim dot (ahead / today pending).
struct DayDot: View {
    let status: DayStatus
    var size: CGFloat = 9
    var body: some View {
        switch status {
        case .success, .missed:
            Circle().fill(status.color).frame(width: size, height: size)
        case .overridden:
            Circle().strokeBorder(status.color, lineWidth: size * 0.22).frame(width: size, height: size)
        case .unverified:
            Circle().strokeBorder(status.color, style: StrokeStyle(lineWidth: 1, dash: [1.5, 1.5])).frame(width: size, height: size)
        case .unscheduled:
            Circle().fill(status.color).frame(width: size * 0.33, height: size * 0.33).frame(width: size, height: size)
        case .pending, .future:
            Circle().fill(status.color).frame(width: size * 0.85, height: size * 0.85).frame(width: size, height: size)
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
        let work = Adherence.stats(records, category: .work, year: comps.year!, month: comps.month!, today: today, calendar: cal)
        let wake = Adherence.stats(records, category: .wake, year: comps.year!, month: comps.month!, today: today, calendar: cal)

        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                Picker("Show", selection: $category) {
                    Text("Overall").tag(AdherenceCategory?.none)
                    ForEach([AdherenceCategory.wake, .bedtime, .work]) { Text($0.title).tag(Optional($0)) }
                }
                .pickerStyle(.segmented)

                Card(padding: 14) { calendarGrid(sums, today: today) }

                HStack(spacing: 10) {
                    tile("\(stats.currentStreak)", "Streak")
                    tile("\(stats.longestStreak)", "Best")
                    tile(stats.monthRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "–", "This month")
                }

                Card {
                    HStack {
                        count(stats.successDays, "Successful", .success)
                        count(stats.missedDays, "Missed", .missed)
                        count(stats.overriddenDays, "Overridden", .overridden)
                    }
                }

                if work.averageSecondsToComplete != nil || wake.averageSecondsToComplete != nil {
                    Card(padding: 0) {
                        VStack(spacing: 0) {
                            if let s = work.averageSecondsToComplete {
                                timeRow(icon: "laptopcomputer", text: "Avg \(Self.duration(s)) to desk", tag: "Work Lock")
                            }
                            if work.averageSecondsToComplete != nil && wake.averageSecondsToComplete != nil {
                                Divider().padding(.leading, 18)
                            }
                            if let s = wake.averageSecondsToComplete {
                                timeRow(icon: "sun.max.fill", text: "Avg \(Self.duration(s)) to I'M UP", tag: "Wake")
                            }
                        }
                    }
                }

                legend

                NavigationLink { AttendanceView() } label: {
                    HStack {
                        Text("All records")
                        Spacer()
                        Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
                    }
                    .padding(.horizontal, 18).padding(.vertical, 14)
                    .background(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).fill(WL.surface))
                    .overlay(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).strokeBorder(WL.hairline, lineWidth: 1))
                }
                .buttonStyle(.plain)

                Text("A day counts when every commitment on it was completed. Bedtime counts only from a check-in or Apple Health in-bed data, never from your phone being locked. Days with nothing scheduled, and unverified bedtimes, don't break a streak.")
                    .font(.footnote).foregroundStyle(WL.ink3)
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 32)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .background(WL.bg.ignoresSafeArea())
        .navigationTitle("Consistency")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(month.formatted(.dateTime.month(.wide))).font(WL.serif(34)).foregroundStyle(WL.ink)
            Text(month.formatted(.dateTime.year())).font(WL.serif(20)).foregroundStyle(WL.ink3)
            Spacer()
            Button { shift(-1) } label: { Image(systemName: "chevron.left").frame(width: 32, height: 32) }
                .accessibilityLabel("Previous month")
            Button { shift(1) } label: { Image(systemName: "chevron.right").frame(width: 32, height: 32) }
                .accessibilityLabel("Next month")
        }
        .font(.body.weight(.semibold))
        .padding(.top, 4)
    }

    private func calendarGrid(_ sums: [DaySummary], today: DayStamp) -> some View {
        let first = sums.first.flatMap { cal.date(from: DateComponents(year: $0.day.year, month: $0.day.month, day: 1)) } ?? Date()
        let lead = (cal.component(.weekday, from: first) + 5) % 7      // Monday-first
        let cols = Array(repeating: GridItem(.flexible(), spacing: 2), count: 7)
        return LazyVGrid(columns: cols, spacing: 6) {
            ForEach(Weekday.mondayFirst) { Text($0.initial).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).padding(.bottom, 4) }
            ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 44) }
            ForEach(sums) { d in
                let s = d.status(category)
                let isToday = d.day == today
                VStack(spacing: 6) {
                    Text("\(d.day.day)")
                        .font(.subheadline.weight(isToday ? .bold : .regular))
                        .foregroundStyle(s == .future ? .secondary : .primary)
                    DayDot(status: s, size: 9)
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(isToday ? WL.surface2 : .clear))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(d.day.day): \(s.label)")
            }
        }
    }

    private func tile(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(WL.serif(30)).monospacedDigit().foregroundStyle(WL.ink).lineLimit(1).minimumScaleFactor(0.6)
            Text(label.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(1.2).foregroundStyle(WL.ink3).lineLimit(1)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).fill(WL.surface))
        .overlay(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).strokeBorder(WL.hairline, lineWidth: 1))
    }

    private func count(_ n: Int, _ label: String, _ status: DayStatus) -> some View {
        VStack(spacing: 4) {
            HStack(spacing: 6) {
                DayDot(status: status, size: 8)
                Text("\(n)").font(WL.serif(24)).monospacedDigit().foregroundStyle(WL.ink)
            }
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }

    private func timeRow(icon: String, text: String, tag: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(WL.accent).frame(width: 22)
            Text(text).font(.body.weight(.medium))
            Spacer()
            Text(tag).font(.subheadline).foregroundStyle(.secondary)
        }
        .padding(.horizontal, 18).padding(.vertical, 14)
    }

    private var legend: some View {
        let items: [DayStatus] = [.success, .missed, .overridden, .unverified, .unscheduled, .future]
        return LazyVGrid(columns: [GridItem(.adaptive(minimum: 86), alignment: .leading)], alignment: .leading, spacing: 6) {
            ForEach(items, id: \.self) { s in
                HStack(spacing: 5) { DayDot(status: s, size: 8); Text(s.label) }
            }
        }
        .font(.caption).foregroundStyle(.secondary)
    }

    static func duration(_ s: Int) -> String { s >= 60 ? "\(s / 60)m \(s % 60)s" : "\(s)s" }

    private func shift(_ n: Int) { month = cal.date(byAdding: .month, value: n, to: month) ?? month }
}
