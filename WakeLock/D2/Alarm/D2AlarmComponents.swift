// Direction 2 · Alarm: small building blocks shared by the alarm screens (LI tokens only).
import SwiftUI

/// The pulse comb (Figma 4a / S07): delivered pulses bright, scheduled ones dim. Decorative; the
/// pulse line next to it carries the information for VoiceOver.
struct D2PulseComb: View {
    /// 0...1 through the sequence.
    let fraction: Double
    var tickCount = 36

    var body: some View {
        Canvas { context, size in
            let n = max(tickCount, 2)
            let step = size.width / CGFloat(n)
            let w = max(min(step * 0.35, 3), 1)
            let done = Int((Double(n) * min(max(fraction, 0), 1)).rounded(.down))
            for i in 0..<n {
                let big = i < done
                let h = big ? size.height : size.height * 0.6
                let rect = CGRect(x: CGFloat(i) * step + (step - w) / 2, y: (size.height - h) / 2, width: w, height: h)
                context.fill(Path(roundedRect: rect, cornerRadius: w / 2),
                             with: .color(big ? LI.Colors.textPrimary : LI.Colors.borderStrong))
            }
        }
        .frame(height: 28)
        .accessibilityHidden(true)
    }
}

/// A rounded LI card.
struct D2Card<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) { content }
            .padding(LI.Space.s16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface1))
            .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
    }
}

/// A tone-bordered notice ("Alarms paused", safeguard warnings).
struct D2Notice: View {
    enum Tone { case info, warning, critical }
    let tone: Tone
    let title: String?
    let text: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: icon.systemName)
                .foregroundStyle(color)
                .frame(width: 20)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: LI.Space.s4) {
                if let title { Text(title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary) }
                Text(text).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if let actionTitle, let action {
                    Button(action: action) {
                        Text(actionTitle).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                            .frame(minHeight: LI.Space.hit, alignment: .leading)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(LI.Space.s16)
        .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(fill))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).strokeBorder(color, lineWidth: LI.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }

    private var icon: LIIcon {
        switch tone {
        case .info: return .info
        case .warning, .critical: return .warning
        }
    }
    private var color: Color {
        switch tone {
        case .info: return LI.Colors.borderStrong
        case .warning: return LI.Colors.warning
        case .critical: return LI.Colors.critical
        }
    }
    private var fill: Color {
        switch tone {
        case .info: return LI.Colors.surface1
        case .warning: return LI.Colors.warningMuted
        case .critical: return LI.Colors.criticalMuted
        }
    }
}

/// "Section label" in caps (LI/Label caps).
struct D2SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A full-width navigation row ("Test alarm · 12 pulses · about 1 minute ›").
struct D2NavRow: View {
    let title: String
    var detail: String?
    var value: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: LI.Space.s12) {
                VStack(alignment: .leading, spacing: LI.Space.s2) {
                    Text(title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                    if let detail { Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary) }
                }
                Spacer(minLength: LI.Space.s8)
                if let value { Text(value).liFont(.callout).foregroundStyle(LI.Colors.textSecondary) }
                Image(systemName: LIIcon.chevron.systemName).foregroundStyle(LI.Colors.textTertiary).accessibilityHidden(true)
            }
            .frame(minHeight: LI.Space.hit)
            .padding(.vertical, LI.Space.s8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

extension AlarmArmingStatus.Tone {
    var chipTone: LIStatusChip.Tone {
        switch self {
        case .lockedIn: return .lockedIn
        case .neutral: return .neutral
        case .warning: return .warning
        case .critical: return .critical
        }
    }
}
