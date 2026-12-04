// Where Today's buttons go. The shell supplies these closures, so Today never owns navigation,
// sheets or another area's flows (the Alarm area's test alarm and Emergency sheet, Plan's
// editor, Settings). `TodayRoutes.shell(...)` maps them to what the phase-1 shell already has.
import SwiftUI

struct TodayRoutes {
    /// The gear: push Settings (tab bar hidden, DECISIONS #5).
    var openSettings: () -> Void = {}
    /// The readiness row: the readiness sheet.
    var openReadiness: () -> Void = {}
    /// "Emergency" (ARCHITECTURE A3): the Alarm area's Emergency entry.
    var openEmergency: () -> Void = {}
    /// 1d-b "Run test alarm": the Alarm area's test flow (quick test + "It reached my Watch").
    var runTestAlarm: () -> Void = {}
    /// 1c "Review tomorrow".
    var reviewTomorrow: () -> Void = {}
    /// 1b "Scan code at your Mac": the existing Desk Lock proof flow.
    var openDeskProof: () -> Void = {}
    /// The sun was dragged: review the wake-up with its new time in the existing editor.
    var reviewWakeChange: (WakeSchedule) -> Void = { _ in }
    /// Quick action "Lock in · 60 min Focus" (`UIFlags.focusCommitments` only).
    var lockIn: (Int) -> Void = { _ in }
    /// 1e: ends a Flexible / Committed focus early (after its tap-confirm or 3-s hold).
    var endFocusEarly: () -> Void = {}
    /// 1f: the deliberate "Plan · Progress" control (1 s press) reveals the collapsed tab bar.
    var revealTabs: () -> Void = {}
    /// Tonight's sleep card: open the Sleep editor (push).
    var openSleep: () -> Void = {}
    /// Tonight's sleep card with no alarm: the existing alarm editor for a new alarm.
    var addAlarm: () -> Void = {}
    /// "Classic Home": the v1.2 Home (hour-before early I'M UP, Desk pending panel, tonight's
    /// sleep dial). Kept until those flows are rebuilt in D2. Nil hides the button.
    var openClassicHome: (() -> Void)?

    /// No-op routes for previews.
    static var preview: TodayRoutes { TodayRoutes() }
}

extension TodayRoutes {
    /// The shell's destinations (D2RootView): Settings and Sleep are pushed; the readiness list,
    /// the Emergency hub and the D2 test alarm (WakeLock/D2/Alarm) are sheets; the Desk proof and
    /// the hour-before flows live on Classic Home.
    static func shell(sheet: Binding<D2Sheet?>, path: Binding<[D2Route]>,
                      openClassicHome: @escaping () -> Void) -> TodayRoutes {
        TodayRoutes(
            openSettings: { path.wrappedValue.append(.settings) },
            openReadiness: { sheet.wrappedValue = .readiness },
            openEmergency: { sheet.wrappedValue = .emergencyHub },
            // The D2 test alarm: the existing quick test, then "Did it reach your Watch?" in the
            // takeover (ends in `confirmWristDelivery` only when the person says yes).
            runTestAlarm: { sheet.wrappedValue = .testAlarm },
            reviewTomorrow: { sheet.wrappedValue = .readiness },
            openDeskProof: openClassicHome,
            reviewWakeChange: { schedule in sheet.wrappedValue = .editSchedule(schedule) },
            lockIn: { _ in },          // UIFlags.focusCommitments is OFF: never shown
            endFocusEarly: {},         // ditto
            revealTabs: {},            // Locked In needs focusCommitments
            openSleep: { path.wrappedValue.append(.sleep(nil)) },
            addAlarm: { sheet.wrappedValue = .newSchedule },
            openClassicHome: openClassicHome)
    }
}
