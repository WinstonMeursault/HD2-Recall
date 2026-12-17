import SwiftUI

// Finder stores icon centres in points from the top left, excluding the title bar.
private let width = 560, height = 350, left = 136, right = width - left, row = 158

private struct Backdrop: View {
    let version: String
    private let gold = Color(red: 1, green: 0.83, blue: 0.29)
    var body: some View {
        ZStack {
            Color(white: 0.085)
            HStack(spacing: 9) {
                Image(nsImage: recallMark(size: 22, color: NSColor(gold)))
                Text("RECALL").font(.system(size: 18, weight: .bold).width(.expanded)).tracking(3.2)
                Spacer()
                Text("v" + version).font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.horizontal, 48)
            .position(x: CGFloat(width / 2), y: 42)

            // Finder uses black filename labels over custom picture backgrounds.
            ForEach([left, right], id: \.self) { x in
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color(white: 0.93))
                    .frame(width: 176, height: 166)
                    .position(x: CGFloat(x), y: CGFloat(row + 12))
            }
            Image(systemName: "arrow.right").font(.system(size: 35, weight: .bold))
                .foregroundStyle(gold).position(x: CGFloat(width / 2), y: CGFloat(row))
            VStack(spacing: 8) {
                Text("将 Recall 拖到右侧的「应用程序」文件夹").font(.system(size: 16, weight: .semibold))
                Text("更新前，请先从菜单栏退出旧版。").font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.68))
            }
            .position(x: CGFloat(width / 2), y: 298)
        }
        .foregroundStyle(.white)
        .frame(width: CGFloat(width), height: CGFloat(height))
    }
}

// A fixed, one-leaf .DS_Store. No Finder scripting or preferences are involved.
// Format notes: https://metacpan.org/dist/Mac-Finder-DSStore/view/DSStoreFormat.pod
private extension Data {
    mutating func words(_ numbers: UInt32...) {
        for var value in numbers.map(\.bigEndian) {
            Swift.withUnsafeBytes(of: &value) { append(contentsOf: $0) }
        }
    }

    mutating func record(_ name: String, _ field: String, _ value: Data, type: String = "blob") {
        words(UInt32(name.utf16.count))
        append(name.data(using: .utf16BigEndian)!)
        append(contentsOf: (field + type).utf8)
        if type == "blob" { words(UInt32(value.count)) }
        append(value)
    }
}

private func store(alias: Data) throws -> Data {
    let window: [String: Any] = [
        "WindowBounds": "{{220, 160}, {\(width), \(height)}}", "ShowToolbar": false,
        "ShowStatusBar": false, "ShowPathbar": false, "ShowSidebar": false,
        "ContainerShowSidebar": false, "ShowTabView": false, "PreviewPaneVisibility": false
    ]
    let icons: [String: Any] = [
        "viewOptionsVersion": 1, "arrangeBy": "none", "iconSize": 96.0, "textSize": 13.0,
        "labelOnBottom": true, "showItemInfo": false, "showIconPreview": true,
        "scrollPositionX": 0.0, "scrollPositionY": 0.0, "gridSpacing": 64.0,
        "gridOffsetX": 0.0, "gridOffsetY": 0.0, "backgroundType": 2, "backgroundImageAlias": alias
    ]
    func plist(_ values: [String: Any]) throws -> Data {
        try PropertyListSerialization.data(fromPropertyList: values, format: .binary, options: 0)
    }

    // Three allocated blocks, offsets relative to byte four. The low five bits
    // encode log2(size). Block 0 is allocator metadata, 1 the tree, 2 the leaf.
    let records: UInt32 = 7
    var data = Data()
    data.words(1, 0x42756431, 2048, 2048, 2048) // Bud1
    data.count = 4 + 32
    data.words(2, 0, records, 1, 4096)
    data.count = 4 + 2048
    data.words(3, 0, 2048 | 11, 32 | 5, 4096 | 12)
    data.count = 4 + 2048 + 8 + 256 * 4
    data.words(1)
    data.append(contentsOf: "\u{04}DSDB".utf8)
    data.words(1)
    for power in 0..<32 {
        if (6...10).contains(power) || (13...30).contains(power) {
            data.words(1, 1 << power)
        } else {
            data.words(0)
        }
    }
    data.count = 4 + 4096
    data.words(0, records)
    data.record(".", "bwsp", try plist(window))
    data.record(".", "icvl", Data("icnv".utf8), type: "type")
    data.record(".", "icvp", try plist(icons))
    data.record(".", "vSrn", Data([0, 0, 0, 1]), type: "long")
    data.record(".", "vstl", Data("icnv".utf8), type: "type")
    for (name, x) in [("Applications", right), ("Recall.app", left)] {
        var location = Data()
        location.words(UInt32(x), UInt32(row), .max, 0xffff0000)
        data.record(name, "Iloc", location)
    }
    guard data.count <= 4 + 8192 else { throw CocoaError(.fileWriteOutOfSpace) }
    data.count = 4 + 8192
    return data
}

@main
private enum DiskLayout {
    @MainActor static func main() throws {
        let args = CommandLine.arguments
        guard args.count == 3 else { throw CocoaError(.fileReadInvalidFileName) }
        let root = URL(fileURLWithPath: args[1], isDirectory: true)
        let background = root.appendingPathComponent(".background.tiff")
        let metadata = root.appendingPathComponent(".DS_Store")
        if args[2] == "--verify" {
            // Check that the embedded Finder alias still resolves after a read-only remount.
            let contents = try Data(contentsOf: metadata)
            guard let marker = contents.range(of: Data("icvpblob".utf8)),
                  marker.upperBound + 4 <= contents.count else { throw CocoaError(.fileReadCorruptFile) }
            let size = Int(contents[marker.upperBound...].withUnsafeBytes { $0.loadUnaligned(as: UInt32.self).bigEndian })
            let start = marker.upperBound + 4
            guard start + size <= contents.count else { throw CocoaError(.fileReadCorruptFile) }
            let options = try PropertyListSerialization.propertyList(from: contents[start..<(start + size)], format: nil)
            guard let alias = (options as? [String: Any])?["backgroundImageAlias"] as? Data,
                  let bookmark = backgroundBookmark(alias) else { throw CocoaError(.fileReadCorruptFile) }
            var stale = false
            let resolved = try URL(resolvingBookmarkData: bookmark, options: [.withoutUI, .withoutMounting],
                                   relativeTo: nil, bookmarkDataIsStale: &stale)
            guard resolved.path == background.path else { throw CocoaError(.fileReadNoSuchFile) }
            return
        }

        let renderer = ImageRenderer(content: Backdrop(version: args[2]))
        let images = try [1, 2].map { scale -> NSBitmapImageRep in
            renderer.scale = CGFloat(scale)
            guard let cg = renderer.cgImage else { throw CocoaError(.fileWriteUnknown) }
            let rep = NSBitmapImageRep(cgImage: cg)
            rep.size = NSSize(width: width, height: height)
            return rep
        }
        guard let tiff = NSBitmapImageRep.tiffRepresentationOfImageReps(in: images, using: .lzw, factor: 1)
        else { throw CocoaError(.fileWriteUnknown) }
        try tiff.write(to: background)
        guard let alias = backgroundAlias(background.path) else { throw CocoaError(.fileReadUnknown) }
        try store(alias: alias).write(to: metadata)
    }
}
