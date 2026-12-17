import ServiceManagement

// Only the injected service receives registration calls. Never mutate the Mac's login items.
@main @MainActor
enum LoginItemChecks {
    private final class Stub: LoginItemService {
        var status: SMAppService.Status = .notRegistered
        var requested: [Bool] = []
        var onChange: (Bool) throws -> Void = { _ in }

        func register() throws {
            requested.append(true)
            try onChange(true)
        }

        func unregister() throws {
            requested.append(false)
            try onChange(false)
        }
    }

    static func main() {
        let service = Stub()
        let item = LoginItemState(service: service)
        precondition(!item.isEnabled && item.canToggle && item.message == nil)
        item.setEnabled(false)
        item.refresh()
        precondition(service.requested.isEmpty)

        service.onChange = { [unowned service] enable in
            service.status = enable ? .enabled : .notRegistered
        }
        item.setEnabled(true)
        item.setEnabled(true)
        precondition(item.isEnabled && item.message == nil && service.requested == [true])
        item.setEnabled(false)
        precondition(!item.isEnabled && item.canToggle && service.requested == [true, false])

        // Approval may be pending even though register() did not throw.
        service.onChange = { [unowned service] _ in service.status = .requiresApproval }
        item.setEnabled(true)
        precondition(!item.canToggle && !item.isEnabled && item.message != nil && item.failure == nil)
        item.setEnabled(true)
        item.setEnabled(false)
        precondition(service.requested == [true, false, true])

        // External changes are reflected without attempting registration.
        service.status = .enabled
        item.refresh()
        precondition(item.isEnabled && item.canToggle && item.message == nil)
        service.status = .requiresApproval
        item.refresh()
        precondition(!item.isEnabled && !item.canToggle && item.message != nil)
        service.onChange = { [unowned service] _ in service.status = .enabled }
        service.status = .notFound
        item.refresh()
        item.setEnabled(true)
        precondition(item.isEnabled && item.message == nil)
        precondition(service.requested.last == true)
        service.status = .notRegistered
        item.refresh()
        precondition(!item.isEnabled && item.canToggle && item.message == nil)
        precondition(service.requested.count == 4)

        let error = NSError(domain: "Recall.LoginItemChecks", code: 42)
        service.onChange = { _ in throw error }
        item.setEnabled(true)
        precondition(!item.isEnabled && item.message?.contains("42") == true)
        service.status = .enabled
        item.setEnabled(true) // Stale UI; the system already reached the requested state.
        precondition(item.isEnabled && item.message == nil && service.requested.count == 5)
        item.setEnabled(false)
        precondition(item.isEnabled && item.message?.contains("关闭") == true)

        // The observed status also wins if another process changed it during a failed call.
        service.onChange = { [unowned service] _ in
            service.status = .notRegistered
            throw error
        }
        item.setEnabled(false)
        precondition(!item.isEnabled && item.message == nil)
        service.onChange = { _ in }
        item.setEnabled(true)
        precondition(!item.isEnabled && item.failure != nil)
        service.status = .notFound
        item.refresh()
        precondition(item.canToggle && !item.isEnabled && item.message == nil)
        item.setEnabled(true)
        precondition(!item.isEnabled && item.failure != nil && item.canToggle)
        print("Login item status, approval, external changes and failure recovery passed using a test double")
    }
}
