// What a ringing commitment is called, everywhere it is shown (Today dial, ringing card, AlarmKit
// alert title that the Watch mirrors, Live Activity, reminders). Field report 9 Dec: a work
// commitment ("alarm to work on my laptop") showed "Rise." because the Today dial hard-coded
// morning wording whenever anything rang (COMMITMENTS_FIELD_FIXES.md, issue 1).
//
// Self-contained (Foundation only, no other Core types): compiled into the app, the widget
// extension (Live Activity) and the WakeLockCore tests.
import Foundation

public struct CommitmentWording: Equatable, Sendable {
    public enum Style: String, Equatable, Sendable {
        case wake       // wake-up: "Rise."
        case work       // work session (Work Lock / Desk Lock): "Get to your desk."
        case unknown    // ringing alarms WakeLock can't attribute (untracked): neutral wording
    }

    public var style: Style
    /// Ends at the paired Mac (Desk Lock) rather than with I'M UP / I'M HERE on the iPhone.
    public var endsAtMac: Bool
    /// The commitment's own name ("" if none).
    public var label: String
    public var isTest: Bool

    /// `isWork`: the commitment's kind is work. A Mac-dismissed sequence counts as work only if
    /// its kind is unknown; a Mac-dismissed WAKE-UP ("-wdesk") keeps wake wording.
    public init(isWork: Bool?, endsAtMac: Bool, label: String = "", isTest: Bool = false) {
        let work = isWork ?? endsAtMac
        style = work ? .work : .wake
        self.endsAtMac = endsAtMac
        self.label = Self.clean(label)
        self.isTest = isTest
    }

    public static let unknown = CommitmentWording(style: .unknown)
    private init(style: Style) { self.style = style; endsAtMac = false; label = ""; isTest = false }

    /// Generic names `sessionLabel` writes when a commitment has no label of its own.
    static let genericLabels: Set<String> = ["Desk Lock", "Wake up", "Work Lock", "Wake", "Desk Lock test", ""]

    static func clean(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return genericLabels.contains(t) ? "" : t
    }

    /// "WakeLock" or "Work Lock": the product name in front of alarm titles.
    public var productName: String { style == .work ? "Work Lock" : "WakeLock" }

    /// The commitment's name, else the generic one ("Work Lock" / "Wake").
    public var name: String {
        if !label.isEmpty { return label }
        switch style {
        case .wake: return "Wake"
        case .work: return "Work Lock"
        case .unknown: return "Alarm"
        }
    }

    /// Big word on the Today dial while it rings.
    public var dialBig: String {
        switch style {
        case .wake: return "Rise."
        case .work: return "Work."
        case .unknown: return "Now."
        }
    }

    /// Eyebrow above the dial while it rings.
    public var dialEyebrow: String { style == .unknown ? "Now" : "Now · \(name)" }

    /// Headline of the ringing card / dial guidance line.
    public var headline: String {
        switch style {
        case .wake: return "Rise."
        case .work: return "Get to your desk."
        case .unknown: return "It's time."
        }
    }

    /// One line under the dial: how this one ends.
    public var howToEnd: String {
        if endsAtMac { return "Scan your Mac's code to end it" }
        switch style {
        case .wake: return "Press I'M UP to end it"
        case .work: return "Press I'M HERE to end it"
        case .unknown: return "Press I'M UP to end it"
        }
    }

    /// Guidance sentence under the dial.
    public var guidance: String {
        switch style {
        case .wake: return "It's time. Feet on the floor."
        case .work: return label.isEmpty ? "Get to your desk." : "Get to your desk: \(label)."
        case .unknown: return "Something is ringing. End it below."
        }
    }

    /// AlarmKit alert title (shown on the lock screen and mirrored to Apple Watch).
    /// e.g. "WakeLock 3/360 · end it on iPhone", "Work Lock 3/360 · Laptop work · scan your Mac to end".
    public func alertTitle(index: Int, count: Int) -> String {
        let name = style == .work && !label.isEmpty ? " · \(String(label.prefix(28)))" : ""
        let how = endsAtMac ? "scan your Mac to end" : "end it on iPhone"
        return "\(productName) \(index)/\(count)\(name) · \(how)"
    }

    /// Live Activity line for an alarm.
    public func liveActivityTitle(index: Int?, count: Int?) -> String {
        let n = index.flatMap { i in count.map { " \(i)/\($0)" } } ?? ""
        let how = endsAtMac ? "scan your Mac to stop" : "open it on iPhone to stop"
        return "\(productName)\(n) · \(how)"
    }

    /// Caption under the I'M UP / I'M HERE button.
    public func endCaption(early: Bool) -> String {
        if isTest { return "End the quick test" }
        switch style {
        case .work: return early ? "Already at your desk? End it before it starts" : "End this work session's alarm"
        case .wake, .unknown: return early ? "Already awake? End it before it starts" : "End this morning's alarm"
        }
    }
}
