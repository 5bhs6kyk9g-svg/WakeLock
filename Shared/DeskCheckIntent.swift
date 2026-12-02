// Compiled into BOTH targets (LiveActivityIntent pattern; it executes in the app process).
//
// The "At desk" button on a ringing Desk Lock alarm. It asks the paired Mac over the local
// network whether you are there; only a signed "present" answer ends the sequence. Otherwise it
// does nothing, and the next alarm arrives 5 s later. Whether iOS runs this intent from the lock
// screen / Watch is a DEVICE TEST (D-DL4), not an assumption: the QR / code in the app is the
// path that is guaranteed to run.
import AppIntents
import AlarmKit

/// Set by the app at launch; nil inside the widget extension.
enum DeskIntentBridge {
    nonisolated(unsafe) static var handler: (@Sendable (String) async -> Void)?
}

struct DeskCheckIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "I'm at my desk"
    static let description = IntentDescription("Ends a Desk Lock sequence if your paired Mac confirms you're there.")
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .alwaysAllowed

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init(alarmID: String) { self.alarmID = alarmID }
    init() { self.alarmID = "" }

    func perform() async throws -> some IntentResult {
        DiagnosticLog.shared.log("deskIntent ran for alarm \(alarmID.prefix(8))")
        if let handler = DeskIntentBridge.handler {
            await handler(alarmID)
        } else {
            DiagnosticLog.shared.log("deskIntent: no app handler in this process (widget extension?)")
        }
        return .result()
    }
}
