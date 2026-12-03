// Compiled into BOTH targets (Apple's pattern for LiveActivityIntent; it executes in the app process).
//
// The alarm alert's secondary "Open" button. It brings WakeLock to the front so the person can
// hold "I'M UP" to end the morning there. Like the system Stop control it stops ONLY the one alarm that
// is alerting (so no alert is left stuck in .alerting). It never cancels anything: the rest of
// the morning keeps coming until I'M UP inside the app.
import AppIntents
import AlarmKit

struct OpenWakeLockIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open WakeLock"
    static let description = IntentDescription("Opens WakeLock so you can hold I'M UP to end the alarm.")
    static let isDiscoverable = false
    static let openAppWhenRun = true

    @Parameter(title: "Alarm ID")
    var alarmID: String

    init(alarmID: String) {
        self.alarmID = alarmID
    }

    init() {
        self.alarmID = ""
    }

    func perform() async throws -> some IntentResult {
        if let id = UUID(uuidString: alarmID) {
            try? AlarmManager.shared.stop(id: id)
        }
        return .result()
    }
}
