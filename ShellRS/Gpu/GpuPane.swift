import ShellRSCore
import SwiftUI

/// GPU/NPU beside a terminal or over it, as the desktop's right sidebar has
/// it: the figures over every device, the devices, each unfolding to its
/// details, and what computes on them, to end one from its details.
struct GpuPane: View {
    @Bindable var gpu: GpuModel
    let session: TerminalSession
    @State private var steps: [GpuProcess] = []
    @State private var asked: Asked?

    var body: some View {
        ToolStack(steps: $steps) {
            devices
        } page: {
            GpuProcessPage(gpu: gpu, process: $0, steps: $steps, asked: $asked)
        }
        .whileConnected(session, away: gpu.notConnected, watch: gpu.watch)
        .toast($gpu.notice)
        .raises(.tool($asked, $gpu.problem))
    }

    private var devices: some View {
        ToolPage(title: SideTool.gpu.title, subtitle: gpu.read.map(Self.summary)) {
            RefreshButton(reading: gpu.reading, action: gpu.refresh)
        } content: {
            ToolContent(read: gpu.read, unread: gpu.unread, words: Self.words, again: gpu.refresh) {
                read in
                if read.devices.isEmpty, read.errors.isEmpty {
                    EmptyPage(title: String(localized: "没有找到设备")) {}
                } else {
                    ToolCards(spacing: Space.x12) {
                        about(read)
                        if !read.devices.isEmpty {
                            overview(read.summary)
                            devices(read)
                            processes(read)
                        }
                    }
                }
            }
        }
    }

    /// 「共 8 个设备 · 已运行 32 天」.
    private static func summary(_ read: GpuReading) -> String {
        [
            String(localized: "共 \(read.devices.count) 个设备"),
            read.uptimeSeconds.map {
                String(localized: "已运行 \(StatusFormat.uptime(TimeInterval($0)))")
            },
        ].compactMap(\.self).joined(separator: " · ")
    }

    private static let words: ToolWords = {
        let without = ToolWords.Said(
            title: String(localized: "没有找到 nvidia-smi 或 npu-smi"),
            text: String(localized: "目前支持 NVIDIA GPU 和华为昇腾 NPU。"))
        return ToolWords(
            away: String(localized: "连接后这里显示主机的 GPU 和 NPU。"), missing: without
        ) { _ in without }
    }()

    /// The model and the driver, that the readings stopped, and what a tool
    /// said instead of answering.
    @ViewBuilder
    private func about(_ read: GpuReading) -> some View {
        let driver =
            read.drivers.isEmpty
            ? nil : String(localized: "驱动 \(read.drivers.joined(separator: ", "))")
        let what = [read.model, driver].compactMap(\.self)
        if !what.isEmpty || gpu.paused || !read.errors.isEmpty {
            VStack(alignment: .leading, spacing: Space.x8) {
                if !what.isEmpty {
                    Text(verbatim: what.joined(separator: " · "))
                        .type(.note, Palette.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if gpu.paused {
                    Notice(String(localized: "已停止自动读取，点刷新按钮重试。"), .warn)
                }
                ForEach(Array(read.errors.enumerated()), id: \.offset) { _, error in
                    Notice(Describe.gpuError(error), .bad)
                }
            }
            .padding(.horizontal, Space.x4)
        }
    }

    /// The four figures over every device, two by two.
    private func overview(_ summary: GpuSummary) -> some View {
        CardColumn {
            FigureGrid(
                Figure(String(localized: "平均利用率"), GpuFormat.share(summary.utilization)),
                Figure(
                    String(localized: "显存"), GpuFormat.memory(summary.memoryUsed, summary.memoryTotal)),
                Figure(
                    String(localized: "最高温度"), GpuFormat.temperature(summary.temperature),
                    alert: summary.heat != .normal),
                Figure(String(localized: "总功耗"), GpuFormat.power(summary.power))
            )
            .padding(Space.x16)
        }
    }

    @ViewBuilder
    private func devices(_ read: GpuReading) -> some View {
        // With one device there is nothing to do all at once.
        if read.devices.count > 1 {
            HStack(spacing: 0) {
                Text(verbatim: "\(String(localized: "设备")) \(read.devices.count)")
                    .type(.section, Palette.textMuted)
                    .accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ActionButton(
                    gpu.everyUnfolded ? String(localized: "全部收起") : String(localized: "全部展开"),
                    kind: .plain
                ) {
                    withAnimation { gpu.toggleAll() }
                }
            }
            .padding(.leading, Space.x4)
            .padding(.bottom, -Space.x12)
        }
        ForEach(read.devices, id: \.key) { device in
            // One model for all of them is said above already.
            DeviceCard(device: device, named: read.model == nil, open: gpu.isUnfolded(device)) {
                withAnimation { gpu.toggle(device) }
            }
        }
    }

    private func processes(_ read: GpuReading) -> some View {
        CardSection("\(String(localized: "计算进程")) \(read.processes.count)") {
            CardColumn {
                if read.processes.isEmpty {
                    Text("没有计算进程")
                        .type(.body, Palette.textMuted)
                        .padding(.horizontal, Space.x16)
                        .frame(maxWidth: .infinity, minHeight: Dimens.rowSetting, alignment: .leading)
                }
                // By where they are: one process may compute on several
                // devices, or on two slices of one.
                ForEach(Array(read.processes.enumerated()), id: \.offset) { index, process in
                    if index > 0 { CardLine() }
                    PressRow {
                        steps.append(process)
                    } content: {
                        VStack(alignment: .leading, spacing: Space.x2) {
                            Text(verbatim: process.title)
                                .type(.dataLg)
                            Text(
                                verbatim:
                                    "\(process.device ?? "—") · PID \(process.pid) · \(process.user ?? "—")"
                            )
                            .type(.data, Palette.textMuted)
                        }
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: GpuFormat.amount(process.memory))
                            .type(.dataLg)
                            .fixedSize()
                    }
                }
            }
        }
        .padding(.top, Space.x4)
    }
}

/// A device: its heat and power, how busy it is and its memory; a tap
/// unfolds what it is.
private struct DeviceCard: View {
    let device: GpuDevice
    let named: Bool
    let open: Bool
    let toggle: () -> Void

    var body: some View {
        CardColumn {
            Button(action: toggle) {
                VStack(alignment: .leading, spacing: Space.x12) {
                    heading
                    if device.healthLevel != .normal {
                        Notice(
                            Describe.gpuHealth(device.health),
                            device.healthLevel == .critical ? .bad : .warn)
                    }
                    // Busy or full is how training and serving run, so
                    // neither is coloured as a worry.
                    Grid(
                        alignment: .leading, horizontalSpacing: Space.x12, verticalSpacing: Space.x4
                    ) {
                        bar(
                            String(localized: "利用率"), device.utilization,
                            GpuFormat.share(device.utilization))
                        bar(
                            String(localized: "显存"), device.memoryPercent,
                            GpuFormat.memory(device.memoryUsed, device.memoryTotal))
                    }
                }
                .padding(Space.x16)
                .accessibilityElement(children: .combine)
                .accessibilityValue(open ? Text("已展开") : Text("已折叠"))
            }
            .buttonStyle(PressStyle(radius: 0))
            if open {
                ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                    CardLine()
                    FactRow(fact.0, fact.1, mono: true, copies: true, long: true)
                }
            }
        }
    }

    private var facts: [(String, String)] {
        [
            (String(localized: "型号"), device.name),
            ("UUID", device.uuid),
            (String(localized: "总线 ID"), device.busId),
            (String(localized: "性能状态"), device.pstate),
            (String(localized: "功耗"), GpuFormat.power(device.power, limit: device.powerLimit)),
            (String(localized: "风扇"), device.fan.map(GpuFormat.share)),
            (
                String(localized: "健康状态"),
                device.showsHealth ? Describe.gpuHealth(device.health) : nil
            ),
        ].compactMap { label, value in value.map { (label, $0) } }
    }

    private var heading: some View {
        HStack(spacing: Space.x12) {
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(verbatim: device.label)
                    .type(.itemStrong)
                if named {
                    Text(verbatim: device.name)
                        .type(.note, Palette.textMuted)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if device.heat != .normal {
                LucideIcon(
                    .triangleAlert, size: 14, color: Palette.warn, weight: Lucide.Weight.strong)
            }
            VStack(alignment: .trailing, spacing: 0) {
                Text(verbatim: GpuFormat.temperature(device.temperature))
                    .type(.data)
                Text(verbatim: GpuFormat.power(device.power))
                    .type(.data, Palette.textMuted)
            }
            .fixedSize()
            FoldMark(open: open)
        }
        .lineLimit(1)
    }

    private func bar(_ title: String, _ percent: Float?, _ text: String) -> some View {
        GridRow {
            Text(verbatim: title)
                .type(.note, Palette.textMuted)
            ThinMeter(percent: percent.map(Double.init), fill: Palette.ok)
            Text(verbatim: text)
                .type(.data)
                .fixedSize()
                .gridColumnAlignment(.trailing)
        }
        .lineLimit(1)
    }
}

/// A process with its whole command line, and ending it.
private struct GpuProcessPage: View {
    let gpu: GpuModel
    let process: GpuProcess
    @Binding var steps: [GpuProcess]
    @Binding var asked: Asked?

    var body: some View {
        ToolPage(
            title: process.program, subtitle: "PID \(process.pid) · \(process.user ?? "—")",
            mono: true, lead: .back($steps)
        ) {
            CopyAction(String(localized: "复制命令"), process.title)
        } content: {
            ToolCards {
                EndProcessButtons(
                    pid: process.pid, name: process.program, user: process.user, asked: $asked
                ) { force in
                    gpu.end(process, force: force) { steps.removeAll() }
                }
                CardSection(String(localized: "完整命令")) {
                    PrintedCard(text: process.title)
                }
                FactCard([
                    .init(
                        String(localized: "gpu.device", defaultValue: "设备"), process.device,
                        mono: true),
                    .init(String(localized: "显存"), GpuFormat.amount(process.memory), mono: true),
                ])
            }
        }
    }
}
