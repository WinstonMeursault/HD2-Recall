import Foundation

enum Direction: String, Codable, CaseIterable {
    case up, down, left, right

    var glyph: String {
        switch self {
        case .up: return "↑"
        case .down: return "↓"
        case .left: return "←"
        case .right: return "→"
        }
    }
}

enum CommandAction: Codable, Equatable {
    case openApplication(bundleIdentifier: String, path: String)
}

struct Command: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var sequence: [Direction]
    var action: CommandAction
    var isEnabled: Bool
    var lastUsed: Date?
    // Absent in existing commands.v1 profiles. Images live outside UserDefaults.
    var customIconID: UUID?

    init(
        id: UUID = UUID(),
        name: String,
        sequence: [Direction],
        action: CommandAction,
        isEnabled: Bool = true,
        lastUsed: Date? = nil
    ) {
        self.id = id
        self.name = name
        self.sequence = sequence
        self.action = action
        self.isEnabled = isEnabled
        self.lastUsed = lastUsed
    }
}

enum CommandValidator {
    static let maxLength = 8

    static func issue(for candidate: Command, in commands: [Command]) -> String? {
        let keys = candidate.sequence
        guard !keys.isEmpty else { return "请至少输入一个方向键。" }
        guard keys.count <= maxLength else { return "指令最多包含 \(maxLength) 个方向键。" }

        // Disabled commands reserve their sequences so re-enabling is always safe.
        for other in commands where other.id != candidate.id {
            if keys == other.sequence {
                return "与「\(other.name)」的指令重复。"
            }
            if keys.starts(with: other.sequence) {
                return "指令开头会先触发「\(other.name)」，请更换按键。"
            }
            if other.sequence.starts(with: keys) {
                return "这组按键是「\(other.name)」的开头，请继续输入或更换按键。"
            }
        }
        return nil
    }
}
