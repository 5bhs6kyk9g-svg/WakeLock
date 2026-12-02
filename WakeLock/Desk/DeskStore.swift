// Paired Macs (secrets in the Keychain) and Desk Lock attendance history.
import Foundation
import Security

enum DeskKeychain {
    private static let service = "com.wakelock.desk.pairings"
    private static let account = "pairings"

    /// Readable after first unlock, so a background intent on a locked phone can verify.
    static func load() -> [DeskPairing] {
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account,
                                kSecReturnData as String: true]
        var out: AnyObject?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let data = out as? Data else { return [] }
        return (try? JSONDecoder().decode([DeskPairing].self, from: data)) ?? []
    }

    @discardableResult
    static func save(_ pairings: [DeskPairing]) -> Bool {
        let data = (try? JSONEncoder().encode(pairings)) ?? Data()
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        SecItemDelete(q as CFDictionary)
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(add as CFDictionary, nil) == errSecSuccess
    }
}

enum AttendanceStore {
    private static var url: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("attendance.json")
    }

    static func load() -> [AttendanceRecord] {
        (try? Data(contentsOf: url)).flatMap { try? JSONDecoder().decode([AttendanceRecord].self, from: $0) } ?? []
    }

    static func save(_ records: [AttendanceRecord]) {
        // Keep a year at most; this is a basic history, not analytics.
        let kept = Array(records.sorted { $0.scheduledStart > $1.scheduledStart }.prefix(400))
        if let data = try? JSONEncoder().encode(kept) {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}
