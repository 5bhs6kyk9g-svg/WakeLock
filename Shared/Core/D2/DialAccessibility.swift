// Direction 2 large-text / VoiceOver fallback (Figma D2 · 1h "large text / VoiceOver"): at
// accessibility text sizes, or with VoiceOver running, the dial is replaced by an ORDERED LIST
// read top to bottom: what's happening now first, then what's next in time order, then what
// already happened today. Pure, unit-tested.
import Foundation

public struct DialListRow: Equatable, Sendable, Identifiable {
    public enum Section: Equatable, Sendable { case now, next, earlier }

    public var id: String
    public var section: Section
    /// "6:45 PM" (start time), or "Now".
    public var time: String
    public var title: String
    /// "in 4h 15m", "1:15:00 left", "Kept", "Missed".
    public var trailing: String
    /// The single string VoiceOver reads for the row.
    public var accessibilityLabel: String
}

public enum DialListModel {
    /// Use the list instead of the dial.
    public static func prefersList(isAccessibilityTextSize: Bool, isVoiceOverRunning: Bool) -> Bool {
        isAccessibilityTextSize || isVoiceOverRunning
    }

    public static func rows(items: [TodayItem], now: Date, calendar: Calendar, style: D2Format.ClockStyle) -> [DialListRow] {
        func time(_ d: Date) -> String { D2Format.time(d, calendar: calendar, style: style) }
        let sorted = items.filter { $0.kind != .windDown }.sorted { ($0.start, $0.id) < ($1.start, $1.id) }
        var rows: [DialListRow] = []

        let active = sorted.filter { $0.isActive(at: now) && $0.status != .skipped }
        if active.isEmpty {
            let nextStart = sorted.first { $0.start > now && $0.status == .upcoming }?.start
            let title = nextStart.map { "Free time until \(time($0))" } ?? "Free time"
            rows.append(DialListRow(id: "now", section: .now, time: "Now", title: title, trailing: "Unrestricted",
                                    accessibilityLabel: "Now. \(title). Unrestricted."))
        } else {
            for a in active {
                let left: String
                if a.kind == .sleep {
                    left = "until \(time(a.end))"
                } else {
                    left = D2Format.relative(seconds: a.end.timeIntervalSince(now)) + " left"
                }
                rows.append(DialListRow(id: a.id, section: .now, time: "Now", title: a.title, trailing: left,
                                        accessibilityLabel: "Now. \(a.title). \(left)."))
            }
        }
        for n in sorted where n.start > now && n.status == .upcoming {
            let rel = D2Format.inRelative(seconds: n.start.timeIntervalSince(now))
            var label = "\(time(n.start)). \(n.title). \(rel)."
            if let d = n.detail { label += " \(d)" }
            rows.append(DialListRow(id: n.id, section: .next, time: time(n.start), title: n.title, trailing: rel,
                                    accessibilityLabel: label))
        }
        for e in sorted where e.end <= now && calendar.isDate(e.start, inSameDayAs: now) {
            let word = statusWord(e.status)
            rows.append(DialListRow(id: e.id, section: .earlier, time: time(e.start), title: e.title, trailing: word,
                                    accessibilityLabel: "\(time(e.start)). \(e.title). \(word)."))
        }
        return rows
    }

    /// Adherence words (GUIDANCE §1.3: "missed", never "failed").
    public static func statusWord(_ s: DialItemStatus) -> String {
        switch s {
        case .upcoming: return "Not recorded"
        case .active: return "Running"
        case .kept: return "Kept"
        case .missed: return "Missed"
        case .skipped: return "Skipped"
        }
    }
}

extension DayDialModel {
    /// The dial for today's timeline: absolute items mapped to local clock minutes.
    public init(todayItems: [TodayItem], night: NightWindow? = nil, now: Date, calendar: Calendar) {
        func minute(_ d: Date) -> Int { D2Format.minuteOfDay(d, calendar: calendar) }
        func dur(_ a: Date, _ b: Date) -> Int { max(Int((b.timeIntervalSince(a) / 60).rounded()), 1) }
        var items = todayItems.map {
            DialItem(id: $0.id, title: $0.title, kind: $0.kind, startMinute: minute($0.start),
                     durationMinutes: dur($0.start, $0.end), status: $0.status, parentID: $0.parentID)
        }
        if let n = night {
            if !items.contains(where: { $0.kind == .windDown }), n.bedtime > n.windDownStart {
                items.append(DialItem(id: "windDown", title: "Wind down", kind: .windDown,
                                      startMinute: minute(n.windDownStart), durationMinutes: dur(n.windDownStart, n.bedtime)))
            }
            if !items.contains(where: { $0.kind == .sleep }), n.wake > n.bedtime {
                items.append(DialItem(id: "sleep", title: "Sleep", kind: .sleep,
                                      startMinute: minute(n.bedtime), durationMinutes: dur(n.bedtime, n.wake)))
            }
        }
        self.init(items: items, nowMinute: minute(now))
    }
}

extension Calendar {
    /// `isDateInTomorrow` relative to an arbitrary "now" (Foundation's version uses the clock).
    public func isDateInTomorrow(_ date: Date, relativeTo now: Date) -> Bool {
        guard let tomorrow = self.date(byAdding: .day, value: 1, to: now) else { return false }
        return isDate(date, inSameDayAs: tomorrow)
    }
}
