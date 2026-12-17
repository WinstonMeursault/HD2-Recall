// Integration-test target, never included in Recall.app. No windows, no persistence.
import AppKit

@main
struct Probe {
    @MainActor static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.prohibited)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { app.terminate(nil) }
        app.run()
    }
}
