import Foundation
import CoreGraphics

/// Chooses a target, applies smoothing/prediction and drives the HID layer.
final class AimController {
    private let hid = HIDInjector.shared
    private var cursor = CGPoint(x: 0.5, y: 0.5)
    private var touching = false
    private var lastSeen: [String: CGPoint] = [:]
    private var velocity = CGPoint.zero

    func reset() {
        if touching { hid.lift(at: cursor); touching = false }
        lastSeen.removeAll()
        velocity = .zero
    }

    private func target(_ boxes: [CGRect], fov: CGFloat) -> CGRect? {
        let c = CGPoint(x: 0.5, y: 0.5)
        var best: CGRect?
        var bestD = CGFloat.greatestFiniteMagnitude
        for b in boxes {
            let p = CGPoint(x: b.midX, y: b.midY)
            let d = hypot(p.x - c.x, p.y - c.y)
            guard d < fov else { continue }
            // prefer closer to crosshair, weighted by size (bigger = nearer)
            let score = d - b.height * 0.25
            if score < bestD { bestD = score; best = b }
        }
        return best
    }

    func update(boxes: [CGRect], settings s: Settings, gateOpen: Bool, now: TimeInterval) {
        guard s.aimEnabled, gateOpen, !boxes.isEmpty else {
            if touching { hid.lift(at: cursor); touching = false }
            return
        }
        guard let b = target(boxes, fov: CGFloat(s.fov)) else {
            if touching { hid.lift(at: cursor); touching = false }
            return
        }

        // head point: top-center of the box, pulled down slightly
        let head = CGPoint(x: b.midX, y: b.minY + b.height * CGFloat(s.headOffset))

        // velocity estimate for prediction
        let key = "\(Int(b.midX * 100))-\(Int(b.midY * 100))"
        if let prev = lastSeen[key] {
            velocity.x = velocity.x * 0.6 + (head.x - prev.x) * 0.4
            velocity.y = velocity.y * 0.6 + (head.y - prev.y) * 0.4
        }
        lastSeen[key] = head

        let aim = CGPoint(x: head.x + velocity.x * CGFloat(s.prediction),
                          y: head.y + velocity.y * CGFloat(s.prediction))

        let k = CGFloat(s.smooth).clamped(0.08, 1)
        cursor.x += (aim.x - cursor.x) * k
        cursor.y += (aim.y - cursor.y) * k
        cursor.x = cursor.x.clamped(0.02, 0.98)
        cursor.y = cursor.y.clamped(0.02, 0.98)

        if !touching { hid.touch(cursor, down: true); touching = true }
        else { hid.move(to: cursor) }
    }
}