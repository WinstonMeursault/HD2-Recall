import SwiftUI

@main
@MainActor
struct Recall {
    static func main() {
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = RecallDelegate(model: AppModel())
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
}
