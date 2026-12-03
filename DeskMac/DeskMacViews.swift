import SwiftUI

struct MenuPanel: View {
    @EnvironmentObject private var s: DeskState

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("WakeLock Desk").font(.headline)
                Spacer()
                PresenceBadge()
            }
            CodeBlock(size: 150)
            Button {
                s.confirmPresence()
            } label: {
                Label("I'm at my desk", systemImage: "hand.raised.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent).tint(.orange).controlSize(.large)
            sessionLine
            Divider()
            Button("Open large code") { WindowController.shared.showCode() }
            Button("Pair iPhone…") { WindowController.shared.showPairing() }
            Toggle("Launch at login", isOn: Binding(get: { s.launchAtLogin }, set: { s.setLaunchAtLogin($0) }))
            Text(statusLine).font(.caption).foregroundStyle(.secondary)
            Divider()
            Button("Quit WakeLock Desk") { NSApp.terminate(nil) }
        }
        .padding(16)
        .frame(width: 320)
    }

    @ViewBuilder private var sessionLine: some View {
        if let a = s.activeSession {
            Label("\(a.label) is running. Scan the code with WakeLock.", systemImage: "alarm.waves.left.and.right.fill")
                .font(.callout).foregroundStyle(.orange)
        } else if let n = s.nextSession {
            Label("Next: \(n.label) · \(n.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))", systemImage: "calendar")
                .font(.callout).foregroundStyle(.secondary)
        }
    }

    private var statusLine: String {
        let contact = s.lastContact.map { "iPhone seen \($0.formatted(.relative(presentation: .named)))" } ?? "iPhone not seen on this network yet"
        return "\(contact) · \(s.serverStatus)"
    }
}

struct PresenceBadge: View {
    @EnvironmentObject private var s: DeskState
    var body: some View {
        let present = PresencePolicy.isPresent(screenLocked: s.locked, idleSeconds: s.idle, confirmedSecondsAgo: s.confirmedSecondsAgo)
        Label(present ? "Active · \(s.idle) s" : "Idle \(s.idle) s", systemImage: "circle.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(present ? .green : .secondary)
            .labelStyle(.titleAndIcon)
    }
}

/// Rotating 6-digit code + QR with a countdown ring.
struct CodeBlock: View {
    @EnvironmentObject private var s: DeskState
    let size: CGFloat

    var body: some View {
        VStack(spacing: 10) {
            Image(nsImage: QR.image(s.codeLink.url.absoluteString, size: size * 2))
                .interpolation(.none).resizable().frame(width: size, height: size)
                .padding(10).background(RoundedRectangle(cornerRadius: 14).fill(.white))
            HStack(spacing: 10) {
                Text(s.code.prefix(3) + " " + s.code.suffix(3))
                    .font(.system(size: size * 0.26, weight: .semibold, design: .rounded).monospacedDigit())
                    .textSelection(.enabled)
                ZStack {
                    Circle().stroke(.quaternary, lineWidth: 3)
                    Circle().trim(from: 0, to: CGFloat(s.secondsLeft) / CGFloat(DeskLock.codeStep))
                        .stroke(.orange, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("\(s.secondsLeft)").font(.caption2.monospacedDigit())
                }
                .frame(width: 26, height: 26)
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct CodeWindow: View {
    @EnvironmentObject private var s: DeskState
    var body: some View {
        VStack(spacing: 22) {
            Text(s.activeSession?.label ?? "Desk Lock").font(.title2.weight(.semibold)).foregroundStyle(.secondary)
            CodeBlock(size: 300)
            Text("Scan with WakeLock to end your alarm").font(.title3)
            Button("I'm at my desk") { s.confirmPresence() }
                .buttonStyle(.borderedProminent).tint(.orange).controlSize(.large)
            Text("If WakeLock is open on the same Wi-Fi, using this Mac or pressing the button ends it automatically.")
                .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center)
            Button("Pair iPhone…") { WindowController.shared.showPairing() }
                .buttonStyle(.link)
        }
        .padding(36)
        .frame(minWidth: 520, minHeight: 640)
    }
}

struct PairingWindow: View {
    @EnvironmentObject private var s: DeskState
    @State private var confirmReset = false

    var body: some View {
        VStack(spacing: 18) {
            Text("Pair your iPhone").font(.title2.weight(.semibold))
            Text("In WakeLock on your iPhone: Settings → Desk Lock → Pair a Mac, then scan this. Or scan it with the Camera app.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary)
            Image(nsImage: QR.image(s.identity.pairing.pairingURL.absoluteString, size: 520))
                .interpolation(.none).resizable().frame(width: 340, height: 340)
                .padding(12).background(RoundedRectangle(cornerRadius: 16).fill(.white))
            Text("This code contains your pairing secret. Don't share it.").font(.caption).foregroundStyle(.orange)
            HStack {
                Button("Copy pairing link") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(s.identity.pairing.pairingURL.absoluteString, forType: .string)
                }
                Button("Reset pairing…", role: .destructive) { confirmReset = true }
            }
        }
        .padding(30)
        .confirmationDialog("Reset pairing? Every paired iPhone will need to pair again.", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { s.resetPairing() }
        }
    }
}
