import ShellRSCore
import SwiftUI
import UIKit

/// A row of a tool's list: a name over its `details`, with what leads it and
/// what ends it. A tap opens or does the usual; held, or from its 更多, it
/// has a menu of `items`.
struct ToolRow<Source: Hashable, Lead: View, Tail: View>: View {
    let source: Source
    let name: String
    var details = ""
    /// The details are a machine's: a command, an address.
    var mono = false
    /// The user is in it now.
    var here = false
    /// Something is being done to it.
    var busy = false
    /// The menu is a button's too, not only the finger's that holds the row.
    var more = true
    var items: () -> [MenuItem] = { [] }
    let action: () -> Void
    @ViewBuilder var lead: Lead
    @ViewBuilder var tail: Tail

    var body: some View {
        HStack(spacing: 0) {
            HoldButton(source: source, items: items, action: action) {
                HStack(spacing: Space.x12) {
                    lead
                    VStack(alignment: .leading, spacing: Space.x2) {
                        HStack(spacing: Space.x6) {
                            Text(verbatim: name)
                                .type(.item)
                                .truncationMode(.middle)
                            if here {
                                Cursor()
                            }
                        }
                        if !details.isEmpty {
                            Text(verbatim: details)
                                .type(mono ? .data : .note, Palette.textMuted)
                        }
                    }
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    tail
                }
                .padding(.horizontal, Space.x12)
                .padding(.vertical, Space.x6)
                .frame(minHeight: Dimens.row)
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(here ? .isSelected : [])
            }
            if busy {
                BusyMark()
            } else if more {
                IconMenu(
                    icon: .ellipsis, label: String(localized: "更多"), size: Dimens.icon, items: items())
            }
        }
    }
}

/// In place of the button that began it.
struct BusyMark: View {
    var body: some View {
        ProgressView()
            .tint(Palette.accent)
            .frame(width: Dimens.touch, height: Dimens.touch)
    }
}

/// What the rows under it are, and how many.
struct ToolHeading: View {
    let text: String

    init(_ text: String, count: Int? = nil) {
        self.text = count.map { "\(text) \($0)" } ?? text
    }

    var body: some View {
        Text(verbatim: text)
            .type(.section, Palette.textMuted)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Space.x12)
            .padding(.top, Space.x12)
            .padding(.bottom, Space.x4)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A line of a list about all of it, or for want of anything in it.
struct ToolNote: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(verbatim: text)
            .type(.note, Palette.textMuted)
            .padding(.horizontal, Space.x12)
            .padding(.vertical, Space.x8)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A search that found nothing, and the way back to everything.
struct NothingFound: View {
    @Binding var query: String

    var body: some View {
        EmptyPage(title: String(localized: "没有找到“\(query.trimmingCharacters(in: .whitespaces))”")) {
            ActionButton(String(localized: "清除搜索"), kind: .plain) { query = "" }
        }
    }
}

// MARK: Details

/// Cards of one kind under their name.
struct CardSection<Cards: View>: View {
    let title: String
    @ViewBuilder let cards: Cards

    init(_ title: String, @ViewBuilder cards: () -> Cards) {
        self.title = title
        self.cards = cards()
    }

    var body: some View {
        VStack(spacing: 0) {
            SectionTitle(title)
            cards
        }
    }
}

extension IconAction {
    /// The way back to the page this one was opened from.
    static func back<Step>(_ steps: Binding<[Step]>) -> IconAction {
        IconAction(.arrowLeft, String(localized: "返回")) { _ = steps.wrappedValue.popLast() }
    }
}

/// A card of facts, those there are, a line between each two.
struct FactCard: View {
    let facts: [Fact]

    struct Fact {
        let label: String
        let value: String?
        var mono = false

        init(_ label: String, _ value: String?, mono: Bool = false) {
            self.label = label
            self.value = value
            self.mono = mono
        }
    }

    init(_ facts: [Fact]) {
        self.facts = facts.filter { $0.value?.isEmpty == false }
    }

    var body: some View {
        CardColumn {
            // By where they are: two may be called the same.
            ForEach(Array(facts.enumerated()), id: \.offset) { index, fact in
                if index > 0 { CardLine() }
                FactRow(fact.label, fact.value ?? "", mono: fact.mono, copies: true, long: true)
            }
        }
    }
}

/// What can be done with what a page is about, side by side; one under
/// another when the text is large. An odd last one has a line of its own.
struct ActionGrid: View {
    let actions: [Item]

    struct Item: Identifiable {
        let title: String
        let icon: Lucide
        let action: () -> Void
        var id: String { title }
    }

    @Environment(\.largeText) private var large

    var body: some View {
        let columns = large ? 1 : 2
        VStack(spacing: Space.x8) {
            ForEach(Array(stride(from: 0, to: actions.count, by: columns)), id: \.self) { first in
                HStack(spacing: Space.x12) {
                    ForEach(actions[first..<min(first + columns, actions.count)]) { each in
                        ActionButton(
                            each.title, kind: .secondary, icon: each.icon, wide: true,
                            action: each.action)
                    }
                }
            }
        }
    }
}

/// What a program printed, in a card, to select from.
struct PrintedCard: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .type(.code)
            .textSelection(.enabled)
            .padding(Space.x12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .printed()
    }
}

extension View {
    /// The ground of what a program printed.
    func printed() -> some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        return background(Palette.bg)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
    }
}

/// The last lines of a log, `read` or why not; a tap opens all of it.
struct LogCard: View {
    let read: Result<String, Unread>?
    let open: () -> Void
    private static let lines = 6

    var body: some View {
        switch read {
        case nil:
            BusyMark().frame(maxWidth: .infinity)
        case .failure(let why):
            CardColumn {
                Text(verbatim: why.words)
                    .type(.note, Palette.textMuted)
                    .padding(Space.x16)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        case .success(let log):
            Button(action: open) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: log.split(separator: "\n", omittingEmptySubsequences: false)
                        .suffix(Self.lines).joined(separator: "\n"))
                        .type(.code)
                        .multilineTextAlignment(.leading)
                        .fixedSize()
                        .padding(Space.x12)
                        // Cut at the card's end, as a terminal would.
                        .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    CardLine()
                    HStack(spacing: Space.x12) {
                        Text("查看全部日志")
                            .type(.body)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        LucideIcon(
                            .chevronRight, size: 18, color: Palette.textMuted,
                            weight: Lucide.Weight.strong)
                    }
                    .padding(.horizontal, Space.x16)
                    .frame(minHeight: Dimens.rowSetting)
                    .background(Palette.chrome)
                }
            }
            .buttonStyle(PressStyle(radius: 0))
            .printed()
            .accessibilityLabel("查看全部日志")
        }
    }
}

/// A log in full, read as it opens: from its newest lines, the last.
struct LogPage: View {
    let title: String
    let subtitle: String
    let back: IconAction
    let load: () async -> Result<String, Unread>
    @State private var read: Result<String, Unread>?

    var body: some View {
        let log = try? read?.get()
        ToolPage(title: title, subtitle: subtitle, mono: true, lead: back) {
            CopyAction(String(localized: "复制日志"), log ?? "")
                .disabled(log == nil)
        } content: {
            switch read {
            case nil:
                WaitingPage(text: String(localized: "正在读取…"))
            case .failure(let why):
                EmptyPage(title: why.words) {}
            case .success(let log):
                ScrollView {
                    Text(verbatim: log)
                        .type(.code)
                        .textSelection(.enabled)
                        .padding(.horizontal, Space.x16)
                        .padding(.vertical, Space.x12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .defaultScrollAnchor(.bottom)
                .background(Palette.bg)
            }
        }
        .task { read = await load() }
    }
}

/// What is `read` in full, why it could not be, or that it is on its way.
struct ReadDetails<T, Content: View>: View {
    let read: Result<T, Unread>?
    @ViewBuilder let content: (T) -> Content

    var body: some View {
        switch read {
        case nil:
            BusyMark().frame(maxWidth: .infinity)
        case .success(let read):
            content(read)
        case .failure(let why):
            Notice(why.words, .bad)
        }
    }
}

// MARK: Asking

/// Something that takes something away, done once the user agrees.
struct Asked {
    let title: String
    let message: String
    let button: String
    /// It deletes, and not only stops for a while.
    var danger = false
    let run: () -> Void
}

extension Question {
    /// What a tool asks now: about `asked`, else to have seen what a command
    /// could not do.
    @MainActor
    static func tool(_ asked: Binding<Asked?>, _ problem: Binding<String?>) -> Question? {
        if let each = asked.wrappedValue {
            let done = { asked.wrappedValue = nil }
            return Question(
                title: each.title, text: each.message,
                answers: [
                    Answer(each.button, each.danger ? .danger : .primary) {
                        done()
                        each.run()
                    }
                ],
                // Too long for half the card.
                stacked: each.button.reduce(0) { $0 + ($1.isASCII ? 1 : 2) } > 13, cancel: done)
        }
        return problem.wrappedValue.map { words in
            .problem(String(localized: "出错了"), words) { problem.wrappedValue = nil }
        }
    }
}
