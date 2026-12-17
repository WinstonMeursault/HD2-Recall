import Foundation

enum CommandOrder: String, CaseIterable, Codable {
    case recent, manual

    fileprivate func rankedCommands(from commands: [Command]) -> [Command] {
        var enabled = commands.filter { $0.isEnabled && (1...CommandValidator.maxLength).contains($0.sequence.count) }
        if self == .recent {
            // Stable sorting keeps manual order for ties and commands never used.
            enabled.sort { ($0.lastUsed ?? .distantPast) > ($1.lastUsed ?? .distantPast) }
        }
        return enabled
    }
}

enum MatchResult: Equatable {
    case pending
    case matched(Command)
    case invalid
    case finished
}

/// A snapshot for one invocation. The display limit is applied only by the UI.
struct CommandSession {
    private struct Node {
        var candidates: [Command] = []
        var exact: Command?
        var children: [Direction: Node] = [:]

        mutating func insert(_ command: Command, remaining: ArraySlice<Direction>) {
            candidates.append(command)
            if let key = remaining.first {
                children[key, default: Node()].insert(command, remaining: remaining.dropFirst())
            } else if exact == nil {
                exact = command
            }
        }
    }

    private var current = Node()
    private var previous: [Node] = []
    private(set) var input: [Direction] = []
    var candidates: [Command] { current.candidates }
    var rankedCommands: [Command] { previous.first?.candidates ?? current.candidates }

    init(commands: [Command], order: CommandOrder = .recent) {
        for command in order.rankedCommands(from: commands) {
            current.insert(command, remaining: command.sequence[...])
        }
    }

    mutating func press(_ direction: Direction) -> MatchResult {
        guard current.exact == nil else { return .finished }
        guard let next = current.children[direction] else { return .invalid }
        previous.append(current)
        current = next
        input.append(direction)

        // An exact match ends the session even if malformed data added children.
        if let command = current.exact { return .matched(command) }
        return .pending
    }

    mutating func undo() {
        guard current.exact == nil, let parent = previous.popLast() else { return }
        current = parent
        input.removeLast()
    }
}
