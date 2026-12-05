// Direction 2 · Plan: a window inside another (Figma D2 · 2h "Nested exception", 54:4705;
// ARCHITECTURE A2, one level deep). Only reachable with `UIFlags.creatorWindows` ON, and a
// PREVIEW: Creator windows have no executor yet (Family Controls distribution + the Creator
// Browser PoC), so "Add window" stays disabled and says why.
// Owner decision 5 Dec 2026: no budget. The sheet only checks structure (inside the parent, no
// overlap with another window, the 15-min Screen Time minimum) and says what the window changes:
// only the restrictions it names (Instagram and TikTok), never the parent's other blocks.
import SwiftUI

struct PlanNestedWindowSheet: View {
    let child: PlanCommitment
    let parent: PlanCommitment
    /// Other windows already nested in `parent` (for the overlap check).
    let siblings: [PlanCommitment]
    let onClose: () -> Void

    @State private var placement: PlanNesting.Placement = .insideParent

    var body: some View {
        let issues = PlanNesting.issues(of: child, inside: parent, siblings: siblings)
        LISheet(child.title, subtitle: "\(PlanTime.range(child))\(D2Format.separator)\(D2Format.duration(minutes: child.durationMinutes))\(D2Format.separator)inside \(parent.title)",
                onClose: onClose) {
            VStack(alignment: .leading, spacing: LI.Space.s12) {
                option(.insideParent, title: "Inside \(parent.title) · recommended",
                       detail: PlanNesting.scopeLine(parentTitle: parent.title, liftNames: ["Instagram", "TikTok"],
                                                     minutes: child.durationMinutes))
                option(.replaceParent, title: "Replace \(parent.title) for this time",
                       detail: "\(child.title)'s own preset governs \(PlanTime.range(child)).")
                ForEach(Array(issues.enumerated()), id: \.offset) { _, issue in
                    Text(issue.message(parentTitle: parent.title)).liFont(.caption).foregroundStyle(LI.Colors.warning)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Text("Your plan, your windows: add as many as you like, any length that fits.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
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
