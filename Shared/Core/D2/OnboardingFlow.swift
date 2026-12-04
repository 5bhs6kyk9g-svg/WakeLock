// Direction 2 onboarding: the step graph, the answers, the "added up" arithmetic, the generated
// day (6a dial reveal) and exactly what setup writes to the engine. Pure and Linux-testable;
// the SwiftUI views (WakeLock/D2/Onboarding/) only draw what this returns.
//
// Figma (file UbA3K4rpzwdduaT1AcSQWE): page 05 section 51:1215 (OB-00 51:1227 … OB-B15 53:2129,
// paywalls 54:2958 …) and page 06 frames 6a 55:5018 / 6b 55:5100, as revised after the customer
// review (docs/lock-in/REVIEW.md on strategy/lock-in):
//  - no blocking promises: the distraction line depends on what is actually available;
//  - the test alarm ends with a Watch question ("Yes, I felt it" / "Run test again");
//  - "phone outside the bedroom" only after the person confirmed the test reached their Watch;
//  - the strictness explainer follows GLOSSARY "Strictness — ending early".
//
// Nothing here arms anything. `OnboardingCommit.plan` says what the app writes through the
// existing engine APIs (`upsert`, `setSleepTarget`, `setWindDown`), and when.
import Foundation

// MARK: - Paths and steps

/// OB-01 "Choose your start".
public enum OnboardingPath: String, Codable, Sendable, CaseIterable {
    /// "Just the silent alarm": wake time → permissions → test → (paywall) → armed.
    case fast
    /// "Design my day": the questions, the generated day, contract, permissions, test, readiness.
    case full
}

/// One screen of the flow. Raw values are stable (persisted while a flow is in progress).
public enum OnboardingStep: String, Codable, Sendable, CaseIterable {
    case welcome            // OB-00
    case choose             // OB-01
    case goal               // B1 Working toward
    case distraction        // B2 Biggest distraction (+ time a day)
    case wakeTime           // A1 / B3
    case sleepTarget        // B4
    case workStart          // B5 (+ Desk Lock, only with a paired Mac)
    case answers            // B6 Your answers, added up
    case distractingApps    // B7 (only when Screen Time blocking is available in this build)
    case creator            // B8 (only with UIFlags.creatorWindows)
    case strictness         // B9 (only with UIFlags.focusCommitments)
    case dayReveal          // B10 / D2 6a "Your locked-in day"
    case contract           // B11
    case permissions        // A2 / B12
    case test               // A3 / B13 (+ the Watch question)
    case audibleConsent     // DECISIONS #12 (only with UIFlags.audibleFallbackConsent, never asked before)
    case readiness          // B14 Ready to arm (full path)
    case paywall            // PW-A / PW-B / PW-M / PW-I (only when subscriptions are on)
    case done               // A4 / B15

    /// Question screens of the full path (counted on OB-01: "N short questions").
    public var isQuestion: Bool {
        switch self {
        case .goal, .distraction, .wakeTime, .sleepTarget, .workStart, .distractingApps, .creator, .strictness:
            return true
        default:
            return false
        }
    }
}

/// What this build and this person have, reduced to what the flow depends on.
public struct OnboardingFeatures: Equatable, Sendable {
    /// Subscriptions are on (`SubscriptionStore.isActive`) and the person holds none yet.
    public var paywall: Bool
    /// The one-time exit offer on paywall dismissal (separate flag `exitOffer`, default OFF:
    /// pricing deferred, DECISIONS #9).
    public var exitOffer: Bool
    /// `UIFlags.audibleFallbackConsent` and the person was never asked.
    public var audibleConsent: Bool
    /// `UIFlags.focusCommitments`.
    public var focusCommitments: Bool
    /// `UIFlags.creatorWindows`.
    public var creatorWindows: Bool
    /// Screen Time blocking can be used in this build (`BlockingManager.isProvisioned`).
    public var blockingAvailable: Bool
    /// A Mac is already paired (Desk Lock is only offered then).
    public var macPaired: Bool

    public init(paywall: Bool = false, exitOffer: Bool = false, audibleConsent: Bool = false,
                focusCommitments: Bool = false, creatorWindows: Bool = false,
                blockingAvailable: Bool = false, macPaired: Bool = false) {
        self.paywall = paywall
        self.exitOffer = exitOffer
        self.audibleConsent = audibleConsent
        self.focusCommitments = focusCommitments
        self.creatorWindows = creatorWindows
        self.blockingAvailable = blockingAvailable
        self.macPaired = macPaired
    }
}

public enum OnboardingFlow {
    /// Every step of a path, in order, with the flagged ones included only when available.
    /// Fast path: 6 screens to an armed alarm (welcome, choose, wake time, permissions, test,
    /// done) plus the paywall when subscriptions are on, plus the consent step when flagged.
    public static func steps(for path: OnboardingPath, features f: OnboardingFeatures) -> [OnboardingStep] {
        var s: [OnboardingStep] = [.welcome, .choose]
        switch path {
        case .fast:
            s += [.wakeTime, .permissions, .test]
            if f.audibleConsent { s.append(.audibleConsent) }
        case .full:
            s += [.goal, .distraction, .wakeTime, .sleepTarget, .workStart, .answers]
            if f.blockingAvailable { s.append(.distractingApps) }
            if f.creatorWindows { s.append(.creator) }
            if f.focusCommitments { s.append(.strictness) }
            s += [.dayReveal, .contract, .permissions, .test]
            if f.audibleConsent { s.append(.audibleConsent) }
            s.append(.readiness)
        }
        if f.paywall { s.append(.paywall) }
        s.append(.done)
        return s
    }

    /// The step after `step` (nil at the end). Welcome and choose are shared: before a path is
    /// chosen, `path` only decides what follows `.choose`.
    public static func next(after step: OnboardingStep, path: OnboardingPath, features: OnboardingFeatures) -> OnboardingStep? {
        let s = steps(for: path, features: features)
        guard let i = s.firstIndex(of: step), i + 1 < s.count else { return nil }
        return s[i + 1]
    }

    /// The step before `step` (nil on welcome). Back never returns to the paywall or the test
    /// from a later screen: those are one-way (a purchase or a test can't be "undone").
    public static func previous(before step: OnboardingStep, path: OnboardingPath, features: OnboardingFeatures) -> OnboardingStep? {
        let s = steps(for: path, features: features)
        guard let i = s.firstIndex(of: step), i > 0 else { return nil }
        if step == .done || step == .paywall { return nil }
        return s[i - 1]
    }

    /// Number of question screens on the full path ("Eight short questions" when all flags are on).
    public static func questionCount(features: OnboardingFeatures) -> Int {
        steps(for: .full, features: features).filter(\.isQuestion).count
    }

    /// Progress shown in the top bar ("1 of 4"): counts the screens between OB-01 and the end,
    /// excluding the final one. Nil on welcome, choose and done (no counter there).
    public static func progress(of step: OnboardingStep, path: OnboardingPath,
                                features: OnboardingFeatures) -> (index: Int, total: Int)? {
        let counted = steps(for: path, features: features).filter { $0 != .welcome && $0 != .choose && $0 != .done }
        guard let i = counted.firstIndex(of: step) else { return nil }
        return (i + 1, counted.count)
    }
}

// MARK: - Answers

public struct OnboardingAnswers: Equatable, Codable, Sendable {
    /// B1 "What are you working toward?"
    public enum Goal: String, Codable, Sendable, CaseIterable {
        case ownThing, bestWork, study, training, other

        public var title: String {
            switch self {
            case .ownThing: return "Building something of my own"
            case .bestWork: return "My best work"
            case .study: return "Study"
            case .training: return "Training"
            case .other: return "Something else"
            }
        }

        /// The clause used in the contract ("…so I can do my best work").
        public var contractClause: String {
            switch self {
            case .ownThing: return "build something of my own"
            case .bestWork: return "do my best work"
            case .study: return "study"
            case .training: return "train"
            case .other: return "do what matters to me"
            }
        }
    }

    /// B2 "What takes the most time you'd rather spend elsewhere?"
    public enum Distraction: String, Codable, Sendable, CaseIterable {
        case social, video, news, games, messages, other

        public var title: String {
            switch self {
            case .social: return "Social media"
            case .video: return "Video"
            case .news: return "News"
            case .games: return "Games"
            case .messages: return "Messages"
            case .other: return "Something else"
            }
        }
    }

    /// B2 time options, minutes a day.
    public static let distractionMinuteOptions = [30, 60, 90, 120, 180]

    public var goal: Goal
    public var distraction: Distraction
    public var distractionMinutesPerDay: Int
    /// A1 / B3. Minutes since midnight.
    public var wakeMinute: Int
    /// Repeat days; empty = once.
    public var wakeDays: Set<Weekday>
    /// B4 target sleep (SleepTarget: 6–10 h in 15-min steps).
    public var sleepTargetMinutes: Int
    /// B5 when work begins (minutes since midnight).
    public var workStartMinute: Int
    /// B5 Desk Lock at work start (only offered with a paired Mac).
    public var deskLock: Bool
    /// B7 pause chosen apps at bedtime (existing v1.2 bedtime blocking).
    public var bedtimeBlocking: Bool
    /// B8 a Creator window (UIFlags.creatorWindows only; nothing is created while it is OFF).
    public var creatorWindow: Bool
    /// B9 default strictness (UIFlags.focusCommitments only).
    public var strictness: Strictness
    /// Wind-down reminders before bedtime (existing v1.2 reminders, needs notifications).
    public var windDownReminders: Bool

    public init(goal: Goal = .bestWork, distraction: Distraction = .social, distractionMinutesPerDay: Int = 120,
                wakeMinute: Int = 6 * 60 + 30, wakeDays: Set<Weekday> = Weekday.weekdays,
                sleepTargetMinutes: Int = SleepTarget.defaultMinutes, workStartMinute: Int = 9 * 60,
                deskLock: Bool = false, bedtimeBlocking: Bool = false, creatorWindow: Bool = false,
                strictness: Strictness = .committed, windDownReminders: Bool = true) {
        self.goal = goal
        self.distraction = distraction
        self.distractionMinutesPerDay = distractionMinutesPerDay
        self.wakeMinute = DayDialModel.normalized(wakeMinute)
        self.wakeDays = wakeDays
        self.sleepTargetMinutes = SleepTarget(minutes: sleepTargetMinutes).minutes
        self.workStartMinute = DayDialModel.normalized(workStartMinute)
        self.deskLock = deskLock
        self.bedtimeBlocking = bedtimeBlocking
        self.creatorWindow = creatorWindow
        self.strictness = strictness
        self.windDownReminders = windDownReminders
    }

    /// Bedtime the night before = wake − target sleep (SleepPlan's recommended mode).
    public var bedtimeMinute: Int { DayDialModel.normalized(wakeMinute - sleepTargetMinutes) }
}

// MARK: - B6 "Your answers, added up" (arithmetic on the person's own answers only)

public struct DistractionTally: Equatable, Sendable {
    public var perDayMinutes: Int
    /// Days a week it counts for: the wake days (5 for weekdays); 7 for a one-off alarm.
    public var daysPerWeek: Int
    public var perWeekMinutes: Int
    public var perYearMinutes: Int

    public init(answers a: OnboardingAnswers) {
        perDayMinutes = max(a.distractionMinutesPerDay, 0)
        daysPerWeek = a.wakeDays.isEmpty ? 7 : a.wakeDays.count
        perWeekMinutes = perDayMinutes * daysPerWeek
        perYearMinutes = perWeekMinutes * 52
    }

    /// "2h × 5 = 10h a week" (the working shown, no population statistics).
    public var weekLine: String {
        "\(D2Format.duration(minutes: perDayMinutes)) × \(daysPerWeek) = \(D2Format.duration(minutes: perWeekMinutes)) a week"
    }

    /// "520h a year".
    public var yearLine: String { "\(D2Format.duration(minutes: perYearMinutes)) a year" }

    /// Honesty footnote (designer B6, reviewer-approved wording).
    public static let footnote = "Your own estimate, added up. Not a forecast, and not time worked."
}

// MARK: - Copy that depends on what is available (REVIEW #2, APPLICATION §2.3)

/// What WakeLock can do about distractions in this build, so copy never promises blocking that
/// is not there (Guideline 4.10; REVIEW blocker #2).
public enum DistractionAvailability: Equatable, Sendable {
    /// Screen Time blocking is usable in this build (Family Controls capability present).
    case blocking(focusBlocks: Bool)
    /// No blocking yet; focus commitments (reminders) exist.
    case focusRemindersOnly
    /// Neither yet.
    case notYet

    public static func resolve(blockingAvailable: Bool, focusCommitments: Bool) -> DistractionAvailability {
        if blockingAvailable { return .blocking(focusBlocks: focusCommitments) }
        return focusCommitments ? .focusRemindersOnly : .notYet
    }

    /// True when something works today (no "when Apple approves" caveat).
    public var availableNow: Bool {
        switch self {
        case .blocking, .focusRemindersOnly: return true
        case .notYet: return false
        }
    }
}

public enum OnboardingCopy {
    /// OB-00 third line. The owner's revised line is used when focus reminders exist.
    public static func welcomeDistractionLine(_ a: DistractionAvailability) -> String {
        switch a {
        case .blocking(let focus):
            return focus ? "Reduce distractions: apps you choose stay paused during focus blocks and at bedtime."
                         : "Reduce distractions: apps you choose stay paused at bedtime."
        case .focusRemindersOnly:
            return "Reduce distractions: focus reminders now, blocking when Apple approves."
        case .notYet:
            return "Reduce distractions: blocking when Apple approves."
        }
    }

    /// Paywall value row for distractions (title, detail).
    public static func paywallDistractionRow(_ a: DistractionAvailability) -> (title: String, detail: String) {
        switch a {
        case .blocking(let focus):
            return ("Reduce distractions",
                    focus ? "Your commitments can pause the apps you choose. Uses Apple's Screen Time."
                          : "Bedtime can pause the apps you choose. Uses Apple's Screen Time.")
        case .focusRemindersOnly:
            return ("Reduce distractions", "Focus reminders now, blocking when Apple approves.")
        case .notYet:
            return ("Reduce distractions", "Blocking when Apple approves.")
        }
    }

    /// OB-01 "Design my day" detail, with the real question count.
    public static func designMyDayDetail(questionCount n: Int) -> String {
        "Wake, sleep, work and distractions. \(numberWord(n)) short questions, then a day you can edit."
    }

    static func numberWord(_ n: Int) -> String {
        let words = ["Zero", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]
        return n >= 0 && n < words.count ? words[n] : "\(n)"
    }

    /// GLOSSARY "Alarm copy" with the person's own numbers.
    public static func alarmLine(wakeMinute: Int, durationMinutes: Int, intervalSeconds: Int,
                                 style: D2Format.ClockStyle) -> String {
        let until = D2Format.time(minuteOfDay: wakeMinute + durationMinutes, style: style, meridiem: false)
        return "Pulses every \(intervalSeconds) s for up to \(durationMinutes) min (until \(until)). "
            + "If you don't hold I'M UP, the morning is recorded as missed."
    }

    /// GUIDANCE: the Watch Stop explainer (in-app, onboarding; not a live status).
    public static let watchStopExplainer = "Stop on your Watch silences one pulse. The alarm continues until you hold I'M UP."

    /// The Watch question after a test (REVIEW blocker #1).
    public static let wristQuestion = "Did you feel it on your wrist?"
    public static let wristYes = "Yes, I felt it"
    public static let wristRunAgain = "Run test again"
    public static let wristNotNow = "I didn't, or I have no Watch"

    /// Where the iPhone goes at night. Only with a confirmed wrist test does setup suggest the
    /// phone outside the bedroom (REVIEW #1; GLOSSARY "Lights out & the silent alarm").
    public static func placementLine(wristConfirmed: Bool) -> String {
        wristConfirmed
            ? "With your Watch on, charge your iPhone outside the bedroom. Walking to it is what gets you up."
            : TodayResolver.lightsOutUnconfirmedLine
    }

    /// GLOSSARY "Strictness — ending early" (one rule everywhere), for B9.
    public static func strictnessRule(_ s: Strictness) -> String {
        switch s {
        case .flexible: return "End any time: tap End, then confirm."
        case .committed: return "To end early, choose a reason, then hold 3 s."
        case .lockedIn: return "No early end. Emergency only."
        }
    }

    public static let strictnessEmergency = "Emergency works at every level: tap it, read what it stops, hold 3 s. It's recorded as an override."
    public static let strictnessHonesty = "Nothing here is unbreakable."

    /// What skipping setup leaves (stated before the exit).
    public static let skipConsequence = "No alarm is armed until you set one. You can run setup again from Settings."
}

// MARK: - The generated day (B10 / 6a)

public enum OnboardingDay {
    /// The day as the person will live it, built ONLY from what setup actually creates: sleep
    /// (bedtime → wake), wind down (if reminders are on), the wake alarm and Desk Lock (paired Mac
    /// only). Nothing is invented (no Gym, no Work block, no Focus while it is flagged off).
    /// `nowMinute` places the now hand.
    public static func items(answers a: OnboardingAnswers, path: OnboardingPath, features f: OnboardingFeatures,
                             alarmDurationMinutes: Int) -> [DialItem] {
        var out: [DialItem] = []
        if path == .full {
            out.append(DialItem(id: "ob.sleep", title: "Sleep opportunity", kind: .sleep,
                                startMinute: a.bedtimeMinute, durationMinutes: a.sleepTargetMinutes))
            if a.windDownReminders {
                out.append(DialItem(id: "ob.windDown", title: "Wind down", kind: .windDown,
                                    startMinute: DayDialModel.normalized(a.bedtimeMinute - 30), durationMinutes: 30))
            }
        }
        out.append(DialItem(id: "ob.wake", title: "Wake", kind: .wake,
                            startMinute: a.wakeMinute, durationMinutes: max(alarmDurationMinutes, 1)))
        if path == .full && a.deskLock && f.macPaired {
            out.append(DialItem(id: "ob.desk", title: "Desk Lock", kind: .desk,
                                startMinute: a.workStartMinute, durationMinutes: 15))
        }
        return out.sorted { order($0) < order($1) }
    }

    /// Chronological from the wake time (the morning reads first in the list fallback).
    private static func order(_ i: DialItem) -> Int {
        DayDialModel.normalized(i.startMinute - 4 * 60)
    }

    /// One row per item for the list form (large text / VoiceOver) and the editable rows under
    /// the dial: "6:30 AM", "Wake", "Pulses for up to 15 min".
    public struct Row: Equatable, Sendable, Identifiable {
        public var id: String
        public var time: String
        public var title: String
        public var detail: String
        /// The step that edits it ("Adjust" jumps back there).
        public var editStep: OnboardingStep?
        public var accessibilityLabel: String { "\(time), \(title). \(detail)" }
    }

    public static func rows(items: [DialItem], style: D2Format.ClockStyle) -> [Row] {
        items.map { i in
            let start = D2Format.time(minuteOfDay: i.startMinute, style: style)
            let end = D2Format.time(minuteOfDay: i.endMinute, style: style)
            switch i.kind {
            case .sleep:
                return Row(id: i.id, time: "\(start)–\(end)", title: "Sleep opportunity",
                           detail: "\(D2Format.duration(minutes: i.durationMinutes)) in bed, from your target",
                           editStep: .sleepTarget)
            case .windDown:
                return Row(id: i.id, time: start, title: "Wind down",
                           detail: "A quiet reminder 30 min before bedtime", editStep: .sleepTarget)
            case .wake:
                return Row(id: i.id, time: start, title: "Wake",
                           detail: "Pulses for up to \(i.durationMinutes) min, until you hold I'M UP", editStep: .wakeTime)
            case .desk:
                return Row(id: i.id, time: start, title: "Desk Lock",
                           detail: "Ends with the code on your Mac", editStep: .workStart)
            default:
                return Row(id: i.id, time: start, title: i.title, detail: "", editStep: nil)
            }
        }
    }

    /// The centre readout of the 6a dial: "8h in bed · up at 6:30 AM" (full) or the wake time.
    public static func centreLine(answers a: OnboardingAnswers, path: OnboardingPath, style: D2Format.ClockStyle) -> String {
        let wake = D2Format.time(minuteOfDay: a.wakeMinute, style: style)
        guard path == .full else { return "Up at \(wake)" }
        return "\(D2Format.duration(minutes: a.sleepTargetMinutes)) in bed\(D2Format.separator)up at \(wake)"
    }
}

// MARK: - What setup writes, and when

/// The writes setup makes through the existing engine APIs. Pure description; the app applies it
/// (`D2OnboardingCommitter`). Nothing here bypasses `engine.upsert`'s validation.
public struct OnboardingCommitPlan: Equatable, Sendable {
    public struct Alarm: Equatable, Sendable {
        public enum Kind: Equatable, Sendable { case wake, desk }
        public var kind: Kind
        public var hour: Int
        public var minute: Int
        /// Empty = once.
        public var days: Set<Weekday>
        public var label: String
        /// False when the paywall was closed: the choice is kept but NOT armed.
        public var isEnabled: Bool
    }

    public var wake: Alarm
    public var desk: Alarm?
    /// Full path: `engine.setSleepTarget(minutes:)` (bedtime then follows wake − target).
    public var sleepTargetMinutes: Int?
    /// Full path: turn wind-down reminders on (`engine.setWindDown`) — never turns them off.
    public var enableWindDown: Bool
    /// Full path, blocking available: turn bedtime blocking on (needs Screen Time approval and a
    /// selection; `BlockingManager.setEnabled`).
    public var enableBedtimeBlocking: Bool
}

public enum OnboardingCommit {
    /// When setup saves the person's alarm.
    public enum Timing: Equatable, Sendable {
        /// Fast path without a paywall: right after the wake time (as v1.2 did), so arming runs
        /// while the person does the test.
        case afterWakeTime
        /// Full path without a paywall: when the person locks in the generated day (6a).
        case afterDayReveal
        /// With a paywall: only after it (purchase → armed; closed → saved, not armed).
        case afterPaywall
    }

    public static func timing(path: OnboardingPath, paywall: Bool) -> Timing {
        if paywall { return .afterPaywall }
        return path == .fast ? .afterWakeTime : .afterDayReveal
    }

    /// The writes for these answers. `armed` is false only when the paywall was closed without a
    /// subscription (the alarm is saved, switched off, and says so).
    public static func plan(path: OnboardingPath, answers a: OnboardingAnswers, features f: OnboardingFeatures,
                            armed: Bool) -> OnboardingCommitPlan {
        let wake = OnboardingCommitPlan.Alarm(kind: .wake, hour: a.wakeMinute / 60, minute: a.wakeMinute % 60,
                                              days: a.wakeDays, label: "", isEnabled: armed)
        guard path == .full else {
            return OnboardingCommitPlan(wake: wake, desk: nil, sleepTargetMinutes: nil, enableWindDown: false,
                                        enableBedtimeBlocking: false)
        }
        let desk: OnboardingCommitPlan.Alarm? = (a.deskLock && f.macPaired)
            ? OnboardingCommitPlan.Alarm(kind: .desk, hour: a.workStartMinute / 60, minute: a.workStartMinute % 60,
                                         days: a.wakeDays.isEmpty ? Weekday.weekdays : a.wakeDays,
                                         label: "Desk Lock", isEnabled: armed)
            : nil
        return OnboardingCommitPlan(wake: wake, desk: desk, sleepTargetMinutes: a.sleepTargetMinutes,
                                    enableWindDown: a.windDownReminders,
                                    enableBedtimeBlocking: a.bedtimeBlocking && f.blockingAvailable)
    }
}

// MARK: - Test alarm phase (A3 / B13)

/// Where the onboarding test stands. The Watch question shows once the test has run.
public enum OnboardingTestPhase: Equatable, Sendable {
    case idle
    /// `runQuickTest` armed it; pulses start about 15 s later.
    case running
    /// The test is over (ended with I'M UP, or on its own). Ask the Watch question.
    case ended(byHold: Bool)
    /// `runQuickTest` returned without arming (permission or sound missing).
    case failed
    /// The person answered "Yes, I felt it".
    case confirmed

    public var asksWristQuestion: Bool { if case .ended = self { return true }; return false }

    /// The flow may continue (a test is never required: "Skip test" is always offered).
    public var isSettled: Bool {
        switch self {
        case .ended, .confirmed: return true
        case .idle, .running, .failed: return false
        }
    }
}
