import ShellRSCore
import SwiftUI
import UIKit

/// 命令片段 of a terminal, as the desktop's right sidebar has them: the
/// categories and the snippets in them, a tap typing one into the terminal
/// (and running it, for one that runs on a tap), a hold for the rest. They
/// are every host's, so editing one here edits it everywhere sync goes.
struct SnippetsPane: View {
    let session: TerminalSession
    /// A tap left a command on the terminal's line, or took it into a session.
    let typed: () -> Void

    @Environment(AppModel.self) private var model
    @State private var searching = false
    @State private var query = ""
    /// Why the terminal would not take a command.
    @State private var refused: String?
    @State private var problem: String?
    @State private var asked: Asked?

    var body: some View {
        let forms = model.snippetForms
        ToolForms(slot: forms) {
            SnippetPage(snippets: model.snippets, slot: forms, form: $0)
        } tool: {
            pane
        }
        .toast($refused, .warn)
        .raises(.tool($asked, $problem))
    }

    private var pane: some View {
        let snippets = model.snippets
        return ToolPage(title: SideTool.snippets.title) {
            SearchButton(searching: $searching, query: $query)
            IconMenu(
                icon: .plus, label: String(localized: "新建"),
                items: [
                    MenuItem(String(localized: "新建片段"), .codeXml) { add(to: nil) },
                    MenuItem(String(localized: "新建分类"), .folderPlus) { addCategory(to: nil) },
                ])
        } content: {
            VStack(spacing: 0) {
                if searching {
                    ToolSearch(placeholder: String(localized: "搜索名称或命令"), query: $query)
                }
                if snippets.snippets.isEmpty, snippets.categories.isEmpty {
                    EmptyPage(
                        icon: .codeXml, title: String(localized: "还没有命令片段"),
                        text: String(localized: "把常用的命令存成片段，点一下就输入到当前终端。电脑版的片段开了云同步也会出现在这里。")
                    ) {
                        ActionButton(String(localized: "新建片段")) { add(to: nil) }
                    }
                } else {
                    list(snippets.rows(query))
                }
            }
        }
    }

    @ViewBuilder
    private func list(_ rows: [SnippetsModel.Row]) -> some View {
        if rows.isEmpty {
            NothingFound(query: $query)
        } else {
            ToolList {
                ForEach(rows) { row in
                    switch row {
                    case .category(let category, let depth, let count, let folded):
                        self.row(category, depth: depth, count: count, folded: folded)
                    case .snippet(let snippet, let depth):
                        self.row(snippet, depth: depth)
                    }
                }
                .listRowInsets(EdgeInsets())
            }
        }
    }

    /// A category's heading: a tap folds it, a hold for what to do with it.
    private func row(
        _ category: SnippetCategory, depth: Int, count: Int, folded: Bool
    ) -> some View {
        HoldButton(source: "category \(category.id)") {
            [
                MenuItem(String(localized: "新建片段"), .codeXml) { add(to: category.id) },
                MenuItem(String(localized: "新建子分类"), .folderPlus) { addCategory(to: category.id) },
                MenuItem(String(localized: "重命名分类"), .pencil) { edit(category) },
                .rule,
                MenuItem(String(localized: "删除分类"), .trash, danger: true) { delete(category) },
            ]
        } action: {
            withAnimation { model.snippets.toggleFolded(category.id) }
        } content: {
            FoldLine(name: category.name, count: count, open: !folded)
        }
        .accessibilityLabel(category.name)
        .accessibilityValue(folded ? Text("已折叠") : Text("已展开"))
        .accessibilityAddTraits(.isHeader)
        .inTree(depth)
        .swipeActions {
            SwipeAction("删除", .trash, Palette.dangerFill) { delete(category) }
        }
        .swipeActions(edge: .leading) {
            SwipeAction("编辑", .pencil, Palette.control) { edit(category) }
        }
    }

    /// A snippet: its name over its command on one line.
    private func row(_ snippet: Snippet, depth: Int) -> some View {
        ToolRow(
            source: "snippet \(snippet.id)", name: snippet.name,
            details: HistoryModel.oneLine(snippet.command), mono: true, more: false,
            items: { items(snippet) }
        ) {
            enter(snippet, run: snippet.runOnClick)
        } lead: {
        } tail: {
            if snippet.runOnClick {
                LucideIcon(.play, size: 16, color: Palette.accent, weight: Lucide.Weight.strong)
                    .accessibilityLabel(
                        String(localized: "snippet.runs_on_tap", defaultValue: "点击时自动执行"))
                    .accessibilityHidden(false)
            }
        }
        .inTree(depth)
        .swipeActions {
            SwipeAction("删除", .trash, Palette.dangerFill) { delete(snippet) }
        }
        .swipeActions(edge: .leading) {
            SwipeAction("编辑", .pencil, Palette.control) { edit(snippet) }
        }
    }

    private func items(_ snippet: Snippet) -> [MenuItem] {
        [
            MenuItem(String(localized: "输入到终端"), .squareTerminal) { enter(snippet, run: false) },
            MenuItem(String(localized: "执行"), .play) { enter(snippet, run: true) },
            MenuItem(String(localized: "复制命令"), .copy) {
                UIPasteboard.general.string = snippet.command
            },
            MenuItem(String(localized: "编辑"), .pencil) { edit(snippet) },
            .rule,
            MenuItem(String(localized: "删除"), .trash, danger: true) { delete(snippet) },
        ]
    }

    private func add(to category: UInt64?) {
        model.snippetForms.open(SnippetForm(model.snippets, .new(category: category)))
    }

    private func addCategory(to parent: UInt64?) {
        model.snippetForms.open(CategoryForm(model.snippets, .new(parent: parent)))
    }

    private func edit(_ snippet: Snippet) {
        model.snippetForms.open(SnippetForm(model.snippets, .edit(snippet)))
    }

    private func edit(_ category: SnippetCategory) {
        model.snippetForms.open(CategoryForm(model.snippets, .edit(category)))
    }

    private func enter(_ snippet: Snippet, run: Bool) {
        refused = session.enterCommand(snippet.command, run: run)
        if refused == nil, !run {
            typed()
        }
    }

    private func delete(_ snippet: Snippet) {
        asked = Asked(
            title: String(localized: "删除“\(snippet.name)”？"),
            message: String(localized: "删除后，同步的其他设备上也会删除。"),
            button: String(localized: "删除"), danger: true
        ) {
            attempt { try model.snippets.delete(snippet) }
        }
    }

    private func delete(_ category: SnippetCategory) {
        let count = model.snippets.snippetsIn(category)
        asked = Asked(
            title: String(localized: "删除“\(category.name)”？"),
            message: count > 0
                ? String(localized: "分类里的子分类和 \(count) 个片段会一起删除，同步的其他设备上也会删除。")
                : String(localized: "同步的其他设备上也会删除。"),
            button: String(localized: "删除"), danger: true
        ) {
            attempt { try model.snippets.deleteCategory(category) }
        }
    }

    private func attempt(_ change: () throws -> Void) {
        do {
            try change()
        } catch {
            problem = Describe.store(error)
        }
    }
}
