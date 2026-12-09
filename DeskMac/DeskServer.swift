// Bonjour TCP server: answers the paired iPhone's presence question with a signed reply.
import Foundation
import Network

final class DeskServer: @unchecked Sendable {
    static let shared = DeskServer()
    private var listener: NWListener?
    private let queue = DispatchQueue(label: "desk.server")
    private var seenNonces: [String: Date] = [:]    // replay protection (queue-confined)

    func start() {
        Task { @MainActor in
            let macID = DeskState.shared.identity.macID
            self.queue.async { self.listen(macID: macID) }
        }
    }

    private func listen(macID: String) {
        do {
            let l = try NWListener(using: .tcp)
            l.service = NWListener.Service(name: macID, type: DeskLock.bonjourType)
            l.stateUpdateHandler = { [weak self, weak l] state in
                guard let l else { return }
                let text: String
                switch state {
                case .ready: text = "listening on port \(l.port?.rawValue ?? 0)"
                case .failed(let e): text = "failed: \(e)"; self?.restart(macID: macID)
                case .waiting(let e): text = "waiting: \(e)"
                default: return
                }
                Task { @MainActor in DeskState.shared.setServerStatus(text) }
            }
            l.serviceRegistrationUpdateHandler = { change in
                let text: String
                switch change {
                case .add(let e): text = "Bonjour advertised: \(e)"
                case .remove(let e): text = "Bonjour removed: \(e)"
                @unknown default: text = "Bonjour change"
                }
                Task { @MainActor in DeskState.shared.log.log(text) }
            }
            l.newConnectionHandler = { [weak self] c in self?.handle(c) }
            l.start(queue: queue)
            listener = l
        } catch {
            Task { @MainActor in DeskState.shared.setServerStatus("could not start: \(error)") }
        }
    }

    private func restart(macID: String) {
        listener?.cancel()
        queue.asyncAfter(deadline: .now() + 5) { self.listen(macID: macID) }
    }

    private func handle(_ c: NWConnection) {
        c.start(queue: queue)
        queue.asyncAfter(deadline: .now() + 10) { c.cancel() }
        read(c, buffer: Data())
    }

    private func read(_ c: NWConnection, buffer: Data) {
        c.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { [weak self] chunk, _, complete, error in
            var b = buffer
            if let chunk { b.append(chunk) }
            if let nl = b.firstIndex(of: 0x0A) {
                self?.respond(c, line: b.prefix(upTo: nl))
            } else if error == nil, !complete, b.count < 256_000 {
                self?.read(c, buffer: b)
            } else {
                c.cancel()
            }
        }
    }

    private func respond(_ c: NWConnection, line: Data) {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        guard let req = try? dec.decode(PresenceRequest.self, from: line) else { c.cancel(); return }
        let now = Date()
        seenNonces = seenNonces.filter { now.timeIntervalSince($0.value) < 2 * PresenceRequest.maxRequestAge }
        guard req.isFresh(now: now), seenNonces[req.nonce] == nil else {
            Task { @MainActor in DeskState.shared.log.log("rejected stale or replayed request") }
            c.cancel(); return
        }
        Task { @MainActor in
            let state = DeskState.shared
            guard req.macID == state.identity.macID, req.isAuthentic(secret: state.identity.secret) else {
                state.log.log("rejected unauthenticated request")
                c.cancel(); return
            }
            self.queue.async { self.seenNonces[req.nonce] = now }
            let locked = Presence.screenLocked
            let idle = Presence.idleSeconds
            let confirmed = state.confirmedSecondsAgo
            let present = PresencePolicy.isPresent(screenLocked: locked, idleSeconds: idle, confirmedSecondsAgo: confirmed)
            let response = PresenceResponse(macID: state.identity.macID, present: present, screenLocked: locked,
                                            idleSeconds: idle, confirmedSecondsAgo: confirmed, timestamp: Date())
                .signed(nonce: req.nonce, secret: state.identity.secret)
            // Sessions only decide when the code window opens, never whether anything is ended.
            state.received(sessions: req.sessions)
            if present { state.answeredPresent() }
            state.log.log("presence asked → \(present ? "PRESENT" : "away") (locked \(locked), idle \(idle)s)")
            let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
            guard var out = try? enc.encode(response) else { c.cancel(); return }
            out.append(0x0A)
            let payload = out
            self.queue.async {
                c.send(content: payload, completion: .contentProcessed { _ in c.cancel() })
            }
        }
    }
}
