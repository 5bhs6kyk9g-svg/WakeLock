// Direction 2 · Alarm: what follows a ringing alarm.
//  - D2AfterImUpView   (D1 S08b 68:7094): "Feet on the floor. The day has begun." + verified status.
//  - D2AlarmPausedView (D1 S09b 54:6117): arming paused; Resume is the ONLY prominent action.
//  - D2WakeStoppedView (after the wake-only Emergency, UIFlags.wakeOnlyEmergency).
//  - D2AlarmEndedView  (the sequence stopped some other way: ran out, Watch/lock screen, another device).
// Engine APIs: resumeArming(), nextOccurrence/health (via D2AlarmAdapter.next), verifiedMornings(now:),
// progress, wristStatus. Nothing here ends or arms alarms except resumeArming().
import SwiftUI

/// Captured BEFORE I'M UP, exactly like the existing `WakeResult` (U9).
struct D2WakeResult: Equatable {
    let endedAt: Date
    let start: Date?
    let pulses: Int
    let early: Bool
}

// MARK: - After I'M UP (S08b)

struct D2AfterImUpView: View {
    let result: D2WakeResult
    let onDone: () -> Void
    var openReadiness: (() -> Void)?
    /// "Continue to Desk Lock" when a Desk Lock session takes over next (review m5).
    var doneTitle: String = "Back to Today"

    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var appeared = false

    var body: some View {
        let now = Date()
        let cal = D2AlarmAdapter.calendar
        let state = AlarmAfterResolver.resolve(endedAt: result.endedAt, start: result.start, pulses: result.pulses,
                                               early: result.early, next: D2AlarmAdapter.next(engine, now: now),
                                               calendar: cal, style: D2AlarmAdapter.style)
        let readiness = TodayResolver.resolve(D2EngineAdapter.todayInputs(engine, now: now)).readiness
        let verified = engine.verifiedMornings(now: now)
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                Text(state.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                    .padding(.top, LI.Space.s24)
                VStack(alignment: .leading, spacing: LI.Space.s4) {
                    ForEach(state.headline, id: \.self) { line in
                        Text(line).liFont(.editorialL).foregroundStyle(LI.Colors.textPrimary)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                .opacity(appeared ? 1 : 0)
                .offset(y: appeared || reduceMotion ? 0 : 12)
                Text(state.summary).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                LIReadinessRow(model: readiness) { openReadiness?() }
                VStack(alignment: .leading, spacing: LI.Space.s12) {
                    if let kept = state.keptLine { row(icon: .check, text: kept) }
                    if let next = state.nextLine { row(icon: .alarm, text: next) }
                    if verified.isEmpty, let p = engine.progress {
                        row(icon: .info, text: "Scheduling the next mornings · \(p.done) of \(p.total)")
                    } else if !verified.isEmpty {
                        row(icon: .lock, text: "Locked in ahead · \(verified.count == 1 ? "1 morning" : "\(verified.count) mornings")")
                    }
                }
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LIButton(doneTitle, icon: .sun, variant: .primary, action: onDone)
                .padding(.horizontal, LI.Space.s20)
                .padding(.bottom, LI.Space.s8)
                .background(LI.Colors.bg)
        }
        .liScreen()
        .onAppear {
            withAnimation(LI.Motion.animation(LI.Motion.standard, reduceMotion: reduceMotion)) { appeared = true }
        }
    }

    private func row(icon: LIIcon, text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: LI.Space.s12) {
            Image(systemName: icon.systemName).foregroundStyle(LI.Colors.textSecondary).frame(width: 20).accessibilityHidden(true)
            Text(text).liFont(.callout).foregroundStyle(LI.Colors.textPrimary).fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Paused (S09b)

struct D2AlarmPausedView: View {
    /// "Back to Today" (a quiet text button; Resume is the only prominent action). nil hides it.
    var onBack: (() -> Void)?

    @EnvironmentObject private var engine: AlarmEngine
    @State private var working = false
    @State private var resumedCount = 0

    var body: some View {
        let now = Date()
        let state = AlarmPausedResolver.resolve(next: engine.nextOccurrence(now: now)?.start, now: now,
                                                calendar: D2AlarmAdapter.calendar, style: D2AlarmAdapter.style)
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                HStack(spacing: LI.Space.s8) {
                    Image(systemName: LIIcon.emergency.systemName).foregroundStyle(LI.Colors.textSecondary).accessibilityHidden(true)
                    Text(state.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                }
                .padding(.top, LI.Space.s24)
                Text(state.headline).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityAddTraits(.isHeader)
                Text(state.body).liFont(.body).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                D2Notice(tone: .warning, title: state.statusTitle, text: state.statusDetail)
                Text(state.recordLine).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, LI.Space.margin)
            .padding(.bottom, LI.Space.s24)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollBounceBehavior(.basedOnSize)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            VStack(spacing: LI.Space.s8) {
                if engine.paused {
                    LIButton(state.resumeTitle, icon: .alarm, variant: .primary, isLoading: working,
                             loadingTitle: state.resumeBusyTitle) { resume() }
                        .disabled(working)
                    Text(state.footer).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .multilineTextAlignment(.center)
                } else {
                    Text("Arming resumed.").liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                }
                if let onBack {
                    LITextButton(engine.paused ? "Not now" : "Back to Today", action: onBack)
                        .disabled(working)
                }
            }
            .padding(.horizontal, LI.Space.s20)
            .padding(.bottom, LI.Space.s8)
            .background(LI.Colors.bg)
        }
        .sensoryFeedback(.success, trigger: resumedCount)
        .liScreen()
    }

    private func resume() {
        guard !working else { return }
        working = true
        Task { @MainActor in
            await engine.resumeArming()
            working = false
            resumedCount += 1
        }
    }
}

// MARK: - Wake alarm stopped (wake-only Emergency)

struct D2WakeStoppedView: View {
    let wasTest: Bool
    let onDone: () -> Void
    var openReadiness: (() -> Void)?
    /// "Continue to Desk Lock" when a Desk Lock session takes over next (review m5).
    var doneTitle: String = "Back to Today"
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        let now = Date()
        let state = AlarmWakeStoppedResolver.resolve(next: D2AlarmAdapter.next(engine, now: now), wasTest: wasTest, now: now,
                                                     calendar: D2AlarmAdapter.calendar, style: D2AlarmAdapter.style)
        ScrollView {
            VStack(alignment: .leading, spacing: LI.Space.s24) {
                Text(state.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary).padding(.top, LI.Space.s24)
                Text(state.headline).liFont(.titleL).foregroundStyle(LI.Colors.textPrimary).accessibilityAddTraits(.isHeader)
                Text(state.body).liFont(.body).foregroundStyle(LI.Colors.textSecondary).fixedSize(horizontal: false, vertical: true)
                Text(state.recordLine).liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                if let openReadiness {
                    D2NavRow(title: "Readiness", detail: "Check what's armed", action: openReadiness)
                }
            }
            .padding(.horizontal, LI.Space.margin)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            LIButton(doneTitle, icon: .sun, variant: .primary, action: onDone)
                .padding(.horizontal, LI.Space.s20)
                .padding(.bottom, LI.Space.s8)
                .background(LI.Colors.bg)
        }
        .liScreen()
    }
}

// MARK: - Ended some other way

struct D2AlarmEndedView: View {
    let onDone: () -> Void
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        let now = Date()
        let next = D2AlarmAdapter.next(engine, now: now)
        VStack(alignment: .leading, spacing: LI.Space.s24) {
            Text("WakeLock").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary).padding(.top, LI.Space.s24)
            Text("The alarm has stopped.").liFont(.titleL).foregroundStyle(LI.Colors.textPrimary).accessibilityAddTraits(.isHeader)
            if let next {
                Text("Next alarm" + D2Format.separator + next.line(now: now, calendar: D2AlarmAdapter.calendar, style: D2AlarmAdapter.style))
                    .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
            }
            Spacer(minLength: 0)
            LIButton("Back to Today", icon: .sun, variant: .primary, action: onDone)
                .padding(.bottom, LI.Space.s8)
        }
        .padding(.horizontal, LI.Space.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .liScreen()
    }
}
