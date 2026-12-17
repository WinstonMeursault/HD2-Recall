// Compile with Recall/Overlay/PanelMotion.swift. Renders entirely offline.
// Usage: MotionPreview <output.mp4> [directory containing the four @2x HUD renders]
import AVFoundation
import CoreGraphics
import ImageIO

private let width = 1280, height = 800, fps = 60
private let screen = CGRect(x: 0, y: 0, width: width, height: height)
private let rgb = CGColorSpace(name: CGColorSpace.sRGB)!
private let bitmap = CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue

private func desktop() -> CGImage {
    let c = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8,
                      bytesPerRow: 0, space: rgb, bitmapInfo: bitmap)!
    func gradient(_ colors: [CGFloat]) -> CGGradient {
        CGGradient(colorSpace: rgb, colorComponents: colors, locations: nil, count: colors.count / 4)!
    }
    func glow(_ point: CGPoint, _ radius: CGFloat, _ color: [CGFloat]) {
        let g = gradient(color + Array(color.prefix(3)) + [0])
        c.drawRadialGradient(g, startCenter: point, startRadius: 0, endCenter: point, endRadius: radius, options: [])
    }
    c.drawLinearGradient(gradient([0.21, 0.44, 0.78, 1, 0.54, 0.76, 0.95, 1, 0.81, 0.91, 0.99, 1]),
                         start: .zero, end: CGPoint(x: width, y: height), options: [])
    glow(CGPoint(x: 70, y: 760), 690, [0.95, 0.98, 1, 0.88])
    glow(CGPoint(x: 550, y: 240), 510, [0.29, 0.93, 0.98, 0.38])
    for y in [410, 250] {
        c.saveGState()
        c.move(to: .zero)
        c.addLine(to: CGPoint(x: 0, y: y))
        c.addCurve(to: CGPoint(x: 1280, y: y + 270), control1: CGPoint(x: 570, y: y - 330),
                   control2: CGPoint(x: 660, y: y + 450))
        c.addLine(to: CGPoint(x: 1280, y: 0))
        c.clip()
        c.drawLinearGradient(gradient([0.3, 0.33, 0.83, 0.6, 0.75, 0.88, 1, 0.52]),
                             start: CGPoint(x: 200, y: 0), end: CGPoint(x: 500, y: 700),
                             options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }
    return c.makeImage()!
}

// Solve x(t) before evaluating y(t), like a Core Animation timing function.
private func ease(_ x: Double, _ x1: Double, _ y1: Double, _ x2: Double, _ y2: Double) -> Double {
    guard x > 0, x < 1 else { return x <= 0 ? 0 : 1 }
    func cubic(_ t: Double, _ a: Double, _ b: Double) -> Double {
        let u = 1 - t
        return 3 * t * u * (u * a + t * b) + t * t * t
    }
    var low = 0.0, high = 1.0
    for _ in 0..<16 {
        let t = (low + high) / 2
        if cubic(t, x1, x2) < x { low = t } else { high = t }
    }
    return cubic((low + high) / 2, y1, y2)
}

private struct Scene {
    let frames: [CGImage]
    let wallpaper = desktop()
    let drift = Drift(seed: 17)

    init(folder: URL) throws {
        frames = try ["Ready", "FirstKey", "Typing", "Matched"].map { name in
            let url = folder.appendingPathComponent(name + ".png")
            guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let image = CGImageSourceCreateImageAtIndex(source, 0, nil) else {
                throw CocoaError(.fileReadCorruptFile, userInfo: [NSFilePathErrorKey: url.path])
            }
            return image
        }
    }

    func draw(_ c: CGContext, at time: Double) {
        let t = time - 0.3
        let panelTime = t - 0.105
        let sinceHit = t - 5.45
        let entering = 1 - ease(panelTime / 0.48, 0.16, 0.88, 0.22, 1)
        let leaving = ease(sinceHit / 0.36, 0.42, 0, 0.68, 0.50)
        let dim = ease(t / 0.46, 0.33, 0, 0.42, 1)
            * (1 - ease(sinceHit / (0.36 * 0.90), 0.42, 0, 0.68, 0.50))
        c.draw(wallpaper, in: screen)
        if dim > 0 {
            let gray: CGFloat = 16 / 255
            c.setFillColor(red: gray, green: gray, blue: gray, alpha: 0.36 * dim)
            c.fill(screen)
        }

        let opacity = ease(panelTime / 0.34, 0.16, 0.88, 0.22, 1) * (1 - leaving)
        guard opacity > 0 else { return }
        let scale = 1.5 // video pixels per point
        let inset = 32.0 - 28.0 // screen margin minus transparent padding in the @2x captures
        let w = Double(frames[0].width) / 2, h = Double(frames[0].height) / 2
        let p = drift.offset(at: t)
        let zoom = scale * (1 - 0.03 * entering - 0.015 * leaving)
        let centerX = screen.maxX + scale * (-inset - w / 2 + 16 * entering + 12 * leaving)
        let centerY = screen.maxY + scale * (-inset - h / 2 + 4 * entering + 3 * leaving)
        let rect = CGRect(x: centerX + zoom * (p.x - w / 2), y: centerY + zoom * (p.y - h / 2),
                          width: w * zoom, height: h * zoom)
        let first = ease((t - 3.45) / 0.09, 0, 0, 0.58, 1)
        let typing = ease((t - 4.45) / 0.09, 0, 0, 0.58, 1)
        let matched = ease(sinceHit / 0.09, 0, 0, 0.58, 1)
        c.saveGState()
        c.setAlpha(opacity)
        c.beginTransparencyLayer(in: rect.integral, auxiliaryInfo: nil)
        c.setBlendMode(.plusLighter)
        c.interpolationQuality = .high
        // Quartz quantizes fractional bitmap placement. Blend adjacent pixel
        // positions so even movement of just a few points remains fluid at 60 Hz.
        let x = floor(rect.minX), y = floor(rect.minY)
        let dx = rect.minX - x, dy = rect.minY - y
        for (frame, weight) in zip(frames, [1 - first, first - typing, typing - matched, matched]) where weight > 0 {
            for (px, wx) in [(x, 1 - dx), (x + 1, dx)] where wx > 0 {
                for (py, wy) in [(y, 1 - dy), (y + 1, dy)] where wy > 0 {
                    c.setAlpha(weight * wx * wy)
                    c.draw(frame, in: CGRect(origin: CGPoint(x: px, y: py), size: rect.size))
                }
            }
        }
        c.endTransparencyLayer()
        c.restoreGState()
    }
}

@main
enum MotionPreview {
    static func main() {
        let args = CommandLine.arguments
        guard (2...3).contains(args.count), args[1].lowercased().hasSuffix(".mp4") else {
            print("Usage: MotionPreview <output.mp4> [directory with Ready.png, FirstKey.png, Typing.png, Matched.png]")
            exit(2)
        }
        do { try render(args) }
        catch {
            print("MotionPreview failed: \(error)")
            exit(1)
        }
    }

    static func render(_ args: [String]) throws {
        let output = URL(fileURLWithPath: args[1])
        let folder = output.deletingLastPathComponent()
        let scene = try Scene(folder: args.count > 2 ? URL(fileURLWithPath: args[2], isDirectory: true) : folder)
        let temporary = folder.appendingPathComponent(UUID().uuidString + ".mp4")
        defer { try? FileManager.default.removeItem(at: temporary) }
        let writer = try AVAssetWriter(outputURL: temporary, fileType: .mp4)
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: [
            AVVideoCodecKey: AVVideoCodecType.h264, AVVideoWidthKey: width, AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [AVVideoAverageBitRateKey: 6_000_000, AVVideoExpectedSourceFrameRateKey: fps]
        ])
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: [
            kCVPixelBufferWidthKey as String: width, kCVPixelBufferHeightKey as String: height,
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA
        ])
        writer.add(input)
        guard writer.startWriting() else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<(fps * 13 / 2) {
            let deadline = Date().addingTimeInterval(10)
            while !input.isReadyForMoreMediaData {
                guard writer.status == .writing, Date() < deadline else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
                Thread.sleep(forTimeInterval: 0.003)
            }
            try autoreleasepool {
                var pixel: CVPixelBuffer?
                guard let pool = adaptor.pixelBufferPool,
                      CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixel) == kCVReturnSuccess,
                      let pixel, CVPixelBufferLockBaseAddress(pixel, []) == kCVReturnSuccess else {
                    throw writer.error ?? CocoaError(.fileWriteUnknown)
                }
                let c = CGContext(data: CVPixelBufferGetBaseAddress(pixel), width: width, height: height,
                                  bitsPerComponent: 8, bytesPerRow: CVPixelBufferGetBytesPerRow(pixel),
                                  space: rgb, bitmapInfo: bitmap)!
                scene.draw(c, at: Double(frame) / Double(fps))
                CVPixelBufferUnlockBaseAddress(pixel, [])
                let pts = CMTime(value: Int64(frame), timescale: Int32(fps))
                guard adaptor.append(pixel, withPresentationTime: pts) else { throw writer.error ?? CocoaError(.fileWriteUnknown) }
            }
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        guard done.wait(timeout: .now() + 30) == .success, writer.status == .completed else {
            throw writer.error ?? CocoaError(.fileWriteUnknown)
        }
        if FileManager.default.fileExists(atPath: output.path) {
            _ = try FileManager.default.replaceItemAt(output, withItemAt: temporary)
        } else {
            try FileManager.default.moveItem(at: temporary, to: output)
        }
        print("Wrote \(output.path) • \(width)×\(height) • \(fps) fps • 6.5 s")
    }
}
