// Circular sleep schedule selector, Figma concept 03A "Classic ring": a 24-hour dial with a
// bedtime handle (moon) and a wake handle (sun) that each drag independently around the ring,
// 5-minute snapping, live duration in the centre. 12 AM at the top, 6 AM on the right.
import SwiftUI

struct SleepWheel: View {
    @Binding var bedtime: ClockTime
    @Binding var wake: ClockTime
    var step = 5

    private enum Handle { case bed, wake, arc }
    @State private var dragging: Handle?
    /// For an arc drag: bedtime, wake and the touch's clock time when the drag began.
    @State private var arcStart: (bed: ClockTime, wake: ClockTime, touch: ClockTime)?
    /// Total minutes moved so far in an arc drag (accumulated, so it can go round more than half the dial).
    @State private var arcMoved = 0

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let ring = size * 0.155
            let radius = (size - ring) / 2
            let center = CGPoint(x: geo.size.width / 2, y: geo.size.height / 2)
            ZStack {
                Circle().stroke(WL.surface2, lineWidth: ring)
                    .frame(width: radius * 2, height: radius * 2)
                Circle().fill(Color(.systemBackground))
                    .frame(width: radius * 2 - ring, height: radius * 2 - ring)
                dial(radius: radius - ring / 2)
                ArcShape(start: angle(bedtime), end: angle(wake))
                    .stroke(LinearGradient(colors: [WL.accent, Color(light: 0xFFB340, dark: 0xFFB340)], startPoint: .top, endPoint: .bottom),
                            style: StrokeStyle(lineWidth: ring - 6, lineCap: .round))
                    .brightness(dragging == .arc ? 0.08 : 0)
                    .frame(width: radius * 2, height: radius * 2)
                handle(system: "moon.fill", active: dragging == .bed, size: ring - 12)
                    .position(point(bedtime, radius: radius, center: center))
                handle(system: "sun.max.fill", active: dragging == .wake, size: ring - 12)
                    .position(point(wake, radius: radius, center: center))
                // Keep the duration inside the hour labels (6PM / 6AM sit on the horizontal axis).
                let labelR = radius - ring / 2 - 26
                VStack(spacing: 2) {
                    Text(SleepPlan.describe(minutes: SleepPlan.durationMinutes(bedtime: bedtime, wake: wake)))
                        .font(.system(size: size * 0.085, weight: .light)).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .contentTransition(.numericText())
                    Text("of sleep").font(.footnote).foregroundStyle(.secondary)
                }
                .frame(maxWidth: max(0, (labelR - 30) * 2))
            }
            .contentShape(Rectangle())
            .gesture(DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let t = time(at: g.location, center: center)
                    if dragging == nil {
                        // Like Apple's Clock: grab the moon or sun to move that end; grab the
                        // orange band between them to slide both and keep the same sleep length.
                        let start = g.startLocation
                        let pb = point(bedtime, radius: radius, center: center), pw = point(wake, radius: radius, center: center)
                        let db = dist(start, pb), dw = dist(start, pw)
                        let grab = ring * 0.75
                        let fromCentre = dist(start, center)
                        let onRing = abs(fromCentre - radius) <= ring * 0.75
                        let startTime = time(at: start, center: center)
                        let onArc = onRing && bedtime.minutes(until: startTime) < bedtime.minutes(until: wake)
                        if min(db, dw) <= grab {
                            dragging = db <= dw ? .bed : .wake
                        } else if onArc {
                            dragging = .arc
                            arcStart = (bedtime, wake, startTime); arcMoved = 0
                        } else {
                            dragging = db <= dw ? .bed : .wake
                        }
                    }
                    switch dragging {
                    case .bed:
                        let snapped = t.rounded(to: step)
                        if snapped != bedtime { bedtime = snapped; tick() }
                    case .wake:
                        let snapped = t.rounded(to: step)
                        if snapped != wake { wake = snapped; tick() }
                    case .arc:
                        guard let a = arcStart else { break }
                        // Add this movement's signed shift (short way round) to the running total.
                        var d = a.touch.minutes(until: t)
                        if d > 720 { d -= 1440 }
                        arcMoved += d
                        arcStart = (a.bed, a.wake, t)
                        let delta = Int((Double(arcMoved) / Double(step)).rounded()) * step
                        let nb = ClockTime(minutes: ((a.bed.minutes + delta) % 1440 + 1440) % 1440)
                        let nw = ClockTime(minutes: ((a.wake.minutes + delta) % 1440 + 1440) % 1440)
                        if nb != bedtime || nw != wake { bedtime = nb; wake = nw; tick() }
                    case nil: break
                    }
                }
                .onEnded { _ in dragging = nil; arcStart = nil; arcMoved = 0 })
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Sleep schedule: bedtime \(format(bedtime)), wake \(format(wake)), \(SleepPlan.describe(minutes: SleepPlan.durationMinutes(bedtime: bedtime, wake: wake)))")
        .accessibilityAdjustableAction { dir in
            wake = ClockTime(minutes: wake.minutes + (dir == .increment ? step : -step))
        }
    }

    private func handle(system: String, active: Bool, size: CGFloat) -> some View {
        Image(systemName: system)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(WL.accent)
            .frame(width: size, height: size)
            .background(Circle().fill(Color(.secondarySystemBackground)))
            .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
            .scaleEffect(active ? 1.15 : 1)
            .animation(.snappy(duration: 0.15), value: active)
    }

    /// Hour labels every 2 hours (12AM / 6AM / 12PM / 6PM spelled out), dots between.
    private func dial(radius: CGFloat) -> some View {
        let labelR = radius - 26, dotR = radius - 10
        return ZStack {
            ForEach(0..<48) { i in
                let a = Angle.degrees(Double(i) / 48 * 360 - 90)
                Circle().fill(Color.secondary.opacity(i % 4 == 0 ? 0.7 : 0.35))
                    .frame(width: i % 4 == 0 ? 3 : 2, height: i % 4 == 0 ? 3 : 2)
                    .offset(x: cos(a.radians) * dotR, y: sin(a.radians) * dotR)
            }
            ForEach(0..<12) { i in
                let h = i * 2
                let a = Angle.degrees(Double(h) / 24 * 360 - 90)
                Text(Self.hourLabel(h))
                    .font(.system(size: h % 6 == 0 ? 11 : 11, weight: h % 6 == 0 ? .semibold : .regular))
                    .foregroundStyle(h % 6 == 0 ? .primary : .secondary)
                    .offset(x: cos(a.radians) * labelR, y: sin(a.radians) * labelR)
            }
        }
    }

    static func hourLabel(_ h: Int) -> String {
        switch h {
        case 0: return "12AM"
        case 6: return "6AM"
        case 12: return "12PM"
        case 18: return "6PM"
        default: return "\(h % 12 == 0 ? 12 : h % 12)"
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

/// Bedtime / wake cards and the duration note shown under the wheel (03A).
struct SleepTimesCards: View {
    let bedtime: ClockTime
    let wake: ClockTime

    var body: some View {
        let minutes = SleepPlan.durationMinutes(bedtime: bedtime, wake: wake)
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                card(icon: "moon.fill", title: "Bedtime", time: bedtime)
                card(icon: "sun.max.fill", title: "Wake", time: wake)
            }
            Group {
                if minutes < 7 * 60 {
                    Label("Under 7 hr of sleep", systemImage: "exclamationmark.triangle.fill").foregroundStyle(WL.accent)
                } else if minutes <= 9 * 60 {
                    HStack(spacing: 6) {
                        Image(systemName: "checkmark").foregroundStyle(WL.success)
                        Text("Within 7–9 hr").foregroundStyle(.secondary)
                    }
                } else {
                    Label("Over 9 hr", systemImage: "info.circle").foregroundStyle(.secondary)
                }
            }
            .font(.footnote)
        }
    }

    private func card(icon: String, title: String, time: ClockTime) -> some View {
        VStack(spacing: 4) {
            Label(title.uppercased(), systemImage: icon).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            Text(WakeSchedule.referenceDate(hour: time.hour, minute: time.minute).formatted(date: .omitted, time: .shortened))
                .font(.system(size: 26, weight: .regular)).monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: WL.cardRadius, style: .continuous).fill(WL.surface2))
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
