// WakeLock "Signature" design system (Figma: 04 · Prototype A, Direction D).
// Tokens, type helpers and the reusable pieces every screen is built from: the comb of silent
// pulses, header status, alarm chips, slide to wake, hold to confirm, check rows and buttons.
import SwiftUI
import UIKit

// MARK: - Colour tokens

extension Color {
    init(wlHex hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: 1)
    }

    // bg
    static let bgBase = Color(wlHex: 0x000000)
    static let bgRaised = Color(wlHex: 0x0C0C0E)
    static let bgElevated = Color(wlHex: 0x161618)
    // line
    static let lineHairline = Color(wlHex: 0x1E1E21)
    static let lineStrong = Color(wlHex: 0x2C2C30)
    // text
    static let textPrimary = Color(wlHex: 0xF5F5F7)
    static let textSecondary = Color(wlHex: 0x9A9AA1)
    static let textTertiary = Color(wlHex: 0x5E5E65)
    static let textQuaternary = Color(wlHex: 0x3A3A3F)
    // accent + status
    static let ember = Color(wlHex: 0xFF6B1A)
    static let statusArmed = Color(wlHex: 0x3DDC84)
    static let statusWarning = Color(wlHex: 0xFFB224)
    static let statusCritical = Color(wlHex: 0xFF4D45)
}

// MARK: - Type

/// 11 pt semibold, uppercase, tracked. Scales with Dynamic Type (caption2).
struct Eyebrow: View {
    let text: String
    var color: Color = .textTertiary

    var body: some View {
        Text(text.uppercased())
            .font(.caption2.weight(.semibold))
            .tracking(1.6)
            .foregroundStyle(color)
            .accessibilityLabel(text)
    }
}

/// Screen title (Title/1, 28 pt bold).
struct ScreenTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.title.weight(.bold))
            .foregroundStyle(Color.textPrimary)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Locale-aware clock pieces: "6:30" / "18:30" without the AM/PM marker, and the marker itself.
enum ClockFormat {
    private static let formatter = DateFormatter()

    static var uses12Hour: Bool {
        (DateFormatter.dateFormat(fromTemplate: "j", options: 0, locale: .current) ?? "").contains("a")
    }

    static func digits(_ date: Date) -> String {
        var t = date.formatted(date: .omitted, time: .shortened)
        for symbol in [formatter.amSymbol, formatter.pmSymbol] {
            if let symbol, !symbol.isEmpty { t = t.replacingOccurrences(of: symbol, with: "") }
        }
        return t.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "\u{202F}\u{00A0}")))
    }

    static func meridiem(_ date: Date) -> String? {
        guard uses12Hour else { return nil }
        return Calendar.autoupdatingCurrent.component(.hour, from: date) < 12 ? formatter.amSymbol : formatter.pmSymbol
    }

    static func short(_ date: Date) -> String { date.formatted(date: .omitted, time: .shortened) }
}

/// The hero numerals: SF Pro Thin, ~120 pt, scaled with Dynamic Type.
struct HeroClock: View {
    let date: Date
    var dimmed = false
    @ScaledMetric(relativeTo: .largeTitle) private var size: CGFloat = 120

    init(date: Date, dimmed: Bool = false) {
        self.date = date
        self.dimmed = dimmed
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(ClockFormat.digits(date))
                .font(.system(size: size, weight: .thin))
                .monospacedDigit()
                .foregroundStyle(dimmed ? Color.textTertiary : Color.textPrimary)
            if let m = ClockFormat.meridiem(date) {
                Text(m)
                    .font(.title2.weight(.medium))
                    .foregroundStyle(dimmed ? Color.textQuaternary : Color.textSecondary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ClockFormat.short(date))
    }
}

/// Free text in the hero numeral style ("0:09", "You're up.").
struct HeroText: View {
    let text: String
    var size: CGFloat = 120
    var dimmed = false
    @ScaledMetric(relativeTo: .largeTitle) private var scale: CGFloat = 1

    init(text: String, size: CGFloat = 120, dimmed: Bool = false) {
        self.text = text
        self.size = size
        self.dimmed = dimmed
    }

    var body: some View {
        Text(text)
            .font(.system(size: size * scale, weight: .thin))
            .monospacedDigit()
            .foregroundStyle(dimmed ? Color.textTertiary : Color.textPrimary)
            .lineLimit(1)
            .minimumScaleFactor(0.4)
    }
}

// MARK: - Comb

/// The "comb" of silent pulses: thin ticks across the width, taller every 6th and 12th.
struct CombView: View {
    enum Style: Equatable {
        /// Every tick ember: the morning is locked in.
        case armed
        /// Ember up to `fraction`, the rest dim: arming in progress.
        case arming(Double)
        /// Ember up to `fraction`, the rest grey: only part of the sequence is held by iOS.
        case partial(Double)
        /// Ember, with the current pulse marked at `fraction`, gently pulsing.
        case ringing(Double)
        /// All grey: nothing scheduled.
        case off
    }

    let style: Style
    var tickCount = 72
    var height: CGFloat = 44
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var pulse = false

    init(style: Style, tickCount: Int = 72, height: CGFloat = 44) {
        self.style = style
        self.tickCount = tickCount
        self.height = height
    }

    var body: some View {
        let style = self.style
        let count = max(tickCount, 2)
        Canvas { ctx, size in
            let w: CGFloat = 1.6
            let step = (size.width - w) / CGFloat(count - 1)
            for i in 0..<count {
                let t = Double(i) / Double(count - 1)
                let major = i % 12 == 0
                let mid = i % 6 == 0
                let h = major ? size.height : (mid ? size.height * 34 / 44 : size.height * 26 / 44)
                var width = w
                var color = Color.ember
                var opacity = 1.0
                switch style {
                case .armed:
                    break
                case .arming(let f):
                    if t > f { color = .lineStrong }
                case .partial(let f):
                    if t > f { color = .textQuaternary }
                case .ringing(let f):
                    let current = Int((f * Double(count - 1)).rounded())
                    if i == current { width = 2.4 } else if i > current { opacity = 0.55 }
                case .off:
                    color = .textQuaternary
                }
                // Taper at the edges so the comb reads as a slice of a longer sequence.
                let edge = min(i, count - 1 - i)
                if edge < 4 { opacity *= 0.55 + 0.45 * Double(edge) / 4 }
                let x = CGFloat(i) * step
                let rect = CGRect(x: x, y: size.height - h, width: width, height: h)
                ctx.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(color.opacity(opacity)))
            }
        }
        .frame(height: height)
        .opacity(isRinging && pulse ? 0.65 : 1)
        .accessibilityHidden(true)
        .onAppear { startPulse() }
        .onChange(of: style) { _, _ in startPulse() }
        .onChange(of: reduceMotion) { _, _ in startPulse() }
    }

    private var isRinging: Bool {
        if case .ringing = style { return true }
        return false
    }

    /// A slow breathing pulse while ringing; off with Reduce Motion.
    private func startPulse() {
        guard isRinging, !reduceMotion else { pulse = false; return }
        guard !pulse else { return }
        withAnimation(.easeInOut(duration: 0.9).repeatForever(autoreverses: true)) { pulse = true }
    }
}

/// Start time, centre caption and end time under a comb.
struct CombLabels: View {
    let start: String
    let caption: String
    let end: String
    var captionColor: Color = .textTertiary

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(start).foregroundStyle(Color.textSecondary)
            Spacer(minLength: 8)
            Text(caption).foregroundStyle(captionColor).multilineTextAlignment(.center)
            Spacer(minLength: 8)
            Text(end).foregroundStyle(Color.textSecondary)
        }
        .font(.footnote.monospacedDigit())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Header status

enum HeaderState: Equatable {
    case locked, arming, off, attention, waking, up, paused

    var title: String {
        switch self {
        case .locked: return "Locked in"
        case .arming: return "Arming"
        case .off: return "Not locked"
        case .attention: return "Needs attention"
        case .waking: return "Waking you"
        case .up: return "Good morning"
        case .paused: return "Paused"
        }
    }

    var icon: String {
        switch self {
        case .locked: return "lock"
        case .arming: return "lock.rotation"
        case .off: return "lock.open"
        case .attention: return "exclamationmark.triangle"
        case .waking: return "waveform"
        case .up: return "sun.max"
        case .paused: return "pause.circle"
        }
    }

    var tint: Color {
        switch self {
        case .locked, .waking: return .ember
        case .arming: return .statusWarning
        case .off, .paused: return .textTertiary
        case .attention: return .statusCritical
        case .up: return .textPrimary
        }
    }
}

struct HeaderStatus: View {
    let state: HeaderState
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(state: HeaderState) {
        self.state = state
    }

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: state.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(state.tint)
                .symbolEffect(.variableColor.iterative, isActive: state == .waking && !reduceMotion)
            Text(state.title)
                .font(.body.weight(.medium))
                .foregroundStyle(state == .off || state == .paused ? Color.textSecondary : Color.textPrimary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Status: \(state.title)")
    }
}

// MARK: - Chips

struct AlarmChip: View {
    let time: String
    let detail: String
    let isOn: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(time)
                .font(.body.weight(.medium))
                .monospacedDigit()
                .foregroundStyle(isOn ? Color.textPrimary : Color.textTertiary)
            Text(detail)
                .font(.footnote)
                .foregroundStyle(isOn ? Color.textSecondary : Color.textTertiary)
        }
        .lineLimit(1)
        .padding(.horizontal, 16)
        .frame(minHeight: 45)
        .background(Capsule().fill(Color.bgRaised))
        .overlay(Capsule().strokeBorder(Color.lineHairline, lineWidth: 1))
    }
}

struct AddChip: View {
    var body: some View {
        Image(systemName: "plus")
            .font(.body.weight(.medium))
            .foregroundStyle(Color.textPrimary)
            .frame(width: 44, height: 44)
            .overlay(Circle().strokeBorder(Color.lineStrong, lineWidth: 1))
            .contentShape(Circle())
    }
}

/// Small pill under the hero ("Ready · 360/360").
struct StatusPill: View {
    let icon: String
    let text: String
    let tint: Color

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(text).foregroundStyle(Color.textSecondary).monospacedDigit()
        }
        .font(.footnote.weight(.medium))
        .padding(.horizontal, 12)
        .frame(minHeight: 31)
        .overlay(Capsule().strokeBorder(Color.lineStrong, lineWidth: 1))
        .contentShape(Capsule())
    }
}

/// Selectable capsule used for repeat modes and vibration intervals.
struct SegmentChip: View {
    let title: String
    let selected: Bool

    var body: some View {
        Text(title)
            .font(.subheadline.weight(selected ? .semibold : .regular))
            .foregroundStyle(selected ? Color.bgBase : Color.textSecondary)
            .padding(.horizontal, 14)
            .frame(minHeight: 36)
            .background(Capsule().fill(selected ? Color.textPrimary : Color.clear))
            .overlay(Capsule().strokeBorder(selected ? Color.clear : Color.lineStrong, lineWidth: 1))
            .contentShape(Capsule())
    }
}

/// Wraps its children onto as many rows as needed.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > 0 && x + size.width > maxWidth {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + rowHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0
        for view in subviews {
            let size = view.sizeThatFits(.unspecified)
            if x > bounds.minX && x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}

// MARK: - Slide to wake

struct SlideToWake: View {
    enum Mode: Equatable {
        /// Not available yet; the caption says when it opens.
        case locked(String)
        /// Available before the alarm (early dismiss).
        case available(String)
        /// The alarm is ringing or running.
        case ringing(String)
    }

    let mode: Mode
    let onComplete: () -> Void

    @State private var offset: CGFloat = 0
    @State private var done = false
    @State private var successCount = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let trackHeight: CGFloat = 72
    private let knobSize: CGFloat = 60
    private let inset: CGFloat = 6

    init(mode: Mode, onComplete: @escaping () -> Void) {
        self.mode = mode
        self.onComplete = onComplete
    }

    private var enabled: Bool {
        if case .locked = mode { return false }
        return true
    }

    private var caption: String {
        switch mode {
        case .locked(let s), .available(let s), .ringing(let s): return s
        }
    }

    var body: some View {
        GeometryReader { geo in
            let maxX = max(geo.size.width - knobSize - inset * 2, 1)
            let progress = min(max(offset / maxX, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(Color.bgRaised)
                Capsule()
                    .fill(Color.ember.opacity(0.16))
                    .frame(width: offset + knobSize + inset * 2)
                    .opacity(offset > 0 || done ? 1 : 0)
                Capsule().strokeBorder(Color.lineHairline, lineWidth: 1)
                Text(done ? "You're up" : caption)
                    .font(.body.weight(isRinging ? .medium : .regular))
                    .foregroundStyle(captionColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity)
                    .padding(.leading, done ? 0 : knobSize + inset)
                    .padding(.trailing, done ? knobSize + inset : 12)
                    .opacity(done ? 1 : max(0, 1 - progress * 1.6))
                knob
                    .offset(x: inset + offset)
            }
            .contentShape(Capsule())
            .gesture(drag(maxX: maxX))
            .onTapGesture(count: 2) {
                guard enabled, !done else { return }
                withAnimation(reduceMotion ? nil : Animation.spring(response: 0.3, dampingFraction: 0.8)) { offset = maxX }
                finish()
            }
        }
        .frame(height: trackHeight)
        .sensoryFeedback(.success, trigger: successCount)
        .onChange(of: mode) { _, _ in
            if !done { offset = 0 }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(enabled ? caption : "Slide to wake. \(caption)")
        .accessibilityHint(Text(enabled ? String("Double-tap to end this morning's alarm.") : String()))
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            guard enabled, !done else { return }
            finish()
        }
    }

    private var isRinging: Bool {
        if case .ringing = mode { return true }
        return false
    }

    private var captionColor: Color {
        if done { return .ember }
        if !enabled { return .textQuaternary }
        return isRinging ? .textPrimary : .textSecondary
    }

    private var knob: some View {
        ZStack {
            Circle().fill(enabled || done ? Color.ember : Color.bgElevated)
            Image(systemName: done ? "checkmark" : (enabled ? "arrow.right" : "lock"))
                .font(.title3.weight(.medium))
                .foregroundStyle(enabled || done ? Color.bgBase : Color.textTertiary)
        }
        .frame(width: knobSize, height: knobSize)
    }

    private func drag(maxX: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 2)
            .onChanged { value in
                guard enabled, !done else { return }
                offset = min(max(value.translation.width, 0), maxX)
            }
            .onEnded { _ in
                guard enabled, !done else { return }
                if offset >= maxX * 0.85 {
                    withAnimation(reduceMotion ? nil : Animation.easeOut(duration: 0.15)) { offset = maxX }
                    finish()
                } else {
                    withAnimation(reduceMotion ? nil : Animation.spring(response: 0.35, dampingFraction: 0.75)) { offset = 0 }
                }
            }
    }

    private func finish() {
        done = true
        successCount += 1
        onComplete()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1.2))
            withAnimation(reduceMotion ? nil : Animation.spring(response: 0.4, dampingFraction: 0.85)) {
                done = false
                offset = 0
            }
        }
    }
}

/// The visible, accessible alternative to sliding.
struct ImUpTextButton: View {
    var enabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text("I'M UP")
                .font(.body.weight(.medium))
                .foregroundStyle(enabled ? Color.textPrimary : Color.textQuaternary)
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .overlay(Capsule().strokeBorder(Color.lineStrong, lineWidth: 1))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel("I'm up")
        .accessibilityHint("Ends this morning's alarm sequence")
    }
}

// MARK: - Hold to confirm

struct HoldToConfirm: View {
    let title: String
    var duration: Double = 3
    let onConfirm: () -> Void

    @State private var holding = false
    @State private var progress: CGFloat = 0
    @State private var startedAt = Date()
    @State private var confirmedCount = 0

    init(title: String, duration: Double = 3, onConfirm: @escaping () -> Void) {
        self.title = title
        self.duration = duration
        self.onConfirm = onConfirm
    }

    var body: some View {
        VStack(spacing: 10) {
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.statusCritical.opacity(0.14))
                    Capsule()
                        .fill(Color.statusCritical)
                        .frame(width: max(geo.size.width * progress, progress > 0 ? 56 : 0))
                    TimelineView(.periodic(from: .now, by: 0.1)) { context in
                        Text(label(now: context.date))
                            .font(.body.weight(.semibold))
                            .monospacedDigit()
                            .foregroundStyle(holding ? Color.textPrimary : Color.statusCritical)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .frame(height: 56)
            .contentShape(Capsule())
            .onLongPressGesture(minimumDuration: duration, maximumDistance: 40, perform: {
                holding = false
                confirmedCount += 1
                onConfirm()
            }, onPressingChanged: { pressing in
                holding = pressing
                if pressing {
                    startedAt = Date()
                    withAnimation(.linear(duration: duration)) { progress = 1 }
                } else {
                    withAnimation(.easeOut(duration: 0.2)) { progress = 0 }
                }
            })
            .sensoryFeedback(.success, trigger: confirmedCount)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(title)
            .accessibilityHint("Double-tap to confirm.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction {
                confirmedCount += 1
                onConfirm()
            }

            Text(holding ? "Release now to cancel." : "Hold for \(Int(duration.rounded())) seconds. Release to cancel.")
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .accessibilityHidden(true)
        }
    }

    private func label(now: Date) -> String {
        guard holding else { return title }
        let left = max(1, Int((duration - now.timeIntervalSince(startedAt)).rounded(.up)))
        return "Keep holding · \(left) s"
    }
}

// MARK: - Rows

struct CheckRow: View {
    enum Status { case ok, warn, fail, pending }

    let status: Status
    let title: String
    var subtitle: String?
    var value: String?
    var showsChevron = false

    var body: some View {
        HStack(alignment: .center, spacing: 14) {
            badge
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.body)
                    .foregroundStyle(Color.textPrimary)
                if let subtitle {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(Color.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(.footnote)
                    .foregroundStyle(valueColor)
                    .multilineTextAlignment(.trailing)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.textTertiary)
            }
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color.lineHairline).frame(height: 1)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
        .accessibilityValue(statusWord)
    }

    private var statusWord: String {
        switch status {
        case .ok: return "OK"
        case .warn: return "Needs attention"
        case .fail: return "Problem"
        case .pending: return "Not checked"
        }
    }

    private var valueColor: Color {
        switch status {
        case .warn: return .statusWarning
        case .fail: return .statusCritical
        default: return .textTertiary
        }
    }

    @ViewBuilder
    private var badge: some View {
        switch status {
        case .ok:
            badgeCircle(color: .statusArmed, icon: "checkmark")
        case .warn:
            badgeCircle(color: .statusWarning, icon: "exclamationmark.triangle.fill")
        case .fail:
            badgeCircle(color: .statusCritical, icon: "xmark")
        case .pending:
            Circle()
                .strokeBorder(Color.lineStrong, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                .frame(width: 28, height: 28)
        }
    }

    private func badgeCircle(color: Color, icon: String) -> some View {
        ZStack {
            Circle().fill(color.opacity(0.16))
            Image(systemName: icon)
                .font(.caption.weight(.bold))
                .foregroundStyle(color)
        }
        .frame(width: 28, height: 28)
    }
}

/// A grouped settings row: title, value, chevron.
struct SettingsRow: View {
    let title: String
    var value: String?
    var titleColor: Color = .textPrimary
    var valueColor: Color = .textSecondary
    var showsChevron = true

    var body: some View {
        HStack(spacing: 8) {
            Text(title).font(.body).foregroundStyle(titleColor)
            Spacer(minLength: 8)
            if let value {
                Text(value).font(.body).foregroundStyle(valueColor).monospacedDigit().lineLimit(1)
            }
            if showsChevron {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Color.textTertiary)
            }
        }
        .padding(.horizontal, 16)
        .frame(minHeight: 52)
        .background(Color.bgRaised)
        .contentShape(Rectangle())
    }
}

/// A group of settings rows separated by hairlines.
struct SettingsGroup<Content: View>: View {
    var title: String?
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Eyebrow(text: title).padding(.leading, 4)
            }
            VStack(spacing: 1) { content }
                .background(Color.lineHairline)
                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
    }
}

/// A bulleted line with a small leading icon (Allow Alarms, Emergency disarm).
struct IconLine: View {
    let icon: String
    let text: String
    var color: Color = .textSecondary

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: icon)
                .font(.footnote)
                .foregroundStyle(Color.textTertiary)
                .frame(width: 18)
            Text(text).font(.subheadline).foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Numbered step line (error screens).
struct StepLine: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("\(number)").font(.subheadline.monospacedDigit()).foregroundStyle(Color.textTertiary)
            Text(text).font(.body).foregroundStyle(Color.textPrimary)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 14)
        .overlay(alignment: .bottom) { Rectangle().fill(Color.lineHairline).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

/// 56 pt circular glyph at the top of explanatory screens.
struct GlyphCircle: View {
    let icon: String
    var tint: Color = .textPrimary
    var filled = false

    var body: some View {
        ZStack {
            if filled {
                Circle().fill(tint.opacity(0.16))
            } else {
                Circle().strokeBorder(Color.lineStrong, lineWidth: 1)
            }
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(tint)
        }
        .frame(width: 56, height: 56)
        .accessibilityHidden(true)
    }
}

// MARK: - Buttons

struct WLButtonStyle: ButtonStyle {
    enum Kind { case primary, secondary, outline, destructive }
    var kind: Kind = .primary
    @Environment(\.isEnabled) private var isEnabled

    init(kind: Kind = .primary) {
        self.kind = kind
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(foreground)
            .padding(.horizontal, 20)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Capsule().fill(background))
            .overlay(Capsule().strokeBorder(kind == .outline ? Color.lineStrong : Color.clear, lineWidth: 1))
            .contentShape(Capsule())
            .opacity(isEnabled ? (configuration.isPressed ? 0.8 : 1) : 0.4)
            .scaleEffect(configuration.isPressed ? 0.98 : 1)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }

    private var foreground: Color {
        switch kind {
        case .primary: return .bgBase
        case .secondary: return .textPrimary
        case .outline: return .textSecondary
        case .destructive: return .textPrimary
        }
    }

    private var background: Color {
        switch kind {
        case .primary: return .textPrimary
        case .secondary: return .bgElevated
        case .outline: return .clear
        case .destructive: return .statusCritical
        }
    }
}

/// Plain text button in the sheet headers ("Cancel", "Save", "Done").
struct HeaderTextButton: View {
    let title: String
    var emphasized = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.body.weight(emphasized ? .semibold : .regular))
                .foregroundStyle(emphasized ? Color.textPrimary : Color.textSecondary)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Header of a custom sheet: leading button, centred title, trailing button.
struct SheetHeader: View {
    let title: String
    var leading: (title: String, action: () -> Void)?
    var trailing: (title: String, action: () -> Void)?
    var trailingDisabled = false

    var body: some View {
        ZStack {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.textPrimary)
                .accessibilityAddTraits(.isHeader)
            HStack {
                if let leading {
                    HeaderTextButton(title: leading.title, action: leading.action)
                }
                Spacer()
                if let trailing {
                    HeaderTextButton(title: trailing.title, emphasized: true, action: trailing.action)
                        .disabled(trailingDisabled)
                        .opacity(trailingDisabled ? 0.4 : 1)
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
    }
}

// MARK: - Screen chrome

extension View {
    /// True-black, dark-only screen background.
    func wlScreen() -> some View {
        self
            .background(Color.bgBase.ignoresSafeArea())
            .preferredColorScheme(.dark)
    }

    /// Raised sheet background (bg/raised) with the system grabber.
    func wlSheet() -> some View {
        self
            .background(Color.bgRaised.ignoresSafeArea())
            .presentationDragIndicator(.visible)
            .presentationBackground(Color.bgRaised)
            .preferredColorScheme(.dark)
    }
}

enum WL {
    /// Side margin used by every screen (Figma: 24 pt content, 20 pt buttons).
    static let margin: CGFloat = 24
    static let buttonMargin: CGFloat = 20

    static func openSystemSettings() {
        if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
    }
}
