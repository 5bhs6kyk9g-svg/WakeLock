// Direction 2 · Desk Lock configuration (D1 10 · 54:7682) and Mac pairing (D1 11 · 54:7766).
// Thin views over the EXISTING Desk Lock: schedules are WakeSchedule with `endMode == .desk`
// and are edited in the existing ScheduleEditorView; pairing goes through `engine.pair(with:
// confirmed:)` (refused during a session), unpairing through `engine.unpair`, the connection
// check through `engine.checkMacs`. Nothing about how a session ends changes.
//
// Presentation: pushed (Settings › Commitment defaults › Desk Lock, or Readiness › Mac pairing).
// "Start Deep Work on arrival" from frame 10 is NOT shown: it needs the Day engine
// (UIFlags.focusCommitments).
import SwiftUI
import VisionKit

struct D2DeskSettingsView: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var editing: WakeSchedule?
    @State private var adding = false
    @State private var pairing = false
    @State private var unpairing: DeskPairing?
    @State private var checking = false

    var body: some View {
        MorePageScroll {
            times
            macs
            proof
            MoreGroup("Record") {
                NavigationLink { AttendanceView() } label: {
                    MoreRow(title: "Attendance",
                            value: engine.deskStreak > 0 ? "\(engine.deskStreak) in a row" : "\(engine.attendance.filter { $0.category == .work }.count) sessions")
                }
                .buttonStyle(.plain)
                Button { Task { await engine.runQuickTest(desk: true) } } label: {
                    MoreRow(title: "Test Desk Lock", caption: "Silent pulses in 15 s. End them with the code on your Mac.",
                            showsChevron: false, divider: false)
                }
                .buttonStyle(.plain)
            }
            MoreNote(text: "Desk Lock sessions end only with proof from your Mac: scan or type the code from the WakeLock Desk menu-bar app, or keep WakeLock open on the same Wi-Fi and use your Mac. It confirms on the Mac, not that you're working.")
        }
        .morePage("Desk Lock")
        .sheet(item: $editing) { s in ScheduleEditorView(schedule: s, isNew: false) }
        .sheet(isPresented: $adding) {
            ScheduleEditorView(schedule: WakeSchedule(hour: 9, minute: 0, days: Weekday.weekdays, endMode: .desk), isNew: true)
        }
        .sheet(isPresented: $pairing) { D2MacPairingSheet() }
        .confirmationDialog("Unpair \(unpairing?.macName ?? "this Mac")?",
                            isPresented: Binding(get: { unpairing != nil }, set: { if !$0 { unpairing = nil } }),
                            titleVisibility: .visible, presenting: unpairing) { p in
            Button("Unpair", role: .destructive) { engine.unpair(p.macID); unpairing = nil }
            Button("Cancel", role: .cancel) { unpairing = nil }
        } message: { _ in
            Text("Its codes will no longer end your Desk Lock sessions.")
        }
    }

    // MARK: Times (frame 10 "AT DESK BY")

    private var deskSchedules: [WakeSchedule] {
        engine.schedules.filter(\.isDesk).sorted { $0.time < $1.time }
    }

    private var times: some View {
        MoreGroup("At desk by") {
            ForEach(deskSchedules) { s in
                Button { editing = s } label: {
                    MoreRow(title: D2Format.time(minuteOfDay: s.time.minutes, style: D2EngineAdapter.clockStyle),
                            caption: [s.label.isEmpty ? nil : s.label, s.repeatDescription].compactMap { $0 }.joined(separator: D2Format.separator),
                            value: s.isEnabled ? "On" : "Off")
                }
                .buttonStyle(.plain)
                .accessibilityHint("Edit this Desk Lock.")
            }
            Button { adding = true } label: {
                MoreRow(title: "Add Desk Lock", icon: .plus, showsChevron: false, divider: false)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: Macs (frame 11 entry)

    private var macs: some View {
        MoreGroup("Mac") {
            ForEach(engine.pairings) { p in
                MoreRow(title: p.macName, caption: "Checked only at desk time", value: linkText, icon: .desk,
                        showsChevron: false)
            }
            Button { pairing = true } label: {
                MoreRow(title: engine.pairings.isEmpty ? "Pair a Mac" : "Pair another Mac", icon: .plus,
                        showsChevron: false, divider: !engine.pairings.isEmpty)
            }
            .buttonStyle(.plain)
            if !engine.pairings.isEmpty {
                Button {
                    checking = true
                    Task { await engine.checkMacs(reason: "manual", endIfPresent: false); checking = false }
                } label: {
                    MoreRow(title: checking ? "Checking…" : "Check Mac connection", showsChevron: false)
                }
                .buttonStyle(.plain)
                .disabled(checking)
                ForEach(engine.pairings) { p in
                    Button { unpairing = p } label: {
                        MoreRow(title: "Unpair \(p.macName)", titleTone: .critical, showsChevron: false,
                                divider: p.id != engine.pairings.last?.id)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var linkText: String? {
        switch engine.deskLink {
        case .present: return "Confirmed"
        case .notPresent: return "Reachable"
        case .unreachable: return "Not on network"
        case .checking: return "Checking"
        case .idle: return nil
        }
    }

    // MARK: Proof (read-only facts, frame 10)

    private var proof: some View {
        MoreGroup("Proof") {
            ForEach(Array(MoreDesk.proofLines.enumerated()), id: \.offset) { i, line in
                MoreRow(title: line.title, caption: line.detail, showsChevron: false,
                        divider: i < MoreDesk.proofLines.count - 1)
            }
        }
    }
}

// MARK: - Mac pairing (frame 11)

/// Pair a Mac: step list + camera scanner + "Paste a pairing link instead". Uses the existing
/// `engine.pair(with:confirmed: true)` (an in-app scan is the confirmation, as in v1.2).
/// Presentation: sheet.
struct D2MacPairingSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    @State private var showPaste = false

    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        LISheet("Pair a Mac", subtitle: "Pairing shares one secret between this iPhone and that Mac. No account, no server.",
                onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: LI.Space.s16) {
                step(1, "Open WakeLock Desk on your Mac", "Menu bar → Pair iPhone…")
                step(2, "Scan the code on the Mac", canScan ? nil : "Camera scanning isn't available here. Paste the pairing link instead.")
                if canScan {
                    QRScanner { text in tryPair(text) }
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: LI.Radius.lg, style: .continuous)
                            .strokeBorder(LI.Colors.borderStrong, lineWidth: LI.Stroke.control))
                        .accessibilityLabel("Camera viewfinder. Point it at the pairing code on your Mac.")
                }
                step(3, "Allow Local Network", "Optional. Without it, only codes work.")
                MoreNote(text: "Pairing is refused while a Desk Lock session is running. You can also scan the Mac's code with the Camera app.")
                if showPaste || !canScan {
                    TextField("wakelock://pair?…", text: $pasted, axis: .vertical)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .liFont(.callout)
                        .padding(LI.Space.s12)
                        .background(RoundedRectangle(cornerRadius: LI.Radius.sm, style: .continuous).fill(LI.Colors.surface2))
                        .accessibilityLabel("Pairing link")
                    LIButton("Pair", icon: .desk, variant: .secondary) { tryPair(pasted) }
                        .disabled(pasted.isEmpty)
                } else {
                    LITextButton("Paste a pairing link instead") { showPaste = true }
                }
            }
        }
        .overlay(alignment: .top) { BannerView() }
    }

    private func step(_ n: Int, _ title: String, _ detail: String?) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: LI.Space.s12) {
            Text("\(n)")
                .liFont(.headline)
                .foregroundStyle(LI.Colors.textPrimary)
                .frame(width: 28, height: 28)
                .background(Circle().strokeBorder(LI.Colors.borderStrong, lineWidth: LI.Stroke.hairline))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: LI.Space.s2) {
                Text(title).liFont(.body).foregroundStyle(LI.Colors.textPrimary)
                if let detail {
                    Text(detail).liFont(.caption).foregroundStyle(LI.Colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Step \(n). \(title). \(detail ?? "")")
    }

    private func tryPair(_ text: String) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        if engine.pair(with: url, confirmed: true) { dismiss() }
    }
}
