import XCTest
@testable import WakeLockCore

/// Regression tests for the AlarmEngine decisions moved into Shared/Core/EngineRules.swift
/// (FEATURE_AUDIT §6 gaps): settings migration, silent-only sound fallback, arming refusal
/// without silence.caf, emergency disarm.
final class EngineRulesTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Sound

    func testArmingIsRefusedWhenTheSilentFileIsMissing() {
        XCTAssertFalse(AlarmSoundPolicy.mayArm(silentBundled: false))
        XCTAssertTrue(AlarmSoundPolicy.mayArm(silentBundled: true))
    }

    func testAudibleFallsBackToSilentNeverToTheSystemSound() {
        XCTAssertEqual(AlarmSoundPolicy.audibleFallbackFile(audibleBundled: true), "alert_audible.caf")
        XCTAssertEqual(AlarmSoundPolicy.audibleFallbackFile(audibleBundled: false), "silence.caf")
        XCTAssertEqual(AlarmSoundPolicy.audibleFallbackFile(audibleBundled: false), AlarmSoundPolicy.silentFile)
    }

    func testStaleStoredSoundFallsBackToSilentAndReArmsOnce() {
        XCTAssertEqual(AlarmSoundPolicy.resolveStored(nil).file, "silence.caf")
        XCTAssertFalse(AlarmSoundPolicy.resolveStored(nil).needsRearm)
        XCTAssertFalse(AlarmSoundPolicy.resolveStored("silence.caf").needsRearm)
        for stale in ["dither_lsb.caf", "noise_-60dBFS.caf", "subbass_30Hz_-30dBFS.caf", "silence.wav", "silence_6s.caf", "default", ""] {
            let r = AlarmSoundPolicy.resolveStored(stale)
            XCTAssertEqual(r.file, "silence.caf", stale)
            XCTAssertTrue(r.needsRearm, stale)
        }
        // After the rewrite (stored value is now silence.caf) the next launch does nothing.
        XCTAssertFalse(AlarmSoundPolicy.resolveStored(AlarmSoundPolicy.resolveStored("dither_lsb.caf").file).needsRearm)
    }

    func testPolicyFileNamesExistInTheAppBundleSources() {
        let sounds = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().appendingPathComponent("WakeLock/Sounds")
        for f in [AlarmSoundPolicy.silentFile, AlarmSoundPolicy.audibleFile] {
            XCTAssertTrue(FileManager.default.fileExists(atPath: sounds.appendingPathComponent(f).path), f)
        }
    }

    // MARK: Settings migration

    func testLegacyThirtyMinutesThreeMorningsMovesToFifteenTwoExactlyOnce() {
        let first = SettingsMigration.migrated(.legacyDefaults, mvpDefaultsDone: false)
        XCTAssertEqual(first, SequenceSettings(intervalSeconds: 5, durationMinutes: 15, armAhead: 2))
        XCTAssertEqual(SettingsMigration.bannerMinutes(old: .legacyDefaults, new: first), 15, "banner once")
        // Next launch (flag set): unchanged, no banner.
        let second = SettingsMigration.migrated(first, mvpDefaultsDone: true)
        XCTAssertEqual(second, first)
        XCTAssertNil(SettingsMigration.bannerMinutes(old: first, new: second))
        // A user who later picks 30 min × 3 on purpose keeps it.
        XCTAssertEqual(SettingsMigration.migrated(.legacyDefaults, mvpDefaultsDone: true), .legacyDefaults)
    }

    func testLongDurationsSurviveRelaunch() {
        for minutes in [45, 60, 90] {
            for ahead in [1, 2, 3] {
                var s = SequenceSettings(intervalSeconds: 5, durationMinutes: minutes, armAhead: ahead)
                for launch in 0..<3 {
                    s = SettingsMigration.migrated(s, mvpDefaultsDone: launch > 0)
                    XCTAssertEqual(s.durationMinutes, minutes, "\(minutes) min, launch \(launch)")
                    XCTAssertEqual(s.armAhead, ahead)
                }
            }
        }
    }

    func testOutOfRangeSettingsAreClampedToOfferedOptions() {
        let m: (SequenceSettings) -> SequenceSettings = { SettingsMigration.migrated($0, mvpDefaultsDone: true) }
        XCTAssertEqual(m(SequenceSettings(intervalSeconds: 5, durationMinutes: 15, armAhead: 7)).armAhead, 3)
        XCTAssertEqual(m(SequenceSettings(intervalSeconds: 5, durationMinutes: 15, armAhead: 0)).armAhead, 1)
        XCTAssertEqual(m(SequenceSettings(intervalSeconds: 5, durationMinutes: 120, armAhead: 2)).durationMinutes, 90)
        XCTAssertEqual(m(SequenceSettings(intervalSeconds: 5, durationMinutes: 25, armAhead: 2)).durationMinutes, 20)
        XCTAssertEqual(m(SequenceSettings(intervalSeconds: 5, durationMinutes: 2, armAhead: 2)).durationMinutes, 5)
        XCTAssertEqual(m(SequenceSettings(intervalSeconds: 7, durationMinutes: 15, armAhead: 2)).intervalSeconds, 10)
        XCTAssertEqual(m(SequenceSettings(intervalSeconds: 90, durationMinutes: 15, armAhead: 2)).intervalSeconds, 60)
    }

    func testMigrationWaitsWhileAMorningIsRunningOrImminent() {
        func ledger(_ start: TimeInterval, _ end: TimeInterval) -> Ledger {
            var l = Ledger()
            l.occurrences["k"] = ArmedOccurrence(key: "k", start: now.addingTimeInterval(start), end: now.addingTimeInterval(end))
            return l
        }
        XCTAssertTrue(SettingsMigration.isMorningInProgress(ledger(-600, 300), now: now), "running")
        XCTAssertTrue(SettingsMigration.isMorningInProgress(ledger(1800, 2700), now: now), "starts within the hour")
        XCTAssertFalse(SettingsMigration.isMorningInProgress(ledger(7200, 8100), now: now), "in two hours")
        XCTAssertFalse(SettingsMigration.isMorningInProgress(ledger(-86_400, -85_500), now: now), "yesterday")
        XCTAssertFalse(SettingsMigration.isMorningInProgress(Ledger(), now: now))
    }

    // MARK: Emergency disarm

    func testEmergencyDisarmRecordsRunningRingingAndImminentAsOverridden() {
        let ringingID = UUID()
        var l = Ledger()
        l.occurrences["running"] = ArmedOccurrence(key: "running", start: now.addingTimeInterval(-60), end: now.addingTimeInterval(600))
        l.occurrences["ringing"] = ArmedOccurrence(key: "ringing", start: now.addingTimeInterval(-7200), end: now.addingTimeInterval(-3600),
                                                   alarms: [ringingID: now.addingTimeInterval(-3600)])
        l.occurrences["soon"] = ArmedOccurrence(key: "soon", start: now.addingTimeInterval(1800), end: now.addingTimeInterval(2700))
        l.occurrences["later"] = ArmedOccurrence(key: "later", start: now.addingTimeInterval(86_400), end: now.addingTimeInterval(87_300))
        l.occurrences["test"] = ArmedOccurrence(key: "test", start: now.addingTimeInterval(-10), end: now.addingTimeInterval(50), isTest: true)
        let keys = Set(EmergencyDisarmRules.overridden(in: l, alerting: [ringingID], now: now, earlyWindow: 3600).map(\.key))
        XCTAssertEqual(keys, ["running", "ringing", "soon"])
    }

    func testEmergencyDisarmCancelsEverythingEvenWhenAlarmKitCannotBeRead() {
        let a = SystemAlarm(id: UUID(), fireDate: now, isAlerting: true)
        let b = SystemAlarm(id: UUID(), fireDate: now.addingTimeInterval(60), isAlerting: false)
        let ledgerOnly = UUID()
        // Fresh read: exactly what AlarmKit lists.
        XCTAssertEqual(EmergencyDisarmRules.toCancel(read: [a, b], lastKnown: [], ledgerIDs: [ledgerOnly]), [a.id, b.id])
        XCTAssertEqual(EmergencyDisarmRules.toStop(read: [a, b], lastKnown: []), [a.id])
        // Read failed: last known list plus everything in the ledger.
        XCTAssertEqual(EmergencyDisarmRules.toCancel(read: nil, lastKnown: [a, b], ledgerIDs: [ledgerOnly]), [a.id, b.id, ledgerOnly])
        XCTAssertEqual(EmergencyDisarmRules.toStop(read: nil, lastKnown: [a, b]), [a.id])
    }

    func testEmergencyDisarmKeepsDismissedMorningsSoResumeNeverReArmsThem() {
        var l = Ledger()
        l.occurrences["x"] = ArmedOccurrence(key: "x", start: now, end: now.addingTimeInterval(900), alarms: [UUID(): now])
        l.dismissed["d"] = now
        l.dismissedWindows = [DismissedWindow(start: now, end: now.addingTimeInterval(900))]
        let after = EmergencyDisarmRules.ledgerAfterDisarm(l)
        XCTAssertTrue(after.occurrences.isEmpty)
        XCTAssertTrue(after.allIDs.isEmpty)
        XCTAssertEqual(after.dismissed, l.dismissed)
        XCTAssertEqual(after.dismissedWindows, l.dismissedWindows)
    }
}
