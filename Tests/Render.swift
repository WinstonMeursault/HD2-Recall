// Render actual SwiftUI views off screen, without installing a menu item or a hot key.
import SwiftUI

@main
struct Render {
    @MainActor
    static func main() throws {
        _ = NSApplication.shared
        let suite = "app.recall.preview.\(UUID())"
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let temp = FileManager.default.temporaryDirectory.appendingPathComponent(suite)
        defer { try? FileManager.default.removeItem(at: temp) }
        let model = AppModel(defaults: prefs, iconStore: CommandIconStore(directory: temp))
        let commands = model.commands
        print(commands.map(\.name))
        var session = CommandSession(commands: commands)
        func capture(_ name: String, phase: HUDSnapshot.Phase) throws -> CommandHUD {
            let snapshot = HUDSnapshot(session, limit: 5, phase: phase)
            let hud = HUDModel(snapshot: snapshot, animated: false, transparency: model.panelTransparency,
                               footerText: model.footerText)
            let view = CommandHUD(model: hud)
            try renderHUD(view.padding(28), name: name)
            return view
        }
        let ready = try capture("Ready", phase: .ready)
        _ = session.press(.up)
        _ = try capture("FirstKey", phase: .typing)
        _ = session.press(.down)
        let typing = try capture("Typing", phase: .typing)
        _ = try capture("Error", phase: .mistake(.up))
        _ = session.press(.right)
        _ = try capture("Matched", phase: .executing)
        let pair = HStack(spacing: 32) { ready; typing }
            .padding(.horizontal, 32).padding(.vertical, 30)
            .background(Color(white: 0.27))
        try renderHUD(pair, name: "Overview")
        let clear = HUDModel(snapshot: ready.model.snapshot, animated: false, transparency: 1,
                             footerText: model.footerText)
        try renderHUD(CommandHUD(model: clear).padding(32).background(Color(white: 0.32)), name: "Transparent")
        try render(SettingsView(model: model), size: NSSize(width: 780, height: 540),
                   name: "Settings-Light", appearance: .aqua)
        try render(SettingsView(model: model, page: .general),
                   size: NSSize(width: 780, height: 764), name: "Appearance")
        if let first = commands.first {
            var longest = first
            longest.name = "应用名称过长时也不能挤压方向序列的显示空间"
            longest.sequence = Direction.allCases + Direction.allCases
            let single = HUDSnapshot(CommandSession(commands: [longest]), limit: 1)
            try checkTransparency(single)
            let hud = HUDModel(snapshot: single, animated: false, transparency: 0.6, footerText: "测试底栏最长的十二个汉字")
            try renderHUD(CommandHUD(model: hud).padding(28).background(Color.gray), name: "Longest")
        }
        try render(SettingsView(model: model), size: NSSize(width: 780, height: 540), name: "Settings")
        if let sample = commands.first {
            let size = NSSize(width: 484, height: 418)
            try render(CommandEditor(model: model, command: sample), size: size, name: "Editor")
            let url = URL(fileURLWithPath: "Recall/Recall.icns")
            try model.save(sample, icon: .replace(CommandIconStore.importPNG(from: url)))
            let stored = AppModel(defaults: prefs, iconStore: model.iconStore)
            let snapshot = HUDSnapshot(CommandSession(commands: stored.commands), limit: 1)
            let custom = HUDModel(snapshot: snapshot, animated: false, transparency: 0.22,
                                  footerText: stored.footerText, iconStore: stored.iconStore)
            try renderHUD(CommandHUD(model: custom).padding(28).background(Color(white: 0.32)), name: "CustomIcon")
            try render(CommandEditor(model: stored, command: stored.commands[0]), size: size, name: "CustomEditor")
        }
    }

    @MainActor
    static func checkTransparency(_ snapshot: HUDSnapshot) throws {
        let reduced = NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency
        for setting in [0.0, 0.22, 0.60, 0.85, 1.0] {
            let hud = HUDModel(snapshot: snapshot, animated: false, transparency: setting, footerText: "")
            let view = CommandHUD(model: hud)
            let image = ImageRenderer(content: view)
            image.scale = 2
            guard let bitmap = image.cgImage else { fatalError("Transparency sample failed") }
            let rep = NSBitmapImageRep(cgImage: bitmap)
            precondition(rep.pixelsWide == 564 && rep.pixelsHigh == 352)
            // Sample empty ink-free points inside the header, list and footer.
            for (x, y) in [(512, 12), (222, 119), (450, 318)] {
                let alpha = rep.colorAt(x: x, y: y)!.alphaComponent
                precondition(abs(alpha - (reduced ? 1 : 1 - setting)) < 0.015,
                             "Unexpected alpha at (\(x), \(y)) for \(setting), reduced \(reduced): \(alpha)")
            }
        }
        print("All three plate alphas passed (Reduce Transparency: \(reduced))")
    }

    @MainActor
    static func renderHUD<V: View>(_ view: V, name: String) throws {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        guard let bitmap = renderer.cgImage else { fatalError("Render failed") }
        try write(NSBitmapImageRep(cgImage: bitmap), name: name)
    }

    @MainActor
    static func render<V: View>(_ view: V, size: NSSize, name: String,
                                appearance: NSAppearance.Name = .darkAqua) throws {
        let w = NSWindow(contentRect: NSRect(origin: .zero, size: size),
                         styleMask: [.titled, .closable], backing: .buffered, defer: false)
        let host = NSHostingView(rootView: view.background(Color(nsColor: .windowBackgroundColor)))
        w.appearance = NSAppearance(named: appearance)
        w.contentView = host
        w.displayIfNeeded()
        RunLoop.current.run(until: Date().addingTimeInterval(0.15))
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: host.bounds)!
        host.cacheDisplay(in: host.bounds, to: rep)
        try write(rep, name: name)
    }

    static func write(_ image: NSBitmapImageRep, name: String) throws {
        let folder = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try image.representation(using: .png, properties: [:])!.write(to: folder.appendingPathComponent(name + ".png"))
    }
}
