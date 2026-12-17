// From the repository root:
// swiftc Recall/App/Brand.swift Tools/MakeIcon.swift -o /tmp/MakeIcon
// /tmp/MakeIcon /tmp/Recall.iconset
// iconutil -c icns -o Recall/Recall.icns /tmp/Recall.iconset
import AppKit

@main
enum MakeIcon {
    static func main() throws {
        let path = CommandLine.arguments.dropFirst().first ?? "/tmp/Recall.iconset"
        let output = URL(fileURLWithPath: path, isDirectory: true)
        try FileManager.default.createDirectory(at: output, withIntermediateDirectories: true)
        for size in [16, 32, 128, 256, 512] {
            for scale in 1...2 {
                let name = "icon_\(size)x\(size)\(scale == 2 ? "@2x" : "").png"
                try render(pixels: size * scale).write(to: output.appendingPathComponent(name))
            }
        }
    }

    // Two smooth curves per corner leave the straight portions of each edge flat.
    static func tile(inset: CGFloat) -> NSBezierPath {
        let path = NSBezierPath()
        path.move(to: NSPoint(x: 512, y: 100))
        var turn = AffineTransform.identity
        turn.translate(x: 512, y: 512)
        turn.rotate(byDegrees: -90)
        turn.translate(x: -512, y: -512)
        for _ in 0..<4 {
            path.line(to: NSPoint(x: 640, y: 100))
            path.curve(to: NSPoint(x: 870, y: 154), controlPoint1: NSPoint(x: 772, y: 100),
                       controlPoint2: NSPoint(x: 825, y: 109))
            path.curve(to: NSPoint(x: 924, y: 384), controlPoint1: NSPoint(x: 915, y: 199),
                       controlPoint2: NSPoint(x: 924, y: 252))
            path.transform(using: turn)
        }
        path.close()
        var shrink = AffineTransform.identity
        shrink.translate(x: 512, y: 512)
        shrink.scale(1 - inset / 412)
        shrink.translate(x: -512, y: -512)
        path.transform(using: shrink)
        return path
    }

    static func render(pixels: Int) -> Data {
        let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                                      bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                      colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        let context = NSGraphicsContext(bitmapImageRep: bitmap)!
        NSGraphicsContext.current = context
        let cg = context.cgContext
        let scale = CGFloat(pixels) / 1024
        cg.scaleBy(x: scale, y: scale)

        func rgb(_ n: Int) -> NSColor {
            NSColor(srgbRed: CGFloat(n >> 16) / 255, green: CGFloat(n >> 8 & 255) / 255,
                    blue: CGFloat(n & 255) / 255, alpha: 1)
        }
        func withShadow(_ offset: CGFloat, _ blur: CGFloat, draw: () -> Void) {
            cg.saveGState()
            cg.setShadow(offset: CGSize(width: 0, height: -offset * scale), blur: blur * scale,
                         color: NSColor.black.withAlphaComponent(0.5).cgColor)
            draw()
            cg.restoreGState()
        }

        let outer = tile(inset: 0)
        withShadow(12, 24) {
            NSColor.black.setFill()
            outer.fill()
        }
        NSGradient(starting: rgb(0x080b0f), ending: rgb(0x88929c))!.draw(in: outer, angle: 90)
        NSGradient(colors: [rgb(0x101318), rgb(0x1c2128), rgb(0x39414a)])!
            .draw(in: tile(inset: 6), angle: 80)

        let width: CGFloat = pixels <= 32 ? 704 : 648
        let rect = NSRect(x: 512 - width / 2, y: 520 - width / 2, width: width, height: width)
        let mark = recallMark(size: width, color: .white)
        mark.cacheMode = .never
        if pixels > 32 {
            withShadow(9, 15) {
                let depth = recallMark(size: width, color: rgb(0x925100))
                depth.cacheMode = .never
                depth.draw(in: rect.offsetBy(dx: 0, dy: -7))
            }
        }
        cg.beginTransparencyLayer(auxiliaryInfo: nil)
        mark.draw(in: rect)
        cg.setBlendMode(.sourceAtop)
        NSGradient(starting: rgb(0xffb91c), ending: rgb(0xffe660))!.draw(in: rect, angle: 90)
        cg.endTransparencyLayer()
        return bitmap.representation(using: .png, properties: [:])!
    }
}
