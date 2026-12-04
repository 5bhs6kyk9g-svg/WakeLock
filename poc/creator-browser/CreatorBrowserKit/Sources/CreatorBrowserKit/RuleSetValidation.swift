import Foundation

extension RuleSet {
    /// Problems that would make the browser misbehave (redirect loops, dead
    /// shortcuts, duplicate ids). An empty array means the set is usable.
    /// Run in unit tests and before accepting any future remotely fetched rules.
    public func validate() -> [String] {
        var problems: [String] = []
        if schemaVersion != Self.supportedSchemaVersion {
            problems.append("schemaVersion \(schemaVersion) is not supported")
        }
        if rulesVersion.trimmingCharacters(in: .whitespaces).isEmpty {
            problems.append("rulesVersion is empty")
        }
        let platformsSeen = platforms.map(\.platform)
        if Set(platformsSeen).count != platformsSeen.count {
            problems.append("a platform appears more than once")
        }
        for p in platforms {
            problems.append(contentsOf: p.validate().map { "\(p.platform.rawValue): \($0)" })
        }
        return problems
    }
}

extension PlatformRules {
    func validate() -> [String] {
        var problems: [String] = []
        let policy = RoutePolicy(rules: self)

        let landing = policy.decide(path: landingPath)
        if landing.action != .allow {
            problems.append("landingPath \(landingPath) does not classify as allow (would loop)")
        }
        for s in shortcuts where policy.decide(path: s.path).action != .allow {
            problems.append("shortcut \(s.id) path \(s.path) is not allowed")
        }
        if shortcuts.contains(where: { $0.path.contains("?") || $0.path.contains("#") }) {
            problems.append("shortcut paths must not contain a query or fragment")
        }

        let routeIDs = routes.map(\.id)
        if Set(routeIDs).count != routeIDs.count { problems.append("duplicate route id") }
        let hideIDs = hideRules.map(\.id)
        if Set(hideIDs).count != hideIDs.count { problems.append("duplicate hide rule id") }

        for r in routes where !r.pattern.hasPrefix("/") {
            problems.append("route \(r.id) pattern must start with /")
        }
        for h in hideRules where h.selector.trimmingCharacters(in: .whitespaces).isEmpty {
            problems.append("hide rule \(h.id) has an empty selector")
        }
        let allHosts = primaryHosts + extraHosts.map(\.host) + ssoHosts
        for h in allHosts where h != h.lowercased() || h.contains("/") || h.contains("*") {
            problems.append("host \(h) must be a lowercase exact host")
        }
        if Set(allHosts).count != allHosts.count {
            problems.append("a host is listed twice (primary/extra/sso must not overlap)")
        }
        let labels = ["[DOC]", "[DOC*]", "[OBS]", "[REPORTED]", "[CONTRA]"]
        let evidence = routes.map { ($0.id, $0.evidence ?? []) } + hideRules.map { ($0.id, $0.evidence ?? []) }
        for (id, entries) in evidence where entries.contains(where: { e in !labels.contains(where: { e.hasPrefix($0) }) }) {
            problems.append("rule \(id) has an evidence entry without a source label")
        }
        if primaryHosts.isEmpty { problems.append("no primary hosts") }
        if defaultAction == .allow {
            problems.append("defaultAction allow fails open: unknown new surfaces would show")
        }
        return problems
    }
}
