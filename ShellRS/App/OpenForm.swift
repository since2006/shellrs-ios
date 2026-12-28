import Observation
import SwiftUI
import UIKit

/// A form as it stands: what its fields hold, and what it is doing. The model
/// keeps it, so that it is as it was once another page has shown or the
/// window has changed.
@MainActor
@Observable
class OpenForm {
    /// What went wrong, said until the user has seen it.
    struct Trouble {
        let title: String
        let reason: String
    }

    /// Whether something typed is lost when it goes.
    var changed: Bool { false }
    /// The step before it, which its way back goes to.
    var before: OpenForm? { nil }
    /// What it began is under way: it takes nothing else until that ends.
    var busy = false
    var trouble: Trouble?
    /// What follows once the user agrees to lose what they typed; `nil` while
    /// they are not asked.
    fileprivate(set) var leaving: (() -> Void)?

    /// It goes, and what it began or made for itself with it.
    func end() {}

    /// Runs `work` while the form is `busy`; what it throws is said, `words`
    /// putting it.
    func attempt(
        _ title: String, _ words: @escaping (Error) -> String, _ work: @escaping () async throws -> Void
    ) {
        busy = true
        Task {
            defer { busy = false }
            do {
                try await work()
            } catch {
                trouble = Trouble(title: title, reason: words(error))
            }
        }
    }

    /// It, and the steps before it, the last first.
    fileprivate var steps: [OpenForm] {
        Array(sequence(first: self, next: \.before))
    }
}

/// The form open over a page, or in its details: one at a time.
@MainActor
@Observable
final class FormSlot {
    private(set) var form: OpenForm?

    /// Shows `next` in place of the one open, once that is left.
    func open(_ next: OpenForm) {
        leave { self.form = next }
    }

    /// The next step of the form open, which has that as its `before`.
    func step(_ next: OpenForm) {
        form = next
    }

    /// From a step to the one before it; from the first, leaves.
    func back() {
        guard let form else { return }
        if let before = form.before {
            if !form.busy {
                form.end()
                self.form = before
            }
        } else {
            leave()
        }
    }

    /// Leaves the form open, if one is, and then does `then`; asks first
    /// where something typed would be lost. One at work stays.
    func leave(_ then: @escaping () -> Void = {}) {
        guard let form else { return then() }
        guard !form.busy else { return }
        let go = {
            self.close()
            then()
        }
        if form.steps.contains(where: \.changed) {
            form.leaving = go
        } else {
            go()
        }
    }

    /// It is done with, saved or given up.
    func close() {
        form?.steps.forEach { $0.end() }
        form = nil
    }

    /// `only` is done with, if it is the one open still.
    func close(_ only: OpenForm) {
        if form === only {
            close()
        }
    }

    /// Whether a swipe may take the form away as it is: nothing is lost, and
    /// there is no step before it.
    var goesWithASwipe: Bool {
        guard let form else { return true }
        return !form.busy && form.before == nil && !form.changed
    }

    /// What the form asks or says, over the page it is on.
    var question: Question? {
        guard let form else { return nil }
        if let leaving = form.leaving {
            let stay = { form.leaving = nil }
            return Question(
                title: String(localized: "放弃修改？"), text: String(localized: "没保存的内容会丢失。"),
                answers: [
                    Question.Answer(String(localized: "放弃"), .danger) {
                        stay()
                        leaving()
                    }
                ],
                cancelText: String(localized: "继续编辑"), cancel: stay)
        }
        return form.trouble.map { trouble in
            .problem(trouble.title, trouble.reason) { form.trouble = nil }
        }
    }
}

/// What is wrong with a form's fields, each said once it has been left with
/// something in it or the form is to be saved, and gone as soon as it is
/// right.
@MainActor
@Observable
final class FormChecks<Field: Hashable> {
    @ObservationIgnored private let fields: [Field]
    @ObservationIgnored private let blank: (Field) -> Bool
    @ObservationIgnored private let problem: (Field) -> String?
    private var said: Set<Field> = []
    /// The first that is wrong, for its field to come into sight.
    private(set) var wanted: Field?

    init(
        _ fields: [Field], blank: @escaping (Field) -> Bool, problem: @escaping (Field) -> String?
    ) {
        self.fields = fields
        self.blank = blank
        self.problem = problem
    }

    func of(_ field: Field) -> String? {
        said.contains(field) ? problem(field) : nil
    }

    /// The user goes on from `field`. One left empty may be come back to: it
    /// is said when saving.
    func left(_ field: Field) {
        if !blank(field) {
            said.insert(field)
        }
    }

    /// Whether nothing is wrong, all that is being said from now on.
    func pass() -> Bool {
        said = Set(fields)
        wanted = fields.first { problem($0) != nil }
        return wanted == nil
    }

    func came(_ field: Field) {
        if wanted == field {
            wanted = nil
        }
    }

    /// `field` as its `FormField` hears of it.
    func on(_ field: Field) -> FieldCheck {
        FieldCheck(
            error: of(field), wanted: wanted == field, left: { self.left(field) },
            came: { self.came(field) })
    }
}

extension View {
    /// Comes into sight when `check` wants it: what is chosen, not typed.
    func wanted(by check: FieldCheck) -> some View {
        modifier(Wanted(check: check))
    }
}

private struct Wanted: ViewModifier {
    let check: FieldCheck
    @Environment(\.sight) private var sight
    @Namespace private var spot

    func body(content: Content) -> some View {
        content
            .id(spot)
            .onChange(of: check.wanted, initial: true) { _, wanted in
                if wanted {
                    check.came()
                    withAnimation { sight?.bring(spot) }
                }
            }
    }
}

/// How wide a detail gets with its margins, in a window with more room than
/// reads well.
let detailWidth: CGFloat = 760

/// Where a form shows.
enum FormPlace {
    /// The whole of a narrow window.
    case page
    /// Beside a wide window's list, in the place of the details.
    case pane
    /// In a terminal's tool.
    case tool
}

/// The page of the `form` open in `slot`: its `title`, the way back, and what
/// saves it, `save`, at the top; what is in it under that. One whose own
/// button does it, at its foot, has no `save`. The way back asks before
/// something typed is lost.
struct FormPage<Content: View>: View {
    let slot: FormSlot
    let form: OpenForm
    let place: FormPlace
    let title: String
    let save: (() -> Void)?
    @ViewBuilder let content: Content
    @Environment(AppModel.self) private var model
    @State private var scrolled = false

    init(
        _ slot: FormSlot, _ form: OpenForm, _ place: FormPlace, _ title: String,
        save: (() -> Void)? = nil, @ViewBuilder content: () -> Content
    ) {
        self.slot = slot
        self.form = form
        self.place = place
        self.title = title
        self.save = save
        self.content = content()
    }

    var body: some View {
        let question = slot.form === form ? slot.question : nil
        VStack(spacing: 0) {
            header
            ScrollEdge(shown: scrolled)
            ScrollViewReader { reader in
                ScrollView {
                    VStack(alignment: .leading, spacing: Space.x24) { content }
                        .padding(.horizontal, place == .pane ? Space.x32 : Space.x16)
                        .padding(.top, Space.x8)
                        .padding(.bottom, Space.x32)
                        .frame(maxWidth: detailWidth)
                        .frame(maxWidth: .infinity)
                }
                .scrollDismissesKeyboard(.interactively)
                .onLeavingTop { scrolled = $0 }
                .environment(\.sight, Sight { reader.scrollTo($0) })
            }
        }
        .background(place == .tool ? Palette.chrome : Palette.bg)
        .background {
            // Esc, unless something is asked, or it is the terminal's.
            if place != .tool, question == nil, !model.terminalShown {
                Button("") { slot.back() }
                    .keyboardShortcut(.cancelAction)
                    .opacity(0)
                    .accessibilityHidden(true)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { slot.back() }
        .onChange(of: question != nil) { _, asked in
            if asked { endTyping() }
        }
        .asks(place == .page ? question : nil)
        .raises(place == .page ? nil : question)
    }

    @ViewBuilder private var header: some View {
        let back = IconAction(.arrowLeft, String(localized: "返回")) { slot.back() }
        switch place {
        case .tool:
            ToolBar(title: title, lead: back) { saveAction }
        case .pane where save != nil && form.before == nil:
            paneHeader
        case .page, .pane:
            PageHeader(title, level: .under, lead: back) { saveAction }
        }
    }

    /// 保存 in the first line of a page.
    @ViewBuilder private var saveAction: some View {
        if save != nil {
            ActionButton(String(localized: "保存"), kind: .plain, busy: form.busy) { commit() }
        }
    }

    /// 取消 and 保存 at the end of the title, over a detail's.
    private var paneHeader: some View {
        HStack(spacing: Space.x8) {
            Text(title)
                .type(.paneTitle)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            ActionButton(String(localized: "取消"), kind: .secondary) { slot.back() }
                .disabled(form.busy)
            ActionButton(String(localized: "保存"), busy: form.busy) { commit() }
        }
        .padding(.horizontal, Space.x32)
        .padding(.top, Space.x12)
        .padding(.bottom, Space.x8)
        .frame(maxWidth: detailWidth)
        .frame(maxWidth: .infinity)
    }

    private func commit() {
        // What is being typed is left, and with it the keyboard.
        endTyping()
        save?()
    }
}

/// Puts the keyboard away, and leaves the field it was for.
@MainActor
func endTyping() {
    UIApplication.shared.sendAction(
        #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
}

/// What a form without 保存 at its top is for, at its foot: the next step, or
/// what it does.
struct FormAction: View {
    let text: String
    let form: OpenForm
    let action: () -> Void

    init(_ text: String, _ form: OpenForm, action: @escaping () -> Void) {
        self.text = text
        self.form = form
        self.action = action
    }

    var body: some View {
        ActionButton(text, wide: true, busy: form.busy) {
            endTyping()
            action()
        }
    }
}

/// What a narrow window shows over a page: in its stack, for the system's
/// swipe back.
enum PageStep: Hashable {
    /// The form open in the page's slot.
    case form
    case settings(SettingsRoute)
}

extension FormSlot {
    /// What is over a narrow window's page that has only its form over it.
    var path: Binding<[PageStep]> {
        Binding(
            get: { self.form == nil ? [] : [.form] },
            set: { if $0.isEmpty { self.close() } })
    }
}

/// A narrow window's page, `root`, and what is open over it. A swipe from the
/// screen's edge goes back, unless that would lose something typed: then it
/// asks.
struct PageStack<Root: View, Page: View>: View {
    @Binding var path: [PageStep]
    let slot: FormSlot
    @ViewBuilder let root: Root
    @ViewBuilder let page: (PageStep) -> Page

    var body: some View {
        NavigationStack(path: $path) {
            root
                .tabBar()
                .swipesBack(slot)
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: PageStep.self) { step in
                    page(step)
                        .background(Palette.bg)
                        .toolbar(.hidden, for: .navigationBar)
                }
        }
    }
}

/// The form open in `slot`, as `page` draws it. It is still there while it
/// slides away.
struct OpenPage<Page: View>: View {
    let slot: FormSlot
    @ViewBuilder let page: (OpenForm) -> Page
    @State private var last: OpenForm?

    var body: some View {
        ZStack {
            if let form = slot.form ?? last {
                page(form).id(ObjectIdentifier(form))
            }
        }
        .onChange(of: slot.form.map { ObjectIdentifier($0) }, initial: true) {
            if let form = slot.form {
                last = form
            }
        }
    }
}

/// A wide window's page that is a list and what is chosen in it: side by side
/// where there is the room, the list `beside` wide; else the `detail`, while
/// there is one, in the list's place.
struct ListAndDetail<Side: View, Detail: View>: View {
    let beside: Double?
    let list: Side
    let detail: Detail?

    init(
        beside: Double?, @ViewBuilder list: () -> Side, @ViewBuilder detail: () -> Detail?
    ) {
        self.beside = beside
        self.list = list()
        self.detail = detail()
    }

    var body: some View {
        // Under the details that take its place it stays as it was.
        let covered = beside == nil && detail != nil
        HStack(spacing: 0) {
            list
                .frame(maxWidth: detail != nil ? beside.map { CGFloat($0) } ?? .infinity : .infinity)
                .opacity(covered ? 0 : 1)
                .allowsHitTesting(!covered)
                .accessibilityHidden(covered)
            if beside != nil, let detail {
                Palette.line
                    .frame(width: AppLayout.divider)
                    .ignoresSafeArea()
                detail
            }
        }
        .overlay {
            if covered {
                detail
            }
        }
        .background(Palette.bg)
    }
}

/// A page of what is chosen in a list, over `content`: its `title`, a line
/// about it, `note`, and what can be done with it. On a wide window it is
/// beside the list, or in its place with `back` to it; on a narrow one a page
/// over it.
struct DetailPage<Actions: View, Content: View>: View {
    let title: String
    let note: String?
    let back: (() -> Void)?
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content
    @Environment(\.wideWindow) private var wide
    @State private var scrolled = false

    init(
        _ title: String, note: String? = nil, back: (() -> Void)?,
        @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.note = note
        self.back = back
        self.content = content()
        self.actions = actions()
    }

    var body: some View {
        DetailFrame(title: title, back: back, scrolled: scrolled) {
            actions
        } content: {
            ScrollView {
                VStack(alignment: .leading, spacing: Space.x20) {
                    if wide {
                        HStack(spacing: Space.x8) {
                            DetailTitle(title: title, note: note)
                            actions
                        }
                    }
                    content
                }
                .padding(.horizontal, wide ? Space.x32 : Space.x16)
                .padding(.top, wide && back == nil ? Space.x12 : Space.x4)
                .padding(.bottom, Space.x32)
                .frame(maxWidth: detailWidth)
                .frame(maxWidth: .infinity)
            }
            .onLeavingTop { scrolled = $0 }
        }
    }
}

extension DetailPage where Actions == EmptyView {
    init(
        _ title: String, note: String? = nil, back: (() -> Void)?,
        @ViewBuilder content: () -> Content
    ) {
        self.init(title, note: note, back: back, content: content) {}
    }
}

/// A `DetailPage` whose rows are a list's: swiped aside, or dragged. Each of
/// its `rows` has the page's margins.
struct DetailList<Rows: View>: View {
    let title: String
    let note: String?
    let back: (() -> Void)?
    @ViewBuilder let rows: Rows
    @Environment(\.wideWindow) private var wide
    @State private var scrolled = false
    @State private var width: CGFloat = 0

    init(
        _ title: String, note: String? = nil, back: (() -> Void)?, @ViewBuilder rows: () -> Rows
    ) {
        self.title = title
        self.note = note
        self.back = back
        self.rows = rows()
    }

    var body: some View {
        let sides = (wide ? Space.x32 : Space.x16) + max(0, (width - detailWidth) / 2)
        DetailFrame(title: title, back: back, scrolled: scrolled) {
        } content: {
            List {
                Group {
                    VStack(alignment: .leading, spacing: 0) {
                        if wide {
                            DetailTitle(title: title, note: note)
                                .padding(.top, back == nil ? Space.x12 : Space.x4)
                                .padding(.bottom, Space.x20)
                        } else {
                            Color.clear.frame(height: Space.x4)
                            if let note {
                                Hint(note).padding(.bottom, Space.x16)
                            }
                        }
                    }
                    rows
                    Color.clear.frame(height: Space.x12)
                }
                .listRowInsets(EdgeInsets(top: 0, leading: sides, bottom: 0, trailing: sides))
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.bg)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .onLeavingTop { scrolled = $0 }
        }
        .onGeometryChange(for: CGFloat.self) {
            $0.size.width
        } action: {
            width = $0
        }
    }
}

/// What is around a page's content: its title over it on a narrow window, the
/// way back where there is one, and the line under both once it is
/// `scrolled`.
private struct DetailFrame<Actions: View, Content: View>: View {
    let title: String
    let back: (() -> Void)?
    let scrolled: Bool
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content
    @Environment(\.wideWindow) private var wide

    var body: some View {
        let lead = back.map { IconAction(.arrowLeft, String(localized: "返回"), action: $0) }
        VStack(spacing: 0) {
            if !wide {
                PageHeader(title, level: .under, lead: lead) { actions }
            } else if lead != nil {
                PageHeader("", level: .under, lead: lead)
            }
            ScrollEdge(shown: scrolled)
            content
        }
        .background(Palette.bg)
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape) { back?() }
    }
}

/// The name of what a wide window's detail is of, over the rest of it.
private struct DetailTitle: View {
    let title: String
    let note: String?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x2) {
            Text(title)
                .type(.paneTitle)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
            if let note {
                Hint(note)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .frame(minHeight: Dimens.touch)
    }
}

extension View {
    /// Asks `question` over the whole window, from a page of a tab: a narrow
    /// window's stack does not hand on what is in it.
    func prompts(_ question: Question?) -> some View {
        modifier(Prompts(question: question))
    }
}

private struct Prompts: ViewModifier {
    let question: Question?
    @Environment(\.wideWindow) private var wide

    func body(content: Content) -> some View {
        content
            .asks(wide ? nil : question)
            .raises(wide ? question : nil)
    }
}
