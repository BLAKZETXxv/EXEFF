import Foundation

enum EngineMode: String, Codable { case vision, memory }

struct Settings: Codable {
    static let shared = Settings()
    static let group = "group.com.rsvx7.ffexternal"
    static let fileName = "settings.json"

    var mode: EngineMode = .vision
    var aimEnabled = true
    var fov = 0.12
    var smooth = 0.45
    var prediction = 0.35
    var headOffset = 0.12
    var fireGateEnabled = false
    var fireGateX = 0.86
    var fireGateY = 0.72
    var espBox = true
    var espLine = false
    var espDistance = true
    var remoteSource = ""

    var offsets: [String: Any] = [:]
    var offsetsLoaded = false

    private static var dir: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)
    }

    static func path(_ name: String) -> URL? { dir?.appendingPathComponent(name) }

    mutating func load() {
        guard let p = Settings.path(Settings.fileName),
              let d = try? Data(contentsOf: p),
              let v = try? JSONDecoder().decode(Settings.self, from: d) else { return }
        self = v
    }

    func save() {
        guard let p = Settings.path(Settings.fileName),
              let d = try? JSONEncoder().encode(self) else { return }
        try? d.write(to: p, options: .atomic)
    }
}