// Compiled into BOTH the app and the widget extension (the stop intent may log from either).
import Foundation
import os

extension Notification.Name {
    static let wakeLockLogChanged = Notification.Name("wakeLockLogChanged")
}

/// Append-only, timestamped diagnostic log. Persisted to Application Support so it survives
/// relaunches and can be exported from the app (Diagnostics → Share).
final class DiagnosticLog: @unchecked Sendable {
    static let shared = DiagnosticLog()

    let url: URL
    private let queue = DispatchQueue(label: "wakelock.diagnostics")
    private let osLog = Logger(subsystem: "WakeLock", category: "diagnostics")

    private init() {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        url = dir.appendingPathComponent("wakelock-diagnostics.log")
    }

    func log(_ message: String) {
        let line = "\(DiagnosticLog.timestamp(Date())) \(message)\n"
        osLog.log("\(message, privacy: .public)")
        queue.sync {
            let data = Data(line.utf8)
            if let handle = try? FileHandle(forWritingTo: url) {
                defer { try? handle.close() }
                _ = try? handle.seekToEnd()
                try? handle.write(contentsOf: data)
            } else {
                try? data.write(to: url, options: .atomic)
            }
        }
        DispatchQueue.main.async {
            NotificationCenter.default.post(name: .wakeLockLogChanged, object: nil)
        }
    }

    func read() -> String {
        queue.sync { (try? String(contentsOf: url, encoding: .utf8)) ?? "" }
    }

    func clear() {
        queue.sync { try? FileManager.default.removeItem(at: url) }
        log("Log cleared")
    }

    static func timestamp(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS"
        return f.string(from: date)
    }

    static func clock(_ date: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss"
        return f.string(from: date)
    }
}
