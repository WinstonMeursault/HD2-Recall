import AppKit
import QuartzCore

/// Time in seconds, coordinates in points. The offline preview uses the same path.
struct Drift {
    private typealias Point = SIMD2<Double>
    private struct Knot {
        let position: Point
        let handle: Point
    }

    private static let segments = 6
    private static let secondsPerSegment = 2.75
    static let duration = Double(segments) * secondsPerSegment
    static let intervals = segments * 22
    private let knots: [Knot]

    init(seed: UInt64) {
        var state = seed
        func sample() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 11) * 0x1p-53
        }

        // Vary the radius, sweep and speed without reversing direction abruptly.
        // The origin has zero tangent at both ends of the loop.
        let origin = Knot(position: .zero, handle: .zero)
        var path = [origin]
        var angle = sample() * 2 * .pi
        let sign = sample() < 0.5 ? -1.0 : 1.0
        for _ in 1..<Self.segments {
            angle += sign * (1.10 + sample() * 0.46)
            let radial = Point(cos(angle), sin(angle))
            let tangent = Point(-radial.y, radial.x) * sign
            path.append(Knot(position: radial * (3.62 + sample() * 0.32),
                             handle: tangent * (1.04 + sample() * 0.30)))
        }
        knots = path + [origin]
    }

    func offset(at seconds: TimeInterval) -> CGPoint {
        guard seconds.isFinite, seconds > 0 else { return .zero }
        let phase = seconds.truncatingRemainder(dividingBy: Self.duration) / Self.secondsPerSegment
        let index = Int(phase)
        let a = knots[index], b = knots[index + 1]
        // Mirrored Bézier handles give adjacent segments the same velocity at each knot.
        let t = phase - Double(index), u = 1 - t
        let start = a.position * (u * u * u) + (a.position + a.handle) * (3 * u * u * t)
        let end = (b.position - b.handle) * (3 * u * t * t) + b.position * (t * t * t)
        let p = start + end
        return CGPoint(x: p.x, y: p.y)
    }
}

@MainActor
final class PanelMotion {
    static let animationKey = "recall.idleDrift"
    private weak var layer: CALayer?

    func start(on view: NSView) {
        stop()
        guard let layer = view.layer else { return }
        self.layer = layer
        let path = Drift(seed: .random(in: .min ... .max))
        let animation = CAKeyframeAnimation(keyPath: "sublayerTransform")
        // Sample once. Core Animation interpolates the small translations at the
        // display's refresh rate without redrawing or changing the model layer.
        animation.values = (0...Drift.intervals).map { step in
            let p = path.offset(at: Drift.duration * Double(step) / Double(Drift.intervals))
            return NSValue(caTransform3D: CATransform3DMakeTranslation(p.x, p.y, 0))
        }
        animation.calculationMode = .linear
        animation.duration = Drift.duration
        animation.repeatCount = .infinity
        layer.add(animation, forKey: Self.animationKey)
    }

    func stop() {
        layer?.removeAnimation(forKey: Self.animationKey)
        layer = nil
    }
}
