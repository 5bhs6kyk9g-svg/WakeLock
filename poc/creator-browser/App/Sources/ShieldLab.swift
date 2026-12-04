import FamilyControls
import ManagedSettings
import SwiftUI

/// Device test S-1 / S-2 (DEVICE_TESTS.md): does a web-domain restriction applied by
/// THIS app also block THIS app's own WKWebView?
///
/// In production, LOCK IN would shield instagram.com / tiktok.com in Safari while
/// expecting the Creator Browser to keep working. Nothing documented says whether an
/// app's own web view is exempt from the app's own web-domain shield, so the test has
/// to run inside the same app that owns the web view: this one.
///
/// Requires the Family Controls (Development) capability on your team; see README.
/// If you do not have it, delete this file and the entitlements entry; the browser
/// part of the PoC does not depend on it.
struct ShieldLab: View {
    @State private var selection = FamilyActivitySelection()
    @State private var showPicker = false
    @State private var status = "Not authorised"

    private let store = ManagedSettingsStore(named: ManagedSettingsStore.Name("creatorBrowserPoC.shieldLab"))
    private let filterDomains = ["instagram.com", "www.instagram.com", "tiktok.com", "www.tiktok.com"]

    var body: some View {
        List {
            Section {
                Text("Apply a restriction here, then open the Creator Browser and Safari and record what each does. Clear it afterwards.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("1. Authorise") {
                Button("Request Screen Time authorisation (individual)") {
                    Task {
                        do {
                            try await AuthorizationCenter.shared.requestAuthorization(for: .individual)
                            status = "Authorised"
                        } catch {
                            status = "Authorisation failed: \((error as NSError).code)"
                        }
                    }
                }
            }
            Section("2a. Token shield (shield.webDomains)") {
                Button("Pick websites…") { showPicker = true }
                Text("\(selection.webDomainTokens.count) website token(s) selected").font(.footnote)
                Button("Apply token shield") {
                    store.shield.webDomains = selection.webDomainTokens.isEmpty ? nil : selection.webDomainTokens
                    status = "Token shield applied (\(selection.webDomainTokens.count))"
                }
            }
            Section("2b. Filter (webContent.blockedByFilter)") {
                Text(filterDomains.joined(separator: ", ")).font(.footnote.monospaced())
                Button("Apply filter") {
                    let domains = Set(filterDomains.map { WebDomain(domain: $0) })
                    // Signature to confirm on your SDK: FilterPolicy.specific(_:except:).
                    store.webContent.blockedByFilter = .specific(domains, except: [])
                    status = "Filter applied (\(domains.count) domains)"
                }
            }
            Section("3. Clear") {
                Button("Clear all restrictions from this app", role: .destructive) {
                    store.clearAllSettings()
                    status = "Cleared"
                }
            }
            Section("Status") {
                Text(status)
            }
        }
        .navigationTitle("Shield lab")
        .familyActivityPicker(isPresented: $showPicker, selection: $selection)
    }
}
