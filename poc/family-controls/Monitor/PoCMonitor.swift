// DeviceActivity monitor extension (PoC). iOS calls it at each schedule boundary even when the
// PoC app is not running. It only reads the App Group and writes stores: no UI, no networking,
// small memory (the extension is reported to be killed above ~6 MB).
import DeviceActivity
import Foundation

final class PoCMonitor: DeviceActivityMonitor {
    override func intervalDidStart(for activity: DeviceActivityName) {
        super.intervalDidStart(for: activity)
        switch ActivityNaming.parse(activity.rawValue) {
        case .parent(let id):
            PoCEnforcer.recompute(reason: "start \(activity.rawValue)", forcedActive: [id])
        case .exception(let id):
            // The exception only means something while its parent is active; the planner checks that.
            PoCEnforcer.recompute(reason: "start \(activity.rawValue)", forcedActive: [id])
        case .dummy(let i):
            PoCShared.note("limit probe: dummy \(i) started") // should not happen (scheduled tomorrow)
        case nil:
            PoCShared.note("start of unknown activity \(activity.rawValue), ignored")
        }
    }

    override func intervalDidEnd(for activity: DeviceActivityName) {
        super.intervalDidEnd(for: activity)
        switch ActivityNaming.parse(activity.rawValue) {
        case .parent(let id), .exception(let id):
            PoCEnforcer.recompute(reason: "end \(activity.rawValue)", forcedInactive: [id])
        case .dummy(let i):
            PoCShared.note("limit probe: dummy \(i) ended")
        case nil:
            PoCShared.note("end of unknown activity \(activity.rawValue), ignored")
        }
    }

    override func intervalWillStartWarning(for activity: DeviceActivityName) {
        super.intervalWillStartWarning(for: activity)
        PoCShared.note("warning: \(activity.rawValue) starts soon")
    }
}
