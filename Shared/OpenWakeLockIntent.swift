// Compiled into BOTH targets (Apple's pattern for LiveActivityIntent; it executes in the app process).
//
// The alarm alert's secondary "Open" button. It only brings WakeLock to the front so the person
// can slide to end the morning there. It deliberately stops and cancels nothing: ending a
// morning still takes I'M UP inside the app on the iPhone.
import AppIntents

struct OpenWakeLockIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Open WakeLock"
    static let description = IntentDescription("Opens WakeLock so you can slide to end the alarm.")
    static let isDiscoverable = false
    static let openAppWhenRun = true

    init() {}

    func perform() async throws -> some IntentResult {
        .result()
    }
}
