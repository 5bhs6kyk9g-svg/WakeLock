// Direction 2 · Focus (D1 15 config 55:5270 … 17 active, 18a/18b end early, 19 complete 56:3638).
// BEHIND `UIFlags.focusCommitments` (OFF). There is no Day engine and no per-commitment Screen
// Time restriction yet (Family Controls distribution approval + device validation pending), so
// these views are thin: every fact comes in as a `MoreFocusSession` and every outcome goes out
// through a closure. Nothing here persists, schedules or locks anything, and no copy says apps
// are locked unless `blockingActive` is true for the block.
//
// Exit rules (DECISIONS #1, MoreFocusExit, tested):
//   Flexible  → "End" + one confirm alert ("Keep going" is the default).
//   Committed → reason chip + LIHoldToConfirm(.endEarly) = 3 s.
//   Locked In → no early end; Emergency only. (Option B "5-min wait" is NOT implemented.)
// Emergency is always one tap away and separate (`onEmergency`: the shell's Emergency sheet).
//
// Presentation (when the flag is on): Flexible/Committed = Today hero (tabs visible);
// Locked In = immersive full screen (NavPolicy `.immersive`, tab bar collapsed behind the shell's
// "Plan · Progress" control). End early (Committed) = sheet. Completion = Today hero or sheet.
import SwiftUI

/// Shown instead of a flagged screen when its flag is off (never presented as operational).
struct D2FlagOffNotice: View {
    let feature: String

    var body: some View {
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            Text(feature).liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Text("Not available in this version. It needs Apple's Screen Time approval and device testing first.")
                .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(LI.Space.margin)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Active session (17 · 1e · 1f)

struct D2FocusSessionView: View {
    let session: MoreFocusSession
    /// The block ended early (Flexible: reason nil; Committed: the chosen reason).
    let onEnd: (MoreFocusEndReason?) -> Void
    /// Opens the shell's Emergency sheet (consequence → 3-s hold → logged override).
    let onEmergency: () -> Void

    @State private var confirmEnd = false
    @State private var showEndEarly = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if UIFlags.focusCommitments {
            content
        } else {
            D2FlagOffNotice(feature: session.title)
        }
    }

    private var content: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            VStack(spacing: LI.Space.s24) {
                VStack(spacing: LI.Space.s8) {
                    LIStatusChip(session.eyebrow, tone: session.strictness == .lockedIn ? .lockedIn : .neutral)
                    ring(now: now)
                    Text(D2FocusTimes.endsLine(session))
                        .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
                Text(MoreFocusSession.ownerLine)
                    .liFont(.guidance).foregroundStyle(LI.Colors.textPrimary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                Text(session.restrictionLine)
                    .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .multilineTextAlignment(.center)
                endControl
                LITextButton("Emergency", icon: .emergency, tone: .critical, action: onEmergency)
                    .accessibilityHint("Opens Emergency. Hold 3 seconds. Recorded as an override.")
            }
            .padding(.horizontal, LI.Space.margin)
            .frame(maxWidth: .infinity)
        }
        .alert("End \(session.title)?", isPresented: $confirmEnd) {
            Button("Keep going", role: .cancel) {}
            Button("End") { onEnd(nil) }
        } message: {
            Text(session.endEarlyBody(at: Date()))
        }
        .sheet(isPresented: $showEndEarly) {
            D2FocusEndEarlySheet(session: session, onEnd: { reason in
                showEndEarly = false
                onEnd(reason)
            }, onEmergency: {
                showEndEarly = false
                onEmergency()
            })
        }
    }

    /// The ring shows ELAPSED time (REVIEW: say which). Ivory = the locked-in state only.
    private func ring(now: Date) -> some View {
        let f = session.elapsedFraction(at: now)
        return ZStack {
            Circle().stroke(LI.Colors.surface3, lineWidth: LI.Stroke.ring)
            Circle().trim(from: 0, to: f)
                .stroke(session.strictness == .lockedIn ? LI.Colors.accent : LI.Colors.textPrimary,
                        style: StrokeStyle(lineWidth: LI.Stroke.ring, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .animation(LI.Motion.animation(.linear(duration: 1), reduceMotion: reduceMotion), value: f)
            VStack(spacing: LI.Space.s4) {
                LICountdown(target: session.end, style: .timer, size: .countdownL)
                Text("remaining").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
            }
        }
        .frame(width: 240, height: 240)
        .accessibilityElement(children: .combine)
        .accessibilityValue("\(Int(f * 100)) percent elapsed")
    }

    @ViewBuilder
    private var endControl: some View {
        switch session.exit {
        case .tapAndConfirm:
            LIButton("End", variant: .secondary, fullWidth: false) { confirmEnd = true }
        case .reasonAndHold:
            LIButton("End early", variant: .ghost, fullWidth: false) { showEndEarly = true }
        case .emergencyOnly:
            Text(MoreFocusExit.explanation(for: .lockedIn))
                .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
        }
    }
}

@MainActor
enum D2FocusTimes {
    static func endsLine(_ s: MoreFocusSession) -> String {
        "ends \(D2Format.time(s.end, calendar: .autoupdatingCurrent, style: D2EngineAdapter.clockStyle))"
    }
}

// MARK: - End early · Committed (18b)

struct D2FocusEndEarlySheet: View {
    let session: MoreFocusSession
    let onEnd: (MoreFocusEndReason) -> Void
    let onEmergency: () -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var reason: MoreFocusEndReason = .doneEarly

    var body: some View {
        LISheet("End \(session.title) early?", subtitle: session.endEarlyBody(at: Date()), onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                Text("Reason").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                LISegmented(MoreFocusEndReason.allCases.map { (value: $0, title: $0.title) }, selection: $reason)
                Text("In an emergency, use Emergency. It is always available and separate.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                LITextButton("Emergency", icon: .emergency, tone: .critical, action: onEmergency)
            }
        } footer: {
            VStack(spacing: LI.Space.s12) {
                LIHoldToConfirm(purpose: .endEarly, label: "Hold to end",
                                confirmationMessage: session.endEarlyBody(at: Date())) { onEnd(reason) }
                LIButton("Return to \(session.title)", variant: .secondary) { dismiss() }
            }
        }
    }
}

// MARK: - Completed (19)

struct D2FocusCompleteView: View {
    let session: MoreFocusSession
    /// The optional one-line answer the person gave ("Ask what I finished"). User-confirmed.
    var confirmedNote: String?
    let onDone: () -> Void

    var body: some View {
        if UIFlags.focusCommitments {
            VStack(alignment: .leading, spacing: LI.Space.s20) {
                HStack(spacing: LI.Space.s8) {
                    Image(systemName: LIIcon.check.systemName).foregroundStyle(LI.Colors.success)
                        .accessibilityHidden(true)
                    Text(session.completedHeadline).liFont(.titleM).foregroundStyle(LI.Colors.textPrimary)
                        .accessibilityAddTraits(.isHeader)
                }
                Text(MoreDesk.keptLine).liFont(.guidance).foregroundStyle(LI.Colors.textPrimary)
                VStack(alignment: .leading, spacing: LI.Space.s12) {
                    Text("Evidence").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    evidence(session.observedLine(calendar: .autoupdatingCurrent, style: D2EngineAdapter.clockStyle),
                             tag: "Observed")
                    if let confirmedNote, !confirmedNote.isEmpty {
                        evidence("\u{201C}\(confirmedNote)\u{201D}", tag: "You confirmed")
                    }
                    Text(MoreFocusSession.notMeasuredLine).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
                .padding(LI.Space.s16)
                .background(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous).fill(LI.Colors.surface1))
                LIButton("Done", variant: .secondary, action: onDone)
            }
            .padding(.horizontal, LI.Space.margin)
        } else {
            D2FlagOffNotice(feature: session.title)
        }
    }

    private func evidence(_ text: String, tag: String) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s4) {
            Text(text).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            LIStatusChip(tag)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Configuration (15), thin

/// A focus block draft. The caller persists it once the Day engine exists; nothing is saved here.
struct D2FocusDraft: Equatable {
    var title = "Deep Work"
    var start = Calendar.autoupdatingCurrent.date(bySettingHour: 9, minute: 0, second: 0, of: Date()) ?? Date()
    var end = Calendar.autoupdatingCurrent.date(bySettingHour: 11, minute: 0, second: 0, of: Date()) ?? Date()
    var strictness: Strictness = D2StrictnessDefault.current
    var askWhatIFinished = false
}

struct D2FocusConfigView: View {
    @State var draft = D2FocusDraft()
    let onSave: (D2FocusDraft) -> Void
    @ObservedObject private var blocking = BlockingManager.shared

    var body: some View {
        if UIFlags.focusCommitments {
            MorePageScroll {
                MoreGroup("Block") {
                    DatePicker("Starts", selection: $draft.start, displayedComponents: .hourAndMinute)
                        .liFont(.body).padding(.horizontal, LI.Space.s16).frame(minHeight: LI.Space.hit)
                    DatePicker("Ends", selection: $draft.end, displayedComponents: .hourAndMinute)
                        .liFont(.body).padding(.horizontal, LI.Space.s16).frame(minHeight: LI.Space.hit)
                }
                VStack(alignment: .leading, spacing: LI.Space.s8) {
                    Text("Strictness").liFont(.labelCaps).foregroundStyle(LI.Colors.textTertiary)
                    LISegmented(Strictness.allCases.map { (value: $0, title: $0.title) }, selection: $draft.strictness)
                    MoreNote(text: MoreFocusExit.explanation(for: draft.strictness))
                }
                MoreGroup("At the end") {
                    MoreToggleRow(title: "Ask what I finished", caption: "One line at the end · optional",
                                  isOn: $draft.askWhatIFinished, divider: false)
                }
                MoreNote(text: blocking.isProvisioned && blocking.isAuthorized
                         ? "Apps you choose are locked during this block. Phone and emergency calls always work."
                         : "Reminders only in this version: a countdown and a note at the end. Your apps stay open.")
                LIButton("Save", icon: .check) { onSave(draft) }
                    .disabled(draft.end <= draft.start)
            }
            .morePage(draft.title)
        } else {
            D2FlagOffNotice(feature: "Focus")
        }
    }
}
