import XCTest
@testable import WakeLockCore

/// Direction 2 "more" area: Settings (five groups, guidance, subscription value), readiness list,
/// failure banners, Desk Lock phases (5-min grace, late ≠ missed), Focus exit rules and Creator
/// window copy. Canonical sample day: Tue 8 Dec 2026 (GLOSSARY).
final class D2MoreTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    private func at(_ h: Int, _ m: Int, _ s: Int = 0, day: Int = 8) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m, second: s))!
    }

    // MARK: Settings

    func testFiveGroupsInOrder() {
        XCTAssertEqual(MoreSettings.Group.allCases.count, 5)
        XCTAssertEqual(MoreSettings.Group.allCases.map(\.title),
                       ["Account & subscription", "Commitment defaults", "Permissions & readiness",
                        "Emergency & safety", "About & help"])
    }

    func testGuidanceOffNeverHidesCriticalWarnings() {
        XCTAssertTrue(MoreSettings.guidanceDefault)
        XCTAssertTrue(MoreSettings.showsGuidance(isCritical: true, enabled: false))
        XCTAssertTrue(MoreSettings.showsGuidance(isCritical: false, enabled: true))
        XCTAssertFalse(MoreSettings.showsGuidance(isCritical: false, enabled: false))
    }

    func testPhilosophyDefaultIsOn() {
        XCTAssertTrue(PhilosophyLibrary.defaultEnabled)
    }

    func testSubscriptionValue() {
        XCTAssertEqual(MoreSettings.subscriptionValue(.none, enabled: false), "Not offered yet")
        XCTAssertEqual(MoreSettings.subscriptionValue(.active(productID: SubscriptionPlan.annual.productID, willAutoRenew: true, until: nil), enabled: true), "Annual")
        XCTAssertEqual(MoreSettings.subscriptionValue(.trial(productID: SubscriptionPlan.monthly.productID, endsAt: at(9, 0), willAutoRenew: true), enabled: true), "Monthly · trial")
        XCTAssertEqual(MoreSettings.subscriptionValue(.expired, enabled: true), "Expired")
        XCTAssertFalse(MoreSettings.emergencySubtitle.contains("locks"))
    }

    // MARK: Readiness

    private func readiness(alarmPermission: MorePermission = .allowed, alarm: AlarmReadiness? = nil,
                           notifications: MorePermission = .allowed, provisioned: Bool = true,
                           blockingEnabled: Bool = true, authorized: Bool = true, selection: Bool = true,
                           healthAvailable: Bool = true, healthEnabled: Bool = true,
                           liveOn: Bool = true, liveAllowed: Bool = true, macs: [String] = ["Studio"],
                           usesDesk: Bool = true) -> MoreReadinessInputs {
        MoreReadinessInputs(alarmPermission: alarmPermission, alarm: alarm ?? .armed(next: at(4, 0, day: 9)),
                            notifications: notifications, blockingProvisioned: provisioned,
                            blockingEnabled: blockingEnabled, blockingAuthorized: authorized,
                            blockingHasSelection: selection, healthAvailable: healthAvailable,
                            healthEnabled: healthEnabled, liveActivityOn: liveOn, liveActivitiesAllowed: liveAllowed,
                            macNames: macs, usesDesk: usesDesk, calendar: cal, clockStyle: .twelveHour)
    }

    func testReadinessAllOKHasNoWatchRow() {
        let items = MoreReadiness.items(readiness())
        XCTAssertEqual(items.map(\.id), [.alarms, .notifications, .screenTime, .health, .liveActivities, .mac])
        XCTAssertFalse(items.contains { $0.title.contains("Watch") })
        XCTAssertTrue(items.allSatisfy { $0.state == .ok })
        XCTAssertEqual(MoreReadiness.summary(items).text, "All set")
        XCTAssertEqual(items[0].detail, "Allowed · Wed 4:00 AM armed")
        XCTAssertEqual(items[5].detail, "Studio · checked only at desk time")
        XCTAssertEqual(MoreReadiness.eyebrow(readiness()), "Ready for Wed · 4:00 AM")
    }

    func testReadinessStatesAndFixes() {
        let items = MoreReadiness.items(readiness(alarmPermission: .denied, alarm: .permissionDenied,
                                                  notifications: .notAsked, authorized: false,
                                                  liveAllowed: false, macs: []))
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        XCTAssertEqual(byID[.alarms]?.state, .needsAction)
        XCTAssertEqual(byID[.alarms]?.fix, .openSystemSettings)
        XCTAssertEqual(byID[.notifications]?.fix, .allowNotifications)
        XCTAssertEqual(byID[.screenTime]?.state, .revoked)
        XCTAssertEqual(byID[.screenTime]?.detail, "Access was removed. Blocking is off.")
        XCTAssertEqual(byID[.screenTime]?.fix, .restoreScreenTime)
        XCTAssertEqual(byID[.liveActivities]?.state, .revoked)
        XCTAssertEqual(byID[.mac]?.state, .needsAction)
        XCTAssertEqual(byID[.mac]?.fix, .pairMac)
        XCTAssertEqual(MoreReadiness.summary(items).text, "5 need action")
    }

    func testReadinessNotArmedAndPaused() {
        let notArmed = MoreReadiness.items(readiness(alarm: .notArmed(next: at(4, 0, day: 9))))[0]
        XCTAssertEqual(notArmed.state, .needsAction)
        XCTAssertEqual(notArmed.fix, .armNow)
        XCTAssertEqual(notArmed.detail, "Allowed · 4:00 AM not armed")
        let paused = MoreReadiness.items(readiness(alarm: .paused))[0]
        XCTAssertEqual(paused.fix, .resumeArming)
    }

    func testReadinessNotInUseIsNeutral() {
        let items = MoreReadiness.items(readiness(provisioned: false, healthAvailable: false, healthEnabled: false,
                                                  liveOn: false, macs: [], usesDesk: false))
        let byID = Dictionary(uniqueKeysWithValues: items.map { ($0.id, $0) })
        XCTAssertEqual(byID[.screenTime]?.state, .notInUse)
        XCTAssertEqual(byID[.screenTime]?.detail, "Waiting for Apple's approval. Blocking is off in this version.")
        XCTAssertEqual(byID[.health]?.state, .notInUse)
        XCTAssertEqual(byID[.liveActivities]?.state, .notInUse)
        XCTAssertEqual(byID[.mac]?.state, .notInUse)
        XCTAssertEqual(MoreReadiness.summary(items).text, "All set")
        // Blocking on with no apps chosen needs action.
        let none = MoreReadiness.items(readiness(selection: false))[2]
        XCTAssertEqual(none.state, .needsAction)
        XCTAssertEqual(MoreReadiness.summary([none]).text, "1 needs action")
    }

    // MARK: Failure banners

    private func failure(permission: MorePermission = .allowed, schedules: Bool = true,
                         alarm: AlarmReadiness? = nil, provisioned: Bool = true, blockingEnabled: Bool = false,
                         authorized: Bool = true, locking: Bool = false, deskStarted: Bool = false,
                         unreachable: Bool = false, ackZone: String? = "Australia/Sydney",
                         zone: String = "Australia/Sydney") -> MoreFailureInputs {
        MoreFailureInputs(alarmPermission: permission, hasEnabledSchedules: schedules,
                          alarm: alarm ?? .armed(next: at(4, 0, day: 9)), blockingProvisioned: provisioned,
                          blockingEnabled: blockingEnabled, blockingAuthorized: authorized,
                          lockingFeaturesOn: locking, deskSessionStarted: deskStarted, macUnreachable: unreachable,
                          macName: "Studio", acknowledgedTimeZone: ackZone, currentTimeZone: zone,
                          calendar: cal, clockStyle: .twelveHour)
    }

    func testNoBannersWhenHealthy() {
        XCTAssertTrue(MoreFailures.banners(failure()).isEmpty)
        // First run: nothing acknowledged yet, so no time zone banner.
        XCTAssertTrue(MoreFailures.banners(failure(ackZone: nil, zone: "America/Los_Angeles")).isEmpty)
    }

    func testF1PermissionOff() {
        let b = MoreFailures.banners(failure(permission: .denied, alarm: .permissionDenied))
        XCTAssertEqual(b.first?.kind, .alarmsPermissionOff)
        XCTAssertEqual(b.first?.title, "Alarms off for WakeLock.")
        XCTAssertEqual(b.first?.action, .openSystemSettings)
        XCTAssertEqual(MoreFailures.banners(failure(permission: .notAsked, alarm: .permissionDenied)).first?.action, .allowAlarms)
        // No schedules: nothing to warn about.
        XCTAssertTrue(MoreFailures.banners(failure(permission: .denied, schedules: false, alarm: .noAlarms)).isEmpty)
    }

    func testF5NotArmed() {
        let b = MoreFailures.banners(failure(alarm: .notArmed(next: at(4, 0, day: 9))))
        XCTAssertEqual(b.map(\.kind), [.alarmNotArmed])
        XCTAssertEqual(b[0].detail, "Arm 4:00 AM now. Nothing else needs to change.")
        XCTAssertEqual(b[0].action, .armNow)
    }

    func testF2RevokedAndF3RemindersOnly() {
        let revoked = MoreFailures.banners(failure(blockingEnabled: true, authorized: false))
        XCTAssertEqual(revoked.map(\.kind), [.screenTimeRevoked])
        XCTAssertEqual(revoked[0].action.title, "Restore access")
        XCTAssertFalse(revoked[0].detail.contains("you removed"))
        XCTAssertFalse(revoked[0].detail.contains("you disabled"))
        let reminders = MoreFailures.banners(failure(provisioned: false, locking: true))
        XCTAssertEqual(reminders.map(\.kind), [.remindersOnly])
        XCTAssertTrue(reminders[0].detail.contains("Your apps stay open."))
        // Flags off and blocking not wanted: no reminders-only banner.
        XCTAssertTrue(MoreFailures.banners(failure(provisioned: false)).isEmpty)
    }

    func testF4MacUnreachableOnlyDuringStartedSession() {
        XCTAssertTrue(MoreFailures.banners(failure(unreachable: true)).isEmpty)
        let b = MoreFailures.banners(failure(deskStarted: true, unreachable: true))
        XCTAssertEqual(b.first?.title, "Studio isn't answering.")
        XCTAssertEqual(b.first?.action, .enterDeskCode)
    }

    func testF6TimeZoneRestatesArming() {
        let b = MoreFailures.banners(failure(zone: "America/Los_Angeles"))
        XCTAssertEqual(b.map(\.kind), [.timeZoneChanged])
        XCTAssertEqual(b[0].title, "New time zone. Wake time is 4:00 AM local.")
        XCTAssertTrue(b[0].detail.hasPrefix("Sydney → Los Angeles. Alarm armed · 4:00 AM local."))
        XCTAssertEqual(b[0].action.title, "Keep local time")
    }

    func testBannerOrderAndOneFixEach() {
        let b = MoreFailures.banners(failure(permission: .denied, alarm: .permissionDenied, provisioned: false,
                                             blockingEnabled: true, locking: true, deskStarted: true,
                                             unreachable: true, zone: "Europe/London"))
        XCTAssertEqual(b.map(\.kind), [.alarmsPermissionOff, .macUnreachable, .timeZoneChanged, .remindersOnly])
        for banner in b {
            XCTAssertFalse(banner.title.contains("!"))
            XCTAssertFalse(banner.detail.contains("!"))
        }
    }

    // MARK: Desk Lock

    func testDeskGraceLateAndMissed() {
        let start = at(4, 10), end = at(4, 25)
        XCTAssertEqual(MoreDesk.livePhase(start: start, end: end, now: at(4, 6)), .pending(start: start))
        XCTAssertEqual(MoreDesk.livePhase(start: start, end: end, now: at(4, 14, 59)),
                       .onTime(start: start, graceEnd: at(4, 15), sequenceEnd: end))
        XCTAssertEqual(MoreDesk.livePhase(start: start, end: end, now: at(4, 16)), .late(start: start, sequenceEnd: end))
        XCTAssertFalse(MoreDesk.isLate(start: start, confirmedAt: at(4, 15)))
        XCTAssertTrue(MoreDesk.isLate(start: start, confirmedAt: at(4, 15, 1)))

        let lateRecord = AttendanceRecord(sessionKey: "k", label: "", scheduledStart: start, endedAt: at(4, 16),
                                          outcome: .atDesk, method: .code)
        XCTAssertEqual(MoreDesk.endedPhase(lateRecord), .confirmed(start: start, at: at(4, 16), late: true))
        let missed = AttendanceRecord(sessionKey: "m", label: "", scheduledStart: start, endedAt: nil, outcome: .missed)
        XCTAssertEqual(MoreDesk.endedPhase(missed), .missed(start: start))
        let over = AttendanceRecord(sessionKey: "o", label: "", scheduledStart: start, endedAt: at(4, 12), outcome: .override)
        XCTAssertEqual(MoreDesk.endedPhase(over), .overridden(start: start))
    }

    func testDeskCopy() {
        let start = at(4, 10)
        let pending = MoreDesk.copy(.pending(start: start), macName: "Studio", calendar: cal, style: .twelveHour)
        XCTAssertEqual(pending.headline, "You made a commitment. Take your seat.")
        XCTAssertTrue(pending.isOwnerLine)
        XCTAssertEqual(pending.detail, "Desk by 4:10 AM (5 min grace). Confirm on Studio.")
        let late = MoreDesk.copy(.late(start: start, sequenceEnd: at(4, 25)), macName: "Studio", calendar: cal, style: .twelveHour)
        XCTAssertTrue(late.detail!.contains("late arrival, not a miss"))
        let confirmed = MoreDesk.copy(.confirmed(start: start, at: at(4, 8), late: false), macName: nil, calendar: cal, style: .twelveHour)
        XCTAssertEqual(confirmed.headline, "Confirmed on Mac at 4:08 AM.")
        XCTAssertEqual(confirmed.detail, "Another promise kept.")
        let missed = MoreDesk.copy(.missed(start: start), macName: nil, calendar: cal, style: .twelveHour)
        XCTAssertEqual(missed.headline, "Missed 4:10 AM Desk Lock.")
        XCTAssertFalse((missed.headline + (missed.detail ?? "")).lowercased().contains("fail"))
        // Never "at your desk" (GUIDANCE §1.4).
        for p: MoreDesk.Phase in [.pending(start: start), .onTime(start: start, graceEnd: at(4, 15), sequenceEnd: at(4, 25)),
                                  .late(start: start, sequenceEnd: at(4, 25)), .confirmed(start: start, at: at(4, 8), late: true),
                                  .overridden(start: start), .missed(start: start)] {
            let c = MoreDesk.copy(p, macName: "Studio", calendar: cal, style: .twelveHour)
            XCTAssertFalse((c.headline + (c.detail ?? "")).contains("at your desk"))
        }
        XCTAssertEqual(MoreDesk.countdownTarget(.onTime(start: start, graceEnd: at(4, 15), sequenceEnd: at(4, 25))), at(4, 15))
        XCTAssertNil(MoreDesk.countdownTarget(.missed(start: start)))
    }

    func testDeskLinkLine() {
        XCTAssertEqual(MoreDesk.linkLine(.present("Studio"), macNames: ["Studio"]).text, "Confirmed on Studio")
        XCTAssertEqual(MoreDesk.linkLine(.unreachable, macNames: ["Studio"]).tone, .warning)
        XCTAssertEqual(MoreDesk.linkLine(.idle, macNames: []).tone, .warning)
    }

    // MARK: Focus and Creator

    func testFocusExitRules() {
        XCTAssertEqual(MoreFocusExit.rule(for: .flexible), .tapAndConfirm)
        XCTAssertEqual(MoreFocusExit.rule(for: .committed), .reasonAndHold(seconds: 3))
        XCTAssertEqual(MoreFocusExit.rule(for: .lockedIn), .emergencyOnly)
        XCTAssertEqual(MoreFocusExit.explanation(for: .lockedIn), "No early end. Emergency only.")
        XCTAssertEqual(MoreFocusEndReason.allCases.map(\.title), ["Done early", "Plans changed", "Not today"])
    }

    func testFocusSessionCopyIsHonest() {
        let reminders = MoreFocusSession(strictness: .committed, start: at(4, 10), end: at(6, 0), blockingActive: false)
        XCTAssertEqual(reminders.restrictionLine, "Reminders only: your apps stay open.")
        XCTAssertEqual(reminders.endEarlyBody(at: at(4, 36)), "Ending now leaves 1h 24m unused.")
        XCTAssertEqual(reminders.completedHeadline, "Deep Work complete · 1h 50m")
        XCTAssertEqual(reminders.observedLine(calendar: cal, style: .twelveHour), "Reminder block ran 4:10–6:00 AM · no early exit")
        let locked = MoreFocusSession(strictness: .lockedIn, start: at(4, 10), end: at(6, 0), blockingActive: true)
        XCTAssertTrue(locked.endEarlyBody(at: at(4, 36)).hasSuffix("Blocking for this block ends now."))
        XCTAssertEqual(locked.elapsedFraction(at: at(5, 5)), 0.5, accuracy: 0.001)
        XCTAssertEqual(locked.eyebrow, "Deep Work · Locked In")
    }

    func testCreatorWindowCopy() {
        let w = MoreCreatorWindow(start: at(6, 0), end: at(6, 15), appNames: ["Instagram", "TikTok"], blockingActive: false)
        XCTAssertEqual(w.endingLine(calendar: cal, style: .twelveHour), "Instagram and TikTok reminders end at 6:15 AM.")
        XCTAssertFalse(w.openLine(calendar: cal, style: .twelveHour).contains("lock again"))
        XCTAssertTrue(w.openLine(calendar: cal, style: .twelveHour).contains("never locked"))
        var b = w
        b.blockingActive = true
        b.parentTitle = "Work"
        XCTAssertEqual(b.endingLine(calendar: cal, style: .twelveHour), "Instagram and TikTok lock again at 6:15 AM.")
        XCTAssertEqual(b.eyebrow(calendar: cal, style: .twelveHour), "Creator window · 6:00–6:15 AM · inside Work")
        XCTAssertTrue(w.isEnding(at: at(6, 14)))
        XCTAssertFalse(w.isEnding(at: at(6, 5)))
    }
}
