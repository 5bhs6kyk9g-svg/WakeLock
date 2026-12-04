// LI Day Dial (Figma component LI/Day Dial 7:298; Today frames 1a–1i): the 24-hour ring drawn
// from `DayDialModel` (Shared/Core/D2/DayDialModel.swift). Midnight at the top, noon at the
// bottom, time runs clockwise. The view does no time maths of its own: every angle and point
// comes from the tested model (`DayDialModel.point(forMinute:…)`, `minute(atX:y:…)`).
//
// Layers (Figma 52:1096, 296 pt): bezel · 24-h track · hour ticks (major every 6 h) · 12AM / 12PM
// labels · wind-down arc · sleep band · arcs ≥ 30 min · ticks for short items · notches for
// nested exceptions · the now hand with its pivot · the centre content · optional moon / sun
// handles (1c, the signature interaction: drag to adjust tonight, snapping to 5 min).
//
// Monochrome: status is carried by fill / dash / weight, never colour alone (kept = ivory fill,
// missed = dashed, upcoming = charcoal, now = primary). Sleep uses the night slate.
import SwiftUI

struct LIDayDial<Centre: View>: View {
    let model: DayDialModel
    /// Lights out: only the night (sleep band, wind down) in the night palette, no hand clutter.
    var nightOnly = false
    /// 1c: the draggable moon (bedtime) and sun (wake).
    var handles: DialTonightHandles?
    /// Long-press anywhere on the ring: explain the dial (REVIEW #13).
    var onExplain: (() -> Void)?
    @ViewBuilder let centre: () -> Centre

    private enum Handle { case bed, wake }
    @State private var drag: (handle: Handle, minute: Int)?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            let k = s / 296
            let shown = displayed
            ZStack {
                ring(shown, size: s, k: k)
                    .accessibilityHidden(true)
                    .contentShape(Circle())
                    .onLongPressGesture(minimumDuration: 0.45) { onExplain?() }
                centre()
                    .frame(width: s * 0.70)
                    .allowsHitTesting(false)
                if let handles, !nightOnly {
                    handleViews(handles, shown: shown, size: s, k: k)
                }
            }
            .frame(width: s, height: s)
            .coordinateSpace(.named("LIDayDial"))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Explain the dial")) { onExplain?() }
    }

    /// The model with a live handle drag applied (sleep band and wind down follow the moon).
    private var displayed: DayDialModel {
        guard let drag else { return model }
        var m = model
        guard let sleepIdx = m.items.firstIndex(where: { $0.kind == .sleep }) else { return model }
        let sleep = m.items[sleepIdx]
        switch drag.handle {
        case .bed:
            let moved = DialDrag.apply(sleep, handle: .start, toMinute: Double(drag.minute))
            let delta = moved.startMinute - sleep.startMinute
            m.items[sleepIdx] = moved
            if let w = m.items.firstIndex(where: { $0.kind == .windDown }) {
                m.items[w].startMinute = DayDialModel.normalized(m.items[w].startMinute + delta)
            }
        case .wake:
            m.items[sleepIdx] = DialDrag.apply(sleep, handle: .end, toMinute: Double(drag.minute))
        }
        return m
    }

    // MARK: Ring

    @ViewBuilder
    private func ring(_ m: DayDialModel, size s: CGFloat, k: CGFloat) -> some View {
        let trackR: CGFloat = 131 / 148          // fractions of the half size
        let trackW = 18 * k
        ZStack {
            // Bezel.
            Circle().fill(nightOnly ? LI.Colors.nightSurface : LI.Colors.bg)
            Circle().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline)
            // Track (24 h).
            Circle()
                .stroke(LI.Colors.surface2, lineWidth: trackW)
                .frame(width: s * trackR, height: s * trackR)
            // Hour ticks: minor every hour, major every 6 h.
            DialRadialLines(minutes: (0..<24).filter { $0 % 6 != 0 }.map { Double($0 * 60) },
                            inner: 115 / 148, outer: 120 / 148)
                .stroke(LI.Colors.borderStrong, lineWidth: 1)
            DialRadialLines(minutes: [0, 360, 720, 1080], inner: 110 / 148, outer: 120 / 148)
                .stroke(LI.Colors.textSecondary, lineWidth: 2)
            // 12AM / 12PM.
            Text("12AM").font(.system(size: 11 * k)).foregroundStyle(LI.Colors.textTertiary)
                .offset(y: -s / 2 * (93 / 148))
            Text("12PM").font(.system(size: 11 * k)).foregroundStyle(LI.Colors.textTertiary)
                .offset(y: s / 2 * (95 / 148))
            // Wind down (thin) and sleep (band).
            if let w = m.windDownArc {
                DialArcShape(arc: w, radius: trackR)
                    .stroke(LI.Colors.night.opacity(0.55), style: StrokeStyle(lineWidth: trackW * 0.45, lineCap: .butt))
            }
            if let band = m.sleepBand {
                DialArcShape(arc: band, radius: trackR)
                    .stroke(LI.Colors.night.opacity(nightOnly ? 1 : 0.8), style: StrokeStyle(lineWidth: trackW, lineCap: .butt))
            }
            if !nightOnly {
                // Arcs (≥ 30 min).
                ForEach(m.arcs) { arc in
                    DialArcShape(arc: arc, radius: trackR)
                        .stroke(arcColor(arc.status),
                                style: StrokeStyle(lineWidth: trackW, lineCap: .butt,
                                                   dash: arc.status == .missed || arc.status == .skipped ? [4 * k, 3 * k] : []))
                }
                // Ticks (short items) and notches (nested exceptions).
                ForEach(m.ticks) { tick in
                    let minute = DayDialModel.minute(forAngle: tick.angle)
                    if tick.isNotch {
                        DialRadialLines(minutes: [minute], inner: (131 - 9) / 148, outer: (131 - 2) / 148)
                            .stroke(LI.Colors.textPrimary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
                    } else {
                        DialRadialLines(minutes: [minute], inner: (131 - 11) / 148, outer: (131 + 11) / 148)
                            .stroke(tickColor(tick, status: m.items.first { $0.id == tick.id }?.status ?? .upcoming),
                                    style: StrokeStyle(lineWidth: 3 * k, lineCap: .round))
                    }
                }
            }
            // Now hand + pivot.
            DialRadialLines(minutes: [Double(m.nowMinute)], inner: 108 / 148, outer: 146 / 148)
                .stroke(LI.Colors.textPrimary, style: StrokeStyle(lineWidth: 2, lineCap: .round))
            let pivot = DayDialModel.point(forMinute: Double(m.nowMinute), centerX: 0, centerY: 0, radius: Double(s / 2 * (108 / 148)))
            Circle().fill(LI.Colors.textPrimary)
                .frame(width: 8 * k, height: 8 * k)
                .offset(x: pivot.x, y: pivot.y)
        }
        .frame(width: s, height: s)
    }

    private func arcColor(_ status: DialItemStatus) -> Color {
        switch status {
        case .kept: return LI.Colors.accent
        case .active: return LI.Colors.textPrimary
        case .missed, .skipped: return LI.Colors.borderStrong
        case .upcoming: return LI.Colors.surface3
        }
    }

    private func tickColor(_ tick: DialTick, status: DialItemStatus) -> Color {
        if tick.isNext { return LI.Colors.textPrimary }
        switch status {
        case .kept: return LI.Colors.accent
        case .active: return LI.Colors.textPrimary
        default: return LI.Colors.textTertiary
        }
    }

    // MARK: Handles (signature interaction)

    @ViewBuilder
    private func handleViews(_ h: DialTonightHandles, shown: DayDialModel, size s: CGFloat, k: CGFloat) -> some View {
        if let band = shown.sleepBand {
            let bedMinute = DayDialModel.minute(forAngle: band.startAngle)
            let wakeMinute = DayDialModel.minute(forAngle: band.endAngle)
            if h.bedtimeEditable {
                knob(.bed, minute: bedMinute, symbol: LIIcon.moon.systemName, size: s, k: k, onEnd: h.onBedtimeEnd)
            }
            if h.wakeEditable {
                knob(.wake, minute: wakeMinute, symbol: LIIcon.sun.systemName, size: s, k: k, onEnd: h.onWakeEnd)
            }
        }
    }

    private func knob(_ handle: Handle, minute: Double, symbol: String, size s: CGFloat, k: CGFloat,
                      onEnd: @escaping (Int) -> Void) -> some View {
        let r = Double(s / 2 * (131 / 148))
        let p = DayDialModel.point(forMinute: minute, centerX: 0, centerY: 0, radius: r)
        let active = drag?.handle == handle
        let name = handle == .bed ? "Bedtime" : "Wake"
        let current = Int(minute.rounded())
        return Image(systemName: symbol)
            .font(.system(size: 15 * k, weight: .medium))
            .foregroundStyle(LI.Colors.textPrimary)
            .frame(width: 32 * k, height: 32 * k)
            .background(Circle().fill(LI.Colors.surface2))
            .overlay(Circle().strokeBorder(active ? LI.Colors.textPrimary : LI.Colors.borderStrong, lineWidth: LI.Stroke.control))
            .scaleEffect(active && !reduceMotion ? 1.12 : 1)
            .frame(width: max(LI.Space.hit, 32 * k), height: max(LI.Space.hit, 32 * k))
            .contentShape(Circle())
            .offset(x: p.x, y: p.y)
            .gesture(
                DragGesture(minimumDistance: 0, coordinateSpace: .named("LIDayDial"))
                    .onChanged { v in
                        let raw = DayDialModel.minute(atX: v.location.x, y: v.location.y,
                                                      centerX: Double(s / 2), centerY: Double(s / 2))
                        let snapped = DayDialModel.snap(minute: raw)
                        if drag?.minute != snapped { UISelectionFeedbackGenerator().selectionChanged() }
                        drag = (handle, snapped)
                    }
                    .onEnded { _ in
                        if let d = drag, d.handle == handle { onEnd(d.minute) }
                        drag = nil
                    }
            )
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(name) handle")
            .accessibilityValue(D2Format.time(minuteOfDay: current, style: D2EngineAdapter.clockStyle))
            .accessibilityHint("Swipe up or down to move it by 5 minutes.")
            .accessibilityAdjustableAction { dir in
                let step = DayDialModel.snapStepMinutes
                onEnd(DayDialModel.normalized(DayDialModel.snap(minute: Double(current)) + (dir == .increment ? step : -step)))
            }
    }
}

/// The moon / sun handles on tonight's sleep band (1c, the signature interaction).
struct DialTonightHandles {
    /// Bedtime may be dragged (moon).
    var bedtimeEditable = true
    /// Wake may be dragged (sun).
    var wakeEditable = true
    /// Released: the snapped minute of the day for bedtime / wake.
    var onBedtimeEnd: (Int) -> Void
    var onWakeEnd: (Int) -> Void
}

// MARK: - Shapes (geometry from DayDialModel)

/// An arc on the ring, sampled through `DayDialModel.point(forMinute:…)` (clockwise, y down).
struct DialArcShape: Shape {
    let arc: DialArc
    /// Radius as a fraction of half the shape's smaller side.
    let radius: CGFloat

    func path(in rect: CGRect) -> Path {
        let r = Double(min(rect.width, rect.height) / 2 * radius)
        let start = DayDialModel.minute(forAngle: arc.startAngle)
        let span = arc.sweep / 360 * 1440
        let steps = max(Int(span / 4), 2)
        var p = Path()
        for i in 0...steps {
            let m = start + span * Double(i) / Double(steps)
            let pt = DayDialModel.point(forMinute: m, centerX: Double(rect.midX), centerY: Double(rect.midY), radius: r)
            if i == 0 { p.move(to: CGPoint(x: pt.x, y: pt.y)) } else { p.addLine(to: CGPoint(x: pt.x, y: pt.y)) }
        }
        return p
    }
}

/// Radial segments (hour ticks, item ticks, the now hand) at given minutes of the day.
struct DialRadialLines: Shape {
    let minutes: [Double]
    /// Inner / outer radius as fractions of half the shape's smaller side.
    let inner: CGFloat
    let outer: CGFloat

    func path(in rect: CGRect) -> Path {
        let half = Double(min(rect.width, rect.height) / 2)
        var p = Path()
        for m in minutes {
            let a = DayDialModel.point(forMinute: m, centerX: Double(rect.midX), centerY: Double(rect.midY), radius: half * Double(inner))
            let b = DayDialModel.point(forMinute: m, centerX: Double(rect.midX), centerY: Double(rect.midY), radius: half * Double(outer))
            p.move(to: CGPoint(x: a.x, y: a.y))
            p.addLine(to: CGPoint(x: b.x, y: b.y))
        }
        return p
    }
}
