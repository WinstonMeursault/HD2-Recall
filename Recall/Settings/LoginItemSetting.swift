import ServiceManagement
import SwiftUI

@MainActor
protocol LoginItemService: AnyObject {
    var status: SMAppService.Status { get }
    func register() throws
    func unregister() throws
}

extension SMAppService: LoginItemService {}

@MainActor
final class LoginItemState: ObservableObject {
    private let service: any LoginItemService
    @Published private(set) var status: SMAppService.Status
    @Published private(set) var failure: String?

    init(service: any LoginItemService) {
        self.service = service
        status = service.status
    }

    var isEnabled: Bool { status == .enabled }
    // A new installation can have no service record yet. A first, explicit
    // registration request must still be possible from that state.
    var canToggle: Bool { status == .notRegistered || status == .notFound || status == .enabled }

    var message: String? {
        switch status {
        case .enabled, .notRegistered, .notFound: return failure
        case .requiresApproval: return "请在系统设置的登录项中允许 Recall。"
        @unknown default: return "暂时无法读取登录项状态。"
        }
    }

    func refresh() {
        let latest = service.status
        guard latest != status else { return }
        status = latest
        failure = nil
    }

    func setEnabled(_ requested: Bool) {
        // System Settings can change this between rendering the row and a click.
        refresh()
        guard canToggle, isEnabled != requested else { return }
        var errorCode: Int?
        do {
            if requested { try service.register() }
            else { try service.unregister() }
        } catch {
            errorCode = (error as NSError).code
        }

        // A successful registration may still require approval. Never infer the
        // switch position from the requested value or store a separate preference.
        refresh()
        guard canToggle, isEnabled != requested else { return }
        if status == .notFound {
            failure = "未找到登录项。请从「应用程序」打开 Recall 后重试。"
        } else if let code = errorCode {
            let action = requested ? "开启" : "关闭"
            failure = "无法\(action)自动启动（\(code)），请检查系统登录项。"
        } else {
            failure = "系统尚未更新登录项，请稍后重试。"
        }
    }
}

@MainActor
struct LoginItemSetting: View {
    @Environment(\.appearsActive) private var active
    @StateObject private var item = LoginItemState(service: SMAppService.mainApp)

    var body: some View {
        LabeledContent {
            HStack(spacing: 12) {
                if item.message != nil {
                    Button("打开登录项…", action: SMAppService.openSystemSettingsLoginItems)
                        .buttonStyle(.link)
                        .help("在系统设置中查看登录项")
                }
                Toggle("登录时自动启动", isOn: Binding(get: { item.isEnabled }, set: { item.setEnabled($0) }))
                    .toggleStyle(.switch)
                    .labelsHidden()
                    .disabled(!item.canToggle)
                    .help("登录 Mac 后自动在菜单栏运行 Recall。")
            }
        } label: {
            VStack(alignment: .leading, spacing: 3) {
                Text("登录时自动启动")
                if let message = item.message {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(item.failure == nil ? Color.secondary : Color.red)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .onAppear { item.refresh() }
        .onChange(of: active) { _, active in
            if active { item.refresh() }
        }
    }
}
