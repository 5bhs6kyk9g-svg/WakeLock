// WakeLock Desk (macOS menu-bar companion): identity, rotating code, presence, sessions.
import Foundation
import AppKit
import CoreGraphics
import ServiceManagement
import CoreImage.CIFilterBuiltins

/// This Mac's pairing identity. Stored in ~/Library/Application Support/WakeLockDesk (0600).
struct DeskIdentity: Codable {
    var macID: String
    var secret: Data
    var createdAt: Date

    static var dir: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("WakeLockDesk")
    }
    static var url: URL { dir.appendingPathComponent("identity.json") }

    static func loadOrCreate() -> DeskIdentity {
        if let d = try? Data(contentsOf: url), let id = try? JSONDecoder().decode(DeskIdentity.self, from: d) { return id }
        let id = DeskIdentity(macID: UUID().uuidString, secret: DeskLock.newSecret(), createdAt: Date())
        id.save()
        return id
    }

    func save() {
        try? FileManager.default.createDirectory(at: Self.dir, withIntermediateDirectories: true)
        if let d = try? JSONEncoder().encode(self) {
            try? d.write(to: Self.url, options: .atomic)
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: Self.url.path)
        }
    }

    var pairing: DeskPairing { DeskPairing(macID: macID, macName: Presence.macName, secret: secret, pairedAt: createdAt) }
}

/// Reads whether a person is using this Mac right now. Public APIs only.
enum Presence {
    static var macName: String { Host.current().localizedName ?? "Mac" }

    /// Seconds since the last keyboard/mouse/trackpad event in this login session.
    static var idleSeconds: Int {
        let anyInput = CGEventType(rawValue: ~0)!
        return Int(CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: anyInput))
    }

    /// Screen locked, or this user's session is not the one on the console (fast user switching).
    static var screenLocked: Bool {
        guard let d = CGSessionCopyCurrentDictionary() as? [String: Any] else { return true }
        let onConsole = d[kCGSessionOnConsoleKey as String] as? Bool ?? false
        let locked = d["CGSSessionScreenIsLocked"] as? Bool ?? false
        return locked || !onConsole
    }
}

@MainActor
final class DeskState: ObservableObject {
    static let shared = DeskState()

    @Published private(set) var identity = DeskIdentity.loadOrCreate()
    @Published private(set) var now = Date()
    @Published private(set) var idle = 0
    @Published private(set) var locked = false
    @Published private(set) var confirmedAt: Date?
    /// Last time this Mac sent the paired iPhone a signed "present" answer.
    @Published private(set) var presentAnsweredAt: Date?
    @Published private(set) var lastContact: Date?
    /// An iPhone has talked to this Mac since the last pairing reset (survives relaunch).
    /// A sessions file from an earlier contact counts too, for Macs paired before this flag existed.
    @Published private(set) var everPaired = UserDefaults.standard.bool(forKey: "iphoneEverSeen")
        || FileManager.default.fileExists(atPath: DeskIdentity.dir.appendingPathComponent("sessions.json").path)
    @Published private(set) var sessions: [DeskSession] = []
    @Published var launchAtLogin = SMAppService.mainApp.status == .enabled
    @Published private(set) var serverStatus = "starting"

    private var timer: Timer?
    private var shownFor: Set<Date> = []
    /// Set by wake / unlock / user-switch events so the code window comes back on screen.
    private var reshowPending = false
    private let sessionsURL = DeskIdentity.dir.appendingPathComponent("sessions.json")
    let log = DeskMacLog()

    private init() {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        sessions = (try? Data(contentsOf: sessionsURL)).flatMap { try? dec.decode([DeskSession].self, from: $0) } ?? []
    }

    func start() {
        tick()
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in Task { @MainActor in DeskState.shared.tick() } }
        DeskServer.shared.start()
        let ws = NSWorkspace.shared.notificationCenter
        for name in [NSWorkspace.didWakeNotification, NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidBecomeActiveNotification] {
            ws.addObserver(forName: name, object: nil, queue: .main) { n in
                Task { @MainActor in
                    DeskState.shared.log.log("event \(n.name.rawValue)")
                    DeskState.shared.reshowPending = true
                    DeskState.shared.tick()
                }
            }
        }
        #if DEBUG
        // Debug builds: `WakeLock Desk --confirm` from Terminal acts like clicking "I'm at my desk".
        DistributedNotificationCenter.default().addObserver(forName: .init("com.wakelock.desk.confirm"), object: nil, queue: .main) { _ in
            Task { @MainActor in DeskState.shared.confirmPresence() }
        }
        #endif
        log.log("WakeLock Desk started, mac \(identity.macID.prefix(8)), \(sessions.count) sessions known")
    }

    func tick() {
        now = Date()
        idle = Presence.idleSeconds
        let wasLocked = locked
        locked = Presence.screenLocked
        if wasLocked && !locked { reshowPending = true }      // just logged back in
        sessions.removeAll { $0.end < now.addingTimeInterval(-300) }
        // Put the code on screen when a session is running: first when it starts, and again every
        // time you unlock or wake the Mac while it's still running, so you can scan straight away.
        if !locked, let s = activeSession, !shownFor.contains(s.start) || reshowPending {
            let again = shownFor.contains(s.start)
            shownFor.insert(s.start)
            reshowPending = false
            log.log("session \(s.label) running: showing code window\(again ? " (after unlock/wake)" : "")")
            WindowController.shared.showCode()
        } else if !locked {
            reshowPending = false
        }
    }

    var activeSession: DeskSession? {
        sessions.first { $0.start.addingTimeInterval(-60) <= now && now <= $0.end }
    }

    var nextSession: DeskSession? { sessions.filter { $0.start > now }.min { $0.start < $1.start } }

    var code: String { DeskLock.code(secret: identity.secret, at: now) }
    var secondsLeft: Int { DeskLock.secondsRemaining(at: now) }
    var codeLink: DeskCodeLink { DeskCodeLink(macID: identity.macID, code: code) }

    var confirmedSecondsAgo: Int? { confirmedAt.map { Int(Date().timeIntervalSince($0)) } }

    var isPresent: Bool {
        PresencePolicy.isPresent(screenLocked: Presence.screenLocked, idleSeconds: Presence.idleSeconds,
                                 confirmedSecondsAgo: confirmedSecondsAgo)
    }

    /// What the "I'm at my desk" button can do right now (PresencePolicy.ConfirmState).
    var confirmState: PresencePolicy.ConfirmState {
        PresencePolicy.confirmState(everPaired: everPaired, sessionRunning: activeSession != nil,
                                    nextSessionStart: nextSession?.start,
                                    confirmedSecondsAgo: confirmedAt.map { Int(now.timeIntervalSince($0)) },
                                    presentAnsweredSecondsAgo: presentAnsweredAt.map { Int(now.timeIntervalSince($0)) })
    }

    /// "I'm at my desk". Counts (for `PresencePolicy.confirmWindow`) only for a running Desk Lock
    /// session of a paired iPhone; the iPhone picks it up the next time it asks (WakeLock open,
    /// or Stop / At desk on the ringing alarm). Refused, and logged, when it couldn't count.
    func confirmPresence() {
        now = Date()
        let state = confirmState
        guard state.canConfirm else {
            log.log("I'm at my desk ignored: \(state)")
            return
        }
        confirmedAt = Date()
        log.log("user confirmed presence (I'm at my desk) for \(activeSession?.label ?? "?")")
    }

    /// Called by the server after sending the iPhone a signed "present" answer.
    func answeredPresent() { presentAnsweredAt = Date() }

    /// Called by the server for every valid request from the paired iPhone.
    func received(sessions new: [DeskSession]) {
        lastContact = Date()
        if !everPaired { everPaired = true; UserDefaults.standard.set(true, forKey: "iphoneEverSeen") }
        guard new != sessions else { return }
        sessions = new
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
        if let d = try? enc.encode(new) { try? d.write(to: sessionsURL, options: .atomic) }
        log.log("iPhone sent \(new.count) upcoming sessions")
    }

    func setServerStatus(_ s: String) { serverStatus = s; log.log("server: \(s)") }

    /// New secret: every paired iPhone must pair again.
    func resetPairing() {
        identity = DeskIdentity(macID: identity.macID, secret: DeskLock.newSecret(), createdAt: Date())
        identity.save()
        everPaired = false
        UserDefaults.standard.set(false, forKey: "iphoneEverSeen")
        try? FileManager.default.removeItem(at: sessionsURL)
        log.log("pairing reset; iPhones must pair again")
    }

    func setLaunchAtLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
        } catch {
            log.log("launch at login error: \(error)")
        }
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }
}

enum QR {
    static func image(_ text: String, size: CGFloat) -> NSImage {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(text.utf8)
        f.correctionLevel = "M"
        guard let out = f.outputImage else { return NSImage() }
        let scale = size / out.extent.width
        let scaled = out.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let rep = NSCIImageRep(ciImage: scaled)
        let img = NSImage(size: rep.size)
        img.addRepresentation(rep)
        return img
    }
}

final class DeskMacLog: @unchecked Sendable {
    private let url = DeskIdentity.dir.appendingPathComponent("desk.log")
    private let q = DispatchQueue(label: "desk.log")
    func log(_ s: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
        q.async {
            try? FileManager.default.createDirectory(at: DeskIdentity.dir, withIntermediateDirectories: true)
            if let h = try? FileHandle(forWritingTo: self.url) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
            else { try? Data(line.utf8).write(to: self.url) }
        }
    }
}
