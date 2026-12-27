import ShellRSCore
import SwiftUI

/// tmux of a terminal, as the desktop's right sidebar has it: the host's
/// sessions, a tap taking the terminal into one.
struct TmuxPane: View {
    @Bindable var tmux: TmuxModel
    let session: TerminalSession
    /// A tap left a command on the terminal's line, or took it into a session.
    let typed: () -> Void
    @State private var naming: Naming?
    @State private var name = ""
    /// Why the name typed will not do.
    @State private var wrong: String?
    @State private var asked: Asked?

    /// What a name is asked for: a new session, or one to rename.
    private enum Naming {
        case new
        case rename(TmuxSession)

        var session: TmuxSession? {
            if case .rename(let session) = self { session } else { nil }
        }
    }

    var body: some View {
        let connected = session.state == .connected
        ToolPage(title: SideTool.tmux.title, subtitle: tmux.read.map(Self.heading), mono: true) {
            if tmux.read?.client != nil {
                IconAction(
                    .logOut, String(localized: "退出当前会话"), size: Dimens.icon, action: tmux.detach
                )
                .disabled(!connected)
            }
            IconAction(.plus, String(localized: "新建 tmux 会话"), size: Dimens.icon) { ask(.new) }
                .disabled(!connected || tmux.read == nil)
            RefreshButton(reading: tmux.reading) { tmux.refresh() }
        } content: {
            ToolContent(read: tmux.read, unread: tmux.unread, words: Self.words) {
                tmux.refresh()
            } content: { read in
                if read.sessions.isEmpty {
                    EmptyPage(
                        icon: .layers, title: String(localized: "没有 tmux 会话"), text: Self.note
                    ) {
                        ActionButton(String(localized: "新建 tmux 会话")) { ask(.new) }
                            .disabled(!connected)
                    }
                } else {
                    ToolList {
                        ForEach(read.sessions, id: \.id) { each in
                            row(each, current: each.id == read.current)
                        }
                        ToolNote(Self.note)
                    }
                }
            }
        }
        .task(id: connected) { tmux.refresh() }
        .toast($tmux.notice)
        .raises(naming.map(dialog))
        .raises(.tool($asked, $tmux.problem))
    }

    /// The version, and whose sessions they are when not the login's.
    private static func heading(_ read: TmuxModel.Read) -> String {
        [read.version, read.user?.name].compactMap(\.self).joined(separator: " · ")
    }

    private static var note: String {
        String(localized: "会话里的程序在手机断线后继续运行，重新连接后可以接着用。")
    }

    private static let words = ToolWords(
        away: String(localized: "连接后这里显示主机上的 tmux 会话。"),
        missing: .init(title: String(localized: "远端未安装 tmux"))
    ) { _ in
        .init(title: String(localized: "暂不支持这台主机上的 tmux"))
    }

    /// A session: its name, marked when the terminal is in it, over its
    /// windows, how many are attached and its folder.
    private func row(_ each: TmuxSession, current: Bool) -> some View {
        ToolRow(
            source: each.id, name: each.name, details: Self.summary(each, current: current),
            here: current
        ) {
            var items: [MenuItem] = []
            if !current {
                items.append(
                    MenuItem(String(localized: "tmux.attach", defaultValue: "连接"), .logIn) {
                        tmux.attach(each, entered: typed)
                    })
            }
            return items + [
                MenuItem(String(localized: "重命名"), .pencil) { ask(.rename(each)) },
                .rule,
                MenuItem(String(localized: "结束会话"), .circleX, danger: true) {
                    end(each, current: current)
                },
            ]
        } action: {
            tmux.attach(each, entered: typed)
        } lead: {
            LucideIcon(.layers, color: Palette.textSoft)
        } tail: {
        }
    }

    private static func summary(_ each: TmuxSession, current: Bool) -> String {
        [
            current ? String(localized: "当前") : nil,
            String(localized: "\(Int(each.windows)) 个窗口"),
            each.attached > 0 ? String(localized: "已连接 \(Int(each.attached))") : nil,
            each.path.isEmpty ? nil : each.path,
        ]
        .compactMap(\.self).joined(separator: " · ")
    }

    // MARK: Asking

    private func end(_ each: TmuxSession, current: Bool) {
        asked = Asked(
            title: String(localized: "结束 tmux 会话“\(each.name)”？"),
            message: current
                ? String(localized: "终端正在这个会话里，结束后回到 shell。会话里运行的程序都会被结束。")
                : String(localized: "会话里运行的程序都会被结束。"),
            button: String(localized: "结束会话"), danger: true
        ) { tmux.kill(each) }
    }

    private func ask(_ naming: Naming) {
        name = naming.session?.name ?? ""
        wrong = nil
        self.naming = naming
    }

    private func dialog(_ naming: Naming) -> NameDialog {
        let renaming = naming.session
        return NameDialog(
            title: renaming == nil
                ? String(localized: "新建 tmux 会话") : String(localized: "重命名 tmux 会话"),
            confirm: renaming == nil
                ? String(localized: "tmux.create", defaultValue: "新建") : String(localized: "重命名"),
            name: Binding {
                name
            } set: {
                name = $0
                wrong = nil
            },
            placeholder: String(localized: "例如 train"), error: wrong,
            note: renaming == nil
                ? String(localized: "留空时由 tmux 编号。只能用字母、数字、- 和 _。")
                : String(localized: "只能用字母、数字、- 和 _。")
        ) {
            commit(renaming)
        } cancel: {
            self.naming = nil
        }
    }

    private func commit(_ renaming: TmuxSession?) {
        let typed = name.trimmingCharacters(in: .whitespaces)
        // Its own name, which may be one that could not be given here, stays.
        wrong = typed == renaming?.name ? nil : tmux.nameProblem(typed, renaming: renaming)
        guard wrong == nil else { return }
        naming = nil
        if let renaming {
            if typed != renaming.name { tmux.rename(renaming, to: typed) }
        } else {
            tmux.start(typed.isEmpty ? nil : typed, entered: self.typed)
        }
    }
}
