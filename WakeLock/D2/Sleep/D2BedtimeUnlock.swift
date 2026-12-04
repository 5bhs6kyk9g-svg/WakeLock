// Bedtime blocking emergency unlock, D2 (ARCHITECTURE A3: one Emergency, 3-s hold, logged
// override). Replaces the v1.2 control in SleepSettingsViews.swift:68-71, which was a
// destructive Button with an EMPTY action plus a 3-s LongPressGesture: VoiceOver, Switch Control
// and Voice Control could not trigger it, and it was only reachable from Settings.
//
// Now: `LIHoldToConfirm(purpose: .emergency)`, 3-s hold; VoiceOver / Switch Control use the
// element's default action or the named "Confirm emergency" action, which opens a confirmation
// alert whose confirm button unlocks. It calls the unchanged `BlockingManager.emergencyUnlock()`
// (lifts blocking until this bedtime window's wake and records the bedtime as overridden).
//
// Reachable WHENEVER blocking is active, not only from Settings:
//  - `D2BedtimeUnlockView`  — content block for the Emergency hub sheet / Today (no chrome);
//  - `D2BedtimeUnlockSheet` — the same in an LISheet, for `.sheet`;
//  - `D2BedtimeUnlock.isAvailable` — true while blocking is applied now (show the entry);
//  - and inside Sleep › More › Bedtime blocking.
import SwiftUI

@MainActor
enum D2BedtimeUnlock {
    /// Blocking is applied right now (bedtime window, enabled, authorised, apps picked, not
    /// already unlocked). The Emergency hub should offer the unlock exactly then.
    static var isAvailable: Bool { BlockingManager.shared.isShieldingNow }

    /// End of the current bedtime window (when blocking would lift by itself).
    static func windowEnd(now: Date = Date()) -> Date? {
        let engine = AlarmEngine.shared
        return SleepPlan.activeWindow(for: engine.schedules, now: now, calendar: .autoupdatingCurrent,
                                      targetMinutes: engine.sleepTarget.minutes)?.wake
    }
}

struct D2BedtimeUnlockView: View {
    @ObservedObject private var blocking = BlockingManager.shared
    /// Called after the unlock (e.g. to close the hub).
    var onUnlocked: (() -> Void)?
    @State private var unlockedUntil: Date?
    @State private var unlockOutcome: HoldOutcome?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { context in
            let now = context.date
            let wake = D2BedtimeUnlock.windowEnd(now: now)
            let style = D2EngineAdapter.clockStyle
            VStack(alignment: .leading, spacing: LI.Space.s12) {
                Text("Bedtime blocking").liFont(.headline).foregroundStyle(LI.Colors.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let until = unlockedUntil {
                    Label("Blocking lifted until \(D2Format.time(until, calendar: .autoupdatingCurrent, style: style)). Override logged.",
                          systemImage: LIIcon.lockOpen.systemName)
                        .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if blocking.isShieldingNow, let wake {
                    Text("Apps you picked are locked until \(D2Format.time(wake, calendar: .autoupdatingCurrent, style: style)). Phone and emergency calls always work.")
                        .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    LIHoldToConfirm(purpose: .emergency, label: "Hold to unlock apps",
                                    confirmationMessage: SleepCopy.unlockConsequence(wake: wake, calendar: .autoupdatingCurrent,
                                                                                     style: style),
                                    outcome: $unlockOutcome, successLabel: "Apps unlocked") {
                        blocking.emergencyUnlock()
                        unlockOutcome = blocking.isShieldingNow ? .failed : .succeeded
                        unlockedUntil = wake
                        onUnlocked?()
                    }
                    Text(SleepCopy.unlockConsequence(wake: wake, calendar: .autoupdatingCurrent, style: style))
                        .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text("Blocking isn't on right now.")
                        .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                }
            }
        }
    }
}

struct D2BedtimeUnlockSheet: View {
    let close: () -> Void

    var body: some View {
        LISheet("Emergency", subtitle: "Phone and emergency calls always work. You don't need this to call for help.",
                onClose: close) {
            D2BedtimeUnlockView()
        }
    }
}
