// Device test L1 (docs/V1_2_INTEGRATION.md): finds how many alarms AlarmKit lets WakeLock hold
// pending on THIS device, by scheduling silent one-shot alarms far in the future until
// `maximumLimitReached` (or a safety ceiling), then cancelling every probe alarm.
//
// DEBUG builds only (run from Xcode). The probe alarms are recorded in the ledger as a test
// sequence, so if the app is killed mid-probe the next reconcile cancels them (they are never
// "chosen"), and I'M UP / Emergency disarm also remove them. Nothing here changes AlarmLimits:
// the owner reads the result from the log and edits Shared/Core/WakeModels.swift by hand.
#if DEBUG
import Foundation
import AlarmKit

struct LimitProbeResult: Equatable {
    /// Alarms AlarmKit held when the probe stopped (WakeLock's real alarms + probe alarms).
    var heldAtStop: Int
    /// Probe alarms accepted.
    var probeAccepted: Int
    /// True if AlarmKit reported maximumLimitReached; false if the ceiling was reached first.
    var hitLimit: Bool
    var otherError: String?
    var seconds: TimeInterval
}

extension AlarmEngine {
    /// Schedules up to `ceiling` silent probe alarms 30 days ahead (5 s apart), stopping at the
    /// first `maximumLimitReached`, then cancels them all. Refuses while a sequence runs or
    /// starts within 2 hours, so it can never disturb a real wake-up.
    func probeAlarmKitLimit(ceiling: Int = 4000) async -> LimitProbeResult? {
        let began = Date()
        guard authorization == .authorized, soundAvailable else {
            banner = "Allow Alarms first."; return nil
        }
        if ledger.occurrences.values.contains(where: { $0.start <= began.addingTimeInterval(7200) && $0.end >= began }) {
            banner = "A sequence runs within 2 hours. Run the limit probe later."
            return nil
        }
        while reconciling { try? await Task.sleep(for: .milliseconds(200)) }
        reconciling = true
        defer { reconciling = false }

        let start = began.addingTimeInterval(30 * 86_400)
        var armed = ArmedOccurrence(key: "probe-\(Int(began.timeIntervalSince1970))", start: start,
                                    end: start.addingTimeInterval(TimeInterval(ceiling * 5)), isTest: true, label: "Limit probe")
        var hitLimit = false
        var otherError: String?
        log.log("LIMIT PROBE start: \(readSystem()?.count ?? -1) alarms already held, ceiling \(ceiling)")
        for i in 0..<ceiling {
            let id = UUID()
            let fire = start.addingTimeInterval(TimeInterval(i * 5))
            do {
                _ = try await manager.schedule(id: id, configuration: probeConfiguration(id: id, fire: fire))
                armed.alarms[id] = fire
                if armed.alarms.count % 100 == 0 {
                    storeTestRecord(armed, key: armed.key)
                    log.log("LIMIT PROBE: \(armed.alarms.count) accepted")
                }
            } catch AlarmManager.AlarmError.maximumLimitReached {
                hitLimit = true
                break
            } catch {
                otherError = "\(error)"
                break
            }
        }
        let held = readSystem()?.count ?? -1
        storeTestRecord(armed, key: armed.key)
        // Clean up: cancel every probe alarm, then forget the record.
        for id in armed.alarms.keys { cancelQuietly(id) }
        storeTestRecord(nil, key: armed.key)
        refreshSystem(reason: "limit probe")
        let result = LimitProbeResult(heldAtStop: held, probeAccepted: armed.alarms.count, hitLimit: hitLimit,
                                      otherError: otherError, seconds: Date().timeIntervalSince(began))
        log.log("LIMIT PROBE result: held \(held) at stop, probe accepted \(result.probeAccepted), "
                + "maximumLimitReached \(hitLimit), error \(otherError ?? "none"), \(Int(result.seconds)) s. "
                + "Left after cleanup: \(systemAlarms.count)")
        banner = hitLimit
            ? "AlarmKit limit: \(held) alarms held. See the log."
            : "No limit up to \(held) alarms held\(otherError.map { " (stopped: \($0))" } ?? ""). See the log."
        return result
    }

    private func probeConfiguration(id: UUID, fire: Date) -> AlarmManager.AlarmConfiguration<WakeMetadata> {
        let alert = AlarmPresentation.Alert(
            title: LocalizedStringResource(stringLiteral: "WakeLock limit probe (should never ring)"),
            secondaryButton: AlarmButton(text: "Open", textColor: .white, systemImageName: "iphone"),
            secondaryButtonBehavior: .custom)
        let attributes = AlarmAttributes<WakeMetadata>(
            presentation: AlarmPresentation(alert: alert),
            metadata: WakeMetadata(index: 0, count: 0),
            tintColor: .orange)
        return AlarmManager.AlarmConfiguration<WakeMetadata>(
            countdownDuration: nil,
            schedule: .fixed(fire),
            attributes: attributes,
            stopIntent: StopWakeAlarmIntent(alarmID: id.uuidString),
            secondaryIntent: OpenWakeLockIntent(alarmID: id.uuidString),
            sound: sound.alertSound)
    }
}
#endif
