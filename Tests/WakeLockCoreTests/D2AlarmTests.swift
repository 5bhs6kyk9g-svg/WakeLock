import XCTest
@testable import WakeLockCore

/// Direction 2 · Alarm surfaces: ringing takeover state, GLOSSARY alarm copy, Emergency hub
/// (flag ON / OFF scopes, other exits), paused / stopped results, wrist test copy, sound options,
/// safeguards, spacing and arming status, consent copy v1. Sample day: Tue 8 Dec 2026, wake 4:00.
final class D2AlarmTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()

    private func at(_ h: Int, _ m: Int, _ s: Int = 0, day: Int = 8) -> Date {
        cal.date(from: DateComponents(year: 2026, month: 12, day: day, hour: h, minute: m, second: s))!
    }

    private func wake(test: Bool = false, kind: CommitmentKind = .wake, desk: Bool = false, label: String = "") -> AlarmSequence {
        AlarmSequence(start: at(4, 0), end: at(4, 15), isTest: test, kind: kind, deskLock: desk, label: label)
    }

    private func ringing(now: Date, phone: AlarmSequence?, desk: AlarmSequence? = nil, untracked: Bool = false,
                         next: AlarmNext? = AlarmNext(start: Date(), armed: true)) -> AlarmRingingState {
        let n = next.map { AlarmNext(start: $0.armed ? at(4, 0, day: 9) : at(4, 0, day: 9), armed: $0.armed) }
        return AlarmRingingResolver.resolve(AlarmRingingInputs(now: now, calendar: cal, clockStyle: .twelveHour, phone: phone, desk: desk,
                                                               untrackedRinging: untracked, intervalSeconds: 5, durationMinutes: 15, next: n))
    }

    // MARK: Copy

    func testGlossaryAlarmCopyIsExact() {
        let s = AlarmCopy.alarmCopy(intervalSeconds: 5, durationMinutes: 15, endsAt: at(4, 15), calendar: cal, style: .twelveHour)
        XCTAssertEqual(s, "Pulses every 5 s for up to 15 min (until 4:15). If you don't hold I'M UP, the morning is recorded as missed.")
        XCTAssertEqual(AlarmCopy.sequenceLine(intervalSeconds: 8, durationMinutes: 90, endsAt: nil, calendar: cal, style: .twelveHour),
                       "Pulses every 8 s for up to 1h 30m.")
    }

    func testNoExclamationMarksInAnyCopy() {
        let all = [AlarmCopy.ownerWake, AlarmCopy.wakeDetail, AlarmCopy.stopLine, AlarmCopy.missedLine, AlarmCopy.safetyLine,
                   WristTestCopy.title, WristTestCopy.honesty, WristTestCopy.didNotResult, WristTestCopy.clearedWithSoundBackup,
                   WristTestCopy.clearedStaySilent, WristTestCopy.notReachingWithSoundBackup, AudibleConsentCopy.intro,
                   AudibleConsentCopy.afterDecline, AudibleConsentCopy.whoHears] + AudibleConsentCopy.points
        for s in all { XCTAssertFalse(s.contains("!"), s) }
    }

    func testDayTimeWords() {
        let now = at(4, 3)
        XCTAssertEqual(AlarmCopy.dayTime(at(4, 0, day: 9), now: now, calendar: cal, style: .twelveHour), "Tomorrow · Wed 4:00 AM")
        XCTAssertEqual(AlarmCopy.dayTimeInSentence(at(4, 0, day: 9), now: now, calendar: cal, style: .twelveHour), "Tomorrow, Wed 4:00 AM,")
        XCTAssertEqual(AlarmCopy.dayTime(at(19, 30), now: now, calendar: cal, style: .twelveHour), "Today 7:30 PM")
        XCTAssertEqual(AlarmCopy.dayTime(at(4, 0, day: 10), now: now, calendar: cal, style: .twelveHour), "Thu 10 Dec 4:00 AM")
    }

    // MARK: Ringing

    func testRingingWakeMatchesFigma4a() {
        let s = ringing(now: at(4, 0, 42), phone: wake())
        XCTAssertEqual(s.clock, "4:00")
        XCTAssertEqual(s.eyebrow, "WakeLock · Tue 4:00 AM")
        XCTAssertEqual(s.statusLine, "Ringing 42 s · pulses every 5 s until 4:15")
        XCTAssertEqual(s.pulseLine, "Pulse 9 of 181 · every 5 s")
        XCTAssertEqual(s.headline, "Feet on the floor.")
        XCTAssertEqual(s.holdLabel, "Hold to end · I'M UP")
        XCTAssertEqual(s.nextLine, "Tomorrow · Wed 4:00 AM · armed")
        XCTAssertTrue(s.allowsLastNight)
        XCTAssertFalse(s.showsDeskPanel)
        XCTAssertTrue(s.sequenceCopy.hasPrefix("Stop on your Watch silences one pulse. Pulses every 5 s for up to 15 min (until 4:15)."))
    }

    func testRingingNextNotArmedIsNeverCalledArmed() {
        let s = ringing(now: at(4, 1), phone: wake(), next: AlarmNext(start: Date(), armed: false))
        XCTAssertEqual(s.nextLine, "Tomorrow · Wed 4:00 AM · not armed yet")
    }

    func testRingingPulseArithmeticMatchesEnginePulseInfo() {
        let p = AlarmPulse(start: at(4, 0), end: at(4, 15), intervalSeconds: 5, now: at(4, 3, 2))
        XCTAssertEqual(p.index, 37); XCTAssertEqual(p.total, 181); XCTAssertEqual(p.nextIn, 3)
        let before = AlarmPulse(start: at(4, 0), end: at(4, 15), intervalSeconds: 5, now: at(3, 59, 50))
        XCTAssertEqual(before.index, 0); XCTAssertEqual(before.nextIn, 10)
    }

    func testRingingWorkLockSaysImHere() {
        let s = ringing(now: at(4, 1), phone: wake(kind: .work, label: "Standup"))
        XCTAssertEqual(s.holdWord, "I'M HERE")
        XCTAssertEqual(s.eyebrow, "Work Lock · Standup")
        XCTAssertFalse(s.allowsLastNight)
    }

    func testRingingDeskOnlyHasNoHold() {
        let s = ringing(now: at(4, 1), phone: nil, desk: wake(kind: .work, desk: true))
        XCTAssertNil(s.holdWord)
        XCTAssertTrue(s.showsDeskPanel)
        XCTAssertNotNil(s.deskNotice)
        XCTAssertEqual(s.headline, AlarmCopy.ownerDesk)
    }

    func testRingingDeskOnlyWithUntrackedKeepsHold() {
        let s = ringing(now: at(4, 1), phone: nil, desk: wake(kind: .work, desk: true), untracked: true)
        XCTAssertEqual(s.holdWord, "I'M UP")
        XCTAssertTrue(s.showsDeskPanel)
    }

    func testRingingWakePlusDeskDueWithinHourShowsBoth() {
        let desk = AlarmSequence(start: at(4, 10), end: at(4, 25), kind: .work, deskLock: true)
        let s = ringing(now: at(4, 1), phone: wake(), desk: desk)
        XCTAssertEqual(s.holdWord, "I'M UP")
        XCTAssertTrue(s.showsDeskPanel)
        XCTAssertNil(s.deskNotice)
    }

    func testRingingUntrackedOnly() {
        let s = ringing(now: at(4, 1), phone: nil, untracked: true)
        XCTAssertEqual(s.holdWord, "I'M UP")
        XCTAssertNil(s.pulseLine)
        XCTAssertEqual(s.statusLine, "Pulses are ringing")
    }

    func testRingingQuickTest() {
        let t = AlarmSequence(start: at(4, 0), end: at(4, 0, 55), isTest: true)
        let s = ringing(now: at(4, 0, 10), phone: t)
        XCTAssertTrue(s.isTest)
        XCTAssertFalse(s.allowsLastNight)
        XCTAssertEqual(s.pulse?.total, WristTestCopy.pulses)
        XCTAssertTrue(s.eyebrow.hasPrefix("Test alarm"))
    }

    // MARK: After I'M UP

    func testAfterImUp() {
        let s = AlarmAfterResolver.resolve(endedAt: at(4, 2), start: at(4, 0), pulses: 25, early: false,
                                           next: AlarmNext(start: at(4, 0, day: 9), armed: true), calendar: cal, style: .twelveHour)
        XCTAssertEqual(s.eyebrow, "Morning · ended 4:02 AM")
        XCTAssertEqual(s.headline, ["Feet on the floor.", "The day has begun."])
        XCTAssertEqual(s.summary, "Up at 4:02 AM after 25 pulses.")
        XCTAssertEqual(s.keptLine, "Wake-up kept · held I'M UP at 4:02 AM")
        let early = AlarmAfterResolver.resolve(endedAt: at(3, 30), start: at(4, 0), pulses: 0, early: true, next: nil, calendar: cal, style: .twelveHour)
        XCTAssertNil(early.keptLine)
        XCTAssertTrue(early.summary.hasPrefix("Ended early"))
    }

    // MARK: Emergency hub

    private func hub(flag: Bool, stoppable: Bool, ringing: Bool = true, desk: Bool = false, bedtime: Bool = false,
                     armed: Bool = true, paused: Bool = false, test: Bool = false, present: Bool = false,
                     unverified: Bool = false) -> EmergencyHubState {
        EmergencyHubResolver.resolve(EmergencyHubInputs(now: at(4, 3), calendar: cal, clockStyle: .twelveHour, wakeOnlyEnabled: flag,
                                                        wakeAlarmStoppable: stoppable, ringingIsTest: test, anythingRinging: ringing,
                                                        deskSessionActive: desk, bedtimeBlockingActive: bedtime,
                                                        next: AlarmNext(start: at(4, 0, day: 9), armed: armed), alreadyPaused: paused,
                                                        alarmsPresent: present, alarmsUnverified: unverified))
    }

    func testFlagOffIsExactlyTheExistingAllFutureWithHonestCopy() {
        let h = hub(flag: false, stoppable: true)
        XCTAssertEqual(h.actions.map(\.kind), [.emergencyDisarm])
        XCTAssertEqual(h.defaultAction?.kind.scope, .allFuture)
        XCTAssertTrue(h.defaultAction!.kind.pausesArming)
        XCTAssertEqual(h.defaultAction?.consequence,
                       "Stops this alarm now and pauses all WakeLock alarms until you tap Resume. Tomorrow, Wed 4:00 AM, will not ring unless you resume.")
        XCTAssertEqual(h.defaultAction?.holdLabel, "Hold 3 s to stop all alarms")
        XCTAssertFalse(h.actions.contains { $0.kind == .stopWakeAlarm })
    }

    func testFlagOnDefaultsToCurrentWakeAlarmWithSeparateFutureOption() {
        let h = hub(flag: true, stoppable: true)
        XCTAssertEqual(h.actions.map(\.kind), [.stopWakeAlarm, .turnOffFutureAlarms])
        XCTAssertEqual(h.defaultAction?.kind, .stopWakeAlarm)
        XCTAssertEqual(h.defaultAction?.kind.scope, .currentWakeAlarm)
        XCTAssertFalse(h.defaultAction!.kind.pausesArming)
        XCTAssertEqual(h.defaultAction?.consequence, "Stops this wake alarm now. Tomorrow, Wed 4:00 AM, stays armed.")
        let future = h.actions[1]
        XCTAssertFalse(future.isDefault)
        XCTAssertEqual(future.kind.scope, .allFuture)
    }

    func testFlagOnNeverClaimsTomorrowArmedWhenItIsNot() {
        let h = hub(flag: true, stoppable: true, armed: false)
        XCTAssertFalse(h.defaultAction!.consequence.contains("stays armed"))
    }

    func testFlagOnWithNothingRingingOffersNoNoOpStop() {
        let h = hub(flag: true, stoppable: false, ringing: false)
        XCTAssertEqual(h.actions.map(\.kind), [.turnOffFutureAlarms])
        XCTAssertNil(h.defaultAction)
        XCTAssertEqual(h.note, "No wake alarm is ringing. Your upcoming alarms stay armed.")
    }

    func testOtherRestrictionsKeepTheirOwnExits() {
        let h = hub(flag: true, stoppable: true, desk: true, bedtime: true)
        XCTAssertEqual(h.otherExits.map(\.kind), [.deskOverride, .bedtimeUnlock])
        XCTAssertTrue(h.defaultAction!.consequence.contains("Desk Lock keeps running"))
        XCTAssertTrue(hub(flag: false, stoppable: false).otherExits.isEmpty)
    }

    func testAlreadyPausedOffersNothingMore() {
        let h = hub(flag: true, stoppable: false, ringing: false, paused: true)
        XCTAssertTrue(h.actions.isEmpty)
        XCTAssertNotNil(h.note)
    }

    func testAlreadyPausedNothingHeldSaysSoTruthfully() {
        for flag in [false, true] {
            let h = hub(flag: flag, stoppable: false, ringing: false, paused: true, present: false)
            XCTAssertTrue(h.actions.isEmpty)
            XCTAssertEqual(h.note, "Arming is already paused. iOS holds no WakeLock alarm, and none is scheduled until you resume.")
        }
    }

    func testAlreadyPausedButAlarmsStillHeldOffersTheAllAlarmsRetry() {
        // Emergency disarm left survivors ("N alarms remain. Try again."): the retry must exist.
        for flag in [false, true] {
            let h = hub(flag: flag, stoppable: false, ringing: false, paused: true, present: true)
            XCTAssertEqual(h.actions.map(\.kind), [.emergencyDisarm])
            XCTAssertEqual(h.defaultAction?.kind.scope, .allFuture)
            XCTAssertEqual(h.defaultAction?.title, "Emergency disarm again")
            XCTAssertEqual(h.note, "Arming is paused, but iOS still holds WakeLock alarms. Emergency disarm again to remove them.")
            XCTAssertFalse(h.note!.contains("No WakeLock alarm is scheduled"))
            XCTAssertFalse(h.defaultAction!.consequence.contains("Stops the alarm ringing"))
        }
    }

    func testAlreadyPausedButStillRingingOffersTheRetryAsDefault() {
        let h = hub(flag: true, stoppable: true, ringing: true, paused: true, present: true)
        XCTAssertEqual(h.actions.map(\.kind), [.emergencyDisarm])
        XCTAssertTrue(h.defaultAction!.isDefault)
        XCTAssertEqual(h.note, "Arming is paused, but a WakeLock alarm is still ringing. Emergency disarm again to stop it.")
        XCTAssertTrue(h.defaultAction!.consequence.hasPrefix("Stops the alarm ringing now"))
        XCTAssertTrue(h.defaultAction!.consequence.contains("Arming stays paused until you tap Resume"))
    }

    func testAlreadyPausedWithUnverifiedReadNeverClaimsNothingHeld() {
        let h = hub(flag: false, stoppable: false, ringing: false, paused: true, present: false, unverified: true)
        XCTAssertEqual(h.actions.map(\.kind), [.emergencyDisarm])
        XCTAssertFalse(h.note!.contains("holds no WakeLock alarm"))
    }

    func testTestAlarmIsNeverRecorded() {
        XCTAssertTrue(hub(flag: true, stoppable: true, test: true).defaultAction!.recordLine.hasPrefix("Test alarms are never recorded"))
    }

    func testEveryHoldIsTheThreeSecondEmergencyHold() {
        XCTAssertEqual(HoldPurpose.emergency.seconds, 3)
        for a in hub(flag: true, stoppable: true).actions + hub(flag: false, stoppable: true).actions {
            XCTAssertTrue(a.holdLabel.hasPrefix("Hold 3 s"))
        }
    }

    /// Owner decision 5 Dec 2026: every emergency / override hold is 3 s and reads it from
    /// `HoldPurpose.emergency.seconds`; I'M UP stays 5 s. The SwiftUI sites can't be compiled on
    /// Linux, so this pins them in the sources (skipped when the app sources aren't next to the tests).
    func testEmergencyHoldSitesUseTheThreeSecondConstantAndHaveAConfirmedAccessibleAction() throws {
        let root = URL(fileURLWithPath: #filePath).resolvingSymlinksInPath()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let desk = root.appendingPathComponent("WakeLock/Desk/DeskViews.swift")
        guard FileManager.default.fileExists(atPath: desk.path) else { throw XCTSkip("app sources not available") }
        func src(_ p: String) throws -> String { try String(contentsOf: root.appendingPathComponent(p), encoding: .utf8) }
        let deskSrc = try src("WakeLock/Desk/DeskViews.swift")
        XCTAssertTrue(deskSrc.contains("static let holdSeconds: Double = HoldPurpose.emergency.seconds"), "Desk override: 3 s")
        XCTAssertTrue(deskSrc.contains("accessibilityAction(named: \"Override now\") { confirmAccessible = true }"))
        XCTAssertTrue(deskSrc.contains(".alert(\"Override this Desk Lock?\""))
        XCTAssertTrue(try src("WakeLock/Views/SettingsView.swift").contains("holdSeconds: Double = HoldPurpose.emergency.seconds"))
        let ds = try src("WakeLock/Views/DesignSystem.swift")
        XCTAssertTrue(ds.contains(".alert(confirmationTitle, isPresented: $confirmAccessible)"), "v1.2 HoldToConfirm confirms")
        let blocking = try src("WakeLock/Sleep/SleepSettingsViews.swift")
        XCTAssertTrue(blocking.contains("LongPressGesture(minimumDuration: HoldPurpose.emergency.seconds)"))
        XCTAssertTrue(blocking.contains(".alert(\"Unlock blocked apps?\""))
        let li = try src("WakeLock/D2/DesignSystem/LIHoldToConfirm.swift")
        XCTAssertTrue(li.contains(".alert(purpose.confirmationTitle, isPresented: $confirmAccessible)"))
        XCTAssertEqual(HoldPurpose.endMorning.seconds, 5, "I'M UP is not an emergency: 5 s")
    }

    func testPausedResult() {
        let s = AlarmPausedResolver.resolve(next: at(4, 0, day: 9), now: at(4, 3), calendar: cal, style: .twelveHour)
        XCTAssertEqual(s.headline, "All WakeLock alarms are paused.")
        XCTAssertEqual(s.body, "Tomorrow, Wed 4:00 AM, will not ring until you resume.")
        XCTAssertEqual(s.resumeTitle, "Resume arming")
        XCTAssertEqual(AlarmPausedResolver.resolve(next: nil, now: at(4, 3), calendar: cal, style: .twelveHour).body,
                       "No WakeLock alarm will ring until you resume.")
    }

    func testWakeStoppedResult() {
        let s = AlarmWakeStoppedResolver.resolve(next: AlarmNext(start: at(4, 0, day: 9), armed: true), wasTest: false,
                                                 now: at(4, 3), calendar: cal, style: .twelveHour)
        XCTAssertEqual(s.body, "Tomorrow, Wed 4:00 AM, stays armed. Other commitments keep running.")
        let unarmed = AlarmWakeStoppedResolver.resolve(next: AlarmNext(start: at(4, 0, day: 9), armed: false), wasTest: true,
                                                       now: at(4, 3), calendar: cal, style: .twelveHour)
        XCTAssertFalse(unarmed.body.contains("stays armed"))
        XCTAssertEqual(unarmed.recordLine, "Test alarms are never recorded.")
    }

    // MARK: Wrist test

    func testWristStatusNeverSaysVerified() {
        let confirmed = WristDeliveryStatus.confirmed(at: at(4, 0), until: at(4, 0, day: 7 + 31))
        let lines = [WristTestCopy.status(.never, calendar: cal), WristTestCopy.status(confirmed, calendar: cal),
                     WristTestCopy.status(.stale(.expired, confirmedAt: at(4, 0)), calendar: cal),
                     WristTestCopy.status(.stale(.systemUpdated, confirmedAt: at(4, 0)), calendar: cal)]
        for l in lines { XCTAssertFalse(l.lowercased().contains("verified"), l) }
        XCTAssertTrue(lines[1].hasPrefix("Confirmed by you"))
        XCTAssertTrue(WristTestCopy.honesty.contains("confirmed by you, not verified"))
    }

    /// Owner decision 5 Dec 2026: "It didn't reach my Watch" clears the earlier confirmation; the
    /// notice says what changes, and sound is mentioned only with a consent given earlier.
    func testDidNotReachClearsConfirmationAndExplainsTheChange() {
        let cleared = WristTestCopy.didNotNotice(clearedConfirmation: true, consent: .granted)
        XCTAssertEqual(cleared.text, "Your Watch confirmation is cleared. Because you allowed a sound backup, your alarms will now play sound after 5 minutes if you haven't held I'M UP.")
        for consent in [AudibleFallbackConsentState.notAsked, .declined] {
            let n = WristTestCopy.didNotNotice(clearedConfirmation: true, consent: consent)
            XCTAssertTrue(n.text.hasPrefix("Your Watch confirmation is cleared."))
            XCTAssertTrue(n.text.contains("stay silent"), "\(consent)")
            XCTAssertTrue(n.text.contains("test again"))
            XCTAssertFalse(n.text.contains("play sound"))
            XCTAssertEqual(WristTestCopy.didNotNotice(clearedConfirmation: false, consent: consent).text, WristTestCopy.didNotResult)
        }
        XCTAssertTrue(WristTestCopy.didNotNotice(clearedConfirmation: false, consent: .granted).text.contains("play sound after 5 minutes"))

        // What the engine arms matches the copy: with consent, clearing the confirmation turns the
        // consented 5-min fallback on for a silent wake-up; without consent it stays silent.
        let settings = SequenceSettings()
        let confirmed = WristDeliveryStatus.confirmed(at: at(4, 0), until: at(4, 0, day: 30))
        let granted = AudibleFallbackConsent(decision: .granted, decidedAt: at(1, 0), source: .onboarding)
        let declined = AudibleFallbackConsent(decision: .declined, decidedAt: at(1, 0), source: .onboarding)
        XCTAssertFalse(AudibleFallbackRules.applies(kind: .wake, stored: .silentOnly, status: confirmed, consent: granted, settings: settings))
        XCTAssertTrue(AudibleFallbackRules.applies(kind: .wake, stored: .silentOnly, status: .never, consent: granted, settings: settings))
        XCTAssertEqual(AudibleFallbackRules.fallbackMinutes, 5)
        for c in [nil, declined] {
            XCTAssertFalse(AudibleFallbackRules.applies(kind: .wake, stored: .silentOnly, status: .never, consent: c, settings: settings),
                           "never sound without a prior grant")
        }
    }

    // MARK: Sound options

    func testSoundOptionsMapToExistingAlarmMode() {
        XCTAssertEqual(AudibleFallbackPolicy.silentOnly.alarmMode, .silent)
        XCTAssertEqual(AudibleFallbackPolicy.audibleAfter(minutes: 5).alarmMode, .escalate)
        XCTAssertEqual(AudibleFallbackPolicy.audibleAlways.alarmMode, .audible)
        let s = SequenceSettings(durationMinutes: 15)
        XCTAssertEqual(AlarmSoundOptions.policy(for: .audibleAfter, current: .silentOnly, durationMinutes: 15), .audibleAfter(minutes: 5))
        XCTAssertEqual(AlarmSoundOptions.policy(for: .audibleAfter, current: .audibleAfter(minutes: 10), durationMinutes: 15), .audibleAfter(minutes: 10))
        XCTAssertEqual(AlarmSoundOptions.policy(for: .audibleAfter, current: .silentOnly, durationMinutes: 5), .audibleAfter(minutes: 2))
        XCTAssertEqual(AlarmSoundOptions.afterOptions(durationMinutes: 10, current: nil), [2, 5])
        XCTAssertEqual(AlarmSoundOptions.afterOptions(durationMinutes: 10, current: 15), [2, 5, 15])
        XCTAssertEqual(AlarmSoundOptions.title(.audibleAfter(minutes: 5)), "Audible after 5 min")
        XCTAssertTrue(AlarmSoundOptions.explanation(.audibleAfter(minutes: 15), settings: s).contains("never reach sound"))
    }

    func testMakingLouderNeedsConfirmationQuieterNever() {
        let s = SequenceSettings(durationMinutes: 15)
        XCTAssertTrue(AlarmSoundOptions.needsConfirmation(from: .silentOnly, to: .audibleAlways, settings: s))
        XCTAssertTrue(AlarmSoundOptions.needsConfirmation(from: .silentOnly, to: .audibleAfter(minutes: 5), settings: s))
        XCTAssertTrue(AlarmSoundOptions.needsConfirmation(from: .audibleAfter(minutes: 10), to: .audibleAfter(minutes: 5), settings: s))
        XCTAssertFalse(AlarmSoundOptions.needsConfirmation(from: .audibleAlways, to: .silentOnly, settings: s))
        XCTAssertFalse(AlarmSoundOptions.needsConfirmation(from: .audibleAfter(minutes: 5), to: .audibleAfter(minutes: 10), settings: s))
        XCTAssertTrue(AlarmSoundOptions.confirmationMessage(.audibleAlways).contains("Anyone nearby may hear it"))
    }

    func testSafeguardLinesFromMergedRules() {
        let s = SequenceSettings(durationMinutes: 15)
        let notAsked = AudibleFallbackRules.decide(stored: .silentOnly, status: .never, consent: nil, settings: s, audibleBundled: true)
        let withFlag = AlarmSafeguardCopy.lines(notAsked, settings: s, consentStepEnabled: true)
        XCTAssertEqual(withFlag.first?.tone, .critical)
        XCTAssertEqual(withFlag.first?.action, .runTestAlarm)
        XCTAssertTrue(withFlag.contains { $0.action == .askConsent })
        XCTAssertFalse(AlarmSafeguardCopy.lines(notAsked, settings: s, consentStepEnabled: false).contains { $0.action == .askConsent })
        let loud = AudibleFallbackRules.decide(stored: .audibleAlways, status: .never, consent: nil, settings: s, audibleBundled: true)
        XCTAssertTrue(AlarmSafeguardCopy.lines(loud, settings: s, consentStepEnabled: true).contains { $0.text.contains("Anyone nearby") })
        let granted = AudibleFallbackConsent(decision: .granted, decidedAt: at(1, 0), source: .onboarding)
        let fb = AudibleFallbackRules.decide(stored: .silentOnly, status: .never, consent: granted, settings: s, audibleBundled: true)
        XCTAssertTrue(AlarmSafeguardCopy.lines(fb, settings: s, consentStepEnabled: true).contains { $0.id == "audibleFallbackByConsent" })
        let missing = AudibleFallbackRules.decide(stored: .audibleAlways, status: .never, consent: nil, settings: s, audibleBundled: false)
        XCTAssertTrue(AlarmSafeguardCopy.lines(missing, settings: s, consentStepEnabled: true).contains { $0.action == .reinstall })
    }

    // MARK: Spacing / duration

    func testDurationRangeAndDefault() {
        XCTAssertEqual(AlarmSpacingModel.durationOptions.first, 5)
        XCTAssertEqual(AlarmSpacingModel.durationOptions.last, 90)
        XCTAssertEqual(AlarmSpacingModel.defaultDuration, 15)
    }

    func testSpacingAutoWidenExplanation() {
        let normal = AlarmSpacingModel(SequenceSettings(intervalSeconds: 5, durationMinutes: 15))
        XCTAssertEqual(normal.pulsesLine, "Every 5 s · 180 pulses.")
        XCTAssertNil(normal.widenLine)
        let long = AlarmSpacingModel(SequenceSettings(intervalSeconds: 5, durationMinutes: 90))
        XCTAssertEqual(long.widenLine, "At 1h 30m the spacing widens from 5 s to 8 s to stay within the alarm budget (720 per morning).")
        XCTAssertEqual(long.pulsesLine, "Every 8 s · 675 pulses.")
        XCTAssertTrue(long.armAheadLine.contains("keeps 1 armed"))
    }

    // MARK: Arming status

    func testArmingStatusOnlySaysArmedWhenVerified() {
        let next = at(4, 0, day: 9)
        let armed = AlarmArmingResolver.resolve(phase: .armed, next: next, checkedAt: at(14, 36), readFailed: false,
                                                now: at(14, 40), calendar: cal, style: .twelveHour)
        XCTAssertEqual(armed.chip, "Armed")
        XCTAssertEqual(armed.title, "Armed for Tomorrow · Wed 4:00 AM")
        XCTAssertEqual(armed.detail, "Read back from iOS at 2:36 PM")
        let unread = AlarmArmingResolver.resolve(phase: .armed, next: next, checkedAt: nil, readFailed: true,
                                                 now: at(14, 40), calendar: cal, style: .twelveHour)
        XCTAssertNotEqual(unread.chip, "Armed")
        for p in [AlarmArmingPhase.partial(present: 90, expected: 180), .notArmed, .paused, .needsPermission, .off, .noAlarms, .arming(done: 1, total: 2)] {
            XCTAssertNotEqual(AlarmArmingResolver.resolve(phase: p, next: next, checkedAt: nil, readFailed: false,
                                                          now: at(14, 40), calendar: cal, style: .twelveHour).chip, "Armed")
        }
    }

    // MARK: Consent copy

    func testConsentCopyIsVersionOneAndMatchesEngine() {
        XCTAssertEqual(AudibleConsentCopy.version, AudibleFallbackConsent.currentCopyVersion)
        XCTAssertEqual(AudibleConsentCopy.version, 1)
        XCTAssertEqual(AudibleConsentCopy.title, "If your Watch doesn't wake you")
        XCTAssertEqual(AudibleConsentCopy.allow, "Allow sound after 5 minutes")
        XCTAssertEqual(AudibleConsentCopy.decline, "Keep silent")
        XCTAssertTrue(AudibleConsentCopy.points.contains("The sound comes from your iPhone's speaker. Anyone in the room will hear it."))
        XCTAssertFalse(AudibleConsentCopy.points.joined().contains("may hear"), "owner edit 5 Dec 2026")
        XCTAssertEqual(AudibleConsentCopy.whoHears, "Who will hear it: anyone in the room or nearby, such as a partner, family or housemates.")
        // Unverified (device test V4 step 6): never shown.
        XCTAssertFalse(AudibleConsentCopy.points.joined().contains("Silent"))
        XCTAssertEqual(AudibleFallbackRules.fallbackMinutes, 5)
    }
}
