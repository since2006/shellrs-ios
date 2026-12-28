import ShellRSCore
import SwiftUI

/// 主机, a narrow window's tab or a wide one's page: the saved hosts as a
/// tree of groups, the latest connected in a row above it, a search over
/// both. On a phone a tap connects. A wide window has what the host is
/// beside the list, or in its place where the two do not fit: a tap shows it
/// there, and the button at a row's end connects. Swipe or hold a row for
/// the rest, 排序 to drag.
struct HostListView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.wideWindow) private var wide

    var body: some View {
        let forms = model.hostListState.forms
        Group {
            if wide {
                columns
            } else {
                PageStack(path: forms.path, slot: forms) {
                    HostColumn(shown: nil, actions: actions)
                } page: { _ in
                    OpenPage(slot: forms) { form(of: $0, .page) }
                }
            }
        }
        // ⌘N and ⌘⇧N, once the page is shown; ⌘K is the column's.
        .onChange(of: model.hostListRequest, initial: true) { _, request in
            switch request {
            case .newHost:
                model.hostListRequest = nil
                actions.newHost(nil)
            case .newGroup:
                model.hostListRequest = nil
                actions.newGroup(nil)
            case .search, nil:
                break
            }
        }
    }

    /// The list with what is chosen in it, or the form open for it.
    private var columns: some View {
        let state = model.hostListState
        let picked = state.chosen.flatMap(model.hosts.host)
        let width = model.listBesideDetail
        // Beside the list there is always one, while there are any: the one
        // connected to last. In its place only what was chosen, with the way
        // back to it.
        let shown =
            width == nil ? picked : picked ?? model.hosts.recent.first ?? model.hosts.hosts.first
        let open = state.forms.form
        // What a form is open for is the one marked, a new host none.
        let marked = open == nil ? shown : (open as? HostForm)?.host
        return ListAndDetail(beside: width) {
            HostColumn(shown: width == nil ? nil : marked?.id, actions: actions)
        } detail: {
            if let open {
                form(of: open, .pane).id(ObjectIdentifier(open))
            } else if let shown {
                HostDetail(
                    host: shown, actions: actions, back: width == nil ? { state.chosen = nil } : nil)
            }
        }
    }

    @ViewBuilder
    private func form(of form: OpenForm, _ place: FormPlace) -> some View {
        let state = model.hostListState
        switch form {
        case let form as HostForm:
            HostEditor(slot: state.forms, form: form, place: place) { state.chosen = $0 }
        case let form as GroupForm:
            GroupEditor(slot: state.forms, form: form, place: place)
        default:
            EmptyView()
        }
    }

    private var actions: HostActions {
        let state = model.hostListState
        let forms = state.forms
        let connect = { (host: Host) in
            do {
                try model.openTerminal(on: host)
            } catch {
                state.failure = Describe.store(error)
            }
        }
        return HostActions(
            open: { host in
                if wide {
                    forms.leave { state.chosen = host.id }
                } else {
                    connect(host)
                }
            },
            connect: connect,
            edit: { forms.open(HostForm(model, .edit($0))) },
            duplicate: { host in
                do {
                    let copy = try model.hosts.duplicate(host)
                    if wide {
                        forms.leave { state.chosen = copy }
                    }
                } catch {
                    state.failure = Describe.store(error)
                }
            },
            delete: { node in
                let dependents = model.hosts.dependents(of: node)
                switch node {
                case .host(let id):
                    state.deleting = model.hosts.host(id).map { .host($0, dependents) }
                case .group(let id):
                    state.deleting = model.hosts.group(id).map { .group($0, dependents) }
                }
            },
            newHost: { forms.open(HostForm(model, .new(group: $0))) },
            newGroup: { forms.open(GroupForm(model, .new(parent: $0))) },
            editGroup: { forms.open(GroupForm(model, .edit($0))) }
        )
    }
}

/// The list with its title, buttons and search.
private struct HostColumn: View {
    /// The host whose details are beside the list.
    let shown: UInt64?
    let actions: HostActions
    @Environment(AppModel.self) private var model
    @Environment(\.wideWindow) private var wide
    @FocusState private var finding: Bool
    @State private var scrolled = false

    private var state: HostListState { model.hostListState }

    /// How many of the latest connected go above the tree.
    private static let recentShown = 6
    private static let top = "top"

    var body: some View {
        @Bindable var state = model.hostListState
        let hosts = model.hosts
        let searching = !state.query.trimmingCharacters(in: .whitespaces).isEmpty
        let isEmpty = hosts.hosts.isEmpty && hosts.groups.isEmpty
        let tree = HostTree(groups: hosts.groups, hosts: hosts.hosts, query: state.query)
        // Not while searching or sorting, nor over 还没有主机.
        let showsAd = !searching && !state.sorting && !isEmpty
        VStack(spacing: 0) {
            header(canSort: !isEmpty && !searching)
            if isEmpty {
                noHosts
            } else {
                if !state.sorting {
                    SearchField(
                        placeholder: String(localized: "搜索主机或分组"), query: $state.query,
                        focused: $finding
                    )
                    .padding(.horizontal, Space.x16)
                    .padding(.vertical, Space.x4)
                }
                ScrollEdge(shown: scrolled)
                if searching && tree.isEmpty {
                    nothingFound
                } else {
                    list(tree, searching: searching, showsAd: showsAd)
                        // What is found from its top, and the whole list from
                        // its own after.
                        .id(searching)
                }
            }
        }
        .background(Palette.bg)
        .loadsAd(.hosts, when: showsAd && !wide)
        .loadsAd(.wideHosts, when: showsAd && wide)
        // Each search opens every group again, as the desktop's does.
        .onChange(of: state.query) {
            state.foldedInSearch = []
        }
        .onChange(of: isEmpty) {
            state.sorting = false
        }
        // ⌘K, once the list is shown.
        .task(id: model.hostListRequest) {
            guard model.hostListRequest == .search else {
                return
            }
            model.hostListRequest = nil
            // A form over the list goes first; what is in its place, with it.
            let under = model.listBesideDetail == nil
            let slides = under && state.forms.form != nil
            let find = {
                state.sorting = false
                if under { state.chosen = nil }
                Task {
                    // Not before the field is there to take it.
                    try? await Task.sleep(for: .milliseconds(slides ? 500 : 0))
                    finding = true
                }
            }
            if under {
                state.forms.leave { find() }
            } else {
                find()
            }
        }
    }

    private func header(canSort: Bool) -> some View {
        PageHeader(
            String(localized: "主机"), level: wide ? .pane : .page
        ) {
            let size = wide ? Dimens.icon : Dimens.iconLg
            if state.sorting {
                ActionButton(String(localized: "完成"), kind: .plain) {
                    withAnimation { state.sorting = false }
                }
            } else {
                if canSort {
                    IconAction(.arrowUpDown, String(localized: "排序"), size: size) {
                        finding = false
                        withAnimation { state.sorting = true }
                    }
                }
                IconMenu(
                    icon: .plus, label: String(localized: "新建"),
                    items: [
                        MenuItem(String(localized: "新建主机…"), .server) { actions.newHost(nil) },
                        MenuItem(String(localized: "新建分组…"), .folderPlus) {
                            actions.newGroup(nil)
                        },
                    ])
            }
        }
    }

    private var noHosts: some View {
        EmptyPage(
            icon: .server, title: String(localized: "还没有主机"),
            text: String(localized: "新建一台主机，或在设置里加入电脑上的云同步。")
        ) {
            ActionButton(String(localized: "加入云同步"), kind: .secondary) { model.reviewSync() }
            ActionButton(String(localized: "新建主机")) { actions.newHost(nil) }
        }
    }

    private var nothingFound: some View {
        let query = state.query.trimmingCharacters(in: .whitespaces)
        return EmptyPage(title: String(localized: "没有找到“\(query)”")) {
            ActionButton(String(localized: "清除搜索"), kind: .plain) { state.query = "" }
        }
    }

    private func list(_ tree: HostTree, searching: Bool, showsAd: Bool) -> some View {
        let recent = searching || state.sorting ? [] : model.hosts.recent.prefix(Self.recentShown)
        // A banner on a phone, a native ad where there is room.
        let placement = wide ? AdPlacement.wideHosts : .hosts
        let rows = TreeRow.rows(of: tree) {
            searching ? !state.foldedInSearch.contains($0.id) : $0.expanded
        }
        return ScrollViewReader { place in
            List {
                Group {
                    Color.clear.frame(height: searching || state.sorting ? Space.x8 : Space.x12)
                        .id(Self.top)
                    if !recent.isEmpty {
                        VStack(spacing: 0) {
                            SectionTitle(String(localized: "最近连接"))
                                .padding(.horizontal, Space.x16)
                            ScrollView(.horizontal) {
                                HStack(spacing: Space.x8) {
                                    ForEach(recent, id: \.id) { RecentTile(host: $0, actions: actions) }
                                }
                                .padding(.horizontal, Space.x16)
                            }
                            .scrollIndicators(.hidden)
                        }
                        .padding(.bottom, Space.x16)
                    }
                    if showsAd, model.ads.ad(for: placement) != nil {
                        AdCard(placement: placement, fill: Palette.chrome)
                            .padding(.horizontal, Space.x16)
                            .padding(.bottom, Space.x16)
                    }
                    if !recent.isEmpty {
                        SectionTitle(String(localized: "全部主机"))
                            .padding(.horizontal, Space.x16)
                    }
                    ForEach(rows) { row in
                        item(row, searching: searching)
                    }
                    .onMove(perform: state.sorting ? { move($0, $1, in: rows) } : nil)
                    Color.clear.frame(height: Space.x24)
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.bg)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .environment(\.editMode, .constant(state.sorting ? .active : .inactive))
            .scrollDismissesKeyboard(.immediately)
            .onLeavingTop { scrolled = $0 }
            .onDisappear { scrolled = false }
            .onTabAgain { place.scrollTo(Self.top, anchor: .top) }
        }
    }

    @ViewBuilder
    private func item(_ row: TreeRow, searching: Bool) -> some View {
        switch row {
        case .group(let group, let name, let expanded, let count, let depth):
            GroupItem(
                group: group, name: name, expanded: expanded, count: count, depth: depth,
                actions: actions, still: state.sorting
            ) { expanded in
                withAnimation(.easeOut(duration: 0.2)) {
                    expand(group, expanded, searching: searching)
                }
            }
        case .host(let host, let depth):
            HostItem(
                host: host, depth: depth, actions: actions, selected: host.id == shown,
                connects: wide, still: state.sorting)
        }
    }

    /// Open or not as the core keeps it, so the desktop's choice comes along
    /// with sync. A search's results open every group, and fold one for the
    /// search only, as the desktop's: what is kept stays as it was.
    private func expand(_ group: HostGroup, _ expanded: Bool, searching: Bool) {
        if !searching {
            model.hosts.setExpanded(group, expanded)
        } else if expanded {
            state.foldedInSearch.remove(group.id)
        } else {
            state.foldedInSearch.insert(group.id)
        }
    }

    private func move(_ from: IndexSet, _ to: Int, in rows: [TreeRow]) {
        if let index = from.first, let drop = TreeRow.drop(moving: index, to: to, in: rows) {
            model.hosts.move(rows[index].node, to: drop)
        }
    }
}

/// What is about to be deleted, and what goes with it.
enum HostDeletion {
    case host(Host, Dependents)
    case group(HostGroup, Dependents)

    var name: String {
        switch self {
        case .host(let host, _): host.title
        case .group(let group, _): group.name
        }
    }

    var message: String {
        let goes: String? =
            switch self {
            case .host(_, let dependents): Describe.deleting(host: dependents)
            case .group(_, let dependents): Describe.deleting(group: dependents)
            }
        let open = String(localized: "已打开的终端不受影响。")
        return goes.map { "\($0)\n\(open)" } ?? open
    }
}

/// What the hosts ask and say over the whole window.
struct HostListPrompts: ViewModifier {
    @Environment(AppModel.self) private var model
    private var state: HostListState { model.hostListState }

    func body(content: Content) -> some View {
        let state = model.hostListState
        let hosts = model.hosts
        content
            .asks(state.deleting.map(question))
            .asks(
                (state.failure ?? hosts.problem).map { reason in
                    .problem(String(localized: "出错了"), reason) {
                        state.failure = nil
                        hosts.problem = nil
                    }
                })
    }

    private func question(_ deletion: HostDeletion) -> Question {
        let cancel = { state.deleting = nil }
        return Question(
            title: String(localized: "删除“\(deletion.name)”？"),
            text: deletion.message,
            answers: [
                Question.Answer(String(localized: "删除"), .danger) {
                    cancel()
                    delete(deletion)
                },
            ],
            cancel: cancel)
    }

    private func delete(_ deletion: HostDeletion) {
        do {
            switch deletion {
            case .host(let host, _):
                try model.hosts.delete(host)
            case .group(let group, _):
                try model.hosts.delete(group)
            }
        } catch {
            state.failure = Describe.store(error)
        }
    }
}
