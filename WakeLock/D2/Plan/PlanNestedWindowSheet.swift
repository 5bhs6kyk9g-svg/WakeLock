// Direction 2 · Plan: a window inside another (Figma D2 · 2h "Nested exception", 54:4705;
// ARCHITECTURE A2, one level deep). Only reachable with `UIFlags.creatorWindows` ON, and a
// PREVIEW: Creator windows have no executor yet (Family Controls distribution + the Creator
// Browser PoC), so "Add window" stays disabled and says why.
import SwiftUI

struct PlanNestedWindowSheet: View {
    let child: PlanCommitment
    let parent: PlanCommitment
    /// Other windows already nested in `parent` (for the budget line).
    let siblings: [PlanCommitment]
    let onClose: () -> Void

    @State private var placement: PlanNesting.Placement = .insideParent

    var body: some View {
        let budget = PlanNesting.budget(for: parent, children: siblings)
        LISheet(child.title, subtitle: "\(PlanTime.range(child))\(D2Format.separator)\(D2Format.duration(minutes: child.durationMinutes))\(D2Format.separator)inside \(parent.title)",
                onClose: onClose) {
            VStack(alignment: .leading, spacing: LI.Space.s12) {
                option(.insideParent, title: "Inside \(parent.title) · recommended",
                       detail: "\(parent.title)'s other blocks stay on. Only the window's apps change, for \(child.durationMinutes) min.")
                option(.replaceParent, title: "Replace \(parent.title) for this time",
                       detail: "\(child.title)'s own preset governs \(PlanTime.range(child)).")
                if let line = budget.line(strictness: parent.strictness, adding: child.durationMinutes) {
                    Text(line).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
                if !budget.allows(addingMinutes: child.durationMinutes) {
                    Text("This is over the budget for \(parent.title).").liFont(.caption).foregroundStyle(LI.Colors.warning)
                }
                Text("Preview only. Creator windows aren't enforced yet.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
            }
        } footer: {
            LIButton("Add window", variant: .primary) {}
                .disabled(true)
        }
    }

    private func option(_ value: PlanNesting.Placement, title: String, detail: String) -> some View {
        let on = placement == value
        return Button { placement = value } label: {
            HStack(alignment: .top, spacing: LI.Space.s12) {
                Image(systemName: on ? "largecircle.fill.circle" : "circle").foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: LI.Space.s2) {
                    Text(title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                    Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(LI.Space.s16)
            .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
            .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                .strokeBorder(on ? LI.Colors.accent : LI.Colors.borderSubtle, lineWidth: on ? LI.Stroke.control : LI.Stroke.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
