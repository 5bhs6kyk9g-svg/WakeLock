// LI/Button (Figma 5:101): full-width 56 pt pill; icons always visible.
//  - primary: off-white fill, dark label. One per screen ("the brightest object on screen is
//    always the next decision"). Ivory is NEVER a button colour (it is the lock state).
//  - secondary: charcoal fill + strong border.
//  - ghost (tertiary): text only, still a 44 pt hit area.
//  - destructive: muted red, for Emergency disarm / delete only, never for ending a session
//    early (that is LIHoldToConfirm).
// Loading replaces the icon with a spinner and the label with a progressive verb ("Arming…").
import SwiftUI

struct LIButton: View {
    enum Variant: CaseIterable {
        case primary
        case secondary
        case ghost
        case destructive
    }

    let title: String
    var icon: LIIcon?
    var variant: Variant = .primary
    var isLoading = false
    /// Label shown while loading ("Arming…"). Defaults to the title.
    var loadingTitle: String?
    var fullWidth = true
    let action: () -> Void

    init(_ title: String, icon: LIIcon? = nil, variant: Variant = .primary, isLoading: Bool = false,
         loadingTitle: String? = nil, fullWidth: Bool = true, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.variant = variant
        self.isLoading = isLoading
        self.loadingTitle = loadingTitle
        self.fullWidth = fullWidth
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: LI.Space.s8) {
                if isLoading {
                    ProgressView().controlSize(.small)
                } else if let icon {
                    Image(systemName: icon.systemName)
                        .font(.body.weight(.semibold))
                        .accessibilityHidden(true)
                }
                Text(isLoading ? (loadingTitle ?? title) : title)
                    .liFont(.headline)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: fullWidth ? .infinity : nil)
            .padding(.horizontal, LI.Space.s24)
            .frame(minHeight: variant == .ghost ? LI.Space.hit : 56)
        }
        .buttonStyle(LIButtonStyle(variant: variant))
        .disabled(isLoading)
    }
}

struct LIButtonStyle: ButtonStyle {
    let variant: LIButton.Variant
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        configuration.label
            .foregroundStyle(foreground)
            .tint(foreground)
            .background(Capsule().fill(fill(pressed: pressed)))
            .overlay(Capsule().strokeBorder(border(pressed: pressed), lineWidth: LI.Stroke.hairline))
            .contentShape(Capsule())
            .animation(LI.Motion.quick, value: pressed)
    }

    private var foreground: Color {
        guard isEnabled else { return LI.Colors.textTertiary }
        switch variant {
        case .primary: return LI.Colors.textInverse
        case .secondary, .ghost: return LI.Colors.textPrimary
        case .destructive: return LI.Colors.critical
        }
    }

    private func fill(pressed: Bool) -> Color {
        guard isEnabled else { return variant == .ghost ? .clear : LI.Colors.surface2 }
        switch variant {
        case .primary: return pressed ? LI.Colors.textSecondary : LI.Colors.textPrimary
        case .secondary: return pressed ? LI.Colors.surface3 : LI.Colors.surface2
        case .ghost: return pressed ? LI.Colors.surface2 : .clear
        case .destructive: return LI.Colors.criticalMuted.opacity(pressed ? 0.7 : 1)
        }
    }

    private func border(pressed: Bool) -> Color {
        guard isEnabled else { return .clear }
        switch variant {
        case .primary, .ghost: return .clear
        case .secondary: return LI.Colors.borderStrong
        case .destructive: return LI.Colors.critical
        }
    }
}

/// A small text button for header actions and the always-visible "Emergency" entry
/// (ARCHITECTURE A3.1: 0 taps to see, 1 tap to open). 44 pt hit area.
struct LITextButton: View {
    let title: String
    var icon: LIIcon?
    var tone: Tone = .secondary
    let action: () -> Void

    enum Tone { case primary, secondary, critical }

    init(_ title: String, icon: LIIcon? = nil, tone: Tone = .secondary, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.tone = tone
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: LI.Space.s4) {
                if let icon { Image(systemName: icon.systemName).accessibilityHidden(true) }
                Text(title)
            }
            .liFont(.callout)
            .foregroundStyle(color)
            .frame(minWidth: LI.Space.hit, minHeight: LI.Space.hit)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var color: Color {
        switch tone {
        case .primary: return LI.Colors.textPrimary
        case .secondary: return LI.Colors.textSecondary
        case .critical: return LI.Colors.critical
        }
    }
}

/// Round icon-only button (gear, close). The label is spoken by VoiceOver.
struct LIIconButton: View {
    let icon: LIIcon
    let accessibilityLabel: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon.systemName)
                .font(.body.weight(.medium))
                .foregroundStyle(LI.Colors.textSecondary)
                .frame(width: LI.Space.hit, height: LI.Space.hit)
                .background(Circle().fill(LI.Colors.surface1))
                .overlay(Circle().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(accessibilityLabel)
    }
}
