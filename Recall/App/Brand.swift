import AppKit

/// The same double chevron is drawn at menu bar and window sizes.
func recallMark(size: CGFloat, color: NSColor) -> NSImage {
    NSImage(size: NSSize(width: size, height: size), flipped: true) { rect in
        let unit = rect.width / 24
        color.setFill()
        for y: CGFloat in [2, 12] {
            let p = NSBezierPath()
            p.move(to: NSPoint(x: 2 * unit, y: (y + 5) * unit))
            for (x, dy): (CGFloat, CGFloat) in [(12, 0), (22, 5), (22, 10), (12, 5), (2, 10)] {
                p.line(to: NSPoint(x: x * unit, y: (y + dy) * unit))
            }
            p.close()
            p.fill()
        }
        return true
    }
}
