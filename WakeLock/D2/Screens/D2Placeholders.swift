// Shared pieces left over from the phase-1 placeholder screens. The placeholders themselves were
// replaced in phase 2 (Today → WakeLock/D2/Today, Plan → WakeLock/D2/Plan, Progress →
// WakeLock/D2/Progress, Emergency hub → WakeLock/D2/Alarm/D2EmergencyHubView). See
// docs/D2_IMPLEMENTATION.md.
import SwiftUI

// MARK: - Shared header

struct D2Header: View {
    let eyebrow: String
    var title: String?
    var trailingText: String?
    let openSettings: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: LI.Space.s8) {
            VStack(alignment: .leading, spacing: LI.Space.s4) {
                Text(eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                if let title {
                    Text(title).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                }
            }
            Spacer(minLength: LI.Space.s8)
            if let trailingText {
                Text(trailingText).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            }
            LIIconButton(icon: .gear, accessibilityLabel: "Settings", action: openSettings)
        }
    }
}
