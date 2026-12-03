// Deep links that bring Home to the front: the alarm Live Activity (wakelock://ringing) and the
// bedtime countdown (wakelock://home). Everything else still goes to AlarmEngine.handle(url:)
// (Desk Lock pairing and codes).
import SwiftUI

@MainActor
final class AppRouter: ObservableObject {
    static let shared = AppRouter()

    /// Bumped to ask Home to close Settings, editors and sheets so the ringing Home (with
    /// "Hold to end · I'M UP") or tonight's dial is what the person sees.
    @Published private(set) var homeRequest = 0

    /// True when the URL was a Home link and has been handled.
    func handle(_ url: URL) -> Bool {
        guard url.scheme == "wakelock", url.host == "ringing" || url.host == "home" else { return false }
        DiagnosticLog.shared.log("Opened from Live Activity (\(url.host ?? ""))")
        showHome()
        return true
    }

    func showHome() { homeRequest += 1 }
}
