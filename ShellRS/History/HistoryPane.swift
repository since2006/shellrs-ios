import ShellRSCore
import SwiftUI
import UIKit

/// 历史命令 of a terminal, as the desktop's right sidebar has it: the
/// commands the host's shell kept, the newest first and each once. A tap
/// types one into the terminal, a hold runs or copies it; its name opens the
/// files to read when the host has several.
struct HistoryPane: View {
    @Bindable var history: HistoryModel
    let session: TerminalSession
    /// A tap left a command on the terminal's line, or took it into a session.
    let typed: () -> Void
    @State private var searching = false
    /// Why the terminal would not take a command.
    @State private var refused: String?

    var body: some View {
        ToolPage(title: SideTool.history.title, subtitle: file, mono: true, menu: files) {
            if case .read(_, _, _, let entries, _) = history.state, !entries.isEmpty {
                SearchButton(searching: $searching, query: $history.query)
            }
            RefreshButton(reading: history.state == .reading, action: history.read)
        } content: {
            VStack(spacing: 0) {
                if searching {
                    ToolSearch(placeholder: String(localized: "搜索命令"), query: $history.query)
                }
                content
            }
        }
        .toast($refused, .warn)
        .raises(
            history.problem.map { words in
                Question.problem(String(localized: "出错了"), words) { history.problem = nil }
            })
    }

    private var file: String? {
        if case .read(_, let file, _, _, _) = history.state { return file }
        return nil
    }

    /// The files there are to read, when there are several.
    private var files: ToolTitleMenu? {
        guard case .read(_, let file, let found, _, _) = history.state, found.count > 1 else {
            return nil
        }
        return ToolTitleMenu(label: String(localized: "选择读取哪个历史文件")) {
            found.map { each in
                .choice(each.file, chosen: each.file == file, mono: true) {
                    if each.file != file { history.pick(each.file) }
                }
            }
        }
    }

    @ViewBuilder
    private var content: some View {
        switch history.state {
        case .reading:
            WaitingPage(text: String(localized: "正在读取…"))
        case .notConnected:
            EmptyPage(
                icon: .unplug, title: String(localized: "终端没有连接"),
                text: String(localized: "连接后这里显示主机上的历史命令。")
            ) {}
        case .missing:
            EmptyPage(
                icon: .rotateCcwClock, title: String(localized: "没有历史命令"),
                text: String(localized: "没有找到 bash、zsh 或 fish 的历史文件。bash 和 zsh 一般在退出时才写入。")
            ) {}
        case .unsupported:
            EmptyPage(
                icon: .ban, title: String(localized: "暂不支持这台主机的历史命令"),
                text: String(localized: "只支持 bash、zsh 和 fish。")
            ) {}
        case .failed(let why):
            UnreadPage(why: why, again: history.read)
        case .read(let shell, _, _, let entries, let truncated):
            if entries.isEmpty {
                EmptyPage(
                    icon: .rotateCcwClock, title: String(localized: "没有历史命令"),
                    text: Self.note(shell)
                ) {}
            } else if history.shown.isEmpty {
                NothingFound(query: $history.query)
            } else {
                list(shell, truncated: truncated)
            }
        }
    }

    private func list(_ shell: HistoryShell, truncated: Bool) -> some View {
        let now = Int64(Date().timeIntervalSince1970)
        return ToolList {
            // The core lists each command once.
            ForEach(history.shown, id: \.command) { row($0, now: now) }
            if truncated {
                ToolNote(String(localized: "历史文件太长，只读了最后 \(Int(historyLimit() / 1024)) KB。"))
            }
            if let note = Self.note(shell) {
                ToolNote(note)
            }
        }
    }

    private func row(_ entry: HistoryEntry, now: Int64) -> some View {
        // Run once, who knows when: nothing worth a line.
        let when =
            entry.lastRun == nil && entry.runs == 1 ? "" : HistoryModel.summary(entry, now: now)
        return HoldButton(source: entry.command) {
            [
                MenuItem(String(localized: "输入到终端"), .squareTerminal) { enter(entry, run: false) },
                MenuItem(String(localized: "执行"), .play) { enter(entry, run: true) },
                MenuItem(String(localized: "复制"), .copy) {
                    UIPasteboard.general.string = entry.command
                },
            ]
        } action: {
            enter(entry, run: false)
        } content: {
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(verbatim: HistoryModel.oneLine(entry.command))
                    .type(.code)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !when.isEmpty {
                    Text(verbatim: when)
                        .type(.note, Palette.textMuted)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, Space.x12)
            .padding(.vertical, Space.x6)
            .frame(maxWidth: .infinity, minHeight: Dimens.rowCompact, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    private func enter(_ entry: HistoryEntry, run: Bool) {
        refused = session.enterCommand(entry.command, run: run)
        if refused == nil, !run {
            typed()
        }
    }

    /// Why a command just run may not be listed yet, for the shells that
    /// write their file on exit.
    private static func note(_ shell: HistoryShell) -> String? {
        switch shell {
        case .bash: String(localized: "这个终端里执行的命令，bash 退出后才会出现在这里。")
        case .zsh:
            String(
                localized:
                    "这个终端里执行的命令，zsh 退出后才会出现在这里；开了 SHARE_HISTORY 或 INC_APPEND_HISTORY 时（oh-my-zsh 默认开），刷新就能看到。"
            )
        case .fish: nil
        }
    }
}
