import SwiftUI
import UIKit

/// A tool's page: its bar, with what it is on under its name and what it
/// does; then what it shows.
struct ToolPage<Actions: View, Content: View>: View {
    let title: String
    var subtitle: String?
    /// The subtitle is a machine's: a path, a version.
    var mono = false
    /// The subtitle's colour, where it says something is not well.
    var subtitleColor = Palette.textMuted
    var lead: IconAction?
    var menu: ToolTitleMenu?
    @ViewBuilder let actions: Actions
    @ViewBuilder let content: Content

    var body: some View {
        VStack(spacing: 0) {
            ToolBar(
                title: title, subtitle: subtitle, mono: mono, subtitleColor: subtitleColor, lead: lead,
                menu: menu
            ) { actions }
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }
}

/// A tool of several pages: the `first`, and those opened from it, each on
/// the tools' ground over the one it slides across.
struct ToolStack<Step: Hashable, First: View, Page: View>: View {
    @Binding var steps: [Step]
    @ViewBuilder let first: () -> First
    @ViewBuilder let page: (Step) -> Page

    var body: some View {
        NavigationStack(path: $steps) {
            on(first())
                .swipesBack()
                .navigationDestination(for: Step.self) { on(page($0)) }
        }
    }

    private func on(_ page: some View) -> some View {
        page
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.chrome)
            .toolbar(.hidden, for: .navigationBar)
    }
}

/// What a tool's name opens, and what VoiceOver calls that.
struct ToolTitleMenu {
    let label: String
    let items: () -> [MenuItem]
}

/// The first line of a tool: its name, a line about what it is on, and what
/// it does. A page under another in it has the way back as its `lead`; with
/// a `menu`, the name opens it.
struct ToolBar<Actions: View>: View {
    let title: String
    var subtitle: String?
    /// The subtitle is a machine's: a path, a version.
    var mono = false
    var subtitleColor = Palette.textMuted
    var lead: IconAction?
    var menu: ToolTitleMenu?
    @ViewBuilder let actions: () -> Actions

    var body: some View {
        HStack(spacing: 0) {
            lead
            Group {
                if let menu {
                    TitleButton(menu: menu) { words }
                } else {
                    words
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            actions()
        }
        .padding(.leading, lead == nil ? Space.x20 : Space.x4)
        .padding(.trailing, Space.x8)
        .frame(minHeight: Dimens.header)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.x6) {
                Text(verbatim: title)
                    .type(.panelTitle)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .accessibilityAddTraits(.isHeader)
                if menu != nil {
                    LucideIcon(
                        .chevronDown, size: 18, color: Palette.textMuted,
                        weight: Lucide.Weight.strong)
                }
            }
            if let subtitle, !subtitle.isEmpty {
                Text(verbatim: subtitle)
                    .type(mono ? .dataSm : .note, subtitleColor)
                    .lineLimit(1)
                    .truncationMode(!mono ? .tail : menu == nil ? .middle : .head)
            }
        }
        .padding(.vertical, Space.x4)
    }

    private struct TitleButton<Words: View>: View {
        let menu: ToolTitleMenu
        @ViewBuilder let words: Words
        @Environment(Floating.self) private var floating
        @Environment(\.colorScheme) private var scheme
        @State private var frame = CGRect.zero

        var body: some View {
            let source = "title"
            Button {
                floating.show(menu.items(), at: .below(frame), from: source, scheme: scheme)
            } label: {
                words
                    .padding(.horizontal, Space.x8)
                    .frame(minHeight: Dimens.touch)
            }
            .buttonStyle(
                PressStyle(
                    resting: floating.shown?.source == AnyHashable(source) ? Palette.selected : .clear)
            )
            .accessibilityHint(menu.label)
            .onGeometryChange(for: CGRect.self) {
                $0.frame(in: .global)
            } action: {
                frame = $0
            }
            // The press goes a little past the words, which stay in line with
            // those of the other tools.
            .padding(.horizontal, -Space.x8)
        }
    }
}

// MARK: What a tool does

/// A tool's 刷新, turning while it reads, once that takes a moment.
struct RefreshButton: View {
    let reading: Bool
    let action: () -> Void
    @State private var late = false

    var body: some View {
        Group {
            if reading, late {
                ProgressView()
                    .tint(Palette.accent)
                    .frame(width: Dimens.touch, height: Dimens.touch)
                    .accessibilityLabel("正在读取…")
            } else {
                IconAction(.refreshCw, String(localized: "刷新"), size: Dimens.icon, action: action)
            }
        }
        .task(id: reading) {
            late = false
            if reading {
                try? await Task.sleep(for: .milliseconds(300))
                late = !Task.isCancelled
            }
        }
    }
}

/// The bar's 搜索, which shows or puts away the box under the bar; put
/// away, it searches for nothing.
struct SearchButton: View {
    @Binding var searching: Bool
    @Binding var query: String

    var body: some View {
        IconAction(
            searching ? .x : .search,
            searching ? String(localized: "关闭搜索") : String(localized: "搜索"), size: Dimens.icon
        ) {
            searching.toggle()
            if !searching { query = "" }
        }
    }
}

/// The search box under a tool's bar, typed into as it opens.
struct ToolSearch: View {
    let placeholder: String
    @Binding var query: String
    @FocusState private var focused: Bool

    var body: some View {
        SearchField(placeholder: placeholder, query: $query, focused: $focused)
            .padding(.horizontal, Space.x16)
            .padding(.top, Space.x2)
            .padding(.bottom, Space.x8)
            .onAppear { focused = true }
    }
}

// MARK: What it shows

/// What a tool says where it has nothing to show of its host.
struct ToolWords {
    struct Said {
        let title: String
        var text: String?
    }

    /// Under 终端没有连接: what shows once it is.
    let away: String
    /// The program it is about is not there.
    let missing: Said
    /// Not a host it can read: `uname -s` when it said.
    let unsupported: @MainActor (String?) -> Said
}

/// What a tool shows of its host: `content` of what it `read`, under why a
/// later reading failed; with nothing to show, why, or that it is reading.
struct ToolContent<Read, Content: View>: View {
    let read: Read?
    let unread: ToolProblem?
    let words: ToolWords
    /// Reads it again; none for what does so by itself.
    let again: (() -> Void)?
    @ViewBuilder let content: (Read) -> Content

    var body: some View {
        if let read, stillSays {
            VStack(spacing: 0) {
                if case .failed(let why) = unread {
                    Notice(String(localized: "读取失败：\(why)"), .bad)
                        .padding(.horizontal, Space.x20)
                        .padding(.bottom, Space.x12)
                }
                content(read)
            }
        } else {
            switch unread {
            case .notConnected:
                EmptyPage(
                    icon: .unplug, title: String(localized: "终端没有连接"), text: words.away
                ) {}
            case .missing:
                said(words.missing)
            case .unsupported(let system):
                said(words.unsupported(system))
            case .failed(let why):
                UnreadPage(why: why, again: again)
            case nil:
                WaitingPage(text: String(localized: "正在读取…"))
            }
        }
    }

    private func said(_ said: ToolWords.Said) -> some View {
        EmptyPage(icon: .ban, title: said.title, text: said.text) {}
    }

    /// What was read before a failed reading still says something.
    private var stillSays: Bool {
        switch unread {
        case nil, .failed: true
        case .notConnected, .missing, .unsupported: false
        }
    }
}

/// Why a page has nothing, and reading it again.
struct UnreadPage: View {
    let why: String
    let again: (() -> Void)?

    var body: some View {
        EmptyPage(icon: .circleAlert, title: String(localized: "读取失败"), text: why) {
            if let again {
                ActionButton(String(localized: "重试"), kind: .secondary, action: again)
            }
        }
    }
}

/// A tool's list, on its ground: rows without lines, a line over them while
/// they are scrolled.
struct ToolList<Rows: View>: View {
    @ViewBuilder let rows: Rows
    @State private var scrolled = false

    var body: some View {
        List {
            Group {
                rows
                Color.clear.frame(height: Space.x16)
            }
            .toolRows()
        }
        .toolList()
        .onLeavingTop { scrolled = $0 }
        .overlay(alignment: .top) { ScrollEdge(shown: scrolled) }
    }
}

extension View {
    func toolRows() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: Space.x8, bottom: 0, trailing: Space.x8))
            .listRowSeparator(.hidden)
            .listRowBackground(Palette.chrome)
    }

    func toolList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
    }
}

/// A tool's page of cards.
struct ToolCards<Cards: View>: View {
    var spacing = Space.x16
    @ViewBuilder let cards: Cards
    @State private var scrolled = false

    var body: some View {
        ScrollView {
            VStack(spacing: spacing) { cards }
                .padding(.horizontal, Space.x16)
                .padding(.top, Space.x4)
                .padding(.bottom, Space.x24)
        }
        .onLeavingTop { scrolled = $0 }
        .overlay(alignment: .top) { ScrollEdge(shown: scrolled) }
    }
}

// MARK: While it shows

extension View {
    /// Runs `watch` while the tool shows, `session` is connected and the
    /// app is in front: nothing runs on the host for a list nobody looks
    /// at. `away` when the terminal is not connected.
    func whileConnected(
        _ session: TerminalSession, away: @escaping @MainActor () -> Void,
        watch: @escaping @MainActor () async -> Void
    ) -> some View {
        modifier(WhileConnected(session: session, away: away, watch: watch))
    }
}

private struct WhileConnected: ViewModifier {
    let session: TerminalSession
    let away: @MainActor () -> Void
    let watch: @MainActor () async -> Void
    @Environment(\.scenePhase) private var phase

    private struct Turn: Equatable {
        let connected: Bool
        let front: Bool
    }

    func body(content: Content) -> some View {
        let turn = Turn(connected: session.state == .connected, front: phase != .background)
        content.task(id: turn) {
            if !turn.connected {
                away()
            } else if turn.front {
                await watch()
            }
        }
    }
}
