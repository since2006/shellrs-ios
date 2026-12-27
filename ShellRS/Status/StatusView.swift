import ShellRSCore
import SwiftUI

/// What 状态 shows over its list; a host by its public id.
enum StatusRoute: Hashable {
    /// A host's details.
    case host(String)
    case processes(String)
    /// Which hosts it shows.
    case choice
}

/// 状态, a narrow window's tab or a wide one's page: the hosts chosen for it,
/// each with its load; over them a host's details once one is tapped, its
/// processes, or which hosts to show.
struct StatusTab: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: $model.statusPath) {
            StatusList()
                .tabBar()
                .swipesBack()
                .toolbar(.hidden, for: .navigationBar)
                .navigationDestination(for: StatusRoute.self) { route in
                    page(route)
                        .background(Palette.bg)
                        .toolbar(.hidden, for: .navigationBar)
                }
        }
    }

    @ViewBuilder
    private func page(_ route: StatusRoute) -> some View {
        switch route {
        case .host(let id):
            if let monitor = monitor(id) {
                HostStatusView(monitor: monitor)
            } else {
                gone
            }
        case .processes(let id):
            if let monitor = monitor(id) {
                ProcessesPage(monitor: monitor)
            } else {
                gone
            }
        case .choice:
            HostChoice()
        }
    }

    private func monitor(_ id: String) -> HostMonitor? {
        model.status.shownHosts.first { $0.publicId == id }.map(model.status.monitor(for:))
    }

    /// A host's page once it is no longer on 状态: deleted, or taken off
    /// through sync.
    private var gone: some View {
        VStack(spacing: 0) {
            BackHeader("")
            EmptyPage(icon: .server, title: String(localized: "这台主机已不在状态页")) {}
        }
    }
}

/// The first line of a page over the list.
struct BackHeader<Actions: View>: View {
    let title: String
    @ViewBuilder let actions: Actions
    @Environment(AppModel.self) private var model

    init(_ title: String, @ViewBuilder actions: () -> Actions) {
        self.title = title
        self.actions = actions()
    }

    var body: some View {
        PageHeader(
            title, level: .under,
            lead: IconAction(.arrowLeft, String(localized: "返回"), action: model.leaveStatusPage)
        ) { actions }
    }
}

extension BackHeader where Actions == EmptyView {
    init(_ title: String) {
        self.init(title) {}
    }
}

extension AppModel {
    /// Back to the page under the one 状态 shows.
    func leaveStatusPage() {
        if !statusPath.isEmpty {
            statusPath.removeLast()
        }
    }

    /// A terminal on a host of 状态's.
    func openFromStatus(_ host: Host) {
        do {
            try openTerminal(on: host)
        } catch {
            hostListState.failure = Describe.store(error)
        }
    }
}

extension View {
    /// One of 状态's pages: the connections are made while any shows, and
    /// `monitor`'s details are read while it shows them.
    func statusPage(_ monitor: HostMonitor? = nil) -> some View {
        modifier(StatusPage(monitor: monitor))
    }
}

private struct StatusPage: ViewModifier {
    let monitor: HostMonitor?
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content
            .onAppear {
                model.status.pageAppeared()
                monitor?.showDetails()
            }
            .onDisappear {
                monitor?.hideDetails()
                model.status.pageDisappeared()
            }
    }
}

/// The narrowest a card in the grid, and a column of a host's details.
let cardMinimum: CGFloat = 320
/// The widest a page of rows.
let rowsMaximum: CGFloat = 640

/// The hosts chosen for 状态, each with its load: tap one for its details. A
/// card each, in a list on a narrow window, side by side as many as fit on a
/// wide one, the ad after the first there: on a phone it would come between
/// the hosts.
private struct StatusList: View {
    @Environment(AppModel.self) private var model
    @Environment(\.wideWindow) private var wide
    /// The rings' other side: the load for the CPU, the swap for the memory,
    /// how busy the disks are for how full the main one is. Every card's
    /// together, and it stays so. The name it had while the CPU's alone
    /// turned.
    @AppStorage("statusShowsLoad") private var turned = false
    @State private var scrolled = false

    private static let top = "top"

    var body: some View {
        let status = model.status
        let hosts = status.shownHosts
        VStack(spacing: 0) {
            PageHeader(String(localized: "状态"), level: wide ? .pane : .page) {
                if !status.candidates.isEmpty {
                    IconAction(
                        .listChecks, String(localized: "选择主机"),
                        size: wide ? Dimens.icon : Dimens.iconLg, action: choose)
                }
            }
            if hosts.isEmpty {
                noHosts
            } else {
                ScrollEdge(shown: scrolled)
                ScrollViewReader { place in
                    cards(hosts)
                        .onLeavingTop { scrolled = $0 }
                        .onTabAgain { place.scrollTo(Self.top, anchor: .top) }
                }
            }
        }
        .background(Palette.bg)
        .loadsAd(.wideStatus, when: wide && !hosts.isEmpty)
        .sensoryFeedback(.selection, trigger: turned)
        .statusPage()
    }

    @ViewBuilder
    private var noHosts: some View {
        let none = model.status.candidates.isEmpty
        EmptyPage(
            icon: .gauge, title: String(localized: "还没有要显示的主机"),
            text: none
                ? String(localized: "先在「主机」页新建一台 SSH 主机。")
                : String(localized: "选择主机后，这里显示它们的 CPU、内存、网络和磁盘。目前只支持 Linux 主机。")
        ) {
            if none {
                ActionButton(String(localized: "去主机页"), kind: .secondary) { model.choose(.hosts) }
            } else {
                ActionButton(String(localized: "选择主机"), action: choose)
            }
        }
    }

    private func choose() {
        model.statusPath.append(.choice)
    }

    @ViewBuilder
    private func cards(_ hosts: [Host]) -> some View {
        if wide {
            ScrollView {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: cardMinimum), spacing: Space.x12)],
                    spacing: Space.x12
                ) {
                    ForEach(Array(hosts.enumerated()), id: \.element.publicId) { index, host in
                        StatusCard(monitor: model.status.monitor(for: host), turned: $turned)
                        if index == 0 {
                            AdGridCard(placement: .wideStatus)
                        }
                    }
                }
                .padding(.horizontal, Space.x16)
                .padding(.top, Space.x4)
                .padding(.bottom, Space.x24)
                .id(Self.top)
            }
        } else {
            List {
                Group {
                    Color.clear.frame(height: Space.x4)
                        .id(Self.top)
                    ForEach(hosts, id: \.publicId) { host in
                        StatusCard(monitor: model.status.monitor(for: host), turned: $turned)
                            .padding(.horizontal, Space.x16)
                            .padding(.bottom, Space.x12)
                            // Not red, and not asked: the host stays.
                            .swipeActions {
                                Button {
                                    model.status.setShown(false, for: host)
                                } label: {
                                    Label {
                                        Text("不在状态页显示")
                                    } icon: {
                                        Lucide.eyeOff.image()
                                    }
                                }
                                .tint(Palette.control)
                            }
                    }
                    Color.clear.frame(height: Space.x12)
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.bg)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
        }
    }
}

/// A host's card in the list: a tap opens it, or answers what its login
/// asks; holding it offers to connect, read again or take it off 状态.
private struct StatusCard: View {
    let monitor: HostMonitor
    @Binding var turned: Bool
    @Environment(AppModel.self) private var model

    var body: some View {
        HoldButton(source: monitor.id, radius: Radius.lg, resting: Palette.chrome) {
            menu
        } action: {
            if monitor.isAsking {
                // The login waits: answer before anything else.
                model.monitorAnswered = monitor
            } else {
                model.statusPath.append(.host(monitor.id))
            }
        } content: {
            VStack(alignment: .leading, spacing: Space.x12) {
                CardHead(monitor: monitor)
                if let snapshot = monitor.snapshot, !unsupported {
                    CardFigures(monitor: monitor, snapshot: snapshot, turned: $turned)
                        .padding(.horizontal, Space.x16)
                }
            }
            .padding(.top, Space.x12)
            .padding(.bottom, Space.x16)
            // As high as the others in its row.
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .overlay {
                RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                    .strokeBorder(Palette.line)
                    .allowsHitTesting(false)
            }
        }
    }

    /// The figures say nothing about a host that is not Linux.
    private var unsupported: Bool {
        if case .unsupported = monitor.state { true } else { false }
    }

    private var menu: [MenuItem] {
        let host = monitor.host
        return [
            MenuItem(String(localized: "连接"), .squareTerminal) { model.openFromStatus(host) },
            MenuItem(String(localized: "重新读取"), .refreshCw) { monitor.reconnect() },
            .rule,
            MenuItem(String(localized: "不在状态页显示"), .eyeOff) {
                model.status.setShown(false, for: host)
            },
        ]
    }
}

/// A card's host and how it is doing, its processes and a terminal a tap
/// away.
private struct CardHead: View {
    let monitor: HostMonitor
    @Environment(AppModel.self) private var model

    var body: some View {
        let live = monitor.state == .live
        HStack(spacing: 0) {
            HostMark(host: monitor.host, dimmed: !live)
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(monitor.host.title)
                    .type(.itemStrong)
                    .lineLimit(1)
                StatusLine(monitor: monitor)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.x12)
            if monitor.isAsking {
                LucideIcon(
                    .chevronRight, size: 18, color: Palette.textMuted, weight: Lucide.Weight.strong
                )
                .padding(.trailing, Space.x12)
            } else {
                IconAction(.listFilter, String(localized: "查看进程"), size: Dimens.icon) {
                    model.statusPath.append(.processes(monitor.id))
                }
                // Nothing to read on a host not connected, or not Linux.
                .disabled(!live)
                IconAction(.squareTerminal, String(localized: "打开终端"), size: Dimens.icon) {
                    model.openFromStatus(monitor.host)
                }
            }
        }
        .padding(.leading, Space.x16)
        // The icons' own room goes into the card's edge.
        .padding(.trailing, Space.x6)
        .frame(minHeight: Dimens.touch)
    }
}

/// A host's rings, and its network and load beside them, or under them where
/// that does not fit: the same on every card of a list, as each has the same
/// room for its figures. Those of a host not connected now are faint: they
/// are what was read last.
private struct CardFigures: View {
    let monitor: HostMonitor
    let snapshot: HostSnapshot
    @Binding var turned: Bool

    var body: some View {
        ViewThatFits(in: .horizontal) {
            ForEach([18, 12, 8], id: \.self) { (gap: CGFloat) in
                HStack(alignment: .top, spacing: Space.x12) {
                    Rings(monitor: monitor, snapshot: snapshot, gap: gap, turned: $turned)
                    side
                        .padding(.top, Space.x2)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            VStack(alignment: .leading, spacing: Space.x12) {
                Rings(monitor: monitor, snapshot: snapshot, gap: nil, turned: $turned)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: Space.x16) {
                        rates(AnyLayout(HStackLayout(spacing: Space.x16)))
                        load
                    }
                    VStack(alignment: .leading, spacing: Space.x4) {
                        rates(AnyLayout(HStackLayout(spacing: Space.x16)))
                        load
                    }
                    VStack(alignment: .leading, spacing: Space.x4) {
                        rates(AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x4)))
                        load
                    }
                }
            }
        }
        .opacity(monitor.state == .live ? 1 : Opacity.stale)
    }

    private var side: some View {
        ZStack(alignment: .topTrailing) {
            // As wide on every card, whatever it says.
            VStack {
                RateFigure(received: 0)
                Text("负载 \(String("00.00"))").type(.note)
            }
            .fixedSize()
            .frame(height: 0)
            .hidden()
            VStack(alignment: .trailing, spacing: Space.x6) {
                rates(AnyLayout(VStackLayout(alignment: .trailing, spacing: Space.x6)))
                load
            }
        }
    }

    @ViewBuilder
    private func rates(_ layout: AnyLayout) -> some View {
        if let main = snapshot.mainInterface {
            layout {
                RateFigure(received: main.received)
                RateFigure(sent: main.transmitted)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(
                Text(
                    "接收 \(StatusFormat.rate(main.received))，发送 \(StatusFormat.rate(main.transmitted))"
                ))
        }
    }

    /// The last minute's load: the five and fifteen are on the details.
    @ViewBuilder
    private var load: some View {
        if let load = snapshot.load {
            Text("负载 \(StatusFormat.load(load.one))")
                .type(.note, Palette.textMuted)
                .monospacedDigit()
                .fixedSize()
        }
    }
}

/// The CPU, the memory and the main disk as rings `gap` apart, or sharing the
/// width when it is `nil`; `turned`, the load, the swap and how busy the
/// disks are. A tap turns every card's together, unless there is no `turned`.
struct Rings: View {
    let monitor: any HostReadings
    let snapshot: HostSnapshot
    let gap: CGFloat?
    var turned: Binding<Bool>?
    @State private var width: CGFloat = 0

    var body: some View {
        // What a name may take, not to meet the next.
        let room = gap.map { ringSize + $0 - Space.x4 } ?? max(ringSize, width / 3 - Space.x4)
        let memory = snapshot.memory
        HStack(alignment: .top, spacing: gap ?? 0) {
            tile {
                RingTile(title: "CPU", percent: snapshot.cpu?.total, room: room)
            } back: {
                LoadTile(load: snapshot.load, cores: snapshot.cores, room: room)
            }
            tile(turns: memory.swapTotal > 0) {
                RingTile(title: String(localized: "内存"), percent: memory.percent, room: room)
            } back: {
                RingTile(title: String(localized: "交换"), percent: memory.swapPercent, room: room)
            }
            if let disk = mainDisk {
                tile(turns: snapshot.diskIo != nil) {
                    RingTile(
                        title: String(localized: "磁盘 \(disk.mount)"), percent: disk.percent, room: room)
                } back: {
                    // The busiest disk's: on most hosts, the one there is.
                    RingTile(title: "I/O", percent: snapshot.diskBusy, room: room)
                }
            } else {
                Color.clear.frame(height: 0).frame(maxWidth: gap == nil ? .infinity : ringSize)
            }
        }
        .frame(width: gap.map { ringSize * 3 + $0 * 2 }, alignment: .leading)
        .frame(maxWidth: gap == nil ? .infinity : nil)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }

    @ViewBuilder
    private func tile(
        turns: Bool = true, @ViewBuilder front: () -> some View, @ViewBuilder back: () -> some View
    ) -> some View {
        SwiftUI.Group {
            if let turned {
                TurningTile(turned: turned, turns: turns, front: front, back: back)
            } else {
                front()
            }
        }
        .frame(maxWidth: gap == nil ? .infinity : ringSize)
    }

    /// `/`, or the biggest disk where there is none.
    private var mainDisk: DiskUsage? {
        let disks = monitor.disks ?? []
        return disks.first { $0.mount == "/" } ?? disks.max { $0.total < $1.total }
    }
}

/// How a host on 状态 is doing, in a line or two: connected and how quickly,
/// or why not.
struct StatusLine: View {
    let monitor: HostMonitor
    @Environment(\.typeScale) private var scale

    var body: some View {
        switch monitor.state {
        case .idle, .connecting:
            line(String(localized: "正在连接…"), Palette.textMuted) { StateDot(waiting: true) }
        case .asking(let prompt):
            line(Self.asking(prompt), Palette.warn) { sign(.lock, Palette.warn) }
        case .live:
            if let problem = monitor.readingProblem {
                line(problem, Palette.warn) { sign(.triangleAlert, Palette.warn) }
            } else {
                live
            }
        case .unsupported(let system):
            Text(Describe.unsupportedSystem(system))
                .type(.note, Palette.textMuted)
                .lineLimit(2)
        case .failed(let reason):
            line(reason, Palette.danger) { sign(.circleAlert, Palette.danger) }
        }
    }

    private func line(_ text: String, _ color: Color, @ViewBuilder sign: () -> some View) -> some View {
        HStack(alignment: .top, spacing: Space.x6) {
            // Level with the first line.
            sign().frame(height: TypeStyle.note.line * scale)
            Text(text)
                .type(.note, color)
                .lineLimit(2)
        }
    }

    private func sign(_ icon: Lucide, _ color: Color) -> some View {
        LucideIcon(icon, size: 14, color: color, weight: Lucide.Weight.strong)
    }

    /// 「在线 · 6 ms · 运行 87d 5h」 on one line where it fits, else the uptime
    /// on a line of its own: never broken in the middle of it.
    private var live: some View {
        HStack(alignment: .top, spacing: Space.x6) {
            // Until the CPU is in, which takes a second reading (the network's
            // speeds too): what the card has is half of it.
            StateDot(waiting: monitor.snapshot?.cpu == nil)
                .frame(height: TypeStyle.note.line * scale)
            ViewThatFits(in: .horizontal) {
                Text(([connection] + uptime).joined(separator: " · "))
                    .type(.note, Palette.textMuted)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach([connection] + uptime, id: \.self) {
                        Text($0).type(.note, Palette.textMuted)
                    }
                }
            }
            .lineLimit(1)
        }
    }

    /// 「在线 · 23 ms」.
    private var connection: String {
        var parts = [String(localized: "在线")]
        if let latency = monitor.latency {
            parts.append(String(localized: "\(String(latency)) ms"))
        }
        return parts.joined(separator: " · ")
    }

    /// 「运行 62d 3h」, once read.
    private var uptime: [String] {
        guard let uptime = monitor.snapshot?.uptime else {
            return []
        }
        return [String(localized: "运行 \(StatusFormat.shortUptime(uptime))")]
    }

    /// What the login asks, as a card says it: a tap answers.
    static func asking(_ prompt: Prompt) -> String {
        switch prompt.kind {
        case .unknownHost:
            String(localized: "首次连接，轻点确认主机密钥")
        case .hostKeyChanged:
            String(localized: "主机密钥已变更，轻点查看")
        case .password, .keyboardInteractive:
            String(localized: "需要登录，轻点输入密码")
        case .passphrase:
            String(localized: "需要私钥口令，轻点输入")
        }
    }
}

/// The dot before how a host is: green once the readings are in, orange and
/// breathing while they are on their way.
private struct StateDot: View {
    let waiting: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if waiting {
            dot(Palette.warnMark)
                .phaseAnimator([false, true]) { dot, faint in
                    dot
                        .opacity(faint ? 0.3 : 1)
                        .scaleEffect(faint && !reduceMotion ? 0.75 : 1)
                } animation: { _ in
                    .easeInOut(duration: 0.9)
                }
                .accessibilityLabel(Text("正在读取…"))
        } else {
            dot(Palette.okMark)
                .accessibilityHidden(true)
        }
    }

    private func dot(_ color: Color) -> some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
    }
}

/// Which hosts 状态 shows: this device's own choice, each a tap on or off, by
/// the groups they are in.
private struct HostChoice: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var scrolled = false
    @FocusState private var finding: Bool

    var body: some View {
        let status = model.status
        let sections =
            HostTree(groups: model.hosts.groups, hosts: status.candidates, query: query).sections
        VStack(alignment: .leading, spacing: 0) {
            BackHeader(String(localized: "选择主机")) {
                ActionButton(String(localized: "完成"), kind: .plain, action: model.leaveStatusPage)
            }
            VStack(spacing: 0) {
                SearchField(
                    placeholder: String(localized: "搜索主机"), query: $query, focused: $finding
                )
                .padding(.horizontal, Space.x16)
                .padding(.vertical, Space.x4)
                if sections.isEmpty {
                    let query = query.trimmingCharacters(in: .whitespaces)
                    EmptyPage(title: String(localized: "没有找到“\(query)”")) {
                        ActionButton(String(localized: "清除搜索"), kind: .plain) { self.query = "" }
                    }
                } else {
                    ScrollEdge(shown: scrolled)
                    ScrollView {
                        VStack(alignment: .leading, spacing: Space.x16) {
                            if query.isEmpty {
                                Text("在状态页查看所选主机的 CPU、内存、网络和磁盘，只支持 Linux 主机。选择只保存在这台设备上。")
                                    .type(.note, Palette.textMuted)
                                    .padding(.horizontal, Space.x4)
                            }
                            ForEach(sections) { section($0) }
                        }
                        .padding(.horizontal, Space.x16)
                        .padding(.top, Space.x8)
                        .padding(.bottom, Space.x24)
                    }
                    .scrollDismissesKeyboard(.immediately)
                    .onLeavingTop { scrolled = $0 }
                    // What is found, from its top.
                    .id(query)
                }
            }
            .frame(maxWidth: rowsMaximum)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The connections stay while one chooses, and are made for each
        // chosen.
        .statusPage()
    }

    private func section(_ section: HostTree.Section) -> some View {
        VStack(spacing: 0) {
            if let path = section.path {
                SectionTitle(path)
            }
            CardColumn {
                ForEach(section.hosts, id: \.id) { host in
                    if host.id != section.id {
                        CardLine()
                    }
                    row(host)
                }
            }
        }
    }

    private func row(_ host: Host) -> some View {
        let status = model.status
        let shown = Binding {
            status.isShown(host)
        } set: {
            status.setShown($0, for: host)
        }
        return PressRow {
            shown.wrappedValue.toggle()
        } content: {
            HostMark(host: host, size: 32)
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(host.title).type(.item)
                Text(host.login).type(.data, Palette.textMuted)
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, minHeight: Dimens.row - Space.x16, alignment: .leading)
            CheckMark(on: shown.wrappedValue)
        }
        .accessibilityRepresentation {
            Toggle(isOn: shown) { Text(verbatim: "\(host.title), \(host.login)") }
        }
    }
}
