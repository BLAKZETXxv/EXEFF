import Foundation
import CoreVideo

/// Detects saturated enemy-outline pixels and groups them into boxes.
/// Works with zero offsets; tuned for the red enemy outline.
struct VisionDetector {
    private let step = 4
    private let minArea = 90

    func detect(_ pb: CVPixelBuffer) -> [CGRect] {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return [] }
        let w = CVPixelBufferGetWidth(pb)
        let h = CVPixelBufferGetHeight(pb)
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        let gw = w / step, gh = h / step
        guard gw > 8, gh > 8 else { return [] }

        var grid = [Bool](repeating: false, count: gw * gh)
        let px = base.assumingMemoryBound(to: UInt8.self)

        for gy in 0..<gh {
            let row = gy * step
            for gx in 0..<gw {
                let o = row * bpr + gx * step * 4
                let b = Float(px[o]), g = Float(px[o + 1]), r = Float(px[o + 2])
                let maxc = max(r, g, b), minc = min(r, g, b)
                let sat = maxc > 1 ? (maxc - minc) / maxc : 0
                // strong red, reasonably bright, not white/gray UI
                if r > 105, sat > 0.55, g < r * 0.72, b < r * 0.72 {
                    grid[gy * gw + gx] = true
                }
            }
        }

        var boxes: [CGRect] = []
        var seen = [Bool](repeating: false, count: grid.count)
        var stack: [Int] = []

        for i in 0..<grid.count where grid[i] && !seen[i] {
            stack.removeAll(keepingCapacity: true)
            stack.append(i)
            seen[i] = true
            var minX = gw, maxX = 0, minY = gh, maxY = 0, area = 0
            while let cur = stack.popLast() {
                let cx = cur % gw, cy = cur / gw
                area += 1
                minX = min(minX, cx); maxX = max(maxX, cx)
                minY = min(minY, cy); maxY = max(maxY, cy)
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = cx + dx, ny = cy + dy
                        guard nx >= 0, ny >= 0, nx < gw, ny < gh else { continue }
                        let n = ny * gw + nx
                        if grid[n] && !seen[n] { seen[n] = true; stack.append(n) }
                    }
                }
            }
            guard area >= minArea else { continue }
            let bw = Float(maxX - minX), bh = Float(maxY - minY)
            guard bh > 3, bw > 1, bh > bw * 0.6 else { continue }
            boxes.append(CGRect(x: CGFloat(minX * step) / CGFloat(w),
                                y: CGFloat(minY * step) / CGFloat(h),
                                width: CGFloat((maxX - minX) * step) / CGFloat(w),
                                height: CGFloat((maxY - minY) * step) / CGFloat(h)))
        }
        return boxes
    }
}