import Foundation
import UIKit

/// Draws ESP boxes, lines, distance and the FOV ring into a layer.
final class OverlayRenderer: CALayer {
    struct Item {
        let rect: CGRect
        let distance: Float
    }

    var items: [Item] = []
    var fovRadius: CGFloat = 0.12
    var showBox = true
    var showLine = false
    var showDistance = true
    var aimPoint: CGPoint?
    var status: String = ""

    override init() {
        super.init()
        contentsScale = UIScreen.main.scale
        isOpaque = false
        backgroundColor = nil
    }

    required init?(coder: NSCoder) { fatalError() }

    override func draw(in ctx: CGContext) {
        let w = bounds.width, h = bounds.height
        guard w > 1, h > 1 else { return }
        let size = max(1.4, w / 320)

        // FOV ring
        ctx.setStrokeColor(UIColor(red: 0.1, green: 0.85, blue: 1, alpha: 0.55).cgColor)
        ctx.setLineWidth(size * 0.9)
        let r = fovRadius * min(w, h)
        ctx.strokeEllipse(in: CGRect(x: w / 2 - r, y: h / 2 - r, width: r * 2, height: r * 2))

        for it in items {
            let rect = CGRect(x: it.rect.minX * w, y: it.rect.minY * h,
                              width: it.rect.width * w, height: it.rect.height * h)
            if showBox {
                ctx.setStrokeColor(UIColor(red: 0.2, green: 1, blue: 0.45, alpha: 0.95).cgColor)
                ctx.setLineWidth(size)
                ctx.stroke(rect.insetBy(dx: -1, dy: -1))
            }
            if showLine {
                ctx.setStrokeColor(UIColor(red: 0.2, green: 1, blue: 0.45, alpha: 0.35).cgColor)
                ctx.setLineWidth(size * 0.7)
                ctx.move(to: CGPoint(x: w / 2, y: h))
                ctx.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
                ctx.strokePath()
            }
            if showDistance {
                let text = String(format: "%.0fm", it.distance)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: max(8, w / 40), weight: .bold),
                    .foregroundColor: UIColor.white
                ]
                let str = NSAttributedString(string: text, attributes: attrs)
                let sz = str.size()
                let box = CGRect(x: rect.midX - sz.width / 2, y: rect.minY - sz.height, width: sz.width, height: sz.height)
                ctx.setFillColor(UIColor(white: 0, alpha: 0.45).cgColor)
                ctx.fill(box.insetBy(dx: -2, dy: -1))
                UIGraphicsPushContext(ctx)
                str.draw(at: box.origin)
                UIGraphicsPopContext()
            }
        }

        if let p = aimPoint {
            ctx.setFillColor(UIColor(red: 1, green: 0.3, blue: 0.3, alpha: 0.9).cgColor)
            ctx.fillEllipse(in: CGRect(x: p.x * w - size * 2, y: p.y * h - size * 2, width: size * 4, height: size * 4))
        }

        if !status.isEmpty {
            let attrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: max(8, w / 44), weight: .semibold),
                .foregroundColor: UIColor.systemYellow
            ]
            UIGraphicsPushContext(ctx)
            NSAttributedString(string: status, attributes: attrs).draw(at: CGPoint(x: 4, y: 4))
            UIGraphicsPopContext()
        }
    }
}