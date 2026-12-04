// Direction 2 · Progress tab root (Figma page 06: 5a Week 55:803, 5b Month 55:933, 5c Week on
// SE 375 55:1112; D1 P1–P5 54:3609 … 54:4079 reused per the shared-screens board 55:4954).
//
// Evidence only, from the EXISTING ledger (`engine.attendance`) and the EXISTING streak rules
// (`Adherence`, unchanged): wake = I'M UP hold (observed), bedtime = Apple Health (observed) or
// not verified, Desk = confirmed on Mac / I'M HERE (observed), emergencies recorded. Every figure
// carries its evidence label. Never "time worked", never "slept", never "failed".
// Logic: Shared/Core/D2/ProgressModel.swift + ProgressEveningReview.swift (unit-tested).
//
// Shell: tab root of `.progress` inside its NavigationStack:
//     D2ProgressView(now: now, path: $progressPath)
//         .navigationDestination(for: D2Route.self, destination: destination)
// It pushes `.settings`, `.adherence` (existing sleep record) and `.attendance` (existing Desk
// Lock history) on `path`, and presents the Evening review sheet itself.
import SwiftUI

struct D2ProgressView: View {
    let now: Date
    @Binding var path: [D2Route]

    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var reviews = EveningReviewStore.shared
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @State private var period: Period = .week
    /// Months back from the current one (0 = this month).
    @State private var monthOffset = 0
    @State private var reviewTarget: ReviewTarget?
    @State private var confirmDeleteAll = false
    @State private var showsMeasure = false

    enum Period: Hashable { case week, month }
    struct ReviewTarget: Identifiable { let day: DayStamp; var id: String { "\(day.year)-\(day.month)-\(day.day)" } }

    private var cal: Calendar { .autoupdatingCurrent }
    private var prefersList: Bool {
        DialListModel.prefersList(isAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize, isVoiceOverRunning: voiceOver)
    }

    var body: some View {
        let context = D2EngineAdapter.progressContext(engine, now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                D2Header(eyebrow: "Evidence", title: "Progress", openSettings: { path.append(.settings) })
                LISegmented([(value: Period.week, title: "Week"), (value: Period.month, title: "Month")], selection: $period)
                switch period {
                case .week: weekSection(context)
                case .month: monthSection(context)
                }
                eveningReviewSection
                measureSection
                links
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .toolbar(.hidden, for: .navigationBar)
        .liScreen()
        .sheet(item: $reviewTarget) { t in
            D2EveningReviewSheet(day: t.day, now: now) { reviewTarget = nil }
        }
        .confirmationDialog("Delete all evening reviews?", isPresented: $confirmDeleteAll, titleVisibility: .visible) {
            Button("Delete all", role: .destructive) { reviews.deleteAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("They are removed from this iPhone. Your commitment records are not affected.")
        }
    }

    // MARK: Week (5a / 5c)

    @ViewBuilder
    private func weekSection(_ context: ProgressContext) -> some View {
        let week = ProgressModel.week(records: engine.attendance, now: now, calendar: cal,
                                      style: D2EngineAdapter.clockStyle, context: context)
        VStack(alignment: .leading, spacing: LI.Space.s16) {
            Text(week.rangeLabel).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                .accessibilityAddTraits(.isHeader)
            if week.isEmpty {
                emptyState(context)
            } else if prefersList {
                accessibleWeek(week)
            } else {
                // Four per row on every width (393 and SE 375, 5c); dials scale with the column.
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: LI.Space.s8), count: 4),
                          alignment: .center, spacing: LI.Space.s16) {
                    ForEach(week.days) { day in dayCell(day) }
                }
                D2ProgressLegend()
            }
        }
        if !week.rows.isEmpty {
            metricList(week.rows)
        }
        if context.hasSleepSchedules && !context.healthEnabled {
            note(ProgressModel.healthOffNote)
        }
        if !week.isEmpty {
            Text(week.footer)
                .liFont(.callout)
                .foregroundStyle(LI.Colors.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
        }
        if !week.exceptions.isEmpty {
            VStack(alignment: .leading, spacing: LI.Space.s8) {
                Text("Exceptions").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(week.exceptions) { e in
                        VStack(alignment: .leading, spacing: LI.Space.s2) {
                            Text(e.title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                            Text(e.detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        }
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, minHeight: LI.Space.hit, alignment: .leading)
                        .padding(.vertical, LI.Space.s8)
                        .accessibilityElement(children: .combine)
                        if e.id != week.exceptions.last?.id { divider }
                    }
                }
            }
        }
    }

    private func dayCell(_ day: ProgressDay) -> some View {
        VStack(spacing: LI.Space.s4) {
            D2ProgressDayDial(day: day, size: 72)
                .frame(maxWidth: .infinity)
            Text(day.shortTitle)
                .liFont(.caption)
                .fontWeight(day.isToday ? .semibold : .regular)
                .foregroundStyle(day.isToday ? LI.Colors.textPrimary : LI.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            Text(day.countLabel)
                .font(.caption2)
                .foregroundStyle(LI.Colors.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
            if let s = day.secondaryLabel {
                Text(s).font(.caption2).foregroundStyle(LI.Colors.textTertiary).lineLimit(1).minimumScaleFactor(0.8)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.accessibilityLabel)
    }

    /// DialAccessibility pattern: an ordered list, newest day first.
    private func accessibleWeek(_ week: ProgressWeek) -> some View {
        VStack(spacing: 0) {
            ForEach(ProgressModel.accessibleList(week)) { row in
                VStack(alignment: .leading, spacing: LI.Space.s2) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(row.time).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                        Spacer(minLength: LI.Space.s8)
                        if !row.trailing.isEmpty {
                            Text(row.trailing).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        }
                    }
                    Text(row.title).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, minHeight: LI.Space.hit, alignment: .leading)
                .padding(.vertical, LI.Space.s8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(row.accessibilityLabel)
                divider
            }
        }
    }

    private func emptyState(_ context: ProgressContext) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text("No records yet").liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
            Text(context.hasWakeSchedules
                 ? "Your first morning appears here after you hold I'M UP. Bedtimes appear when Apple Health has sleep data for the night."
                 : "Set a wake time in Plan. Each morning you hold I'M UP is recorded here.")
                .liFont(.callout)
                .foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(LI.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
            .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }

    // MARK: Month (5b)

    @ViewBuilder
    private func monthSection(_ context: ProgressContext) -> some View {
        let today = DayStamp(now, calendar: cal)
        let ym = ProgressModel.shift(year: today.year, month: today.month, by: -monthOffset)
        let month = ProgressModel.month(year: ym.year, month: ym.month, records: engine.attendance, now: now,
                                        calendar: cal, context: context)
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            HStack(spacing: 0) {
                Text(month.title).liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: LI.Space.s8)
                monthButton("chevron.left", label: "Previous month", enabled: month.canGoBack) { monthOffset += 1 }
                monthButton("chevron.right", label: "Next month", enabled: month.canGoForward) { monthOffset = max(0, monthOffset - 1) }
            }
            if month.isEmpty {
                emptyState(context)
            } else if prefersList {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(month.cells.filter { $0.day != nil && !$0.isFuture }.reversed())) { c in
                        Text(c.accessibilityLabel)
                            .liFont(.callout)
                            .foregroundStyle(LI.Colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: LI.Space.hit, alignment: .leading)
                        divider
                    }
                }
            } else {
                heatmap(month)
                heatLegend
            }
        }
        if !month.rows.isEmpty { metricList(month.rows) }
        if context.hasSleepSchedules && !context.healthEnabled { note(ProgressModel.healthOffNote) }
        if !month.streaks.isEmpty {
            VStack(alignment: .leading, spacing: LI.Space.s8) {
                Text("Streaks · kept separately").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    .accessibilityAddTraits(.isHeader)
                VStack(spacing: 0) {
                    ForEach(month.streaks) { s in
                        row(title: s.title, detail: s.detail, value: s.value,
                            label: "\(s.title) streak. \(s.value). \(s.detail)")
                        if s.id != month.streaks.last?.id { divider }
                    }
                }
                if let n = month.streakNote {
                    Text(n).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
            }
        }
    }

    private func monthButton(_ symbol: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.body.weight(.medium))
                .foregroundStyle(enabled ? LI.Colors.textPrimary : LI.Colors.textTertiary)
                .frame(width: LI.Space.hit, height: LI.Space.hit)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func heatmap(_ month: ProgressMonth) -> some View {
        let columns = Array(repeating: GridItem(.flexible(), spacing: LI.Space.s4), count: 7)
        return LazyVGrid(columns: columns, spacing: LI.Space.s4) {
            ForEach(Array(month.weekdayHeaders.enumerated()), id: \.offset) { _, h in
                Text(h).liFont(.caption).foregroundStyle(LI.Colors.textTertiary).accessibilityHidden(true)
            }
            ForEach(month.cells) { c in
                heatCell(c)
            }
        }
    }

    @ViewBuilder
    private func heatCell(_ c: ProgressMonthCell) -> some View {
        if let d = c.day {
            ZStack(alignment: .topTrailing) {
                Group {
                    if let level = c.level {
                        RoundedRectangle(cornerRadius: LI.Radius.sm, style: .continuous)
                            .fill(LI.Colors.textPrimary.opacity(level.opacity))
                    } else {
                        RoundedRectangle(cornerRadius: LI.Radius.sm, style: .continuous)
                            .strokeBorder(c.isFuture ? LI.Colors.borderSubtle : LI.Colors.borderStrong.opacity(0.6),
                                          lineWidth: LI.Stroke.hairline)
                    }
                }
                .overlay {
                    Text("\(d.day)")
                        .liFont(.caption)
                        .foregroundStyle((c.level?.isDark ?? false) ? LI.Colors.textInverse
                                         : (c.isFuture ? LI.Colors.textTertiary : LI.Colors.textPrimary))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                if c.hasException {
                    Circle()
                        .strokeBorder((c.level?.isDark ?? false) ? LI.Colors.textInverse : LI.Colors.textPrimary, lineWidth: 1.5)
                        .frame(width: 7, height: 7)
                        .padding(5)
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .overlay {
                if c.isToday {
                    RoundedRectangle(cornerRadius: LI.Radius.sm + 2, style: .continuous)
                        .strokeBorder(LI.Colors.accent, lineWidth: LI.Stroke.control)
                        .padding(-2)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(c.accessibilityLabel)
        } else {
            Color.clear.aspectRatio(1, contentMode: .fit).accessibilityHidden(true)
        }
    }

    private var heatLegend: some View {
        VStack(alignment: .leading, spacing: LI.Space.s4) {
            HStack(spacing: LI.Space.s8) {
                Text("Fewer kept").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                HStack(spacing: 3) {
                    ForEach(ProgressHeatLevel.allCases, id: \.self) { l in
                        RoundedRectangle(cornerRadius: 3).fill(LI.Colors.textPrimary.opacity(l.opacity)).frame(width: 14, height: 14)
                    }
                }
                Text("All kept").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            }
            HStack(spacing: LI.Space.s12) {
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3).strokeBorder(LI.Colors.borderStrong, lineWidth: 1).frame(width: 14, height: 14)
                    Text("Nothing recorded").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
                HStack(spacing: 5) {
                    Circle().strokeBorder(LI.Colors.textPrimary, lineWidth: 1.5).frame(width: 7, height: 7)
                    Text("Missed or emergency").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
            }
            Text("Shade = kept ÷ resolved that day. Not-verified nights are left out.")
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Legend. Darker means more commitments kept that day, out of those resolved. An outlined day has nothing recorded. A small ring marks a missed commitment or an emergency. Not-verified nights are left out.")
    }

    // MARK: Evening review (D1 P5)

    private var eveningReviewSection: some View {
        let today = DayStamp(now, calendar: cal)
        let tonight = reviews.review(for: today)
        let past = reviews.book.entries.filter { $0.day != today }.prefix(7)
        return VStack(alignment: .leading, spacing: LI.Space.s12) {
            Text("Evening review").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                .accessibilityAddTraits(.isHeader)
            Text(EveningReviewBook.ownerLine)
                .liFont(.editorial)
                .foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            if let t = tonight {
                Text(t.line.isEmpty ? "Saved tonight." : "Saved tonight. Tomorrow: \(t.line)")
                    .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Three short prompts and one line for tomorrow. Never scored.")
                    .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            LIButton(tonight == nil ? "Start evening review" : "Edit tonight's review", icon: .moon, variant: .secondary) {
                reviewTarget = ReviewTarget(day: today)
            }
            if !past.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(past)) { r in
                        HStack(alignment: .center, spacing: LI.Space.s8) {
                            VStack(alignment: .leading, spacing: LI.Space.s2) {
                                Text(ProgressModel.shortTitle(r.day, calendar: cal)).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                                Text(r.line.isEmpty ? "No line written" : r.line)
                                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            .accessibilityElement(children: .combine)
                            Spacer(minLength: LI.Space.s8)
                            Button { reviews.delete(day: r.day) } label: {
                                Image(systemName: "trash")
                                    .foregroundStyle(LI.Colors.textSecondary)
                                    .frame(width: LI.Space.hit, height: LI.Space.hit)
                                    .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Delete review for \(ProgressModel.longTitle(r.day, calendar: cal))")
                        }
                        .padding(.vertical, LI.Space.s4)
                        if r.id != past.last?.id { divider }
                    }
                }
            }
            if !reviews.book.entries.isEmpty {
                LITextButton("Delete all reviews", tone: .critical) { confirmDeleteAll = true }
            }
            Text(EveningReviewBook.privacyNote)
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(LI.Space.s16)
        .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(LI.Colors.surface1))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
            .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
    }

    // MARK: How we measure (evidence legend, NAVIGATION C)

    private var measureSection: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Button {
                showsMeasure.toggle()
            } label: {
                HStack {
                    Text("How we measure").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    Spacer()
                    Image(systemName: showsMeasure ? "chevron.up" : "chevron.down")
                        .font(.footnote.weight(.semibold)).foregroundStyle(LI.Colors.textSecondary)
                }
                .frame(minHeight: LI.Space.hit)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isHeader)
            .accessibilityValue(showsMeasure ? "Expanded" : "Collapsed")
            if showsMeasure {
                ForEach(Array(ProgressModel.evidenceExplainer.enumerated()), id: \.offset) { i, e in
                    HStack(alignment: .firstTextBaseline, spacing: LI.Space.s8) {
                        explainerGlyph(i)
                        VStack(alignment: .leading, spacing: LI.Space.s2) {
                            Text(e.title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                            Text(e.text).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("Kept ÷ resolved: a commitment is resolved when it was kept, missed or ended with an emergency. Wake and bedtime streaks are separate.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    @ViewBuilder
    private func explainerGlyph(_ i: Int) -> some View {
        switch i {
        case 0: D2EvidenceGlyph(style: .kept, size: 10)
        case 1: D2EvidenceGlyph(style: .confirmed, size: 10)
        case 2: RoundedRectangle(cornerRadius: 2).fill(LI.Colors.night).frame(width: 10, height: 5).accessibilityHidden(true)
        default: D2EvidenceGlyph(style: .notVerified, size: 10)
        }
    }

    // MARK: Links to the existing detail screens

    private var links: some View {
        VStack(spacing: LI.Space.s12) {
            LIButton("Sleep and wake record", icon: .chart, variant: .ghost) { path.append(.adherence) }
                .accessibilityHint("Opens the full record with averages and all entries.")
            if !engine.pairings.isEmpty || engine.schedules.contains(where: \.isDesk) {
                LIButton("Desk Lock attendance", icon: .desk, variant: .ghost) { path.append(.attendance) }
            }
        }
    }

    // MARK: Pieces

    private func metricList(_ rows: [ProgressRow]) -> some View {
        VStack(spacing: 0) {
            ForEach(rows) { r in
                row(title: r.title, detail: r.detail, value: r.value, label: r.accessibilityLabel)
                if r.id != rows.last?.id { divider }
            }
        }
    }

    private func row(title: String, detail: String, value: String, label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: LI.Space.s8) {
            VStack(alignment: .leading, spacing: LI.Space.s2) {
                Text(title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: LI.Space.s8)
            Text(value).liFont(.countdownS).foregroundStyle(LI.Colors.textPrimary)
                .multilineTextAlignment(.trailing)
        }
        .frame(maxWidth: .infinity, minHeight: LI.Space.hit, alignment: .leading)
        .padding(.vertical, LI.Space.s4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
    }

    private func note(_ text: String) -> some View {
        Label {
            Text(text).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } icon: {
            Image(systemName: LIIcon.info.systemName).foregroundStyle(LI.Colors.textSecondary)
        }
    }

    private var divider: some View {
        Rectangle().fill(LI.Colors.borderSubtle).frame(height: LI.Stroke.hairline).accessibilityHidden(true)
    }
}
