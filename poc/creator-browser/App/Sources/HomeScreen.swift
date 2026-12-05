import CreatorBrowserKit
import SwiftUI

struct HomeScreen: View {
    @EnvironmentObject private var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Publish, reply and manage your posts without the feeds. Sign in happens on the platform's own page. This app never reads your password, cookies or messages, and nothing leaves your phone.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Restrictions") {
                    Picker("Profile", selection: $model.preset) {
                        ForEach(RestrictionProfile.Preset.allCases, id: \.self) { preset in
                            Text(preset.rawValue).tag(preset)
                        }
                    }
                    Text("publishOnly: composer only. messagesOnly: inbox and shared posts. creator: publish, messages, comments, notifications (no profile browsing). full: everything the rules allow. All but full end the session after 15 minutes. Moving from post to post is capped in every profile.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                ForEach(Platform.allCases, id: \.self) { platform in
                    Section(model.ruleSet?.rules(for: platform)?.displayName ?? platform.rawValue) {
                        Button("Open") { model.open(platform) }
                            .disabled(!model.ruleSetProblems.isEmpty)

                        Picker("Browser mode", selection: binding(for: platform)) {
                            ForEach(UserAgentMode.allCases, id: \.self) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }

                        Button("Sign out and delete website data", role: .destructive) {
                            Task { await model.signOutAndDeleteData(platform) }
                        }
                    }
                }

                Section("Screen Time interaction") {
                    NavigationLink("Shield lab (tests S-1, S-2)") { ShieldLab() }
                }

                Section("Proof of concept") {
                    LabeledContent("Rules version", value: model.ruleSet?.rulesVersion ?? "none")
                    if model.ruleSetProblems.isEmpty {
                        Label("Rules valid", systemImage: "checkmark.seal")
                    } else {
                        ForEach(model.ruleSetProblems, id: \.self) { problem in
                            Label(problem, systemImage: "exclamationmark.triangle")
                                .font(.footnote)
                        }
                    }
                    if let message = model.statusMessage {
                        Text(message).font(.footnote)
                    }
                }
            }
            .navigationTitle("Creator Browser PoC")
        }
        .fullScreenCover(item: Binding(
            get: { model.activeBrowser.map(BrowserSession.init) },
            set: { if $0 == nil { model.close() } }
        )) { session in
            BrowserScreen(controller: session.controller) { model.close() }
        }
    }

    private func binding(for platform: Platform) -> Binding<UserAgentMode> {
        Binding(
            get: { model.userAgentModes[platform] ?? .safariMobile },
            set: { model.userAgentModes[platform] = $0 }
        )
    }
}

/// Identifiable wrapper so `fullScreenCover(item:)` can present the controller.
struct BrowserSession: Identifiable {
    let controller: BrowserController
    var id: ObjectIdentifier { ObjectIdentifier(controller) }
}
