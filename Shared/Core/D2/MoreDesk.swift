// Direction 2 · Desk Lock view states (D1 10 config 54:7682, 11 Mac pairing 54:7766, 12 pending
// 54:7819, 12b scanner 69:3945, 13 confirmed 54:7914, 14 missed 54:7995). Pure and
// Linux-testable. It never changes how a Desk Lock session behaves: the EXISTING engine
// (AlarmEngine+Desk.swift) still decides when a session can end (code / QR / LAN presence /
// emergency override) and records the attendance. This file only names what the person sees.
//
// Timing (GUIDANCE §5.8, REVIEW "Desk by 4:10 (5 min grace)"):
//  - before the start: pending. A code can already end it (engine: within the hour).
//  - start … start + 5 min: on time ("5 min grace").
//  - after the grace, while the pulses still run: LATE. Confirming then is recorded as a late
//    arrival (the engine records it as kept, `.atDesk`, with its time); late is never missed.
//  - the sequence runs out with no proof: MISSED (the engine records it, `recordMissedSessions`).
//  - Emergency override: recorded as an override.
import Foundation

public enum MoreDesk {
    /// The grace after the Desk Lock time before a confirmation counts as late.
    public static let graceSeconds: TimeInterval = 5 * 60

    /// GUIDANCE §3 owner line, verbatim.
    public static let ownerLine = "You made a commitment. Take your seat."
    /// GUIDANCE §5.12 owner line, verbatim (once per flow).
    public static let keptLine = "Another promise kept."

    public enum Phase: Equatable, Sendable {
        /// Before the start (the session is within the hour).
        case pending(start: Date)
        /// Started, inside the 5-min grace.
        case onTime(start: Date, graceEnd: Date, sequenceEnd: Date)
        /// Past the grace, pulses still running: confirming records a late arrival.
        case late(start: Date, sequenceEnd: Date)
        case confirmed(start: Date, at: Date, late: Bool)
        case overridden(start: Date)
        case missed(start: Date)
    }

    /// The phase of a live (not yet ended) session.
    public static func livePhase(start: Date, end: Date, now: Date) -> Phase {
        if now < start { return .pending(start: start) }
        let graceEnd = start.addingTimeInterval(graceSeconds)
        if now < graceEnd { return .onTime(start: start, graceEnd: min(graceEnd, end), sequenceEnd: end) }
        return .late(start: start, sequenceEnd: end)
    }

    /// The phase of an ended session from its attendance record (nil for a bedtime / unverified).
    public static func endedPhase(_ r: AttendanceRecord) -> Phase? {
        switch r.outcome {
        case .atDesk:
            let at = r.endedAt ?? r.scheduledStart
            return .confirmed(start: r.scheduledStart, at: at, late: isLate(start: r.scheduledStart, confirmedAt: at))
        case .override: return .overridden(start: r.scheduledStart)
        case .missed: return .missed(start: r.scheduledStart)
        case .unverified, .skipped, .rest: return nil
        }
    }

    /// Late = confirmed after the 5-min grace. Late still counts as kept; it is never missed.
    public static func isLate(start: Date, confirmedAt: Date) -> Bool {
        confirmedAt.timeIntervalSince(start) > graceSeconds
    }

    public struct Copy: Equatable, Sendable {
        public var eyebrow: String
        public var headline: String
        public var detail: String?
        /// The headline is the owner line (drawn in the display style).
        public var isOwnerLine: Bool
    }

    public static func copy(_ phase: Phase, macName: String?, calendar: Calendar, style: D2Format.ClockStyle) -> Copy {
        let t = { (d: Date) in D2Format.time(d, calendar: calendar, style: style) }
        let mac = macName ?? "your Mac"
        switch phase {
        case .pending(let start):
            return Copy(eyebrow: "Desk Lock · by \(t(start))", headline: ownerLine,
                        detail: "Desk by \(t(start)) (5 min grace). Confirm on \(mac).", isOwnerLine: true)
        case .onTime(let start, let graceEnd, _):
            return Copy(eyebrow: "Desk Lock · by \(t(start))", headline: ownerLine,
                        detail: "Pulses continue until \(mac) confirms. Grace until \(t(graceEnd)).", isOwnerLine: true)
        case .late(_, let end):
            return Copy(eyebrow: "Desk Lock · past the grace", headline: "Sit down now and confirm on \(mac).",
                        detail: "Confirming now records a late arrival, not a miss. Pulses stop at \(t(end)); then it is recorded as missed.",
                        isOwnerLine: false)
        case .confirmed(_, let at, let late):
            return Copy(eyebrow: late ? "Desk Lock · late" : "Desk Lock · confirmed",
                        headline: "Confirmed on Mac at \(t(at)).",
                        detail: late ? "Recorded as a late arrival, not a miss." : keptLine, isOwnerLine: false)
        case .overridden:
            return Copy(eyebrow: "Desk Lock · override", headline: "Ended with an emergency override.",
                        detail: "Recorded as an override. Your other alarms are not affected.", isOwnerLine: false)
        case .missed(let start):
            return Copy(eyebrow: "Desk Lock · missed", headline: "Missed \(t(start)) Desk Lock.",
                        detail: "Not confirmed on your Mac before the pulses ended. Recorded once, as missed.",
                        isOwnerLine: false)
        }
    }

    /// The deadline a countdown should count to (nil once ended).
    public static func countdownTarget(_ phase: Phase) -> Date? {
        switch phase {
        case .pending(let start): return start
        case .onTime(_, let graceEnd, _): return graceEnd
        case .late(_, let end): return end
        case .confirmed, .overridden, .missed: return nil
        }
    }

    // MARK: Mac link line

    /// Mirrors the app's `DeskLinkState` (AlarmEngine+Desk.swift) without depending on it.
    public enum Link: Equatable, Sendable {
        case idle
        case checking
        case present(String)
        case notPresent(String)
        case unreachable
    }

    public enum LinkTone: Equatable, Sendable { case neutral, success, warning }

    /// One line under the desk actions. "Confirmed on Mac", never "at your desk" (GUIDANCE §1.4).
    public static func linkLine(_ link: Link, macNames: [String]) -> (text: String, tone: LinkTone) {
        guard !macNames.isEmpty else {
            return ("No Mac paired. Use Emergency, then pair one in Settings › Desk Lock.", .warning)
        }
        let names = macNames.joined(separator: ", ")
        switch link {
        case .idle, .checking: return ("\(names) · checking", .neutral)
        case .present(let n): return ("Confirmed on \(n)", .success)
        case .notPresent(let why): return ("Waiting for you · \(why)", .neutral)
        case .unreachable: return ("\(names) isn't answering on this network. Enter its code instead.", .warning)
        }
    }

    /// Frame 10 "AT DESK BY" detail: "Mon–Fri" style repeat text plus the end mode facts.
    public static let proofLines: [(title: String, detail: String)] = [
        ("Code or QR from the Mac", "Always on · single-use, changes every 30 s"),
        ("Wi-Fi presence", "While WakeLock is open and your Mac is unlocked"),
        ("Pulses until confirmed", "Silent pulses from the Desk Lock time until proof, for up to your sequence length"),
        ("If missed", "Recorded once, as missed. Confirming during the pulses after the grace counts as late."),
    ]
}
