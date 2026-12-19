import UIKit
import SaberaAppSDK

// One centered, high-contrast bitmap per update. Reuse the same canvas slot.
enum GlassSign {
    static let imageID: Int32 = 0
    static func render(_ text: String, commands: CommandManager?) -> UIImage? {
        let w = 480, h = 224
        var pixels = [UInt8](repeating: 0, count: w * h)
        pixels.withUnsafeMutableBytes { buffer in
            guard let ctx = CGContext(data: buffer.baseAddress, width: w, height: h,
                bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(),
                bitmapInfo: CGImageAlphaInfo.none.rawValue) else { return }
            ctx.translateBy(x: 0, y: CGFloat(h))
            ctx.scaleBy(x: 1, y: -1)
            ctx.setShouldAntialias(false)
            ctx.setStrokeColor(gray: 1, alpha: 1)
            ctx.setLineCap(.round)
            ctx.setLineJoin(.round)
            if text == "○" {
                ctx.setLineWidth(22)
                ctx.strokeEllipse(in: CGRect(x: 144, y: 16, width: 192, height: 192))
                return
            }
            let angles: [Character: CGFloat] = ["→":0,"↘":1,"↓":2,"↙":3,"←":4,"↖":5,"↑":6,"↗":7]
            let angle = text.compactMap { angles[$0] }.first
            let wrong = text.hasPrefix("×")
            if let angle {
                ctx.saveGState()
                ctx.translateBy(x: wrong ? 139 : 111, y: 112)
                ctx.rotate(by: angle * .pi / 4)
                ctx.setLineWidth(21)
                ctx.move(to: CGPoint(x: -76, y: 0))
                ctx.addLine(to: CGPoint(x: 76, y: 0))
                ctx.move(to: CGPoint(x: 11, y: -65))
                ctx.addLine(to: CGPoint(x: 76, y: 0))
                ctx.addLine(to: CGPoint(x: 11, y: 65))
                ctx.strokePath()
                ctx.restoreGState()
            }
            UIGraphicsPushContext(ctx)
            defer { UIGraphicsPopContext() }
            func label(_ value: String, _ x: CGFloat, _ size: CGFloat) {
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: size, weight: .heavy), .foregroundColor: UIColor.white
                ]
                let bounds = (value as NSString).size(withAttributes: attrs)
                (value as NSString).draw(at: CGPoint(x: x - bounds.width/2, y: 112 - bounds.height/2),
                                         withAttributes: attrs)
            }
            if wrong { label("×", angle == nil ? 75 : 28, angle == nil ? 120 : 62) }
            let prompt = text.hasPrefix("近づける") || text.hasPrefix("少し離す")
            if prompt { label(String(text.prefix(4)), 107, 50) }
            let split = angle != nil || prompt
            label(String(text.suffix(2)), split ? 351 : (wrong ? 295 : 240), split ? 146 : 178)
        }
        let image = CGDataProvider(data: Data(pixels) as CFData).flatMap {
            CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: w,
                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [], provider: $0,
                    decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        }.map { UIImage(cgImage: $0) }
        guard let commands else { return image }
        let bytes = KotlinByteArray(size: Int32(pixels.count))
        for i in pixels.indices where pixels[i] >= 128 { bytes.set(index: Int32(i), value: -1) }
        commands.sendCanvasImage(id: imageID, x: 48, y: 68, width: Int32(w), height: Int32(h), grayscale: bytes)
        return image
    }
}
