import SwiftUI

enum HUDLayout {
    static let width: CGFloat = 282
    static let header: CGFloat = 44
    static let footer: CGFloat = 38
    static let row: CGFloat = 64
    static let gap: CGFloat = 9
    static let listInset: CGFloat = 6
    private static let fixedHeight = header + footer + 2 * (gap + listInset)
    static let margin: CGFloat = 32

    static func height(rows: Int) -> CGFloat { fixedHeight + CGFloat(rows) * row }
    static func rowLimit(preference: Int, height: CGFloat) -> Int {
        let fitting = Int((height - fixedHeight - 2 * margin) / row)
        return max(1, min(preference, fitting, 8))
    }
}

struct HUDSnapshot {
    enum Phase: Equatable {
        case ready, typing, mistake(Direction), executing, failed(String)
    }

    struct Slot: Identifiable {
        let id: Int
        let command: Command
        let active: Bool
    }

    let commands: [Command]
    let slots: [Slot]
    let typed: Int
    var phase: Phase
    var height: CGFloat { HUDLayout.height(rows: max(1, slots.count)) }

    init(_ session: CommandSession, limit: Int, phase: Phase = .ready,
         hit: Command? = nil) {
        let initial = session.rankedCommands
        let count = min(initial.count, max(1, limit))
        let initialRows = initial.prefix(count)
        let visible = hit.map { [$0] } ?? Array(session.candidates.prefix(count))
        let visibleIDs = Set(visible.map(\.id))
        let pinned = Set(initialRows.map(\.id))
        var newcomers = visible.filter { !pinned.contains($0.id) }.makeIterator()
        // Successful prefixes keep their original positions. A candidate from outside
        // the initial list can occupy an eliminated slot. Undo restores the same order.
        slots = initialRows.enumerated().map { index, current in
            let displayed = visibleIDs.contains(current.id) ? current : (newcomers.next() ?? current)
            return Slot(id: index, command: displayed, active: visibleIDs.contains(displayed.id))
        }
        commands = visible
        typed = session.input.count
        self.phase = phase
    }
}

@MainActor
final class HUDModel: ObservableObject {
    @Published var snapshot: HUDSnapshot
    let animated: Bool
    let iconStore: CommandIconStore
    let transparency: Double
    let footerText: String

    init(snapshot: HUDSnapshot, animated: Bool, transparency: Double, footerText: String,
         iconStore: CommandIconStore = .shared) {
        self.iconStore = iconStore
        self.transparency = transparency
        self.footerText = footerText
        self.snapshot = snapshot
        self.animated = animated
    }
}
