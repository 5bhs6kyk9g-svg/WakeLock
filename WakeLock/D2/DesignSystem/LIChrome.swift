// LI chrome: Sheet (LI/Sheet 10:415) and the floating Tab Bar (LI/Tab Bar 6:379).
import SwiftUI

// MARK: - Sheet

/// Sheet content frame: title row with a close button, scrollable body, optional footer pinned
/// above the home indicator (primary action). Present with `.sheet { LISheet(...) { ... } }`.
struct LISheet<Content: View, Footer: View>: View {
    let title: String
    var subtitle: String?
    let onClose: () -> Void
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    init(_ title: String, subtitle: String? = nil, onClose: @escaping () -> Void,
         @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer = { EmptyView() }) {
        self.title = title
        self.subtitle = subtitle
        self.onClose = onClose
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    Text(title).liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                    if let subtitle {
                        Text(subtitle).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    }
                }
                Spacer(minLength: LI.Space.s8)
                LIIconButton(icon: .close, accessibilityLabel: "Close", action: onClose)
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.top, LI.Space.s24)
            .padding(.bottom, LI.Space.s16)
            ScrollView {
                content
                    .padding(.horizontal, LI.Space.margin)
                    .padding(.bottom, LI.Space.s24)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            footer
                .padding(.horizontal, LI.Space.s20)
                .padding(.bottom, LI.Space.s8)
        }
        .liSheetPresentation()
    }
}

extension View {
    /// Surface/1 sheet with the system grabber and the XL corner radius.
    func liSheetPresentation() -> some View {
        self
            .presentationDragIndicator(.visible)
            .presentationBackground(LI.Colors.surface1)
            .presentationCornerRadius(LI.Radius.xl)
    }
}

// MARK: - Tab bar

/// Floating capsule tab bar (iOS 26 style, material blur): Today · Plan · Progress. Active =
/// surface/3 capsule + primary label (not colour only). Hidden by the shell in takeovers and
/// on pushed Settings; `dimmed` in lights out (labels stay ≥ 4.5:1, targets ≥ 44 pt).
struct LITabBar: View {
    @Binding var selection: D2Tab
    var dimmed = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 0) {
            ForEach(D2Tab.allCases) { tab in
                let selected = tab == selection
                Button {
                    withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { selection = tab }
                } label: {
                    VStack(spacing: LI.Space.s2) {
                        Image(systemName: Self.icon(tab).systemName)
                            .font(.system(size: 20, weight: selected ? .semibold : .regular))
                            .accessibilityHidden(true)
                        Text(tab.title).liFont(.tabLabel).lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .foregroundStyle(labelColor(selected: selected))
                    .frame(maxWidth: .infinity, minHeight: 56)
                    .background {
                        if selected {
                            Capsule().fill(LI.Colors.surface3).matchedGeometryEffect(id: "tab", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
            }
        }
        .padding(LI.Space.s4)
        .frame(maxWidth: 264)
        .background(Capsule().fill(.ultraThinMaterial))
        .background(Capsule().fill((dimmed ? LI.Colors.nightSurface : LI.Colors.surface1).opacity(0.85)))
        .overlay(Capsule().strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Tabs")
    }

    /// Dimmed lowers contrast by one token step, never below text/tertiary (4.5:1 on Dark).
    private func labelColor(selected: Bool) -> Color {
        if dimmed { return selected ? LI.Colors.textSecondary : LI.Colors.textTertiary }
        return selected ? LI.Colors.textPrimary : LI.Colors.textSecondary
    }

    static func icon(_ tab: D2Tab) -> LIIcon {
        switch tab {
        case .today: return .sun
        case .plan: return .timeline
        case .progress: return .chart
        }
    }
}
