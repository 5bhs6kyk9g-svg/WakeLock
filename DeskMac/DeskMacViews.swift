import SwiftUI

/// v1.3 "Obsidian" tokens for the Mac app (mirrors WL on iPhone): black, warm ivory ink, muted gold, serif headings.
enum DK {
    static let bg = Color(hex: 0x0A0A0B)
    static let surface = Color(hex: 0x141416)
    static let surface2 = Color(hex: 0x1C1C1F)
    static let hairline = Color.white.opacity(0.08)
    static let ink = Color(hex: 0xF2EFE9)
    static let ink2 = Color(hex: 0xA19D96)
    static let ink3 = Color(hex: 0x7C7872)
    static let accent = Color(hex: 0xE9E1D0)
    static let accentHi = Color(hex: 0xF2EFE9)
    static let success = Color(hex: 0x86AE8A)
    static let missed = Color(hex: 0xC0584A)
    static func serif(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font { .system(size: size, weight: weight, design: .serif) }
}

extension Color {
    init(hex: UInt32) {
        self.init(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

/// Big full-width button. `filled` = solid gold with black text; otherwise gold outline.
struct DeskButton: View {
    let title: String
    let icon: String
    var filled = true
    var height: CGFloat = 44
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: height)
                .foregroundStyle(filled ? Color.black : DK.accent)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(filled ? AnyShapeStyle(LinearGradient(colors: [DK.accentHi, DK.accent], startPoint: .top, endPoint: .bottom))
                                     : AnyShapeStyle(DK.surface2))
                )
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(filled ? Color.clear : DK.accent.opacity(0.6), lineWidth: 1.5))
                .contentShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private struct Eyebrow: View {
    let text: String
    var color: Color = DK.ink3
    var body: some View { Text(text.uppercased()).font(.system(size: 10, weight: .semibold)).tracking(2.2).foregroundStyle(color) }
}

struct MenuPanel: View {
    @EnvironmentObject private var s: DeskState

    /// Never heard from an iPhone: pairing is the first thing to do, so it leads.
    private var needsPairing: Bool { !s.everPaired }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Eyebrow(text: "WakeLock")
                    Text("Desk").font(DK.serif(24)).foregroundStyle(DK.ink)
                }
                Spacer()
                PresenceBadge()
            }

            if needsPairing {
                DeskButton(title: "Pair iPhone", icon: "qrcode.viewfinder", filled: true, height: 52) { WindowController.shared.showPairing() }
                Text("Pair once so WakeLock on your iPhone can end Desk Lock alarms here.")
                    .font(.caption).foregroundStyle(DK.ink2)
            }

            CodeBlock(size: 150)
            ConfirmPresenceButton(height: 44)
            sessionLine

            Rectangle().fill(DK.hairline).frame(height: 1)

            if !needsPairing {
                DeskButton(title: "Pair iPhone", icon: "qrcode.viewfinder", filled: false) { WindowController.shared.showPairing() }
            }
            Button("Open large code") { WindowController.shared.showCode() }.buttonStyle(.plain).font(.callout).foregroundStyle(DK.ink)
            Toggle(isOn: Binding(get: { s.launchAtLogin }, set: { s.setLaunchAtLogin($0) })) {
                Text("Launch at login").font(.callout).foregroundStyle(DK.ink)
            }
            .toggleStyle(.switch).controlSize(.small).tint(DK.accent)
            Text(statusLine).font(.caption).foregroundStyle(DK.ink3)
            Rectangle().fill(DK.hairline).frame(height: 1)
            Button("Quit WakeLock Desk") { NSApp.terminate(nil) }.buttonStyle(.plain).font(.callout).foregroundStyle(DK.ink2)
        }
        .padding(18)
        .frame(width: 330)
        .background(DK.bg)
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var sessionLine: some View {
        if let a = s.activeSession {
            Label("\(a.label) is running. Scan the code with WakeLock.", systemImage: "alarm.waves.left.and.right.fill")
                .font(.callout).foregroundStyle(DK.accent)
        } else if let n = s.nextSession {
            Label("Next: \(n.label) · \(n.start.formatted(.dateTime.weekday(.abbreviated).hour().minute()))", systemImage: "calendar")
                .font(.callout).foregroundStyle(DK.ink2)
        }
    }

    private var statusLine: String {
        let contact = s.lastContact.map { "iPhone seen \($0.formatted(.relative(presentation: .named)))" } ?? "iPhone not seen on this network yet"
        return "\(contact) · \(s.serverStatus)"
    }
}

/// "I'm at my desk" (9 Dec field report: "it does nothing"). Disabled with the reason when a click
/// could not count (not paired yet, no Desk Lock session running); after a click it shows that
/// the confirmation is waiting for the iPhone to ask, then that the iPhone was told.
struct ConfirmPresenceButton: View {
    @EnvironmentObject private var s: DeskState
    var height: CGFloat = 44

    var body: some View {
        let state = s.confirmState
        VStack(spacing: 6) {
            DeskButton(title: title(state), icon: icon(state), filled: state.canConfirm, height: height) {
                if state.canConfirm { s.confirmPresence() }
            }
            .disabled(!state.canConfirm)
            .opacity(state.canConfirm ? 1 : 0.55)
            .accessibilityHint(detail(state))
            Text(detail(state))
                .font(.caption).foregroundStyle(isGood(state) ? DK.success : DK.ink2)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func isGood(_ st: PresencePolicy.ConfirmState) -> Bool {
        switch st { case .confirmed, .delivered: return true; default: return false }
    }

    private func title(_ st: PresencePolicy.ConfirmState) -> String {
        switch st {
        case .confirmed: return "Confirmed · waiting for iPhone"
        case .delivered: return "iPhone told you're here"
        default: return "I'm at my desk"
        }
    }

    private func icon(_ st: PresencePolicy.ConfirmState) -> String {
        switch st {
        case .confirmed: return "checkmark.circle"
        case .delivered: return "checkmark.circle.fill"
        default: return "hand.raised.fill"
        }
    }

    private func detail(_ st: PresencePolicy.ConfirmState) -> String {
        switch st {
        case .needsPairing:
            return "Pair your iPhone first. Until then nothing can use this button."
        case .noSession(let next):
            let n = next.map { " Next: \($0.formatted(.dateTime.weekday(.abbreviated).hour().minute()))." } ?? ""
            return "No Desk Lock session is running, so there's nothing to confirm.\(n)"
        case .ready:
            return "Counts for 2 minutes. WakeLock picks it up when it next asks this Mac (open on the same Wi-Fi, or Stop / At desk on the alarm). Scanning the code always works."
        case .confirmed(let left):
            return "Counts for \(left) s more. Open WakeLock on your iPhone (same Wi-Fi), or press Stop / At desk on the alarm, to end it. Or scan the code."
        case .delivered:
            return "WakeLock on your iPhone was sent a signed \u{201C}present\u{201D}. It ends the session and verifies the alarms are gone."
        }
    }
}

struct PresenceBadge: View {
    @EnvironmentObject private var s: DeskState
    var body: some View {
        let present = PresencePolicy.isPresent(screenLocked: s.locked, idleSeconds: s.idle, confirmedSecondsAgo: s.confirmedSecondsAgo)
        HStack(spacing: 6) {
            Circle().fill(present ? DK.success : DK.ink3).frame(width: 7, height: 7)
            Text(present ? "Active · \(s.idle) s" : "Idle \(s.idle) s")
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(present ? DK.success : DK.ink2)
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(Capsule().fill(DK.surface2))
    }
}

/// Rotating 6-digit code + QR with a countdown ring.
struct CodeBlock: View {
    @EnvironmentObject private var s: DeskState
    let size: CGFloat

    var body: some View {
        VStack(spacing: 12) {
            Image(nsImage: QR.image(s.codeLink.url.absoluteString, size: size * 2))
                .interpolation(.none).resizable().frame(width: size, height: size)
                .padding(10).background(RoundedRectangle(cornerRadius: 14).fill(DK.ink))
            HStack(spacing: 12) {
                Text(s.code.prefix(3) + " " + s.code.suffix(3))
                    .font(.system(size: size * 0.24, weight: .light, design: .serif).monospacedDigit())
                    .foregroundStyle(DK.ink)
                    .textSelection(.enabled)
                ZStack {
                    Circle().stroke(DK.surface2, lineWidth: 3)
                    Circle().trim(from: 0, to: CGFloat(s.secondsLeft) / CGFloat(DeskLock.codeStep))
                        .stroke(DK.accent, style: StrokeStyle(lineWidth: 3, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text("\(s.secondsLeft)").font(.caption2.monospacedDigit()).foregroundStyle(DK.ink2)
                }
                .frame(width: 26, height: 26)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 16)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(DK.surface))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(DK.hairline, lineWidth: 1))
    }
}

struct CodeWindow: View {
    @EnvironmentObject private var s: DeskState
    var body: some View {
        VStack(spacing: 20) {
            VStack(spacing: 6) {
                Eyebrow(text: s.activeSession == nil ? "Desk Lock" : "Running now", color: DK.accent)
                Text(s.activeSession?.label ?? "Get to your desk.").font(DK.serif(30)).foregroundStyle(DK.ink)
            }
            CodeBlock(size: 240)
            Text("Scan with WakeLock to end your alarm").font(DK.serif(18).italic()).foregroundStyle(DK.ink)
            ConfirmPresenceButton(height: 50)
                .frame(maxWidth: 320)
            Text("If WakeLock is open on the same Wi-Fi, using this Mac or pressing the button ends it automatically.")
                .font(.callout).foregroundStyle(DK.ink2).multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: 400)
            DeskButton(title: "Pair iPhone", icon: "qrcode.viewfinder", filled: false, height: 44) { WindowController.shared.showPairing() }
                .frame(maxWidth: 320)
        }
        .padding(36)
        .frame(minWidth: 520, minHeight: 700)
        .background(DK.bg)
        .preferredColorScheme(.dark)
    }
}

struct PairingWindow: View {
    @EnvironmentObject private var s: DeskState
    @State private var confirmReset = false
    @State private var copied = false

    var body: some View {
        VStack(spacing: 18) {
            VStack(spacing: 6) {
                Eyebrow(text: "One-time setup", color: DK.accent)
                Text("Pair your iPhone").font(DK.serif(30)).foregroundStyle(DK.ink)
            }
            Text("On your iPhone open WakeLock → Settings → Pair a Mac, then scan this code. The iPhone Camera works too.")
                .multilineTextAlignment(.center).foregroundStyle(DK.ink2).frame(maxWidth: 400)
            Image(nsImage: QR.image(s.identity.pairing.pairingURL.absoluteString, size: 520))
                .interpolation(.none).resizable().frame(width: 320, height: 320)
                .padding(14).background(RoundedRectangle(cornerRadius: 18).fill(DK.ink))
            Label("This code contains your pairing secret. Don't share it.", systemImage: "lock.fill")
                .font(.caption).foregroundStyle(DK.accent)
            DeskButton(title: copied ? "Copied" : "Copy pairing link", icon: copied ? "checkmark" : "link", filled: false) {
                NSPasteboard.general.clearContents()
                NSPasteboard.general.setString(s.identity.pairing.pairingURL.absoluteString, forType: .string)
                copied = true
            }
            .frame(maxWidth: 320)
            Button("Reset pairing…") { confirmReset = true }
                .buttonStyle(.plain).font(.caption).foregroundStyle(DK.missed)
        }
        .padding(32)
        .frame(minWidth: 520, minHeight: 700)
        .background(DK.bg)
        .preferredColorScheme(.dark)
        .confirmationDialog("Reset pairing? Every paired iPhone will need to pair again.", isPresented: $confirmReset) {
            Button("Reset", role: .destructive) { s.resetPairing() }
        }
    }
}
