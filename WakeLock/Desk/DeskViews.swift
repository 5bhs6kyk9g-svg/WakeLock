// Desk Lock screens. Functional MVP UI on the Signature tokens (DesignSystem.swift); the production
// design is pending the owner's Figma approval (docs/V1_2_INTEGRATION.md).
import SwiftUI
import VisionKit

// MARK: - Home panel while a Desk Lock session is active

struct DeskEndPanel: View {
    @EnvironmentObject private var engine: AlarmEngine
    let now: Date
    @State private var scanning = false
    @State private var overriding = false

    var body: some View {
        VStack(spacing: 12) {
            Button { scanning = true } label: {
                Label("Scan Mac code", systemImage: "qrcode.viewfinder")
            }
            .buttonStyle(WLButtonStyle(kind: .primary))
            .sensoryFeedback(.success, trigger: engine.banner)
            Text(engine.pairings.isEmpty ? "Pair your Mac in Settings › Desk Lock first" : "Or type the 6-digit code")
                .font(.footnote.weight(.medium))
                .foregroundStyle(Color.textTertiary)

            macRow

            QuietTextButton(title: "Emergency override", color: .statusCritical) { overriding = true }
        }
        .sheet(isPresented: $scanning) { DeskScannerSheet() }
        .sheet(isPresented: $overriding) { OverrideSheet() }
    }

    @ViewBuilder
    private var macRow: some View {
        let (icon, color, text) = linkInfo
        HStack(spacing: 10) {
            Image(systemName: icon).foregroundStyle(color)
            Text(text).font(.subheadline).foregroundStyle(Color.textSecondary).lineLimit(2)
            Spacer(minLength: 0)
            if case .checking = engine.deskLink { ProgressView().controlSize(.small) }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.bgRaised))
    }

    private var linkInfo: (String, Color, String) {
        if engine.pairings.isEmpty { return ("desktopcomputer.trianglebadge.exclamationmark", .statusCritical, "No Mac paired. Use Emergency override, then pair one in Settings.") }
        let name = engine.pairings.map(\.macName).joined(separator: ", ")
        switch engine.deskLink {
        case .idle, .checking: return ("desktopcomputer", .textSecondary, "\(name) · checking…")
        case .present(let n): return ("checkmark.circle.fill", .statusArmed, "\(n) confirmed you're there")
        case .notPresent(let why): return ("desktopcomputer", .statusWarning, "Waiting for you · \(why)")
        case .unreachable: return ("wifi.exclamationmark", .textSecondary, "\(name) not on this network · scan its code instead")
        }
    }
}

// MARK: - Scanner / code entry

struct DeskScannerSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var code = ""
    @State private var working = false
    @FocusState private var typing: Bool

    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                if canScan {
                    QRScanner { text in submit(text, method: .qr) }
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(Color.ember, lineWidth: 3))
                        .frame(maxHeight: 380)
                    Text("Scan the code on your Mac").font(.headline)
                } else {
                    Label("Camera scanning isn't available here. Type the code instead.", systemImage: "camera.badge.ellipsis")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                VStack(spacing: 10) {
                    TextField("6-digit code", text: $code)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .font(.system(size: 34, weight: .semibold, design: .rounded).monospacedDigit())
                        .multilineTextAlignment(.center)
                        .focused($typing)
                        .padding(.vertical, 10)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.bgElevated))
                        .onChange(of: code) { _, v in
                            let d = String(v.filter(\.isNumber).prefix(6))
                            if d != v { code = d }
                            if d.count == 6 { submit(d, method: .code) }
                        }
                }
                Spacer(minLength: 0)
            }
            .padding(20)
            .navigationTitle("At your desk?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .overlay(alignment: .bottom) { BannerView() }
            .onAppear { if !canScan { typing = true } }
        }
        .wlSheet()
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

/// QR-only DataScanner wrapper. Calls `onCode` with each new payload.
struct QRScanner: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let vc = DataScannerViewController(recognizedDataTypes: [.barcode(symbologies: [.qr])],
                                           qualityLevel: .fast, isHighlightingEnabled: true)
        vc.delegate = context.coordinator
        try? vc.startScanning()
        return vc
    }

    func updateUIViewController(_ vc: DataScannerViewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }
        func dataScanner(_ s: DataScannerViewController, didAdd items: [RecognizedItem], allItems: [RecognizedItem]) {
            for case .barcode(let b) in items { if let p = b.payloadStringValue { onCode(p) } }
        }
    }
}

// MARK: - Emergency override

struct OverrideSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    /// The session this sheet was opened for; the override never ends a different one.
    @State private var key: String?
    @State private var progress: CGFloat = 0
    @State private var holding = false
    /// VoiceOver / Switch Control can't hold: the named action asks for a confirmation first.
    @State private var confirmAccessible = false
    /// Owner decision 5 Dec 2026: every emergency hold is 3 s (was 5 s here). I'M UP stays 5 s.
    static let holdSeconds: Double = HoldPurpose.emergency.seconds

    var body: some View {
        VStack(spacing: 22) {
            GlyphCircle(icon: "exclamationmark.triangle.fill", tint: .statusWarning, filled: true).padding(.top, 24)
            Text("Emergency override").font(.title2.weight(.bold)).foregroundStyle(Color.textPrimary)
            Text("Ends this session without your Mac. It's recorded in your attendance and breaks your streak. Use it if your Mac is unavailable or you're not able to get to your desk.")
                .font(.subheadline).foregroundStyle(Color.textSecondary).multilineTextAlignment(.center)
            ZStack {
                Circle().stroke(Color.bgElevated, lineWidth: 10)
                Circle().trim(from: 0, to: progress).stroke(Color.statusCritical, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Text(holding ? "Keep holding" : "Hold to override").font(.headline).multilineTextAlignment(.center).padding(24)
            }
            .frame(width: 180, height: 180)
            .contentShape(Circle())
            .onLongPressGesture(minimumDuration: Self.holdSeconds, maximumDistance: 60) {
                Task { await engine.emergencyOverride(expectKey: key); dismiss() }
            } onPressingChanged: { pressing in
                holding = pressing
                withAnimation(pressing ? .linear(duration: Self.holdSeconds) : .easeOut(duration: 0.2)) { progress = pressing ? 1 : 0 }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Emergency override")
            .accessibilityHint("Touch and hold for \(Int(Self.holdSeconds)) seconds, or use the Override now action.")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { confirmAccessible = true }
            .accessibilityAction(named: "Override now") { confirmAccessible = true }
            .alert("Override this Desk Lock?", isPresented: $confirmAccessible) {
                Button("Override now", role: .destructive) { Task { await engine.emergencyOverride(expectKey: key); dismiss() } }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Ends this session without your Mac. It's recorded as an override and breaks your streak.")
            }
            Text(holding ? "Release now to cancel." : "Hold for \(Int(Self.holdSeconds)) seconds. Release to cancel.")
                .font(.footnote).foregroundStyle(Color.textTertiary)
                .accessibilityHidden(true)
            QuietTextButton(title: "Cancel") { dismiss() }.padding(.bottom, 8)
        }
        .padding(.horizontal, WL.margin)
        .presentationDetents([.medium, .large])
        .wlSheet()
        .onAppear { key = engine.activeDesk?.key }
    }
}

// MARK: - Settings: pairing + attendance

struct DeskSettingsSection: View {
    @EnvironmentObject private var engine: AlarmEngine
    @State private var pairing = false

    var body: some View {
        Section {
            ForEach(engine.pairings) { p in
                HStack {
                    Label(p.macName, systemImage: "desktopcomputer")
                    Spacer()
                    linkBadge
                }
                .swipeActions { Button("Unpair", role: .destructive) { engine.unpair(p.macID) } }
            }
            Button(engine.pairings.isEmpty ? "Pair a Mac" : "Pair another Mac") { pairing = true }
            if !engine.pairings.isEmpty {
                Button("Check Mac connection") { Task { await engine.checkMacs(reason: "manual", endIfPresent: false) } }
            }
            NavigationLink { AttendanceView() } label: {
                LabeledContent("Attendance", value: engine.deskStreak > 0 ? "\(engine.deskStreak) in a row" : "\(engine.attendance.count) sessions")
            }
            Button("Run Desk Lock Test") { Task { await engine.runQuickTest(desk: true) } }
        } header: {
            Text("Desk Lock")
        } footer: {
            Text("Desk Lock sessions end only when you're at your Mac: scan or type the code from the WakeLock Desk menu-bar app, or keep WakeLock open on the same Wi-Fi and use your Mac. Swipe a Mac to unpair it.")
        }
        .sheet(isPresented: $pairing) { PairSheet() }
    }

    @ViewBuilder private var linkBadge: some View {
        switch engine.deskLink {
        case .present: Text("at desk").foregroundStyle(Color.statusArmed)
        case .notPresent: Text("reachable").foregroundStyle(Color.textSecondary)
        case .unreachable: Text("not on network").foregroundStyle(Color.textSecondary)
        case .checking: ProgressView().controlSize(.small)
        case .idle: EmptyView()
        }
    }
}

struct PairSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""

    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if canScan {
                        QRScanner { text in tryPair(text) }
                            .frame(height: 300)
                            .listRowInsets(EdgeInsets())
                    }
                } footer: {
                    Text("On your Mac, open WakeLock Desk from the menu bar → Pair iPhone, then scan the QR. You can also scan it with the Camera app.")
                }
                Section("Or paste the pairing link") {
                    TextField("wakelock://pair?…", text: $pasted, axis: .vertical)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                    Button("Pair") { tryPair(pasted) }.disabled(pasted.isEmpty)
                }
            }
            .navigationTitle("Pair a Mac")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } }
            .wlForm()
        }
        .wlSheet()
    }

    private func tryPair(_ text: String) {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)) else { return }
        if engine.pair(with: url, confirmed: true) { dismiss() }
    }
}

struct AttendanceView: View {
    @EnvironmentObject private var engine: AlarmEngine

    var body: some View {
        List {
            Section {
                LabeledContent("Current streak", value: "\(engine.deskStreak)")
                LabeledContent("At desk", value: "\(engine.attendance.filter { $0.outcome == .atDesk }.count)")
                LabeledContent("Overridden", value: "\(engine.attendance.filter { $0.outcome == .override }.count)")
                LabeledContent("Missed", value: "\(engine.attendance.filter { $0.outcome == .missed }.count)")
            }
            Section("Sessions") {
                if engine.attendance.isEmpty { Text("No Desk Lock sessions yet").foregroundStyle(Color.textSecondary) }
                ForEach(engine.attendance) { r in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(r.label.isEmpty ? "Desk Lock" : r.label).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(r.scheduledStart.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()))
                                .font(.caption).foregroundStyle(Color.textSecondary)
                        }
                        Text(detail(r)).font(.caption).foregroundStyle(color(r))
                    }
                }
            }
        }
        .navigationTitle("Attendance")
        .wlForm()
    }

    private func detail(_ r: AttendanceRecord) -> String {
        switch r.outcome {
        case .atDesk:
            guard let s = r.secondsToComplete else { return "Kept · \(r.method?.rawValue ?? "")" }
            let verb = r.category == .wake ? "Up" : (r.method == .iphone ? "Started" : "At desk")
            return "\(verb) in \(s / 60) min \(s % 60) s · \(r.method?.rawValue.uppercased() ?? "")"
        case .override: return "Overridden"
        case .missed: return "Missed"
        case .unverified: return "Not verified"
        case .skipped: return "Skipped · not counted"
        case .rest: return "Rest day · not counted"
        }
    }

    private func color(_ r: AttendanceRecord) -> Color {
        switch r.outcome { case .atDesk: .statusArmed; case .override: .statusWarning; case .missed: .statusCritical; case .unverified, .skipped, .rest: .textSecondary }
    }
}
