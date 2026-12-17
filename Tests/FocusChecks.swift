// A GUI smoke test. Temporarily registers and releases the hot key. No event posting.
import SwiftUI
import Carbon.HIToolbox

@main
@MainActor
struct FocusChecks {
    static func main() throws {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        app.finishLaunching()
        let original = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let shortcut = GlobalHotKey {}
        for item in [HotKey(keyCode: UInt32(kVK_F18), modifiers: 0),
                     HotKey(keyCode: UInt32(kVK_F18), modifiers: UInt32(shiftKey)),
                     HotKey(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(optionKey)),
                     HotKey(keyCode: UInt32(kVK_ANSI_K), modifiers: UInt32(optionKey | shiftKey))] {
            do {
                try shortcut.register(item)
                print("Registered \(item.display)")
                shortcut.unregister()
            } catch { print("Unavailable: \(error.localizedDescription)") }
        }
        // Avoid colliding with the user's running copy of Recall.
        try shortcut.register(HotKey(keyCode: UInt32(kVK_F19), modifiers: UInt32(shiftKey)))
        defer { shortcut.unregister() }
        let panel = InputPanel()
        let area = NSScreen.main!.visibleFrame
        let rect = NSRect(x: area.maxX - 300, y: area.maxY - 102, width: 280, height: 82)
        panel.setFrame(rect, display: false)
        panel.contentView = NSHostingView(rootView:
            Text("Recall   /   浮窗测试").padding(16).frame(width: 280, height: 82)
                .foregroundStyle(.yellow).background(.black.opacity(0.86)))
        var received = false
        panel.receive = { received = $0 == .arrow(.left) }
        panel.orderFrontRegardless()
        panel.makeKey()
        RunLoop.current.run(until: Date().addingTimeInterval(0.18))
        let wasKey = panel.isKeyWindow
        let active = NSWorkspace.shared.frontmostApplication?.processIdentifier
        panel.sendEvent(NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: 0,
                                        windowNumber: panel.windowNumber, context: nil, characters: "\u{f702}",
                                        charactersIgnoringModifiers: "\u{f702}", isARepeat: false,
                                        keyCode: UInt16(kVK_LeftArrow))!)
        panel.orderOut(nil)
        RunLoop.current.run(until: Date().addingTimeInterval(0.12))
        let after = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let preserved = original != nil && original == active && original == after
        print("Hotkey registered, key panel: \(wasKey), local arrow: \(received), same foreground app: \(preserved), released: \(!panel.isKeyWindow)")
        if !wasKey || !received || !preserved || panel.isKeyWindow {
            shortcut.unregister()
            exit(1)
        }
    }
}
