// Small pure decisions that AlarmEngine (app-side, AlarmKit) makes, moved here unchanged so they
// can be unit-tested (EngineRulesTests). AlarmEngine calls these; behaviour is identical to the
// inline code they replace.
import Foundation

/// Which sound file an alarm may use. WakeLock never hands AlarmKit its system default sound
/// (loud, ignores Silent mode and Focus).
public enum AlarmSoundPolicy {
    /// The only silent file shipped (device-verified).
    public static let silentFile = "silence.caf"
    /// The one opt-in audible file.
    public static let audibleFile = "alert_audible.caf"

    /// Arming is allowed only when the silent file is really in the bundle; otherwise AlarmKit
    /// would fall back to its audible default, so WakeLock refuses to arm.
    public static func mayArm(silentBundled: Bool) -> Bool { silentBundled }

    /// File for an audible alarm: the bundled audible file, else the SILENT file. Never nil, so
    /// never the system default.
    public static func audibleFallbackFile(audibleBundled: Bool) -> String {
        audibleBundled ? audibleFile : silentFile
    }

    /// The stored `sound.v1` value at launch. Any value other than the silent file (a removed
    /// test sound) resolves to silent and asks for future mornings to be re-armed once and the
    /// stored value to be rewritten. No stored value: silent, nothing to do.
    public static func resolveStored(_ raw: String?) -> (file: String, needsRearm: Bool) {
        guard let raw else { return (silentFile, false) }
        return (silentFile, raw != silentFile)
    }
}

/// Settings migration at launch (AlarmEngine.migrateToMVPDefaults).
public enum SettingsMigration {
    /// Migration waits while any morning is running or starts within the hour (changing the
    /// shape mid-sequence would re-key it); it is retried on a later launch.
    public static func isMorningInProgress(_ ledger: Ledger, now: Date) -> Bool {
        ledger.occurrences.values.contains { $0.start <= now.addingTimeInterval(3600) && $0.end >= now }
    }

    /// One-time move from the prototype defaults (5 s × 30 min × 3) to the shipping defaults,
    /// only if the user never changed them (`mvpDefaultsDone == false`), plus clamping to the
    /// offered options. A user's 45–90 min or 1–3 mornings choice is kept.
    public static func migrated(_ settings: SequenceSettings, mvpDefaultsDone: Bool) -> SequenceSettings {
        var s = settings
        if !mvpDefaultsDone, s == SequenceSettings.legacyDefaults { s = SequenceSettings() }
        let intervals = SequenceSettings.intervalOptions
        if !intervals.contains(s.intervalSeconds) {
            s.intervalSeconds = intervals.first(where: { $0 >= s.intervalSeconds }) ?? (intervals.last ?? 5)
        }
        let durations = SequenceSettings.durationOptions
        if !durations.contains(s.durationMinutes) {
            s.durationMinutes = durations.last(where: { $0 <= s.durationMinutes }) ?? (durations.first ?? 5)
        }
        // v1.2: durations up to 90 min (spacing widens automatically) and up to 3 mornings
        // (reduced automatically to fit the pending cap): clamp only to the offered ranges.
        s.durationMinutes = min(s.durationMinutes, durations.last ?? 90)
        s.armAhead = min(max(s.armAhead, 1), SequenceSettings.armAheadOptions.last ?? 2)
        return s
    }

    /// The upgrade banner is shown only when the morning length actually changed.
    public static func bannerMinutes(old: SequenceSettings, new: SequenceSettings) -> Int? {
        new.durationMinutes != old.durationMinutes ? new.durationMinutes : nil
    }
}

/// Emergency disarm decisions (AlarmEngine.emergencyDisarm).
public enum EmergencyDisarmRules {
    /// Commitments recorded as OVERRIDDEN: running, ringing, or starting within `earlyWindow`.
    /// Test sequences never count.
    public static func overridden(in ledger: Ledger, alerting: Set<UUID>, now: Date, earlyWindow: TimeInterval) -> [ArmedOccurrence] {
        ledger.occurrences.values.filter { occ in
            !occ.isTest && (occ.isRunning(at: now) || occ.alarms.keys.contains(where: alerting.contains)
                            || (occ.start > now && occ.start <= now.addingTimeInterval(earlyWindow)))
        }
    }

    /// Alarms to stop: every alerting one in the fresh read, or in the last known list when
    /// AlarmKit can't be read.
    public static func toStop(read: [SystemAlarm]?, lastKnown: [SystemAlarm]) -> [UUID] {
        (read ?? lastKnown).filter(\.isAlerting).map(\.id)
    }

    /// Alarms to cancel: everything in the fresh read; if AlarmKit can't be read, the last known
    /// list PLUS everything in the ledger (rather than nothing).
    public static func toCancel(read: [SystemAlarm]?, lastKnown: [SystemAlarm], ledgerIDs: Set<UUID>) -> Set<UUID> {
        Set((read ?? lastKnown).map(\.id)).union(read == nil ? ledgerIDs : [])
    }

    /// The ledger after disarm: no armed occurrences, but dismissed mornings and windows are kept
    /// (so resuming never re-arms a morning already ended).
    public static func ledgerAfterDisarm(_ ledger: Ledger) -> Ledger {
        var l = Ledger()
        l.dismissed = ledger.dismissed
        l.dismissedWindows = ledger.dismissedWindows
        // Tombstones too (fix/dismissal-lifecycle): a pulse of a stopped session that surfaces
        // after the disarm is still recognised, stopped and logged as a post-dismissal alert.
        l.tombstones = ledger.tombstones
        return l
    }
}
