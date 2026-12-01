// WakeLock core: schedules a sequence of independent AlarmKit alarms and ends it on demand.
//
// Design rules (see LIMITATIONS.md for sources):
//  - Every alarm is a separate AlarmKit alarm with its own UUID, scheduled up front.
//    Stopping one (on iPhone or mirrored on Apple Watch) must only affect that one.
//  - Alarms can be 10 s to 5 min apart. Short gaps are the strategy: a Watch Stop only
//    buys a few seconds before the next alarm, so only I'M UP on the iPhone ends it.
//    Below ~30 s alarms can overlap (sounds are 29 s). Apple says a stop dismisses all
//    *currently alerting* alarms and same-time alarms fire non-deterministically, so
//    the picker stays >= 10 s; Quick test tries 5 s. Check the Diagnostics log for overlaps.
//  - Nothing depends on the stop intent or on the app running at wake time.
//  - Ending the sequence is only possible from inside this app on the iPhone.
import Foundation
import UIKit
import SwiftUI
import AlarmKit
import ActivityKit

struct ArmedAlarm: Codable, Hashable, Identifiable {
    let id: UUID
    let index: Int
    let fireDate: Date
}

struct AlarmRow: Identifiable, Hashable {
    let id: UUID
    let index: Int?
    let fireDate: Date?
    let state: String
}

@MainActor
final class SequenceController: ObservableObject {
    @Published private(set) var authorization = "unknown"
    @Published private(set) var armed: [ArmedAlarm] = []
    @Published private(set) var rows: [AlarmRow] = []
    @Published private(set) var busy = false
    @Published var message = ""

    static let maxCount = 120

    private let manager = AlarmManager.shared
    private let log = DiagnosticLog.shared
    private let armedKey = "armedSequence"
    private var lastStates: [UUID: String] = [:]
    private var observing = false

    init() {
        if let data = UserDefaults.standard.data(forKey: armedKey),
           let saved = try? JSONDecoder().decode([ArmedAlarm].self, from: data) {
            armed = saved
        }
    }

    // MARK: - Lifecycle

    func startObserving() {
        guard !observing else { return }
        observing = true
        log.log("App launched. iOS \(UIDevice.current.systemVersion). Persisted sequence: \(armed.count) alarms")
        updateAuthorization(manager.authorizationState)
        refresh(reason: "launch")

        Task { [weak self] in
            guard let stream = self?.manager.alarmUpdates else { return }
            for await alarms in stream {
                self?.apply(alarms, reason: "alarmUpdates")
            }
        }
        Task { [weak self] in
            guard let stream = self?.manager.authorizationUpdates else { return }
            for await state in stream {
                self?.updateAuthorization(state)
            }
        }
    }

    func foregrounded() {
        refresh(reason: "foreground")
        let remaining = rows.filter { $0.state == "scheduled" }.count
        if !armed.isEmpty {
            log.log("Foreground check: \(remaining) of \(armed.count) armed alarms still scheduled")
        }
    }

    // MARK: - Arming

    /// Hard floor for the gap between alarms (see design rules above). The UI picker
    /// starts at 10 s; only Quick test goes down to this 5 s experiment.
    static let minimumSpacingSeconds = 5
    /// Gaps offered in the UI, in seconds.
    static let spacingOptions = [10, 15, 20, 30, 60, 120, 180, 300]

    /// Schedules `count` alarms, the first at `start`, then every `spacingSeconds`.
    func arm(start: Date, count: Int, spacingSeconds: Int, sound: SoundOption) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }

        guard await ensureAuthorized() else {
            message = "AlarmKit permission denied. Settings → WakeLock → allow Alarms."
            return
        }

        let count = min(max(count, 1), Self.maxCount)
        let spacing = max(spacingSeconds, Self.minimumSpacingSeconds)

        if !armed.isEmpty || !currentAlarms().isEmpty {
            log.log("Re-arm: cancelling existing sequence first")
            cancelEverything(context: "re-arm")
        }

        log.log("ARM requested: start \(DiagnosticLog.timestamp(start)), count \(count), spacing \(spacing)s, sound \(sound.rawValue)")

        var scheduled: [ArmedAlarm] = []
        for i in 0..<count {
            let fire = start.addingTimeInterval(TimeInterval(i * spacing))
            let id = UUID()
            do {
                _ = try await manager.schedule(id: id, configuration: configuration(id: id, index: i + 1, count: count, fire: fire, sound: sound))
                scheduled.append(ArmedAlarm(id: id, index: i + 1, fireDate: fire))
            } catch AlarmManager.AlarmError.maximumLimitReached {
                log.log("System alarm limit reached after \(scheduled.count) alarms. Continuing with those.")
                break
            } catch {
                log.log("schedule #\(i + 1) at \(DiagnosticLog.clock(fire)) FAILED: \(error)")
                break
            }
        }

        armed = scheduled
        persist()
        refresh(reason: "after arm")

        if scheduled.isEmpty {
            message = "Nothing scheduled. See Diagnostics."
        } else {
            let last = scheduled.last!.fireDate
            message = "Armed \(scheduled.count) alarms, \(DiagnosticLog.clock(start)) → \(DiagnosticLog.clock(last))."
            log.log("ARMED \(scheduled.count)/\(count) alarms: \(DiagnosticLog.clock(start)) → \(DiagnosticLog.clock(last)), sound \(sound.rawValue)")
        }
    }

    private func configuration(id: UUID, index: Int, count: Int, fire: Date, sound: SoundOption)
        -> AlarmManager.AlarmConfiguration<WakeMetadata> {
        // iOS 26.1+ ignores `stopButton` (the system draws its own stop control). This
        // initializer is the only one available on 26.0, so it is kept for the 26.0 target.
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: "WakeLock \(index)/\(count): end it on iPhone"),
            stopButton: AlarmButton(text: "Stop", textColor: .white, systemImageName: "stop.fill"))
        let attributes = AlarmAttributes<WakeMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: WakeMetadata(index: index, count: count),
            tintColor: .orange)
        return AlarmManager.AlarmConfiguration<WakeMetadata>(
            countdownDuration: nil,
            schedule: .fixed(fire),
            attributes: attributes,
            stopIntent: StopWakeAlarmIntent(alarmID: id.uuidString),
            secondaryIntent: nil,
            sound: sound.alertSound)
    }

    // MARK: - Ending

    /// The normal "I'm up" button: stops anything ringing and cancels every remaining alarm.
    func endSequence() {
        log.log("END SEQUENCE pressed on iPhone")
        let n = cancelEverything(context: "end sequence")
        message = n > 0 ? "Sequence ended (\(n) alarms cleared)." : "Nothing was armed."
    }

    /// Same effect, plus a second sweep, for when state looks inconsistent.
    func emergencyDisarm() {
        log.log("EMERGENCY DISARM pressed")
        var n = cancelEverything(context: "emergency")
        n += cancelEverything(context: "emergency sweep 2")
        let left = currentAlarms().count
        message = left == 0 ? "Emergency disarm complete." :
            "\(left) alarms could not be removed. Settings → WakeLock → turn Alarms off, or delete the app."
        log.log("Emergency disarm finished. Cleared \(n), remaining \(left)")
    }

    @discardableResult
    private func cancelEverything(context: String) -> Int {
        var ids = Set(armed.map(\.id))
        let current = currentAlarms()
        current.forEach { ids.insert($0.id) }
        let alerting = Set(current.filter { stateName($0.state) == "alerting" }.map(\.id))

        var cleared = 0
        for id in ids {
            if alerting.contains(id) {
                do { try manager.stop(id: id) } catch { log.log("\(context): stop \(short(id)) error: \(error)") }
            }
            do {
                try manager.cancel(id: id)
                cleared += 1
            } catch {
                // Expected for alarms that already fired or were stopped.
                log.log("\(context): cancel \(short(id)) → \(error)")
            }
        }
        armed = []
        persist()
        refresh(reason: context)
        log.log("\(context): cancelled \(cleared) of \(ids.count) known alarms")
        return cleared
    }

    // MARK: - State

    func refresh(reason: String) {
        apply(currentAlarms(), reason: reason)
    }

    private func currentAlarms() -> [Alarm] {
        do {
            return try manager.alarms
        } catch {
            log.log("Reading AlarmManager.alarms failed: \(error)")
            return []
        }
    }

    private func apply(_ alarms: [Alarm], reason: String) {
        let byID = Dictionary(uniqueKeysWithValues: armed.map { ($0.id, $0) })
        var newStates: [UUID: String] = [:]
        for a in alarms { newStates[a.id] = stateName(a.state) }

        // Diagnostics: log every transition, so a test can prove whether stopping one alarm
        // removed any of the later ones.
        for (id, state) in newStates where lastStates[id] != state {
            log.log("[\(reason)] alarm \(label(id, byID)) → \(state)")
        }
        for (id, old) in lastStates where newStates[id] == nil {
            let how = old == "alerting" ? "stopped/dismissed while alerting" : "removed while \(old)"
            log.log("[\(reason)] alarm \(label(id, byID)) gone (\(how))")
        }
        lastStates = newStates

        rows = alarms.map { a in
            let info = byID[a.id]
            return AlarmRow(id: a.id, index: info?.index, fireDate: info?.fireDate, state: stateName(a.state))
        }
        .sorted { ($0.fireDate ?? .distantFuture) < ($1.fireDate ?? .distantFuture) }
    }

    private func ensureAuthorized() async -> Bool {
        switch manager.authorizationState {
        case .authorized:
            return true
        case .denied:
            log.log("Authorization: denied")
            return false
        case .notDetermined:
            do {
                let state = try await manager.requestAuthorization()
                updateAuthorization(state)
                return state == .authorized
            } catch {
                log.log("requestAuthorization error: \(error)")
                return false
            }
        @unknown default:
            return false
        }
    }

    private func updateAuthorization(_ state: AlarmManager.AuthorizationState) {
        let name: String
        switch state {
        case .authorized: name = "authorized"
        case .denied: name = "denied"
        case .notDetermined: name = "not determined"
        @unknown default: name = "unknown"
        }
        if name != authorization { log.log("Authorization: \(name)") }
        authorization = name
    }

    private func stateName(_ state: Alarm.State) -> String {
        switch state {
        case .scheduled: return "scheduled"
        case .countdown: return "countdown"
        case .paused: return "paused"
        case .alerting: return "alerting"
        @unknown default: return "unknown"
        }
    }

    private func label(_ id: UUID, _ byID: [UUID: ArmedAlarm]) -> String {
        if let a = byID[id] { return "#\(a.index) (\(DiagnosticLog.clock(a.fireDate)), \(short(id)))" }
        return "untracked \(short(id))"
    }

    private func short(_ id: UUID) -> String { String(id.uuidString.prefix(8)) }

    private func persist() {
        if let data = try? JSONEncoder().encode(armed) {
            UserDefaults.standard.set(data, forKey: armedKey)
        }
    }
}
