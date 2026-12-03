// The sleep dial (Figma "12 · Integrated Home (sleep dial)", Signature style): a 24-hour ring with
// 12 am at the top running clockwise, an ember sleep arc from bedtime (moon handle) to wake (sun
// handle), the wind-down band just outside the ring, a white "now" dot, hollow rings for later
// alarms (e.g. a Work Lock start), and any centre content.
//
// Restyled from the commitments-branch SleepWheel (FEATURE_AUDIT L1). The interaction is the same:
// independent handles, 5-minute snapping, a selection tick per step. Which handles can be dragged
// is up to the screen: Home lets you drag only the moon (owner decision: the wake time belongs to
// the alarm), the alarm editor both.
import SwiftUI

struct SleepWheel<Center: View>: View {
    enum Handle { case bed, wake }

    @Binding var bedtime: ClockTime
    @Binding var wake: ClockTime
    var editable: Set<Handle> = [.bed, .wake]
    /// Wind-down start (band from here to bedtime, outside the ring).
    var windDown: ClockTime?
    /// White dot outside the ring.
    var now: ClockTime?
    /// Later alarms shown as hollow rings on the track (earliest alarm sets bedtime).
    var markers: [ClockTime] = []
    /// Bedtime has passed: the arc starts at `now`, the moon is dimmed (no shaming, no red).
    var bedtimePassed = false
    /// No alarm tomorrow: dashed track, no arc or handles.
    var inactive = false
    var step = 5
    var onDragEnded: ((Handle) -> Void)?
    var center: () -> Center

    @State private var dragging: Handle?

    init(bedtime: Binding<ClockTime>, wake: Binding<ClockTime>, editable: Set<Handle> = [.bed, .wake],
         windDown: ClockTime? = nil, now: ClockTime? = nil, markers: [ClockTime] = [], bedtimePassed: Bool = false,
         inactive: Bool = false, step: Int = 5, onDragEnded: ((Handle) -> Void)? = nil,
         @ViewBuilder center: @escaping () -> Center) {
        _bedtime = bedtime
        _wake = wake
        self.editable = editable
        self.windDown = windDown
        self.now = now
        self.markers = markers
        self.bedtimePassed = bedtimePassed
        self.inactive = inactive
        self.step = step
        self.onDragEnded = onDragEnded
        self.center = center
    }

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let ring = size * 0.147                     // 44 pt on the 300 pt Figma dial
            let radius = size / 2 - size * 0.053 - ring / 2
            let c = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                if inactive {
                    Circle().stroke(Color.bgElevated, lineWidth: ring).frame(width: radius * 2, height: radius * 2)
                    Circle().stroke(Color.textQuaternary, style: StrokeStyle(lineWidth: 1.5, dash: [4, 6]))
                        .frame(width: radius * 2, height: radius * 2)
                } else {
                    Circle().stroke(Color.bgElevated, lineWidth: ring).frame(width: radius * 2, height: radius * 2)
                    ArcShape(start: angle(bedtimePassed ? (now ?? bedtime) : bedtime), end: angle(wake))
                        .stroke(Color.ember.opacity(0.55), style: StrokeStyle(lineWidth: ring, lineCap: .butt))
                        .frame(width: radius * 2, height: radius * 2)
                    if let wd = windDown, !bedtimePassed {
                        ArcShape(start: angle(wd), end: angle(bedtime))
                            .stroke(Color.ember, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                            .frame(width: (radius + ring / 2 + 9) * 2, height: (radius + ring / 2 + 9) * 2)
                    }
                }
                ticks(radius: radius - ring / 2 - size * 0.07, labelRadius: radius - ring / 2 - size * 0.12)
                ForEach(Array(markers.enumerated()), id: \.offset) { _, m in
                    Circle().strokeBorder(Color.textSecondary, lineWidth: 2)
                        .background(Circle().fill(Color.bgBase))
                        .frame(width: ring * 0.36, height: ring * 0.36)
                        .position(point(m, radius: radius, center: c))
                        .accessibilityHidden(true)
                }
                if let n = now, !inactive {
                    Circle().fill(Color.textPrimary)
                        .frame(width: 10, height: 10)
                        .position(point(n, radius: radius + ring / 2 + 9, center: c))
                        .accessibilityHidden(true)
                }
                if !inactive {
                    knob("moon.fill", dim: bedtimePassed, active: dragging == .bed)
                        .position(point(bedtime, radius: radius, center: c))
                        .accessibilityHidden(true)
                    knob("sun.max.fill", dim: false, active: dragging == .wake)
                        .position(point(wake, radius: radius, center: c))
                        .accessibilityHidden(true)
                }
                center()
                    .frame(width: (radius - ring / 2) * 1.3)
            }
            .contentShape(Circle())
            .gesture(drag(radius: radius, center: c), including: editable.isEmpty || inactive ? .subviews : .all)
        }
        .aspectRatio(1, contentMode: .fit)
    }

    // MARK: Drawing

    private func knob(_ symbol: String, dim: Bool, active: Bool) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(dim ? Color.textSecondary : Color.bgBase)
            .frame(width: 34, height: 34)
            .background(Circle().fill(dim ? Color.ember.opacity(0.35) : Color.ember))
            .scaleEffect(active ? 1.15 : 1)
            .animation(.snappy(duration: 0.15), value: active)
    }

    private func ticks(radius: CGFloat, labelRadius: CGFloat) -> some View {
        ZStack {
            ForEach(0..<24, id: \.self) { h in
                let a = Angle.degrees(Double(h) / 24 * 360 - 90)
                if h % 6 == 0 {
                    Text(Self.hourLabel(h))
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.textTertiary)
                        .offset(x: cos(a.radians) * labelRadius, y: sin(a.radians) * labelRadius)
                } else {
                    Circle().fill(Color.textQuaternary).frame(width: 3, height: 3)
                        .offset(x: cos(a.radians) * radius, y: sin(a.radians) * radius)
                }
            }
        }
        .accessibilityHidden(true)
    }

    /// "12 am", "6 am" / "0", "6" … in the device's 12/24 h style.
    static func hourLabel(_ h: Int) -> String {
        WakeSchedule.referenceDate(hour: h, minute: 0).formatted(.dateTime.hour())
    }

    // MARK: Dragging

    private func drag(radius: CGFloat, center: CGPoint) -> some Gesture {
        DragGesture(minimumDistance: 4)
            .onChanged { g in
                if dragging == nil {
                    // Grab the editable handle nearest the touch (within ~44 pt).
                    let candidates: [(Handle, CGFloat)] = [
                        (.bed, dist(g.startLocation, point(bedtime, radius: radius, center: center))),
                        (.wake, dist(g.startLocation, point(wake, radius: radius, center: center))),
                    ].filter { editable.contains($0.0) && $0.1 <= 44 }
                    guard let nearest = candidates.min(by: { $0.1 < $1.1 }) else { return }
                    dragging = nearest.0
                }
                let snapped = time(at: g.location, center: center).rounded(to: step)
                switch dragging {
                case .bed: if snapped != bedtime { bedtime = snapped; tick() }
                case .wake: if snapped != wake { wake = snapped; tick() }
                case nil: break
                }
            }
            .onEnded { _ in
                if let d = dragging { onDragEnded?(d) }
                dragging = nil
            }
    }

    private func angle(_ t: ClockTime) -> Angle { .degrees(Double(t.minutes) / 1440 * 360 - 90) }

    private func point(_ t: ClockTime, radius: CGFloat, center: CGPoint) -> CGPoint {
        let a = angle(t).radians
        return CGPoint(x: center.x + cos(a) * radius, y: center.y + sin(a) * radius)
    }

    private func time(at p: CGPoint, center: CGPoint) -> ClockTime {
        var deg = atan2(p.y - center.y, p.x - center.x) * 180 / .pi + 90
        if deg < 0 { deg += 360 }
        return ClockTime(minutes: Int((deg / 360 * 1440).rounded()))
    }

    private func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
    private func tick() { UISelectionFeedbackGenerator().selectionChanged() }
}

/// Clockwise arc from `start` to `end` (wrapping past midnight).
private struct ArcShape: Shape {
    var start: Angle
    var end: Angle
    func path(in rect: CGRect) -> Path {
        var e = end
        if e.degrees <= start.degrees { e = .degrees(e.degrees + 360) }
        var p = Path()
        p.addArc(center: CGPoint(x: rect.midX, y: rect.midY), radius: rect.width / 2, startAngle: start, endAngle: e, clockwise: false)
        return p
    }
}

extension ClockTime {
    /// "8:45 pm" / "20:45" (device locale).
    var display: String { WakeSchedule.referenceDate(hour: hour, minute: minute).formatted(date: .omitted, time: .shortened) }
    var date: Date { WakeSchedule.referenceDate(hour: hour, minute: minute) }
}
