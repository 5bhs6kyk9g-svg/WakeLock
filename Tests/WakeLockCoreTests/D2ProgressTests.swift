import XCTest
@testable import WakeLockCore

/// Direction 2 Progress (5a/5b/5c) and the Evening review (D1 P5). Built only from
/// AttendanceRecord + the unchanged Adherence streak rules. Canonical week: Wed 2 – Tue 8 Dec 2026.
final class D2ProgressTests: XCTestCase {
    private var cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Australia/Sydney")!
        c.locale = Locale(identifier: "en_US_POSIX")
        c.firstWeekday = 2
        return c
    }()

    private func at(_ day: Int, _ h: Int, _ m: Int, month: Int = 12) -> Date {
        cal.date(from: DateComponents(year: 2026, month: month, day: day, hour: h, minute: m))!
    }

    private func wake(_ day: Int, _ outcome: AttendanceRecord.Outcome, upAfter: Int = 1, month: Int = 12) -> AttendanceRecord {
        AttendanceRecord(sessionKey: "w-\(month)-\(day)", label: "Wake", scheduledStart: at(day, 4, 0, month: month),
                         endedAt: outcome == .missed ? nil : at(day, 4, upAfter, month: month), outcome: outcome,
                         method: outcome == .atDesk ? .iphone : nil, category: .wake)
    }

    private func desk(_ day: Int, _ outcome: AttendanceRecord.Outcome, method: AttendanceRecord.Method? = .code) -> AttendanceRecord {
        AttendanceRecord(sessionKey: "d-\(day)", label: "Desk Lock", scheduledStart: at(day, 4, 10),
                         endedAt: outcome == .missed ? nil : at(day, 4, 8), outcome: outcome,
                         method: outcome == .atDesk ? method : nil, category: .work)
    }

    private func bed(_ day: Int, _ outcome: AttendanceRecord.Outcome, method: AttendanceRecord.Method? = .health,
                     h: Int = 19, m: Int = 30) -> AttendanceRecord {
        AttendanceRecord(sessionKey: "b-\(day)-\(h)", label: "Bedtime", scheduledStart: at(day, h, m),
                         endedAt: outcome == .unverified ? nil : at(day, h, m + 5), outcome: outcome,
                         method: outcome == .unverified ? nil : method, category: .bedtime)
    }

    private var sample: [AttendanceRecord] {
        [wake(2, .atDesk), desk(2, .atDesk), bed(2, .atDesk),
         wake(3, .atDesk), desk(3, .override), bed(3, .unverified),
         wake(4, .atDesk), desk(4, .atDesk, method: .lan), bed(4, .missed),
         wake(5, .missed),
         // Sun 6: nothing recorded
         wake(7, .atDesk), desk(7, .atDesk), bed(7, .atDesk, method: .checkIn),
         wake(8, .atDesk, upAfter: 3), desk(8, .atDesk)]
    }

    private var now: Date { at(8, 14, 30) }

    // MARK: Evidence

    func testEvidenceAndStyleFollowTheTaxonomy() {
        XCTAssertEqual(ProgressModel.evidence(of: wake(2, .atDesk)), .observed)
        XCTAssertEqual(ProgressModel.style(of: wake(2, .atDesk)), .kept)
        XCTAssertEqual(ProgressModel.style(of: wake(5, .missed)), .missed)
        XCTAssertEqual(ProgressModel.style(of: desk(3, .override)), .emergency)
        XCTAssertEqual(ProgressModel.evidence(of: bed(2, .atDesk)), .observed, "Health is observed")
        XCTAssertEqual(ProgressModel.evidence(of: bed(7, .atDesk, method: .checkIn)), .userConfirmed, "legacy check-in")
        XCTAssertEqual(ProgressModel.style(of: bed(7, .atDesk, method: .checkIn)), .confirmed)
        XCTAssertEqual(ProgressModel.style(of: bed(3, .unverified)), .notVerified)
        XCTAssertEqual(ProgressModel.evidence(of: bed(3, .unverified)), .notVerified)
    }

    // MARK: Week

    func testWeekDaysCountsAndLabels() {
        let w = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour,
                                   context: ProgressContext(hasWakeSchedules: true))
        XCTAssertEqual(w.days.map(\.shortTitle), ["Wed 2", "Thu 3", "Fri 4", "Sat 5", "Sun 6", "Mon 7", "Tue 8"])
        XCTAssertEqual(w.days.map(\.countLabel),
                       ["3 of 3 kept", "1 of 2 kept", "2 of 3 kept", "0 of 1 kept", "Nothing recorded", "3 of 3 kept", "2 of 2 so far"])
        XCTAssertEqual(w.days[1].secondaryLabel, "+1 not verified")
        XCTAssertTrue(w.days[6].isToday)
        XCTAssertEqual(w.rangeLabel, "Last 7 days · 2–8 Dec")
        XCTAssertFalse(w.isEmpty)
    }

    func testWeekNumbersAddUp() {
        let w = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour, context: ProgressContext())
        // Days sum to the total.
        XCTAssertEqual(w.days.reduce(0) { $0 + $1.kept }, w.kept)
        XCTAssertEqual(w.days.reduce(0) { $0 + $1.resolved }, w.resolved)
        XCTAssertEqual(w.kept, 11)
        XCTAssertEqual(w.resolved, 14)
        XCTAssertEqual(w.notVerified, 1)
        // Per-type rows sum to the total.
        let byID = Dictionary(uniqueKeysWithValues: w.rows.map { ($0.id, $0) })
        XCTAssertEqual(byID["wake"]?.value, "5 / 6")
        XCTAssertEqual(byID["bedtime"]?.value, "2 / 3")
        XCTAssertEqual(byID["desk"]?.value, "4 / 5")
        XCTAssertEqual(5 + 2 + 4, w.kept)
        XCTAssertEqual(6 + 3 + 5, w.resolved)
        XCTAssertEqual(byID["adherence"]?.value, "79%")
        XCTAssertEqual(byID["adherence"]?.detail, "11 of 14 kept · not verified left out")
        XCTAssertEqual(byID["emergency"]?.value, "1")
        XCTAssertEqual(byID["wake"]?.detail, "observed · I'M UP hold")
        XCTAssertEqual(byID["desk"]?.detail, "confirmed on Mac")
        XCTAssertEqual(byID["bedtime"]?.detail, "observed · Apple Health · 1 confirmed by you · 1 not verified")
        // Per-day category counts agree with the rows.
        XCTAssertEqual(w.days.reduce(0) { $0 + $1.keptCount(.wake) }, 5)
        XCTAssertEqual(w.days.reduce(0) { $0 + $1.resolvedCount(.work) }, 5)
        XCTAssertEqual(w.footer, "11 of 14 kept this week.")
    }

    func testNoTimeWorkedAndFocusOnlyBehindTheFlag() {
        let off = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour,
                                     context: ProgressContext(focusEnabled: false, protectedFocusMinutes: 880))
        XCTAssertNil(off.rows.first { $0.id == "protectedFocus" })
        let on = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour,
                                    context: ProgressContext(focusEnabled: true, protectedFocusMinutes: 880))
        let row = on.rows.first { $0.id == "protectedFocus" }
        XCTAssertEqual(row?.value, "14h 40m")
        XCTAssertEqual(row?.detail, "scheduled time, not work")
        XCTAssertEqual(row?.evidence, .scheduled)
        let noData = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour,
                                        context: ProgressContext(focusEnabled: true, protectedFocusMinutes: nil))
        XCTAssertNil(noData.rows.first { $0.id == "protectedFocus" }, "no source, no row")
        let text = (on.rows.map { $0.title + $0.detail + $0.accessibilityLabel } + [on.footer]).joined().lowercased()
        XCTAssertFalse(text.contains("worked"))
        XCTAssertFalse(text.contains("failed"))
        XCTAssertFalse(text.contains("slept"))
        XCTAssertFalse(text.contains("!"))
    }

    func testFooterNamesTheNextCommitment() {
        let w = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour,
                                   context: ProgressContext(nextCommitment: at(9, 4, 0)))
        XCTAssertEqual(w.footer, "11 of 14 kept this week. Next: 4:00 AM.")
        let far = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour,
                                     context: ProgressContext(nextCommitment: at(11, 4, 0)))
        XCTAssertEqual(far.footer, "11 of 14 kept this week. Next: Fri 4:00 AM.")
    }

    func testMarksPositionsAndSpans() {
        let w = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour, context: ProgressContext())
        let tue = w.days[6]
        let wakeMark = tue.marks.first { $0.category == .wake }!
        XCTAssertEqual(wakeMark.startMinute, 240)
        XCTAssertEqual(wakeMark.endMinute, 240 + ProgressModel.minimumMarkMinutes, "short spans are widened")
        XCTAssertEqual(wakeMark.accessibilityLabel, "Wake 4:03 AM, kept, observed.")
        let thu = w.days[1]
        XCTAssertEqual(thu.marks.first { $0.category == .work }?.accessibilityLabel, "Desk 4:10 AM, emergency, observed.")
        XCTAssertEqual(thu.marks.first { $0.category == .bedtime }?.accessibilityLabel, "Bedtime 7:30 PM, not verified.")
        let mon = w.days[5]
        XCTAssertEqual(mon.marks.first { $0.category == .bedtime }?.style, .confirmed)
    }

    func testScheduledSleepBandsComeFromRecords() {
        let recs = [bed(2, .atDesk, h: 22, m: 30), wake(3, .atDesk)]
        let w = ProgressModel.week(records: recs, now: at(3, 12, 0), calendar: cal, style: .twelveHour, context: ProgressContext())
        let wed = w.days.first { $0.day == DayStamp(year: 2026, month: 12, day: 2) }!
        let thu = w.days.first { $0.day == DayStamp(year: 2026, month: 12, day: 3) }!
        XCTAssertEqual(wed.bands, [ProgressBand(startMinute: 22 * 60 + 30, endMinute: 1440)])
        XCTAssertEqual(thu.bands, [ProgressBand(startMinute: 0, endMinute: 240)])
        // A bedtime after midnight belongs to the evening before; its band starts at 00:10.
        let late = [bed(3, .atDesk, h: 0, m: 10), wake(3, .atDesk)]
        let w2 = ProgressModel.week(records: late, now: at(3, 12, 0), calendar: cal, style: .twelveHour, context: ProgressContext())
        XCTAssertEqual(w2.days.first { $0.day == DayStamp(year: 2026, month: 12, day: 3) }!.bands,
                       [ProgressBand(startMinute: 10, endMinute: 240)])
        XCTAssertEqual(w2.days.first { $0.day == DayStamp(year: 2026, month: 12, day: 2) }!.marks.first?.category, .bedtime)
    }

    func testExceptionsListFactsOnly() {
        let w = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour, context: ProgressContext())
        XCTAssertEqual(w.exceptions.map(\.title), ["Thu 3 · Desk 4:10 AM · emergency", "Fri 4 · Bedtime 7:30 PM · missed",
                                                   "Sat 5 · Wake 4:00 AM · missed"])
        XCTAssertEqual(w.exceptions[2].detail, "The alarm ran out with no I'M UP hold.")
    }

    func testEmptyStatesForNewUsers() {
        let w = ProgressModel.week(records: [], now: now, calendar: cal, style: .twelveHour, context: ProgressContext())
        XCTAssertTrue(w.isEmpty)
        XCTAssertEqual(w.rows, [])
        XCTAssertEqual(w.days.last?.countLabel, "Nothing yet")
        XCTAssertEqual(w.days.first?.countLabel, "Nothing recorded")
        XCTAssertEqual(w.footer, "No commitments resolved this week.")
        let planned = ProgressModel.week(records: [], now: now, calendar: cal, style: .twelveHour,
                                         context: ProgressContext(hasWakeSchedules: true, hasSleepSchedules: true))
        XCTAssertEqual(planned.rows.map(\.id), ["wake", "bedtime"])
        XCTAssertEqual(planned.rows.map(\.value), ["–", "–"])
        XCTAssertEqual(planned.rows[1].detail, "Health access is off")
        let m = ProgressModel.month(year: 2026, month: 12, records: [], now: now, calendar: cal, context: ProgressContext())
        XCTAssertTrue(m.isEmpty)
        XCTAssertFalse(m.canGoBack)
        XCTAssertFalse(m.canGoForward)
        XCTAssertTrue(m.cells.allSatisfy { $0.level == nil })
    }

    // MARK: Month

    func testMonthHeatmapLevelsAndGrid() {
        let m = ProgressModel.month(year: 2026, month: 12, records: sample, now: now, calendar: cal, context: ProgressContext())
        XCTAssertEqual(m.title, "December 2026")
        XCTAssertEqual(m.weekdayHeaders.count, 7)
        // 1 Dec 2026 is a Tuesday: one blank before it with Monday first.
        XCTAssertNil(m.cells[0].day)
        XCTAssertEqual(m.cells[1].day, DayStamp(year: 2026, month: 12, day: 1))
        func cell(_ d: Int) -> ProgressMonthCell { m.cells.first { $0.day?.day == d }! }
        XCTAssertEqual(cell(2).level, .allKept)
        XCTAssertEqual(cell(3).level, .mostKept, "1 of 2 = half")
        XCTAssertTrue(cell(3).hasException)
        XCTAssertEqual(cell(5).level, .noneKept)
        XCTAssertNil(cell(6).level)
        XCTAssertTrue(cell(8).isToday)
        XCTAssertTrue(cell(9).isFuture)
        XCTAssertNil(cell(9).level)
        XCTAssertEqual(cell(6).accessibilityLabel, "Sunday 6 December. Nothing recorded.")
        XCTAssertEqual(m.kept, 11)
        XCTAssertEqual(m.resolved, 14)
        XCTAssertEqual(m.rows.first?.value, "11 of 14")
        XCTAssertEqual(m.rows.first { $0.id == "notVerified" }?.value, "1 night")
        XCTAssertNil(m.rows.first { $0.id == "adherence" })
    }

    func testHeatLevelSteps() {
        XCTAssertNil(ProgressHeatLevel.level(kept: 0, resolved: 0))
        XCTAssertEqual(ProgressHeatLevel.level(kept: 0, resolved: 3), .noneKept)
        XCTAssertEqual(ProgressHeatLevel.level(kept: 1, resolved: 3), .fewKept)
        XCTAssertEqual(ProgressHeatLevel.level(kept: 2, resolved: 3), .mostKept)
        XCTAssertEqual(ProgressHeatLevel.level(kept: 3, resolved: 3), .allKept)
        let ops = ProgressHeatLevel.allCases.map(\.opacity)
        XCTAssertEqual(ops, ops.sorted(), "opacity steps increase")
    }

    func testStreaksReuseAdherenceUnchanged() {
        let today = DayStamp(now, calendar: cal)
        let m = ProgressModel.month(year: 2026, month: 12, records: sample, now: now, calendar: cal, context: ProgressContext())
        let wakeS = Adherence.streaks(sample, category: .wake, today: today, calendar: cal)
        let bedS = Adherence.streaks(sample, category: .bedtime, today: today, calendar: cal)
        XCTAssertEqual(m.streaks.map(\.category), [.wake, .bedtime])
        XCTAssertEqual(m.streaks[0].current, wakeS.current)
        XCTAssertEqual(m.streaks[0].longest, wakeS.longest)
        XCTAssertEqual(m.streaks[1].current, bedS.current)
        XCTAssertEqual(m.streaks[0].value, "2 mornings")
        XCTAssertEqual(m.streaks[1].value, "1 night")
        XCTAssertNil(m.streakNote)
        let reset = ProgressModel.month(year: 2026, month: 12, records: [wake(6, .atDesk), wake(7, .missed)],
                                        now: now, calendar: cal, context: ProgressContext())
        XCTAssertEqual(reset.streakNote, "Wake streak reset. The next one counts.")
    }

    func testMonthNavigationBounds() {
        let recs = sample + [wake(20, .atDesk, month: 10)]
        let dec = ProgressModel.month(year: 2026, month: 12, records: recs, now: now, calendar: cal, context: ProgressContext())
        XCTAssertTrue(dec.canGoBack)
        XCTAssertFalse(dec.canGoForward)
        let oct = ProgressModel.month(year: 2026, month: 10, records: recs, now: now, calendar: cal, context: ProgressContext())
        XCTAssertFalse(oct.canGoBack)
        XCTAssertTrue(oct.canGoForward)
        XCTAssertTrue(ProgressModel.shift(year: 2026, month: 12, by: 1) == (2027, 1))
        XCTAssertTrue(ProgressModel.shift(year: 2026, month: 1, by: -1) == (2025, 12))
    }

    func testAccessibleListIsOrderedNewestFirst() {
        let w = ProgressModel.week(records: sample, now: now, calendar: cal, style: .twelveHour, context: ProgressContext())
        let rows = ProgressModel.accessibleList(w)
        XCTAssertEqual(rows.count, 7)
        XCTAssertEqual(rows.first?.time, "Today")
        XCTAssertEqual(rows.first?.section, .now)
        XCTAssertEqual(rows.last?.time, "Wed 2")
        XCTAssertEqual(rows.first?.accessibilityLabel,
                       "Today, Tuesday 8 December. 2 of 2 so far. Wake 4:03 AM, kept, observed. Desk 4:08 AM, kept, observed.")
        XCTAssertEqual(rows.first { $0.time == "Sun 6" }?.title, "Nothing recorded")
    }

    // MARK: Evening review

    func testEveningReviewSaveNormaliseDelete() {
        var book = EveningReviewBook()
        let day = DayStamp(year: 2026, month: 12, day: 8)
        var r = EveningReview(day: day, answer: .partly, line: "  Phone outside the room\nbefore 7:30.  ", savedAt: now)
        r.toggle(.phone)
        r.toggle(.energy)
        XCTAssertEqual(r.obstacles, [.phone, .energy])
        r.toggle(.nothing)
        XCTAssertEqual(r.obstacles, [.nothing], "Nothing is exclusive")
        r.toggle(.phone)
        XCTAssertEqual(r.obstacles, [.phone])
        let saved = book.save(r)
        XCTAssertEqual(saved?.line, "Phone outside the room before 7:30.")
        XCTAssertEqual(book.entries.count, 1)
        // Saving again replaces (one per evening).
        var r2 = r; r2.answer = .yes
        book.save(r2)
        XCTAssertEqual(book.entries.count, 1)
        XCTAssertEqual(book.review(for: day)?.answer, .yes)
        // The line returns the next morning (API for Today).
        XCTAssertEqual(book.lineForMorning(of: DayStamp(year: 2026, month: 12, day: 9), calendar: cal),
                       "Phone outside the room before 7:30.")
        XCTAssertNil(book.lineForMorning(of: day, calendar: cal))
        // Long lines are capped.
        var long = r; long.day = DayStamp(year: 2026, month: 12, day: 7); long.line = String(repeating: "a", count: 500)
        XCTAssertEqual(book.save(long)?.line.count, EveningReviewBook.maxLineLength)
        XCTAssertEqual(book.entries.map(\.day.day), [8, 7], "newest first")
        // Blank saves delete.
        book.save(EveningReview(day: day, savedAt: now))
        XCTAssertNil(book.review(for: day))
        book.delete(day: DayStamp(year: 2026, month: 12, day: 7))
        XCTAssertTrue(book.entries.isEmpty)
        book.save(r); book.deleteAll()
        XCTAssertTrue(book.entries.isEmpty)
    }

    func testEveningReviewCodecIsTolerant() throws {
        var book = EveningReviewBook()
        book.save(EveningReview(day: DayStamp(year: 2026, month: 12, day: 8), answer: .notToday, obstacles: [.people],
                                line: "Earlier lights out.", savedAt: now))
        let data = try XCTUnwrap(book.encoded())
        XCTAssertEqual(EveningReviewBook.decode(data), book)
        XCTAssertEqual(EveningReviewBook.decode(nil), EveningReviewBook())
        XCTAssertEqual(EveningReviewBook.decode(Data("garbage".utf8)), EveningReviewBook())
        let future = #"[{"day":{"year":2026,"month":12,"day":8},"answer":"maybe","obstacles":["phone","weather"],"line":"x","savedAt":0}]"#
        let decoded = EveningReviewBook.decode(Data(future.utf8))
        XCTAssertNil(decoded.entries.first?.answer)
        XCTAssertEqual(decoded.entries.first?.obstacles, [.phone])
    }

    func testEveningReviewPruneAndOwnerLine() {
        XCTAssertEqual(EveningReviewBook.ownerLine, "Did your actions reflect your ambitions?")
        var book = EveningReviewBook()
        for i in 0..<(EveningReviewBook.maxEntries + 5) {
            let d = cal.date(byAdding: .day, value: -i, to: now)!
            book.save(EveningReview(day: DayStamp(d, calendar: cal), answer: .yes, savedAt: now))
        }
        XCTAssertEqual(book.entries.count, EveningReviewBook.maxEntries)
        XCTAssertEqual(book.entries.first?.day, DayStamp(now, calendar: cal), "keeps the newest")
    }

    func testEveningSummaryIsObservedOnly() {
        let day = DayStamp(year: 2026, month: 12, day: 3)
        XCTAssertEqual(EveningReviewBook.summary(records: sample, day: day, calendar: cal, style: .twelveHour),
                       "Wake 4:01 AM · Desk · emergency · Bedtime not verified")
        XCTAssertEqual(EveningReviewBook.summary(records: sample, day: DayStamp(year: 2026, month: 12, day: 7), calendar: cal, style: .twelveHour),
                       "Wake 4:01 AM · Desk 4:08 AM · Bedtime 7:35 PM · confirmed by you")
        XCTAssertEqual(EveningReviewBook.summary(records: [], day: day, calendar: cal, style: .twelveHour), "Nothing recorded today.")
    }
}
