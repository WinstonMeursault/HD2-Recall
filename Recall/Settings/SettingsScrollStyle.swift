import SwiftUI

/// SwiftUI may restore a legacy scroller when the list's data or enabled state
/// changes. Keep the observation with the page, even if the first row is recycled.
struct SettingsScrollStyle: NSViewRepresentable {
    @MainActor
    final class Policy: ObservableObject {
        private weak var target: NSScrollView?
        private var observation: NSKeyValueObservation?

        func attach(to scroll: NSScrollView) {
            guard target !== scroll else { return }
            target = scroll
            scroll.borderType = .noBorder
            scroll.drawsBackground = false
            scroll.contentView.drawsBackground = false
            scroll.autohidesScrollers = true
            observation = scroll.observe(\.scrollerStyle, options: .initial) { view, _ in
                MainActor.assumeIsolated {
                    if view.scrollerStyle != .overlay { view.scrollerStyle = .overlay }
                }
            }
        }
    }

    final class Anchor: NSView {
        weak var policy: Policy?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let scroll = enclosingScrollView { policy?.attach(to: scroll) }
        }

        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }

    let policy: Policy

    func makeNSView(context: Context) -> Anchor {
        let view = Anchor()
        view.policy = policy
        return view
    }

    func updateNSView(_ nsView: Anchor, context: Context) {
        nsView.policy = policy
        if let scroll = nsView.enclosingScrollView { policy.attach(to: scroll) }
    }
}
