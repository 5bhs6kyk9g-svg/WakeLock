// Direction 2 · Desk Lock session screens over the EXISTING engine:
//   12  pending (54:7819)      owner line hero, one countdown, Scan code / Enter code
//   12b scanner (69:3945)      D2DeskScannerSheet (existing QRScanner + engine.endAtDesk)
//   F4  Mac unreachable        the link line + "Enter code" (codes work offline)
//   13  confirmed (54:7914)    "Confirmed on Mac at 4:08." + "Another promise kept." (once)
//   14  missed (54:7995)       the fact, then the next action; no red, no streak copy
// Timing and copy: MoreDesk (pure, tested): 5-min grace, late ≠ missed.
//
// Ending a session is unchanged: code / QR / LAN presence / Emergency override all go through
// AlarmEngine+Desk. The override is the EXISTING OverrideSheet (recorded as an override). Owner
// decision 5 Dec 2026: every emergency hold is 3 s, so OverrideSheet now uses
// HoldPurpose.emergency.seconds (3 s), with a VoiceOver action + confirmation alert.
//
// Presentation:
//  - D2DeskSessionView: the ringing TAKEOVER for a started Desk Lock session (full screen, no
//    tabs) when `D2EngineAdapter.deskTakeoverApplies(engine, now:)`; otherwise the shell keeps
//    the existing Home. It runs the Desk presence loop itself (the tabs' loop isn't running in a
//    takeover). "Minimise to Today" appears ONLY with `UIFlags.deskMinimise` (OFF) and an
//    `onMinimise` closure.
//  - D2DeskTodayCard: the pending / just-missed card for Today (frame 12 before the start, 14).
import SwiftUI
import VisionKit

struct D2DeskSessionView: View {
    /// Shown only when `UIFlags.deskMinimise` is on and this is non-nil.
    var onMinimise: (() -> Void)?
    /// "Back to Today" once the session has ended (the shell releases its takeover latch).
    let onDone: () -> Void

    @EnvironmentObject private var engine: AlarmEngine
    @State private var sessionKey: String?
    @State private var start: Date?
    @State private var scanning = false
    @State private var typing = false
    @State private var overriding = false

    init(onMinimise: (() -> Void)? = nil, onDone: @escaping () -> Void) {
        self.onMinimise = onMinimise
        self.onDone = onDone
    }

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let now = context.date
            let phase = currentPhase(now: now)
            ScrollView {
                VStack(alignment: .leading, spacing: LI.Space.s24) {
                    if let phase {
                        D2DeskHero(phase: phase, macName: engine.pairings.first?.macName)
                        actions(phase)
                    } else {
                        D2DeskHero.ended
                        LIButton("Back to Today", icon: .sun, variant: .secondary, action: onDone)
                    }
                }
                .padding(.horizontal, LI.Space.margin)
                .padding(.top, LI.Space.s48)
                .padding(.bottom, LI.Space.s24)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .liScreen()
        // No BannerView here: the shell (D2RootView) already overlays one above every takeover.
        .sensoryFeedback(.success, trigger: confirmedTrigger)
        .sheet(isPresented: $scanning) { D2DeskScannerSheet(startTyping: false) }
        .sheet(isPresented: $typing) { D2DeskScannerSheet(startTyping: true) }
        .sheet(isPresented: $overriding) { OverrideSheet() }
        .task { await engine.deskPollLoop() }
        .onAppear(perform: capture)
        .onChange(of: engine.activeDesk?.key) { _, _ in capture() }
    }

    /// Remembers the session this screen is for, so its ending can be shown from attendance.
    private func capture() {
        if let d = engine.activeDesk {
            sessionKey = d.key
            start = d.start
        }
    }

    private func currentPhase(now: Date) -> MoreDesk.Phase? {
        if let d = engine.activeDesk, sessionKey == nil || d.key == sessionKey {
            return MoreDesk.livePhase(start: d.start, end: d.end, now: now)
        }
        guard let key = sessionKey, let r = engine.attendance.first(where: { $0.sessionKey == key }) else { return nil }
        return MoreDesk.endedPhase(r)
    }

    private var confirmedTrigger: Bool {
        guard let key = sessionKey else { return false }
        return engine.attendance.contains { $0.sessionKey == key && $0.outcome == .atDesk }
    }

    @ViewBuilder
    private func actions(_ phase: MoreDesk.Phase) -> some View {
        switch phase {
        case .pending, .onTime, .late:
            VStack(spacing: LI.Space.s12) {
                LIButton(engine.pairings.isEmpty ? "Pair your Mac first" : "Scan code at your Mac", icon: .desk) {
                    scanning = true
                }
                .disabled(engine.pairings.isEmpty)
                LIButton("Enter the 6-digit code", variant: .secondary) { typing = true }
                    .disabled(engine.pairings.isEmpty)
                D2DeskLinkLine(link: D2EngineAdapter.deskLink(engine), macNames: engine.pairings.map(\.macName))
                if UIFlags.deskMinimise, let onMinimise {
                    LIButton("Minimise to Today", variant: .ghost, action: onMinimise)
                }
                LITextButton("Emergency", icon: .emergency, tone: .critical) { overriding = true }
                    .accessibilityHint("Ends this Desk Lock without your Mac. Hold 3 seconds. Recorded as an override.")
            }
        case .confirmed, .overridden, .missed:
            LIButton("Back to Today", icon: .sun, variant: .secondary, action: onDone)
        }
    }
}

// MARK: - Hero

struct D2DeskHero: View {
    let phase: MoreDesk.Phase
    let macName: String?

    static var ended: some View {
        VStack(alignment: .leading, spacing: LI.Space.s8) {
            Text("Desk Lock").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            Text("Session ended.").liFont(.titleL).foregroundStyle(LI.Colors.textPrimary)
                .accessibilityAddTraits(.isHeader)
        }
    }

    var body: some View {
        let c = MoreDesk.copy(phase, macName: macName, calendar: .autoupdatingCurrent, style: D2EngineAdapter.clockStyle)
        VStack(alignment: .leading, spacing: LI.Space.s12) {
            HStack(spacing: LI.Space.s8) {
                if case .confirmed = phase {
                    Image(systemName: LIIcon.check.systemName)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(LI.Colors.success)
                        .accessibilityHidden(true)
                }
                Text(c.eyebrow).liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
            }
            // Owner line as display type (Figma: 34 pt Light), scaled with Dynamic Type.
            Text(c.headline)
                .liFont(.titleL)
                .fontWeight(.light)
                .foregroundStyle(LI.Colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityAddTraits(.isHeader)
            if let target = MoreDesk.countdownTarget(phase) {
                LICountdown(target: target, style: .relative, size: .countdownM)
            }
            if let detail = c.detail {
                Text(detail)
                    .liFont(.callout)
                    .foregroundStyle(LI.Colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// The Mac status line under the desk actions (F4 when unreachable).
struct D2DeskLinkLine: View {
    let link: MoreDesk.Link
    let macNames: [String]

    var body: some View {
        let line = MoreDesk.linkLine(link, macNames: macNames)
        HStack(spacing: LI.Space.s8) {
            Image(systemName: icon(line.tone))
                .foregroundStyle(color(line.tone))
                .accessibilityHidden(true)
            Text(line.text)
                .liFont(.callout)
                .foregroundStyle(LI.Colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if link == .checking { ProgressView().controlSize(.small) }
        }
        .padding(LI.Space.s12)
        .frame(minHeight: LI.Space.hit)
        .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface1))
        .accessibilityElement(children: .combine)
    }

    private func icon(_ t: MoreDesk.LinkTone) -> String {
        switch t {
        case .neutral: return LIIcon.desk.systemName
        case .success: return LIIcon.check.systemName
        case .warning: return "wifi.exclamationmark"
        }
    }

    private func color(_ t: MoreDesk.LinkTone) -> Color {
        switch t {
        case .neutral: return LI.Colors.textSecondary
        case .success: return LI.Colors.success
        case .warning: return LI.Colors.warning
        }
    }
}

// MARK: - Scanner (12b)

/// Scan or type the Mac's code. Same rules as the existing DeskScannerSheet: each code works
/// once, 5 wrong codes in a minute lock entry for 30 s (engine). Presentation: sheet.
struct D2DeskScannerSheet: View {
    let startTyping: Bool
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var working = false
    @FocusState private var typing: Bool

    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }
    private var macName: String { engine.pairings.first?.macName ?? "your Mac" }

    var body: some View {
        LISheet("Scan the code on \(macName)", onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                if canScan && !startTyping {
                    QRScanner { text in submit(text, method: .qr) }
                        .frame(height: 320)
                        .clipShape(RoundedRectangle(cornerRadius: LI.Radius.xl, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: LI.Radius.xl, style: .continuous)
                            .strokeBorder(LI.Colors.textPrimary, lineWidth: LI.Stroke.ring))
                        .accessibilityLabel("Camera viewfinder. Point it at the code on \(macName).")
                    Text("WakeLock Desk on \(macName) shows this code. Scanning reads only this code. It confirms on the Mac, not that you're working.")
                        .liFont(.callout)
                        .foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if !canScan {
                    Text("Camera scanning isn't available here. Type the code instead.")
                        .liFont(.callout).foregroundStyle(LI.Colors.textSecondary)
                }
                Text("6-digit code").liFont(.labelCaps).foregroundStyle(LI.Colors.textSecondary)
                TextField("000000", text: $code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.system(size: 34, weight: .semibold).monospacedDigit())
                    .multilineTextAlignment(.center)
                    .focused($typing)
                    .padding(.vertical, LI.Space.s12)
                    .background(RoundedRectangle(cornerRadius: LI.Radius.md, style: .continuous).fill(LI.Colors.surface2))
                    .accessibilityLabel("6-digit code from the Mac's menu bar")
                    .onChange(of: code) { _, v in
                        let d = String(v.filter(\.isNumber).prefix(6))
                        if d != v { code = d }
                        if d.count == 6 { submit(d, method: .code) }
                    }
                Text("The code changes every 30 s and works offline.")
                    .liFont(.caption).foregroundStyle(LI.Colors.textTertiary)
            }
        }
        .overlay(alignment: .bottom) { BannerView() }
        .onAppear { if startTyping || !canScan { typing = true } }
    }

    private func submit(_ text: String, method: AttendanceRecord.Method) {
        guard !working, let link = DeskCodeLink(scanned: text) else { return }
        working = true
        Task {
            let ok = await engine.endAtDesk(link, method: method)
            working = false
            if ok { dismiss() } else { code = "" }
        }
    }
}

// MARK: - Today card (12 before the start, 14 missed)

/// For Today (not a takeover): the next Desk Lock within the hour (pending) or today's missed /
/// late one. Shows nothing otherwise. One notice per miss (it goes once the day ends).
struct D2DeskTodayCard: View {
    let now: Date
    @EnvironmentObject private var engine: AlarmEngine
    @State private var scanning = false

    var body: some View {
        if let phase {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                D2DeskHero(phase: phase, macName: engine.pairings.first?.macName)
                if case .pending = phase {
                    LIButton(engine.pairings.isEmpty ? "Pair your Mac first" : "Scan code at your Mac", icon: .desk) {
                        scanning = true
                    }
                    .disabled(engine.pairings.isEmpty)
                    Text("Confirms by itself when WakeLock is open on the same Wi-Fi and your Mac is unlocked.")
                        .liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(LI.Space.s16)
            .background(RoundedRectangle(cornerRadius: LI.Radius.xl, style: .continuous)
                .strokeBorder(LI.Colors.borderSubtle, lineWidth: LI.Stroke.hairline))
            .sheet(isPresented: $scanning) { D2DeskScannerSheet(startTyping: false) }
        }
    }

    private var phase: MoreDesk.Phase? {
        if let d = engine.activeDesk, d.start > now { return .pending(start: d.start) }
        let cal = Calendar.autoupdatingCurrent
        guard let r = engine.attendance.first(where: {
            $0.category == .work && $0.outcome == .missed && cal.isDate($0.scheduledStart, inSameDayAs: now)
        }) else { return nil }
        return MoreDesk.endedPhase(r)
    }
}

// MARK: - Pinned bar (UIFlags.deskMinimise only)

/// The minimised Desk takeover pinned above the tab bar (ARCHITECTURE A1). Only with
/// `UIFlags.deskMinimise` (OFF until the device test passes). Tap returns to the takeover.
struct D2DeskPinnedBar: View {
    let now: Date
    let restore: () -> Void
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        if UIFlags.deskMinimise, let d = engine.activeDesk {
            Button(action: restore) {
                HStack(spacing: LI.Space.s8) {
                    Image(systemName: LIIcon.desk.systemName).accessibilityHidden(true)
                    Text("Desk Lock · by \(D2Format.time(d.start, calendar: .autoupdatingCurrent, style: D2EngineAdapter.clockStyle))")
                        .liFont(.callout)
                    Spacer(minLength: LI.Space.s8)
                    Text("Pulses continue").liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                }
                .foregroundStyle(LI.Colors.textPrimary)
                .padding(.horizontal, LI.Space.s16)
                .frame(minHeight: 48)
                .background(Capsule().fill(LI.Colors.surface2))
                .overlay(Capsule().strokeBorder(LI.Colors.borderStrong, lineWidth: LI.Stroke.hairline))
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the Desk Lock screen.")
        }
    }
}
