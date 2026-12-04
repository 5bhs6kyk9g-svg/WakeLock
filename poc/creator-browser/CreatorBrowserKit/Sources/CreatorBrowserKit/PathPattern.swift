import Foundation

/// Normalises a URL path so that patterns can be matched predictably.
///
/// - lowercased (Instagram and TikTok paths are case-insensitive in practice)
/// - query and fragment removed if a raw string containing them is passed
/// - repeated slashes collapsed, `.` segments dropped, `..` resolved
/// - trailing slash removed (except for the root)
public enum RoutePath {
    public static func normalize(_ raw: String) -> String {
        var path = raw
        if let cut = path.firstIndex(where: { $0 == "?" || $0 == "#" }) {
            path = String(path[..<cut])
        }
        path = path.removingPercentEncoding ?? path
        var stack: [String] = []
        for segment in path.lowercased().split(separator: "/", omittingEmptySubsequences: true) {
            switch segment {
            case ".": continue
            case "..": _ = stack.popLast()
            default: stack.append(String(segment))
            }
        }
        return "/" + stack.joined(separator: "/")
    }

    public static func segments(_ normalized: String) -> [Substring] {
        normalized.split(separator: "/", omittingEmptySubsequences: true)
    }
}

/// A small, deterministic path pattern language (no regular expressions, so the
/// behaviour is identical on every platform and easy to read in JSON).
///
/// - Patterns are matched against a normalised path, segment by segment.
/// - `/` matches only the root.
/// - `*` as a whole segment matches exactly one segment.
/// - `**` as a whole segment matches zero or more segments.
/// - `*` inside a segment is a wildcard within that segment, e.g. `@*` matches `@alice`.
/// - Literal segments are compared after lowercasing.
/// - A trailing slash in the pattern is ignored.
///
/// Examples: `/direct/t/*`, `/explore/**`, `/@*/video/*`, `/*/reels`.
public struct PathPattern: Equatable, Sendable {
    public let source: String
    private let parts: [String]

    public init(_ source: String) {
        self.source = source
        self.parts = RoutePath.normalize(source)
            .split(separator: "/", omittingEmptySubsequences: true)
            .map(String.init)
    }

    public func matches(normalizedPath: String) -> Bool {
        let segs = RoutePath.segments(normalizedPath).map(String.init)
        return Self.match(parts[...], segs[...])
    }

    private static func match(_ p: ArraySlice<String>, _ s: ArraySlice<String>) -> Bool {
        guard let head = p.first else { return s.isEmpty }
        if head == "**" {
            let rest = p.dropFirst()
            if rest.isEmpty { return true }
            var i = s.startIndex
            while i <= s.endIndex {
                if match(rest, s[i...]) { return true }
                i += 1
            }
            return false
        }
        guard let first = s.first else { return false }
        guard segmentMatches(head, first) else { return false }
        return match(p.dropFirst(), s.dropFirst())
    }

    /// Glob within one segment: `*` matches any run of characters (including none).
    static func segmentMatches(_ pattern: String, _ segment: String) -> Bool {
        if pattern == "*" { return !segment.isEmpty }
        if !pattern.contains("*") { return pattern == segment }
        let p = Array(pattern), s = Array(segment)
        var pi = 0, si = 0, star = -1, mark = 0
        while si < s.count {
            if pi < p.count && p[pi] != "*" && p[pi] == s[si] {
                pi += 1; si += 1
            } else if pi < p.count && p[pi] == "*" {
                star = pi; mark = si; pi += 1
            } else if star >= 0 {
                pi = star + 1; mark += 1; si = mark
            } else {
                return false
            }
        }
        while pi < p.count && p[pi] == "*" { pi += 1 }
        return pi == p.count
    }
}
