// Shared pieces of the Direction 2 onboarding screens (Figma page 05 section 51:1215): the top
// bar (Back 44 pt, progress track, "1 of 4", Skip), the title block (LI/Label Caps eyebrow +
// 34 pt Light display line + LI/Callout), option cards (OB-01), choice rows (B1–B9), permission
// rows (A2 / B12) and the WakeLock wordmark (OB-00).
import SwiftUI

// MARK: - Wordmark

/// LI/Mark (Shackle Clock, Mono) + "WakeLock" in LI/Wordmark. The mark's vector isn't in the
/// asset catalogue yet, so a lock glyph in a circle stands in at the same size (48 pt).
struct D2OBWordmark: View {
    var body: some View {
        HStack(spacing: LI.Space.s12) {
            ZStack {
                Circle().fill(LI.Colors.textPrimary)
                Image(systemName: "lock.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(LI.Colors.textInverse)
            }
            .frame(width: 48, height: 48)
            .accessibilityHidden(true)
            Text("WakeLock")
                .liFont(.wordmark)
                .foregroundStyle(LI.Colors.textPrimary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("WakeLock")
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Top bar

struct D2OBTopBar: View {
    /// (index, total) or nil for no counter.
    var progress: (index: Int, total: Int)?
    var onBack: (() -> Void)?
    var onSkip: (() -> Void)?

    var body: some View {
        HStack(spacing: LI.Space.s12) {
            if let onBack {
                Button(action: onBack) {
                    Image(systemName: "chevron.left")
                        .font(.body.weight(.medium))
                        .foregroundStyle(LI.Colors.textSecondary)
                        .frame(width: LI.Space.hit, height: LI.Space.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
            } else {
                Color.clear.frame(width: LI.Space.hit, height: LI.Space.hit).accessibilityHidden(true)
            }
            if let p = progress {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(LI.Colors.surface3)
                        Capsule().fill(LI.Colors.textPrimary)
                            .frame(width: geo.size.width * CGFloat(p.index) / CGFloat(max(p.total, 1)))
                    }
                }
                .frame(height: 2)
                .accessibilityHidden(true)
                Text("\(p.index) of \(p.total)")
                    .liFont(.caption)
                    .monospacedDigit()
                    .foregroundStyle(LI.Colors.textTertiary)
                    .fixedSize()
                    .accessibilityLabel("Step \(p.index) of \(p.total)")
            } else {
                Spacer(minLength: 0)
            }
            if let onSkip {
                LITextButton("Skip", tone: .secondary, action: onSkip)
                    .fixedSize()
                    .accessibilityHint("Skips the rest of setup")
            }
        }
        .padding(.leading, LI.Space.s8)
        .padding(.trailing, LI.Space.s16)
        .frame(minHeight: LI.Space.hit)
    }
}

// MARK: - Title block

struct D2OBTitle: View {
    var eyebrow: String?
    let title: String
    var detail: String?
    /// 6a uses LI/Title/L (34 Bold); the D1 onboarding screens use 34 Light.
    var bold = false

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            if let eyebrow {
                Text(eyebrow)
                    .liFont(.labelCaps)
                    .foregroundStyle(LI.Colors.textSecondary)
            }
            Text(title)
                .liFont(.titleL)
                .fontWeight(bold ? .bold : .light)
                .foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let detail {
                Text(detail)
                    .liFont(.callout)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, LI.Space.s4)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Option card (OB-01)

struct D2OBOptionCard: View {
    let icon: LIIcon
    let title: String
    let detail: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(alignment: .center, spacing: LI.Space.s12) {
                Image(systemName: icon.systemName)
                    .font(.body)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .frame(width: 20)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    Text(title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                    Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: LI.Space.s8)
                Image(systemName: LIIcon.chevron.systemName)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(LI.Colors.textTertiary)
                    .accessibilityHidden(true)
            }
            .padding(LI.Space.s16)
            .frame(maxWidth: .infinity, minHeight: 88, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface1))
            .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Choice list (one answer per question screen)

struct D2OBChoiceList<Value: Hashable>: View {
    let options: [(value: Value, title: String, detail: String?)]
    @Binding var selection: Value

    var body: some View {
        VStack(spacing: LI.Space.s8) {
            ForEach(options.indices, id: \.self) { i in
                let o = options[i]
                let selected = o.value == selection
                Button { selection = o.value } label: {
                    HStack(alignment: .center, spacing: LI.Space.s12) {
                        Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                            .font(.title3)
                            .foregroundStyle(selected ? LI.Colors.textPrimary : LI.Colors.borderStrong)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: LI.Space.s2) {
                            Text(o.title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                            if let d = o.detail {
                                Text(d).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .padding(.horizontal, LI.Space.s16)
                    .padding(.vertical, LI.Space.s12)
                    .frame(maxWidth: .infinity, minHeight: 56, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                        .fill(selected ? LI.Colors.surface2 : LI.Colors.surface1))
                    .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                        .strokeBorder(selected ? LI.Colors.textPrimary : LI.Colors.borderSubtle,
                                      lineWidth: selected ? 2 : LI.Stroke.hairline))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(selected ? [.isButton, .isSelected] : .isButton)
            }
        }
    }
}

// MARK: - Permission row (A2 / B12)

struct D2OBPermissionRow: View {
    enum Status: Equatable {
        case allowed
        /// Shows the "Allow" pill.
        case ask
        /// Denied in iOS: "Open Settings".
        case denied
        /// Optional and not chosen.
        case optional
        case unavailable(String)
    }

    let icon: LIIcon
    let title: String
    let detail: String
    let state: Status
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: icon.systemName)
                .font(.body)
                .foregroundStyle(LI.Colors.textPrimary)
                .frame(width: 20)
                .padding(.top, 2)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: LI.Space.s4) {
                Text(title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: LI.Space.s8)
            trailing
        }
        .padding(LI.Space.s16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface1))
        .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
            .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
    }

    @ViewBuilder
    private var trailing: some View {
        switch state {
        case .allowed:
            Label("Allowed", systemImage: LIIcon.check.systemName)
                .liFont(.callout)
                .foregroundStyle(LI.Colors.success)
                .labelStyle(.titleAndIcon)
                .fixedSize()
        case .ask, .optional:
            Button { action?() } label: {
                Text("Allow")
                    .liFont(.headline)
                    .foregroundStyle(LI.Colors.textInverse)
                    .padding(.horizontal, LI.Space.s20)
                    .frame(minHeight: LI.Space.hit)
                    .background(Capsule().fill(LI.Colors.textPrimary))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Allow \(title)")
        case .denied:
            Button { action?() } label: {
                Text("Settings")
                    .liFont(.callout)
                    .foregroundStyle(LI.Colors.warning)
                    .frame(minHeight: LI.Space.hit)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(title) is off. Open Settings")
        case .unavailable(let why):
            Text(why)
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110, alignment: .trailing)
        }
    }
}

// MARK: - Info line

struct D2OBInfoLine: View {
    var icon: LIIcon = .info
    let text: String
    var tone: Color = LI.Colors.textSecondary

    var body: some View {
        HStack(alignment: .top, spacing: LI.Space.s12) {
            Image(systemName: icon.systemName)
                .font(.callout)
                .foregroundStyle(tone)
                .padding(.top, 2)
                .accessibilityHidden(true)
            Text(text)
                .liFont(.callout)
                .foregroundStyle(tone)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
