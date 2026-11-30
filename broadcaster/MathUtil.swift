import Foundation
import CoreGraphics

struct Vec3 { var x: Float = 0; var y: Float = 0; var z: Float = 0 }

struct Vec2 { var x: Float = 0; var y: Float = 0 }

struct Mat4 {
    var m: [Float] = Array(repeating: 0, count: 16)
    init(_ a: [Float]) { if a.count == 16 { m = a } }
}

enum W2S {
    /// Returns normalized screen point (0..1) or nil when behind the camera.
    static func project(_ w: Vec3, _ vp: Mat4) -> Vec2? {
        let m = vp.m
        let cx = m[0] * w.x + m[4] * w.y + m[8] * w.z + m[12]
        let cy = m[1] * w.x + m[5] * w.y + m[9] * w.z + m[13]
        let cw = m[3] * w.x + m[7] * w.y + m[11] * w.z + m[15]
        guard cw > 0.001 else { return nil }
        let nx = cx / cw
        let ny = cy / cw
        return Vec2(x: (nx + 1) * 0.5, y: (1 - ny) * 0.5)
    }
}

extension Comparable {
    func clamped(_ lo: Self, _ hi: Self) -> Self { min(max(self, lo), hi) }
}