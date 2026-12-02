// Desk Lock on the iPhone: ending a sequence only with proof from the paired Mac.
//
// Paths, strongest first (see DESK_LOCK.md):
//  1. Code / QR from the Mac, typed or scanned in WakeLock (foreground, offline, verified with the
//     pairing secret). Also works by scanning the Mac's QR with the iPhone Camera app, which opens
//     wakelock://desk?... in WakeLock.
//  2. LAN presence: while WakeLock is open during a session it asks the Mac every few seconds and
//     ends the session once the Mac's SIGNED answer says you are there.
//  3. "At desk" button on the ringing alarm (DeskCheckIntent): same LAN check from the background.
//     Unverified on hardware; never relied on.
//  Emergency override always works and is recorded in attendance as an override.
import Foundation
import AlarmKit

enum DeskLinkState: Equatable {
    case idle
    case checking
    case present(String)
    case notPresent(String)
    case unreachable(String)
}

extension AlarmEngine {
    static let shared = AlarmEngine()

    var activeDesk: ArmedOccurrence? {
        activeOccurrence(now: Date()).flatMap { $0.deskLock ? $0 : nil }
    }

    func sessionLabel(_ occ: Occurrence) -> String {
        let names = occ.scheduleIDs.compactMap { id in schedules.first { $0.id == id }?.label }.filter { !$0.isEmpty }
        return names.isEmpty ? (occ.deskLock ? "Desk Lock" : "Wake up") : names.joined(separator: " + ")
    }

    /// Upcoming and current Desk Lock sessions, for the Mac's code screen.
    var deskSessions: [DeskSession] {
        let now = Date()
        var out = ledger.occurrences.values.filter { $0.deskLock && $0.end > now }
            .map { DeskSession(start: $0.start, end: $0.end, label: $0.label) }
        for occ in planned where occ.deskLock && occ.end > now && !ledger.isDismissed(occ)
            && !out.contains(where: { $0.start == occ.start }) {
            out.append(DeskSession(start: occ.start, end: occ.end, label: sessionLabel(occ)))
        }
        return out.sorted { $0.start < $1.start }.prefix(20).map { $0 }
    }

    // MARK: Pairing

    @discardableResult
    func pair(with url: URL) -> Bool {
        guard let p = DeskPairing(pairingURL: url) else {
            banner = "That isn't a WakeLock pairing code."
            return false
        }
        var list = pairings.filter { $0.macID != p.macID }
        list.append(p)
        guard DeskKeychain.save(list) else {
            banner = "Couldn't save the pairing to the Keychain."
            log.log("Desk Lock: Keychain save FAILED for \(p.macName)")
            return false
        }
        pairings = list
        log.log("Desk Lock: paired with \(p.macName) (\(p.macID.prefix(8)))")
        banner = "Paired with \(p.macName)."
        // Ask for Local Network access now, in the foreground (a background request is silently denied).
        Task { await checkMacs(reason: "pairing", endIfPresent: false) }
        return true
    }

    func unpair(_ macID: String) {
        let list = pairings.filter { $0.macID != macID }
        DeskKeychain.save(list)
        pairings = list
        log.log("Desk Lock: unpaired \(macID.prefix(8))")
    }

    // MARK: URLs (Camera app scans, pairing links)

    func handle(url: URL) {
        log.log("Opened URL \(url.scheme ?? "")://\(url.host ?? "")")
        switch url.host {
        case "pair":
            pair(with: url)
        case "desk":
            guard let link = DeskCodeLink(url: url) else { banner = "Unreadable desk code."; return }
            Task { await endAtDesk(link, method: .qr) }
        #if DEBUG
        case "quicktest":
            // Debug builds only: lets the simulator test run without tapping through Settings.
            Task { await runQuickTest(desk: url.query?.contains("desk") == true) }
        #endif
        default:
            break
        }
    }

    // MARK: Ending with proof

    /// Verifies a scanned or typed code offline and ends the active Desk Lock sequence.
    @discardableResult
    func endAtDesk(_ link: DeskCodeLink, method: AttendanceRecord.Method) async -> Bool {
        refreshSystem(reason: "desk code")
        guard !pairings.isEmpty else { banner = "Pair your Mac first (Settings → Desk Lock)."; return false }
        guard let mac = link.verify(against: pairings, at: Date()) else {
            log.log("Desk Lock: code rejected (\(method.rawValue))")
            banner = "That code didn't match. Use the code on your Mac right now."
            return false
        }
        guard activeOccurrence(now: Date()) != nil || isRinging else {
            banner = "Code accepted, but no session is running."
            return false
        }
        log.log("Desk Lock: code verified from \(mac.macName) via \(method.rawValue)")
        return await endActive(attendance: (.atDesk, method))
    }

    /// Asks every paired Mac over the local network. Ends the active Desk Lock session if one
    /// returns a signed "present" answer and `endIfPresent` is set.
    @discardableResult
    func checkMacs(reason: String, endIfPresent: Bool) async -> Bool {
        guard !pairings.isEmpty else { return false }
        if case .checking = deskLink { return false }
        deskLink = .checking
        let sessions = deskSessions
        var last: DeskLinkState = .unreachable("No paired Mac answered")
        for p in pairings {
            switch await DeskLAN.check(p, sessions: sessions) {
            case .present(let name):
                deskLink = .present(name)
                if endIfPresent, activeDesk != nil {
                    log.log("Desk Lock: \(name) confirmed presence over the network (\(reason))")
                    return await endActive(attendance: (.atDesk, reason == "intent" ? .intent : .lan))
                }
                return true
            case .notPresent(let why): last = .notPresent("\(p.macName): \(why)")
            case .unreachable(let why): last = .unreachable(why)
            }
        }
        deskLink = last
        return false
    }

    /// Runs while the home screen is visible: during a Desk Lock session, polls the Mac every 3 s;
    /// otherwise refreshes the Mac's session list every 10 minutes.
    func deskPollLoop() async {
        var lastSync = Date.distantPast
        while !Task.isCancelled {
            if !pairings.isEmpty {
                if activeDesk != nil {
                    await checkMacs(reason: "poll", endIfPresent: true)
                    try? await Task.sleep(for: .seconds(3))
                    continue
                } else if Date().timeIntervalSince(lastSync) > 600 {
                    lastSync = Date()
                    await checkMacs(reason: "sync", endIfPresent: false)
                }
            }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    /// Emergency override: always ends the active Desk Lock session. Logged as a break in the streak.
    func emergencyOverride() async {
        log.log("Desk Lock: EMERGENCY OVERRIDE")
        await endActive(attendance: (.override, nil))
    }

    /// "At desk" button on a ringing alarm. Runs in the background (possibly locked).
    func handleDeskIntent(alarmID: String) async {
        // Always stop the alarm that was tapped, so a failed check never leaves an alert stuck.
        if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
        refreshSystem(reason: "desk intent")
        guard activeDesk != nil else { log.log("deskIntent: no active Desk Lock session"); return }
        let ended = await checkMacs(reason: "intent", endIfPresent: true)
        log.log("deskIntent: \(ended ? "ended the session" : "Mac did not confirm (\(deskLink)); sequence continues")")
    }

    // MARK: Attendance

    func recordAttendance(_ occ: ArmedOccurrence, outcome: AttendanceRecord.Outcome, method: AttendanceRecord.Method?, at: Date) {
        guard !occ.isTest else { return }   // tests don't count toward the streak
        attendance.removeAll { $0.sessionKey == occ.key }
        attendance.insert(AttendanceRecord(sessionKey: occ.key, label: occ.label, scheduledStart: occ.start,
                                           endedAt: at, outcome: outcome, method: method), at: 0)
        AttendanceStore.save(attendance)
    }

    /// Desk Lock sessions whose sequence ran out without proof are recorded as missed.
    func recordMissedDeskSessions(now: Date) {
        let finished = ledger.occurrences.values.filter {
            $0.deskLock && !$0.isTest && $0.end.addingTimeInterval(60) < now && ledger.dismissed[$0.key] == nil
        }
        guard !finished.isEmpty else { return }
        let updated = Attendance.withMissed(attendance, finished: finished.map { ($0.key, $0.label, $0.start) })
        if updated.count != attendance.count {
            log.log("Desk Lock: \(updated.count - attendance.count) session(s) recorded as missed")
            attendance = updated
            AttendanceStore.save(attendance)
        }
    }

    var deskStreak: Int { Attendance.streak(attendance) }
}
