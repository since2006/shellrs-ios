import ShellRSCore
import SwiftUI

/// Docker beside a terminal or over it, as the desktop's right sidebar has
/// it: the host's containers by compose project, its volumes, images and
/// networks; a tap opens one in full, a container with its output.
struct DockerPane: View {
    @Bindable var docker: DockerModel
    let session: TerminalSession
    @State private var steps: [Step] = []
    @State private var asked: Asked?

    fileprivate enum Step: Hashable {
        case container(DockerContainer)
        case logs(DockerContainer)
        case item(DockerItem)
    }

    var body: some View {
        ToolStack(steps: $steps) {
            lists
        } page: { step in
            switch step {
            case .container(let container):
                ContainerDetails(docker: docker, listed: container, steps: $steps, asked: $asked)
            case .logs(let container):
                LogPage(
                    title: String(localized: "日志"), subtitle: container.name, back: .back($steps)
                ) { await docker.logs(container.id) }
            case .item(let item):
                ItemDetails(docker: docker, listed: item, steps: $steps, asked: $asked)
            }
        }
        .task(id: session.state == .connected) { docker.refresh() }
        .toast($docker.notice)
        .raises(.tool($asked, $docker.problem))
    }

    private var lists: some View {
        ToolPage(title: SideTool.docker.title, subtitle: docker.summary) {
            RefreshButton(reading: docker.reading, action: docker.refresh)
        } content: {
            ToolContent(
                read: docker.read, unread: docker.unread, words: Self.words, again: docker.refresh
            ) { read in
                VStack(spacing: 0) {
                    Segments(DockerTab.allCases, chosen: $docker.tab, count: docker.count) {
                        Self.label($0)
                    }
                    .padding(.horizontal, Space.x16)
                    .padding(.bottom, Space.x8)
                    if docker.count(docker.tab) == 0 {
                        EmptyPage(title: Self.empty(docker.tab)) {}
                            .frame(maxHeight: .infinity)
                    } else {
                        list(read)
                    }
                }
            }
        }
    }

    private func list(_ read: DockerModel.Read) -> some View {
        ToolList {
            switch docker.tab {
            case .containers:
                ForEach(read.projects, id: \.name) { project in
                    ProjectCard(
                        project: project, docker: docker, asked: $asked
                    ) { container($0) }
                    .listRowInsets(
                        EdgeInsets(
                            top: Space.x4, leading: Space.x16, bottom: Space.x8, trailing: Space.x16))
                }
                if !read.standalone.isEmpty {
                    if !read.projects.isEmpty {
                        ToolHeading(String(localized: "独立容器"), count: read.standalone.count)
                    }
                    ForEach(read.standalone, id: \.id) { container($0) }
                }
            case .volumes: ForEach(read.volumes, id: \.id) { item($0) }
            case .images: ForEach(read.images, id: \.id) { item($0) }
            case .networks: ForEach(read.networks, id: \.id) { item($0) }
            }
            if let engine = docker.engine {
                ToolNote(engine)
            }
        }
        // Another tab is another list, from its top.
        .id(docker.tab)
    }

    /// A container: its image and ports, and how it is doing.
    private func container(_ container: DockerContainer) -> some View {
        ToolRow(
            source: container.id, name: container.name,
            details: [container.image, container.ports].filter { !$0.isEmpty }
                .joined(separator: " · "),
            mono: true, busy: docker.busy == container.name
        ) {
            ContainerCommand.offered(up: container.up).map { command in
                item(Describe.containerCommand(command), command.icon) {
                    ask(docker, Containers(container), command, $asked)
                }
            } + (container.up ? [] : removal(DockerRemoval(container)))
        } action: {
            steps.append(.container(container))
        } lead: {
            StatusDot(color: container.state.color)
        } tail: {
            Text(verbatim: Describe.containerState(container.state))
                .type(.note, container.state == .dead ? Palette.danger : Palette.textMuted)
                .fixedSize()
        }
    }

    /// A volume, an image or a network, and removing it when nothing uses
    /// it.
    private func item(_ item: DockerItem) -> some View {
        let name = Describe.dockerItem(item)
        return ToolRow(
            source: "\(item.object) \(item.id)", name: name, details: item.detail, mono: true,
            busy: docker.busy == name, more: item.usage == .unused
        ) {
            item.usage == .unused ? Array(removal(DockerRemoval(item)).dropFirst()) : []
        } action: {
            steps.append(.item(item))
        } lead: {
        } tail: {
            if let usage = Describe.dockerUsage(item) {
                Text(verbatim: usage)
                    .type(.note, Palette.textMuted)
                    .fixedSize()
            }
        }
    }

    /// One command runs at a time.
    private func item(_ title: String, _ icon: Lucide, action: @escaping () -> Void) -> MenuItem {
        var item = MenuItem(title, icon, action: action)
        item.enabled = docker.busy == nil
        return item
    }

    /// 删除, apart from what is over it.
    private func removal(_ removal: DockerRemoval) -> [MenuItem] {
        var item = MenuItem(String(localized: "删除"), .trash, danger: true) {
            ask(docker, removal, $asked)
        }
        item.enabled = docker.busy == nil
        return [.rule, item]
    }

    private static let words = ToolWords(
        away: String(localized: "连接后这里显示主机上的容器。"),
        missing: .init(title: String(localized: "这台主机没有安装 Docker"))
    ) { _ in
        .init(title: String(localized: "暂不支持这台主机上的 Docker"))
    }

    private static func label(_ tab: DockerTab) -> String {
        switch tab {
        case .containers: String(localized: "容器")
        case .volumes: String(localized: "卷")
        case .images: String(localized: "镜像")
        case .networks: String(localized: "docker.networks", defaultValue: "网络")
        }
    }

    private static func empty(_ tab: DockerTab) -> String {
        switch tab {
        case .containers: String(localized: "没有容器")
        case .volumes: String(localized: "没有卷")
        case .images: String(localized: "没有镜像")
        case .networks: String(localized: "没有网络")
        }
    }
}

/// A compose project: how many of its containers run, all of them started or
/// stopped at once; a tap shows them.
private struct ProjectCard<Row: View>: View {
    let project: DockerProject
    let docker: DockerModel
    @Binding var asked: Asked?
    @ViewBuilder let row: (DockerContainer) -> Row

    var body: some View {
        let open = docker.isUnfolded(project)
        CardColumn {
            HStack(spacing: 0) {
                HoldButton(source: "project \(project.name)", radius: 0) {
                    []
                } action: {
                    withAnimation { docker.toggle(project) }
                } content: {
                    HStack(spacing: Space.x8) {
                        FoldMark(open: open)
                        VStack(alignment: .leading, spacing: Space.x2) {
                            Text(verbatim: project.name)
                                .type(.itemStrong)
                                .truncationMode(.middle)
                            Text("\(Int(project.running))/\(project.containers.count) 运行中")
                                .type(.note, Palette.textMuted)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.leading, Space.x12)
                    .padding(.vertical, Space.x6)
                    .frame(minHeight: Dimens.row)
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(open ? Text("已展开") : Text("已折叠"))
                }
                if docker.busy == project.name {
                    BusyMark()
                } else {
                    ForEach(ContainerCommand.offered(up: project.running > 0), id: \.self) { command in
                        IconAction(
                            command.icon, Describe.containerCommand(command), size: Dimens.icon
                        ) {
                            ask(docker, Containers(project), command, $asked)
                        }
                        .disabled(docker.busy != nil)
                    }
                }
            }
            .padding(.trailing, Space.x4)
            if open {
                CardLine()
                VStack(spacing: 0) {
                    ForEach(project.containers, id: \.id) { row($0) }
                }
                .padding(.vertical, Space.x4)
            }
        }
    }
}

extension ContainerState {
    /// Green up, orange on its way or paused, red dead, the rest quiet.
    fileprivate var color: Color {
        switch self {
        case .running: Palette.ok
        case .paused, .restarting, .removing: Palette.warn
        case .dead: Palette.danger
        case .created, .exited: Palette.control
        }
    }
}

extension ContainerCommand {
    fileprivate static func offered(up: Bool) -> [Self] {
        [up ? .stop : .start, .restart]
    }

    fileprivate var icon: Lucide {
        switch self {
        case .start: .play
        case .stop: .circleStop
        case .restart: .rotateCw
        }
    }
}

extension DockerRemoval {
    fileprivate init(_ item: DockerItem) {
        self.init(object: item.object, id: item.id, name: Describe.dockerItem(item))
    }

    fileprivate init(_ container: DockerContainer) {
        self.init(object: .container, id: container.id, name: container.name)
    }
}

/// Runs `command` on `containers`, once agreed to if it takes something
/// away.
@MainActor
private func ask(
    _ docker: DockerModel, _ containers: Containers, _ command: ContainerCommand,
    _ asked: Binding<Asked?>, done: @escaping () -> Void = {}
) {
    let run = { docker.control(containers, command, done: done) }
    guard let question = DockerModel.question(containers, command) else {
        run()
        return
    }
    asked.wrappedValue = Asked(
        title: question.title, message: question.message,
        button: Describe.containerCommand(command), run: run)
}

/// Removes it, once agreed to.
@MainActor
private func ask(
    _ docker: DockerModel, _ removal: DockerRemoval, _ asked: Binding<Asked?>,
    removed: @escaping () -> Void = {}
) {
    let question = DockerModel.question(removal)
    asked.wrappedValue = Asked(
        title: question.title, message: question.message, button: String(localized: "删除"),
        danger: true
    ) { docker.remove(removal, removed: removed) }
}

// MARK: Details

/// A container in full and the last of its output, with what can be done to
/// it.
private struct ContainerDetails: View {
    let docker: DockerModel
    let listed: DockerContainer
    @Binding var steps: [DockerPane.Step]
    @Binding var asked: Asked?
    /// Counts the commands run: both are read again after one.
    @State private var turn = 0
    @State private var details: Result<[DockerDetails], Unread>?
    @State private var logs: Result<String, Unread>?

    var body: some View {
        let container = docker.container(listed.id) ?? listed
        ToolPage(
            title: container.name,
            subtitle: "\(Describe.containerState(container.state)) · \(container.image)",
            lead: .back($steps)
        ) {
            // Docker removes a running container only by force.
            if !container.up {
                RemoveAction(docker: docker, removal: DockerRemoval(container), asked: $asked) {
                    steps.removeAll()
                }
            }
        } content: {
            ToolCards {
                ActionGrid(
                    actions: ContainerCommand.offered(up: container.up).map { command in
                        .init(title: Describe.containerCommand(command), icon: command.icon) {
                            ask(docker, Containers(container), command, $asked) { turn += 1 }
                        }
                    }
                )
                .disabled(docker.busy != nil)
                CardSection(String(localized: "日志")) {
                    LogCard(read: logs) { steps.append(.logs(container)) }
                }
                ReadDetails(read: details) { DockerSections(sections: $0) }
            }
        }
        .task(id: turn) { details = await docker.details(.container, listed.id) }
        .task(id: turn) { logs = await docker.logs(listed.id) }
    }
}

/// A volume, an image or a network in full, and removing it.
private struct ItemDetails: View {
    let docker: DockerModel
    let listed: DockerItem
    @Binding var steps: [DockerPane.Step]
    @Binding var asked: Asked?
    @State private var details: Result<[DockerDetails], Unread>?

    var body: some View {
        let item = docker.item(listed.object, listed.id) ?? listed
        let kept = Describe.dockerKept(item.usage)
        ToolPage(
            title: Describe.dockerItem(item),
            subtitle: "\(Describe.dockerObject(item.object)) · \(item.detail)", lead: .back($steps)
        ) {
            if kept == nil {
                RemoveAction(docker: docker, removal: DockerRemoval(item), asked: $asked) {
                    steps.removeAll()
                }
            }
        } content: {
            ToolCards {
                ReadDetails(read: details) { DockerSections(sections: $0) }
                if let kept {
                    ToolNote(kept)
                }
            }
        }
        .task(id: item) {
            details = await docker.details(item.object, item.id, usedBy: item.usedBy)
        }
    }
}

/// 删除 on the bar of what it is about, which goes with it.
private struct RemoveAction: View {
    let docker: DockerModel
    let removal: DockerRemoval
    @Binding var asked: Asked?
    let removed: () -> Void

    var body: some View {
        IconAction(.trash, String(localized: "删除"), size: Dimens.icon) {
            ask(docker, removal, $asked, removed: removed)
        }
        .disabled(docker.busy != nil)
    }
}

/// What Docker says of something, part by part.
private struct DockerSections: View {
    let sections: [DockerDetails]

    var body: some View {
        // By where they are: a kind of part comes once, but lines and names
        // may repeat.
        ForEach(Array(sections.enumerated()), id: \.offset) { _, section in
            if !section.body.isEmpty {
                CardSection(Describe.dockerSection(section.section)) { part(section.body) }
            }
        }
    }

    @ViewBuilder
    private func part(_ part: DockerBody) -> some View {
        switch part {
        case .rows(let rows):
            FactCard(
                rows.map {
                    .init(Describe.dockerLabel($0.label), Describe.dockerValue($0.value), mono: true)
                })
        case .names(let names): PrintedCard(text: names.joined(separator: "\n"))
        case .lines(let lines): PrintedCard(text: lines.joined(separator: "\n"))
        }
    }
}

extension DockerBody {
    fileprivate var isEmpty: Bool {
        switch self {
        case .rows(let rows): rows.isEmpty
        case .names(let names): names.isEmpty
        case .lines(let lines): lines.isEmpty
        }
    }
}
