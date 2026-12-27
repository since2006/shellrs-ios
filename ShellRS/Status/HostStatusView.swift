import ShellRSCore
import SwiftUI

/// A host's details on 状态, as someone looking after it would want them at
/// a glance: how busy the CPU is and on what, the load, memory and swap,
/// each network interface and TCP, the disks filling and how hard they
/// work, the services that failed, and what the host is. The processes are
/// a page of their own, from its first line.
struct HostStatusView: View {
    let monitor: HostMonitor
    @Environment(AppModel.self) private var model
    @Environment(\.largeText) private var large
    @State private var width: CGFloat = 0
    @State private var scrolled = false

    var body: some View {
        VStack(spacing: 0) {
            head
            ScrollEdge(shown: scrolled)
            ScrollView {
                VStack(spacing: Space.x12) {
                    trouble
                    if case .unsupported = monitor.state {
                        // Nothing more to read.
                    } else if let snapshot = monitor.snapshot {
                        ReadingCards(
                            monitor: monitor, snapshot: snapshot,
                            columns: width >= cardMinimum * 2 + Space.x12 + Space.x16 * 2)
                    } else if monitor.state == .live || monitor.state == .connecting {
                        ProgressView()
                            .tint(Palette.accent)
                            .frame(maxWidth: .infinity)
                            .padding(Space.x32)
                    }
                }
                .padding(.horizontal, Space.x16)
                .padding(.top, Space.x4)
                .padding(.bottom, Space.x24)
            }
            .onLeavingTop { scrolled = $0 }
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .statusPage(monitor)
    }

    /// The host and how it is, its processes and a terminal; in words where
    /// there is room.
    private var head: some View {
        let live = monitor.state == .live
        let words = width >= 600 && !large
        let processes = { model.statusPath.append(.processes(monitor.id)) }
        let connect = { model.openFromStatus(monitor.host) }
        return HStack(spacing: 0) {
            IconAction(.arrowLeft, String(localized: "返回"), action: model.leaveStatusPage)
            HostMark(host: monitor.host, dimmed: !live, size: 32)
            VStack(alignment: .leading, spacing: 0) {
                Text(monitor.host.title)
                    .type(.panelTitle)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)
                switch monitor.state {
                case .asking, .failed, .unsupported:
                    // What is wrong is the first card's to say.
                    Text(monitor.host.login)
                        .type(.data, Palette.textMuted)
                        .lineLimit(1)
                case .idle, .connecting, .live:
                    StatusLine(monitor: monitor)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.leading, Space.x12)
            .padding(.trailing, Space.x8)
            .padding(.vertical, Space.x4)
            if words {
                HStack(spacing: Space.x8) {
                    ActionButton(
                        String(localized: "查看进程"), kind: .secondary, icon: .listFilter,
                        action: processes
                    )
                    .disabled(!live)
                    ActionButton(String(localized: "打开终端"), icon: .squareTerminal, action: connect)
                }
                .fixedSize()
            } else {
                IconAction(
                    .listFilter, String(localized: "查看进程"), size: Dimens.icon, action: processes
                )
                .disabled(!live)
                IconAction(
                    .squareTerminal, String(localized: "打开终端"), size: Dimens.icon, action: connect)
            }
        }
        .padding(.leading, Space.x4)
        .padding(.trailing, words ? Space.x16 : Space.x8)
        .frame(minHeight: Dimens.header)
        .clearOfWindowControls(.leading)
    }

    /// Why the host is not read now, and what to do about it.
    @ViewBuilder
    private var trouble: some View {
        switch monitor.state {
        case .asking(let prompt):
            trouble(StatusLine.asking(prompt), .warn) {
                ActionButton(String(localized: "处理…")) { model.monitorAnswered = monitor }
            }
        case .failed(let reason):
            trouble(reason, .bad) { reconnect }
        case .unsupported(let system):
            trouble(Describe.unsupportedSystem(system), .warn) { reconnect }
        case .idle, .connecting, .live:
            EmptyView()
        }
    }

    private var reconnect: some View {
        ActionButton(String(localized: "重新连接"), kind: .secondary) { monitor.reconnect() }
    }

    private func trouble(_ text: String, _ kind: Notice.Kind, @ViewBuilder button: () -> some View)
        -> some View
    {
        CardColumn {
            VStack(alignment: .leading, spacing: Space.x12) {
                Notice(text, kind)
                button()
            }
            .padding(Space.x16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// What was read of a host, a card for each part: in `columns`, the CPU and
/// the memory beside the rest. On a host's details, and in 系统监控 beside a
/// terminal.
struct ReadingCards: View {
    let monitor: any HostReadings
    let snapshot: HostSnapshot
    let columns: Bool

    var body: some View {
        let layout =
            columns
            ? AnyLayout(HStackLayout(alignment: .top, spacing: Space.x12))
            : AnyLayout(VStackLayout(spacing: Space.x12))
        layout {
            VStack(spacing: Space.x12) {
                cpu
                memory
            }
            .frame(maxWidth: .infinity)
            VStack(spacing: Space.x12) {
                network
                disks
                services
                system
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// A share's last minutes, in the colour of how full it is now.
    private func chart(
        _ name: String, now: Double?, height: CGFloat, value: @escaping (HostMonitor.Point) -> Double?
    ) -> some View {
        HistoryChart(
            points: monitor.history,
            series: [.init(name: name, color: Severity(percent: now).mark, value: value)],
            top: 100, height: height, axis: { "\(Int($0))%" }, format: StatusFormat.percent)
    }

    @ViewBuilder
    private var cpu: some View {
        let cpu = snapshot.cpu
        let cores = snapshot.cores
        ReadingCard(
            title: "CPU", note: cores > 0 ? String(localized: "\(cores) 核") : nil,
            value: cpu.map { StatusFormat.percent($0.total) } ?? "—",
            alert: Severity(percent: cpu?.total) == .critical
        ) {
            chart("CPU", now: cpu?.total, height: 96) { $0.cpu }
            if let cpu {
                FigureGrid(
                    Figure(String(localized: "用户"), StatusFormat.percent(cpu.user)),
                    Figure(String(localized: "系统"), StatusFormat.percent(cpu.system)),
                    Figure(
                        String(localized: "I/O 等待"), StatusFormat.percent(cpu.iowait),
                        alert: cpu.iowait >= 10),
                    Figure(
                        String(localized: "虚拟机窃取"), StatusFormat.percent(cpu.steal),
                        alert: cpu.steal >= 10))
                if cpu.cores.count > 1 {
                    CoreBars(cores: cpu.cores)
                }
            }
            if let load = snapshot.load {
                let over = { (value: Double) in cores > 0 && value >= Double(cores) }
                FigureGrid(
                    Figure(
                        String(localized: "负载 1 分钟"), StatusFormat.load(load.one), alert: over(load.one)),
                    Figure(
                        String(localized: "5 分钟"), StatusFormat.load(load.five), alert: over(load.five)),
                    Figure(
                        String(localized: "15 分钟"), StatusFormat.load(load.fifteen),
                        alert: over(load.fifteen)))
                if let running = load.running, let tasks = load.tasks {
                    FigureGrid(
                        Figure(
                            String(localized: "进程"),
                            String(localized: "\(String(running)) 运行 / 共 \(String(tasks))")))
                }
            }
            if let cpu, cpu.iowait >= 10 || cpu.steal >= 10 {
                Notice(
                    String(localized: "I/O 等待高说明磁盘跟不上；虚拟机窃取高说明宿主机超售，CPU 被别的虚拟机占用。"), .warn)
            } else if let load = snapshot.load, cores > 0, load.one >= Double(cores) {
                Notice(String(localized: "1 分钟负载已超过核数，有进程在排队等 CPU 或磁盘。"), .warn)
            }
        }
    }

    private var memory: some View {
        let memory = snapshot.memory
        let title = String(localized: "内存")
        return ReadingCard(
            title: title, note: String(localized: "共 \(StatusFormat.bytes(memory.total))"),
            value: StatusFormat.percent(memory.percent),
            alert: Severity(percent: memory.percent) == .critical
        ) {
            chart(title, now: memory.percent, height: 72) { $0.memory }
            FigureGrid(
                Figure(String(localized: "已用"), StatusFormat.bytes(memory.used)),
                Figure(String(localized: "可用"), StatusFormat.bytes(memory.available)),
                Figure(String(localized: "缓存"), StatusFormat.bytes(memory.buffers + memory.cached)),
                Figure(
                    String(localized: "交换空间"),
                    memory.swapTotal > 0
                        ? StatusFormat.outOf(
                            StatusFormat.bytes(memory.swapUsed), StatusFormat.bytes(memory.swapTotal))
                        : String(localized: "未启用"),
                    alert: memory.swapTotal > 0 && Severity(percent: memory.swapPercent) != .normal))
        }
    }

    private var network: some View {
        let main = snapshot.mainInterface
        let received = String(localized: "接收")
        let sent = String(localized: "发送")
        return ReadingCard(
            title: String(localized: "网络"), note: main.map { String(localized: "主网卡 \($0.name)") }
        ) {
            if let main {
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.x20) {
                        named(received, main.received, .arrowDown, Palette.chartIn)
                        named(sent, main.transmitted, .arrowUp, Palette.chartOut)
                    }
                    VStack(alignment: .leading, spacing: Space.x4) {
                        named(received, main.received, .arrowDown, Palette.chartIn)
                        named(sent, main.transmitted, .arrowUp, Palette.chartOut)
                    }
                }
                let history = monitor.history
                HistoryChart(
                    points: history,
                    series: [
                        .init(name: received, color: Palette.chartIn, value: { $0.received }),
                        .init(name: sent, color: Palette.chartOut, value: { $0.transmitted }),
                    ],
                    top: StatusFormat.rateTop(
                        history.map { max($0.received ?? 0, $0.transmitted ?? 0) }.max() ?? 0),
                    axis: {
                        let rate = StatusFormat.compactRate($0)
                        return "\(rate.number) \(rate.unit)"
                    }, format: { StatusFormat.rate($0) })
            } else {
                Text("没有在用的网卡").type(.body, Palette.textMuted)
            }
            ForEach(snapshot.busyInterfaces.filter { $0.name != main?.name }, id: \.name) {
                other($0)
            }
            let figures = [
                main.map { Figure(String(localized: "累计流量"), StatusFormat.bytes($0.bytes)) },
                (snapshot.tcp?.established).map { Figure(String(localized: "TCP 已建立"), String($0)) },
                (snapshot.tcp?.timeWait).map { Figure("TIME_WAIT", String($0)) },
            ].compactMap(\.self)
            if !figures.isEmpty {
                FigureGrid(figures)
            }
        }
    }

    private func named(_ name: String, _ value: Double?, _ icon: Lucide, _ color: Color) -> some View {
        HStack(spacing: Space.x6) {
            LucideIcon(icon, size: 14, color: color, weight: 2.25)
            Text(name).type(.note, Palette.textMuted)
            Text(verbatim: StatusFormat.rate(value)).type(.dataLg)
        }
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }

    /// An interface besides the main one.
    private func other(_ one: InterfaceRate) -> some View {
        HStack(spacing: Space.x12) {
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(verbatim: one.name).type(.dataLg)
                Text("累计 \(StatusFormat.bytes(one.bytes))").type(.note, Palette.textMuted)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(spacing: Space.x4) {
                RateFigure(received: one.received)
                RateFigure(sent: one.transmitted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text("接收 \(StatusFormat.rate(one.received))，发送 \(StatusFormat.rate(one.transmitted))"))
        }
        .accessibilityElement(children: .combine)
    }

    private var disks: some View {
        ReadingCard(title: String(localized: "磁盘")) {
            let disks = monitor.disks ?? []
            if disks.isEmpty {
                Text(
                    monitor.disks == nil
                        ? String(localized: "正在读取…") : String(localized: "没有读到磁盘")
                )
                .type(.body, Palette.textMuted)
            }
            ForEach(disks, id: \.mount) { disk in
                MeterRow(
                    title: disk.mount, percent: disk.percent,
                    detail: StatusFormat.outOf(
                        StatusFormat.size(disk.used), StatusFormat.size(disk.used + disk.available)))
            }
            ForEach(snapshot.diskIo ?? [], id: \.name) { work($0) }
        }
    }

    /// How hard a disk works: how busy, as the card's I/O ring has the
    /// busiest, and what it reads and writes.
    private func work(_ disk: DiskRate) -> some View {
        let name = Text(verbatim: disk.name).type(.data)
        let figures = HStack(spacing: Space.x16) {
            if let busy = disk.busy {
                Text("繁忙 \(StatusFormat.percent(busy))").type(.note, Severity(percent: busy).words)
            }
            Text(verbatim: "\(String(localized: "读")) \(StatusFormat.rate(disk.read))")
                .type(.note, Palette.textMuted)
            Text(verbatim: "\(String(localized: "写")) \(StatusFormat.rate(disk.written))")
                .type(.note, Palette.textMuted)
        }
        return ViewThatFits(in: .horizontal) {
            HStack(spacing: Space.x16) {
                name
                figures
            }
            VStack(alignment: .leading, spacing: Space.x2) {
                name
                figures
            }
        }
        .lineLimit(1)
        .monospacedDigit()
        .accessibilityElement(children: .combine)
    }

    /// The services that failed, or that none did.
    @ViewBuilder
    private var services: some View {
        if let failed = monitor.failedUnits {
            VStack(spacing: 0) {
                SectionTitle(String(localized: "服务")).padding(.top, Space.x4)
                CardColumn {
                    if failed.isEmpty {
                        service(.circleCheck, Palette.ok) { Text("没有失败的服务").type(.body) }
                    }
                    ForEach(failed, id: \.self) { unit in
                        if unit != failed.first {
                            CardLine()
                        }
                        service(.circleAlert, Palette.danger) {
                            Text(verbatim: unit)
                                .type(.dataLg)
                                .textSelection(.enabled)
                        }
                    }
                }
            }
        }
    }

    private func service(_ icon: Lucide, _ color: Color, @ViewBuilder text: () -> some View) -> some View {
        HStack(spacing: Space.x12) {
            LucideIcon(icon, size: 18, color: color, weight: Lucide.Weight.strong)
            text()
        }
        .padding(.horizontal, Space.x16)
        .padding(.vertical, Space.x8)
        .frame(maxWidth: .infinity, minHeight: Dimens.rowSetting, alignment: .leading)
    }

    private var system: some View {
        let system = monitor.system
        let facts: [(name: String, value: String, mono: Bool)] = [
            (String(localized: "主机名"), system?.hostName ?? "", true),
            (String(localized: "系统"), system?.os ?? "", true),
            (String(localized: "内核"), system?.kernel ?? "", true),
            (String(localized: "架构"), system?.arch ?? "", true),
            (String(localized: "CPU 型号"), system?.cpuModel ?? "", true),
            (String(localized: "运行时长"), snapshot.uptime.map(StatusFormat.uptime) ?? "", false),
            (String(localized: "地址"), monitor.host.subtitle, true),
        ].filter { !$0.1.isEmpty }
        return VStack(spacing: 0) {
            SectionTitle(String(localized: "系统")).padding(.top, Space.x4)
            CardColumn {
                ForEach(facts, id: \.name) { fact in
                    if fact.name != facts.first?.name {
                        CardLine()
                    }
                    FactRow(fact.name, fact.value, mono: fact.mono, copies: true)
                }
            }
        }
    }
}

extension Describe {
    /// Why 状态 reads nothing of a host, in the desktop's words.
    static func unsupportedSystem(_ system: String?) -> String {
        if let system {
            String(localized: "暂不支持 \(system) 的监控，目前只支持 Linux 主机。")
        } else {
            String(localized: "暂不支持这台主机的监控，目前只支持 Linux 主机。")
        }
    }
}
