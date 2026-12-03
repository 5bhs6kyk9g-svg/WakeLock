// "Hold to end · I'M UP": the in-app end control while a morning rings (owner change, 3 Dec 2026).
// Pure state machine, no Apple UI frameworks, unit-tested in HoldToEndTests. The SwiftUI pill
// (WakeLock/Views/HoldToEndPill.swift) feeds it press / release / tick events and draws its
// progress; it never decides on its own whether the hold is complete.
//
// Rules:
//  - The press must be CONTINUOUS for `required` seconds (5 s). Releasing (or the gesture being
//    cancelled by the system) before that resets progress to zero: nothing is ended.
//  - Completion happens while the finger is still down, as soon as a tick sees `required` elapsed
//    (that is when the haptic plays). A release that arrives after `required` without a tick in
//    between also completes, so a late timer can't swallow a full hold.
//  - Completed is terminal: further presses are ignored until `reset()` (the screen resets it
//    once the engine has answered, e.g. after a failed I'M UP).
//  - A disabled pill (`isEnabled == false`, e.g. while I'M UP is already running) ignores presses.
//  - VoiceOver / Switch Control don't hold: they use the accessibility action, which asks for an
//    explicit confirmation instead (see HoldToEndPill). That path never goes through here.
import Foundation

public struct HoldToEnd: Equatable, Sendable {
    /// Owner: "hold a pill button for like 5 seconds".
    public static let defaultRequired: TimeInterval = 5

    public enum Phase: Equatable, Sendable {
        case idle
        case holding(since: Date)
        case completed(at: Date)
    }

    public enum Event: Equatable, Sendable {
        case none
        case started
        /// Released (or cancelled) before `required`: progress resets, nothing ends.
        case cancelled
        /// Held for `required` seconds: end the morning now.
        case completed
    }

    public private(set) var phase: Phase = .idle
    public let required: TimeInterval
    public var isEnabled: Bool

    public init(required: TimeInterval = HoldToEnd.defaultRequired, isEnabled: Bool = true) {
        self.required = max(required, 0.1)
        self.isEnabled = isEnabled
    }

    public var isHolding: Bool { if case .holding = phase { return true }; return false }
    public var isCompleted: Bool { if case .completed = phase { return true }; return false }

    /// Finger down.
    @discardableResult
    public mutating func press(at now: Date) -> Event {
        guard isEnabled, case .idle = phase else { return .none }
        phase = .holding(since: now)
        return .started
    }

    /// Timer tick while held. Completes once `required` has elapsed.
    @discardableResult
    public mutating func tick(at now: Date) -> Event {
        guard case .holding(let since) = phase else { return .none }
        guard isEnabled else { phase = .idle; return .cancelled }
        if now.timeIntervalSince(since) >= required {
            phase = .completed(at: now)
            return .completed
        }
        return .none
    }

    /// Finger up, or the system cancelled the gesture (call with `cancelled: true`; never completes).
    @discardableResult
    public mutating func release(at now: Date, cancelled: Bool = false) -> Event {
        guard case .holding(let since) = phase else { return .none }
        if !cancelled, isEnabled, now.timeIntervalSince(since) >= required {
            phase = .completed(at: now)
            return .completed
        }
        phase = .idle
        return .cancelled
    }

    /// Back to idle (after the engine answered, or when the screen state changes).
    public mutating func reset() { phase = .idle }

    /// 0...1 fill of the pill.
    public func progress(at now: Date) -> Double {
        switch phase {
        case .idle: return 0
        case .completed: return 1
        case .holding(let since): return min(max(now.timeIntervalSince(since) / required, 0), 1)
        }
    }

    /// Whole seconds still to hold, for the label ("Keep holding · 3"). 0 when idle or done.
    public func secondsLeft(at now: Date) -> Int {
        guard case .holding(let since) = phase else { return 0 }
        return max(Int((required - now.timeIntervalSince(since)).rounded(.up)), 0)
    }
}
