// Test harness: runs the iPhone's real DeskLAN client + code verification on the Mac against a
// running WakeLock Desk. Usage: desk_probe <pairing-url> [<code-url>]
import Foundation
import Network

@main
struct Probe {
    static func main() async {
        let args = CommandLine.arguments
        guard args.count >= 2, let url = URL(string: args[1]), let pairing = DeskPairing(pairingURL: url) else {
            print("FAIL: bad pairing url"); exit(2)
        }
        if args.count >= 3, args[2] != "--port", let codeURL = URL(string: args[2]), let link = DeskCodeLink(url: codeURL) {
            let ok = link.verify(against: [pairing], at: Date()) != nil
            print("code \(link.code): \(ok ? "VERIFIED" : "REJECTED")")
            let wrong = DeskCodeLink(macID: link.macID, code: link.code == "000000" ? "111111" : "000000")
            print("wrong code: \(wrong.verify(against: [pairing], at: Date()) == nil ? "REJECTED" : "ACCEPTED(!)")")
        }
        let session = DeskSession(start: Date().addingTimeInterval(-10), end: Date().addingTimeInterval(170), label: "Probe session")
        // Optional 3rd/4th arg: "--port N" to bypass Bonjour and connect to 127.0.0.1:N.
        var ep: NWEndpoint?
        if let i = args.firstIndex(of: "--port"), i + 1 < args.count, let p = UInt16(args[i + 1]) {
            ep = .hostPort(host: "127.0.0.1", port: NWEndpoint.Port(rawValue: p)!)
        }
        let t0 = Date()
        let r = await DeskLAN.check(pairing, sessions: [session], endpoint: ep)
        print("LAN check: \(r) in \(Int(Date().timeIntervalSince(t0) * 1000)) ms")
        // Forged pairing (right macID, wrong secret) must not be accepted.
        let forged = DeskPairing(macID: pairing.macID, macName: "forged", secret: DeskLock.newSecret())
        print("forged secret: \(await DeskLAN.check(forged, sessions: [], endpoint: ep))")
    }
}
