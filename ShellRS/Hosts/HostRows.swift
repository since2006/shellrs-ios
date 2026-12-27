import ShellRSCore
import SwiftUI

/// What the rows ask the page to do.
struct HostActions {
    /// A tap on the row: connects, or on a wide window shows what the host
    /// is.
    var open: (Host) -> Void
    var connect: (Host) -> Void
    var edit: (Host) -> Void
    var duplicate: (Host) -> Void
    /// Asks first.
    var delete: (TreeNode) -> Void
    /// A new host, in the group given.
    var newHost: (UInt64?) -> Void
    /// A new group, in the group given.
    var newGroup: (UInt64?) -> Void
    var editGroup: (HostGroup) -> Void

    /// What a host held offers.
    func menu(_ host: Host) -> [MenuItem] {
        [
            MenuItem(String(localized: "连接"), .squareTerminal) { connect(host) },
            MenuItem(String(localized: "编辑主机…"), .pencil) { edit(host) },
            MenuItem(String(localized: "创建副本"), .copy) { duplicate(host) },
            .rule,
            MenuItem(String(localized: "删除"), .trash, danger: true) {
                delete(.host(id: host.id))
            },
        ]
    }

    /// What a group held offers.
    func menu(_ group: HostGroup) -> [MenuItem] {
        [
            MenuItem(String(localized: "新建主机…"), .server) { newHost(group.id) },
            MenuItem(String(localized: "新建子分组…"), .folderPlus) { newGroup(group.id) },
            MenuItem(String(localized: "重命名分组…"), .pencil) { editGroup(group) },
            .rule,
            MenuItem(String(localized: "删除分组"), .trash, danger: true) {
                delete(.group(id: group.id))
            },
        ]
    }
}

extension View {
    /// How far in a row at `depth` is, and the lines from the groups it is
    /// in to it.
    fileprivate func inTree(_ depth: Int) -> some View {
        let steps = min(depth, TreeRow.deepest)
        let indent: CGFloat = 25
        return padding(.leading, Space.x4 + indent * CGFloat(steps))
            .padding(.trailing, Space.x8)
            .background(alignment: .leading) {
                HStack(spacing: indent - 1) {
                    ForEach(0..<steps, id: \.self) { _ in
                        Palette.line.frame(width: 1)
                    }
                }
                .padding(.leading, 24)
            }
    }

    /// Swiped to the left, a row asks to delete; to the right, it edits.
    fileprivate func swipes(delete: @escaping () -> Void, edit: @escaping () -> Void) -> some View {
        swipeActions {
            // Not `.destructive`: that takes the row away before it is asked.
            Button(action: delete) {
                Label {
                    Text("删除")
                } icon: {
                    Lucide.trash.image()
                }
            }
            .tint(Palette.dangerFill)
        }
        .swipeActions(edge: .leading) {
            Button(action: edit) {
                Label {
                    Text("编辑")
                } icon: {
                    Lucide.pencil.image()
                }
            }
            .tint(Palette.control)
        }
    }
}

/// A host in the tree: its mark, its name and where it is, and at the end
/// the terminals open on it. `connects` puts the button that connects at the
/// end, where a tap on the row does something else.
struct HostItem: View {
    let host: Host
    let depth: Int
    let actions: HostActions
    var selected = false
    var connects = false
    /// Dragged where it goes: it does nothing else.
    var still = false
    @Environment(AppModel.self) private var model

    var body: some View {
        if still {
            HostLine(host: host).inTree(depth)
        } else {
            let source = TreeNode.host(id: host.id)
            HStack(spacing: 0) {
                HoldButton(source: source) {
                    actions.menu(host)
                } action: {
                    actions.open(host)
                } content: {
                    HostLine(host: host, here: selected) {
                        OpenMark(sessions: model.sessions(on: host))
                    }
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityAction(named: "创建副本") { actions.duplicate(host) }
                if connects {
                    IconAction(
                        .squareTerminal, String(localized: "连接 \(host.title)"), size: Dimens.icon
                    ) {
                        actions.connect(host)
                    }
                }
            }
            .background(
                selected ? Palette.selected : .clear,
                in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
            )
            .inTree(depth)
            .swipes {
                actions.delete(source)
            } edit: {
                actions.edit(host)
            }
        }
    }
}

/// A host's mark, name and login, with `end` after them; `here`, it is the
/// one shown.
struct HostLine<End: View>: View {
    let host: Host
    var here = false
    @ViewBuilder let end: End

    var body: some View {
        HStack(spacing: Space.x12) {
            HostMark(host: host, size: 32)
            VStack(alignment: .leading, spacing: Space.x2) {
                HStack(spacing: Space.x6) {
                    Text(host.title)
                        .type(.item)
                        .lineLimit(1)
                    if here {
                        Cursor()
                    }
                }
                Text(host.login)
                    .type(.data, Palette.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            end
        }
        .padding(.horizontal, Space.x12)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.row)
    }
}

extension HostLine where End == EmptyView {
    init(host: Host, here: Bool = false) {
        self.init(host: host, here: here) {}
    }
}

extension Host {
    /// `user@address`, a Telnet host's saying so.
    var login: String {
        isSsh ? subtitle : "Telnet · \(subtitle)"
    }
}

/// That a host has a terminal open, and how long its server takes to
/// answer; or that the last one lost its connection.
struct OpenMark: View {
    let sessions: [TerminalSession]

    var body: some View {
        if let session = sessions.last(where: { !$0.isClosed }) {
            HStack(spacing: Space.x6) {
                LucideIcon(.terminal, size: 14, color: Palette.accent, weight: Lucide.Weight.strong)
                    .accessibilityHidden(false)
                    .accessibilityLabel("已打开的终端")
                if let latency = session.latency {
                    Text("\(String(latency)) ms")
                        .type(.data, Palette.accent)
                }
            }
            .fixedSize()
        } else if !sessions.isEmpty {
            Text("已断开连接")
                .type(.note, Palette.warn)
                .fixedSize()
        }
    }
}

/// A group in the tree: a tap folds or opens it; swiped or held as a host
/// is.
struct GroupItem: View {
    let group: HostGroup
    let name: String
    let expanded: Bool
    let count: Int
    let depth: Int
    let actions: HostActions
    var still = false
    let onExpand: (Bool) -> Void

    var body: some View {
        let source = TreeNode.group(id: group.id)
        let row = HoldButton(source: source) {
            still ? [] : actions.menu(group)
        } action: {
            onExpand(!expanded)
        } content: {
            line
        }
        .accessibilityLabel(name)
        .accessibilityValue(
            [
                String(localized: "\(count) 台主机"),
                expanded ? String(localized: "已展开") : String(localized: "已收起"),
            ].joined(separator: "，")
        )
        .accessibilityAddTraits(.isHeader)
        if still {
            row.inTree(depth)
        } else {
            row
                .inTree(depth)
                .swipes {
                    actions.delete(source)
                } edit: {
                    actions.editGroup(group)
                }
        }
    }

    private var line: some View {
        HStack(spacing: Space.x8) {
            LucideIcon(
                .chevronRight, size: 18, color: Palette.textMuted, weight: Lucide.Weight.strong
            )
            .rotationEffect(.degrees(expanded ? 90 : 0))
            Text(name)
                .type(.button)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(String(count))
                .type(.data, Palette.textMuted)
        }
        .padding(.horizontal, Space.x12)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.rowCompact)
    }
}

/// A host connected lately, over the tree: a tap connects to it again;
/// held, the menu it has in the tree.
struct RecentTile: View {
    let host: Host
    let actions: HostActions
    @Environment(\.typeScale) private var scale

    var body: some View {
        // Not its row's: one is held, not both.
        HoldButton(source: "recent \(host.id)", resting: Palette.chrome) {
            actions.menu(host)
        } action: {
            actions.connect(host)
        } content: {
            RecentCard(host: host)
                .frame(width: 148 * min(max(scale, 1), 1.6))
        }
    }
}

/// What the card of a host connected lately has in it, on a button's
/// background.
struct RecentCard: View {
    let host: Host

    var body: some View {
        HStack(spacing: Space.x12) {
            HostMark(host: host, size: 28)
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(host.title)
                    .type(.body)
                    .lineLimit(1)
                Text(host.address)
                    .type(.dataSm, Palette.textMuted)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, Space.x12)
        .padding(.vertical, Space.x6)
        .frame(minHeight: 60)
        .overlay {
            RoundedRectangle(cornerRadius: Radius.md, style: .continuous).strokeBorder(Palette.line)
        }
    }
}
