import ShellRSCore
import SwiftUI

/// A host's processes, over the 状态 list or the host's details: a table
/// whose CPU and 内存 headings choose which column sorts it, biggest first.
/// While it shows, the readings take the processes.
struct ProcessesPage: View {
    let monitor: HostMonitor
    @State private var order = ProcessOrder.cpu

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BackHeader(String(localized: "进程"))
            VStack(spacing: 0) {
                Text(verbatim: subtitle)
                    .type(.note, Palette.textMuted)
                    .lineLimit(1)
                    .padding(.horizontal, Space.x20)
                    .frame(maxWidth: .infinity, alignment: .leading)
                content
            }
            .frame(maxWidth: rowsMaximum)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .statusPage(monitor)
    }

    /// 「web-01 · 共 268 个」.
    private var subtitle: String {
        guard let count = monitor.snapshot?.processes?.count else {
            return monitor.host.title
        }
        return "\(monitor.host.title) · \(String(localized: "共 \(count) 个"))"
    }

    @ViewBuilder
    private var content: some View {
        if let processes = monitor.snapshot?.processes {
            // They come by CPU.
            let sorted =
                order == .cpu
                ? processes
                : processes.sorted { ($0.memory, $0.cpu ?? 0) > ($1.memory, $1.cpu ?? 0) }
            ProcessHeadings(order: $order)
            List {
                Group {
                    ForEach(sorted, id: \.pid) { process in
                        ProcessRow(
                            name: process.name, details: process.summary, cpu: process.cpu,
                            memory: process.memory, order: order)
                    }
                    Text("CPU 按单个核计，多线程的进程可以超过一个核；内存为常驻内存。")
                        .type(.note, Palette.textMuted)
                        .padding(.horizontal, Space.x20)
                        .padding(.vertical, Space.x12)
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.bg)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            // From its top, sorted by another.
            .id(order)
        } else if monitor.state == .live || monitor.state == .connecting {
            ProgressView()
                .tint(Palette.accent)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            EmptyPage(icon: .listFilter, title: String(localized: "读不到进程")) {
                StatusLine(monitor: monitor)
            }
        }
    }
}

extension ProcessLoad {
    /// 「PID 4242 · www-data · 4 线程」, and the state when it is one worth
    /// knowing.
    fileprivate var summary: String {
        var parts = ["PID \(pid)"]
        // None when it went before its owner could be read.
        if let user {
            parts.append(user)
        }
        if threads > 1 {
            parts.append(String(localized: "\(Int(threads)) 线程"))
        }
        switch state {
        case .uninterruptible: parts.append(String(localized: "等待磁盘"))
        case .zombie: parts.append(String(localized: "僵尸进程"))
        default: break
        }
        return parts.joined(separator: " · ")
    }
}
