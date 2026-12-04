// Direction 2 ("dial-first"): the 24-hour day dial as pure geometry. No SwiftUI here; the dial
// view (WakeLock/D2/...) only draws what this model returns, so every rule is unit-tested on
// Linux (Tests/WakeLockCoreTests/D2DayDialTests.swift).
//
// Figma: file UbA3K4rpzwdduaT1AcSQWE, page 06 (Direction 2), frames D2 · 1a–1i (Today) and
// D2 · 2a–2h (Plan), component LI/Day Dial 7:298.
//
// Geometry (binding for every dial screen):
//  - One full turn = 24 h. Midnight (12AM) is at the top, noon (12PM) at the bottom, and time
//    runs CLOCKWISE. Angles are degrees clockwise from the top: 0° = 00:00, 90° = 06:00,
//    180° = 12:00, 270° = 18:00.
//  - Screen coordinates have y pointing DOWN (SwiftUI / UIKit).
//  - Blocks of 30 min or more are drawn as arcs. Anything shorter (Desk Lock, a 15-min Creator
//    window, Evening review) is a TICK on the ring and a row in the list under the dial
//    ("LI/Local/D2 Short Item Row").
//  - Nested exceptions (a Creator window inside Work, ARCHITECTURE A2) are notches on their
//    parent's arc, never conflicts with it.
//  - Sleep is a band (bedtime → wake), wind down a thin arc before it.
//  - Handles snap to 5 minutes.
import Foundation

/// What a dial item is. Drives the arc style and the conflict rules.
public enum DialItemKind: String, Codable, Sendable, CaseIterable {
    case sleep
    case windDown
    case wake
    case desk
    case focus
    case creator
    case review
    case custom

    /// Blocks that govern time (restrictions or sleep) can conflict with each other. Point-like
    /// commitments (an alarm, Desk Lock arrival, Evening review) and wind down never conflict:
    /// the canonical morning has Wake 4:00–4:15, Desk 4:10 and Deep Work 4:10 on purpose.
    public var canConflict: Bool {
        switch self {
        case .sleep, .focus, .creator, .custom: return true
        case .windDown, .wake, .desk, .review: return false
        }
    }
}

/// Where an item stands today. Status colour is never the only signal (icon + word).
public enum DialItemStatus: String, Codable, Sendable, CaseIterable {
    case upcoming
    case active
    case kept
    case missed
    case skipped
}

/// One commitment placed on the 24-h ring, in local clock minutes.
public struct DialItem: Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    public var kind: DialItemKind
    /// Minutes since local midnight, 0..<1440.
    public var startMinute: Int
    /// Length in minutes (> 0). A block may cross midnight (Sleep 19:30 → 04:00 = 510).
    public var durationMinutes: Int
    public var status: DialItemStatus
    /// Set for a nested exception (ARCHITECTURE A2): the parent commitment's id.
    public var parentID: String?

    public init(id: String, title: String, kind: DialItemKind, startMinute: Int, durationMinutes: Int,
                status: DialItemStatus = .upcoming, parentID: String? = nil) {
        self.id = id
        self.title = title
        self.kind = kind
        self.startMinute = DayDialModel.normalized(startMinute)
        self.durationMinutes = min(max(durationMinutes, 1), 1440)
        self.status = status
        self.parentID = parentID
    }

    public var endMinute: Int { DayDialModel.normalized(startMinute + durationMinutes) }
    public var isShort: Bool { durationMinutes < DayDialModel.arcThresholdMinutes }
    public var isNested: Bool { parentID != nil }
}

/// An arc to draw: start angle and sweep, both in degrees clockwise from the top.
public struct DialArc: Equatable, Sendable, Identifiable {
    public var id: String
    public var kind: DialItemKind
    public var status: DialItemStatus
    public var startAngle: Double
    public var sweep: Double
    public var endAngle: Double { startAngle + sweep }
}

/// A tick on the ring (short item or nested-exception notch).
public struct DialTick: Equatable, Sendable, Identifiable {
    public var id: String
    public var kind: DialItemKind
    public var angle: Double
    /// The next thing coming up: drawn in text/primary (Figma "Evening review tick (next)").
    public var isNext: Bool
    /// A nested exception, drawn as a notch on its parent's arc.
    public var isNotch: Bool
}

/// Two blocks that overlap and are not parent/child.
public struct DialConflict: Equatable, Sendable {
    public var first: String
    public var second: String
    public var overlapMinutes: Int
}

public struct DayDialModel: Equatable, Sendable {
    /// Blocks this long or longer are arcs; shorter ones are ticks plus a list row.
    public static let arcThresholdMinutes = 30
    /// Handle drags snap to this many minutes.
    public static let snapStepMinutes = 5
    public static let minutesPerDay = 1440

    public var items: [DialItem]
    /// Minutes since local midnight for "now".
    public var nowMinute: Int

    public init(items: [DialItem], nowMinute: Int) {
        self.items = items
        self.nowMinute = Self.normalized(nowMinute)
    }

    // MARK: Angles and points

    public static func normalized(_ minute: Int) -> Int { ((minute % minutesPerDay) + minutesPerDay) % minutesPerDay }

    /// Degrees clockwise from the top (0 = 12AM).
    public static func angle(forMinute minute: Double) -> Double {
        let m = minute.truncatingRemainder(dividingBy: 1440)
        return (m < 0 ? m + 1440 : m) / 1440 * 360
    }

    /// Inverse of `angle(forMinute:)`, 0..<1440.
    public static func minute(forAngle angle: Double) -> Double {
        var a = angle.truncatingRemainder(dividingBy: 360)
        if a < 0 { a += 360 }
        return a / 360 * 1440
    }

    /// Screen point (y down) on a circle of `radius` around `center` for a minute of the day.
    public static func point(forMinute minute: Double, centerX: Double, centerY: Double, radius: Double) -> (x: Double, y: Double) {
        let theta = angle(forMinute: minute) * .pi / 180
        return (centerX + radius * sin(theta), centerY - radius * cos(theta))
    }

    /// The minute of the day under a screen point (y down), e.g. a drag location.
    public static func minute(atX x: Double, y: Double, centerX: Double, centerY: Double) -> Double {
        let dx = x - centerX, dy = y - centerY
        var theta = atan2(dx, -dy) * 180 / .pi   // 0 at top, clockwise positive
        if theta < 0 { theta += 360 }
        return minute(forAngle: theta)
    }

    /// Rounds to the nearest `step` minutes, wrapping at midnight (23:58 → 00:00).
    public static func snap(minute: Double, step: Int = snapStepMinutes) -> Int {
        let s = Double(max(step, 1))
        return normalized(Int((minute / s).rounded()) * Int(s))
    }

    // MARK: Drawing

    public var nowAngle: Double { Self.angle(forMinute: Double(nowMinute)) }

    /// The sleep band (bedtime → wake), if any.
    public var sleepBand: DialArc? { items.first { $0.kind == .sleep }.map(Self.arc) }

    /// The wind-down arc before bedtime, if any.
    public var windDownArc: DialArc? { items.first { $0.kind == .windDown }.map(Self.arc) }

    /// Blocks of 30 min or more, except sleep and wind down (drawn separately) and nested
    /// exceptions (notches). In start order.
    public var arcs: [DialArc] {
        items.filter { !$0.isShort && !$0.isNested && $0.kind != .sleep && $0.kind != .windDown }
            .sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
            .map(Self.arc)
    }

    /// Ticks for short items and notches for nested exceptions.
    public var ticks: [DialTick] {
        let next = nextItemID
        return items.filter { $0.isShort || $0.isNested }
            .sorted { ($0.startMinute, $0.id) < ($1.startMinute, $1.id) }
            .map { DialTick(id: $0.id, kind: $0.kind, angle: Self.angle(forMinute: Double($0.startMinute)),
                            isNext: $0.id == next, isNotch: $0.isNested) }
    }

    /// Short items (< 30 min, plus nested exceptions) as a list under the dial, starting from
    /// the next one after now and wrapping through the day.
    public var shortItems: [DialItem] {
        items.filter { $0.isShort || $0.isNested }
            .sorted { (minutesFromNow($0.startMinute), $0.id) < (minutesFromNow($1.startMinute), $1.id) }
    }

    /// The first item starting after now (circularly), ignoring sleep/wind-down bands and
    /// items already finished today (kept / missed / skipped).
    public var nextItemID: String? {
        items.filter { $0.kind != .sleep && $0.kind != .windDown && $0.status == .upcoming }
            .min { (minutesFromNow($0.startMinute), $0.id) < (minutesFromNow($1.startMinute), $1.id) }?.id
    }

    /// Minutes from now until a clock minute (0..<1440).
    public func minutesFromNow(_ minute: Int) -> Int { Self.normalized(minute - nowMinute) }

    static func arc(_ item: DialItem) -> DialArc {
        DialArc(id: item.id, kind: item.kind, status: item.status,
                startAngle: angle(forMinute: Double(item.startMinute)),
                sweep: Double(item.durationMinutes) / 1440 * 360)
    }

    // MARK: Conflicts

    /// Overlapping blocks that can conflict, excluding parent/child pairs. Back-to-back blocks
    /// (one ends exactly when the next starts) are not conflicts.
    public var conflicts: [DialConflict] {
        let blocks = items.filter { $0.kind.canConflict }
        var out: [DialConflict] = []
        for i in blocks.indices {
            for j in blocks.indices where j > i {
                let a = blocks[i], b = blocks[j]
                if a.parentID == b.id || b.parentID == a.id { continue }
                let o = Self.overlapMinutes(a, b)
                if o > 0 {
                    let (first, second) = a.id < b.id ? (a.id, b.id) : (b.id, a.id)
                    out.append(DialConflict(first: first, second: second, overlapMinutes: o))
                }
            }
        }
        return out.sorted { ($0.first, $0.second) < ($1.first, $1.second) }
    }

    /// Overlap of two items on the 24-h circle, in minutes.
    public static func overlapMinutes(_ a: DialItem, _ b: DialItem) -> Int {
        let s1 = a.startMinute, e1 = a.startMinute + a.durationMinutes
        var total = 0
        for shift in [-1440, 0, 1440] {
            let s2 = b.startMinute + shift, e2 = b.startMinute + b.durationMinutes + shift
            total += max(0, min(e1, e2) - max(s1, s2))
        }
        return min(total, min(a.durationMinutes, b.durationMinutes))
    }

    /// True when `child` lies entirely inside `parent` (circularly). Used by the Plan editor to
    /// offer "inside Deep Work" (ARCHITECTURE A2).
    public static func contains(_ parent: DialItem, _ child: DialItem) -> Bool {
        let offset = normalized(child.startMinute - parent.startMinute)
        return offset + child.durationMinutes <= parent.durationMinutes
    }
}

// MARK: - Handle drags

/// Dragging an item's handles on the dial (Plan 2a: "drag ends, drag middle"). Pure: the view
/// converts the finger position to a minute with `DayDialModel.minute(atX:y:centerX:centerY:)`.
public enum DialDrag {
    public enum Handle: Equatable, Sendable {
        case start
        case end
        /// The middle: moves the whole block, keeping its length.
        case move
    }

    /// Shortest block a drag can make.
    public static let minimumDurationMinutes = 5

    /// The item after dragging `handle` to `minute` (snapped to `step`). The opposite edge stays
    /// put for `.start` / `.end`; the length is clamped to 5 min … 24 h − 5 min.
    public static func apply(_ item: DialItem, handle: Handle, toMinute minute: Double,
                             step: Int = DayDialModel.snapStepMinutes) -> DialItem {
        let snapped = DayDialModel.snap(minute: minute, step: step)
        var out = item
        let maxDuration = DayDialModel.minutesPerDay - minimumDurationMinutes
        switch handle {
        case .move:
            out.startMinute = snapped
        case .start:
            let end = item.startMinute + item.durationMinutes
            var d = DayDialModel.normalized(end - snapped)
            if d == 0 { d = minimumDurationMinutes }
            d = min(max(d, minimumDurationMinutes), maxDuration)
            out.startMinute = DayDialModel.normalized(end - d)
            out.durationMinutes = d
        case .end:
            var d = DayDialModel.normalized(snapped - item.startMinute)
            if d == 0 { d = minimumDurationMinutes }
            out.durationMinutes = min(max(d, minimumDurationMinutes), maxDuration)
        }
        return out
    }
}
