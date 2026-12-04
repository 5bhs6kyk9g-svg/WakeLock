// LOCK IN design system tokens for the Direction 2 UI (Figma file UbA3K4rpzwdduaT1AcSQWE,
// page 01 · Design System 2:72; variable collection "LockIn" VariableCollectionId:2:81 with
// modes Dark 2:2 (default) and Daylight 2:3).
//
// Everything is namespaced under `LI` so it never collides with the Signature tokens in
// WakeLock/Views/DesignSystem.swift (Color.bgBase, Color.ember, WL, HoldToConfirm, ...), which the
// existing screens keep using unchanged.
//
// Colour rules (board 1.1): almost entirely monochrome. The accent is warm ivory and is shown by
// fill, weight and a closed ring (the "locked in" state), never as a button colour. Colour appears
// only where it carries state (success / warning / critical), sparingly, and is never the only
// signal (icon + word + position).
import SwiftUI
import UIKit

enum LI {
    // MARK: Colour

    /// Figma variables, Dark / Daylight. Dynamic: they resolve from the trait collection, so a
    /// widget or a `.preferredColorScheme(.light)` subtree gets Daylight automatically.
    enum Colors {
        static let bg = dynamic(dark: 0x0A0A0B, light: 0xF4F2EE)
        static let surface1 = dynamic(dark: 0x141416, light: 0xFFFFFF)
        static let surface2 = dynamic(dark: 0x1E1E21, light: 0xEAE7E1)
        static let surface3 = dynamic(dark: 0x28282C, light: 0xDEDAD3)
        /// Decorative dividers only (1.38:1).
        static let borderSubtle = dynamic(dark: 0x2A2A2E, light: 0xDDD9D2)
        /// Control boundaries (≥ 3:1).
        static let borderStrong = dynamic(dark: 0x626269, light: 0x8A867F)
        static let textPrimary = dynamic(dark: 0xF2EFE9, light: 0x121212)
        /// The floor for anything a person must read (7.3:1).
        static let textSecondary = dynamic(dark: 0xA19D96, light: 0x5E5B56)
        /// Timestamps and decoration only (4.5:1 on Dark, 3.4:1 on Daylight).
        static let textTertiary = dynamic(dark: 0x7C7872, light: 0x86827B)
        /// Text on a primary (off-white) fill.
        static let textInverse = dynamic(dark: 0x0A0A0B, light: 0xF4F2EE)
        /// Ivory: the locked-in state only. At most once per screen.
        static let accent = dynamic(dark: 0xE9E1D0, light: 0x2A2620)
        static let accentMuted = dynamic(dark: 0x24221D, light: 0xE7E2D8)
        static let success = dynamic(dark: 0x7DAA86, light: 0x3C7449)
        static let successMuted = dynamic(dark: 0x18241B, light: 0xE1ECE3)
        static let warning = dynamic(dark: 0xE08A45, light: 0xA0561A)
        static let warningMuted = dynamic(dark: 0x2A1D12, light: 0xF5E6D8)
        static let critical = dynamic(dark: 0xE0605A, light: 0xB23A35)
        static let criticalMuted = dynamic(dark: 0x2B1615, light: 0xF6E0DE)
        /// Lights-out tint (near-neutral slate).
        static let night = dynamic(dark: 0x9A9DB0, light: 0x4E5268)
        static let nightSurface = dynamic(dark: 0x101115, light: 0xE4E5EA)

        static func dynamic(dark: UInt32, light: UInt32) -> Color {
            Color(UIColor { traits in
                rgb(traits.userInterfaceStyle == .light ? light : dark)
            })
        }

        static func rgb(_ hex: UInt32) -> UIColor {
            UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                    green: CGFloat((hex >> 8) & 0xFF) / 255,
                    blue: CGFloat(hex & 0xFF) / 255,
                    alpha: 1)
        }
    }

    // MARK: Spacing (4-pt grid), radii, strokes

    enum Space {
        static let s0: CGFloat = 0
        static let s2: CGFloat = 2
        static let s4: CGFloat = 4
        static let s8: CGFloat = 8
        static let s12: CGFloat = 12
        static let s16: CGFloat = 16
        static let s20: CGFloat = 20
        static let s24: CGFloat = 24
        static let s32: CGFloat = 32
        static let s40: CGFloat = 40
        static let s48: CGFloat = 48
        static let s64: CGFloat = 64
        static let s80: CGFloat = 80
        /// Screen side margin (Figma frames: 24 pt).
        static let margin: CGFloat = 24
        /// Minimum hit target.
        static let hit: CGFloat = 44
    }

    enum Radius {
        static let xs: CGFloat = 6
        static let sm: CGFloat = 10
        static let md: CGFloat = 14
        static let lg: CGFloat = 20
        static let xl: CGFloat = 28
        static let full: CGFloat = 999
    }

    enum Stroke {
        static let hairline: CGFloat = 1
        static let control: CGFloat = 1.5
        static let ring: CGFloat = 3
    }

    // MARK: Motion

    enum Motion {
        static let standard = Animation.spring(response: 0.45, dampingFraction: 0.86)
        static let quick = Animation.easeOut(duration: 0.2)
        /// Respect Reduce Motion: nil when it is on.
        static func animation(_ a: Animation, reduceMotion: Bool) -> Animation? { reduceMotion ? nil : a }
    }
}

// MARK: - Typography

/// The LI/* text styles. SF Pro for the interface (numerals tabular), New York (the system serif,
/// `.serif` design) for philosophy and editorial lines; Figma draws the serif in Newsreader
/// because New York isn't installed there. Every style scales with Dynamic Type, relative to the
/// text style named in `relativeTo`; the big numerals are capped and shrink to fit.
enum LIType: CaseIterable {
    case titleL         // 34 Bold
    case titleM         // 22 Semibold
    case headline       // 17 Semibold
    case body           // 17 Regular
    case callout        // 16 Regular
    case caption        // 13 Regular
    case labelCaps      // 12 Semibold, +1.2 tracking, uppercase
    case tabLabel       // 11 Medium
    case guidance       // 20 Regular
    case countdownL     // 48 Regular, tabular
    case countdownM     // 28 Medium, tabular
    case countdownS     // 17 Semibold, tabular
    case numeralsL      // 64 Light, tabular
    case numeralsXL     // 96 Light, tabular
    case editorialS     // 17 serif Regular
    case editorial      // 24 serif Light Italic
    case editorialL     // 32 serif Light
    case wordmark       // 20 Expanded Semibold, +4 tracking

    var size: CGFloat {
        switch self {
        case .titleL: return 34
        case .titleM: return 22
        case .headline, .body, .countdownS, .editorialS: return 17
        case .callout: return 16
        case .caption: return 13
        case .labelCaps: return 12
        case .tabLabel: return 11
        case .guidance, .wordmark: return 20
        case .countdownL: return 48
        case .countdownM: return 28
        case .numeralsL: return 64
        case .numeralsXL: return 96
        case .editorial: return 24
        case .editorialL: return 32
        }
    }

    var weight: Font.Weight {
        switch self {
        case .titleL: return .bold
        case .titleM, .headline, .labelCaps, .countdownS, .wordmark: return .semibold
        case .tabLabel, .countdownM: return .medium
        case .numeralsL, .numeralsXL, .editorial, .editorialL: return .light
        default: return .regular
        }
    }

    var design: Font.Design {
        switch self {
        case .editorialS, .editorial, .editorialL: return .serif
        default: return .default
        }
    }

    var tracking: CGFloat {
        switch self {
        case .titleL: return 0.4
        case .titleM: return 0.35
        case .headline, .body: return -0.4
        case .callout, .guidance: return -0.3
        case .caption: return -0.1
        case .labelCaps: return 1.2
        case .tabLabel: return 0.1
        case .countdownL: return -1
        case .countdownM: return -0.5
        case .numeralsL: return -1.5
        case .numeralsXL: return -2
        case .editorial: return -0.2
        case .editorialL: return -0.4
        case .wordmark: return 4
        case .countdownS, .editorialS: return 0
        }
    }

    var relativeTo: UIFont.TextStyle {
        switch self {
        case .titleL, .numeralsL, .numeralsXL, .countdownL: return .largeTitle
        case .titleM, .countdownM, .editorialL: return .title1
        case .guidance, .editorial, .wordmark: return .title3
        case .headline, .countdownS: return .headline
        case .body, .editorialS: return .body
        case .callout: return .callout
        case .caption: return .footnote
        case .labelCaps: return .caption1
        case .tabLabel: return .caption2
        }
    }

    var isTabular: Bool {
        switch self {
        case .countdownL, .countdownM, .countdownS, .numeralsL, .numeralsXL: return true
        default: return false
        }
    }

    var isItalic: Bool { self == .editorial }
    var isUppercase: Bool { self == .labelCaps }
    var isExpanded: Bool { self == .wordmark }

    /// Display numerals stop growing at 1.4× so the dial centre stays inside the ring; they also
    /// shrink to fit (`minimumScaleFactor`) where the view allows.
    var maxScale: CGFloat {
        switch self {
        case .numeralsL, .numeralsXL, .countdownL: return 1.4
        default: return 3.5
        }
    }

    func font(for dynamicTypeSize: DynamicTypeSize) -> Font {
        let traits = UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(dynamicTypeSize))
        let scaled = UIFontMetrics(forTextStyle: relativeTo).scaledValue(for: size, compatibleWith: traits)
        var f = Font.system(size: min(scaled, size * maxScale), weight: weight, design: design)
        if isItalic { f = f.italic() }
        if isTabular { f = f.monospacedDigit() }
        if isExpanded { f = f.width(.expanded) }
        return f
    }
}

private struct LITextStyleModifier: ViewModifier {
    let style: LIType
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    func body(content: Content) -> some View {
        content
            .font(style.font(for: dynamicTypeSize))
            .tracking(style.tracking)
            .textCase(style.isUppercase ? .uppercase : nil)
    }
}

extension View {
    /// Applies an LI/* text style (font, tracking, case), scaled with Dynamic Type.
    func liFont(_ style: LIType) -> some View { modifier(LITextStyleModifier(style: style)) }

    /// Direction 2 screen background (Dark by default; the app is dark-only today).
    func liScreen() -> some View {
        background(LI.Colors.bg.ignoresSafeArea())
    }
}

// MARK: - Icons

/// LI/Icon/* (Figma board 4:2). Code uses the SF Symbol equivalents, as the components ask.
enum LIIcon: String, CaseIterable {
    case lock, lockOpen, moon, sun, alarm, desk, focus, creator, watch, shield, phone, calendar
    case timeline, chart, check, close, chevron, plus, warning, info, hand, emergency, gear

    var systemName: String {
        switch self {
        case .lock: return "lock"
        case .lockOpen: return "lock.open"
        case .moon: return "moon"
        case .sun: return "sun.max"
        case .alarm: return "alarm"
        case .desk: return "desktopcomputer"
        case .focus: return "scope"
        case .creator: return "camera.aperture"
        case .watch: return "applewatch"
        case .shield: return "shield"
        case .phone: return "phone"
        case .calendar: return "calendar"
        case .timeline: return "list.bullet"
        case .chart: return "chart.bar"
        case .check: return "checkmark"
        case .close: return "xmark"
        case .chevron: return "chevron.right"
        case .plus: return "plus"
        case .warning: return "exclamationmark.triangle"
        case .info: return "info.circle"
        case .hand: return "hand.raised"
        case .emergency: return "cross.circle"
        case .gear: return "gearshape"
        }
    }
}
