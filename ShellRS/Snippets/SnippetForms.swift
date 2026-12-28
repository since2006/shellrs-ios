import Observation
import ShellRSCore
import SwiftUI

/// The snippet form, the desktop's fields: a name, the command, its
/// category, and whether a tap runs it.
@Observable
final class SnippetForm: OpenForm {
    enum Subject {
        /// In the category given, or at the top.
        case new(category: UInt64?)
        case edit(Snippet)
    }

    enum Field: CaseIterable {
        case name
        case command
    }

    /// The one edited; `nil` for a new one.
    let snippet: Snippet?
    private let snippets: SnippetsModel
    var name = ""
    var command = ""
    var category: UInt64?
    var runOnClick = false
    @ObservationIgnored private var opened: SnippetDraft?
    @ObservationIgnored private(set) lazy var checks = FormChecks(
        Field.allCases,
        blank: { [unowned self] in trimmed($0 == .name ? name : command).isEmpty },
        problem: { [unowned self] field in
            switch field {
            case .name: trimmed(name).isEmpty ? Describe.store(StoreError.SnippetName) : nil
            case .command: trimmed(command).isEmpty ? Describe.store(StoreError.SnippetCommand) : nil
            }
        })

    init(_ snippets: SnippetsModel, _ subject: Subject) {
        self.snippets = snippets
        switch subject {
        case .new(let category):
            snippet = nil
            self.category = category
        case .edit(let snippet):
            self.snippet = snippet
            name = snippet.name
            command = snippet.command
            category = snippet.category
            runOnClick = snippet.runOnClick
        }
        super.init()
        opened = draft
    }

    private var draft: SnippetDraft {
        SnippetDraft(name: name, command: command, category: category, runOnClick: runOnClick)
    }

    override var changed: Bool { draft != opened }

    func save(_ done: () -> Void) {
        guard checks.pass() else { return }
        do {
            try snippets.save(snippet?.id, draft)
            done()
        } catch {
            trouble = Trouble(title: String(localized: "无法保存"), reason: Describe.store(error))
        }
    }
}

/// The category form: a new category, or a category's name and place.
@Observable
final class CategoryForm: OpenForm {
    enum Subject {
        /// In the category given, or at the top.
        case new(parent: UInt64?)
        case edit(SnippetCategory)
    }

    enum Field: CaseIterable {
        case name
    }

    /// The one edited; `nil` for a new one.
    let category: SnippetCategory?
    private let snippets: SnippetsModel
    var name = ""
    var parent: UInt64?
    @ObservationIgnored private var opened: SnippetCategoryDraft?
    @ObservationIgnored private(set) lazy var checks = FormChecks(
        Field.allCases, blank: { [unowned self] _ in trimmed(name).isEmpty },
        problem: { [unowned self] _ in
            trimmed(name).isEmpty ? Describe.store(StoreError.SnippetCategoryName) : nil
        })

    init(_ snippets: SnippetsModel, _ subject: Subject) {
        self.snippets = snippets
        switch subject {
        case .new(let parent):
            category = nil
            self.parent = parent
        case .edit(let category):
            self.category = category
            name = category.name
            parent = category.parent
        }
        super.init()
        opened = draft
    }

    private var draft: SnippetCategoryDraft { SnippetCategoryDraft(name: name, parent: parent) }

    override var changed: Bool { draft != opened }

    func save(_ done: () -> Void) {
        guard checks.pass() else { return }
        do {
            try snippets.saveCategory(category?.id, draft)
            done()
        } catch {
            trouble = Trouble(title: String(localized: "无法保存"), reason: Describe.store(error))
        }
    }
}

/// The page of either, in 命令片段.
struct SnippetPage: View {
    let snippets: SnippetsModel
    let slot: FormSlot
    let form: OpenForm

    var body: some View {
        switch form {
        case let form as SnippetForm:
            SnippetEditor(snippets: snippets, slot: slot, form: form)
        case let form as CategoryForm:
            CategoryEditor(snippets: snippets, slot: slot, form: form)
        default:
            EmptyView()
        }
    }
}

private struct SnippetEditor: View {
    let snippets: SnippetsModel
    let slot: FormSlot
    @Bindable var form: SnippetForm

    var body: some View {
        FormPage(
            slot, form, .tool,
            form.snippet == nil ? String(localized: "新建命令片段") : String(localized: "编辑命令片段"),
            save: { form.save { slot.close(form) } }
        ) {
            FormSection {
                FormField(
                    label: String(localized: "名称"), text: $form.name,
                    placeholder: String(localized: "例如 查看容器"), check: form.checks.on(.name))
                CategoryField(
                    label: String(localized: "分类"), none: String(localized: "（无分类）"),
                    options: snippets.categoryOptions(), chosen: $form.category)
                FormField(
                    label: String(localized: "命令"), text: $form.command, kind: .plain,
                    placeholder: String(localized: "例如 docker ps -a"), mono: true, lines: 4,
                    check: form.checks.on(.command), note: String(localized: "可以有多行。"))
            }
            FormSection(note: String(localized: "启用后将自动执行命令，否则只将内容填入终端")) {
                CardColumn {
                    SwitchRow(String(localized: "点击时自动执行"), on: $form.runOnClick)
                }
            }
        }
    }
}

private struct CategoryEditor: View {
    let snippets: SnippetsModel
    let slot: FormSlot
    @Bindable var form: CategoryForm

    var body: some View {
        let save = { form.save { slot.close(form) } }
        FormPage(
            slot, form, .tool,
            form.category == nil ? String(localized: "新建分类") : String(localized: "重命名分类"),
            save: save
        ) {
            FormSection {
                FormField(
                    label: String(localized: "名称"), text: $form.name,
                    placeholder: String(localized: "例如 Docker"), check: form.checks.on(.name),
                    done: save)
                CategoryField(
                    label: String(localized: "上级分类"), none: String(localized: "（顶层）"),
                    options: snippets.categoryOptions(excluding: form.category?.id),
                    chosen: $form.parent)
            }
        }
    }
}

/// The category something goes in, `none` of them the first choice.
private struct CategoryField: View {
    let label: String
    let none: String
    let options: [SnippetsModel.CategoryOption]
    @Binding var chosen: UInt64?

    var body: some View {
        SelectField(
            label: label, values: [nil] + options.map { Optional($0.id) }, chosen: chosen
        ) { id in
            options.first { $0.id == id }?.path ?? none
        } choose: {
            chosen = $0
        }
    }
}
