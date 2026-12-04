import Foundation

/// The versioned, data-only description of what the Creator Browser allows.
///
/// Everything that will drift when Instagram or TikTok change their sites lives
/// here: route patterns, hosts, shortcuts and element-hiding selectors.
/// It ships in the app bundle (`Resources/DefaultRules.json`). A later version may
/// fetch a newer, signed copy of the same JSON. That is data, never code: we do not
/// download JavaScript (App Review 2.5.2). See README "Updating rules".
public struct RuleSet: Codable, Equatable, Sendable {
    /// Bumped only when the JSON shape changes. The app refuses unknown versions.
    public var schemaVersion: Int
    /// Bumped on every content change, e.g. "2026.12.04-1". Shown on the debug screen.
    public var rulesVersion: String
    public var platforms: [PlatformRules]

    public static let supportedSchemaVersion = 1

    public func rules(for platform: Platform) -> PlatformRules? {
        platforms.first { $0.platform == platform }
    }
}

public struct PlatformRules: Codable, Equatable, Sendable {
    public var platform: Platform
    public var displayName: String
    /// Hosts whose paths are classified with `routes`. Exact, lowercase.
    public var primaryHosts: [String]
    /// Other hosts that belong to the platform and are allowed on every path
    /// with a fixed category (e.g. Accounts Center → settings).
    public var extraHosts: [HostRule]
    /// Third-party identity providers. Navigations to them are blocked with an
    /// explanation, because embedded-webview SSO is refused by Google and
    /// discouraged by Meta (see RESEARCH.md §4).
    public var ssoHosts: [String]
    /// Where to send the user when a route is redirected. Must classify as `.allow`.
    public var landingPath: String
    /// Native toolbar shortcuts. Each path must classify as `.allow`.
    public var shortcuts: [Shortcut]
    /// Ordered: the first matching rule wins.
    public var routes: [RouteRule]
    /// Applies when no rule matches. Should be `.redirect` (fail closed): when the
    /// site adds a new surface we have not seen, it is hidden until we classify it.
    public var defaultAction: RouteAction
    /// First path segments that are never a username. Used by `exceptFirstSegments`
    /// on the profile rule so `/somethingnew/` is not mistaken for a profile.
    public var reservedFirstSegments: [String]
    /// Second layer: CSS selectors hidden with a WKContentRuleList.
    public var hideRules: [HideRule]
    /// The browser mode to start in. Optional; the app falls back to Safari-like
    /// mobile. TikTok needs desktop mode: on a mobile UA, `/tiktokstudio/upload`
    /// redirects to an app-install link (FEASIBILITY.md §2, observed 4 Dec 2026).
    public var defaultUserAgentMode: UserAgentMode?

    public var startPath: String { landingPath }
}

public struct HostRule: Codable, Equatable, Sendable {
    public var host: String
    public var category: RouteCategory
    public var note: String?
}

public struct Shortcut: Codable, Equatable, Sendable, Identifiable {
    public var id: String
    public var title: String
    /// SF Symbol name for the native toolbar.
    public var symbol: String
    public var path: String
}

public struct RouteRule: Codable, Equatable, Sendable {
    public var id: String
    /// Path pattern, see `PathPattern`.
    public var pattern: String
    public var category: RouteCategory
    public var action: RouteAction
    /// If set, the rule does not match when the path's first segment is in
    /// `reservedFirstSegments`. Used for the catch-all profile rule.
    public var exceptReserved: Bool?
    /// `true` once a person has confirmed this route on a real device against the
    /// live site. Everything starts `false`: these are informed guesses.
    public var verified: Bool
    public var note: String?
    /// Sources that support (or contradict) this rule, short of a device test.
    /// Each entry starts with a label: `[DOC]` primary source read, `[DOC*]` primary
    /// source seen only as a search extract, `[OBS]` logged-out page observation,
    /// `[REPORTED]` secondary source, `[CONTRA]` evidence against the rule.
    /// Evidence never sets `verified`; only a logged-in device test does.
    public var evidence: [String]?
}

public struct HideRule: Codable, Equatable, Sendable {
    public var id: String
    /// A CSS selector list. Prefer href / ARIA / data-* attributes over class names:
    /// both sites obfuscate class names and rotate them often.
    public var selector: String
    public var verified: Bool
    public var note: String?
    /// As `RouteRule.evidence`.
    public var evidence: [String]?
}

// MARK: - Loading

public enum RuleSetError: Error, Equatable {
    case missingBundledRules
    case unsupportedSchema(Int)
}

extension RuleSet {
    /// Decodes and checks the schema version. Does not run `validate()`.
    public static func decode(_ data: Data) throws -> RuleSet {
        let set = try JSONDecoder().decode(RuleSet.self, from: data)
        guard set.schemaVersion == supportedSchemaVersion else {
            throw RuleSetError.unsupportedSchema(set.schemaVersion)
        }
        return set
    }

    /// The rules bundled with this build.
    public static func bundled() throws -> RuleSet {
        guard let url = Bundle.module.url(forResource: "DefaultRules", withExtension: "json") else {
            throw RuleSetError.missingBundledRules
        }
        return try decode(Data(contentsOf: url))
    }
}
