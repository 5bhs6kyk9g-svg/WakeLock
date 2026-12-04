// LI content components: Readiness row ("LI/Local/D2 Readiness Row" 51:1187), Guidance line
// (LI/Guidance Line 15:717), Daily philosophy (LI/Daily Philosophy 15:760), Countdown
// (LI/Countdown 7:326), Short item row ("LI/Local/D2 Short Item Row" 51:1208).
import SwiftUI

// MARK: - Readiness row

/// "Alarm 4:00 ✓ · Blocking on · Mac paired" in a 48 pt capsule; tap opens the readiness sheet.
/// Three knowable facts only: AlarmKit arming, blocking scheduled, Mac paired. Never a Watch item.
/// ✓ only on the alarm. The text comes from `ReadinessRowModel` (Shared/Core/D2/TodayState.swift).
struct LIReadinessRow: View {
    let model: ReadinessRowModel
    var action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: LI.Space.s8) {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 0) { cells(separator: true) }
                    VStack(alignment: .leading, spacing: LI.Space.s4) { cells(separator: false) }
                }
                Spacer(minLength: 0)
                if action != nil {
                    Image(systemName: LIIcon.chevron.systemName)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(LI.Colors.textTertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.leading, LI.Space.s16)
            .padding(.trailing, LI.Space.s12)
            .padding(.vertical, LI.Space.s8)
            .frame(minHeight: 48)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(LI.Colors.surface1))
            .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(model.worstTone == .critical ? LI.Colors.critical : LI.Colors.borderSubtle,
                              lineWidth: LI.Stroke.hairline))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(model.accessibilityLabel)
        .accessibilityHint(Text(verbatim: action == nil ? "" : "Opens readiness."))
        .accessibilityAddTraits(action == nil ? [] : .isButton)
    }

    @ViewBuilder
    private func cells(separator: Bool) -> some View {
        ForEach(model.cells.indices, id: \.self) { i in
            let cell = model.cells[i]
            HStack(spacing: 0) {
                if separator && i > 0 {
                    Text(D2Format.separator).foregroundStyle(LI.Colors.textTertiary)
                }
                Text(cell.text).foregroundStyle(color(cell.tone))
            }
            .liFont(.callout)
            .lineLimit(1)
            .fixedSize(horizontal: separator, vertical: false)
        }
    }

    private func color(_ tone: ReadinessCell.Tone) -> Color {
        switch tone {
        case .normal: return LI.Colors.textPrimary
        case .warning: return LI.Colors.warning
        case .critical: return LI.Colors.critical
        }
    }
}

// MARK: - Guidance line

/// One environment-design line in LI/Guidance (20 pt), optionally with one action under it.
/// Owner lines are used verbatim (GUIDANCE §3); no exclamation marks, no emoji.
struct LIGuidanceLine: View {
    let text: String
    var actionTitle: String?
    var actionIcon: LIIcon?
    var action: (() -> Void)?
    var alignment: TextAlignment = .center

    var body: some View {
        VStack(spacing: LI.Space.s12) {
            Text(text)
                .liFont(.guidance)
                .foregroundStyle(LI.Colors.textPrimary)
                .multilineTextAlignment(alignment)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: alignment == .center ? .center : .leading)
            if let actionTitle, let action {
                LIButton(actionTitle, icon: actionIcon, variant: .secondary, fullWidth: false, action: action)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Daily philosophy

/// Owner decision #6: ON by default, subtle, one-tap disable. Serif line + attribution in
/// text/tertiary. Paraphrases are never in quotation marks and say "paraphrase".
/// The "Hide" control is a single tap; Settings › Daily philosophy turns it back on.
struct LIDailyPhilosophy: View {
    let entry: PhilosophyEntry
    /// One-tap disable. Nil hides the control (e.g. on a preview).
    var onHide: (() -> Void)?

    var body: some View {
        VStack(spacing: LI.Space.s4) {
            Text(entry.displayText)
                .liFont(.editorialS)
                .foregroundStyle(LI.Colors.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Text(entry.attribution)
                .liFont(.caption)
                .foregroundStyle(LI.Colors.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, LI.Space.s8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(entry.accessibilityLabel)
        .overlay(alignment: .topTrailing) {
            if let onHide {
                Button(action: onHide) {
                    Image(systemName: LIIcon.close.systemName)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(LI.Colors.textTertiary)
                        .frame(width: LI.Space.hit, height: LI.Space.hit)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .offset(x: LI.Space.s12, y: -LI.Space.s12)
                .accessibilityLabel("Hide daily philosophy")
                .accessibilityHint("Turn it back on in Settings.")
            }
        }
        .accessibilityAction(named: Text("Hide daily philosophy")) { onHide?() }
    }
}

/// Today's philosophy slot: reads the on/off setting (default ON) and the day's entry; collapses
/// to nothing when off (PHILOSOPHY.md §4: "the slot collapses and nothing replaces it").
struct LIDailyPhilosophySlot: View {
    let date: Date
    @AppStorage(PhilosophyLibrary.enabledKey) private var enabled = PhilosophyLibrary.defaultEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if enabled, let entry = PhilosophyLibrary.entry(for: date, calendar: .autoupdatingCurrent) {
            LIDailyPhilosophy(entry: entry) {
                withAnimation(LI.Motion.animation(LI.Motion.quick, reduceMotion: reduceMotion)) { enabled = false }
            }
            .transition(.opacity)
        }
    }
}

// MARK: - Countdown

/// A live countdown. `.relative` for a time of day ("25 min", "4h 15m"; GLOSSARY), `.timer` for
/// an ACTIVE session ("1:24:36", or "24:59" with a small "min" label).
struct LICountdown: View {
    enum Style { case relative, timer }

    let target: Date
    var style: Style = .relative
    var size: LIType = .countdownL

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let left = target.timeIntervalSince(context.date)
            HStack(alignment: .firstTextBaseline, spacing: LI.Space.s4) {
                Text(style == .timer ? D2Format.timer(seconds: left) : D2Format.relative(seconds: left))
                    .liFont(size)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                if style == .timer && D2Format.timerNeedsMinLabel(seconds: left) {
                    Text("min").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(D2Format.relative(seconds: left) + (style == .timer ? " left" : ""))
            .accessibilityAddTraits(.updatesFrequently)
        }
    }
}

// MARK: - Short item row

/// A commitment under 30 min, drawn as a tick on the ring and as this row under it:
/// "6:45 PM | Evening review / Did your actions reflect your ambitions? · in 4h 15m".
struct LIShortItemRow: View {
    let time: String
    let title: String
    var detail: String?
    var trailing: String?
    /// The next item: tick drawn in text/primary (else text/tertiary).
    var isNext = false

    var body: some View {
        HStack(spacing: LI.Space.s12) {
            Text(time)
                .liFont(.callout)
                .monospacedDigit()
                .foregroundStyle(LI.Colors.textSecondary)
                .frame(minWidth: 64, alignment: .trailing)
            RoundedRectangle(cornerRadius: 1.5)
                .fill(isNext ? LI.Colors.textPrimary : LI.Colors.textTertiary)
                .frame(width: 3, height: 18)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: LI.Space.s2) {
                Text(title).liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                if let detail { Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary) }
            }
            Spacer(minLength: LI.Space.s8)
            if let trailing { Text(trailing).liFont(.caption).foregroundStyle(LI.Colors.textSecondary) }
        }
        .padding(.vertical, LI.Space.s12)
        .overlay(alignment: .bottom) { Rectangle().fill(LI.Colors.borderSubtle).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}
