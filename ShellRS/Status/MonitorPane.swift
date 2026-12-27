import SwiftUI

/// 系统监控 beside a terminal or over it, as the desktop's right sidebar has
/// it: the rings of 状态's cards over the cards of its detail page, read on
/// the terminal's own connection.
struct MonitorPane: View {
    let monitor: TerminalMonitor
    let session: TerminalSession

    var body: some View {
        ToolPage(title: SideTool.monitor.title, subtitle: about) {
        } content: {
            ToolContent(
                read: monitor.snapshot, unread: monitor.unread, words: Self.words, again: nil
            ) { snapshot in
                ToolCards(spacing: Space.x12) {
                    CardColumn {
                        Rings(monitor: monitor, snapshot: snapshot, gap: nil)
                            .padding(.vertical, Space.x16)
                    }
                    ReadingCards(monitor: monitor, snapshot: snapshot, columns: false)
                }
            }
        }
        .whileConnected(session, away: monitor.notConnected, watch: monitor.watch)
    }

    /// 「Ubuntu 24.04 · 运行 87 天 5 小时」.
    private var about: String? {
        let uptime = monitor.snapshot?.uptime.map {
            String(localized: "运行 \(StatusFormat.uptime($0))")
        }
        let parts = [monitor.system?.os, uptime].compactMap(\.self)
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static let words = ToolWords(
        away: String(localized: "连接后这里显示主机的 CPU、内存、网络和磁盘。"),
        missing: .init(title: Describe.unsupportedSystem(nil))
    ) {
        .init(title: Describe.unsupportedSystem($0))
    }
}
