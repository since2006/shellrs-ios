import ShellRSCore
import SwiftUI

/// 网络连接 beside a terminal or over it, as the desktop's right sidebar has
/// it: the host's TCP and UDP sockets, what listens first, by protocol,
/// state and search.
struct ConnectionsPane: View {
    @Bindable var connections: ConnectionsModel
    let session: TerminalSession
    @State private var searching = false

    var body: some View {
        ToolPage(title: SideTool.connections.title, subtitle: connections.summary) {
            if connections.read != nil {
                SearchButton(searching: $searching, query: $connections.query)
            }
            RefreshButton(reading: connections.reading, action: connections.refresh)
        } content: {
            ToolContent(
                read: connections.read, unread: connections.unread, words: Self.words,
                again: connections.refresh
            ) { read in
                VStack(spacing: 0) {
                    if searching {
                        ToolSearch(
                            placeholder: String(localized: "搜索地址、端口、状态、PID 或进程"),
                            query: $connections.query)
                    }
                    filters
                    list(read)
                }
            }
        }
        .task(id: session.state == .connected) { connections.refresh() }
    }

    /// The protocol and the state to list.
    private var filters: some View {
        HStack(spacing: Space.x8) {
            ChoiceButton(
                values: ProtocolFilter.allCases, chosen: $connections.protocols,
                title: String(localized: "协议")
            ) {
                switch $0 {
                case .all: String(localized: "全部协议")
                case .tcp: "TCP"
                case .udp: "UDP"
                }
            }
            ChoiceButton(
                values: StateFilter.allCases, chosen: $connections.states,
                title: String(localized: "状态")
            ) {
                switch $0 {
                case .all: String(localized: "全部状态")
                case .listen: String(localized: "监听")
                case .established: String(localized: "socket.established", defaultValue: "已连接")
                case .timeWait: "TIME_WAIT"
                case .closeWait: "CLOSE_WAIT"
                case .other: String(localized: "其他状态")
                }
            }
        }
        .padding(.horizontal, Space.x16)
        .padding(.bottom, Space.x8)
    }

    @ViewBuilder
    private func list(_ read: ConnectionsModel.Read) -> some View {
        let shown = connections.shown
        if shown.isEmpty {
            if !connections.filtered {
                EmptyPage(title: String(localized: "没有网络连接")) {}
            } else {
                EmptyPage(title: String(localized: "没有符合条件的连接")) {
                    ActionButton(String(localized: "清除筛选"), kind: .plain) {
                        connections.query = ""
                        connections.protocols = .all
                        connections.states = .all
                    }
                }
            }
        } else {
            ToolList {
                if read.truncated {
                    Notice(
                        String(localized: "连接太多，只列出了前 \(Int(connectionsLimit())) 条。"), .warn
                    )
                    .padding(.horizontal, Space.x12)
                    .padding(.vertical, Space.x8)
                }
                if connections.filtered {
                    ToolNote(String(localized: "筛选出 \(shown.count) 条"))
                }
                switch read.owners {
                case .all: EmptyView()
                case .own: ToolNote(String(localized: "当前用户不是 root，只能看到自己的进程。"))
                case .none: ToolNote(String(localized: "这台主机没有 ss 命令，看不到占用连接的进程。"))
                }
                // The core lists a socket of one protocol, state and pair of
                // addresses once.
                ForEach(shown, id: \.id) { SocketRow(socket: $0) }
            }
            .id([AnyHashable(connections.protocols), AnyHashable(connections.states)])
        }
    }

    private static let words = ToolWords(
        away: String(localized: "连接后这里显示主机的网络连接。"),
        missing: unsupported(nil), unsupported: unsupported)

    private static func unsupported(_ system: String?) -> ToolWords.Said {
        .init(
            title: system.map { String(localized: "暂不支持查看 \($0) 的网络连接") }
                ?? String(localized: "暂不支持查看这台主机的网络连接"),
            text: String(localized: "目前只支持 Linux 主机。"))
    }
}

extension HostSocket {
    fileprivate var id: String { "\(`protocol`) \(state) \(local) \(peer)" }
}

/// A socket in full: its state and protocol, what holds it, and its
/// addresses, to select from.
private struct SocketRow: View {
    let socket: HostSocket

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Space.x4) {
                HStack(spacing: Space.x8) {
                    StatusDot(color: color)
                    Text(verbatim: Describe.socketState(socket))
                        .type(.button)
                        .fixedSize()
                    Text(verbatim: about)
                        .type(.dataSm, Palette.textMuted)
                        .fixedSize()
                    Text(verbatim: holder)
                        .type(.note, Palette.textMuted)
                        .truncationMode(.middle)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
                .lineLimit(1)
                Grid(
                    alignment: .leadingFirstTextBaseline, horizontalSpacing: Space.x12,
                    verticalSpacing: Space.x2
                ) {
                    address(String(localized: "本地"), socket.local)
                    // What listens has no peer to speak of.
                    if socket.role != .listening {
                        address(String(localized: "远端"), socket.peer)
                    }
                }
                .padding(.leading, Space.x16)
            }
            .padding(.vertical, Space.x12)
            .padding(.horizontal, Space.x12)
            CardLine()
        }
    }

    private func address(_ label: String, _ value: String) -> some View {
        GridRow {
            Text(verbatim: label)
                .type(.note, Palette.textMuted)
            Text(verbatim: value)
                .type(.data)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 「TCP · 传出」; what listens says that already.
    private var about: String {
        let name = socket.protocol == .tcp ? "TCP" : "UDP"
        return socket.role == .listening
            ? name : "\(name) · \(Describe.socketRole(socket.role))"
    }

    private var holder: String {
        [Describe.socketProcesses(socket), socket.user].compactMap(\.self).joined(separator: " · ")
    }

    private var color: Color {
        switch socket.state {
        case .listen, .established: Palette.ok
        case .closeWait: Palette.warn
        default: Palette.control
        }
    }
}
