import ShellRSCore
import SwiftUI

/// What a host is, on a wide window: how to reach it and what is open on it.
/// Beside the list, or in its place with `back` to it.
struct HostDetail: View {
    let host: Host
    let actions: HostActions
    var back: (() -> Void)?
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: 0) {
            if let back {
                PageHeader(
                    "", level: .under,
                    lead: IconAction(.arrowLeft, String(localized: "返回"), action: back))
            }
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x20) {
                    HostHeading(host: host, actions: actions)
                    facts
                }
                .padding(.horizontal, Space.x32)
                .padding(.top, back == nil ? Space.x12 : Space.x4)
                .padding(.bottom, Space.x32)
                .frame(maxWidth: detailWidth)
                .frame(maxWidth: .infinity)
            }
            // Another host's is read from its top.
            .id(host.id)
        }
        .background(Palette.bg)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { back?() }
    }

    @ViewBuilder private var facts: some View {
        let sessions = model.sessions(on: host)
        if !sessions.isEmpty {
            section(String(localized: "已打开的终端")) {
                ForEach(sessions.indices, id: \.self) { index in
                    if index > 0 {
                        CardLine()
                    }
                    OpenTerminalRow(
                        name: sessions.count == 1 ? host.title : "\(host.title) \(index + 1)",
                        session: sessions[index]
                    ) {
                        model.show(sessions[index])
                    }
                }
            }
        }
        section(String(localized: "host.connection", defaultValue: "连接")) {
            FactRow(String(localized: "地址"), host.address, mono: true)
            CardLine()
            FactRow(String(localized: "端口"), String(host.port), mono: true)
            if !host.user.isEmpty {
                CardLine()
                FactRow(String(localized: "用户名"), host.user, mono: true)
            }
            CardLine()
            FactRow(
                String(localized: "认证方式"),
                HostFacts.auth(host.auth) { model.hosts.credential($0)?.name })
            CardLine()
            FactRow(
                String(localized: "连接方式"),
                HostFacts.route(host.route) { model.hosts.host($0)?.title })
        }
        section(String(localized: "其他")) {
            FactRow(String(localized: "分组"), group)
            if host.isSsh {
                CardLine()
                SwitchRow(
                    String(localized: "在状态页面中显示"),
                    on: Binding(
                        get: { model.status.isShown(host) },
                        set: { model.status.setShown($0, for: host) }))
            }
            CardLine()
            FactRow(String(localized: "备注"), host.notes.isEmpty ? "—" : host.notes)
        }
        CardColumn {
            ActionRow(String(localized: "创建副本")) { actions.duplicate(host) }
            CardLine()
            ActionRow(String(localized: "删除主机…"), danger: true) {
                actions.delete(.host(id: host.id))
            }
        }
    }

    private var group: String {
        host.group.flatMap { id in
            HostTree.groupOptions(model.hosts.groups).first { $0.id == id }?.path
        } ?? String(localized: "（无分组）")
    }

    private func section(_ title: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(spacing: 0) {
            SectionTitle(title)
            CardColumn(content: content)
        }
    }
}

/// The host's mark and name, and the two things most done with it: under
/// the name where they would leave it a few letters.
private struct HostHeading: View {
    let host: Host
    let actions: HostActions
    @Environment(\.largeText) private var large
    @State private var width: CGFloat = 0

    var body: some View {
        let stacks = large || width < 440
        let layout =
            stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x12))
            : AnyLayout(HStackLayout(spacing: Space.x8))
        layout {
            HStack(spacing: Space.x16) {
                HostMark(host: host, size: 52)
                VStack(alignment: .leading, spacing: Space.x2) {
                    Text(host.title)
                        .type(.paneTitle)
                        .lineLimit(1)
                        .accessibilityAddTraits(.isHeader)
                    Text(host.login)
                        .type(.code, Palette.textMuted)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: Space.x8) {
                ActionButton(String(localized: "编辑"), kind: .secondary) { actions.edit(host) }
                ActionButton(String(localized: "连接"), icon: .squareTerminal) {
                    actions.connect(host)
                }
            }
            .fixedSize()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
    }
}

/// A terminal open on the host: a tap goes to it.
private struct OpenTerminalRow: View {
    let name: String
    let session: TerminalSession
    let action: () -> Void

    var body: some View {
        PressRow(action: action) {
            LucideIcon(
                .terminal, color: session.isClosed ? Palette.textMuted : Palette.accent,
                weight: Lucide.Weight.strong)
            Text(name)
                .type(.body)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            switch session.state {
            case .closed:
                Text("已断开连接").type(.note, Palette.warn)
            case .connecting:
                Text("正在连接…").type(.note, Palette.textMuted)
            case .connected:
                if let latency = session.latency {
                    Text("\(String(latency)) ms").type(.data, Palette.accent)
                } else {
                    Text("已连接").type(.note, Palette.textMuted)
                }
            }
            LucideIcon(
                .chevronRight, size: 18, color: Palette.textMuted, weight: Lucide.Weight.strong)
        }
    }
}

/// How a host's details say its login and its route.
enum HostFacts {
    /// In a line: 使用凭据 · 部署密钥. `credential` names one.
    static func auth(_ auth: HostAuth, credential: (UInt64) -> String?) -> String {
        switch auth {
        case .password: String(localized: "密码")
        case .noPassword: String(localized: "无密码")
        case .credential(let id):
            [String(localized: "使用凭据"), credential(id)].compactMap(\.self)
                .joined(separator: " · ")
        }
    }

    /// In a line: SSH 跳板 · 网关. `host` names a jump host.
    static func route(_ route: HostRoute, host: (UInt64) -> String?) -> String {
        switch route {
        case .direct:
            return String(localized: "直接连接")
        case .jump(let hosts):
            let names = hosts.map { $0.flatMap(host) ?? String(localized: "已删除的主机") }
            return "\(String(localized: "SSH 跳板")) · \(names.joined(separator: " → "))"
        case .proxy(let proxy):
            let kind =
                switch proxy.kind {
                case .http: String(localized: "HTTP 代理")
                case .socks5: String(localized: "SOCKS5 代理")
                }
            return "\(kind) · \(proxy.host):\(proxy.port)"
        case .proxyCommand(let command):
            return "\(String(localized: "代理命令")) · \(command)"
        }
    }
}
