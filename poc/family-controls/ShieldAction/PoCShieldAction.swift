// ShieldAction extension (PoC): handles the shield's two buttons.
// Primary "Back to my commitment" → .close (closes the app / tab).
// Secondary "Emergency access" → clears every PoC store and returns .defer so iOS redraws: this
// validates that a ShieldAction extension can write ManagedSettings stores (device test DT-09).
// The product would add friction and record an override; the PoC just logs it.
import ManagedSettings

final class PoCShieldAction: ShieldActionDelegate {
    override func handle(action: ShieldAction, for application: ApplicationToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(action, target: "app"))
    }

    override func handle(action: ShieldAction, for webDomain: WebDomainToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(action, target: "web domain"))
    }

    override func handle(action: ShieldAction, for category: ActivityCategoryToken,
                         completionHandler: @escaping (ShieldActionResponse) -> Void) {
        completionHandler(respond(action, target: "category"))
    }

    private func respond(_ action: ShieldAction, target: String) -> ShieldActionResponse {
        switch action {
        case .primaryButtonPressed:
            PoCShared.note("shield primary (Back to my commitment) on \(target) → close")
            return .close
        case .secondaryButtonPressed:
            PoCEnforcer.emergencyClearAll(source: "shield secondary on \(target)")
            return .defer
        @unknown default:
            PoCShared.note("shield action \(action) on \(target) (unknown) → none")
            return .none
        }
    }
}
