// D2 sleep dial (Figma D2 · 3a 54:6406 "Day dial · 24 h", 3b 54:6538 dragging wake, S02/S03).
// A 24-hour ring, midnight at the top, time clockwise (DayDialModel geometry):
//   bezel → 16-pt track → hour ticks (major at 0/6/12/18 h) → "12AM"/"12PM" labels →
//   inner wind-down band → sleep-opportunity arc (night tint, round caps) → other alarms as
//   short marks on the track → bedtime (moon) and wake (sun) handles, 44-pt targets.
// The centre shows what the screen passes in (Sleep opportunity, or the live value while dragging).
//
// Dragging: grab the nearest editable handle within 44 pt; the minute under the finger comes
// from `DayDialModel.minute(atX:y:centerX:centerY:)` and is snapped by the pure rules
// (`SleepBedtimeDrag` / `SleepWakeDrag`, 5 min). A selection haptic fires on every step.
// VoiceOver / accessibility text sizes use `D2SleepDialList` instead (the screen decides); the
// handles still carry labels and adjustable actions for Switch Control / Voice Control.
import SwiftUI

struct D2SleepDial: View {
    enum Handle: Hashable { case bed, wake }

    let bedtime: ClockTime
    let wake: ClockTime
    /// Wind-down start (inner band to bedtime); nil = reminder off.
    var windDownStart: ClockTime?
    /// Other alarms on the same mornings (start, minutes).
    var markers: [(start: ClockTime, minutes: Int)] = []
    /// The arc before the drag started, drawn dashed.
    var ghost: (bed: ClockTime, wake: ClockTime)?
    var editable: Set<Handle> = [.bed, .wake]
    var active: Handle?
    var style: D2Format.ClockStyle
    let centre: (eyebrow: String, value: String, detail: String)
    /// Finger minute while dragging a handle (unsnapped; the screen snaps).
    var onDrag: (Handle, Double) -> Void
    var onEnd: (Handle) -> Void
    /// Switch Control / Voice Control step on a handle (later = clockwise).
    var onStep: (Handle, Bool) -> Void

    @State private var grabbed: Handle?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let k = size / 272
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            let trackR = 120 * k
            let trackW = 16 * k
            ZStack {
                // Bezel + track
                Circle().fill(LI.Colors.surface1)
                    .overlay(Circle().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                    .frame(width: size, height: size)
                Circle().stroke(LI.Colors.surface3, lineWidth: trackW)
                    .frame(width: trackR * 2, height: trackR * 2)
                Circle().fill(LI.Colors.bg)
                    .frame(width: (trackR - trackW / 2) * 2, height: (trackR - trackW / 2) * 2)
                ticks(k: k, center: c)
                hourLabels(k: k, center: c)

                // Wind-down band (inner)
                if let wd = windDownStart {
                    D2DialArc(start: wd, end: bedtime)
                        .stroke(LI.Colors.night.opacity(0.55), style: StrokeStyle(lineWidth: 4 * k, lineCap: .round))
                        .frame(width: 88 * k * 2, height: 88 * k * 2)
                }
                // Other alarms on these mornings
                ForEach(Array(markers.enumerated()), id: \.offset) { _, m in
                    D2DialArc(start: m.start, end: ClockTime(minutes: m.start.minutes + max(m.minutes, 15)))
                        .stroke(LI.Colors.borderStrong, style: StrokeStyle(lineWidth: trackW, lineCap: .butt))
                        .frame(width: trackR * 2, height: trackR * 2)
                }
                // Ghost of the arc before the drag
                if let g = ghost, grabbed != nil {
                    D2DialArc(start: g.bed, end: g.wake)
                        .stroke(LI.Colors.night.opacity(0.45), style: StrokeStyle(lineWidth: 2, dash: [3, 4]))
                        .frame(width: (trackR + trackW / 2 + 3 * k) * 2, height: (trackR + trackW / 2 + 3 * k) * 2)
                }
                // Sleep opportunity arc
                D2DialArc(start: bedtime, end: wake)
                    .stroke(LI.Colors.night, style: StrokeStyle(lineWidth: trackW, lineCap: .round))
                    .frame(width: trackR * 2, height: trackR * 2)

                centreText(k: k)

                knob(.bed, icon: LIIcon.moon, k: k)
                    .position(point(bedtime, radius: trackR, center: c))
                knob(.wake, icon: LIIcon.sun, k: k)
                    .position(point(wake, radius: trackR, center: c))
            }
            .contentShape(Circle())
            .gesture(drag(trackR: trackR, center: c), including: editable.isEmpty ? .subviews : .all)
        }
        .aspectRatio(1, contentMode: .fit)
        .sensoryFeedback(.selection, trigger: bedtime)
        .sensoryFeedback(.selection, trigger: wake)
        .accessibilityElement(children: .contain)
    }

    // MARK: Pieces

    private func knob(_ h: Handle, icon: LIIcon, k: CGFloat) -> some View {
        let isActive = (active ?? grabbed) == h
        let d = max(44 * k, 36)
        return Image(systemName: icon.systemName)
            .font(.system(size: 18 * max(k, 0.85), weight: .medium))
            .foregroundStyle(LI.Colors.textPrimary)
            .frame(width: d, height: d)
            .background(Circle().fill(LI.Colors.surface1))
            .overlay(Circle().strokeBorder(isActive ? LI.Colors.textPrimary : LI.Colors.night,
                                           lineWidth: isActive ? 2 : LI.Stroke.control))
            .scaleEffect(isActive ? 1.12 : 1)
            .animation(LI.Motion.quick, value: isActive)
            .frame(width: max(d, LI.Space.hit), height: max(d, LI.Space.hit))
            .contentShape(Circle())
            .opacity(editable.contains(h) ? 1 : 0.6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(h == .bed ? "Bedtime" : "Wake")
            .accessibilityValue(D2Format.time(minuteOfDay: (h == .bed ? bedtime : wake).minutes, style: style))
            .accessibilityHint(editable.contains(h) ? "Adjust to move it." : "Can't change now.")
            .accessibilityAdjustableAction { dir in
                guard editable.contains(h) else { return }
                onStep(h, dir == .increment)
            }
    }

    private func centreText(k: CGFloat) -> some View {
        VStack(spacing: LI.Space.s4) {
            Text(centre.eyebrow)
                .liFont(.labelCaps)
                .foregroundStyle(LI.Colors.night)
            Text(centre.value)
                .liFont(.countdownL)
                .foregroundStyle(LI.Colors.textPrimary)
                .contentTransition(.numericText())
            Text(centre.detail)
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textSecondary)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.5)
        .multilineTextAlignment(.center)
        .frame(width: 176 * k)
        .accessibilityElement(children: .combine)
    }

    private func ticks(k: CGFloat, center: CGPoint) -> some View {
        ZStack {
            ForEach(0..<24, id: \.self) { h in
                let major = h % 6 == 0
                let len = (major ? 10 : 5) * k
                let r = (major ? 103 : 103.5) * k
                Capsule()
                    .fill(major ? LI.Colors.textSecondary : LI.Colors.borderStrong)
                    .frame(width: major ? 2 : 1, height: len)
                    .offset(y: -r)
                    .rotationEffect(.degrees(Double(h) * 15))
            }
        }
        .frame(width: 272 * k, height: 272 * k)
        .accessibilityHidden(true)
    }

    private func hourLabels(k: CGFloat, center: CGPoint) -> some View {
        ZStack {
            Text(style == .twelveHour ? "12AM" : "00").offset(y: -81 * k)
            Text(style == .twelveHour ? "12PM" : "12").offset(y: 81 * k)
        }
        .font(.system(size: 11 * max(k, 0.85)))
        .foregroundStyle(LI.Colors.textTertiary)
        .accessibilityHidden(true)
    }

    private func point(_ t: ClockTime, radius: CGFloat, center: CGPoint) -> CGPoint {
        let p = DayDialModel.point(forMinute: Double(t.minutes), centerX: Double(center.x), centerY: Double(center.y),
                                   radius: Double(radius))
        return CGPoint(x: p.x, y: p.y)
    }

    // MARK: Drag

    private func drag(trackR: CGFloat, center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { g in
                if grabbed == nil {
                    let candidates: [(Handle, CGFloat)] = [
                        (.bed, dist(g.startLocation, point(bedtime, radius: trackR, center: center))),
                        (.wake, dist(g.startLocation, point(wake, radius: trackR, center: center))),
                    ].filter { editable.contains($0.0) && $0.1 <= LI.Space.hit }
                    guard let nearest = candidates.min(by: { $0.1 < $1.1 }) else { return }
                    grabbed = nearest.0
                }
                guard let h = grabbed else { return }
                let m = DayDialModel.minute(atX: Double(g.location.x), y: Double(g.location.y),
                                            centerX: Double(center.x), centerY: Double(center.y))
                onDrag(h, m)
            }
            .onEnded { _ in
                if let h = grabbed { onEnd(h) }
                grabbed = nil
            }
    }

    private func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
}

/// Clockwise arc between two clock times on a 24-h dial (midnight at the top), wrapping midnight.
struct D2DialArc: Shape {
    var start: ClockTime
    var end: ClockTime

    func path(in rect: CGRect) -> Path {
        let a0 = DayDialModel.angle(forMinute: Double(start.minutes)) - 90
        var sweep = Double(start.minutes(until: end)) / 1440 * 360
        if sweep == 0 { sweep = 360 }
        var p = Path()
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2,
                 startAngle: .degrees(a0), endAngle: .degrees(a0 + sweep), clockwise: false)
        return p
    }
}
