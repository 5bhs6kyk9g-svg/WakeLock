// Direction 2 · Alarm: pure view state for the ringing takeover (Figma D2 4a 54:7395; D1 S07
// 54:5419, S08 54:5645), the screen after I'M UP (S08b 68:7094) and the wrist test (S06b 68:7031).
// No Apple UI frameworks: unit-tested in D2AlarmTests. The views only draw what this returns.
//
// Rules carried over from the EXISTING ringing Home (HomeModel's running branch, unchanged):
//  - I'M UP ends the iPhone-dismissed sequence only (`activePhoneOccurrence`); a Desk Lock session
//    ends at the Mac (its own panel and Emergency override). A Work Lock session reads "I'M HERE".
//  - A Desk Lock session ringing or due within the hour shows the Mac end panel; if it is the only
//    thing ringing (and no untracked alarm rings) there is no hold.
//  - "Armed" is only ever said for a morning iOS fully holds (RC U8).
// Copy: docs/lock-in/GLOSSARY.md (binding) and GUIDANCE.md owner lines, verbatim.
import Foundation

// MARK: - Copy

public enum AlarmCopy {
    /// Owner line for the wake moment (GUIDANCE §3), verbatim.
    public static let ownerWake = "Feet on the floor."
    public static let ownerWakeSecond = "The day has begun."
    /// Owner line for Desk Lock (GUIDANCE §3), verbatim.
    public static let ownerDesk = "You made a commitment. Take your seat."
    /// GUIDANCE §1.4: what Stop on the Watch / lock screen does.
    public static let stopLine = "Stop on your Watch silences one pulse."
    public static let missedLine = "If you don't hold I'M UP, the morning is recorded as missed."
    /// Figma 4a detail under the owner line.
    public static let wakeDetail = "Stand up. Walk to your phone. Hold I'M UP."
    /// D1 S07 caption under the hold.
    public static let holdCaption = "Hold for 5 seconds. Letting go early starts over."
    /// ARCHITECTURE A3.1 safety line, shown wherever Emergency is.
    public static let safetyLine = "Phone and emergency calls always work. You don't need this to call for help."

    /// "5 s", "10 s", "1 min".
    public static func interval(seconds: Int) -> String {
        seconds < 60 ? "\(max(seconds, 1)) s" : (seconds % 60 == 0 ? "\(seconds / 60) min" : "\(seconds) s")
    }

    /// GLOSSARY "Alarm copy", first sentence:
    /// "Pulses every 5 s for up to 15 min (until 4:15)." The end time has no AM/PM, as in GLOSSARY.
    public static func sequenceLine(intervalSeconds: Int, durationMinutes: Int, endsAt: Date?,
                                    calendar: Calendar, style: D2Format.ClockStyle) -> String {
        var s = "Pulses every \(interval(seconds: intervalSeconds)) for up to \(D2Format.duration(minutes: durationMinutes))"
        if let endsAt { s += " (until \(D2Format.time(endsAt, calendar: calendar, style: style, meridiem: false)))" }
        return s + "."
    }

    /// The full GLOSSARY alarm copy: "Pulses every 5 s for up to 15 min (until 4:15). If you
    /// don't hold I'M UP, the morning is recorded as missed."
    public static func alarmCopy(intervalSeconds: Int, durationMinutes: Int, endsAt: Date?,
                                 calendar: Calendar, style: D2Format.ClockStyle) -> String {
        sequenceLine(intervalSeconds: intervalSeconds, durationMinutes: durationMinutes, endsAt: endsAt,
                     calendar: calendar, style: style) + " " + missedLine
    }

    /// "Today 4:00 AM", "Tomorrow · Wed 4:00 AM", "Thu 10 Dec 4:00 AM".
    public static func dayTime(_ date: Date, now: Date, calendar: Calendar, style: D2Format.ClockStyle) -> String {
        let time = D2Format.time(date, calendar: calendar, style: style)
        let wd = weekdayShort(date, calendar: calendar)
        if calendar.isDate(date, inSameDayAs: now) { return "Today \(time)" }
        if let t = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: t) {
            return "Tomorrow · \(wd) \(time)"
        }
        let day = calendar.component(.day, from: date)
        return "\(wd) \(day) \(monthShort(date, calendar: calendar)) \(time)"
    }

    /// "Tomorrow, Wed 4:00 AM," style used inside sentences ("Tomorrow, Wed 4:00 AM, stays armed.").
    public static func dayTimeInSentence(_ date: Date, now: Date, calendar: Calendar, style: D2Format.ClockStyle) -> String {
        let time = D2Format.time(date, calendar: calendar, style: style)
        let wd = weekdayShort(date, calendar: calendar)
        if calendar.isDate(date, inSameDayAs: now) { return "Today, \(time)," }
        if let t = calendar.date(byAdding: .day, value: 1, to: now), calendar.isDate(date, inSameDayAs: t) {
            return "Tomorrow, \(wd) \(time),"
        }
        return "\(wd) \(calendar.component(.day, from: date)) \(monthShort(date, calendar: calendar)), \(time),"
    }

    static func weekdayShort(_ date: Date, calendar: Calendar) -> String {
        Weekday(rawValue: calendar.component(.weekday, from: date))?.shortName ?? ""
    }

    static func monthShort(_ date: Date, calendar: Calendar) -> String {
        let names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
        let m = calendar.component(.month, from: date)
        return (1...12).contains(m) ? names[m - 1] : ""
    }
}

// MARK: - Inputs shared by the alarm surfaces

/// One sequence as the alarm surfaces need it (from `ArmedOccurrence`).
public struct AlarmSequence: Equatable, Sendable {
    public var start: Date
    public var end: Date
    public var isTest: Bool
    public var kind: CommitmentKind
    public var deskLock: Bool
    public var label: String

    public init(start: Date, end: Date, isTest: Bool = false, kind: CommitmentKind = .wake, deskLock: Bool = false,
                label: String = "") {
        self.start = start; self.end = end; self.isTest = isTest; self.kind = kind; self.deskLock = deskLock; self.label = label
    }

    public init(_ occ: ArmedOccurrence) {
        self.init(start: occ.start, end: occ.end, isTest: occ.isTest, kind: occ.kind, deskLock: occ.deskLock, label: occ.label)
    }
}

/// The next alarm and whether iOS fully holds it (`health(next).isComplete`, never schedules alone).
public struct AlarmNext: Equatable, Sendable {
    public var start: Date
    public var armed: Bool
    public init(start: Date, armed: Bool) { self.start = start; self.armed = armed }

    /// "Tomorrow · Wed 4:00 AM · armed" / "… · not armed yet".
    public func line(now: Date, calendar: Calendar, style: D2Format.ClockStyle) -> String {
        AlarmCopy.dayTime(start, now: now, calendar: calendar, style: style) + D2Format.separator + (armed ? "armed" : "not armed yet")
    }
}

/// Where a running sequence is (same arithmetic as the existing `AlarmEngine.pulseInfo`).
public struct AlarmPulse: Equatable, Sendable {
    public var index: Int
    public var total: Int
    public var interval: Int
    public var nextIn: Int
    public var fraction: Double

    public init(start: Date, end: Date, intervalSeconds: Int, now: Date) {
        let interval = max(intervalSeconds, 1)
        let span = max(end.timeIntervalSince(start), 0)
        total = Int(span) / interval + 1
        let elapsed = now.timeIntervalSince(start)
        index = elapsed < 0 ? 0 : min(Int(elapsed) / interval + 1, total)
        nextIn = elapsed < 0 ? Int((-elapsed).rounded(.up)) : interval - (Int(elapsed) % interval)
        fraction = span > 0 ? min(max(elapsed / span, 0), 1) : 0
        self.interval = interval
    }
}

// MARK: - Ringing takeover

public struct AlarmRingingInputs: Equatable, Sendable {
    public var now: Date
    public var calendar: Calendar
    public var clockStyle: D2Format.ClockStyle
    /// The iPhone-dismissed sequence I'M UP would end (`activePhoneOccurrence`).
    public var phone: AlarmSequence?
    /// The active Desk Lock session (`activeDesk`).
    public var desk: AlarmSequence?
    /// Alarms with no ledger record are ringing (`untrackedRinging`): only I'M UP ends them.
    public var untrackedRinging: Bool
    /// Effective spacing (`settings.effectiveIntervalSeconds`); quick tests always use 5 s.
    public var intervalSeconds: Int
    /// Duration setting, for the GLOSSARY alarm copy.
    public var durationMinutes: Int
    /// The next alarm after the one ringing, if any.
    public var next: AlarmNext?
    /// The Desk panel shows for a session due within this window (`AlarmEngine.earlyDismissWindow`).
    public var earlyWindow: TimeInterval

    public init(now: Date, calendar: Calendar, clockStyle: D2Format.ClockStyle, phone: AlarmSequence?, desk: AlarmSequence?,
                untrackedRinging: Bool, intervalSeconds: Int, durationMinutes: Int, next: AlarmNext?, earlyWindow: TimeInterval = 3600) {
        self.now = now; self.calendar = calendar; self.clockStyle = clockStyle; self.phone = phone; self.desk = desk
        self.untrackedRinging = untrackedRinging; self.intervalSeconds = intervalSeconds; self.durationMinutes = durationMinutes
        self.next = next; self.earlyWindow = earlyWindow
    }
}

public struct AlarmRingingState: Equatable, Sendable {
    /// "WakeLock · Tue 4:00 AM", "Test alarm · 4:00 AM", "Desk Lock · Standup". Shown in caps.
    public var eyebrow: String
    /// The time now, big ("4:03").
    public var clock: String
    /// "Ringing 42 s · pulses every 5 s until 4:15".
    public var statusLine: String
    /// "Pulse 37 of 180 · every 5 s", nil when untracked alarms ring.
    public var pulseLine: String?
    public var pulse: AlarmPulse?
    public var startLabel: String?
    public var endLabel: String?
    /// "Next pulse in 3 s".
    public var nextPulseLine: String?
    public var headline: String
    public var detail: String
    /// GLOSSARY alarm copy with the Stop line (S08).
    public var sequenceCopy: String
    /// "I'M UP" or "I'M HERE"; nil when only a Desk Lock session rings (it ends at the Mac).
    public var holdWord: String?
    public var holdLabel: String? { holdWord.map { "Hold to end · \($0)" } }
    /// Show the existing Desk Lock end panel (scan / type code / Emergency override).
    public var showsDeskPanel: Bool
    /// "This session ends at your Mac. …" when there is no hold.
    public var deskNotice: String?
    /// "Tomorrow · Wed 4:00 AM · armed".
    public var nextLine: String?
    public var isTest: Bool
    /// The Last night card is allowed (a real wake-up on the iPhone, not a test or Work Lock).
    public var allowsLastNight: Bool
}

public enum AlarmRingingResolver {
    public static func resolve(_ i: AlarmRingingInputs) -> AlarmRingingState {
        let cal = i.calendar, style = i.clockStyle, now = i.now
        let active = i.phone ?? i.desk
        let interval = active?.isTest == true ? 5 : max(i.intervalSeconds, 1)
        let clock = D2Format.time(now, calendar: cal, style: style, meridiem: false)
        let isWork = i.phone?.kind == .work
        let word = isWork ? "I'M HERE" : "I'M UP"

        var s = AlarmRingingState(eyebrow: "WakeLock · Ringing", clock: clock, statusLine: "Pulses are ringing",
                                  pulseLine: nil, pulse: nil, startLabel: nil, endLabel: nil, nextPulseLine: nil,
                                  headline: AlarmCopy.ownerWake, detail: AlarmCopy.wakeDetail,
                                  sequenceCopy: AlarmCopy.stopLine + " " + AlarmCopy.alarmCopy(
                                      intervalSeconds: interval, durationMinutes: i.durationMinutes, endsAt: active?.end,
                                      calendar: cal, style: style),
                                  holdWord: word, showsDeskPanel: false, deskNotice: nil,
                                  nextLine: i.next?.line(now: now, calendar: cal, style: style),
                                  isTest: active?.isTest ?? false,
                                  allowsLastNight: i.phone != nil && i.phone?.isTest != true && !isWork)

        if let a = active {
            let p = AlarmPulse(start: a.start, end: a.end, intervalSeconds: interval, now: now)
            s.pulse = p
            let startTime = D2Format.time(a.start, calendar: cal, style: style)
            s.startLabel = startTime
            s.endLabel = D2Format.time(a.end, calendar: cal, style: style)
            s.eyebrow = a.isTest ? "Test alarm · \(startTime)" : "WakeLock · \(AlarmCopy.weekdayShort(a.start, calendar: cal)) \(startTime)"
            s.pulseLine = p.index > 0 ? "Pulse \(p.index) of \(p.total) · every \(AlarmCopy.interval(seconds: p.interval))"
                : "First pulse in \(p.nextIn) s"
            s.nextPulseLine = "Next pulse in \(p.nextIn) s"
            let secs = max(Int(now.timeIntervalSince(a.start)), 0)
            let ringing = secs < 60 ? "Ringing \(secs) s" : "Ringing \(secs / 60) min"
            s.statusLine = ringing + D2Format.separator + "pulses every \(AlarmCopy.interval(seconds: interval)) until "
                + D2Format.time(a.end, calendar: cal, style: style, meridiem: false)
            if a.isTest {
                s.headline = "Test alarm."
                s.detail = "Feel for the taps on your Watch. Hold I'M UP to end it."
                s.sequenceCopy = AlarmCopy.stopLine + " Test alarms are never recorded."
            }
            if isWork {
                s.eyebrow = a.label.isEmpty ? "Work Lock · \(startTime)" : "Work Lock · \(a.label)"
                s.headline = "Take your seat."
                s.detail = "Hold I'M HERE when you're there."
                s.sequenceCopy = AlarmCopy.stopLine + " " + AlarmCopy.sequenceLine(
                    intervalSeconds: interval, durationMinutes: i.durationMinutes, endsAt: a.end, calendar: cal, style: style)
                    + " If you don't hold I'M HERE, the session is recorded as missed."
            }
            if i.phone == nil, a.deskLock {
                s.eyebrow = a.label.isEmpty ? "Desk Lock · \(startTime)" : "Desk Lock · \(a.label)"
                s.headline = AlarmCopy.ownerDesk
                s.detail = "Get to your desk. Confirm on your Mac."
                s.statusLine = "Ringing \(secs / 60):" + String(format: "%02d", secs % 60) + " min"
                s.sequenceCopy = AlarmCopy.stopLine + " This session ends at your Mac."
            }
        }

        if let desk = i.desk, desk.start <= now.addingTimeInterval(i.earlyWindow) {
            s.showsDeskPanel = true
            if i.phone == nil && !i.untrackedRinging {
                s.deskNotice = "This session ends at your Mac. Scan or type the code shown on your Mac."
                s.holdWord = nil
            }
        }
        return s
    }
}

// MARK: - After I'M UP (S08b)

public struct AlarmAfterState: Equatable, Sendable {
    public var eyebrow: String
    public var headline: [String]
    public var summary: String
    public var nextLine: String?
    public var keptLine: String?
}

public enum AlarmAfterResolver {
    /// `endedAt` when I'M UP succeeded; `start`/`pulses`/`early` captured BEFORE the press (U9),
    /// exactly like the existing `WakeResult`.
    public static func resolve(endedAt: Date, start: Date?, pulses: Int, early: Bool, next: AlarmNext?,
                               calendar: Calendar, style: D2Format.ClockStyle) -> AlarmAfterState {
        let t = D2Format.time(endedAt, calendar: calendar, style: style)
        let summary: String
        if start == nil { summary = "Up at \(t). Ringing alarms ended." }
        else if early || pulses == 0 { summary = "Ended early at \(t), before the first pulse." }
        else { summary = "Up at \(t) after \(pulses) \(pulses == 1 ? "pulse" : "pulses")." }
        return AlarmAfterState(eyebrow: "Morning · ended \(t)",
                               headline: [AlarmCopy.ownerWake, AlarmCopy.ownerWakeSecond],
                               summary: summary,
                               nextLine: next.map { "Next alarm" + D2Format.separator + $0.line(now: endedAt, calendar: calendar, style: style) },
                               keptLine: (start != nil && !early) ? "Wake-up kept · held I'M UP at \(t)" : nil)
    }
}

// MARK: - Wrist test (S06b)

public enum WristTestCopy {
    /// The existing quick test: 12 silent pulses 5 s apart starting in 15 s (`runQuickTest()`).
    public static let pulses = 12
    public static let eyebrow = "Test alarm · about 1 minute"
    public static let title = "Feel for 12 taps on your Watch."
    public static func body(nextAlarm: Date?, calendar: Calendar, style: D2Format.ClockStyle) -> String {
        let same = nextAlarm.map { "the same pulses as \(D2Format.time($0, calendar: calendar, style: style))" } ?? "the same pulses as your alarm"
        return "WakeLock sends 12 silent pulses over about a minute, \(same). Keep your Watch on, and your phone where it will be tonight."
    }
    public static let startTitle = "Start test alarm"
    public static let startNote = "Pulses start in about 15 seconds. Hold I'M UP to end them."
    public static let question = "Did it reach your Watch?"
    public static let questionDetail = "WakeLock can't check this. Only you can."
    public static let honesty = "Your answer is saved as confirmed by you, not verified. Test again after changing your Watch, Focus or mirroring settings."
    public static let reached = "It reached my Watch"
    public static let didNot = "It didn't"
    public static let close = "Close"
    public static let reachedResult = "Saved as confirmed by you. It counts for 30 days, or until iOS updates."
    public static let didNotResult = "Your alarm is silent and relies on your Watch. Check that your Watch is on, unlocked and near your iPhone, and that it shows iPhone alerts. Then run the test again."

    /// Owner decision 5 Dec 2026 (approved): "It didn't reach my Watch" CLEARS an earlier wrist
    /// confirmation. The answer then says plainly what changes. Sound is only ever mentioned when
    /// the person granted the audible-fallback consent earlier: this never turns sound on.
    public static let clearedWithSoundBackup = "Your Watch confirmation is cleared. Because you allowed a sound backup, your alarms will now play sound after 5 minutes if you haven't held I'M UP."
    public static let clearedStaySilent = "Your Watch confirmation is cleared. Your alarms stay silent: WakeLock never adds sound without your permission. Check that your Watch is on, unlocked and near your iPhone, and that it shows iPhone alerts. Then test again."
    public static let notReachingWithSoundBackup = "Because you allowed a sound backup, your alarms play sound after 5 minutes if you haven't held I'M UP. Check that your Watch is on, unlocked and near your iPhone, and that it shows iPhone alerts. Then test again."

    /// The notice after "It didn't". `clearedConfirmation`: an earlier confirmation (current or
    /// stale) existed and was just cleared. `consent`: the audible-fallback consent at that moment.
    public static func didNotNotice(clearedConfirmation: Bool, consent: AudibleFallbackConsentState) -> (title: String, text: String) {
        let granted = consent == .granted
        switch (clearedConfirmation, granted) {
        case (true, true): return ("Watch confirmation cleared", clearedWithSoundBackup)
        case (true, false): return ("Watch confirmation cleared", clearedStaySilent)
        case (false, true): return ("Not reaching your Watch", notReachingWithSoundBackup)
        case (false, false): return ("Not reaching your Watch", didNotResult)
        }
    }

    /// One line for the current wrist status. Never "verified".
    public static func status(_ s: WristDeliveryStatus, calendar: Calendar) -> String {
        switch s {
        case .never: return "Not confirmed yet"
        case .confirmed(_, let until):
            return "Confirmed by you · until \(AlarmCopy.weekdayShort(until, calendar: calendar)) \(calendar.component(.day, from: until)) \(AlarmCopy.monthShort(until, calendar: calendar))"
        case .stale(.expired, _): return "Your last confirmation is over 30 days old · test again"
        case .stale(.systemUpdated, _): return "iOS updated since your last test · test again"
        case .stale(.clockChanged, _): return "The clock changed since your last test · test again"
        }
    }
}
