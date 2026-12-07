// Compiled into BOTH targets (Apple's pattern for LiveActivityIntent; it executes in the app process).
//
// Purpose: diagnostics only. When the system stop control is used (iPhone OR mirrored on the
// Watch), AlarmKit calls this intent. It stops ONLY this one alarm and logs which one.
// Third-party reports say the stop intent does not always run (forum thread 815064), so the
// sequence does NOT depend on it: every alarm is pre-scheduled independently.
import AppIntents
import AlarmKit

/// Set by the app at launch; nil inside the widget extension. Lets the engine recognise a Stop
/// on a pulse of an already-dismissed session (post-dismissal alert, fix/dismissal-lifecycle).
/// Diagnostics + re-sweep of that dismissed session only: a Stop never ends a running sequence.
enum StopIntentBridge {
    nonisolated(unsafe) static var handler: (@Sendable (String) async -> Void)?
}

struct StopWakeAlarmIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop this WakeLock alarm"
    static let description = IntentDescription("Stops only the alarm that is currently ringing.")
    static let isDiscoverable = false

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init(alarmID: String) {
        self.alarmID = alarmID
    }

    init() {
        self.alarmID = ""
    }

    func perform() async throws -> some IntentResult {
        DiagnosticLog.shared.log("stopIntent ran for alarm \(alarmID.prefix(8)) (single alarm only; sequence untouched)")
        if let id = UUID(uuidString: alarmID) {
            do {
                try AlarmManager.shared.stop(id: id)
            } catch {
                DiagnosticLog.shared.log("stopIntent: stop(\(alarmID.prefix(8))) error: \(error)")
            }
        }
        // Device question (DISMISSAL_LIFECYCLE.md T-stop): does iOS run this, and in the app
        // process, for a Watch / Lock Screen dismissal? The handler is set only in the app.
        if let handler = StopIntentBridge.handler {
            DiagnosticLog.shared.log("stopIntent: in app process; handing to the engine")
            await handler(alarmID)
        } else {
            DiagnosticLog.shared.log("stopIntent: not in the app process (no engine); single stop only")
        }
        return .result()
    }
}
