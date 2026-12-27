import ShellRSCore
import SwiftUI

/// Which column sorts a table of processes, biggest first.
enum ProcessOrder: Hashable {
    case cpu
    case memory
}

/// The figures' columns: as wide as 「157.1%」 and 「5.96 GB」, wider with
/// larger text.
private enum ProcessColumn {
    static func cpu(_ scale: CGFloat) -> CGFloat { 52 * min(max(scale, 1), 1.6) }
    static func memory(_ scale: CGFloat) -> CGFloat { 68 * min(max(scale, 1), 1.6) }
}

/// A table of processes' headings, over it: CPU and 内存 choose which sorts
/// it.
struct ProcessHeadings: View {
    @Binding var order: ProcessOrder
    @Environment(\.typeScale) private var scale

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: Space.x12) {
                Text("名称")
                    .type(.note, Palette.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                sort(.cpu, "CPU", width: ProcessColumn.cpu(scale))
                sort(.memory, String(localized: "内存"), width: ProcessColumn.memory(scale))
            }
            .padding(.horizontal, Space.x20)
            Palette.line
                .frame(height: 1)
                .padding(.horizontal, Space.x8)
        }
    }

    /// A heading that sorts by its column: the one sorting has the arrow.
    private func sort(_ column: ProcessOrder, _ title: String, width: CGFloat) -> some View {
        let active = order == column
        return Button {
            order = column
        } label: {
            HStack(spacing: 3) {
                if active {
                    LucideIcon(.arrowDown, size: 13, color: Palette.accent, weight: 2.5)
                }
                Text(title).type(.note, active ? Palette.text : Palette.textMuted)
            }
            .lineLimit(1)
            .fixedSize()
            .frame(width: width, alignment: .trailing)
            .frame(minHeight: Dimens.touch)
        }
        .buttonStyle(PressStyle(radius: Radius.sm))
        .accessibilityAddTraits(active ? .isSelected : [])
        .accessibilityHint(Text("按此列从大到小排列"))
    }
}

/// A process in the table: its name and who runs it, then what it takes,
/// the column sorting by stronger.
struct ProcessRow: View {
    let name: String
    /// 「PID 4242 · www-data · 4 线程」.
    let details: String
    let cpu: Double?
    let memory: UInt64
    let order: ProcessOrder
    @Environment(\.typeScale) private var scale

    var body: some View {
        HStack(spacing: Space.x12) {
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(verbatim: name)
                    .type(.item)
                Text(verbatim: details)
                    .type(.data, Palette.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            figure(cpu.map(StatusFormat.percent) ?? "—", sorting: order == .cpu)
                .frame(width: ProcessColumn.cpu(scale), alignment: .trailing)
            figure(StatusFormat.bytes(memory), sorting: order == .memory)
                .frame(width: ProcessColumn.memory(scale), alignment: .trailing)
        }
        .lineLimit(1)
        .padding(.horizontal, Space.x20)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.row)
        .accessibilityElement(children: .combine)
    }

    private func figure(_ value: String, sorting: Bool) -> some View {
        Text(verbatim: value)
            .type(.data, sorting ? Palette.text : Palette.textMuted)
            .minimumScaleFactor(0.8)
    }
}
