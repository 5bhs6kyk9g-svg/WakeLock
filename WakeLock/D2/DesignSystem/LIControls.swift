// LI/Toggle (5:135), LI/Segmented Control (5:206) and LI/Status Chip (6:86).
import SwiftUI

// MARK: - Toggle

/// 51 × 31 visual in a ≥ 44 pt row. On = off-white track (not green, not ivory): calm, legible,
/// consistent with primary actions. Use with the standard `Toggle`, so VoiceOver gets the
/// switch trait and value for free: `Toggle("Daily philosophy", isOn: $on).toggleStyle(LIToggleStyle())`.
struct LIToggleStyle: ToggleStyle {
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: LI.Space.s12) {
                configuration.label
                    .liFont(.body)
                    .foregroundStyle(isEnabled ? LI.Colors.textPrimary : LI.Colors.textTertiary)
                Spacer(minLength: LI.Space.s8)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule()
                        .fill(configuration.isOn ? LI.Colors.textPrimary : LI.Colors.surface3)
                        .overlay(Capsule().strokeBorder(configuration.isOn ? .clear : LI.Colors.borderStrong,
                                                        lineWidth: LI.Stroke.hairline))
                        .frame(width: 51, height: 31)
                    Circle()
                        .fill(configuration.isOn ? LI.Colors.bg : LI.Colors.textSecondary)
                        .frame(width: 25, height: 25)
                        .padding(3)
                }
                .opacity(isEnabled ? 1 : 0.4)
                .animation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion), value: configuration.isOn)
            }
            .frame(minHeight: LI.Space.hit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityRepresentation { Toggle(isOn: configuration.$isOn) { configuration.label } }
    }
}

// MARK: - Segmented control

/// Today / Tomorrow / Week, Weekdays / Weekends, Day / Week / Month / Year. Max 4 segments.
/// Selected = surface/3 with a hairline border and primary label (not colour only).
struct LISegmented<Value: Hashable>: View {
    let options: [(value: Value, title: String)]
    @Binding var selection: Value
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns

    init(_ options: [(value: Value, title: String)], selection: Binding<Value>) {
        precondition(options.count <= 4, "LI/Segmented Control: max 4 segments")
        self.options = options
        _selection = selection
    }

    var body: some View {
        HStack(spacing: 0) {
            ForEach(options.indices, id: \.self) { i in
                let option = options[i]
                let selected = option.value == selection
                Button {
                    withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { selection = option.value }
                } label: {
                    Text(option.title)
                        .liFont(.callout)
                        .fontWeight(selected ? .semibold : .regular)
                        .foregroundStyle(selected ? LI.Colors.textPrimary : LI.Colors.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: LI.Radius.sm - 2, style: .continuous)
                                    .fill(LI.Colors.surface3)
                                    .overlay(RoundedRectangle(cornerRadius: LI.Radius.sm - 2, style: .continuous)
                                        .strokeBorder(LI.Colors.borderStrong, lineWidth: LI.Stroke.hairline))
                                    .matchedGeometryEffect(id: "selection", in: ns)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? [.isSelected] : [])
            }
        }
        .padding(LI.Space.s2)
        .frame(minHeight: LI.Space.hit)
        .background(RoundedRectangle(cornerRadius: LI.Radius.sm, style: .continuous).fill(LI.Colors.surface1))
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Status chip

/// Small capsule status label: "LOCKED IN", "DONE", "LATE", "MISSED", "Committed".
/// Locked in = a SOLID ivory chip with dark type (the accent's only job). Status tones use a
/// muted fill + tone border + an icon or word, never colour alone.
struct LIStatusChip: View {
    enum Tone: CaseIterable {
        case neutral
        case lockedIn
        case success
        case warning
        case critical
    }

    let text: String
    var tone: Tone = .neutral
    var icon: LIIcon?

    init(_ text: String, tone: Tone = .neutral, icon: LIIcon? = nil) {
        self.text = text
        self.tone = tone
        self.icon = icon
    }

    var body: some View {
        HStack(spacing: LI.Space.s4) {
            if tone == .lockedIn && icon == nil {
                Circle().fill(LI.Colors.textInverse).frame(width: 5, height: 5).accessibilityHidden(true)
            }
            if let icon { Image(systemName: icon.systemName).font(.caption2.weight(.bold)).accessibilityHidden(true) }
            Text(text).liFont(.labelCaps).lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, LI.Space.s8)
        .padding(.vertical, LI.Space.s4)
        .background(Capsule().fill(fill))
        .overlay(Capsule().strokeBorder(border, lineWidth: LI.Stroke.hairline))
        .accessibilityElement(children: .combine)
    }

    private var foreground: Color {
        switch tone {
        case .neutral: return LI.Colors.textSecondary
        case .lockedIn: return LI.Colors.textInverse
        case .success: return LI.Colors.success
        case .warning: return LI.Colors.warning
        case .critical: return LI.Colors.critical
        }
    }

    private var fill: Color {
        switch tone {
        case .neutral: return .clear
        case .lockedIn: return LI.Colors.accent
        case .success: return LI.Colors.successMuted
        case .warning: return LI.Colors.warningMuted
        case .critical: return LI.Colors.criticalMuted
        }
    }

    private var border: Color {
        switch tone {
        case .neutral: return LI.Colors.borderStrong
        case .lockedIn: return .clear
        case .success: return LI.Colors.success
        case .warning: return LI.Colors.warning
        case .critical: return LI.Colors.critical
        }
    }
}
