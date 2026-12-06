// Desk Lock screens. Functional MVP UI; the production design is pending Figma approval.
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
                VStack(spacing: 6) {
                    Label("SCAN MAC CODE", systemImage: "qrcode.viewfinder")
                        .font(.system(size: 26, weight: .heavy, design: .rounded))
                    Text(engine.pairings.isEmpty ? "Pair your Mac in Settings first" : "Point your camera at the code on your Mac")
                        .font(.footnote.weight(.medium)).opacity(0.9)
                }
                .frame(maxWidth: .infinity, minHeight: 112)
                .foregroundStyle(.white)
                .background(RoundedRectangle(cornerRadius: 28, style: .continuous)
                    .fill(LinearGradient(colors: [Color(light: 0xFFB340, dark: 0xFFB340), WL.accent], startPoint: .top, endPoint: .bottom)))
            }
            .buttonStyle(PressableStyle())
            .sensoryFeedback(.success, trigger: engine.banner)

            Button { scanning = true } label: {
                Text("Enter code").font(.headline).foregroundStyle(WL.accent)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WL.surface))
            }
            .buttonStyle(PressableStyle())

            macRow

            Button { overriding = true } label: {
                VStack(spacing: 2) {
                    Text("Emergency override").font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
                    Text("Hold 5 s · recorded as override").font(.caption2).foregroundStyle(.tertiary)
                }
            }
            .buttonStyle(.plain)
            .padding(.top, 2)
        }
        .sheet(isPresented: $scanning) { DeskScannerSheet() }
        .sheet(isPresented: $overriding) { OverrideSheet() }
    }

    @ViewBuilder
    private var macRow: some View {
        let (icon, color, text) = linkInfo
        HStack(spacing: 12) {
            Image(systemName: "laptopcomputer").foregroundStyle(WL.accent).frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(engine.pairings.first?.macName ?? "No Mac paired").font(.subheadline.weight(.semibold))
                Text(text).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 0)
            if case .checking = engine.deskLink { ProgressView().controlSize(.small) } else { Image(systemName: icon).foregroundStyle(color) }
        }
        .padding(14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(WL.surface))
    }

    private var linkInfo: (String, Color, String) {
        if engine.pairings.isEmpty { return ("desktopcomputer.trianglebadge.exclamationmark", .red, "Use Emergency override, then pair one in Settings.") }
        let name = engine.pairings.map(\.macName).joined(separator: ", ")
        switch engine.deskLink {
        case .idle, .checking: return ("wifi", .secondary, "Checking \(name)…")
        case .present(let n): return ("checkmark.circle.fill", .green, "\(n) confirmed you're there")
        case .notPresent: return ("wifi", .secondary, "Code on screen · same Wi-Fi")
        case .unreachable: return ("wifi.exclamationmark", .secondary, "Not on this network · scan its code")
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
                        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.orange, lineWidth: 3))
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
                        .background(RoundedRectangle(cornerRadius: 16).fill(Color(.tertiarySystemFill)))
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
    static let holdSeconds: Double = 5

    var body: some View {
        VStack(spacing: 22) {
            Capsule().fill(Color(.tertiaryLabel)).frame(width: 40, height: 5).padding(.top, 8)
            Image(systemName: "exclamationmark.triangle.fill").font(.system(size: 40)).foregroundStyle(WL.accent)
            Text("Emergency override").font(.title2.weight(.bold))
            Text("Ends this session without your Mac. It's recorded in your attendance and breaks your streak. Use it if your Mac is unavailable or you're not able to get to your desk.")
                .font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
            ZStack {
                Circle().stroke(Color(.tertiarySystemFill), lineWidth: 10)
                Circle().trim(from: 0, to: progress).stroke(Color.red, style: StrokeStyle(lineWidth: 10, lineCap: .round))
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
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(named: "Override now") { Task { await engine.emergencyOverride(expectKey: key); dismiss() } }
            Button("Cancel") { dismiss() }.padding(.bottom, 8)
        }
        .padding(.horizontal, 24)
        .presentationDetents([.medium, .large])
        .onAppear { key = engine.activeDesk?.key }
    }
}

// MARK: - Settings: pairing + attendance

struct DeskSettingsSection: View {
    @EnvironmentObject private var engine: AlarmEngine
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
            // Pushed, not a sheet: a sheet presented from a Form row inside the Settings sheet made
            // iOS dismiss Settings itself (6 Dec 2026).
            // Big, obvious button. The hidden NavigationLink does the push (no list chevron).
            ZStack {
                NavigationLink { PairSheet(pushed: true) } label: { EmptyView() }.opacity(0)
                Label(engine.pairings.isEmpty ? "Pair a Mac" : "Pair another Mac", systemImage: "qrcode.viewfinder")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(engine.pairings.isEmpty ? Color.black : WL.accent)
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(engine.pairings.isEmpty
                                  ? AnyShapeStyle(LinearGradient(colors: [WL.accentHi, WL.accent], startPoint: .top, endPoint: .bottom))
                                  : AnyShapeStyle(WL.surface2))
                    )
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(engine.pairings.isEmpty ? Color.clear : WL.accent.opacity(0.6), lineWidth: 1.5))
                    .allowsHitTesting(false)
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
        } header: {
            Text("Desk Lock")
        } footer: {
            Text("Desk Lock sessions end only when you're at your Mac: scan or type the code from the WakeLock Desk menu-bar app, or keep WakeLock open on the same Wi-Fi and use your Mac. Swipe a Mac to unpair it.")
        }
    }

    @ViewBuilder private var linkBadge: some View {
        switch engine.deskLink {
        case .present: Text("at desk").foregroundStyle(WL.success)
        case .notPresent: Text("reachable").foregroundStyle(.secondary)
        case .unreachable: Text("not on network").foregroundStyle(.secondary)
        case .checking: ProgressView().controlSize(.small)
        case .idle: EmptyView()
        }
    }
}

struct PairSheet: View {
    @EnvironmentObject private var engine: AlarmEngine
    @Environment(\.dismiss) private var dismiss
    @State private var pasted = ""
    var pushed = false

    private var canScan: Bool { DataScannerViewController.isSupported && DataScannerViewController.isAvailable }

    var body: some View {
        if pushed { form } else { NavigationStack { form.toolbar { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } } } }
    }

    private var form: some View {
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
                if engine.attendance.isEmpty { Text("No Desk Lock sessions yet").foregroundStyle(.secondary) }
                ForEach(engine.attendance) { r in
                    VStack(alignment: .leading, spacing: 3) {
                        HStack {
                            Text(r.label.isEmpty ? "Desk Lock" : r.label).font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(r.scheduledStart.formatted(.dateTime.weekday(.abbreviated).day().month().hour().minute()))
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Text(detail(r)).font(.caption).foregroundStyle(color(r))
                    }
                }
            }
        }
        .navigationTitle("Attendance")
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
        }
    }

    private func color(_ r: AttendanceRecord) -> Color {
        switch r.outcome { case .atDesk: .green; case .override: .orange; case .missed: .red; case .unverified: .secondary }
    }
}
