// D2 6a "Your locked-in day" (55:5018; SE check 6b 55:5100): the generated day on the 24-h dial,
// then one row per commitment. Built only from what setup actually creates
// (`OnboardingDay.items`): sleep opportunity, wind down, the wake alarm, Desk Lock with a paired
// Mac. Rows are tappable and jump back to the question that sets them (drag-to-edit on the dial
// belongs to Plan 2a and is not offered here).
//
// Accessibility: at accessibility text sizes or with VoiceOver the dial is replaced by the
// ordered list (DialListModel.prefersList), which is the same rows.
import SwiftUI

struct D2OnboardingDayReveal: View {
    let answers: OnboardingAnswers
    let path: OnboardingPath
    let features: OnboardingFeatures
    let alarmDurationMinutes: Int
    let style: D2Format.ClockStyle
    let adjust: (OnboardingStep) -> Void

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @ScaledMetric(relativeTo: .callout) private var timeColumn: CGFloat = 92

    private var items: [DialItem] {
        OnboardingDay.items(answers: answers, path: path, features: features, alarmDurationMinutes: alarmDurationMinutes)
    }

    var body: some View {
        let dayItems = self.items
        let rows = OnboardingDay.rows(items: dayItems, style: style)
        let listOnly = DialListModel.prefersList(isAccessibilityTextSize: dynamicTypeSize.isAccessibilitySize,
                                                 isVoiceOverRunning: voiceOver)
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            D2OBTitle(title: "Your locked-in day",
                      detail: "Built from your answers. Tap a row to change it.", bold: true)
            if !listOnly {
                D2OBDayDial(model: DayDialModel(items: dayItems, nowMinute: answers.wakeMinute),
                            eyebrow: "Wake", centre: D2Format.time(minuteOfDay: answers.wakeMinute, style: style))
                    .frame(width: 256, height: 256)
                    .frame(maxWidth: .infinity)
                    .accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(rows) { row in
                    Button { if let s = row.editStep { adjust(s) } } label: {
                        HStack(alignment: .firstTextBaseline, spacing: LI.Space.s12) {
                            Text(row.time)
                                .liFont(.callout)
                                .monospacedDigit()
                                .foregroundStyle(LI.Colors.textSecondary)
                                .multilineTextAlignment(.trailing)
                                .frame(width: listOnly ? nil : timeColumn, alignment: .trailing)
                                .fixedSize(horizontal: listOnly, vertical: true)
                            VStack(alignment: .leading, spacing: LI.Space.s2) {
                                Text(row.title).liFont(.callout).foregroundStyle(LI.Colors.textPrimary)
                                Text(row.detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, LI.Space.s8)
                        .frame(minHeight: LI.Space.hit)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(row.editStep == nil)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(row.accessibilityLabel)
                    .accessibilityHint(row.editStep == nil ? "" : "Changes it.")
                    .accessibilityAddTraits(.isButton)
                }
            }
            if path == .full {
                Text(OnboardingDay.centreLine(answers: answers, path: path, style: style))
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textTertiary)
            }
        }
    }
}

/// The 24-h ring for the reveal: bezel, hour ticks, the sleep band (night), wind down, block arcs
/// and short-item ticks, with a centre readout. Midnight at the top, clockwise.
struct D2OBDayDial: View {
    let model: DayDialModel
    let eyebrow: String
    let centre: String

    private let ringWidth: CGFloat = 18

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let r = side / 2 - ringWidth / 2 - 6
            ZStack {
                Circle().fill(LI.Colors.surface1)
                Circle().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline)
                D2OBArc(startDegrees: 0, sweepDegrees: 360, radius: r)
                    .stroke(LI.Colors.surface2, lineWidth: ringWidth)
                ForEach(0..<24, id: \.self) { h in
                    D2OBRadialTick(degrees: Double(h) * 15, inner: r - ringWidth / 2 - (h % 6 == 0 ? 12 : 6),
                                   outer: r - ringWidth / 2 - 2)
                        .stroke(LI.Colors.textTertiary, lineWidth: h % 6 == 0 ? 1.5 : 1)
                }
                if let w = model.windDownArc {
                    D2OBArc(startDegrees: w.startAngle, sweepDegrees: w.sweep, radius: r)
                        .stroke(LI.Colors.night.opacity(0.45), lineWidth: ringWidth)
                }
                if let s = model.sleepBand {
                    D2OBArc(startDegrees: s.startAngle, sweepDegrees: s.sweep, radius: r)
                        .stroke(LI.Colors.night, lineWidth: ringWidth)
                }
                ForEach(model.arcs) { a in
                    D2OBArc(startDegrees: a.startAngle, sweepDegrees: a.sweep, radius: r)
                        .stroke(LI.Colors.accent, lineWidth: ringWidth)
                }
                ForEach(model.ticks) { t in
                    D2OBRadialTick(degrees: t.angle, inner: r - ringWidth / 2 - 4, outer: r + ringWidth / 2 + 4)
                        .stroke(LI.Colors.textPrimary, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                }
                VStack(spacing: LI.Space.s4) {
                    Text(eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    Text(centre)
                        .font(.system(size: 34, weight: .regular))
                        .monospacedDigit()
                        .foregroundStyle(LI.Colors.textPrimary)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
                .padding(.horizontal, ringWidth * 2)
            }
            .frame(width: side, height: side)
        }
    }
}

/// An arc on the dial: `startDegrees` clockwise from the top, `sweepDegrees` clockwise.
struct D2OBArc: Shape {
    let startDegrees: Double
    let sweepDegrees: Double
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        var p = Path()
        // SwiftUI angles start at +x; the dial's 0° is the top. In SwiftUI's y-down space,
        // `clockwise: false` draws clockwise on screen.
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: radius,
                 startAngle: .degrees(startDegrees - 90), endAngle: .degrees(startDegrees + sweepDegrees - 90),
                 clockwise: false)
        return p
    }
}

/// A radial line at `degrees` (clockwise from the top) between two radii.
struct D2OBRadialTick: Shape {
    let degrees: Double
    let inner: CGFloat
    let outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let t = degrees * .pi / 180
        let c = CGPoint(x: rect.midX, y: rect.midY)
        var p = Path()
        p.move(to: CGPoint(x: c.x + inner * sin(t), y: c.y - inner * cos(t)))
        p.addLine(to: CGPoint(x: c.x + outer * sin(t), y: c.y - outer * cos(t)))
        return p
    }
}
