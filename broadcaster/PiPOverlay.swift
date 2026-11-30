import Foundation
import AVKit
import AVFoundation
import UIKit

/// Hosts the mirrored broadcast in a Picture-in-Picture window with an overlay on top.
final class PiPOverlay: NSObject {

    private var controller: AVPictureInPictureController?
    private let content = UIViewController()
    private let displayLayer = AVSampleBufferDisplayLayer()
    private let overlay = OverlayRenderer()
    private var running = false

    var onStop: (() -> Void)?

    func start() {
        guard !running, AVPictureInPictureController.isPictureInPictureSupported() else {
            Log.d("pip: unsupported")
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .moviePlayback, options: [.mixWithOthers])
            try session.setActive(true)
        } catch { Log.d("pip: audio \(error.localizedDescription)") }

        let host = UIView(frame: CGRect(x: 0, y: 0, width: 360, height: 640))
        host.backgroundColor = .black

        displayLayer.frame = host.bounds
        displayLayer.videoGravity = .resizeAspectFill
        displayLayer.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.layer.addSublayer(displayLayer)

        overlay.frame = host.bounds
        overlay.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.layer.addSublayer(overlay)

        content.view = host
        content.preferredContentSize = CGSize(width: 270, height: 480)

        let source = AVPictureInPictureController.ContentSource(
            activeVideoCallSourceView: host,
            contentViewController: content
        )
        controller = AVPictureInPictureController(contentSource: source)
        controller?.delegate = self
        controller?.canStartPictureInPictureAutomaticallyFromInline = true

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self = self, let c = self.controller, !c.isPictureInPictureActive else { return }
            c.startPictureInPicture()
            self.running = true
            Log.d("pip: start requested")
        }
    }

    func stop() {
        controller?.stopPictureInPicture()
        controller = nil
        running = false
        DispatchQueue.main.async {
            try? AVAudioSession.sharedInstance().setActive(false)
        }
    }

    func present(_ sample: CMSampleBuffer) {
        if displayLayer.status == .failed { displayLayer.flush() }
        guard displayLayer.isReadyForMoreMediaData else { return }
        displayLayer.enqueue(sample)
    }

    func update(_ items: [OverlayRenderer.Item], fov: CGFloat, box: Bool, line: Bool, dist: Bool,
                aim: CGPoint?, status: String) {
        overlay.items = items
        overlay.fovRadius = fov
        overlay.showBox = box
        overlay.showLine = line
        overlay.showDistance = dist
        overlay.aimPoint = aim
        overlay.status = status
        overlay.setNeedsDisplay()
    }
}

extension PiPOverlay: AVPictureInPictureControllerDelegate {
    func pictureInPictureControllerDidStopPictureInPicture(_ c: AVPictureInPictureController) {
        Log.d("pip: stopped")
        running = false
        onStop?()
    }
    func pictureInPictureController(_ c: AVPictureInPictureController, failedToStartPictureInPictureWithError e: Error) {
        Log.d("pip: failed \(e.localizedDescription)")
        running = false
    }
}