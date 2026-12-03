// Circular sleep schedule selector: a 24-hour dial with a bedtime handle and a wake handle that
// can each be dragged around the ring. Functional placeholder styling until the Figma concept is
// approved; the interaction (independent handles, 5-minute snapping, live duration) is final.
import SwiftUI

struct SleepWheel: View {
    @Binding var bedtime: ClockTime
    @Binding var wake: ClockTime
    var step = 5

    private enum Handle { case bed, wake }
    @State private var dragging: Handle?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let ring: CGFloat = 44
            let radius = (size - ring) / 2
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Circle().stroke(Color(.tertiarySystemFill), lineWidth: ring)
                    .frame(width: radius * 2, height: radius * 2)
                ticks(radius: radius - ring / 2 - 10)
                ArcShape(start: angle(bedtime), end: angle(wake))
                    .stroke(LinearGradient(colors: [.indigo, .orange], startPoint: .leading, endPoint: .trailing),
                            style: StrokeStyle(lineWidth: ring - 8, lineCap: .round))
                    .frame(width: radius * 2, height: radius * 2)
                handle(system: "moon.fill", at: point(bedtime, radius: radius, center: center), active: dragging == .bed)
                    .position(point(bedtime, radius: radius, center: center))
                    .accessibilityLabel("Bedtime \(format(bedtime))")
                handle(system: "sun.max.fill", at: point(wake, radius: radius, center: center), active: dragging == .wake)
                    .position(point(wake, radius: radius, center: center))
                    .accessibilityLabel("Wake \(format(wake))")
                VStack(spacing: 2) {
                    Text(SleepPlan.describe(minutes: SleepPlan.durationMinutes(bedtime: bedtime, wake: wake)))
                        .font(.system(.title, design: .rounded).weight(.semibold)).monospacedDigit()
                    Text("planned sleep").font(.caption).foregroundStyle(.secondary)
                }
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let t = time(at: g.location, center: center)
                    if dragging == nil {
                        // Grab the handle nearest the touch.
                        let pb = point(bedtime, radius: radius, center: center), pw = point(wake, radius: radius, center: center)
                        dragging = dist(g.location, pb) <= dist(g.location, pw) ? .bed : .wake
                    }
                    let snapped = t.rounded(to: step)
                    switch dragging {
                    case .bed: if snapped != bedtime { bedtime = snapped; tick() }
                    case .wake: if snapped != wake { wake = snapped; tick() }
                    case nil: break
                    }
                }
                .onEnded { _ in dragging = nil })
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .combine)
        .accessibilityAdjustableAction { dir in
            wake = ClockTime(minutes: wake.minutes + (dir == .increment ? step : -step))
        }
    }

    private func handle(system: String, at: CGPoint, active: Bool) -> some View {
        Image(systemName: system)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: 34, height: 34)
            .background(Circle().fill(Color.black.opacity(0.35)))
            .scaleEffect(active ? 1.15 : 1)
            .animation(.snappy(duration: 0.15), value: active)
    }

    private func ticks(radius: CGFloat) -> some View {
        ZStack {
            ForEach(0..<24) { h in
                let a = Angle.degrees(Double(h) / 24 * 360 - 90)
                let major = h % 6 == 0
                Group {
                    if major {
                        Text(["12AM", "6AM", "12PM", "6PM"][h / 6]).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                    } else {
                        Circle().fill(Color.secondary.opacity(0.4)).frame(width: 3, height: 3)
                    }
                }
                .offset(x: cos(a.radians) * (radius - (major ? 10 : 0)), y: sin(a.radians) * (radius - (major ? 10 : 0)))
            }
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
    private func format(_ t: ClockTime) -> String {
        WakeSchedule.referenceDate(hour: t.hour, minute: t.minute).formatted(date: .omitted, time: .shortened)
    }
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
