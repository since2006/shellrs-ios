import ShellRSCore
import SwiftUI

/// 进程管理 beside a terminal or over it, as the desktop's right sidebar has
/// it: the host's processes by memory or CPU; a tap opens one's details, to
/// end it from.
struct ProcessesPane: View {
    @Bindable var processes: ProcessesModel
    let session: TerminalSession
    @State private var searching = false
    /// The process opened, as it was then.
    @State private var steps: [ProcessDetails] = []
    @State private var asked: Asked?

    var body: some View {
        ToolStack(steps: $steps) {
            lists
        } page: {
            ProcessPage(processes: processes, first: $0, steps: $steps, asked: $asked)
        }
        .whileConnected(session, away: processes.notConnected, watch: processes.watch)
        .toast($processes.notice)
        .raises(.tool($asked, $processes.problem))
    }

    private var lists: some View {
        ToolPage(title: SideTool.processes.title, subtitle: summary) {
            if processes.read != nil {
                SearchButton(searching: $searching, query: $processes.query)
            }
            RefreshButton(reading: processes.reading, action: processes.refresh)
        } content: {
            ToolContent(
                read: processes.read, unread: processes.unread, words: Self.words,
                again: processes.refresh
            ) { read in
                VStack(spacing: 0) {
                    if searching {
                        ToolSearch(
                            placeholder: String(localized: "搜索进程名称、PID 或用户"),
                            query: $processes.query)
                    }
                    list(read)
                }
            }
        }
    }

    private var summary: String? {
        processes.read.map {
            String(localized: "共 \($0.processes.count) 个进程 · 每 \(Int(ProcessesModel.interval.components.seconds)) 秒刷新")
        }
    }

    @ViewBuilder
    private func list(_ read: ProcessesModel.Read) -> some View {
        let shown = processes.shown
        if shown.isEmpty {
            if processes.query.allSatisfy(\.isWhitespace) {
                EmptyPage(title: String(localized: "没有进程")) {}
            } else {
                NothingFound(query: $processes.query)
            }
        } else {
            VStack(spacing: 0) {
                ProcessHeadings(order: $processes.order)
                ToolList {
                    if read.truncated {
                        Notice(
                            String(localized: "进程太多，只列出了前 \(Int(statusProcessLimit())) 个。"), .warn
                        )
                        .padding(.horizontal, Space.x12)
                        .padding(.vertical, Space.x8)
                    }
                    ForEach(shown, id: \.pid) { process in
                        Button {
                            if let details = processes.details(process.pid) {
                                steps.append(details)
                            }
                        } label: {
                            ProcessRow(
                                name: process.name,
                                details: [
                                    "PID \(process.pid)", process.user ?? "—",
                                    Describe.processState(process.state),
                                ].joined(separator: " · "),
                                cpu: process.cpu, memory: process.memory, order: processes.order
                            )
                        }
                        .buttonStyle(PressStyle())
                    }
                    // It is as wide as the headings over it.
                    .listRowInsets(EdgeInsets())
                }
                .id(processes.order)
            }
        }
    }

    private static let words = ToolWords(
        away: String(localized: "连接后这里显示主机的进程。"),
        missing: unsupported(nil), unsupported: unsupported)

    private static func unsupported(_ system: String?) -> ToolWords.Said {
        .init(
            title: system.map { String(localized: "暂不支持管理 \($0) 的进程") }
                ?? String(localized: "暂不支持管理这台主机的进程"),
            text: String(localized: "目前只支持 Linux 主机。"))
    }
}

/// A process in full, its command line, and ending it.
private struct ProcessPage: View {
    let processes: ProcessesModel
    /// As it was when opened.
    let first: ProcessDetails
    @Binding var steps: [ProcessDetails]
    @Binding var asked: Asked?
    @State private var latest: ProcessDetails?
    @State private var command: Result<String, Unread>?

    var body: some View {
        let details = latest ?? first
        let process = details.process
        let line = try? command?.get()
        ToolPage(
            title: process.name, subtitle: "PID \(process.pid) · \(process.user ?? "—")",
            mono: true, lead: .back($steps)
        ) {
            CopyAction(String(localized: "复制命令"), line ?? "")
                .disabled(line == nil)
        } content: {
            ToolCards {
                EndProcessButtons(
                    pid: process.pid, name: process.name, user: process.user, asked: $asked
                ) { force in
                    processes.end(process, force: force) { steps.removeAll() }
                }
                CardSection(String(localized: "完整命令")) {
                    ReadDetails(read: command) { PrintedCard(text: $0) }
                }
                CardSection(String(localized: "进程信息")) {
                    FactCard(Self.facts(details))
                }
            }
        }
        .task { command = await processes.commandLine(process.pid) }
        // As each reading has it, and as it last was once it is gone.
        .onChange(of: processes.read) {
            if let now = processes.details(process.pid), now.started == first.started {
                latest = now
            }
        }
    }

    private static func facts(_ details: ProcessDetails) -> [FactCard.Fact] {
        let process = details.process
        return [
            .init(
                String(localized: "父进程"),
                details.parent.map { parent in
                    details.parentName.map { "\($0) (\(parent))" } ?? "PID \(parent)"
                }, mono: true),
            .init(
                String(localized: "process.field.state", defaultValue: "状态"),
                "\(Describe.processState(process.state)) (\(details.letters))"),
            .init(
                String(localized: "启动时间"),
                Date(timeIntervalSince1970: TimeInterval(details.started))
                    .formatted(date: .abbreviated, time: .standard)),
            .init(
                String(localized: "process.field.running", defaultValue: "运行时长"),
                StatusFormat.span(details.runningSeconds)),
            .init(
                String(localized: "CPU 使用率"), process.cpu.map(StatusFormat.percent), mono: true),
            .init(String(localized: "累计 CPU 时间"), StatusFormat.span(details.cpuSeconds)),
            .init(
                String(localized: "常驻内存"),
                "\(StatusFormat.bytes(process.memory)) (\(StatusFormat.percent(process.memoryPercent)))",
                mono: true),
            .init(
                String(localized: "虚拟内存"), StatusFormat.bytes(details.virtualMemory), mono: true),
            .init(String(localized: "线程"), String(details.threads), mono: true),
            .init(
                String(localized: "process.field.terminal", defaultValue: "终端"), details.terminal,
                mono: true),
            .init(String(localized: "优先级"), String(details.priority), mono: true),
            .init("Nice", String(details.nice), mono: true),
            .init(String(localized: "直接子进程"), String(details.children), mono: true),
            .init(String(localized: "全部后代进程"), String(details.descendants), mono: true),
        ]
    }
}
