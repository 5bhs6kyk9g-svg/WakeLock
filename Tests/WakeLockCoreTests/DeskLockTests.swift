import XCTest
@testable import WakeLockCore

final class DeskLockTests: XCTestCase {
    /// The commitments branch was written against 5 s × 30 min; the RC default is 15 min. These
    /// tests pin 30 min so their overlap assumptions don't depend on the shipping default.
    static let thirtyMinutes = SequenceSettings(intervalSeconds: 5, durationMinutes: 30, armAhead: 3)

    let rfcSecret = Data("12345678901234567890123456789012".utf8)

    // RFC 6238 appendix B, SHA-256 vectors (last 6 of the 8 digits).
    func testCodeMatchesRFC6238Vectors() {
        XCTAssertEqual(DeskLock.code(secret: rfcSecret, at: Date(timeIntervalSince1970: 59)), "119246")
        XCTAssertEqual(DeskLock.code(secret: rfcSecret, at: Date(timeIntervalSince1970: 1_111_111_109)), "084774")
        XCTAssertEqual(DeskLock.code(secret: rfcSecret, at: Date(timeIntervalSince1970: 1_234_567_890)), "819424")
    }

    func testVerifyAcceptsRecentStepsOnly() {
        let s = DeskLock.newSecret()
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let c = DeskLock.code(secret: s, at: t)
        XCTAssertTrue(DeskLock.verify(code: c, secret: s, at: t))
        XCTAssertTrue(DeskLock.verify(code: c, secret: s, at: t.addingTimeInterval(60)))    // scanned late
        XCTAssertTrue(DeskLock.verify(code: c, secret: s, at: t.addingTimeInterval(-30)))   // clock skew
        XCTAssertFalse(DeskLock.verify(code: c, secret: s, at: t.addingTimeInterval(120)))  // old photo
        XCTAssertFalse(DeskLock.verify(code: c, secret: DeskLock.newSecret(), at: t))       // other Mac
        XCTAssertFalse(DeskLock.verify(code: "12345", secret: s, at: t))
    }

    func testAcceptedCodeCannotBeReused() throws {
        let p = DeskPairing(macID: "MAC-1", macName: "Mac", secret: DeskLock.newSecret())
        let t = Date(timeIntervalSince1970: 1_800_000_000)
        let link = DeskCodeLink(macID: "", code: DeskLock.code(secret: p.secret, at: t))
        let first = try XCTUnwrap(link.match(against: [p], at: t, lastUsed: [:]))
        XCTAssertEqual(first.step, DeskLock.step(at: t))
        XCTAssertNil(link.match(against: [p], at: t, lastUsed: [p.macID: first.step]))
        // A newer code still works after the old one was used.
        let next = DeskCodeLink(macID: "", code: DeskLock.code(secret: p.secret, at: t.addingTimeInterval(30)))
        XCTAssertNotNil(next.match(against: [p], at: t.addingTimeInterval(30), lastUsed: [p.macID: first.step]))
    }

    func testRequestFreshness() {
        let now = Date()
        XCTAssertTrue(PresenceRequest(nonce: "n", macID: "m", sessions: [], timestamp: now).isFresh(now: now.addingTimeInterval(30)))
        XCTAssertFalse(PresenceRequest(nonce: "n", macID: "m", sessions: [], timestamp: now).isFresh(now: now.addingTimeInterval(120)))
    }

    func testPairingURLRoundTrip() throws {
        let p = DeskPairing(macID: "MAC-1", macName: "Liam’s MacBook Pro", secret: DeskLock.newSecret())
        let back = try XCTUnwrap(DeskPairing(pairingURL: p.pairingURL))
        XCTAssertEqual(back.macID, p.macID)
        XCTAssertEqual(back.macName, p.macName)
        XCTAssertEqual(back.secret, p.secret)
        XCTAssertNil(DeskPairing(pairingURL: URL(string: "wakelock://pair?m=x&s=AAAA")!))   // too short
        XCTAssertNil(DeskPairing(pairingURL: URL(string: "https://evil/pair?m=x")!))
    }

    func testDeskLinkParsingAndVerification() throws {
        let p = DeskPairing(macID: "MAC-1", macName: "Mac", secret: DeskLock.newSecret())
        let t = Date()
        let code = DeskLock.code(secret: p.secret, at: t)
        let link = DeskCodeLink(macID: p.macID, code: code)
        XCTAssertEqual(DeskCodeLink(scanned: link.url.absoluteString), link)
        XCTAssertEqual(DeskCodeLink(scanned: " \(code) ")?.code, code)
        XCTAssertNil(DeskCodeLink(scanned: "hello 123456"))
        XCTAssertEqual(link.verify(against: [p], at: t)?.macID, "MAC-1")
        XCTAssertEqual(DeskCodeLink(macID: "", code: code).verify(against: [p], at: t)?.macID, "MAC-1")
        XCTAssertNil(DeskCodeLink(macID: "OTHER", code: code).verify(against: [p], at: t))
        XCTAssertNil(link.verify(against: [], at: t))
    }

    func testPresenceResponseSignature() {
        let p = DeskPairing(macID: "MAC-1", macName: "Mac", secret: DeskLock.newSecret())
        let now = Date()
        let nonce = DeskLock.newNonce()
        let r = PresenceResponse(macID: "MAC-1", present: true, screenLocked: false, idleSeconds: 2,
                                 confirmedSecondsAgo: nil, timestamp: now).signed(nonce: nonce, secret: p.secret)
        XCTAssertEqual(r.verdict(nonce: nonce, pairing: p, now: now), .present)
        // Replay against a new nonce fails.
        XCTAssertEqual(r.verdict(nonce: DeskLock.newNonce(), pairing: p, now: now), .invalid("bad signature"))
        // Tampering fails.
        var t = r; t.idleSeconds = 1
        XCTAssertEqual(t.verdict(nonce: nonce, pairing: p, now: now), .invalid("bad signature"))
        // Stale.
        XCTAssertEqual(r.verdict(nonce: nonce, pairing: p, now: now.addingTimeInterval(120)), .invalid("stale answer"))
        // Other Mac's key.
        let other = DeskPairing(macID: "MAC-1", macName: "x", secret: DeskLock.newSecret())
        XCTAssertEqual(r.verdict(nonce: nonce, pairing: other, now: now), .invalid("bad signature"))
        // Signed "not present".
        let away = PresenceResponse(macID: "MAC-1", present: false, screenLocked: true, idleSeconds: 900,
                                    confirmedSecondsAgo: nil, timestamp: now).signed(nonce: nonce, secret: p.secret)
        XCTAssertEqual(away.verdict(nonce: nonce, pairing: p, now: now), .notPresent("Mac is locked"))
    }

    func testRequestAuthentication() {
        let secret = DeskLock.newSecret()
        let req = PresenceRequest(nonce: DeskLock.newNonce(), macID: "M",
                                  sessions: [DeskSession(start: Date(timeIntervalSince1970: 100), end: Date(timeIntervalSince1970: 200), label: "Deep work")])
        XCTAssertFalse(req.isAuthentic(secret: secret))
        let signed = req.signed(secret: secret)
        XCTAssertTrue(signed.isAuthentic(secret: secret))
        XCTAssertFalse(signed.isAuthentic(secret: DeskLock.newSecret()))
        var tampered = signed; tampered.sessions[0].label = "Fake"
        XCTAssertFalse(tampered.isAuthentic(secret: secret))
    }

    func testPresencePolicyNeedsUnlockAndRealActivity() {
        XCTAssertFalse(PresencePolicy.isPresent(screenLocked: true, idleSeconds: 0, confirmedSecondsAgo: 0))
        XCTAssertTrue(PresencePolicy.isPresent(screenLocked: false, idleSeconds: 3, confirmedSecondsAgo: nil))
        XCTAssertFalse(PresencePolicy.isPresent(screenLocked: false, idleSeconds: 600, confirmedSecondsAgo: nil)) // just switched on
        XCTAssertTrue(PresencePolicy.isPresent(screenLocked: false, idleSeconds: 600, confirmedSecondsAgo: 30))
        XCTAssertFalse(PresencePolicy.isPresent(screenLocked: false, idleSeconds: 600, confirmedSecondsAgo: 3600))
    }

    func testAttendanceStreakAndMissed() {
        let d = Date(timeIntervalSince1970: 1_800_000_000)
        let recs = [
            AttendanceRecord(sessionKey: "a", label: "Deep work", scheduledStart: d, endedAt: d.addingTimeInterval(372), outcome: .atDesk, method: .qr),
            AttendanceRecord(sessionKey: "b", label: "Deep work", scheduledStart: d.addingTimeInterval(-86_400), endedAt: d, outcome: .atDesk, method: .lan),
            AttendanceRecord(sessionKey: "c", label: "Deep work", scheduledStart: d.addingTimeInterval(-2 * 86_400), endedAt: d, outcome: .override),
            AttendanceRecord(sessionKey: "d", label: "Deep work", scheduledStart: d.addingTimeInterval(-3 * 86_400), endedAt: d, outcome: .atDesk),
        ]
        XCTAssertEqual(Attendance.streak(recs), 2)
        XCTAssertEqual(recs[0].secondsToDesk, 372)
        XCTAssertNil(recs[2].secondsToDesk)
        let withMissed = Attendance.withMissed(recs, finished: [("e", "Build", d.addingTimeInterval(3600)), ("a", "dup", d)])
        XCTAssertEqual(withMissed.count, 5)
        XCTAssertEqual(withMissed.first?.outcome, .missed)
        XCTAssertEqual(Attendance.streak(withMissed), 0)
    }

    // MARK: Regression: Desk Lock must not change wake behaviour

    func testOldScheduleJSONDecodesAsWake() throws {
        let json = #"[{"id":"7C9E6B9B-6A52-4D7A-9D5C-111111111111","hour":6,"minute":30,"days":[2,3,4,5,6],"isEnabled":true,"label":""}]"#
        let s = try JSONDecoder().decode([WakeSchedule].self, from: Data(json.utf8))
        XCTAssertEqual(s.first?.endMode, .wake)
    }

    func testOldLedgerDecodesAsWake() throws {
        let json = #"{"occurrences":{"k":{"key":"k","start":0,"end":60,"alarms":[],"isTest":false}}}"#
        let l = try JSONDecoder().decode(Ledger.self, from: Data(json.utf8))
        XCTAssertEqual(l.occurrences["k"]?.deskLock, false)
        XCTAssertEqual(l.occurrences["k"]?.label, "")
    }

    func testWakeKeysUnchangedAndDeskKeysDistinct() {
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        let wake = Occurrence(start: start, end: start.addingTimeInterval(1795), intervalSeconds: 5, scheduleIDs: [])
        let desk = Occurrence(start: start, end: start.addingTimeInterval(1795), intervalSeconds: 5, scheduleIDs: [], deskLock: true)
        XCTAssertEqual(wake.key, "1800000000-5s-x360")      // same format as v1.0
        XCTAssertEqual(desk.key, "1800000000-5s-x360-desk")
        XCTAssertEqual(wake.fireDates, desk.fireDates)
    }

    /// v1.2: a wake-up and an overlapping Desk Lock session are independent commitments: two
    /// sequences, never merged (previously the merge made the wake-up a Desk Lock sequence).
    func testPlannerKeepsOverlappingWakeAndDeskIndependent() throws {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Australia/Sydney")!
        let now = cal.date(from: DateComponents(year: 2026, month: 12, day: 7, hour: 1))!   // Monday
        let wake = WakeSchedule(hour: 4, minute: 0, days: Weekday.weekdays, label: "Wake")
        let desk = WakeSchedule(hour: 4, minute: 10, days: Weekday.weekdays, label: "Deep work", endMode: .desk)
        let evening = WakeSchedule(hour: 17, minute: 30, days: Weekday.weekdays, label: "Build", endMode: .desk)
        let weekend = WakeSchedule(hour: 6, minute: 0, days: [.saturday], label: "Weekend", endMode: .desk)
        let occ = Planner.occurrences(for: [wake, desk, evening, weekend], settings: Self.thirtyMinutes, now: now, calendar: cal, days: 7)
        // Monday: 4:00 wake and 4:10 desk overlap → two independent sequences, then 17:30 desk.
        XCTAssertFalse(occ[0].deskLock)
        XCTAssertEqual(occ[0].scheduleIDs, [wake.id])
        XCTAssertTrue(occ[1].deskLock)
        XCTAssertEqual(occ[1].scheduleIDs, [desk.id])
        XCTAssertTrue(occ[2].deskLock)
        XCTAssertEqual(cal.component(.hour, from: occ[2].start), 17)
        let sat = try XCTUnwrap(occ.first { cal.component(.weekday, from: $0.start) == 7 })
        XCTAssertTrue(sat.deskLock)
        XCTAssertEqual(cal.component(.hour, from: sat.start), 6)
        // A wake-only schedule stays wake.
        let only = Planner.occurrences(for: [wake], settings: Self.thirtyMinutes, now: now, calendar: cal, days: 2)
        XCTAssertFalse(only[0].deskLock)
    }

    func testSwitchingModeReplacesOnlyThatOccurrence() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)
        let a = Occurrence(start: now.addingTimeInterval(3600), end: now.addingTimeInterval(3600 + 20), intervalSeconds: 5, scheduleIDs: [])
        let b = Occurrence(start: now.addingTimeInterval(7200), end: now.addingTimeInterval(7200 + 20), intervalSeconds: 5, scheduleIDs: [])
        var ledger = Ledger()
        var system: [SystemAlarm] = []
        for o in [a, b] {
            var armed = ArmedOccurrence(key: o.key, start: o.start, end: o.end)
            for d in o.fireDates { let id = UUID(); armed.alarms[id] = d; system.append(SystemAlarm(id: id, fireDate: d, isAlerting: false)) }
            ledger.occurrences[o.key] = armed
        }
        let bDesk = Occurrence(start: b.start, end: b.end, intervalSeconds: 5, scheduleIDs: [], deskLock: true)
        let plan = Reconciler.plan(desired: [a, bDesk], ledger: ledger, system: system, now: now, budget: 1000)
        XCTAssertEqual(plan.dropKeys, [b.key])
        XCTAssertEqual(Set(plan.cancel), Set(ledger.occurrences[b.key]!.alarms.keys))
        XCTAssertEqual(plan.toSchedule.map(\.occurrence.key), [bDesk.key])
    }
}
