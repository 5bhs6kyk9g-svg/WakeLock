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

    /// The Desk Lock session a user-initiated proof (code / QR / override) would end: ringing,
    /// running, or starting within the hour.
    var activeDesk: ArmedOccurrence? {
        activeOccurrence(now: Date(), matching: { $0.deskLock })
    }

    /// The Desk Lock session AUTOMATIC paths (Wi-Fi poll, alarm button) may end: only one that is
    /// ringing or has started. Never an upcoming one, so being at the Mac early can't pre-empt it.
    var startedDesk: ArmedOccurrence? {
        guard let d = activeDesk else { return nil }
        let alerting = Set(systemAlarms.filter(\.isAlerting).map(\.id))
        return (d.start <= Date() || d.alarms.keys.contains(where: alerting.contains)) ? d : nil
    }

    func reloadDeskState() {
        // An empty read may just mean the Keychain is still locked (before first unlock): keep
        // what we have. Unpairing updates `pairings` directly.
        let p = DeskKeychain.load()
        if !p.isEmpty { pairings = p }
        if let a = AttendanceStore.load() { attendance = a }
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

    /// Pairing from a link (Camera app / pasted). Never during a Desk Lock session, so a pairing
    /// can't be used to skip one. `confirmed` is false for links opened from outside the app,
    /// which then wait for an in-app confirmation (`pendingPairing`).
    @discardableResult
    func pair(with url: URL, confirmed: Bool) -> Bool {
        guard let p = DeskPairing(pairingURL: url) else {
            banner = "That isn't a WakeLock pairing code."
            return false
        }
        if let d = activeDesk {
            log.log("Pairing refused during Desk Lock session \(Self.dayTime(d.start, calendar: calendar))")
            banner = "You can't pair a Mac during a Desk Lock session. Pair after it ends."
            return false
        }
        guard confirmed else { pendingPairing = p; return false }
        var list = pairings.filter { $0.macID != p.macID }
        list.append(p)
        guard DeskKeychain.save(list) else {
            banner = "Couldn't save the pairing to the Keychain."
            log.log("Desk Lock: Keychain save FAILED for \(p.macName)")
            return false
        }
        pairings = list
        pendingPairing = nil
        log.log("Desk Lock: paired with \(p.macName) (\(p.macID.prefix(8)))")
        banner = "Paired with \(p.macName)."
        // Ask for Local Network access now, in the foreground (a background request is silently denied).
        Task { await checkMacs(reason: "pairing", endIfPresent: false) }
        return true
    }

    func confirmPendingPairing() {
        guard let p = pendingPairing else { return }
        pair(with: p.pairingURL, confirmed: true)
        pendingPairing = nil
    }

    func unpair(_ macID: String) {
        let list = pairings.filter { $0.macID != macID }
        guard DeskKeychain.save(list) else { banner = "Couldn't update the Keychain."; return }
        pairings = list
        log.log("Desk Lock: unpaired \(macID.prefix(8))")
    }

    // MARK: URLs (Camera app scans, pairing links)

    func handle(url: URL) {
        log.log("Opened URL \(url.scheme ?? "")://\(url.host ?? "")")
        switch url.host {
        case "pair":
            pair(with: url, confirmed: false)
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

    private static let lastStepKey = "deskLastStep.v1"

    /// Verifies a scanned or typed code offline and ends the active Desk Lock session (only that
    /// one). Each code works once; 5 wrong codes in a minute lock entry for 30 s.
    @discardableResult
    func endAtDesk(_ link: DeskCodeLink, method: AttendanceRecord.Method) async -> Bool {
        refreshSystem(reason: "desk code")
        if pairings.isEmpty { reloadDeskState() }
        guard !pairings.isEmpty else { banner = "Pair your Mac first (Settings → Desk Lock)."; return false }
        guard let desk = activeDesk else { banner = "No Desk Lock session is running."; return false }
        let now = Date()
        codeFailures.removeAll { now.timeIntervalSince($0) > 60 }
        if codeFailures.count >= 5, let last = codeFailures.last, now.timeIntervalSince(last) < 30 {
            banner = "Too many wrong codes. Wait 30 seconds."
            return false
        }
        var used = (UserDefaults.standard.dictionary(forKey: Self.lastStepKey) as? [String: Int64]) ?? [:]
        guard let match = link.match(against: pairings, at: now, lastUsed: used) else {
            codeFailures.append(now)
            log.log("Desk Lock: code rejected (\(method.rawValue))")
            banner = "That code didn't match. Use the code on your Mac right now."
            return false
        }
        used[match.pairing.macID] = match.step
        UserDefaults.standard.set(used, forKey: Self.lastStepKey)
        log.log("Desk Lock: code verified from \(match.pairing.macName) via \(method.rawValue)")
        return await endActive(attendance: (.atDesk, method), expectKey: desk.key)
    }

    /// One Mac check at a time; concurrent callers (poll, intent, pairing) share its result.
    func probeMacs() async -> DeskLinkState {
        if let running = deskProbe { return await running.value }
        let pairs = pairings, sessions = deskSessions
        let task = Task<DeskLinkState, Never> {
            var last: DeskLinkState = .unreachable("No paired Mac answered")
            for p in pairs {
                switch await DeskLAN.check(p, sessions: sessions) {
                case .present(let name): return .present(name)
                case .notPresent(let why): last = .notPresent("\(p.macName): \(why)")
                case .unreachable(let why): last = .unreachable(why)
                }
            }
            return last
        }
        deskProbe = task
        deskLink = .checking
        let result = await task.value
        deskProbe = nil
        deskLink = result
        return result
    }

    /// Asks the paired Macs over the local network. Ends the Desk Lock session that had already
    /// started when the check began, if a Mac returns a signed "present" and `endIfPresent` is set.
    @discardableResult
    func checkMacs(reason: String, endIfPresent: Bool) async -> Bool {
        if pairings.isEmpty { reloadDeskState() }
        guard !pairings.isEmpty else { return false }
        let target = endIfPresent ? startedDesk : nil
        guard case .present(let name) = await probeMacs() else { return false }
        guard let target else { return true }
        log.log("Desk Lock: \(name) confirmed presence over the network (\(reason))")
        return await endActive(attendance: (.atDesk, reason == "intent" ? .intent : .lan), expectKey: target.key)
    }

    /// Runs while the home screen is visible: during a started Desk Lock session, polls the Mac
    /// every 3 s; otherwise refreshes the Mac's session list every 10 minutes.
    func deskPollLoop() async {
        var lastSync = Date.distantPast
        while !Task.isCancelled {
            if !pairings.isEmpty {
                if startedDesk != nil {
                    await checkMacs(reason: "poll", endIfPresent: true)
                    try? await Task.sleep(for: .seconds(3))
                    continue
                } else if activeDesk != nil || Date().timeIntervalSince(lastSync) > 600 {
                    // Imminent session: keep the Mac's status fresh, but never end it early.
                    lastSync = Date()
                    await checkMacs(reason: "sync", endIfPresent: false)
                }
            }
            try? await Task.sleep(for: .seconds(5))
        }
    }

    /// Emergency override: ends the Desk Lock session it was opened for, then every other
    /// sequence that is ringing or has started, so nothing keeps ringing after an emergency.
    /// Each one is recorded as an override (breaks the streak).
    func emergencyOverride(expectKey: String?) async {
        log.log("Desk Lock: EMERGENCY OVERRIDE")
        if let k = expectKey, ledger.occurrences[k] != nil {
            await endActive(attendance: (.override, nil), expectKey: k)
        }
        var ended = Set<String>()
        for _ in 0..<20 {
            let now = Date()
            let alerting = Set(systemAlarms.filter(\.isAlerting).map(\.id))
            guard let next = activeOccurrence(now: now, matching: { occ in
                !ended.contains(occ.key) && (occ.start <= now || occ.alarms.keys.contains(where: alerting.contains))
            }) else { break }
            ended.insert(next.key)
            await endActive(attendance: (.override, nil), expectKey: next.key)
        }
        // Anything still ringing that WakeLock doesn't track.
        if systemAlarms.contains(where: \.isAlerting) { await endActive(attendance: (.override, nil)) }
        banner = "Overridden. Everything ringing has stopped; recorded as an override."
    }

    /// "At desk" button on a ringing alarm. Runs in the background (possibly locked).
    func handleDeskIntent(alarmID: String) async {
        log.log("deskIntent handler in \(ProcessInfo.processInfo.processName)")
        // Always stop the alarm that was tapped, so a failed check never leaves an alert stuck.
        if let id = UUID(uuidString: alarmID) { try? AlarmManager.shared.stop(id: id) }
        refreshSystem(reason: "desk intent")
        reloadDeskState()
        guard startedDesk != nil else { log.log("deskIntent: no started Desk Lock session"); return }
        let ended = await checkMacs(reason: "intent", endIfPresent: true)
        log.log("deskIntent: \(ended ? "ended the session" : "Mac did not confirm (\(deskLink)); sequence continues")")
    }

    // MARK: Attendance

    func recordAttendance(_ occ: ArmedOccurrence, outcome: AttendanceRecord.Outcome, method: AttendanceRecord.Method?, at: Date) {
        guard !occ.isTest else { return }   // tests don't count toward streaks
        attendance.removeAll { $0.sessionKey == occ.key }
        attendance.insert(AttendanceRecord(sessionKey: occ.key, label: occ.label, scheduledStart: occ.start,
                                           endedAt: at, outcome: outcome, method: method,
                                           category: occ.kind == .work ? .work : .wake), at: 0)
        AttendanceStore.save(attendance)
    }

    /// Records a bedtime result (check-in / Health / unverified).
    func recordBedtime(key: String, bedtime: Date, outcome: AttendanceRecord.Outcome, method: AttendanceRecord.Method?, at: Date?) {
        if let e = attendance.first(where: { $0.sessionKey == key }) {
            if e.outcome == .override { return }                       // an override is final
            if outcome != .override && e.outcome != .unverified && method != .health { return }
            if e == AttendanceRecord(sessionKey: key, label: "Bedtime", scheduledStart: bedtime, endedAt: at,
                                     outcome: outcome, method: method, category: .bedtime) { return }
        }
        attendance.removeAll { $0.sessionKey == key }
        attendance.insert(AttendanceRecord(sessionKey: key, label: "Bedtime", scheduledStart: bedtime, endedAt: at,
                                           outcome: outcome, method: method, category: .bedtime), at: 0)
        attendance.sort { $0.scheduledStart > $1.scheduledStart }
        AttendanceStore.save(attendance)
    }

    /// Sequences (wake-ups and work sessions) that ran out without being completed are recorded
    /// as missed. Called with the keys reconcile is about to drop, before they leave the ledger.
    func recordMissedSessions(now: Date, dropping: [String]) {
        let finished = dropping.compactMap { ledger.occurrences[$0] }.filter {
            !$0.isTest && $0.end < now && ledger.dismissed[$0.key] == nil
        }
        guard !finished.isEmpty else { return }
        var updated = attendance
        for kind in CommitmentKind.allCases {
            let f = finished.filter { $0.kind == kind }.map { ($0.key, $0.label, $0.start) }
            updated = Attendance.withMissed(updated, finished: f, category: kind == .work ? .work : .wake)
        }
        if updated.count != attendance.count {
            log.log("\(updated.count - attendance.count) commitment(s) recorded as missed")
            attendance = updated
            AttendanceStore.save(attendance)
        }
    }

    var deskStreak: Int { Attendance.streak(attendance) }
}
