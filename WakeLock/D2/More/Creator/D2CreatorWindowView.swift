// Direction 2 · Creator window, Phase 1 (D1 C1a 51:1496 active, 07 on Today, C5 53:1523 ending).
// BEHIND `UIFlags.creatorWindows` (OFF). The timed native un-shield needs the Family Controls
// distribution approval and device validation; there is no engine source yet, so the window comes
// in as a `MoreCreatorWindow` and the two outcomes go out through closures. The Creator Browser
// (Phase 4, C1b–C4, C6) is NOT implemented here (out of scope; see poc/creator-browser).
//
// Honesty (REVIEW #9, GUIDANCE §5.10): native feeds are never hidden; "lock again" appears only
// when blocking is really active for this window, otherwise "reminders end". Publishing is never
// verified: "I published" is recorded as confirmed by the person.
//
// Presentation (flag on): Today hero while open, with the countdown pinned above the tab bar
// (NavPolicy `.creatorCountdown`, shell-owned); the ending state replaces the hero in the last
// two minutes.
import SwiftUI

struct D2CreatorWindowView: View {
    let window: MoreCreatorWindow
    /// "Leave now": close the window early (neutral, not a miss).
    let onLeaveNow: () -> Void
    /// "I published": user-confirmed evidence.
    let onPublished: () -> Void
    @State private var published = false

    var body: some View {
        if UIFlags.creatorWindows {
            TimelineView(.periodic(from: .now, by: 1)) { context in
                content(now: context.date)
            }
        } else {
            D2FlagOffNotice(feature: "Creator window")
        }
    }

    private func content(now: Date) -> some View {
        let cal = Calendar.autoupdatingCurrent
        let style = D2EngineAdapter.clockStyle
        let ending = window.isEnding(at: now)
        return VStack(alignment: .leading, spacing: LI.Space.s20) {
            Text(window.eyebrow(calendar: cal, style: style))
                .liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            Text(MoreCreatorWindow.ownerLine)
                .liFont(.titleL).fontWeight(.light)
                .foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: LI.Space.s4) {
                Text(ending ? "Window closes in" : "Left in this window")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                LICountdown(target: window.end, style: .timer, size: .countdownL)
            }
            Text(ending ? window.endingLine(calendar: cal, style: style) : window.openLine(calendar: cal, style: style))
                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if published {
                Text(MoreCreatorWindow.publishedLine).liFont(.guidance).foregroundStyle(LI.Colors.textPrimary)
            }
            VStack(spacing: LI.Space.s12) {
                LIButton("Leave now", icon: .lock, action: onLeaveNow)
                if !published {
                    LIButton("I published", variant: .secondary) {
                        published = true
                        onPublished()
                    }
                }
            }
            Text(MoreCreatorWindow.notSeenLine)
                .liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, LI.Space.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
