import XCTest
@testable import WakeLockCore

/// Integrated Home (v1.2): hold-to-end state machine, bedtime countdown Live Activity decisions,
/// bedtime adherence without the "I'm in bed" check-in, wind-down notification copy.
final class HomeV12Tests: XCTestCase {
    var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        return c
    }()
    func date(_ y: Int, _ m: Int, _ d: Int, _ h: Int = 0, _ min: Int = 0, _ s: Int = 0) -> Date {
        cal.date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min, second: s))!
    }
    let t0 = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: Hold to end

    func testFiveSecondContinuousHoldCompletes() {
        var h = HoldToEnd()
        XCTAssertEqual(h.required, 5)
        XCTAssertEqual(h.press(at: t0), .started)
        XCTAssertEqual(h.tick(at: t0 + 2), .none)
        XCTAssertEqual(h.progress(at: t0 + 2), 0.4, accuracy: 0.0001)
        XCTAssertEqual(h.secondsLeft(at: t0 + 2), 3)
        XCTAssertEqual(h.tick(at: t0 + 4.99), .none)
        XCTAssertEqual(h.tick(at: t0 + 5), .completed)
        XCTAssertTrue(h.isCompleted)
        XCTAssertEqual(h.progress(at: t0 + 6), 1)
        XCTAssertEqual(h.release(at: t0 + 6), .none, "release after completion does nothing more")
    }

    func testEarlyReleaseResetsAndEndsNothing() {
        var h = HoldToEnd()
        h.press(at: t0)
        XCTAssertEqual(h.tick(at: t0 + 4), .none)
        XCTAssertEqual(h.release(at: t0 + 4.9), .cancelled)
        XCTAssertEqual(h.phase, .idle)
        XCTAssertEqual(h.progress(at: t0 + 5), 0, "progress resets")
        // A new press starts from zero: 4.9 s + 4.9 s never adds up to an end.
        h.press(at: t0 + 10)
        XCTAssertEqual(h.tick(at: t0 + 14.9), .none)
        XCTAssertEqual(h.release(at: t0 + 14.9), .cancelled)
    }

    func testSystemCancelNeverCompletesEvenAfterFiveSeconds() {
        var h = HoldToEnd()
        h.press(at: t0)
        XCTAssertEqual(h.release(at: t0 + 6, cancelled: true), .cancelled)
        XCTAssertFalse(h.isCompleted)
    }

    func testLateReleaseWithoutTickStillCompletes() {
        var h = HoldToEnd()
        h.press(at: t0)
        XCTAssertEqual(h.release(at: t0 + 5.2), .completed, "a slow timer can't swallow a full hold")
    }

    func testDisabledIgnoresPressesAndDisablingMidHoldCancels() {
        var h = HoldToEnd(isEnabled: false)
        XCTAssertEqual(h.press(at: t0), .none)
        XCTAssertEqual(h.phase, .idle)
        h.isEnabled = true
        h.press(at: t0)
        h.isEnabled = false
        XCTAssertEqual(h.tick(at: t0 + 6), .cancelled)
        XCTAssertFalse(h.isCompleted)
    }

    func testCompletedIsTerminalUntilReset() {
        var h = HoldToEnd()
        h.press(at: t0)
        h.tick(at: t0 + 5)
        XCTAssertEqual(h.press(at: t0 + 7), .none)
        h.reset()
        XCTAssertEqual(h.press(at: t0 + 8), .started)
    }

    // MARK: Bedtime countdown Live Activity

    /// Bed 20:45, wake 4:45 (Mon 7 → Tue 8 Dec 2026, Sydney).
    func plan(hasSleep: Bool = true) -> NightPlan {
        NightPlan(scheduleID: UUID(), wake: date(2026, 12, 8, 4, 45), bedtime: date(2026, 12, 7, 20, 45),
                  bedtimeClock: ClockTime(hour: 20, minute: 45), mode: .recommended, hasSleepSchedule: hasSleep,
                  targetMinutes: 480)
    }

    func input(now: Date, plan p: NightPlan? = nil, enabled: Bool = true, windDown: Bool = true, morning: Bool = false,
               existing: [BedtimeCountdown.Existing] = []) -> BedtimeCountdown.Input {
        BedtimeCountdown.Input(plan: p ?? plan(), now: now, enabled: enabled, windDownEnabled: windDown,
                               windDownOffsetMinutes: 30, morningActive: morning, existing: existing)
    }

    func testOpeningTheAppWithinFourHoursStartsTheCountdownNow() {
        let a = BedtimeCountdown.decide(input(now: date(2026, 12, 7, 19, 10)))
        guard case .startNow(let r)? = a.first, a.count == 1 else { return XCTFail("\(a)") }
        XCTAssertEqual(r.bedtime, date(2026, 12, 7, 20, 45))
        XCTAssertEqual(r.staleDate, r.bedtime)
        XCTAssertEqual(r.windDownStart, date(2026, 12, 7, 20, 15))
        XCTAssertEqual(r.countdownFrom, date(2026, 12, 7, 19, 10))
        // System 8 h cap: gone by 03:10, before the 4:45 alarm.
        XCTAssertLessThan(BedtimeCountdown.systemEndsBy(a[0], now: date(2026, 12, 7, 19, 10))!, r.wake)
    }

    func testEarlierInTheDayItIsScheduledForWindDown() {
        let a = BedtimeCountdown.decide(input(now: date(2026, 12, 7, 12)))
        guard case .schedule(let r, let at)? = a.first, a.count == 1 else { return XCTFail("\(a)") }
        XCTAssertEqual(at, date(2026, 12, 7, 20, 15))
        XCTAssertEqual(r.countdownFrom, at)
        XCTAssertLessThan(BedtimeCountdown.systemEndsBy(a[0], now: date(2026, 12, 7, 12))!, r.wake)
    }

    func testNoSchedulingWithoutWindDownOrSchedulingSupport() {
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 12), windDown: false)), [])
        var i = input(now: date(2026, 12, 7, 12))
        i.canSchedule = false
        XCTAssertEqual(BedtimeCountdown.decide(i), [])
        // Still starts when the app is opened within 4 h.
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 18), windDown: false)).count, 1)
    }

    func testExistingCountdownForTonightIsKeptAndDuplicatesOrStaleOnesEnd() {
        let tonight = BedtimeCountdown.Existing(id: "a", bedtime: date(2026, 12, 7, 20, 45), isPending: false)
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 20), existing: [tonight])), [], "idempotent")
        let dup = BedtimeCountdown.Existing(id: "b", bedtime: date(2026, 12, 7, 20, 45), isPending: true)
        let old = BedtimeCountdown.Existing(id: "c", bedtime: date(2026, 12, 7, 21, 30), isPending: false)
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 20), existing: [tonight, dup, old])),
                       [.end(id: "b"), .end(id: "c")])
        // Only a stale one (the wake time or target changed): replaced.
        let a = BedtimeCountdown.decide(input(now: date(2026, 12, 7, 20), existing: [old]))
        XCTAssertEqual(a.first, .end(id: "c"))
        guard case .startNow? = a.last, a.count == 2 else { return XCTFail("\(a)") }
    }

    func testEndsWhenAMorningRingsOnceBedtimePassesOrWhenOff() {
        let e = BedtimeCountdown.Existing(id: "a", bedtime: date(2026, 12, 7, 20, 45), isPending: false)
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 20), morning: true, existing: [e])), [.end(id: "a")],
                       "never on top of a ringing / running morning")
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 20, 45), existing: [e])), [.end(id: "a")],
                       "bedtime passed: no countdown, no shaming")
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 20), enabled: false, existing: [e])), [.end(id: "a")])
        XCTAssertEqual(BedtimeCountdown.decide(BedtimeCountdown.Input(plan: nil, now: date(2026, 12, 7, 20), enabled: true,
                                                                      windDownEnabled: true, windDownOffsetMinutes: 30,
                                                                      morningActive: false, existing: [e])),
                       [.end(id: "a")], "no alarm tomorrow")
        XCTAssertEqual(BedtimeCountdown.decide(input(now: date(2026, 12, 7, 20), plan: plan(hasSleep: false))), [],
                       "a wake-up without a sleep schedule gets no countdown")
    }

    // MARK: Bedtime adherence without check-in

    func testBedtimeWithoutHealthIsUnverifiedAndNeverBreaksTheStreak() {
        let bed = date(2026, 12, 7, 20, 45)
        XCTAssertNil(BedtimeVerifier.outcome(bedtime: bed, healthSleepStart: nil, now: bed.addingTimeInterval(3600)))
        XCTAssertEqual(BedtimeVerifier.outcome(bedtime: bed, healthSleepStart: nil, now: bed.addingTimeInterval(8 * 3600))?.0,
                       .unverified)
        let kept = BedtimeVerifier.outcome(bedtime: bed, healthSleepStart: bed.addingTimeInterval(7 * 60), now: bed.addingTimeInterval(3600))
        XCTAssertEqual(kept?.0, .atDesk); XCTAssertEqual(kept?.1, .health)
        let late = BedtimeVerifier.outcome(bedtime: bed, healthSleepStart: bed.addingTimeInterval(45 * 60), now: bed.addingTimeInterval(3600))
        XCTAssertEqual(late?.0, .missed); XCTAssertEqual(late?.1, .health)

        // Streaks: separate bedtime and wake streaks; an unverified night neither extends nor breaks.
        func rec(_ day: Int, _ cat: AdherenceCategory, _ o: AttendanceRecord.Outcome) -> AttendanceRecord {
            let start = cat == .bedtime ? date(2026, 12, day, 20, 45) : date(2026, 12, day, 4, 45)
            return AttendanceRecord(sessionKey: "\(cat)-\(day)", label: "", scheduledStart: start, endedAt: start,
                                    outcome: o, method: cat == .bedtime ? .health : .iphone, category: cat)
        }
        let records = [rec(1, .bedtime, .atDesk), rec(2, .bedtime, .unverified), rec(3, .bedtime, .atDesk),
                       rec(1, .wake, .atDesk), rec(2, .wake, .atDesk), rec(3, .wake, .missed), rec(4, .wake, .atDesk)]
        let today = DayStamp(year: 2026, month: 12, day: 4)
        XCTAssertEqual(Adherence.streaks(records, category: .bedtime, today: today, calendar: cal).current, 2)
        XCTAssertEqual(Adherence.streaks(records, category: .wake, today: today, calendar: cal).current, 1)
    }

    func testOldCheckInRecordsStillDecode() throws {
        let json = #"{"sessionKey":"bed-1","label":"Bedtime","scheduledStart":0,"outcome":"atDesk","method":"checkIn","category":"bedtime"}"#
        let r = try JSONDecoder().decode(AttendanceRecord.self, from: Data(json.utf8))
        XCTAssertEqual(r.method, .checkIn)
        XCTAssertEqual(r.outcome, .atDesk)
    }

    // MARK: Wind-down copy (no check-in)

    func testWindDownNotificationCopyHasNoCheckIn() {
        let s = WakeSchedule(hour: 4, minute: 45, days: Weekday.everyDay, bedtime: ClockTime(hour: 20, minute: 45),
                             bedtimeMode: .manual)
        let r = WindDown.reminders(for: [s], settings: WindDownSettings(enabled: true, offsets: [30], atBedtime: true),
                                   now: date(2026, 12, 7, 12), calendar: cal, days: 1)
        XCTAssertEqual(r.first?.title, "Wind down")
        XCTAssertTrue(r.first?.body.contains("8 h") ?? false)
        XCTAssertFalse(r.contains { $0.body.lowercased().contains("check in") })
        XCTAssertEqual(SleepPlan.compact(minutes: 480), "8 h")
        XCTAssertEqual(SleepPlan.compact(minutes: 465), "7 h 45")
        XCTAssertEqual(SleepPlan.compact(minutes: 425), "7 h 05")
        XCTAssertEqual(SleepPlan.compact(minutes: 45), "45 min")
    }
}
