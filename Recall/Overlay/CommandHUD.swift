import SwiftUI

private extension Color {
    static let lightInk = Color(red: 0.985, green: 0.993, blue: 1)
    static let inactiveInk = Color(white: 0.76).opacity(0.55)
}

/// A single 96 pt tile shared by every plate. No backdrop sampling or live blur.
private struct Graphite: View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    let transparency: Double

    private static let tile: CGImage = {
        let size = 192
        var seed: UInt32 = 0x52434C4C
        var bytes = Data(capacity: size * size)
        for _ in 0..<(size * size) {
            seed = seed &* 1664525 &+ 1013904223
            bytes.append(20 + UInt8((seed >> 24) * 7 / 256))
        }
        return CGImage(width: size, height: size, bitsPerComponent: 8, bitsPerPixel: 8,
                       bytesPerRow: size, space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!,
                       bitmapInfo: [], provider: CGDataProvider(data: bytes as CFData)!,
                       decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
    }()

    var body: some View {
        if solid || transparency < 1 {
            Image(decorative: Self.tile, scale: 2)
                .resizable(resizingMode: .tile)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .opacity(solid ? 1 : 1 - transparency)
                .shadow(color: .black.opacity(0.20), radius: 8, y: 3)
        }
    }
}

private struct Heading: View {
    let transparency: Double
    private static let mark = recallMark(size: 24, color: NSColor(
        srgbRed: 1, green: 220 / 255, blue: 98 / 255, alpha: 1
    ))

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: Self.mark).accessibilityHidden(true)
            Text("RECALL").font(.custom("HelveticaNeue-Bold", fixedSize: 18.5)).kerning(0.85)
            Text("战备就绪").font(.custom("PingFangSC-Semibold", fixedSize: 16.5)).kerning(0.5)
        }
        .foregroundStyle(Color.lightInk)
        .padding(.leading, 14)
        .padding(.trailing, 16)
        .fixedSize(horizontal: true, vertical: false)
        .frame(height: HUDLayout.header)
        .background(Graphite(transparency: transparency))
    }
}

private struct DirectionMark: Shape {
    let direction: Direction

    func path(in rect: CGRect) -> Path {
        let angle: CGFloat
        switch direction {
        case .up: angle = 0
        case .right: angle = .pi / 2
        case .down: angle = .pi
        case .left: angle = -.pi / 2
        }
        var p = Path()
        p.move(to: CGPoint(x: 0, y: -9.25))
        for (x, y): (CGFloat, CGFloat) in [(9.5, 0.8), (4.5, 0.8), (4.5, 9.25),
                                           (-4.5, 9.25), (-4.5, 0.8), (-9.5, 0.8)] {
            p.addLine(to: CGPoint(x: x, y: y))
        }
        p.closeSubpath()
        return p.applying(CGAffineTransform(translationX: rect.midX, y: rect.midY).rotated(by: angle))
    }
}

private struct CommandRow: View {
    let slot: HUDSnapshot.Slot
    let iconStore: CommandIconStore
    let typed: Int
    let executing: Bool

    private var glow: Double { executing ? 0.58 : (typed > 0 ? 0.37 : 0.17) }

    var body: some View {
        let command = slot.command
        HStack(spacing: 9.5) {
            Image(nsImage: applicationIcon(for: command, store: iconStore))
                .resizable().interpolation(.high)
                .frame(width: 48, height: 48)
                .opacity(slot.active ? 1 : 0.27)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: command.name)
                    .font(.custom("HelveticaNeue-Bold", fixedSize: 16.5)).kerning(0.08)
                    .foregroundStyle(slot.active ? Color.lightInk : Color.inactiveInk)
                    .shadow(color: .white.opacity(slot.active ? glow : 0), radius: typed > 0 ? 4.5 : 2.5)
                    .lineLimit(1).truncationMode(.middle)
                    .frame(height: 21)
                HStack(spacing: 6.5) {
                    ForEach(command.sequence.indices, id: \.self) { index in
                        let lit = slot.active && (typed == 0 || index < typed)
                        let dim = slot.active ? Color(white: 0.855).opacity(0.73) : Color.inactiveInk
                        DirectionMark(direction: command.sequence[index])
                            .fill(lit ? Color.lightInk : dim)
                            .frame(width: 19, height: 19)
                            .shadow(color: .white.opacity(lit ? (typed > 0 ? 0.64 : 0.27) : 0),
                                    radius: typed > 0 ? 5.2 : 2.25)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.leading, 11.5)
        .padding(.trailing, 14)
        .frame(height: HUDLayout.row)
        .accessibilityElement(children: .ignore)
        .accessibilityHidden(!slot.active)
        .accessibilityLabel(command.name + " " + command.sequence.map(\.glyph).joined(separator: " "))
    }
}

/// Shared with the live sample in Settings.
struct RecallFooter: View {
    let text: String
    let transparency: Double
    var warning = false

    var body: some View {
        HStack(spacing: 7) {
            Text("esc")
                .font(.custom("HelveticaNeue-Medium", fixedSize: 12)).kerning(0.15)
                .offset(y: -1)
                .frame(width: 32, height: 19)
                .background(.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 5))
            Text("退出").kerning(0.35).fixedSize()
            Spacer(minLength: 0)
            Text(verbatim: text).kerning(0.7)
                .lineLimit(1).minimumScaleFactor(0.85)
                .foregroundStyle(warning ? Color(red: 1, green: 0.70, blue: 0.55) : Color.lightInk.opacity(0.9))
        }
        .font(.custom("PingFangSC-Medium", fixedSize: 12.5))
        .foregroundStyle(Color.lightInk)
        .padding(.leading, 15)
        .padding(.trailing, 16)
        .frame(width: HUDLayout.width, height: HUDLayout.footer)
        .background(Graphite(transparency: transparency))
    }
}

struct CommandHUD: View {
    @Environment(\.accessibilityReduceTransparency) private var solid
    @ObservedObject var model: HUDModel
    private var state: HUDSnapshot { model.snapshot }

    private var footer: RecallFooter {
        switch state.phase {
        case .mistake(let key):
            return RecallFooter(text: "\(key.glyph)  方向有误", transparency: model.transparency, warning: true)
        case .failed(let reason):
            return RecallFooter(text: reason, transparency: model.transparency, warning: true)
        default:
            return RecallFooter(text: model.footerText, transparency: model.transparency)
        }
    }

    var body: some View {
        VStack(alignment: .trailing, spacing: HUDLayout.gap) {
            Heading(transparency: model.transparency)
            VStack(spacing: 0) {
                if state.slots.isEmpty {
                    Text("请先在设置中启用指令")
                        .foregroundStyle(Color.lightInk)
                        .frame(height: HUDLayout.row)
                } else {
                    ForEach(state.slots) { slot in
                        CommandRow(slot: slot, iconStore: model.iconStore, typed: state.typed,
                                   executing: state.phase == .executing)
                    }
                }
            }
            .padding(.vertical, HUDLayout.listInset)
            .frame(width: HUDLayout.width)
            .background(Graphite(transparency: model.transparency))
            .animation(model.animated ? .easeOut(duration: 0.09) : nil, value: state.typed)
            footer
        }
        .frame(width: HUDLayout.width, height: state.height, alignment: .topTrailing)
        .shadow(color: .black.opacity(solid ? 0 : max(0, model.transparency - 0.7) * 2),
                radius: 1.5, y: 1)
    }
}
