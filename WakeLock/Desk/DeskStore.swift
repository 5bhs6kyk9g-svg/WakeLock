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

    /// Update in place (never delete-then-add, so a failed write can't lose every pairing).
    @discardableResult
    static func save(_ pairings: [DeskPairing]) -> Bool {
        guard let data = try? JSONEncoder().encode(pairings) else { return false }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: service,
                                kSecAttrAccount as String: account]
        let status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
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

    /// nil if the file exists but can't be read yet (e.g. before first unlock): never save over it then.
    static func load() -> [AttendanceRecord]? {
        guard FileManager.default.fileExists(atPath: url.path) else { return [] }
        guard let data = try? Data(contentsOf: url) else { return nil }
        return (try? JSONDecoder().decode([AttendanceRecord].self, from: data)) ?? nil
    }

    static func save(_ records: [AttendanceRecord]) {
        // Merge with what is on disk, so a stale in-memory copy can't erase history.
        guard let onDisk = load() else { return }
        var byKey = Dictionary(onDisk.map { ($0.sessionKey, $0) }, uniquingKeysWith: { a, _ in a })
        for r in records { byKey[r.sessionKey] = r }
        let records = Array(byKey.values)
        // Keep a year at most; this is a basic history, not analytics.
        let kept = Array(records.sorted { $0.scheduledStart > $1.scheduledStart }.prefix(400))
        if let data = try? JSONEncoder().encode(kept) {
            try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        }
    }
}
