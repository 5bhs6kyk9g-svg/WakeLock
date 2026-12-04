// App-side logic for the debug screen: authorization, selections, scheduling the work block with
// its nested Creator window, the schedule-limit probes, and the app-side recompute fallback.
import Foundation
import FamilyControls
import DeviceActivity
import ManagedSettings

@MainActor
final class PoCModel: ObservableObject {
    @Published var status: AuthorizationStatus = AuthorizationCenter.shared.authorizationStatus
    @Published var work: FamilyActivitySelection = PoCShared.workSelection
    @Published var creator: FamilyActivitySelection = PoCShared.creatorSelection
    @Published var plan: PoCShared.Plan? = PoCShared.plan
    @Published var log: [String] = PoCShared.logLines
    @Published var lastMessage = ""
    @Published var otherOn = PoCShared.otherCommitmentOn
    @Published var webFilterOn = PoCShared.webFilterOn

    // Schedule parameters (minutes). Defaults: work starts in 2 min and lasts 4 h; the Creator
    // window opens 10 min into it and lasts 15 min.
    @Published var startInMinutes = 2
    @Published var workMinutes = 240
    @Published var creatorOffsetMinutes = 10
    @Published var creatorMinutes = 15

    private let center = DeviceActivityCenter()
    var isProvisioned: Bool { PoCShared.defaults != nil }

    var monitoredNames: [String] { center.activities.map(\.rawValue).sorted() }

    func foreground() {
        status = AuthorizationCenter.shared.authorizationStatus
        let t = PoCShared.checkAuthorization(source: "app foreground")
        if t == .revoked {
            lastMessage = "Screen Time access was REVOKED. Tokens are void: re-authorize and re-pick apps."
        }
        PoCEnforcer.recompute(reason: "app foreground")
        reload()
    }

    func reload() {
        plan = PoCShared.plan
        log = PoCShared.logLines
        otherOn = PoCShared.otherCommitmentOn
        webFilterOn = PoCShared.webFilterOn
    }

    func requestAuthorization() async {
        guard isProvisioned else { lastMessage = "App Group missing: this build isn't signed with the PoC entitlements."; return }
        do {
            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
            lastMessage = "Authorization request finished."
        } catch {
            lastMessage = "Authorization failed: \(error)"
            PoCShared.note("authorization error: \(error)")
        }
        status = AuthorizationCenter.shared.authorizationStatus
        PoCShared.checkAuthorization(source: "request")
        reload()
    }

    func saveSelections() {
        PoCShared.workSelection = work
        PoCShared.creatorSelection = creator
        PoCShared.note("selections saved: work apps=\(work.applicationTokens.count) cats=\(work.categoryTokens.count) web=\(work.webDomainTokens.count); creator apps=\(creator.applicationTokens.count) web=\(creator.webDomainTokens.count)")
        PoCEnforcer.recompute(reason: "selection saved")
        reload()
    }

    /// Registers two one-off activities: the parent (work block) and the nested exception
    /// (Creator window), then recomputes immediately.
    func startSchedule() {
        stopPlanActivities()
        let cal = Calendar.current
        let ws = Date().addingTimeInterval(Double(startInMinutes) * 60)
        let we = ws.addingTimeInterval(Double(workMinutes) * 60)
        let cs = ws.addingTimeInterval(Double(creatorOffsetMinutes) * 60)
        let ce = cs.addingTimeInterval(Double(creatorMinutes) * 60)
        let p = PoCShared.Plan(workStart: ws, workEnd: we, creatorStart: cs, creatorEnd: ce)

        let parent = ParentBlock(id: PoCShared.workID, interval: WindowInterval(start: ws, end: we),
                                 shields: PoCEnforcer.spec(from: work))
        let exc = NestedException<ApplicationToken, WebDomainToken>(
            id: PoCShared.creatorID, parentID: PoCShared.workID, interval: WindowInterval(start: cs, end: ce),
            allowApps: creator.applicationTokens, allowWeb: creator.webDomainTokens)
        let issues = NestedShieldPlanner.validate(parent: parent, exceptions: [exc])
        if !issues.isEmpty { PoCShared.note("plan issues (our rules; still trying iOS): \(issues)") }

        PoCShared.plan = p
        var msgs: [String] = []
        for (name, s, e) in [(ActivityNaming.parentActivity(PoCShared.workID), ws, we),
                             (ActivityNaming.exceptionActivity(PoCShared.creatorID), cs, ce)] {
            let sched = DeviceActivitySchedule(intervalStart: ScheduleRules.oneOffComponents(s, calendar: cal),
                                               intervalEnd: ScheduleRules.oneOffComponents(e, calendar: cal),
                                               repeats: false)
            do {
                try center.startMonitoring(DeviceActivityName(name), during: sched)
                msgs.append("\(name) OK")
            } catch {
                msgs.append("\(name) FAILED: \(error)")
            }
        }
        PoCShared.note("schedule: work \(fmt(ws))–\(fmt(we)), creator \(fmt(cs))–\(fmt(ce)); " + msgs.joined(separator: "; "))
        lastMessage = msgs.joined(separator: "\n")
        PoCEnforcer.recompute(reason: "schedule started")
        reload()
    }

    func stopPlanActivities() {
        let mine = center.activities.filter {
            if case .parent = ActivityNaming.parse($0.rawValue) { return true }
            if case .exception = ActivityNaming.parse($0.rawValue) { return true }
            return false
        }
        if !mine.isEmpty { center.stopMonitoring(mine) }
    }

    func stopAll() {
        stopPlanActivities()
        PoCShared.plan = nil
        PoCEnforcer.recompute(reason: "stop all")
        lastMessage = "Plan activities stopped; work store cleared."
        reload()
    }

    func recomputeNow() {
        PoCEnforcer.recompute(reason: "manual")
        reload()
    }

    func setOther(_ on: Bool) {
        PoCShared.otherCommitmentOn = on
        PoCEnforcer.recompute(reason: "other commitment \(on ? "on" : "off")")
        reload()
    }

    func setWebFilter(_ on: Bool) {
        PoCShared.webFilterOn = on
        PoCEnforcer.recompute(reason: "web filter \(on ? "on" : "off")")
        reload()
    }

    // MARK: Limit probes (DT-06, DT-07)

    /// Registers dummy 15-min activities tomorrow until iOS refuses one, and reports the count.
    func probeActivityLimit(upTo n: Int = 25) {
        clearDummies()
        let cal = Calendar.current
        let base = cal.startOfDay(for: Date()).addingTimeInterval(86_400 + 3 * 3600) // tomorrow 03:00
        var ok = 0
        var failure = ""
        for i in 0..<n {
            let s = base.addingTimeInterval(Double(i) * 20 * 60)
            let sched = DeviceActivitySchedule(intervalStart: ScheduleRules.oneOffComponents(s, calendar: cal),
                                               intervalEnd: ScheduleRules.oneOffComponents(s.addingTimeInterval(15 * 60), calendar: cal),
                                               repeats: false)
            do {
                try center.startMonitoring(DeviceActivityName(ActivityNaming.dummyActivity(i)), during: sched)
                ok += 1
            } catch {
                failure = "dummy \(i) refused: \(error)"
                break
            }
        }
        let total = center.activities.count
        lastMessage = "Registered \(ok) dummies; total monitored now \(total). \(failure)"
        PoCShared.note("LIMIT probe: " + lastMessage)
        reload()
    }

    func clearDummies() {
        let d = center.activities.filter { if case .dummy = ActivityNaming.parse($0.rawValue) { return true }; return false }
        if !d.isEmpty { center.stopMonitoring(d) }
    }

    /// Tries a schedule of `minutes` length tomorrow and reports whether iOS accepts it.
    func probeMinimum(minutes: Int) {
        let cal = Calendar.current
        let s = cal.startOfDay(for: Date()).addingTimeInterval(86_400 + 2 * 3600)
        let name = DeviceActivityName("poc.min.\(minutes)")
        let sched = DeviceActivitySchedule(intervalStart: ScheduleRules.oneOffComponents(s, calendar: cal),
                                           intervalEnd: ScheduleRules.oneOffComponents(s.addingTimeInterval(Double(minutes) * 60), calendar: cal),
                                           repeats: false)
        do {
            try center.startMonitoring(name, during: sched)
            lastMessage = "\(minutes)-min schedule ACCEPTED"
            center.stopMonitoring([name])
        } catch {
            lastMessage = "\(minutes)-min schedule REFUSED: \(error)"
        }
        PoCShared.note("MIN probe: " + lastMessage)
        reload()
    }

    func clearLog() { PoCShared.clearLog(); reload() }

    private func fmt(_ d: Date) -> String { d.formatted(date: .omitted, time: .standard) }
}
