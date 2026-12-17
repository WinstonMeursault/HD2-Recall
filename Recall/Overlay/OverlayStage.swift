import SwiftUI
import QuartzCore

/// The passive stage stays visible through dismissal while the key panel releases input.
@MainActor
final class OverlayStage {
    private final class DisplayWindow: NSPanel {
        override var canBecomeKey: Bool { false }
        override var canBecomeMain: Bool { false }
    }

    private enum Timing {
        static let shade = 0.46
        static let lead = 0.105
        static let dimCurve = CAMediaTimingFunction(controlPoints: 0.33, 0, 0.42, 1)
        static let enter = CAMediaTimingFunction(controlPoints: 0.16, 0.88, 0.22, 1)
        static let leave = CAMediaTimingFunction(controlPoints: 0.42, 0, 0.68, 0.50)
    }

    private let window = DisplayWindow(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel],
                                       backing: .buffered, defer: true)
    private let motion = PanelMotion()
    private var scrim: CALayer?
    private var frame: CALayer?
    private var exitID: UUID?
    private var animated = true

    var isVisible: Bool { window.isVisible }
    var isExiting: Bool { exitID != nil }

    init() {
        window.isOpaque = false
        window.backgroundColor = .clear
        window.ignoresMouseEvents = true
        window.hasShadow = false
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.isMovable = false
        window.animationBehavior = .none
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications,
                                     .transient, .ignoresCycle]
    }

    static func cardRect(visibleFrame area: CGRect, height: CGFloat) -> CGRect {
        let width = HUDLayout.width
        let inset = HUDLayout.margin
        return CGRect(x: area.maxX - width - inset, y: area.maxY - height - inset,
                      width: width, height: height)
    }

    func show(on screen: NSScreen, hud: HUDModel, dim: Double) {
        reset()
        animated = hud.animated
        let card = Self.cardRect(visibleFrame: screen.visibleFrame, height: hud.snapshot.height)
        // Keep the entire window small when dimming is off, including passive errors.
        let darken = dim > 0
        let paddedCard = card.insetBy(dx: -28, dy: -28)
        let bounds = darken ? screen.frame : paddedCard
        let viewport = paddedCard.offsetBy(dx: -bounds.minX, dy: -bounds.minY)
        let root = NSView(frame: CGRect(origin: .zero, size: bounds.size))
        root.wantsLayer = true
        root.layerContentsRedrawPolicy = .never
        if darken {
            let shade = CALayer()
            shade.frame = root.bounds
            let gray: CGFloat = 16 / 255
            shade.backgroundColor = NSColor(srgbRed: gray, green: gray, blue: gray,
                                            alpha: min(0.6, dim)).cgColor
            shade.opacity = animated ? 0 : 1
            root.layer?.addSublayer(shade)
            scrim = shade
        }
        window.setFrame(bounds, display: false)
        window.contentView = root
        if animated, let scrim {
            // Commit the lightweight color layer first. AppKit can present the ramp
            // while SwiftUI resolves fonts, app icons and the first layout pass.
            window.orderFrontRegardless()
            let start = CACurrentMediaTime()
            fade(scrim, from: 0, to: 1, over: Timing.shade, curve: Timing.dimCurve)
            DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(12)) { [weak self, weak root, weak hud] in
                guard let self, let root, let hud, self.window.contentView === root, !self.isExiting else { return }
                self.mount(hud, in: root, viewport: viewport, earliest: start + Timing.lead)
            }
        } else {
            mount(hud, in: root, viewport: viewport, earliest: 0)
            window.orderFrontRegardless()
        }
    }

    private func mount(_ hud: HUDModel, in root: NSView, viewport: CGRect, earliest: CFTimeInterval) {
        let entrance = NSView(frame: viewport)
        entrance.wantsLayer = true
        entrance.layer?.opacity = animated ? 0 : 1
        let floating = NSView(frame: entrance.bounds)
        floating.wantsLayer = true
        let host = NSHostingView(rootView: CommandHUD(model: hud)
            .frame(width: viewport.width, height: viewport.height))
        host.sizingOptions = []
        host.frame = floating.bounds
        host.wantsLayer = true
        floating.addSubview(host)
        entrance.addSubview(floating)
        root.addSubview(entrance)
        frame = entrance.layer
        guard animated, let frame else { return }

        host.layoutSubtreeIfNeeded()
        // A late first layout still gets the whole entrance. The model has already
        // accepted any keys typed while the scrim was appearing.
        let begin = earliest > CACurrentMediaTime() ? frame.convertTime(earliest, from: nil) : 0
        fade(frame, from: 0, to: 1, over: 0.34, curve: Timing.enter, begin: begin)
        travel(frame, from: Self.pose(x: 16, y: 4, scale: 0.97), to: CATransform3DIdentity,
               over: 0.48, curve: Timing.enter, begin: begin)
        motion.start(on: floating)
    }

    func leave(matched: Bool, completion: @escaping () -> Void) {
        guard isVisible, animated, !isExiting else {
            reset()
            completion()
            return
        }
        let id = UUID()
        exitID = id
        let duration = matched ? 0.36 : 0.32
        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            guard let self, self.exitID == id else { return }
            self.reset()
            completion()
        }
        // Cancel a delayed entrance without ever flashing the final model opacity.
        // During an early dismissal the card may not even have a presentation layer.
        if let scrim {
            let dim = scrim.presentation()?.opacity ?? 0
            fade(scrim, from: dim, to: 0, over: duration * 0.90, curve: Timing.leave)
        }
        if let frame {
            let current = frame.presentation()
            let start = current?.sublayerTransform ?? CATransform3DIdentity
            fade(frame, from: current?.opacity ?? 0, to: 0, over: duration, curve: Timing.leave)
            travel(frame, from: start, to: Self.pose(x: 12, y: 3, scale: 0.985), over: duration, curve: Timing.leave)
        }
        CATransaction.commit()
    }

    func reset() {
        exitID = nil
        if window.isVisible { window.orderOut(nil) }
        motion.stop()
        window.contentView = nil
        scrim = nil
        frame = nil
    }

    private static func pose(x: CGFloat, y: CGFloat, scale: CGFloat) -> CATransform3D {
        CATransform3DScale(CATransform3DMakeTranslation(x, y, 0), scale, scale, 1)
    }

    private func fade(_ layer: CALayer, from: Float, to: Float, over time: Double,
                      curve: CAMediaTimingFunction, begin: CFTimeInterval = 0) {
        transition(layer, path: "opacity", from: from, to: to, over: time, curve: curve, begin: begin)
    }

    private func travel(_ layer: CALayer, from: CATransform3D, to: CATransform3D,
                        over time: Double, curve: CAMediaTimingFunction, begin: CFTimeInterval = 0) {
        transition(layer, path: "sublayerTransform", from: NSValue(caTransform3D: from),
                   to: NSValue(caTransform3D: to), over: time, curve: curve, begin: begin)
    }

    private func transition(_ layer: CALayer, path: String, from: Any, to: Any,
                            over time: Double, curve: CAMediaTimingFunction, begin: CFTimeInterval) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        layer.setValue(to, forKeyPath: path)
        let change = CABasicAnimation(keyPath: path)
        change.fromValue = from
        change.toValue = to
        change.timingFunction = curve
        change.duration = time
        change.beginTime = begin
        change.fillMode = .backwards
        layer.add(change, forKey: path)
        CATransaction.commit()
    }
}
