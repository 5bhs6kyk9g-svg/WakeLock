// Direction 2 · Plan: the 24-h dial in edit mode (Figma D2 · 2a "Today edit" 54:2398, 2b
// "Tomorrow" 54:2513, 2d "Create · draw arc" 54:2814, 2g "Conflict while dragging" 54:4593).
// Draws `DayDialModel` geometry only: midnight at the top, time clockwise, y down. Gestures report
// FINGER MINUTES; snapping (5 min) and every rule live in the pure core (`DialDrag`,
// `PlanDrawing`, `PlanEdit`), so nothing here decides what gets saved.
//
// Gestures:
//  - drag a handle (44 pt targets): the moon / sun of Sleep, the grip of an alarm (move), the
//    ends and middle of a window;
//  - tap the ring: select what's there (or clear the selection);
//  - long-press the ring, then drag: draw a new arc (2d).
import SwiftUI

/// What the centre of the dial says.
struct PlanDialCenter: Equatable {
    enum Tone { case normal, accent, warning }
    var eyebrow: String
    var primary: String
    var detail: String?
    var tone: Tone = .accent
}

struct PlanDialView: View {
    let commitments: [PlanCommitment]
    /// nil = no now hand (Tomorrow, another day).
    let nowMinute: Int?
    let selectedID: String?
    /// The item being dragged or drawn, drawn on top in accent (or warning when it conflicts).
    let preview: PlanCommitment?
    let previewConflicts: Bool
    let center: PlanDialCenter
    var onSelect: (String?) -> Void = { _ in }
    var onHandleChanged: (PlanCommitment, DialDrag.Handle, Double) -> Void = { _, _, _ in }
    var onHandleEnded: () -> Void = {}
    var onDrawChanged: (Double, Double) -> Void = { _, _ in }
    var onDrawEnded: () -> Void = {}

    private static let space = "planDial"
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let r = side / 2 - 22
            dial(side: side, r: r)
                .frame(width: side, height: side)
                .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 320)
    }

    // MARK: Layers

    @ViewBuilder
    private func dial(side: CGFloat, r: CGFloat) -> some View {
        let c = CGPoint(x: side / 2, y: side / 2)
        let shown = commitments.map { $0.id == preview?.id ? preview! : $0 }
        let model = PlanBuilder.dial(shown, nowMinute: nowMinute)
        let selected = shown.first { $0.id == selectedID }
        ZStack {
            // Bezel and track.
            Circle().fill(LI.Colors.surface1)
            Circle().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline)
            Circle().inset(by: 22).stroke(LI.Colors.surface2, lineWidth: 14)
                .contentShape(Circle())
                .gesture(ringGesture(center: c, r: r))
                .simultaneousGesture(tapGesture(center: c, r: r, model: model))
            hourTicks(center: c, r: r)
            Text("12AM").liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                .position(x: c.x, y: c.y - r + 34).accessibilityHidden(true).allowsHitTesting(false)
            Text("12PM").liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                .position(x: c.x, y: c.y + r - 34).accessibilityHidden(true).allowsHitTesting(false)

            if let band = model.sleepBand {
                arc(band, r: r, color: band.id == selectedID ? LI.Colors.accent : LI.Colors.night, width: 14)
            }
            if let wind = model.windDownArc {
                arc(wind, r: r + 11, color: LI.Colors.night.opacity(0.6), width: 3)
            }
            ForEach(model.arcs) { a in
                arc(a, r: r, color: color(for: a.id), width: 14)
            }
            ForEach(model.ticks) { t in
                let p = point(t.angle, center: c, radius: r)
                Capsule()
                    .fill(color(for: t.id, tick: true, isNext: t.isNext))
                    .frame(width: t.isNotch ? 4 : 3, height: t.isNotch ? 10 : 22)
                    .rotationEffect(.degrees(t.angle))
                    .position(p)
                    .accessibilityHidden(true)
                    .allowsHitTesting(false)
            }
            if let draft = preview, draft.id == "draft" {
                arc(DialArc(id: "draft", kind: draft.type.dialKind, status: .upcoming,
                            startAngle: DayDialModel.angle(forMinute: Double(draft.startMinute)),
                            sweep: Double(draft.durationMinutes) / 1440 * 360),
                    r: r, color: previewConflicts ? LI.Colors.warning : LI.Colors.accent, width: 14, dashed: true)
            }
            if let now = nowMinute { nowHand(now, center: c, r: r) }
            centerText(width: side * 0.56)
                .allowsHitTesting(false)
            if let selected { handles(for: selected, center: c, r: r) }
        }
        .coordinateSpace(.named(Self.space))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Day dial")
    }

    private func color(for id: String, tick: Bool = false, isNext: Bool = false) -> Color {
        if id == preview?.id { return previewConflicts ? LI.Colors.warning : LI.Colors.accent }
        if id == selectedID { return LI.Colors.accent }
        if tick { return isNext ? LI.Colors.textPrimary : LI.Colors.textSecondary }
        return LI.Colors.textTertiary
    }

    private func arc(_ a: DialArc, r: CGFloat, color: Color, width: CGFloat, dashed: Bool = false) -> some View {
        PlanArcShape(startAngle: a.startAngle, sweep: a.sweep, radius: r)
            .stroke(color, style: StrokeStyle(lineWidth: width, lineCap: .butt, dash: dashed ? [4, 3] : []))
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }

    private func hourTicks(center c: CGPoint, r: CGFloat) -> some View {
        ForEach(0..<24, id: \.self) { h in
            let major = h % 6 == 0
            let angle = Double(h) * 15
            Rectangle()
                .fill(major ? LI.Colors.textSecondary : LI.Colors.borderStrong)
                .frame(width: major ? 2 : 1, height: major ? 10 : 5)
                .rotationEffect(.degrees(angle))
                .position(point(angle, center: c, radius: r - 18 - (major ? 0 : 2.5)))
                .accessibilityHidden(true)
                .allowsHitTesting(false)
        }
    }

    private func nowHand(_ minute: Int, center c: CGPoint, r: CGFloat) -> some View {
        let angle = DayDialModel.angle(forMinute: Double(minute))
        let inner = point(angle, center: c, radius: r - 34)
        let outer = point(angle, center: c, radius: r + 6)
        return ZStack {
            Path { p in p.move(to: inner); p.addLine(to: outer) }
                .stroke(LI.Colors.textPrimary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            Circle().fill(LI.Colors.textPrimary).frame(width: 8, height: 8).position(inner)
        }
        .accessibilityHidden(true)
        .allowsHitTesting(false)
    }

    private func centerText(width: CGFloat) -> some View {
        VStack(spacing: LI.Space.s4) {
            Text(center.eyebrow)
                .liFont(.labelCaps)
                .foregroundStyle(center.tone == .warning ? LI.Colors.warning
                                 : center.tone == .accent ? LI.Colors.accent : LI.Colors.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(center.primary)
                .liFont(.countdownM)
                .foregroundStyle(LI.Colors.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.5)
            if let d = center.detail {
                Text(d).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .multilineTextAlignment(.center).lineLimit(2).minimumScaleFactor(0.8)
            }
        }
        .frame(width: width)
        .accessibilityElement(children: .combine)
    }

    // MARK: Handles

    @ViewBuilder
    private func handles(for item: PlanCommitment, center c: CGPoint, r: CGFloat) -> some View {
        ForEach(item.handles.map(HandleBox.init), id: \.self) { box in
            let h = box.handle
            let minute = handleMinute(item, h)
            let p = point(DayDialModel.angle(forMinute: minute), center: c, radius: r)
            ZStack {
                Circle().fill(LI.Colors.bg).frame(width: 28, height: 28)
                Circle().strokeBorder(LI.Colors.textPrimary, lineWidth: 2).frame(width: 28, height: 28)
                if let icon = handleIcon(item, h) {
                    Image(systemName: icon.systemName).font(.caption2.weight(.semibold))
                        .foregroundStyle(LI.Colors.textPrimary)
                }
            }
            .frame(width: LI.Space.hit, height: LI.Space.hit)
            .contentShape(Circle())
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space))
                    .onChanged { v in onHandleChanged(item, h, fingerMinute(v.location, center: c)) }
                    .onEnded { _ in onHandleEnded() }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(handleLabel(item, h))
            .position(p)
        }
    }

    private struct HandleBox: Hashable {
        let handle: DialDrag.Handle
        init(_ h: DialDrag.Handle) { handle = h }
        func hash(into hasher: inout Hasher) {
            switch handle {
            case .start: hasher.combine(0)
            case .end: hasher.combine(1)
            case .move: hasher.combine(2)
            }
        }
    }

    /// Where a handle sits: start / end; the move grip at the start of an alarm (a point) or the
    /// middle of a window.
    private func handleMinute(_ c: PlanCommitment, _ h: DialDrag.Handle) -> Double {
        switch h {
        case .start: return Double(c.startMinute)
        case .end: return Double(c.startMinute + c.durationMinutes)
        case .move: return c.type.isAlarmBacked ? Double(c.startMinute) : Double(c.startMinute) + Double(c.durationMinutes) / 2
        }
    }

    private func handleIcon(_ c: PlanCommitment, _ h: DialDrag.Handle) -> LIIcon? {
        guard c.type == .sleep else { return nil }
        return h == .start ? .moon : .sun
    }

    private func handleLabel(_ c: PlanCommitment, _ h: DialDrag.Handle) -> String {
        switch (c.type, h) {
        case (.sleep, .start): return "Bedtime, \(PlanTime.text(c.startMinute)). Drag to change."
        case (.sleep, .end): return "Wake, \(PlanTime.text(c.endMinute)). Drag to change."
        case (_, .start): return "\(c.title) start, \(PlanTime.text(c.startMinute)). Drag to change."
        case (_, .end): return "\(c.title) end, \(PlanTime.text(c.endMinute)). Drag to change."
        case (_, .move): return "\(c.title), \(PlanTime.text(c.startMinute)). Drag to move."
        }
    }

    // MARK: Ring gestures

    /// Long-press the ring, then drag: draw a new arc (2d).
    private func ringGesture(center c: CGPoint, r: CGFloat) -> some Gesture {
        LongPressGesture(minimumDuration: 0.4)
            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named(Self.space)))
            .onChanged { value in
                guard case .second(true, let drag?) = value, isNearRing(drag.startLocation, center: c, r: r) else { return }
                onDrawChanged(fingerMinute(drag.startLocation, center: c), fingerMinute(drag.location, center: c))
            }
            .onEnded { value in
                guard case .second(true, _?) = value else { return }
                onDrawEnded()
            }
    }

    /// Tap the ring: select the item under the finger, or clear the selection.
    private func tapGesture(center c: CGPoint, r: CGFloat, model: DayDialModel) -> some Gesture {
        SpatialTapGesture(coordinateSpace: .named(Self.space))
            .onEnded { v in
                guard isNearRing(v.location, center: c, r: r) else { return }
                let m = Int(fingerMinute(v.location, center: c))
                // Points first (within 20 min), then the arc that covers the minute.
                let point = commitments.filter { $0.type.isAlarmBacked }
                    .min { distance($0.startMinute, m) < distance($1.startMinute, m) }
                if let point, distance(point.startMinute, m) <= 20 { return onSelect(point.id) }
                let arc = commitments.filter { !$0.type.isAlarmBacked && PlanPrecedence.covers($0, m) }
                    .min { $0.durationMinutes < $1.durationMinutes }
                onSelect(arc?.id)
            }
    }

    private func distance(_ a: Int, _ b: Int) -> Int {
        let d = DayDialModel.normalized(a - b)
        return min(d, 1440 - d)
    }

    // MARK: Geometry

    private func point(_ angle: Double, center c: CGPoint, radius: CGFloat) -> CGPoint {
        let p = DayDialModel.point(forMinute: DayDialModel.minute(forAngle: angle), centerX: Double(c.x),
                                   centerY: Double(c.y), radius: Double(radius))
        return CGPoint(x: p.x, y: p.y)
    }

    private func fingerMinute(_ p: CGPoint, center c: CGPoint) -> Double {
        DayDialModel.minute(atX: Double(p.x), y: Double(p.y), centerX: Double(c.x), centerY: Double(c.y))
    }

    private func isNearRing(_ p: CGPoint, center c: CGPoint, r: CGFloat) -> Bool {
        let d = hypot(p.x - c.x, p.y - c.y)
        return d > r - 36 && d < r + 26
    }
}

/// An arc of the 24-h ring: `startAngle` / `sweep` in degrees clockwise from the top.
struct PlanArcShape: Shape {
    var startAngle: Double
    var sweep: Double
    var radius: CGFloat? = nil

    func path(in rect: CGRect) -> Path {
        let r = radius ?? (min(rect.width, rect.height) / 2)
        var p = Path()
        // SwiftUI angles: 0 = +x, and with y down `clockwise: false` draws visually clockwise.
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: r,
                 startAngle: .degrees(startAngle - 90), endAngle: .degrees(startAngle + max(sweep, 0.5) - 90),
                 clockwise: false)
        return p
    }
}

/// The small week-row dial (Figma 2c): track, sleep band, arcs, ticks. Decorative; the row label
/// carries the meaning.
struct PlanMiniDial: View {
    let items: [DialItem]
    var size: CGFloat = 56

    var body: some View {
        let model = DayDialModel(items: items, nowMinute: 0)
        let r = size / 2 - 4
        ZStack {
            Circle().stroke(LI.Colors.surface2, lineWidth: 6).frame(width: r * 2, height: r * 2)
            if let band = model.sleepBand {
                PlanArcShape(startAngle: band.startAngle, sweep: band.sweep, radius: r)
                    .stroke(LI.Colors.night, lineWidth: 6)
            }
            ForEach(model.arcs) { a in
                PlanArcShape(startAngle: a.startAngle, sweep: a.sweep, radius: r)
                    .stroke(LI.Colors.textTertiary, lineWidth: 6)
            }
            ForEach(model.ticks) { t in
                let theta = t.angle * .pi / 180
                Capsule().fill(LI.Colors.textPrimary)
                    .frame(width: 2, height: 9)
                    .rotationEffect(.degrees(t.angle))
                    .offset(x: r * sin(theta), y: -r * cos(theta))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
