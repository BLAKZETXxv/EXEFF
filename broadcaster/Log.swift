import Foundation
import os.log

enum Log {
    private static let log = OSLog(subsystem: "com.rsvx7.ffexternal", category: "engine")
    private static let queue = DispatchQueue(label: "log.q")
    private static let maxBytes = 256 * 1024

    static func d(_ s: String) {
        os_log("%{public}@", log: log, type: .debug, s)
        queue.async {
            guard let p = Settings.path("engine.log") else { return }
            let line = "\(Date().timeIntervalSince1970) \(s)\n"
            guard let data = line.data(using: .utf8) else { return }
            if let h = try? FileHandle(forWritingTo: p) {
                h.seekToEndOfFile(); h.write(data); try? h.close()
            } else {
                try? data.write(to: p)
            }
            if let sz = try? FileManager.default.attributesOfItem(atPath: p.path)[.size] as? Int, sz > maxBytes {
                try? FileManager.default.removeItem(at: p)
            }
        }
    }
}