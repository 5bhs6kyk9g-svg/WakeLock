// Evening review (Figma D1 · P5 "Evening review", shared with Direction 2 per board 55:4954;
// GUIDANCE §5.15). Owner line verbatim, observed-only summary, three prompts, no score, one line
// for tomorrow. Stored on this iPhone only (EveningReviewStore); Save / Delete / Skip.
// Present as a sheet: `.sheet(isPresented:) { D2EveningReviewSheet(day:now:onClose:) }`.
import SwiftUI

struct D2EveningReviewSheet: View {
    /// The evening being reviewed (normally today).
    let day: DayStamp
    let now: Date
    let onClose: () -> Void

    @EnvironmentObject private var engine: AlarmEngine
    @ObservedObject private var store = EveningReviewStore.shared
    @State private var draft: EveningReview
    @State private var saved = false
    @State private var confirmDelete = false
    @FocusState private var lineFocused: Bool

    init(day: DayStamp, now: Date, onClose: @escaping () -> Void) {
        self.day = day
        self.now = now
        self.onClose = onClose
        _draft = State(initialValue: EveningReviewStore.shared.review(for: day) ?? EveningReview(day: day, savedAt: now))
    }

    private var cal: Calendar { .autoupdatingCurrent }
    private var existing: EveningReview? { store.review(for: day) }

    var body: some View {
        LISheet("Evening review", subtitle: ProgressModel.longTitle(day, calendar: cal), onClose: onClose) {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                Text(EveningReviewBook.ownerLine)
                    .liFont(.editorialL)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    Text("Recorded today").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    Text(EveningReviewBook.summary(records: engine.attendance, day: day, calendar: cal,
                                                   style: D2EngineAdapter.clockStyle))
                        .liFont(.caption)
                        .foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)

                if saved {
                    savedState
                } else {
                    prompts
                }

                Text(EveningReviewBook.privacyNote)
                    .liFont(.caption)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        } footer: {
            if !saved {
                VStack(spacing: LI.Space.s8) {
                    LIButton("Save", icon: .check) { save() }
                        .disabled(draft.isBlank)
                    if existing != nil {
                        LITextButton("Delete this review", tone: .critical) { confirmDelete = true }
                    } else {
                        LITextButton("Skip tonight", action: onClose)
                    }
                }
            } else {
                LIButton("Done", variant: .secondary, action: onClose)
            }
        }
        .confirmationDialog("Delete this evening's review?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                store.delete(day: day)
                draft = EveningReview(day: day, savedAt: now)
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It is removed from this iPhone.")
        }
    }

    // MARK: Prompts

    private var prompts: some View {
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            promptGroup(EveningReviewBook.todayPrompt) {
                chips(EveningReview.Answer.allCases, title: \.title, isOn: { draft.answer == $0 }) { a in
                    draft.answer = draft.answer == a ? nil : a
                }
            }
            promptGroup(EveningReviewBook.obstaclePrompt) {
                chips(EveningReview.Obstacle.allCases, title: \.title, isOn: { draft.obstacles.contains($0) }) { o in
                    draft.toggle(o)
                }
            }
            promptGroup(EveningReviewBook.linePrompt) {
                TextField("Phone outside the room before bedtime.", text: $draft.line, axis: .vertical)
                    .lineLimit(1...3)
                    .liFont(.body)
                    .foregroundStyle(LI.Colors.textPrimary)
                    .focused($lineFocused)
                    .submitLabel(.done)
                    .onSubmit { lineFocused = false }
                    .onChange(of: draft.line) { _, new in
                        // One line: no newlines, capped (the model normalises again on save).
                        let cleaned = String(new.replacingOccurrences(of: "\n", with: " ").prefix(EveningReviewBook.maxLineLength))
                        if cleaned != new { draft.line = cleaned }
                    }
                    .padding(.horizontal, LI.Space.s16)
                    .padding(.vertical, LI.Space.s12)
                    .frame(minHeight: LI.Space.hit + 12)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
                    .overlay(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous)
                        .strokeBorder(lineFocused ? LI.Colors.borderStrong : LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
                    .accessibilityLabel(EveningReviewBook.linePrompt)
            }
        }
    }

    private var savedState: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text(savedLine).liFont(.guidance).foregroundStyle(LI.Colors.textPrimary)
            if !draft.line.isEmpty {
                Text("Tomorrow: \(draft.line)")
                    .liFont(.callout)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "Noted. Wind down at 7:00 PM." (GUIDANCE §5.15) when wind down is still ahead.
    private var savedLine: String {
        if let n = D2EngineAdapter.night(engine, now: now), n.windDownStart > now {
            return "Noted. Wind down at \(D2Format.time(n.windDownStart, calendar: cal, style: D2EngineAdapter.clockStyle))."
        }
        return "Noted."
    }

    private func save() {
        lineFocused = false
        var r = draft
        r.savedAt = Date()
        if let stored = store.save(r) {
            draft = stored
            saved = true
        }
    }

    // MARK: Pieces

    private func promptGroup<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text(title).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                .accessibilityAddTraits(.isHeader)
            content()
        }
    }

    private func chips<T: Hashable>(_ values: [T], title: KeyPath<T, String>, isOn: @escaping (T) -> Bool,
                                    toggle: @escaping (T) -> Void) -> some View {
        // Adaptive grid so chips wrap at large text sizes; each chip ≥ 44 pt.
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: LI.Space.s8)], alignment: .leading, spacing: LI.Space.s8) {
            ForEach(values, id: \.self) { v in
                let on = isOn(v)
                Button { toggle(v) } label: {
                    Text(v[keyPath: title])
                        .liFont(.callout)
                        .foregroundStyle(on ? LI.Colors.textInverse : LI.Colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                        .padding(.horizontal, LI.Space.s16)
                        .frame(maxWidth: .infinity, minHeight: LI.Space.hit)
                        .background(Capsule().fill(on ? LI.Colors.textPrimary : LI.Colors.surface2))
                        .overlay(Capsule().strokeBorder(on ? Color.clear : LI.Colors.borderStrong, lineWidth: LI.Stroke.hairline))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
    }
}
