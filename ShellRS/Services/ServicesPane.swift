import ShellRSCore
import SwiftUI

/// 系统服务 beside a terminal or over it, as the desktop's right sidebar has
/// it: the host's systemd services, the administrator's own first; a tap
/// opens one's state, journal and commands.
struct ServicesPane: View {
    @Bindable var services: ServicesModel
    let session: TerminalSession
    @State private var searching = false
    @State private var steps: [Step] = []
    @State private var asked: Asked?

    fileprivate enum Step: Hashable {
        case service(HostService)
        case journal(HostService)
    }

    var body: some View {
        ToolStack(steps: $steps) {
            lists
        } page: { step in
            switch step {
            case .service(let service):
                ServiceDetails(services: services, listed: service, steps: $steps, asked: $asked)
            case .journal(let service):
                LogPage(
                    title: String(localized: "service.journal", defaultValue: "日志"),
                    subtitle: service.name, back: .back($steps)
                ) { await services.journal(service) }
            }
        }
        .task(id: session.state == .connected) { services.refresh() }
        .toast($services.notice)
        .raises(.tool($asked, $services.problem))
    }

    private var lists: some View {
        ToolPage(
            title: SideTool.services.title, subtitle: services.summary,
            subtitleColor: services.degraded ? Palette.warn : Palette.textMuted
        ) {
            if services.read != nil {
                SearchButton(searching: $searching, query: $services.query)
            }
            RefreshButton(reading: services.reading, action: services.refresh)
        } content: {
            ToolContent(
                read: services.read, unread: services.unread, words: Self.words,
                again: services.refresh
            ) { read in
                VStack(spacing: 0) {
                    if searching {
                        ToolSearch(
                            placeholder: String(localized: "搜索服务名称或描述"), query: $services.query)
                    }
                    Segments(ServiceFilter.allCases, chosen: $services.filter, count: services.count) {
                        Self.label($0)
                    }
                    .padding(.horizontal, Space.x16)
                    .padding(.bottom, Space.x8)
                    list(read)
                }
            }
        }
    }

    @ViewBuilder
    private func list(_ read: ServicesModel.Read) -> some View {
        let shown = services.shown
        if shown.isEmpty {
            if services.query.allSatisfy(\.isWhitespace) {
                EmptyPage(title: String(localized: "没有服务")) {}
            } else {
                NothingFound(query: $services.query)
            }
        } else {
            ToolList {
                ForEach(shown) { group in
                    ToolHeading(
                        group.custom ? String(localized: "自定义服务") : String(localized: "系统服务"),
                        count: group.services.count)
                    ForEach(group.services, id: \.name) { row($0) }
                }
                if let version = read.version {
                    ToolNote(version)
                }
            }
            // Another tab is another list, from its top.
            .id(services.filter)
        }
    }

    /// A service: its name and what it is for, and how it is doing.
    private func row(_ service: HostService) -> some View {
        ToolRow(
            source: service.name, name: service.name, details: Self.description(service),
            busy: services.busy == service.name, more: !service.commands.isEmpty
        ) {
            service.commands.map { command in
                var item = MenuItem(Describe.serviceCommand(command), command.icon) {
                    ask(services, service, command, $asked)
                }
                // One command runs at a time.
                item.enabled = services.busy == nil
                return item
            }
        } action: {
            steps.append(.service(service))
        } lead: {
            StatusDot(color: service.state.color)
        } tail: {
            Text(verbatim: Describe.serviceState(service.state))
                .type(.note, service.state == .failed ? Palette.danger : Palette.textMuted)
                .fixedSize()
        }
    }

    private static let words: ToolWords = {
        let without = ToolWords.Said(
            title: String(localized: "这台主机没有使用 systemd"),
            text: String(localized: "目前只支持使用 systemd 的 Linux 主机。"))
        return ToolWords(away: String(localized: "连接后这里显示主机的系统服务。"), missing: without) {
            system in
            if system == "Linux" { return without }
            return .init(
                title: system.map { String(localized: "暂不支持管理 \($0) 的服务") }
                    ?? String(localized: "暂不支持管理这台主机的服务"),
                text: without.text)
        }
    }()

    private static func label(_ filter: ServiceFilter) -> String {
        switch filter {
        case .all: String(localized: "全部")
        case .running: String(localized: "service.state.active", defaultValue: "运行中")
        case .stopped: String(localized: "service.state.inactive", defaultValue: "已停止")
        case .failed: String(localized: "失败")
        }
    }

    fileprivate static func description(_ service: HostService) -> String {
        service.description.isEmpty ? String(localized: "无描述") : service.description
    }
}

extension ServiceState {
    /// Green running, red failed, orange on its way up or down, the rest
    /// quiet.
    fileprivate var color: Color {
        switch self {
        case .active, .reloading: Palette.ok
        case .failed: Palette.danger
        case .activating, .deactivating: Palette.warn
        case .inactive, .other: Palette.control
        }
    }
}

extension ServiceCommand {
    fileprivate var icon: Lucide {
        switch self {
        case .start: .play
        case .stop: .circleStop
        case .restart: .rotateCw
        case .enable: .circleCheck
        case .disable: .ban
        }
    }
}

/// Runs `command` on `service`, once agreed to if it takes something away.
@MainActor
private func ask(
    _ services: ServicesModel, _ service: HostService, _ command: ServiceCommand,
    _ asked: Binding<Asked?>, done: @escaping () -> Void = {}
) {
    let run = { services.control(service, command, done: done) }
    guard let question = ServicesModel.question(service, command) else {
        run()
        return
    }
    asked.wrappedValue = Asked(
        title: question.title, message: question.message, button: Describe.serviceCommand(command),
        run: run)
}

/// A service's state in full and the last of its journal, with what can be
/// done to it.
private struct ServiceDetails: View {
    let services: ServicesModel
    let listed: HostService
    @Binding var steps: [ServicesPane.Step]
    @Binding var asked: Asked?
    /// Counts the commands run: both are read again after one.
    @State private var turn = 0
    @State private var status: Result<ServiceStatus, Unread>?
    @State private var journal: Result<String, Unread>?

    private var service: HostService {
        (try? status?.get())?.service ?? listed
    }

    var body: some View {
        let service = service
        ToolPage(
            title: service.name, subtitle: ServicesPane.description(service), lead: .back($steps)
        ) {
        } content: {
            ToolCards {
                ActionGrid(
                    actions: (service.commands + [service.bootCommand].compactMap(\.self)).map {
                        command in
                        .init(title: Describe.serviceCommand(command), icon: command.icon) {
                            ask(services, service, command, $asked) { turn += 1 }
                        }
                    }
                )
                .disabled(services.busy != nil)
                CardSection(String(localized: "service.journal", defaultValue: "日志")) {
                    LogCard(read: journal) { steps.append(.journal(listed)) }
                }
                CardSection(String(localized: "状态")) {
                    ReadDetails(read: status) { FactCard(Self.facts($0)) }
                }
            }
        }
        .task(id: turn) { status = await services.status(listed) }
        .task(id: turn) { journal = await services.journal(listed) }
    }

    private static func facts(_ status: ServiceStatus) -> [FactCard.Fact] {
        let service = status.service
        return [
            .init(String(localized: "加载状态"), Describe.serviceLoadState(status.load)),
            .init(
                String(localized: "运行状态"),
                "\(Describe.serviceState(service.state)) / \(Describe.serviceSubState(status.sub))"),
            .init(String(localized: "开机启动"), Describe.serviceFileState(service.fileState)),
            .init(String(localized: "主进程 PID"), status.mainPid.map { String($0) }, mono: true),
            .init(String(localized: "内存"), status.memory.map(StatusFormat.bytes), mono: true),
            .init(String(localized: "任务数"), status.tasks.map { String($0) }, mono: true),
            .init(String(localized: "重启次数"), status.restarts.map { String($0) }, mono: true),
            .init(String(localized: "退出状态"), status.exitStatus.map { String($0) }, mono: true),
            .init(String(localized: "启动时间"), status.started, mono: true),
            // When it last went down; while it runs, that is history.
            .init(
                String(localized: "停止时间"), service.kind == .running ? nil : status.stopped,
                mono: true),
            .init(String(localized: "Unit 文件"), status.path, mono: true),
        ]
    }
}
