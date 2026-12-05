// Evening review (D1 P5 "Evening review", reused by Direction 2 per the shared-screens board
// 55:4954; GUIDANCE §5.15). Pure model + codec; the app persists the encoded book locally
// (WakeLock/D2/Progress/EveningReviewStore.swift, UserDefaults on this iPhone only).
//
// Rules:
//  - Headline is the owner line, verbatim: "Did your actions reflect your ambitions?"
//  - Three prompts: Today (Yes / Partly / Not today), What got in the way (optional:
//    Nothing / Phone / People / Energy) and One line for tomorrow.
//  - Never scored. Answers are never shown back as a judgement, never counted in Progress and
//    never sent anywhere. Each review can be deleted, and all of them at once.
//  - The summary line above the prompts lists OBSERVED facts only (from the attendance records).
import Foundation

public struct EveningReview: Codable, Equatable, Sendable, Identifiable {
    public enum Answer: String, Codable, CaseIterable, Sendable {
        case yes, partly, notToday
        public var title: String {
            switch self {
            case .yes: return "Yes"
            case .partly: return "Partly"
            case .notToday: return "Not today"
            }
        }
    }

    public enum Obstacle: String, Codable, CaseIterable, Sendable {
        case nothing, phone, people, energy
        public var title: String {
            switch self {
            case .nothing: return "Nothing"
            case .phone: return "Phone"
            case .people: return "People"
            case .energy: return "Energy"
            }
        }
    }

    public var day: DayStamp
    public var answer: Answer?
    public var obstacles: [Obstacle]
    public var line: String
    public var savedAt: Date
    public var id: DayStamp { day }

    public init(day: DayStamp, answer: Answer? = nil, obstacles: [Obstacle] = [], line: String = "", savedAt: Date) {
        self.day = day; self.answer = answer; self.obstacles = obstacles; self.line = line; self.savedAt = savedAt
    }

    private enum CodingKeys: String, CodingKey { case day, answer, obstacles, line, savedAt }

    /// Tolerant decoding: an unknown answer or obstacle from a later build is dropped, not fatal.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = try c.decode(DayStamp.self, forKey: .day)
        let rawAnswer: String? = try? c.decodeIfPresent(String.self, forKey: .answer)
        answer = rawAnswer.flatMap { Answer(rawValue: $0) }
        let rawObstacles: [String]? = try? c.decodeIfPresent([String].self, forKey: .obstacles)
        obstacles = (rawObstacles ?? []).compactMap { Obstacle(rawValue: $0) }
        let rawLine: String? = try? c.decodeIfPresent(String.self, forKey: .line)
        line = rawLine ?? ""
        savedAt = (try? c.decode(Date.self, forKey: .savedAt)) ?? Date(timeIntervalSince1970: 0)
    }

    /// Nothing answered and nothing written.
    public var isBlank: Bool { answer == nil && obstacles.isEmpty && line.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Toggle an obstacle chip. "Nothing" is exclusive with the others.
    public mutating func toggle(_ o: Obstacle) {
        if obstacles.contains(o) { obstacles.removeAll { $0 == o }; return }
        if o == .nothing { obstacles = [.nothing]; return }
        obstacles.removeAll { $0 == .nothing }
        obstacles.append(o)
        obstacles.sort { EveningReview.Obstacle.allCases.firstIndex(of: $0)! < EveningReview.Obstacle.allCases.firstIndex(of: $1)! }
    }
}

public struct EveningReviewBook: Codable, Equatable, Sendable {
    /// Owner line (GUIDANCE §3, §5.15), verbatim.
    public static let ownerLine = "Did your actions reflect your ambitions?"
    public static let todayPrompt = "Today"
    public static let obstaclePrompt = "What got in the way? · Optional"
    public static let linePrompt = "One line for tomorrow"
    public static let privacyNote = "Private. Kept on this iPhone and never sent anywhere. Never scored."
    /// One line, like the prompt says.
    public static let maxLineLength = 140
    /// About four months; older reviews are dropped on save.
    public static let maxEntries = 120

    /// Newest first.
    public private(set) var entries: [EveningReview]

    public init(entries: [EveningReview] = []) {
        self.entries = entries.sorted { $0.day > $1.day }
    }

    public func review(for day: DayStamp) -> EveningReview? { entries.first { $0.day == day } }

    /// Normalises and stores a review (one per evening; saving again replaces it). A blank
    /// review removes that evening's entry. Returns the stored value.
    @discardableResult
    public mutating func save(_ review: EveningReview) -> EveningReview? {
        var r = review
        r.line = Self.normalise(r.line)
        if r.obstacles.contains(.nothing) { r.obstacles = [.nothing] }
        entries.removeAll { $0.day == r.day }
        guard !r.isBlank else { return nil }
        entries.append(r)
        entries.sort { $0.day > $1.day }
        if entries.count > Self.maxEntries { entries = Array(entries.prefix(Self.maxEntries)) }
        return r
    }

    public mutating func delete(day: DayStamp) { entries.removeAll { $0.day == day } }
    public mutating func deleteAll() { entries = [] }

    /// The line written on the evening before `day` (shown the next morning, if Today uses it).
    public func lineForMorning(of day: DayStamp, calendar: Calendar) -> String? {
        guard let d = calendar.date(from: DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)),
              let prev = calendar.date(byAdding: .day, value: -1, to: d) else { return nil }
        let line = review(for: DayStamp(prev, calendar: calendar))?.line ?? ""
        return line.isEmpty ? nil : line
    }

    /// One line, trimmed, newlines folded to spaces, capped.
    public static func normalise(_ s: String) -> String {
        let folded = s.components(separatedBy: .newlines).joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return String(folded.prefix(maxLineLength))
    }

    // MARK: Codec

    public func encoded() -> Data? { try? JSONEncoder().encode(entries) }

    /// nil / unreadable data → an empty book (never crashes on a bad value).
    public static func decode(_ data: Data?) -> EveningReviewBook {
        guard let data, let xs = try? JSONDecoder().decode([EveningReview].self, from: data) else { return EveningReviewBook() }
        return EveningReviewBook(entries: xs)
    }

    // MARK: Observed summary

    /// "Wake 4:01 AM · Desk missed · Bedtime not verified" for the records that belong to `day`
    /// (Adherence.day(of:)). Observed facts only; "Nothing recorded today." when empty.
    public static func summary(records: [AttendanceRecord], day: DayStamp, calendar: Calendar,
                               style: D2Format.ClockStyle) -> String {
        let rs = records.filter { Adherence.day(of: $0, calendar: calendar) == day }
            .sorted { ($0.scheduledStart, $0.sessionKey) < ($1.scheduledStart, $1.sessionKey) }
        guard !rs.isEmpty else { return "Nothing recorded today." }
        return rs.map { r -> String in
            let name = ProgressModel.title(r.category)
            switch r.outcome {
            case .atDesk:
                let t = D2Format.time(r.endedAt ?? r.scheduledStart, calendar: calendar, style: style)
                return r.method == .checkIn ? "\(name) \(t) · confirmed by you" : "\(name) \(t)"
            case .missed: return "\(name) missed"
            case .override: return "\(name) · emergency"
            case .unverified: return "\(name) not verified"
            case .skipped: return "\(name) skipped"
            case .rest: return "\(name) · rest day"
            }
        }.joined(separator: D2Format.separator)
    }
}
