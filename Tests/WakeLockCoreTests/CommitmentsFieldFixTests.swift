// Regression tests for the 9 Dec field reports on feature/commitments
// (docs/validation/COMMITMENTS_FIELD_FIXES.md).
import XCTest
@testable import WakeLockCore

final class CommitmentsFieldFixTests: XCTestCase {
    let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - Issue 1: work wording

    func testWorkCommitmentNeverSaysRise() {
        let w = CommitmentWording(isWork: true, endsAtMac: true, label: "alarm to work on my laptop")
        XCTAssertEqual(w.style, .work)
        XCTAssertNotEqual(w.dialBig, "Rise.")
        XCTAssertNotEqual(w.headline, "Rise.")
        XCTAssertEqual(w.headline, "Get to your desk.")
        XCTAssertEqual(w.productName, "Work Lock")
        XCTAssertTrue(w.dialEyebrow.contains("alarm to work on my laptop"))
        XCTAssertFalse(w.guidance.lowercased().contains("feet on the floor"))
        XCTAssertEqual(w.howToEnd, "Scan your Mac's code to end it")
        for s in [w.dialBig, w.dialEyebrow, w.headline, w.howToEnd, w.guidance, w.alertTitle(index: 3, count: 360),
                  w.liveActivityTitle(index: 3, count: 360), w.endCaption(early: false), w.endCaption(early: true)] {
            XCTAssertFalse(s.contains("Rise"), s)
            XCTAssertFalse(s.lowercased().contains("morning"), s)
            XCTAssertFalse(s.contains("I'M UP"), s)
        }
    }

    func testWorkAlertTitleNamesWorkLockAndLabel() {
        let w = CommitmentWording(isWork: true, endsAtMac: true, label: "Laptop work")
        XCTAssertEqual(w.alertTitle(index: 3, count: 360), "Work Lock 3/360 · Laptop work · scan your Mac to end")
        XCTAssertEqual(w.liveActivityTitle(index: 3, count: 360), "Work Lock 3/360 · scan your Mac to stop")
        // Generic session labels written by sessionLabel are not repeated as a name.
        let g = CommitmentWording(isWork: true, endsAtMac: true, label: "Desk Lock")
        XCTAssertEqual(g.alertTitle(index: 1, count: 2), "Work Lock 1/2 · scan your Mac to end")
        XCTAssertEqual(g.dialEyebrow, "Now · Work Lock")
    }

    func testWakeKeepsRise() {
        let w = CommitmentWording(isWork: false, endsAtMac: false, label: "Wake up")
        XCTAssertEqual(w.style, .wake)
        XCTAssertEqual(w.dialBig, "Rise.")
        XCTAssertEqual(w.headline, "Rise.")
        XCTAssertEqual(w.howToEnd, "Press I'M UP to end it")
        XCTAssertEqual(w.alertTitle(index: 1, count: 360), "WakeLock 1/360 · end it on iPhone")
        XCTAssertEqual(w.endCaption(early: false), "End this morning's alarm")
    }

    func testMacDismissedWakeUpKeepsWakeWordingButMacEnding() {
        // "-wdesk": a wake-up that ends at the Mac.
        let w = CommitmentWording(isWork: false, endsAtMac: true)
        XCTAssertEqual(w.dialBig, "Rise.")
        XCTAssertEqual(w.howToEnd, "Scan your Mac's code to end it")
        XCTAssertEqual(w.alertTitle(index: 1, count: 2), "WakeLock 1/2 · scan your Mac to end")
    }

    func testWorkEndedOnIPhoneSaysImHere() {
        let w = CommitmentWording(isWork: true, endsAtMac: false)
        XCTAssertEqual(w.howToEnd, "Press I'M HERE to end it")
        XCTAssertEqual(w.endCaption(early: false), "End this work session's alarm")
    }

    func testLiveActivityMetadataFromOlderBuildsFallsBackToWake() {
        // Alarms armed before this fix carry no kind: WakeMetadata(work: nil, desk: nil).
        let w = CommitmentWording(isWork: nil, endsAtMac: false)
        XCTAssertEqual(w.liveActivityTitle(index: 2, count: 4), "WakeLock 2/4 · open it on iPhone to stop")
        // Unknown kind but Mac-dismissed: work (v1.1 Desk Lock sessions were work sessions).
        XCTAssertEqual(CommitmentWording(isWork: nil, endsAtMac: true).style, .work)
    }

    func testUntrackedRingingIsNeutral() {
        let w = CommitmentWording.unknown
        XCTAssertNotEqual(w.dialBig, "Rise.")
        XCTAssertNotEqual(w.dialBig, "Work.")
    }

    // MARK: - Issue 2: "I'm at my desk"

    func testConfirmButtonDisabledBeforePairing() {
        let st = PresencePolicy.confirmState(everPaired: false, sessionRunning: true, confirmedSecondsAgo: nil, presentAnsweredSecondsAgo: nil)
        XCTAssertEqual(st, .needsPairing)
        XCTAssertFalse(st.canConfirm)
    }

    func testConfirmButtonDisabledWithoutSession() {
        let next = now.addingTimeInterval(3600)
        let st = PresencePolicy.confirmState(everPaired: true, sessionRunning: false, nextSessionStart: next,
                                             confirmedSecondsAgo: 5, presentAnsweredSecondsAgo: 1)
        XCTAssertEqual(st, .noSession(next: next))
        XCTAssertFalse(st.canConfirm)
    }

    func testConfirmLifecycleReadyConfirmedDeliveredExpired() {
        func st(_ c: Int?, _ a: Int?) -> PresencePolicy.ConfirmState {
            PresencePolicy.confirmState(everPaired: true, sessionRunning: true, confirmedSecondsAgo: c, presentAnsweredSecondsAgo: a)
        }
        XCTAssertEqual(st(nil, nil), .ready)
        XCTAssertEqual(st(10, nil), .confirmed(secondsLeft: PresencePolicy.confirmWindow - 10))
        // An answer sent BEFORE the click doesn't count as delivering it.
        XCTAssertEqual(st(10, 30), .confirmed(secondsLeft: PresencePolicy.confirmWindow - 10))
        XCTAssertEqual(st(10, 4), .delivered)
        XCTAssertEqual(st(PresencePolicy.confirmWindow + 1, 0), .ready, "a click older than the window no longer counts")
        XCTAssertTrue(st(10, nil).canConfirm)
    }

    func testConfirmCountsAsPresenceWithinWindowOnlyAndNeverWhenLocked() {
        // The click is presence for the iPhone's next signed check, even with no input since.
        XCTAssertTrue(PresencePolicy.isPresent(screenLocked: false, idleSeconds: 100, confirmedSecondsAgo: 30))
        XCTAssertFalse(PresencePolicy.isPresent(screenLocked: false, idleSeconds: 200, confirmedSecondsAgo: PresencePolicy.confirmWindow + 1))
        // Safeguard unchanged: a locked Mac is never present.
        XCTAssertFalse(PresencePolicy.isPresent(screenLocked: true, idleSeconds: 0, confirmedSecondsAgo: 0))
    }

    func testConfirmReachesIPhoneOnlyAsSignedAnswerToItsNonce() {
        let secret = DeskLock.newSecret()
        let pairing = DeskPairing(macID: "mac-1", macName: "Mac", secret: secret)
        let nonce = DeskLock.newNonce()
        let present = PresencePolicy.isPresent(screenLocked: false, idleSeconds: 90, confirmedSecondsAgo: 20)
        let r = PresenceResponse(macID: "mac-1", present: present, screenLocked: false, idleSeconds: 90,
                                 confirmedSecondsAgo: 20, timestamp: now).signed(nonce: nonce, secret: secret)
        XCTAssertEqual(r.verdict(nonce: nonce, pairing: pairing, now: now), .present)
        // Replayed for another nonce: rejected.
        if case .invalid = r.verdict(nonce: DeskLock.newNonce(), pairing: pairing, now: now) {} else { XCTFail("replay accepted") }
    }

    // MARK: - Issue 3: tombstone / dismissal ordering

    /// A running session of `count` 5-s pulses that started `startedAgo` s ago; the system lists
    /// the pulses still to come (the first `ringing` of those alerting).
    func runningSession(count: Int = 360, startedAgo: TimeInterval = 30, ringing: Int = 1, deskLock: Bool = false)
        -> (Occurrence, Ledger, [SystemAlarm]) {
        let start = now.addingTimeInterval(-startedAgo)
        let sched = UUID()
        let o = Occurrence(start: start, end: start.addingTimeInterval(TimeInterval((count - 1) * 5)), intervalSeconds: 5,
                           scheduleIDs: [sched], deskLock: deskLock)
        var armed = ArmedOccurrence(key: o.key, start: o.start, end: o.end, deskLock: deskLock, scheduleIDs: [sched], profile: o.profile)
        var system: [SystemAlarm] = []
        var alerting = 0
        for d in o.fireDates {
            let id = UUID()
            armed.alarms[id] = d
            if d >= now.addingTimeInterval(-5) {
                let ring = alerting < ringing && d <= now
                if ring { alerting += 1 }
                system.append(SystemAlarm(id: id, fireDate: d, isAlerting: ring))
            }
        }
        // Make sure at least one pulse is alerting.
        if alerting == 0, ringing > 0, let i = system.firstIndex(where: { $0.fireDate! >= now }) { system[i].isAlerting = true }
        var ledger = Ledger()
        ledger.occurrences[o.key] = armed
        return (o, ledger, system)
    }

    func testTombstoneIsInThePersistedLedgerBeforeAnyCancel() {
        let (o, ledger, system) = runningSession()
        let target = ledger.occurrences[o.key]!
        let plan = DismissalPlan.make(target: target, orphans: [], ledger: ledger, system: system, now: now, reason: "imup")
        // What the engine saves FIRST already holds the end and every pulse ID.
        XCTAssertNil(plan.ledgerAfter.occurrences[o.key])
        XCTAssertTrue(plan.ledgerAfter.isDismissed(o))
        XCTAssertEqual(Set(plan.ledgerAfter.tombstones[o.key]!.ids.keys), Set(target.alarms.keys))
        // Survives a JSON round trip (the ledger file).
        let decoded = try! JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(plan.ledgerAfter))
        XCTAssertEqual(decoded.tombstones, plan.ledgerAfter.tombstones)
        // Ringing first, then listed pulses earliest first.
        let ringingIDs = Set(system.filter(\.isAlerting).map(\.id))
        XCTAssertTrue(ringingIDs.contains(plan.cancelOrder[0]))
        let fires = plan.cancelOrder.dropFirst(ringingIDs.count).compactMap { id in system.first { $0.id == id }?.fireDate }
        XCTAssertEqual(fires, fires.sorted())
        XCTAssertTrue(Set(plan.stop).isSuperset(of: ringingIDs))
    }

    func testDismissalCallsAreBounded() {
        // I'M UP 25 min into a 30-min session: ~300 pulses fired long ago and are unlisted.
        let (o, ledger, system) = runningSession(count: 360, startedAgo: 25 * 60)
        let target = ledger.occurrences[o.key]!
        let plan = DismissalPlan.make(target: target, orphans: [], ledger: ledger, system: system, now: now, reason: "imup")
        let listed = Set(system.map(\.id))
        let recentUnlisted = target.alarms.filter { !listed.contains($0.key) && $0.value >= now.addingTimeInterval(-DismissalPlan.recentWindow) }
        XCTAssertEqual(plan.cancelOrder.count, listed.count + recentUnlisted.count)
        XCTAssertLessThan(plan.cancelOrder.count, target.alarms.count)
        XCTAssertFalse(plan.tombstoneOnly.isEmpty)
        // ...but every pulse is still tombstoned.
        XCTAssertEqual(plan.tombstone?.ids.count, target.alarms.count)
        XCTAssertTrue(plan.tombstoneOnly.isDisjoint(with: plan.cancelOrder))
    }

    func testImUpThenSuspendedRemainingPulsesEndedOnRelaunch() {
        let (o, ledger, system) = runningSession(count: 360, startedAgo: 30, ringing: 2)
        let target = ledger.occurrences[o.key]!
        let plan = DismissalPlan.make(target: target, orphans: [], ledger: ledger, system: system, now: now, reason: "imup")
        // Persisted, then suspended after the ringing stops and 5 cancels.
        let persisted = try! JSONDecoder().decode(Ledger.self, from: JSONEncoder().encode(plan.ledgerAfter))
        let done = Set(plan.cancelOrder.prefix(5))
        let later = now.addingTimeInterval(60)
        // A minute later: some survivors are ringing (each new pulse alerts), some imminent.
        let survivors = system.filter { !done.contains($0.id) }.map { a in
            SystemAlarm(id: a.id, fireDate: a.fireDate, isAlerting: a.fireDate! <= later && a.fireDate! > later.addingTimeInterval(-10))
        }
        XCTAssertTrue(survivors.contains(where: \.isAlerting))
        // Relaunch / foreground reconcile with the persisted ledger.
        let desired = [o]
        let p = Reconciler.plan(desired: desired, ledger: persisted, system: survivors, now: later, budget: 10_000)
        XCTAssertEqual(p.cancel, Set(survivors.map(\.id)), "every survivor is cancelled, ringing and imminent included")
        XCTAssertEqual(p.stop, Set(survivors.filter(\.isAlerting).map(\.id)))
        XCTAssertEqual(p.tombstoned, Set(survivors.map(\.id)))
        XCTAssertTrue(p.toSchedule.isEmpty, "the ended session is not topped up again")
        // The post-dismissal guard (alarmUpdates / foreground sweep) sees the same set.
        XCTAssertEqual(Set(PostDismissalGuard.hits(ledger: persisted, system: survivors).map(\.id)), Set(survivors.map(\.id)))
    }

    func testOldOrderingLeftSurvivorsProtectedAsOrphans() {
        // Before the fix: the session left the ledger with no tombstone, so after a suspension the
        // survivors were orphans that reconcile protects while anything rings (the field bug).
        let (o, ledger, system) = runningSession(count: 360, startedAgo: 30, ringing: 1)
        var old = ledger
        old.occurrences[o.key] = nil
        old.dismiss(key: o.key, start: o.start, end: o.end, scheduleIDs: o.scheduleIDs)
        let p = Reconciler.plan(desired: [o], ledger: old, system: system, now: now, budget: 10_000)
        XCTAssertTrue(p.cancel.isEmpty, "documents the old gap: nothing was cancelled while a pulse rang")
    }

    func testTombstoneNeverTouchesLiveOrOtherSessions() {
        let (o, ledger, system) = runningSession(count: 12, startedAgo: 10)
        // Another commitment armed tomorrow.
        let tomorrow = Occurrence(start: now.addingTimeInterval(86_400), end: now.addingTimeInterval(86_400 + 55), intervalSeconds: 5,
                                  scheduleIDs: [UUID()])
        var l = ledger
        var armed = ArmedOccurrence(key: tomorrow.key, start: tomorrow.start, end: tomorrow.end, scheduleIDs: tomorrow.scheduleIDs)
        var sys = system
        for d in tomorrow.fireDates { let id = UUID(); armed.alarms[id] = d; sys.append(SystemAlarm(id: id, fireDate: d, isAlerting: false)) }
        l.occurrences[tomorrow.key] = armed
        let plan = DismissalPlan.make(target: l.occurrences[o.key]!, orphans: [], ledger: l, system: sys, now: now, reason: "imup")
        XCTAssertTrue(Set(plan.cancelOrder).isDisjoint(with: armed.alarms.keys))
        let p = Reconciler.plan(desired: [o, tomorrow], ledger: plan.ledgerAfter, system: sys, now: now, budget: 10_000)
        XCTAssertTrue(p.cancel.isDisjoint(with: armed.alarms.keys))
        // A tombstoned ID that a live session owns again is never touched.
        var both = plan.ledgerAfter
        both.tombstones["x"] = SessionTombstone(key: "x", start: now, end: now, ids: [armed.alarms.keys.first!: now], dismissedAt: now, reason: "test")
        XCTAssertTrue(PostDismissalGuard.hits(ledger: both, system: sys).allSatisfy { !armed.alarms.keys.contains($0.id) })
    }

    func testTombstonesArePrunedADayAfterTheSessionEnds() {
        var l = Ledger()
        l.tombstones["a"] = SessionTombstone(key: "a", start: now, end: now, ids: [UUID(): now], dismissedAt: now, reason: "imup")
        l.pruneDismissed(now: now.addingTimeInterval(3600))
        XCTAssertNotNil(l.tombstones["a"])
        l.pruneDismissed(now: now.addingTimeInterval(86_401))
        XCTAssertNil(l.tombstones["a"])
    }

    func testOldLedgerWithoutTombstonesDecodes() {
        let json = #"{"occurrences":{},"dismissed":{},"dismissedWindows":[]}"#
        let l = try! JSONDecoder().decode(Ledger.self, from: Data(json.utf8))
        XCTAssertTrue(l.tombstones.isEmpty)
    }

    func testEmergencyTombstonesRunningSessionsOnly() {
        let (o, ledger, _) = runningSession(count: 12, startedAgo: 10)
        let later = ArmedOccurrence(key: "later", start: now.addingTimeInterval(1800), end: now.addingTimeInterval(1855),
                                    alarms: [UUID(): now.addingTimeInterval(1800)])
        var l = ledger
        l.occurrences["later"] = later
        let running = l.occurrences.values.filter { $0.isRunning(at: now) }
        let after = DismissalPlan.tombstoning(running, in: l, now: now, reason: "emergency")
        XCTAssertNotNil(after.tombstones[o.key])
        XCTAssertNil(after.tombstones["later"])
    }

    func testLateArmedPulsesJoinTheTombstone() {
        var l = Ledger()
        let id = UUID()
        l.tombstones["k"] = SessionTombstone(key: "k", start: now, end: now.addingTimeInterval(60), ids: [UUID(): now], dismissedAt: now, reason: "imup")
        l.tombstoneLateArmed(key: "k", start: now, end: now.addingTimeInterval(60), scheduleIDs: [], ids: [id: now.addingTimeInterval(30)], now: now)
        XCTAssertNotNil(l.tombstones["k"]?.ids[id])
        // A late-armed pulse that rings later is ended by reconcile, not protected as an orphan.
        let p = Reconciler.plan(desired: [], ledger: l, system: [SystemAlarm(id: id, fireDate: now, isAlerting: true)], now: now, budget: 0)
        XCTAssertEqual(p.stop, [id])
    }

    func testSweepWindowRestartsFromAStop() {
        let t = SessionTombstone(key: "k", start: now, end: now, ids: [:], dismissedAt: now, reason: "imup")
        let last = DismissalVerify.sweepOffsets.last!
        XCTAssertTrue(PostDismissalGuard.sweepActive(t, now: now.addingTimeInterval(last)))
        XCTAssertFalse(PostDismissalGuard.sweepActive(t, now: now.addingTimeInterval(last + 10)))
        XCTAssertTrue(PostDismissalGuard.sweepActive(t, now: now.addingTimeInterval(last + 10), since: now.addingTimeInterval(60)))
    }

    // MARK: - Issue 3: bounded re-arm batching

    func testRearmBatchesAreBoundedAndCoverEverything() {
        for total in [1, 29, 30, 31, 360, 1080, 2160] {
            let sizes = ArmBatching.batchSizes(total: total)
            XCTAssertEqual(sizes.reduce(0, +), total)
            XCTAssertTrue(sizes.allSatisfy { $0 >= 1 && $0 <= ArmBatching.batchSize })
            let checkpoints = (1...total).filter { ArmBatching.isCheckpoint(done: $0, total: total) }
            XCTAssertEqual(checkpoints.count, sizes.count, "one save/progress/yield per batch")
            XCTAssertEqual(checkpoints.last, total, "the last alarm always checkpoints")
        }
        XCTAssertEqual(ArmBatching.concurrency, 1, "AlarmKit documents no concurrent-schedule semantics")
    }

    func testRearmOrderIsEarliestSessionAndPulseFirst() {
        let a = Occurrence(start: now.addingTimeInterval(86_400), end: now.addingTimeInterval(86_400 + 20), intervalSeconds: 5, scheduleIDs: [])
        let b = Occurrence(start: now.addingTimeInterval(3600), end: now.addingTimeInterval(3620), intervalSeconds: 5, scheduleIDs: [])
        let reqs = [ScheduleRequest(occurrence: a, missing: a.fireDates.reversed()),
                    ScheduleRequest(occurrence: b, missing: b.fireDates.reversed())]
        let ordered = ArmBatching.ordered(reqs)
        XCTAssertEqual(ordered.map(\.occurrence.key), [b.key, a.key])
        XCTAssertEqual(ordered[0].missing, b.fireDates)
        XCTAssertEqual(ordered.flatMap(\.missing).count, reqs.flatMap(\.missing).count)
    }
}
