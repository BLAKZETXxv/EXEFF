import Foundation

struct Entity {
    var screen: Vec2
    var headScreen: Vec2
    var world: Vec3
    var distance: Float
    var team: Int32
    var health: Float
}

struct Frame {
    var entities: [Entity] = []
    var localTeam: Int32 = -1
    var ok = false
}

/// Resolves the game structures once, then reads entities every frame.
final class GameModel {
    private let mem = MemoryReader.shared
    private var offsets: Offsets?
    private var anchors: [String: UInt64] = [:]
    private(set) var resolved = false
    private(set) var lastResolve = Date.distantPast

    func configure(_ o: Offsets) {
        offsets = o
        resolved = false
    }

    func resolveIfNeeded() -> Bool {
        if resolved { return true }
        guard Date().timeIntervalSince(lastResolve) > 2 else { return false }
        lastResolve = Date()
        guard let o = offsets, mem.attach() else { return false }

        // Read the executable __TEXT once and scan it for every signature.
        let scanLen = Int(min(mem.mainImageSize, 96 * 1024 * 1024))
        guard let text = mem.read(mem.mainImage, scanLen) else {
            Log.d("resolve: cannot read __TEXT")
            return false
        }

        for sig in o.signatures {
            guard let hit = PatternScanner.scan(text, base: mem.mainImage, pattern: sig.pattern) else {
                Log.d("resolve: signature missing \(sig.name)")
                continue
            }
            guard let target = mem.chain(hit, sig.chain) else {
                Log.d("resolve: chain broken \(sig.name)")
                continue
            }
            anchors[sig.name] = target
            Log.d("resolve: \(sig.name) -> 0x\(String(target, radix: 16))")
        }

        resolved = anchors["localPlayer"] != nil
        return resolved
    }

    func readFrame(screenAspect: Float) -> Frame {
        var f = Frame()
        guard resolved, let o = offsets,
              let lpAddr = anchors["localPlayer"],
              let lp = mem.readU64(lpAddr),
              let vmAddr = anchors["viewMatrix"],
              let vm = mem.readMat4(vmAddr &+ UInt64(bitPattern: o.viewMatrixAdd)) else {
            return f
        }

        if o.fields.team != 0, let t = mem.read(lp &+ UInt64(bitPattern: o.fields.team)) {
            f.localTeam = t.withUnsafeBytes { $0.load(as: Int32.self) }
        }

        guard let listAnchor = anchors["entityList"],
              let countAnchor = anchors["entityCount"],
              let list = mem.readU64(listAnchor),
              let countRaw = mem.readU32(countAnchor) else { return f }

        let count = min(Int(countRaw), o.maxEntities)
        for i in 0..<count {
            guard let e = mem.readU64(list &+ UInt64(Int64(i) * o.entityStride)),
                  e > 0x100000000, e != lp,
                  let pos = mem.readVec3(e &+ UInt64(bitPattern: o.fields.position)) else { continue }

            if o.fields.isDead != 0, let d = mem.read(e &+ UInt64(bitPattern: o.fields.isDead), 1),
               d.first == 1 { continue }
            if o.fields.health != 0, let h = mem.read(e &+ UInt64(bitPattern: o.fields.health), 4) {
                let hp = h.withUnsafeBytes { $0.load(as: Float.self) }
                if hp <= 0 || hp > 1000 { continue }
            }
            if o.fields.team != 0, f.localTeam >= 0, let tb = mem.read(e &+ UInt64(bitPattern: o.fields.team), 4) {
                if tb.withUnsafeBytes({ $0.load(as: Int32.self) }) == f.localTeam { continue }
            }

            guard let feet = W2S.project(pos, vm) else { continue }
            var head = pos; head.y += 1.75
            guard let headP = W2S.project(head, vm) else { continue }
            guard feet.x > -0.2, feet.x < 1.2, feet.y > -0.2, feet.y < 1.2 else { continue }

            let dx = pos.x - 0, dz = pos.z - 0
            f.entities.append(Entity(screen: feet, headScreen: headP, world: pos,
                                     distance: sqrt(dx * dx + dz * dz), team: 0, health: 100))
        }
        f.ok = true
        return f
    }
}