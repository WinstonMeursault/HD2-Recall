import Foundation
import ImageIO
import UniformTypeIdentifiers

// Synthetic images and a disposable store. Optional paths exercise real icon containers.
@main
enum IconChecks {
    private static func sample(width: Int, height: Int, type: UTType = .png) -> Data {
        let context = bitmap(width, height)
        context.setFillColor(red: 1, green: 0.7, blue: 0, alpha: 0.5)
        context.fill(CGRect(x: width / 4, y: height / 4, width: width / 2, height: height / 2))
        let bytes = NSMutableData()
        let destination = CGImageDestinationCreateWithData(bytes, type.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(destination, context.makeImage()!, nil)
        precondition(CGImageDestinationFinalize(destination))
        return bytes as Data
    }

    private static func bitmap(_ width: Int, _ height: Int) -> CGContext {
        CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
    }

    private static func verify(_ data: Data, side: Int, transparency: Bool = true) {
        let source = CGImageSourceCreateWithData(data as CFData, nil)!
        precondition(CGImageSourceGetType(source) as String? == UTType.png.identifier)
        let image = CGImageSourceCreateImageAtIndex(source, 0, nil)!
        precondition(image.width == side && image.height == side)
        if transparency {
            let context = bitmap(side, side)
            context.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
            let pixels = context.data!.assumingMemoryBound(to: UInt8.self)
            precondition(pixels[3] == 0, "The transparent corner was filled")
            precondition((126...129).contains(pixels[((side / 2) * side + side / 2) * 4 + 3]),
                         "The centre lost its partial transparency")
        }
    }

    static func main() throws {
        let files = FileManager.default
        let root = files.temporaryDirectory.appendingPathComponent("Recall.IconChecks.\(UUID())")
        try files.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? files.removeItem(at: root) }
        let directory = root.appendingPathComponent("Recall/Icons")
        let store = CommandIconStore(directory: directory)
        let original = root.appendingPathComponent("source.png")
        let id = UUID()
        let stored = directory.appendingPathComponent(id.uuidString + ".png")
        let small = sample(width: 32, height: 32)
        let big = sample(width: 1024, height: 1024)
        let wide = sample(width: 96, height: 95)
        let jpeg = sample(width: 96, height: 96, type: .jpeg)
        let text = Data("Definitely not an image".utf8)
        var damaged = small
        let chunk = damaged.range(of: Data("IDAT".utf8))!
        damaged[chunk.upperBound + 1] ^= 0x15
        let broken = [text, Data(big.prefix(48)), damaged, Data(small.dropLast()), Data(jpeg.dropLast(128))]

        func convert(_ data: Data) throws -> Data {
            try data.write(to: original)
            return try CommandIconStore.importPNG(from: original)
        }
        verify(try convert(small), side: 32)
        verify(try convert(jpeg), side: 96, transparency: false)
        do {
            _ = try convert(wide)
            preconditionFailure("Accepted non-square image")
        } catch CommandIconStore.ImportError.notSquare {}
        for bad in broken {
            do {
                _ = try convert(bad)
                preconditionFailure("Accepted corrupt image of size \(bad.count)")
            } catch CommandIconStore.ImportError.unreadable {}
        }

        let scaled = try convert(big)
        verify(scaled, side: 192)
        precondition(store.read(id: id) == nil && !files.fileExists(atPath: directory.path))
        try store.write(scaled, id: id)
        try files.removeItem(at: original)
        precondition(CommandIconStore(directory: directory).read(id: id)?.bytes == scaled)
        precondition(files.fileExists(atPath: stored.path))
        try store.write(small, id: id)
        let invalid = broken + [wide, jpeg, big, Data(repeating: 0, count: 1024 * 1024)]
        for bad in invalid {
            do {
                try store.write(bad, id: id)
                preconditionFailure("Accepted invalid icon data")
            } catch CommandIconStore.ImportError.invalidPNG {}
            precondition(store.read(id: id)?.bytes == small, "Failed write replaced a valid icon")
        }
        for bad in invalid {
            try bad.write(to: stored)
            precondition(store.read(id: id) == nil, "Read malformed or oversized data")
        }
        let other = UUID()
        try store.write(scaled, id: other)
        store.remove(id: id)
        store.remove(id: id)
        precondition(!files.fileExists(atPath: stored.path) && store.read(id: other)?.bytes == scaled)
        for path in CommandLine.arguments.dropFirst() {
            let png = try CommandIconStore.importPNG(from: URL(fileURLWithPath: path))
            try store.write(png, id: id)
            precondition(store.read(id: id)?.bytes == png)
            let source = CGImageSourceCreateWithData(png as CFData, nil)!
            let icon = CGImageSourceCreateImageAtIndex(source, 0, nil)!
            precondition(icon.width == icon.height && icon.width <= 192)
            print("Imported \(URL(fileURLWithPath: path).lastPathComponent) at \(icon.width)×\(icon.height)")
        }
        print("Custom icon import, transparency, isolated persistence and rejection checks passed")
    }
}
