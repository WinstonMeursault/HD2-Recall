import SwiftUI

@main
enum HUDChecks {
    static func main() {
        let keys: [[Direction]] = [[.up, .down, .right], [.down, .left], [.up, .down, .left],
                                   [.left, .up], [.right, .left], [.up, .up]]
        let commands = keys.enumerated().map { index, sequence in
            Command(name: "Test \(index)", sequence: sequence,
                    action: .openApplication(bundleIdentifier: "app.test.\(index)", path: ""))
        }
        for limit in 1...8 {
            var session = CommandSession(commands: commands)
            let ready = HUDSnapshot(session, limit: limit)
            let height = ready.height
            precondition(ready.slots.count == min(limit, commands.count))
            precondition(session.press(.up) == .pending)
            let one = HUDSnapshot(session, limit: limit, phase: .typing)
            precondition(one.height == height && one.slots.first?.command == commands[0])
            if limit >= 3 {
                precondition(one.slots[2].command == commands[2])
                precondition(one.slots.contains { $0.command == commands[5] && $0.active })
            }
            precondition(session.press(.down) == .pending)
            let two = HUDSnapshot(session, limit: limit, phase: .typing)
            precondition(two.height == height && two.slots.filter(\.active).count == min(2, limit))
            session.undo()
            let undone = HUDSnapshot(session, limit: limit, phase: .typing)
            precondition(one.slots.map(\.command) == undone.slots.map(\.command))
            precondition(session.press(.up) == .matched(commands[5]))
            let hit = HUDSnapshot(session, limit: limit, phase: .executing, hit: commands[5])
            precondition(hit.height == height && hit.slots.filter(\.active).map(\.command) == [commands[5]])
        }
        precondition(HUDLayout.width == 282 && HUDLayout.height(rows: 5) == 432)
        precondition(HUDLayout.rowLimit(preference: 8, height: 480) == 4)
        precondition(HUDLayout.rowLimit(preference: 8, height: 496) == 5)
        precondition(PanelInput(keyCode: 126) == .arrow(.up) && PanelInput(keyCode: 51) == .undo)
        print("Stable HUD geometry, hidden matches, slot restoration and hotkey routing passed")
    }
}
