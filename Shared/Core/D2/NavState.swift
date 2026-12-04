// Direction 2 navigation policy: what the shell shows for each app state. Pure and unit-tested.
// Source: docs/lock-in/ARCHITECTURE.md §A1 "Active-state navigation: a policy per state, not one
// rule" (strategy/lock-in) and DECISIONS #5 (Settings hides the tab bar).
//
//  | State                         | Presentation                    | Tab bar                 |
//  |-------------------------------|---------------------------------|-------------------------|
//  | Ringing alarm (wake)          | Full-screen takeover, no sheets | Hidden                  |
//  | Desk / Work Lock ringing      | Takeover (Minimise → pinned bar)| Hidden (visible if min.)|
//  | Focus · Flexible / Committed  | Today hero                      | Visible                 |
//  | Focus · Locked In             | Immersive                       | Collapsed (1 s reveal)  |
//  | Creator window                | Today hero + pinned countdown   | Visible                 |
//  | Wind down                     | Today evening state             | Visible                 |
//  | Lights out                    | Calm night mode, dimmed palette | Visible but dimmed      |
//  | Settings (pushed)             | Pushed destination              | Hidden                  |
//
// Hiding tabs is NOT enforcement: the alarm chain and Screen Time shields enforce. Emergency is
// reachable from every takeover and hero (0 taps to see, 1 tap to open), and the arming status
// line shows in every state (ARCHITECTURE A1 "Always reachable").
import Foundation

/// Strictness of a commitment (GLOSSARY: Flexible / Committed / Locked In).
public enum Strictness: String, Codable, Sendable, CaseIterable {
    case flexible
    case committed
    case lockedIn

    public var title: String {
        switch self {
        case .flexible: return "Flexible"
        case .committed: return "Committed"
        case .lockedIn: return "Locked In"
        }
    }
}

/// The three tabs (NAVIGATION: Today / Plan / Progress). Settings is a pushed destination.
public enum D2Tab: String, Codable, Sendable, CaseIterable, Identifiable {
    case today
    case plan
    case progress

    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .today: return "Today"
        case .plan: return "Plan"
        case .progress: return "Progress"
        }
    }
}

/// What the app knows right now, reduced to what navigation depends on.
public struct NavInputs: Equatable, Sendable {
    public enum Ringing: Equatable, Sendable {
        /// A wake-up sequence is ringing or running (I'M UP ends it).
        case wake
        /// A Desk Lock sequence (ends at the Mac) or a Work Lock session ("I'M HERE").
        case desk
    }

    public enum SleepPhase: Equatable, Sendable {
        case none
        case windDown
        case lightsOut
    }

    public var ringing: Ringing?
    /// Desk ringing minimised to a pinned bar on Today (ARCHITECTURE A1). Ignored for `.wake`.
    public var deskMinimised: Bool
    /// The focus commitment governing now, if any, and its strictness.
    public var focus: Strictness?
    /// A Creator window is open now (sibling or nested exception).
    public var creatorWindowOpen: Bool
    public var sleepPhase: SleepPhase
    /// Settings (or one of its pages) is pushed.
    public var inSettings: Bool
    /// Locked In: the person used the deliberate "Plan · Progress" control this session.
    public var lockedInTabsRevealed: Bool

    public init(ringing: Ringing? = nil, deskMinimised: Bool = false, focus: Strictness? = nil,
                creatorWindowOpen: Bool = false, sleepPhase: SleepPhase = .none,
                inSettings: Bool = false, lockedInTabsRevealed: Bool = false) {
        self.ringing = ringing
        self.deskMinimised = deskMinimised
        self.focus = focus
        self.creatorWindowOpen = creatorWindowOpen
        self.sleepPhase = sleepPhase
        self.inSettings = inSettings
        self.lockedInTabsRevealed = lockedInTabsRevealed
    }
}

/// How the shell presents the current state.
public struct NavState: Equatable, Sendable {
    public enum Presentation: Equatable, Sendable {
        /// Full screen, one job (ringing). Every sheet is closed first.
        case takeover
        /// Locked In session: full-screen countdown, tabs behind a deliberate control.
        case immersive
        /// A pushed destination with its own back button (Settings).
        case pushed
        /// The normal tabbed app (Today may show a hero state).
        case tabs
    }

    public enum TabBar: Equatable, Sendable {
        case visible
        /// Lights out: lower contrast, still ≥ 4.5:1 for labels and ≥ 44 pt targets.
        case dimmed
        /// Locked In: collapsed behind a visible "Plan · Progress" control (1 s press;
        /// VoiceOver: a named action plus a confirmation).
        case collapsed
        case hidden
    }

    /// Pinned above the tab bar (iOS 26 tab-bar bottom accessory, else a pinned bar).
    public enum Pinned: Equatable, Sendable {
        case creatorCountdown
        case deskRinging
    }

    public enum Palette: Equatable, Sendable {
        case standard
        /// Lights out: dimmed palette.
        case night
    }

    public var presentation: Presentation
    public var tabBar: TabBar
    public var pinned: Pinned?
    public var palette: Palette
    /// The Emergency text button is on screen (0 taps to see).
    public var showsEmergency: Bool
    /// Sheets may be presented. False in a takeover: the shell closes them.
    public var allowsSheets: Bool
    /// The takeover offers Minimise (Desk ringing only).
    public var offersMinimise: Bool

    public var tabsInteractive: Bool { tabBar == .visible || tabBar == .dimmed }
}

public enum NavPolicy {
    /// Resolves the presentation. Precedence: a ringing wake alarm pre-empts everything (ladder
    /// rank 1), then a ringing Desk/Work Lock (unless minimised), then a pushed Settings, then a
    /// Locked In session, then Creator / Focus heroes, then lights out, then wind down.
    public static func resolve(_ i: NavInputs) -> NavState {
        if i.ringing == .wake {
            return NavState(presentation: .takeover, tabBar: .hidden, pinned: nil, palette: .standard,
                            showsEmergency: true, allowsSheets: false, offersMinimise: false)
        }
        if i.ringing == .desk && !i.deskMinimised {
            return NavState(presentation: .takeover, tabBar: .hidden, pinned: nil, palette: .standard,
                            showsEmergency: true, allowsSheets: false, offersMinimise: true)
        }
        let deskPinned: NavState.Pinned? = i.ringing == .desk ? .deskRinging : nil
        let active = i.ringing != nil || i.focus != nil || i.creatorWindowOpen || i.sleepPhase == .lightsOut
        if i.inSettings {
            return NavState(presentation: .pushed, tabBar: .hidden, pinned: deskPinned, palette: .standard,
                            showsEmergency: false, allowsSheets: true, offersMinimise: false)
        }
        if i.focus == .lockedIn && !i.creatorWindowOpen {
            return NavState(presentation: .immersive,
                            tabBar: i.lockedInTabsRevealed ? .visible : .collapsed,
                            pinned: deskPinned, palette: .standard,
                            showsEmergency: true, allowsSheets: true, offersMinimise: false)
        }
        let pinned: NavState.Pinned? = deskPinned ?? (i.creatorWindowOpen ? .creatorCountdown : nil)
        let night = i.sleepPhase == .lightsOut && i.focus == nil && !i.creatorWindowOpen && i.ringing == nil
        return NavState(presentation: .tabs, tabBar: night ? .dimmed : .visible, pinned: pinned,
                        palette: night ? .night : .standard,
                        showsEmergency: active, allowsSheets: true, offersMinimise: false)
    }
}
