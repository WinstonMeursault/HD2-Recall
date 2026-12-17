import Foundation
import ImageIO
import UniformTypeIdentifiers
import zlib

struct CommandIconStore: Sendable {
    static let shared = CommandIconStore(directory: URL.applicationSupportDirectory
        .appending(path: "Recall/Icons", directoryHint: .isDirectory))

    private static let maxSide = 192
    // Even uncompressed 16-bit RGBA at 192×192 fits comfortably under this limit.
    private static let byteLimit = 512 * 1024
    private let directory: URL

    init(directory: URL) { self.directory = directory }

    enum ImportError: LocalizedError {
        case unreadable, notSquare, invalidPNG

        var errorDescription: String? {
            switch self {
            case .unreadable: return "无法读取图片，文件可能已损坏或格式不受支持。"
            case .notSquare: return "请选择宽高相同的正方形图片（1:1）。"
            case .invalidPNG: return "请使用边长不超过 192 像素的有效方形 PNG 图标。"
            }
        }
    }

    private static func size(_ source: CGImageSource, at index: Int) -> (width: Int, height: Int)? {
        guard let info = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let width = info[kCGImagePropertyPixelWidth] as? Int, width > 0,
              let height = info[kCGImagePropertyPixelHeight] as? Int, height > 0 else { return nil }
        return (width, height)
    }

    // An icon container can start with a tiny menu-bar representation.
    private static func preferredIndex(in source: CGImageSource, type: String) -> Int {
        var index = CGImageSourceGetPrimaryImageIndex(source)
        guard type == UTType.icns.identifier || type == UTType.ico.identifier else { return index }
        var best = 0
        for candidate in 0..<CGImageSourceGetCount(source) {
            if let s = size(source, at: candidate), s.width == s.height, s.width > best {
                best = s.width
                index = candidate
            }
        }
        return index
    }

    private static func validateSource(_ url: URL, type: String) throws {
        guard type == UTType.png.identifier || type == UTType.jpeg.identifier else { return }
        guard let bytes = try? Data(contentsOf: url, options: .alwaysMapped) else { throw ImportError.unreadable }
        if type == UTType.png.identifier {
            guard intactPNG(bytes) else { throw ImportError.unreadable }
        } else {
            // Some JPEG decoders silently fill missing scan data. A preview in the
            // EXIF header can have its own end marker, so check after the last scan.
            guard let scan = bytes.range(of: Data([0xff, 0xda]), options: .backwards),
                  let end = bytes.range(of: Data([0xff, 0xd9]), options: .backwards),
                  scan.upperBound < end.lowerBound else { throw ImportError.unreadable }
        }
    }

    static func importPNG(from url: URL) throws -> Data {
        let options = [kCGImageSourceShouldCache: false] as CFDictionary
        guard url.isFileURL, let source = CGImageSourceCreateWithURL(url as CFURL, options),
              let identifier = CGImageSourceGetType(source) as String?,
              identifier != UTType.pdf.identifier,
              CGImageSourceGetCount(source) > 0 else { throw ImportError.unreadable }
        let index = preferredIndex(in: source, type: identifier)
        guard let s = size(source, at: index) else { throw ImportError.unreadable }
        guard s.width == s.height else { throw ImportError.notSquare }
        try validateSource(url, type: identifier)

        let thumbnailOptions: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: min(s.width, maxSide),
            kCGImageSourceShouldCacheImmediately: true
        ]
        guard let image = CGImageSourceCreateThumbnailAtIndex(source, index, thumbnailOptions as CFDictionary),
              image.width == image.height, image.width <= maxSide,
              CGImageSourceGetStatusAtIndex(source, index) == .statusComplete else { throw ImportError.unreadable }

        let png = NSMutableData()
        guard let output = CGImageDestinationCreateWithData(png, UTType.png.identifier as CFString, 1, nil)
        else { throw ImportError.invalidPNG }
        CGImageDestinationAddImage(output, image, nil)
        guard CGImageDestinationFinalize(output), png.length <= byteLimit else { throw ImportError.invalidPNG }
        return png as Data
    }

    // ImageIO sometimes returns an apparently complete thumbnail for a PNG
    // with truncated data or invalid chunk checksums. Check the compressed bytes.
    private static func intactPNG(_ png: Data) -> Bool {
        png.withUnsafeBytes { bytes in
            func word(_ offset: Int) -> UInt32 {
                bytes.loadUnaligned(fromByteOffset: offset, as: UInt32.self).bigEndian
            }
            guard let base = bytes.bindMemory(to: UInt8.self).baseAddress else { return false }
            var cursor = 8 // ImageIO has already identified the PNG signature.
            while cursor <= bytes.count - 12 {
                let size = Int(word(cursor))
                let checksum = cursor + 8 + size
                guard checksum + 4 <= bytes.count,
                      crc32_z(0, base + cursor + 4, size + 4) == word(checksum) else { return false }
                if word(cursor + 4) == 0x49454E44 { return size == 0 && checksum + 4 == bytes.count } // IEND
                cursor = checksum + 4
            }
            return false
        }
    }

    // Only decode after checking dimensions, even for files already on disk.
    private static func decode(_ png: Data) -> CGImage? {
        guard png.count <= byteLimit, let source = CGImageSourceCreateWithData(png as CFData, nil),
              CGImageSourceGetType(source) as String? == UTType.png.identifier, intactPNG(png),
              CGImageSourceGetCount(source) == 1, let s = size(source, at: 0),
              s.width == s.height, s.width <= maxSide else { return nil }
        let options = [kCGImageSourceShouldCacheImmediately: true] as CFDictionary
        guard let image = CGImageSourceCreateImageAtIndex(source, 0, options),
              CGImageSourceGetStatusAtIndex(source, 0) == .statusComplete else { return nil }
        return image
    }

    private func file(_ id: UUID) -> URL { directory.appendingPathComponent(id.uuidString + ".png") }

    func write(_ png: Data, id: UUID) throws {
        guard Self.decode(png) != nil else { throw ImportError.invalidPNG }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try png.write(to: file(id), options: .atomic)
    }

    func read(id: UUID) -> (bytes: Data, image: CGImage)? {
        let url = file(id)
        guard let attributes = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              attributes.isRegularFile == true, let bytes = attributes.fileSize, bytes <= Self.byteLimit,
              let data = try? Data(contentsOf: url), let image = Self.decode(data) else { return nil }
        return (data, image)
    }

    func remove(id: UUID) {
        let url = file(id)
        guard (try? url.resourceValues(forKeys: [.isRegularFileKey]))?.isRegularFile == true else { return }
        try? FileManager.default.removeItem(at: url)
    }
}
