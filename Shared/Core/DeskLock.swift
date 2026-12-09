// Desk Lock: proof that you are at your Mac. Pure Foundation + CryptoKit, shared by the iOS app,
// the macOS companion and the unit tests (swift test).
//
// Trust model
//  - Pairing: the Mac generates a 256-bit secret and shows it once as a QR / link
//    (wakelock://pair?...). The iPhone stores it in its Keychain. Nothing goes through a server.
//  - Desk code: the Mac shows a 6-digit code that rotates every 30 s (TOTP-style, HMAC-SHA256 of
//    the time step). Scanning or typing it on the iPhone proves someone is looking at the Mac's
//    screen right now. Works fully offline: the iPhone verifies it with the shared secret.
//  - LAN presence: when both are on the same network, the iPhone sends a random nonce; the Mac
//    answers with whether its user is present, signed with HMAC(secret, nonce|fields). A replayed
//    or forged answer fails verification.
import Foundation
import CryptoKit

public enum DeskLock {
    public static let codeStep: TimeInterval = 30
    public static let codeDigits = 6
    /// Accepted steps around "now": two back (scan delay, clock skew), one forward (skew).
    public static let acceptedSteps = -2...1
    public static let bonjourType = "_wakelockdesk._tcp"
    public static let urlScheme = "wakelock"

    // MARK: Codes

    public static func step(at date: Date) -> Int64 { Int64(floor(date.timeIntervalSince1970 / codeStep)) }

    public static func code(secret: Data, step: Int64) -> String {
        var counter = step.bigEndian
        let msg = withUnsafeBytes(of: &counter) { Data($0) }
        let mac = Data(HMAC<SHA256>.authenticationCode(for: msg, using: SymmetricKey(data: secret)))
        // RFC 4226 dynamic truncation.
        let offset = Int(mac[mac.count - 1] & 0x0f)
        let bin = (UInt32(mac[offset] & 0x7f) << 24) | (UInt32(mac[offset + 1]) << 16)
            | (UInt32(mac[offset + 2]) << 8) | UInt32(mac[offset + 3])
        let value = bin % 1_000_000
        return String(format: "%06u", value)
    }

    public static func code(secret: Data, at date: Date) -> String { code(secret: secret, step: step(at: date)) }

    /// Seconds until the code shown at `date` changes.
    public static func secondsRemaining(at date: Date) -> Int {
        let t = date.timeIntervalSince1970
        return Int(ceil(codeStep - t.truncatingRemainder(dividingBy: codeStep)))
    }

    /// True if `code` is the Mac's code for a step near `date`. Constant-time comparison.
    public static func verify(code: String, secret: Data, at date: Date) -> Bool {
        matchingStep(code: code, secret: secret, at: date) != nil
    }

    /// The time step `code` belongs to, if it is within the accepted window. Callers reject a step
    /// at or below the last one they accepted, so a code can't be used twice.
    public static func matchingStep(code: String, secret: Data, at date: Date) -> Int64? {
        let digits = code.filter(\.isNumber)
        guard digits.count == codeDigits else { return nil }
        let now = step(at: date)
        var found: Int64?
        for d in acceptedSteps {
            let st = now + Int64(d)
            if constantTimeEqual(Self.code(secret: secret, step: st), digits) { found = st }
        }
        return found
    }

    static func constantTimeEqual(_ a: String, _ b: String) -> Bool {
        let x = Array(a.utf8), y = Array(b.utf8)
        guard x.count == y.count else { return false }
        var diff: UInt8 = 0
        for i in x.indices { diff |= x[i] ^ y[i] }
        return diff == 0
    }

    // MARK: Signed presence (LAN)

    public static func sign(_ message: String, secret: Data) -> String {
        Data(HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: secret))).base64EncodedString()
    }

    public static func isValidSignature(_ signature: String, message: String, secret: Data) -> Bool {
        guard let sig = Data(base64Encoded: signature) else { return false }
        return HMAC<SHA256>.isValidAuthenticationCode(sig, authenticating: Data(message.utf8), using: SymmetricKey(data: secret))
    }

    public static func newSecret() -> Data { SymmetricKey(size: .bits256).withUnsafeBytes { Data($0) } }
    public static func newNonce() -> String { SymmetricKey(size: .bits128).withUnsafeBytes { Data($0) }.base64EncodedString() }
}

// MARK: - Pairing

public struct DeskPairing: Codable, Hashable, Sendable, Identifiable {
    public var macID: String
    public var macName: String
    public var secret: Data
    public var pairedAt: Date

    public var id: String { macID }

    public init(macID: String, macName: String, secret: Data, pairedAt: Date = Date()) {
        self.macID = macID; self.macName = macName; self.secret = secret; self.pairedAt = pairedAt
    }

    /// wakelock://pair?m=<macID>&n=<name>&s=<base64url secret>
    public var pairingURL: URL {
        var c = URLComponents()
        c.scheme = DeskLock.urlScheme
        c.host = "pair"
        c.queryItems = [URLQueryItem(name: "m", value: macID),
                        URLQueryItem(name: "n", value: macName),
                        URLQueryItem(name: "s", value: secret.base64URL)]
        return c.url!
    }

    public init?(pairingURL url: URL) {
        guard url.scheme == DeskLock.urlScheme, url.host == "pair",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let m = items.first(where: { $0.name == "m" })?.value, !m.isEmpty,
              let s = items.first(where: { $0.name == "s" })?.value, let secret = Data(base64URL: s), secret.count >= 16
        else { return nil }
        let n = items.first(where: { $0.name == "n" })?.value ?? "Mac"
        self.init(macID: m, macName: n, secret: secret)
    }
}

/// What the Mac's rotating QR encodes: wakelock://desk?m=<macID>&c=<code>
public struct DeskCodeLink: Equatable, Sendable {
    public var macID: String
    public var code: String

    public init(macID: String, code: String) { self.macID = macID; self.code = code }

    public var url: URL {
        var c = URLComponents()
        c.scheme = DeskLock.urlScheme
        c.host = "desk"
        c.queryItems = [URLQueryItem(name: "m", value: macID), URLQueryItem(name: "c", value: code)]
        return c.url!
    }

    public init?(url: URL) {
        guard url.scheme == DeskLock.urlScheme, url.host == "desk",
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let c = items.first(where: { $0.name == "c" })?.value
        else { return nil }
        self.init(macID: items.first(where: { $0.name == "m" })?.value ?? "", code: c)
    }

    /// Accepts a scanned URL or a typed code.
    public init?(scanned text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let u = URL(string: t), let link = DeskCodeLink(url: u) { self = link; return }
        let digits = t.filter(\.isNumber)
        guard digits.count == DeskLock.codeDigits, digits.count == t.filter({ !$0.isWhitespace }).count else { return nil }
        self.init(macID: "", code: digits)
    }

    /// The pairing whose secret validates this code (empty macID = try every paired Mac).
    public func verify(against pairings: [DeskPairing], at date: Date) -> DeskPairing? {
        match(against: pairings, at: date, lastUsed: [:])?.pairing
    }

    /// Like `verify`, also returning the step, and refusing steps already used for that Mac.
    public func match(against pairings: [DeskPairing], at date: Date, lastUsed: [String: Int64]) -> (pairing: DeskPairing, step: Int64)? {
        for p in pairings where macID.isEmpty || p.macID == macID {
            if let st = DeskLock.matchingStep(code: code, secret: p.secret, at: date), st > (lastUsed[p.macID] ?? .min) {
                return (p, st)
            }
        }
        return nil
    }
}

// MARK: - LAN protocol (one JSON line each way)

public struct DeskSession: Codable, Hashable, Sendable {
    public var start: Date
    public var end: Date
    public var label: String
    public init(start: Date, end: Date, label: String) { self.start = start; self.end = end; self.label = label }
}

public struct PresenceRequest: Codable, Sendable {
    public var nonce: String
    public var macID: String
    /// Upcoming Desk Lock sessions, so the Mac can put its code on screen at the right time.
    public var sessions: [DeskSession]
    /// HMAC proving the request comes from a paired iPhone. The Mac ignores unauthenticated
    /// requests (the macID is visible to anyone on the network via Bonjour).
    public var auth: String
    /// Signed send time; the Mac rejects requests older than `maxRequestAge` (and seen nonces).
    public var timestamp: Date

    public static let maxRequestAge: TimeInterval = 60

    public init(nonce: String, macID: String, sessions: [DeskSession], auth: String = "", timestamp: Date = Date()) {
        self.nonce = nonce; self.macID = macID; self.sessions = sessions; self.auth = auth; self.timestamp = timestamp
    }

    public func signingMessage() -> String {
        let s = sessions.map { "\(Int($0.start.timeIntervalSince1970))-\(Int($0.end.timeIntervalSince1970))-\($0.label)" }.joined(separator: ",")
        return "req2|\(nonce)|\(macID)|\(Int(timestamp.timeIntervalSince1970))|\(s)"
    }

    public func isFresh(now: Date) -> Bool { abs(now.timeIntervalSince(timestamp)) <= Self.maxRequestAge }

    public func signed(secret: Data) -> PresenceRequest {
        var r = self
        r.auth = DeskLock.sign(signingMessage(), secret: secret)
        return r
    }

    public func isAuthentic(secret: Data) -> Bool {
        DeskLock.isValidSignature(auth, message: signingMessage(), secret: secret)
    }
}

public struct PresenceResponse: Codable, Equatable, Sendable {
    public var macID: String
    public var present: Bool
    public var screenLocked: Bool
    public var idleSeconds: Int
    /// Seconds since the user pressed "I'm at my desk" on the Mac, if ever.
    public var confirmedSecondsAgo: Int?
    public var timestamp: Date
    public var signature: String

    public init(macID: String, present: Bool, screenLocked: Bool, idleSeconds: Int, confirmedSecondsAgo: Int?,
                timestamp: Date, signature: String = "") {
        self.macID = macID; self.present = present; self.screenLocked = screenLocked; self.idleSeconds = idleSeconds
        self.confirmedSecondsAgo = confirmedSecondsAgo; self.timestamp = timestamp; self.signature = signature
    }

    public func signingMessage(nonce: String) -> String {
        let ts = Int(timestamp.timeIntervalSince1970)
        return "v1|\(nonce)|\(macID)|\(present ? 1 : 0)|\(screenLocked ? 1 : 0)|\(idleSeconds)|\(confirmedSecondsAgo ?? -1)|\(ts)"
    }

    public func signed(nonce: String, secret: Data) -> PresenceResponse {
        var r = self
        r.signature = DeskLock.sign(signingMessage(nonce: nonce), secret: secret)
        return r
    }

    public enum Verdict: Equatable, Sendable {
        case present
        case notPresent(String)
        case invalid(String)
    }

    /// iPhone-side check. A response only counts if it is signed for OUR nonce by the paired
    /// Mac, is fresh, and the Mac says its user is present.
    public func verdict(nonce: String, pairing: DeskPairing, now: Date, maxAge: TimeInterval = 30) -> Verdict {
        guard macID == pairing.macID else { return .invalid("wrong Mac") }
        guard DeskLock.isValidSignature(signature, message: signingMessage(nonce: nonce), secret: pairing.secret)
        else { return .invalid("bad signature") }
        guard abs(now.timeIntervalSince(timestamp)) <= maxAge else { return .invalid("stale answer") }
        guard present else {
            if screenLocked { return .notPresent("Mac is locked") }
            return .notPresent("no recent activity on the Mac")
        }
        return .present
    }
}

/// Mac-side rule for "the user is at this Mac right now", kept pure so it is unit-tested.
/// Being switched on is not enough: the screen must be unlocked AND there must be real input
/// within `maxIdle` seconds, or an explicit "I'm at my desk" click within `confirmWindow`.
public enum PresencePolicy {
    public static let maxIdle = 15
    public static let confirmWindow = 120

    public static func isPresent(screenLocked: Bool, idleSeconds: Int, confirmedSecondsAgo: Int?) -> Bool {
        guard !screenLocked else { return false }
        if let c = confirmedSecondsAgo, c >= 0, c <= confirmWindow { return true }
        return idleSeconds <= maxIdle
    }

    /// The Mac's "I'm at my desk" button (field report 9 Dec: "it does nothing").
    ///
    /// The Mac cannot push to the iPhone: presence is only ever PULLED by the iPhone (a signed
    /// answer to its nonce). A click therefore only counts if the paired iPhone asks within
    /// `confirmWindow`, and only for a Desk Lock session that has started (the iPhone never ends
    /// an upcoming one automatically). Before this state existed the button was enabled before
    /// pairing and with no session, and gave no feedback, so a click that could never count
    /// looked exactly like one that would.
    public enum ConfirmState: Equatable, Sendable {
        /// No iPhone has ever talked to this Mac: nothing could use the click.
        case needsPairing
        /// No Desk Lock session is running (or starting within a minute) per the iPhone's list.
        case noSession(next: Date?)
        /// A session is running: a click counts for the iPhone's next check.
        case ready
        /// Clicked; counts for `secondsLeft` more seconds, waiting for the iPhone to ask.
        case confirmed(secondsLeft: Int)
        /// The iPhone asked after the click and was told (signed) that you are here.
        case delivered

        /// The button does something in this state.
        public var canConfirm: Bool {
            switch self {
            case .needsPairing, .noSession: return false
            case .ready, .confirmed, .delivered: return true
            }
        }
    }

    /// `confirmedSecondsAgo`: since the last click. `presentAnsweredSecondsAgo`: since the Mac last
    /// sent the iPhone a signed "present" answer.
    public static func confirmState(everPaired: Bool, sessionRunning: Bool, nextSessionStart: Date? = nil,
                                    confirmedSecondsAgo: Int?, presentAnsweredSecondsAgo: Int?) -> ConfirmState {
        guard everPaired else { return .needsPairing }
        guard sessionRunning else { return .noSession(next: nextSessionStart) }
        guard let c = confirmedSecondsAgo, c >= 0, c <= confirmWindow else { return .ready }
        if let a = presentAnsweredSecondsAgo, a >= 0, a <= c { return .delivered }
        return .confirmed(secondsLeft: confirmWindow - c)
    }
}

// MARK: - Attendance

public enum AdherenceCategory: String, Codable, Hashable, Sendable, CaseIterable, Identifiable {
    case wake, bedtime, work
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .wake: return "Wake"
        case .bedtime: return "Bedtime"
        case .work: return "Work"
        }
    }
}

/// One commitment's result: a wake-up, a bedtime or a work session. (Called "attendance" since
/// v1.1, when it only held Desk Lock sessions; those decode as `.work`.)
public struct AttendanceRecord: Codable, Hashable, Sendable, Identifiable {
    public enum Outcome: String, Codable, Sendable {
        case atDesk          // completed: I'M UP, Mac proof, or bedtime kept (raw value kept from v1.1)
        case override        // emergency override / emergency unlock
        case missed          // sequence ran out, or bedtime verifiably late
        case unverified      // bedtime with no check-in and no Health data: not counted either way
    }
    public enum Method: String, Codable, Sendable {
        case qr, code, lan, intent     // Mac proof
        case iphone                    // I'M UP in WakeLock
        case checkIn                   // bedtime check-in in WakeLock (self-reported)
        case health                    // bedtime from Apple Health sleep data
    }

    public var id: String { sessionKey }
    public var sessionKey: String
    public var label: String
    public var scheduledStart: Date
    public var endedAt: Date?
    public var outcome: Outcome
    public var method: Method?
    public var category: AdherenceCategory

    public init(sessionKey: String, label: String, scheduledStart: Date, endedAt: Date?, outcome: Outcome,
                method: Method? = nil, category: AdherenceCategory = .work) {
        self.sessionKey = sessionKey; self.label = label; self.scheduledStart = scheduledStart
        self.endedAt = endedAt; self.outcome = outcome; self.method = method; self.category = category
    }

    private enum CodingKeys: String, CodingKey { case sessionKey, label, scheduledStart, endedAt, outcome, method, category }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionKey = try c.decode(String.self, forKey: .sessionKey)
        label = try c.decodeIfPresent(String.self, forKey: .label) ?? ""
        scheduledStart = try c.decode(Date.self, forKey: .scheduledStart)
        endedAt = try c.decodeIfPresent(Date.self, forKey: .endedAt)
        outcome = (try? c.decode(Outcome.self, forKey: .outcome)) ?? .unverified
        method = try? c.decodeIfPresent(Method.self, forKey: .method)
        category = (try? c.decodeIfPresent(AdherenceCategory.self, forKey: .category)) ?? .work
    }

    public var isCompleted: Bool { outcome == .atDesk }

    /// Seconds from the scheduled start to completion (0 if completed early). Wake-ups and work
    /// sessions only: a bedtime has no "time to complete".
    public var secondsToComplete: Int? {
        guard outcome == .atDesk, category != .bedtime, let e = endedAt else { return nil }
        return max(0, Int(e.timeIntervalSince(scheduledStart)))
    }

    /// v1.1 name.
    public var secondsToDesk: Int? { secondsToComplete }
}

public enum Attendance {
    /// Consecutive Desk Lock / work sessions proved at the desk, newest first. Overrides and
    /// misses break it. (Per-day streaks across all commitments: `Adherence`.)
    public static func streak(_ records: [AttendanceRecord]) -> Int {
        var n = 0
        for r in records.filter({ $0.category == .work }).sorted(by: { $0.scheduledStart > $1.scheduledStart }) {
            guard r.outcome == .atDesk else { break }
            n += 1
        }
        return n
    }

    /// Adds `missed` records for sequences that finished without being ended.
    public static func withMissed(_ records: [AttendanceRecord],
                                  finished: [(key: String, label: String, start: Date)],
                                  category: AdherenceCategory = .work) -> [AttendanceRecord] {
        var out = records
        let known = Set(records.map(\.sessionKey))
        for f in finished where !known.contains(f.key) {
            out.append(AttendanceRecord(sessionKey: f.key, label: f.label, scheduledStart: f.start, endedAt: nil,
                                        outcome: .missed, category: category))
        }
        return out.sorted { $0.scheduledStart > $1.scheduledStart }
    }
}

// MARK: - base64url

extension Data {
    public var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    public init?(base64URL s: String) {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        self.init(base64Encoded: b)
    }
}
