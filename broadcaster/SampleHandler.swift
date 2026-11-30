import ReplayKit
import AVFoundation
import UIKit
import CoreVideo

final class SampleHandler: RPBroadcastSampleHandler {

    private var settings = Settings()
    private let pip = PiPOverlay()
    private let model = GameModel()
    private let vision = VisionDetector()
    private let aim = AimController()
    private let hid = HIDInjector.shared

    private var frameCount = 0
    private var lastFrameTime: CFTimeInterval = 0
    private var started = false
    private var statusText = ""

    // MARK: lifecycle

    override func broadcastStarted(withSetupInfo setupInfo: [String: NSObject]?) {
        settings.load()
        hid.start()
        pip.onStop = { Log.d("handler: pip closed") }
        pip.start()
        started = true

        if settings.mode == .memory {
            if let o = Offsets.load() {
                model.configure(o)
                statusText = "memory: resolving"
            } else {
                statusText = "memory: no offsets"
                Log.d("handler: offsets unavailable, staying in vision")
            }
        } else {
            statusText = "vision"
        }
        Log.d("handler: started mode=\(settings.mode.rawValue)")
    }

    override func broadcastPaused() { aim.reset() }

    override func broadcastResumed() {
        settings.load()
        hid.start()
    }

    override func broadcastFinished() {
        aim.reset()
        pip.stop()
        hid.stop()
        MemoryReader.shared.detach()
        started = false
        Log.d("handler: finished")
    }

    // MARK: frame loop

    override func processSampleBuffer(_ sampleBuffer: CMSampleBuffer, with type: RPSampleBufferType) {
        guard started else { return }

        guard type == .video else {
            pip.present(sampleBuffer)
            return
        }

        let now = CACurrentMediaTime()
        if now - lastFrameTime < 1.0 / 30.0 {
            pip.present(sampleBuffer)
            return
        }
        lastFrameTime = now
        frameCount += 1

        pip.present(sampleBuffer)

        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        let gateOpen = !settings.fireGateEnabled || isFiring(pb)

        var items: [OverlayRenderer.Item] = []
        var boxes: [CGRect] = []
        var aimPoint: CGPoint?

        if settings.mode == .memory, model.resolveIfNeeded() {
            let frame = model.readFrame(screenAspect: 1)
            if frame.ok {
                statusText = "memory: \(frame.entities.count)"
                for e in frame.entities {
                    let h = CGFloat(e.screen.y - e.headScreen.y)
                    let w = max(0.02, h * 0.55)
                    let rect = CGRect(x: CGFloat(e.screen.x) - w / 2, y: CGFloat(e.headScreen.y),
                                      width: w, height: max(0.02, h))
                    items.append(.init(rect: rect, distance: e.distance))
                    boxes.append(rect)
                }
            }
        } else {
            boxes = vision.detect(pb)
            statusText = "vision: \(boxes.count)"
            for b in boxes { items.append(.init(rect: b, distance: 0)) }
        }

        aim.update(boxes: boxes, settings: settings, gateOpen: gateOpen, now: now)
        if settings.aimEnabled, gateOpen, !boxes.isEmpty { aimPoint = CGPoint(x: 0.5, y: 0.5) }

        let dist = settings.espDistance && settings.mode == .memory
        pip.update(items: settings.espBox || settings.espLine || dist ? items : [],
                   fov: CGFloat(settings.fov),
                   box: settings.espBox,
                   line: settings.espLine,
                   dist: dist,
                   aim: aimPoint,
                   status: frameCount % 30 == 0 ? statusText : "")
    }

    /// Looks at the fire-button region for a bright/red pixel.
    private func isFiring(_ pb: CVPixelBuffer) -> Bool {
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddress(pb) else { return false }
        let w = CVPixelBufferGetWidth(pb), h = CVPixelBufferGetHeight(pb)
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        let cx = Int(Double(w) * settings.fireGateX)
        let cy = Int(Double(h) * settings.fireGateY)
        let px = base.assumingMemoryBound(to: UInt8.self)
        var bright = 0
        for dy in -3...3 {
            for dx in -3...3 {
                let x = min(max(cx + dx, 0), w - 1), y = min(max(cy + dy, 0), h - 1)
                let o = y * bpr + x * 4
                let lum = Int(px[o + 2]) + Int(px[o + 1]) + Int(px[o])
                if lum > 300 { bright += 1 }
            }
        }
        return bright >= 6
    }
}