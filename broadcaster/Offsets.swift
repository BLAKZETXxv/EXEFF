import Foundation

/// Signature + field-offset table, loaded from the App Group or a remote URL.
struct Offsets {

    struct Sig {
        let name: String
        let pattern: PatternScanner.Pattern
        let chain: [Int64]
        let ripRelative: Bool
    }

    struct Fields {
        var position: Int64 = 0
        var health: Int64 = 0
        var team: Int64 = 0
        var name: Int64 = 0
        var isDead: Int64 = 0
    }

    var signatures: [Sig] = []
    var fields = Fields()
    var entityStride: Int64 = 8
    var maxEntities = 64
    var viewMatrixAdd: Int64 = 0

    static func load() -> Offsets? {
        var data: Data?
        if let p = Settings.path("offsets.json") { data = try? Data(contentsOf: p) }
        if data == nil, let url = URL(string: Settings.shared.remoteSource), !Settings.shared.remoteSource.isEmpty {
            data = try? Data(contentsOf: url)
        }
        guard let d = data, let root = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
            return nil
        }
        var o = Offsets()
        if let arr = root["signatures"] as? [[String: Any]] {
            for s in arr {
                guard let name = s["name"] as? String,
                      let pat = s["pattern"] as? String,
                      let p = PatternScanner.Pattern(pat) else { continue }
                let chain = (s["chain"] as? [NSNumber])?.map { $0.int64Value } ?? [0]
                o.signatures.append(Sig(name: name, pattern: p, chain: chain,
                                        ripRelative: s["rip"] as? Bool ?? false))
            }
        }
        if let f = root["fields"] as? [String: NSNumber] {
            if let v = f["position"] { o.fields.position = v.int64Value }
            if let v = f["health"] { o.fields.health = v.int64Value }
            if let v = f["team"] { o.fields.team = v.int64Value }
            if let v = f["name"] { o.fields.name = v.int64Value }
            if let v = f["isDead"] { o.fields.isDead = v.int64Value }
        }
        if let v = root["entityStride"] as? NSNumber { o.entityStride = v.int64Value }
        if let v = root["maxEntities"] as? NSNumber { o.maxEntities = v.intValue }
        if let v = root["viewMatrixAdd"] as? NSNumber { o.viewMatrixAdd = v.int64Value }
        return o.signatures.isEmpty ? nil : o
    }
}