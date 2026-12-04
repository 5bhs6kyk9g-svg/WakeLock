// ShieldConfiguration extension (PoC): the branded shield shown over a blocked app or website.
// iOS asks for a configuration each time it draws the shield; it must return quickly or the
// system shows its default shield. Read-only: it reads the App Group, never writes stores.
import ManagedSettings
import ManagedSettingsUI
import UIKit

final class PoCShieldConfiguration: ShieldConfigurationDataSource {
    static let title = "You chose something more important."
    private let accent = UIColor(red: 1.0, green: 0.42, blue: 0.10, alpha: 1) // #FF6B1A

    override func configuration(shielding application: Application) -> ShieldConfiguration {
        make(name: application.localizedDisplayName, isCreatorApp: isCreator(application.token))
    }

    override func configuration(shielding application: Application, in category: ActivityCategory) -> ShieldConfiguration {
        make(name: application.localizedDisplayName, isCreatorApp: isCreator(application.token))
    }

    override func configuration(shielding webDomain: WebDomain) -> ShieldConfiguration {
        make(name: webDomain.domain, isCreatorApp: isCreator(webDomain.token))
    }

    override func configuration(shielding webDomain: WebDomain, in category: ActivityCategory) -> ShieldConfiguration {
        make(name: webDomain.domain, isCreatorApp: isCreator(webDomain.token))
    }

    private func isCreator(_ token: ApplicationToken?) -> Bool {
        guard let token else { return false }
        return PoCShared.creatorSelection.applicationTokens.contains(token)
    }

    private func isCreator(_ token: WebDomainToken?) -> Bool {
        guard let token else { return false }
        return PoCShared.creatorSelection.webDomainTokens.contains(token)
    }

    private func make(name: String?, isCreatorApp: Bool) -> ShieldConfiguration {
        ShieldConfiguration(
            backgroundBlurStyle: .systemThickMaterialDark,
            backgroundColor: .black,
            icon: UIImage(systemName: "lock.fill"),
            title: ShieldConfiguration.Label(text: Self.title, color: .white),
            subtitle: ShieldConfiguration.Label(text: subtitle(name: name, isCreatorApp: isCreatorApp), color: .lightGray),
            primaryButtonLabel: ShieldConfiguration.Label(text: "Back to my commitment", color: .black),
            primaryButtonBackgroundColor: accent,
            secondaryButtonLabel: ShieldConfiguration.Label(text: "Emergency access", color: .white))
    }

    private func subtitle(name: String?, isCreatorApp: Bool) -> String {
        let what = name ?? "This"
        guard let p = PoCShared.plan else { return "\(what) is part of your commitment." }
        let now = Date()
        let fmt: (Date) -> String = { $0.formatted(date: .omitted, time: .shortened) }
        if isCreatorApp, now < p.creatorStart {
            return "\(what) opens in your Creator window at \(fmt(p.creatorStart))."
        }
        return "\(what) is unavailable until \(fmt(p.workEnd))."
    }
}
