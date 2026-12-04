// Mini evidence dial for one day (Figma D2 · 5a "Day dial · Wed 2" 55:816 …, 80 pt) and its
// legend (68:6336). Monochrome: 24-h ring, midnight at the top, time clockwise.
//  - fill = kept (observed) · outline = kept, you confirmed · dashed outline = missed
//  - half tone = emergency · dot = bedtime not verified
//  - night-tint band = scheduled sleep opportunity (from the recorded bedtime → wake; never "sleep")
// Draws `ProgressDay` (Shared/Core/D2/ProgressModel.swift); no logic here. The dial is decorative
// for VoiceOver: the parent gives each day one combined label, and accessibility text sizes /
// VoiceOver get the ordered list instead (`ProgressModel.accessibleList`).
import SwiftUI

/// An arc on the 24-h ring between two minutes (may pass 1440; wraps naturally).
struct D2RingArc: Shape {
    var startMinute: Double
    var endMinute: Double
    /// Distance of the arc's centre line from the frame edge.
    var inset: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = min(rect.width, rect.height) / 2 - inset
        let c = CGPoint(x: rect.midX, y: rect.midY)
        func angle(_ m: Double) -> Angle { .degrees(m / 1440 * 360 - 90) }
        var p = Path()
        // SwiftUI's y axis points down, so `clockwise: false` draws visually clockwise.
        p.addArc(center: c, radius: r, startAngle: angle(startMinute), endAngle: angle(endMinute), clockwise: false)
        return p
    }
}

struct D2ProgressDayDial: View {
    let day: ProgressDay
    var size: CGFloat = 80

    private var ring: CGFloat { max(6, size * 0.1) }
    private var inset: CGFloat { ring / 2 + 1 }

    var body: some View {
        ZStack {
            Circle()
                .inset(by: inset)
                .stroke(LI.Colors.surface2, lineWidth: ring)
            ForEach(Array(day.bands.enumerated()), id: \.offset) { _, band in
                D2RingArc(startMinute: Double(band.startMinute), endMinute: Double(band.endMinute), inset: inset)
                    .stroke(LI.Colors.night.opacity(0.85), style: StrokeStyle(lineWidth: ring, lineCap: .butt))
            }
            ForEach(day.marks) { mark in
                markView(mark)
            }
            if day.isToday {
                Circle()
                    .fill(LI.Colors.textPrimary)
                    .frame(width: 4, height: 4)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func markView(_ m: ProgressMark) -> some View {
        let arc = D2RingArc(startMinute: Double(m.startMinute), endMinute: Double(m.endMinute), inset: inset)
        let band = arc.path(in: CGRect(x: 0, y: 0, width: size, height: size))
            .strokedPath(StrokeStyle(lineWidth: ring - 1, lineCap: .butt))
        switch m.style {
        case .kept:
            band.fill(LI.Colors.textPrimary)
        case .confirmed:
            ZStack {
                band.fill(LI.Colors.bg)
                band.stroke(LI.Colors.textPrimary, lineWidth: 1.5)
            }
        case .missed:
            ZStack {
                band.fill(LI.Colors.bg)
                band.stroke(LI.Colors.textSecondary, style: StrokeStyle(lineWidth: 1.5, dash: [3, 2]))
            }
        case .emergency:
            band.fill(LI.Colors.textPrimary.opacity(0.45))
        case .notVerified:
            let r = size / 2 - inset
            let a = (Double(m.startMinute) / 1440 * 360 - 90) * .pi / 180
            Circle()
                .stroke(LI.Colors.textTertiary, lineWidth: 1)
                .frame(width: 5, height: 5)
                .position(x: size / 2 + r * CGFloat(cos(a)), y: size / 2 + r * CGFloat(sin(a)))
        }
    }
}

/// Small glyph for the legend and the evidence explainer, matching the dial marks.
struct D2EvidenceGlyph: View {
    let style: ProgressMarkStyle
    var size: CGFloat = 9

    var body: some View {
        Group {
            switch style {
            case .kept: Circle().fill(LI.Colors.textPrimary)
            case .confirmed: Circle().stroke(LI.Colors.textPrimary, lineWidth: 1.5)
            case .missed: Circle().stroke(LI.Colors.textSecondary, style: StrokeStyle(lineWidth: 1.5, dash: [2, 1.5]))
            case .emergency: Circle().fill(LI.Colors.textPrimary.opacity(0.45))
            case .notVerified: Circle().stroke(LI.Colors.textTertiary, lineWidth: 1).padding(size * 0.2)
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// "Band · sleep opportunity · Fill · kept · Dashed · missed · Outline · you confirmed …"
struct D2ProgressLegend: View {
    var styles: [ProgressMarkStyle] = ProgressMarkStyle.allCases
    var showsBand = true

    var body: some View {
        // Wrapping row of small items (a `Layout` flow would be nicer; a two-column grid keeps
        // this simple and readable at large text sizes).
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), alignment: .leading)], alignment: .leading, spacing: LI.Space.s4) {
            if showsBand {
                item {
                    RoundedRectangle(cornerRadius: 2).fill(LI.Colors.night).frame(width: 14, height: 5)
                } text: { "Band · sleep opportunity" }
            }
            ForEach(styles, id: \.self) { s in
                item { D2EvidenceGlyph(style: s) } text: { s.legend }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Legend. " + (showsBand ? "Band: scheduled sleep opportunity. " : "")
                            + styles.map { $0.legend.replacingOccurrences(of: " · ", with: ": ") }.joined(separator: ". ") + ".")
    }

    private func item<G: View>(@ViewBuilder _ glyph: () -> G, text: () -> String) -> some View {
        HStack(spacing: 5) {
            glyph().frame(width: 14)
            Text(text()).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
