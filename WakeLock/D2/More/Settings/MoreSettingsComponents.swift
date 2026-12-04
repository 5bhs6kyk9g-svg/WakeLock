// LI building blocks for the Direction 2 Settings pages (Figma S1 54:6893): a Label Caps group
// header, a surface/1 card with 16 pt corners and hairline dividers, and a 44–56 pt row
// (title, optional caption, value, chevron). Every row scales with Dynamic Type and keeps a
// ≥ 44 pt target; at accessibility sizes the value wraps under the title.
import SwiftUI

/// "ACCOUNT & SUBSCRIPTION" group header + card.
struct MoreGroup<Content: View>: View {
    let title: String?
    @ViewBuilder let content: Content

    init(_ title: String? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            if let title {
                Text(title)
                    .liFont(.labelCaps)
                    .foregroundStyle(LI.Colors.textTertiary)
                    .padding(.horizontal, LI.Space.s4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(spacing: 0) { content }
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(LI.Colors.surface1))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }
}

/// One settings row's visual. Wrap it in a Button / NavigationLink / Link (or use it bare for a
/// read-only fact). `divider` draws the inset hairline under it (all rows but the last).
struct MoreRow: View {
    enum Tone { case normal, warning, critical, success }

    let title: String
    var caption: String?
    var value: String?
    var valueTone: Tone = .normal
    var titleTone: Tone = .normal
    var icon: LIIcon?
    var showsChevron = true
    var trailingSymbol: String?
    var divider = true
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        let stacked = dynamicTypeSize.isAccessibilitySize
        HStack(alignment: .center, spacing: LI.Space.s12) {
            if let icon {
                Image(systemName: icon.systemName)
                    .font(.body)
                    .foregroundStyle(color(titleTone, fallback: LI.Colors.textSecondary))
                    .frame(width: 24)
                    .accessibilityHidden(true)
            }
            if stacked {
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    titleBlock
                    if let value { valueText(value).multilineTextAlignment(.leading) }
                }
                Spacer(minLength: 0)
            } else {
                titleBlock
                Spacer(minLength: LI.Space.s8)
                if let value { valueText(value).multilineTextAlignment(.trailing) }
            }
            if let trailingSymbol {
                Image(systemName: trailingSymbol)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LI.Colors.textTertiary)
                    .accessibilityHidden(true)
            } else if showsChevron {
                Image(systemName: LIIcon.chevron.systemName)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LI.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.horizontal, LI.Space.s16)
        .padding(.vertical, LI.Space.s8)
        .frame(minHeight: caption == nil ? LI.Space.hit : 56)
        .contentShape(Rectangle())
        .overlay(alignment: .bottom) {
            if divider {
                Rectangle().fill(LI.Colors.borderSubtle).frame(height: 1).padding(.leading, LI.Space.s16)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private var titleBlock: some View {
        VStack(alignment: .leading, spacing: LI.Space.s2) {
            Text(title)
                .liFont(.body)
                .foregroundStyle(color(titleTone, fallback: LI.Colors.textPrimary))
                .fixedSize(horizontal: false, vertical: true)
            if let caption {
                Text(caption)
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func valueText(_ v: String) -> some View {
        Text(v)
            .liFont(.callout)
            .foregroundStyle(color(valueTone, fallback: LI.Colors.textSecondary))
            .fixedSize(horizontal: false, vertical: true)
    }

    private func color(_ tone: Tone, fallback: Color) -> Color {
        switch tone {
        case .normal: return fallback
        case .warning: return LI.Colors.warning
        case .critical: return LI.Colors.critical
        case .success: return LI.Colors.success
        }
    }
}

/// A toggle row with a caption ("Daily philosophy / One line on Today in free time").
struct MoreToggleRow: View {
    let title: String
    var caption: String?
    @Binding var isOn: Bool
    var divider = true

    var body: some View {
        Toggle(isOn: $isOn) {
            VStack(alignment: .leading, spacing: LI.Space.s2) {
                Text(title)
                if let caption {
                    Text(caption)
                        .liFont(.caption)
                        .foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .toggleStyle(LIToggleStyle())
        .padding(.horizontal, LI.Space.s16)
        .padding(.vertical, LI.Space.s4)
        .frame(minHeight: caption == nil ? LI.Space.hit : 56)
        .overlay(alignment: .bottom) {
            if divider {
                Rectangle().fill(LI.Colors.borderSubtle).frame(height: 1).padding(.leading, LI.Space.s16)
            }
        }
    }
}

/// A short paragraph under a group (footnotes, honest limits).
struct MoreNote: View {
    let text: String
    var tone: MoreRow.Tone = .normal

    var body: some View {
        Text(text)
            .liFont(.caption)
            .foregroundStyle(tone == .warning ? LI.Colors.warning : LI.Colors.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, LI.Space.s4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// A pushed D2 page: LI background, inline title, back button kept (DECISIONS #5: the shell
    /// hides the tab bar while Settings is pushed).
    func morePage(_ title: String) -> some View {
        self
            .scrollBounceBehavior(.basedOnSize)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(LI.Colors.bg, for: .navigationBar)
            .liScreen()
    }
}

/// Standard scroll + padding for a D2 settings page.
struct MorePageScroll<Content: View>: View {
    @ViewBuilder let content: Content

    init(@ViewBuilder content: () -> Content) { self.content = content() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) { content }
                .padding(.horizontal, LI.Space.margin)
                .padding(.top, LI.Space.s8)
                .padding(.bottom, LI.Space.s32)
        }
    }
}
