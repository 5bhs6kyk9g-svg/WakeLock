// Daily philosophy (owner decision #6, 4 Dec 2026): ON by default, subtle, one-tap disable, part
// of the product identity. Quotes come ONLY from docs/lock-in/PHILOSOPHY.md (strategy/lock-in),
// generated into PhilosophyEntries.swift by scripts/gen_d2_philosophy.py.
//
// Rules (PHILOSOPHY.md §2–§4):
//  - ORIGINAL entries are verbatim public-domain text, shown in quotation marks with
//    "Author · Work · tr. Translator".
//  - PARAPHRASE entries are our own wording: NEVER in quotation marks, attribution
//    "After Author, Work · paraphrase", no translator credit.
//  - Home shows entries of 160 characters or fewer; widgets 90 or fewer.
//  - Daily rotation is deterministic by date (same line all day), no repeat within 60 days.
//  - Never on the alarm alert, a shield, the Dynamic Island, a notification, or inline/circular
//    Lock Screen widgets. Sombre or exclamatory entries (MA-07, NI-02, NI-05) stay off calm
//    surfaces (bedtime, lights out, alarm).
import Foundation

public struct PhilosophyEntry: Equatable, Sendable, Identifiable {
    public enum Kind: String, Sendable { case original, paraphrase }

    public var id: String
    public var kind: Kind
    public var text: String
    public var attribution: String
    public var themes: [String]
    public var length: Int
    /// False for entries kept off calm surfaces (PHILOSOPHY.md §3 rules 5 and 8).
    public var calmSurfaces: Bool

    public var isParaphrase: Bool { kind == .paraphrase }

    /// The line as displayed: originals in curly quotes, paraphrases bare.
    public var displayText: String { isParaphrase ? text : "\u{201C}\(text)\u{201D}" }

    /// What VoiceOver reads.
    public var accessibilityLabel: String {
        isParaphrase ? "\(text) \(attribution)." : "Quote. \(text) \(attribution)."
    }
}

public enum PhilosophySurface: Sendable {
    /// Today / Home: ≤ 160 characters.
    case home
    /// Widgets and the Lock Screen rectangular widget: ≤ 90 characters.
    case widget

    public var maxLength: Int { self == .home ? 160 : 90 }
}

public enum PhilosophyLibrary {
    /// UserDefaults key for the one-tap disable. Absent = ON (owner default).
    public static let enabledKey = "d2.dailyPhilosophy.enabled"
    public static let defaultEnabled = true
    /// No line repeats within this many days.
    public static let noRepeatDays = 60

    /// Entries allowed on a surface, in a fixed, stable order (the generated order, i.e. the
    /// library's order). `calm` excludes MA-07 / NI-02 / NI-05.
    public static func pool(for surface: PhilosophySurface, calm: Bool = true) -> [PhilosophyEntry] {
        all.filter { $0.length <= surface.maxLength && (!calm || $0.calmSurfaces) }
    }

    /// The entry for a calendar day: deterministic (same all day, same on every launch) and
    /// cycling through a fixed stride permutation of the pool, so consecutive days hop between
    /// authors and nothing repeats until the whole pool (≥ 60 entries on Home) has been shown.
    public static func entry(for date: Date, calendar: Calendar, surface: PhilosophySurface = .home,
                             calm: Bool = true) -> PhilosophyEntry? {
        let p = pool(for: surface, calm: calm)
        guard !p.isEmpty else { return nil }
        let index = permutedIndex(day: dayNumber(date, calendar: calendar), count: p.count)
        return p[index]
    }

    /// Days since 2001-01-01 in the calendar's time zone (local midnight boundaries).
    public static func dayNumber(_ date: Date, calendar: Calendar) -> Int {
        let start = calendar.startOfDay(for: date)
        let c = calendar.dateComponents([.year, .month, .day], from: start)
        var ref = DateComponents()
        ref.year = 2001; ref.month = 1; ref.day = 1
        let refDate = calendar.date(from: ref) ?? Date(timeIntervalSinceReferenceDate: 0)
        let comps = calendar.dateComponents([.day], from: refDate, to: calendar.date(from: c) ?? start)
        return comps.day ?? 0
    }

    /// A bijection on 0..<count: index = (day × stride) mod count, with a stride coprime to
    /// `count`, so `count` consecutive days visit every entry exactly once.
    static func permutedIndex(day: Int, count: Int) -> Int {
        guard count > 1 else { return 0 }
        let stride = coprimeStride(for: count)
        let d = ((day % count) + count) % count
        return (d * stride) % count
    }

    static func coprimeStride(for count: Int) -> Int {
        func gcd(_ a: Int, _ b: Int) -> Int { b == 0 ? a : gcd(b, a % b) }
        var s = max(count / 3 + 1, 1)   // a large hop: neighbouring days land far apart (other authors)
        while gcd(s, count) != 1 { s += 1 }
        return s
    }
}
