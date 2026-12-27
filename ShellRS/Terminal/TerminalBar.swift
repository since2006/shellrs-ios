import ShellRSCore
import SwiftUI

/// The line over a terminal: 收起, whose it is and how it does, which opens
/// the other terminals to go to, its tools, and 更多. In the terminal's own
/// dark colors, whatever the system's.
struct TerminalBar: View {
    let session: TerminalSession
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            IconAction(.chevronDown, String(localized: "收起"), action: model.hideTerminal)
            TerminalTitle(session: session)
                .frame(maxWidth: .infinity, alignment: .leading)
            IconAction(
                model.sideToolsFitBeside ? .panelRight : .panelBottom, String(localized: "工具"),
                on: model.sideTool != nil, action: model.toggleSideTools
            )
            .disabled(model.sideToolsShown.isEmpty && model.sideTool == nil)
            .overlay(alignment: .topTrailing) {
                if waiting > 0 {
                    CountBadge(count: waiting)
                        .offset(y: 2)
                        .allowsHitTesting(false)
                }
            }
            .accessibilityValue(waiting > 0 ? Text("AI 助手有 \(waiting) 个操作等你确认") : Text(verbatim: ""))
            IconMenu(icon: .ellipsis, label: String(localized: "更多"), items: items)
        }
        .padding(.horizontal, Space.x6)
        .frame(minHeight: Dimens.header)
        .clearOfWindowControls(.leading)
        .overlay(alignment: .bottom) {
            Palette.line.frame(height: 1).ignoresSafeArea(edges: .horizontal)
        }
    }

    /// What AI 助手 asks the user about while no tool shows: it waits there
    /// unseen.
    private var waiting: Int {
        model.sideTool == nil
            ? session.assistant?.calls.values.count { $0.phase == .asking } ?? 0 : 0
    }

    /// Paste and disconnect, which closes the terminal too; for one that ended
    /// by itself, reconnect or close.
    private var items: [MenuItem] {
        guard session.isClosed else {
            var paste = MenuItem(String(localized: "粘贴"), .clipboardPaste) {
                session.surface.paste()
            }
            paste.enabled = session.state == .connected
            return [
                paste, .rule,
                MenuItem(String(localized: "断开连接"), .unplug, danger: true) { model.close(session) },
            ]
        }
        return [
            MenuItem(String(localized: "重新连接"), .refreshCw) { session.start() },
            .rule,
            MenuItem(String(localized: "关闭"), .x) { model.close(session) },
        ]
    }
}

/// The host's mark and name over how the terminal does: a tap lists the
/// terminals open.
private struct TerminalTitle: View {
    let session: TerminalSession
    @Environment(AppModel.self) private var model
    @Environment(Floating.self) private var floating
    @Environment(\.colorScheme) private var scheme
    @State private var frame = CGRect.zero

    var body: some View {
        Button {
            floating.show(
                items, at: .below(frame), from: Self.source, width: 300, scheme: scheme)
        } label: {
            HStack(spacing: Space.x12) {
                HostMark(host: session.host, os: session.os(model), size: 28)
                VStack(alignment: .leading, spacing: 0) {
                    HStack(spacing: Space.x6) {
                        Text(session.host.title)
                            .type(.itemStrong)
                            .lineLimit(1)
                        LucideIcon(
                            .chevronsUpDown, size: 14, color: Palette.textMuted,
                            weight: Lucide.Weight.strong)
                    }
                    StateWord(session: session)
                }
            }
            .padding(.horizontal, Space.x6)
            .frame(minHeight: 48)
        }
        .buttonStyle(
            PressStyle(
                resting: floating.shown?.source == AnyHashable(Self.source)
                    ? Palette.selected : .clear)
        )
        .accessibilityHint("切换终端")
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            frame = $0
        }
    }

    private static let source = "terminals"

    private var items: [MenuItem] {
        model.sessions.map { each in
            let here = each === session
            return MenuItem(each.host.title) {
                model.show(each)
            } row: {
                HStack(spacing: Space.x12) {
                    HostMark(
                        host: each.host, os: each.os(model), dimmed: each.isClosed, size: 28)
                    HStack(spacing: Space.x6) {
                        Text(each.host.title)
                            .type(.body)
                            .lineLimit(1)
                        if here {
                            Cursor()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    StateWord(session: each)
                }
                .frame(minHeight: 52)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(here ? .isSelected : [])
            }
        } + [
            .rule,
            MenuItem(String(localized: "连接其他主机"), .plus, action: model.showHosts),
        ]
    }
}

/// How a terminal does, in a word: its server's round trip while it is
/// connected.
struct StateWord: View {
    let session: TerminalSession

    var body: some View {
        Group {
            if session.isClosed {
                Text("已断开连接").type(.note, Palette.warn)
            } else if session.prompt != nil {
                Text("等待输入").type(.note, Palette.warn)
            } else if session.state == .connecting {
                Text("正在连接…").type(.note, Palette.textMuted)
            } else if let latency = session.latency {
                Text("\(String(latency)) ms").type(.data, Palette.accent)
            } else {
                Text("已连接").type(.note, Palette.textMuted)
            }
        }
        .lineLimit(1)
        .fixedSize()
    }
}

extension TerminalSession {
    /// The system of its host, learned once connected, after the terminal took
    /// its copy of the host.
    @MainActor
    func os(_ model: AppModel) -> HostOs? {
        model.hosts.host(host.id)?.os ?? host.os
    }
}
