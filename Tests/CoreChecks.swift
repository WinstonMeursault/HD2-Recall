import Foundation

// Run with swiftc Recall/Core/*.swift Tests/CoreChecks.swift -o /tmp/RecallChecks && /tmp/RecallChecks
@main
enum CoreChecks {
    private static func command(_ name: String, _ sequence: [Direction]) -> Command {
        Command(name: name, sequence: sequence,
                action: .openApplication(bundleIdentifier: "test.\(name)", path: "/\(name).app"))
    }

    static func main() throws {
        let a = command("A", [.up, .down, .right])
        let b = command("B", [.up, .down, .left])
        let short = command("Short", [.up, .down])
        var disabled = command("Off", [.down])
        disabled.isEnabled = false

        precondition(CommandValidator.issue(for: a, in: [a, b]) == nil)
        precondition(CommandValidator.issue(for: command("Copy", a.sequence), in: [a]) != nil)
        precondition(CommandValidator.issue(for: short, in: [a])?.contains(a.name) == true)
        precondition(CommandValidator.issue(for: a, in: [short])?.contains(short.name) == true)
        precondition(CommandValidator.issue(for: command("D", [.down, .left]), in: [disabled]) != nil)
        let empty = command("Empty", [])
        let tooLong = command("Nine", Array(repeating: .up, count: 9))
        precondition(CommandValidator.issue(for: empty, in: []) != nil)
        precondition(CommandValidator.issue(for: command("Eight", Array(repeating: .up, count: 8)), in: []) == nil)
        precondition(CommandValidator.issue(for: tooLong, in: []) != nil)
        for order in CommandOrder.allCases {
            let session = CommandSession(commands: [empty, disabled, a, tooLong], order: order)
            precondition(session.rankedCommands == [a])
        }

        // Bypass the editor. Neither file order nor longer descendants can delay the hit.
        for commands in [[a, short], [short, a]] {
            var session = CommandSession(commands: commands)
            precondition(session.press(.up) == .pending)
            precondition(session.press(.down) == .matched(short))
            session.undo()
            precondition(session.press(.right) == .finished)
            precondition(session.input == short.sequence)
        }

        var recent = command("Recent", [.up, .up])
        recent.lastUsed = Date(timeIntervalSince1970: 100)
        var newest = command("Newest", [.right])
        newest.lastUsed = Date(timeIntervalSince1970: 200)
        let commands = [b, a, recent, newest, disabled]
        let data = try JSONEncoder().encode(commands)
        let decoded = try JSONDecoder().decode([Command].self, from: data)
        precondition(commands == decoded)

        var manual = CommandSession(commands: decoded, order: .manual)
        precondition(manual.candidates == [b, a, recent, newest])
        precondition(manual.press(.up) == .pending)
        precondition(manual.candidates == [b, a, recent])
        precondition(manual.rankedCommands == [b, a, recent, newest])
        manual.undo()
        precondition(manual.candidates == [b, a, recent, newest])
        precondition(manual.press(.right) == .matched(newest))

        var tied = command("Tied", [.up, .right])
        tied.lastUsed = recent.lastUsed
        var ordered = CommandSession(commands: [b, tied, a, recent, newest], order: .recent)
        precondition(ordered.candidates == [newest, tied, recent, b, a])
        precondition(ordered.press(.up) == .pending && ordered.candidates == [tied, recent, b, a])

        var session = CommandSession(commands: decoded)
        session.undo()
        precondition(session.input.isEmpty)
        precondition(session.candidates == [newest, recent, b, a])
        precondition(session.press(.down) == .invalid)
        precondition(session.press(.up) == .pending)
        precondition(session.candidates == [recent, b, a])
        precondition(session.press(.down) == .pending)
        precondition(session.press(.up) == .invalid)
        precondition(session.input == [.up, .down])
        precondition(session.candidates == [b, a])
        session.undo()
        precondition(session.candidates == [recent, b, a])
        precondition(session.press(.up) == .matched(recent))
        precondition(session.press(.up) == .finished)
        print("Recall core checks passed")
    }
}
