// iPhone → Mac presence check over the local network (Bonjour + TCP, one JSON line each way).
// The Mac's answer is only trusted if it is signed for our random nonce with the pairing secret.
import Foundation
import Network

enum DeskLAN {
    enum Result: Equatable {
        case present(macName: String)
        case notPresent(String)
        case unreachable(String)
    }

    /// Asks one paired Mac whether its user is present. Also hands it upcoming sessions.
    /// `endpoint` overrides Bonjour discovery (used by the Mac-side test harness).
    static func check(_ pairing: DeskPairing, sessions: [DeskSession], timeout: TimeInterval = 4,
                      endpoint override: NWEndpoint? = nil) async -> Result {
        let nonce = DeskLock.newNonce()
        let request = PresenceRequest(nonce: nonce, macID: pairing.macID, sessions: sessions).signed(secret: pairing.secret)
        let enc = JSONEncoder(); enc.dateEncodingStrategy = .secondsSince1970
        guard var encoded = try? enc.encode(request) else { return .unreachable("encode") }
        encoded.append(0x0A)
        let line = encoded

        let endpoint = override ?? NWEndpoint.service(name: pairing.macID, type: DeskLock.bonjourType, domain: "local.", interface: nil)
        let params = NWParameters.tcp
        params.includePeerToPeer = false
        let conn = NWConnection(to: endpoint, using: params)
        let queue = DispatchQueue(label: "desk.lan")

        let data: Data? = await withCheckedContinuation { (cont: CheckedContinuation<Data?, Never>) in
            let once = Once(cont)
            queue.asyncAfter(deadline: .now() + timeout) { conn.cancel(); once.resume(nil) }
            conn.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    conn.send(content: line, completion: .contentProcessed { err in
                        if err != nil { conn.cancel(); once.resume(nil); return }
                        receiveLine(conn, buffer: Data()) { d in conn.cancel(); once.resume(d) }
                    })
                case .failed, .cancelled:
                    once.resume(nil)
                default: break
                }
            }
            conn.start(queue: queue)
        }
        guard let data else { return .unreachable("\(pairing.macName) not reachable on this network") }
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .secondsSince1970
        guard let response = try? dec.decode(PresenceResponse.self, from: data) else { return .unreachable("bad answer") }
        switch response.verdict(nonce: nonce, pairing: pairing, now: Date()) {
        case .present: return .present(macName: pairing.macName)
        case .notPresent(let why): return .notPresent(why)
        case .invalid(let why): return .unreachable("rejected answer: \(why)")
        }
    }

    private static func receiveLine(_ conn: NWConnection, buffer: Data, done: @escaping (Data?) -> Void) {
        conn.receive(minimumIncompleteLength: 1, maximumLength: 8192) { chunk, _, complete, error in
            var b = buffer
            if let chunk { b.append(chunk) }
            if let nl = b.firstIndex(of: 0x0A) { done(b.prefix(upTo: nl)); return }
            if error != nil || complete || b.count > 64_000 { done(b.isEmpty ? nil : b); return }
            receiveLine(conn, buffer: b, done: done)
        }
    }

    private final class Once: @unchecked Sendable {
        private var cont: CheckedContinuation<Data?, Never>?
        private let lock = NSLock()
        init(_ c: CheckedContinuation<Data?, Never>) { cont = c }
        func resume(_ d: Data?) {
            lock.lock(); let c = cont; cont = nil; lock.unlock()
            c?.resume(returning: d)
        }
    }
}
