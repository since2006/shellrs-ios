import ShellRSCore
import SwiftUI

/// The terminals open: a tap shows one, its × ends it, and holding it offers
/// the same. The hosts connected lately under them, to connect to again: on a
/// phone only while none is open, as the hosts are a tab away; in a wide
/// window, which opens on this page, always.
struct SessionsPage: View {
    @Environment(AppModel.self) private var model
    @State private var failure: String?
    @State private var scrolled = false

    /// How many of the hosts connected lately it shows, on a phone and in a
    /// wide window.
    private static let recentShown = 3
    private static let recentShownWide = 6

    var body: some View {
        let wide = model.isWide
        let none = model.sessions.isEmpty
        let recent = model.hosts.recent.prefix(
            wide ? Self.recentShownWide : none ? Self.recentShown : 0)
        let placement = wide && none ? AdPlacement.start : .sessions
        VStack(spacing: 0) {
            PageHeader(String(localized: "终端"), level: wide ? .pane : .page)
            ScrollEdge(shown: scrolled)
            ScrollViewReader { scroll in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Color.clear.frame(height: 0).id(Self.top)
                        if none {
                            EmptyWords(
                                icon: .terminal, title: String(localized: "没有打开的终端"),
                                text: String(localized: "在「主机」里点一台主机连接。")
                            ) {
                                ActionButton(
                                    String(localized: "去主机页"), kind: .secondary,
                                    action: model.showHosts)
                            }
                            .frame(maxWidth: .infinity)
                        } else {
                            ForEach(model.sessions) { SessionItem(session: $0) }
                                .padding(.horizontal, -Space.x12)
                        }
                        if !wide {
                            ad(placement)
                        }
                        if !recent.isEmpty {
                            SectionTitle(String(localized: "最近连接"))
                                .padding(.top, Space.x24)
                            if wide {
                                cards(Array(recent))
                            } else {
                                ForEach(recent, id: \.id) { host in
                                    Button {
                                        connect(host)
                                    } label: {
                                        HostLine(host: host)
                                    }
                                    .buttonStyle(PressStyle())
                                }
                                .padding(.horizontal, -Space.x12)
                            }
                        }
                        if wide {
                            ad(placement)
                        }
                    }
                    .padding(.horizontal, Space.x16)
                    .padding(.bottom, Space.x24)
                }
                .onLeavingTop { scrolled = $0 }
                .onTabAgain { scroll.scrollTo(Self.top, anchor: .top) }
            }
        }
        .background { Palette.bg.ignoresSafeArea() }
        .loadsAd(placement)
        .alert(
            "出错了", isPresented: Binding(
                get: { failure != nil }, set: { if !$0 { failure = nil } })
        ) {
            Button("好") {}
        } message: {
            Text(failure ?? "")
        }
    }

    private static let top = "top"

    private func cards(_ recent: [Host]) -> some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 200), spacing: Space.x8)], spacing: Space.x8
        ) {
            ForEach(recent, id: \.id) { host in
                Button {
                    connect(host)
                } label: {
                    RecentCard(host: host)
                }
                .buttonStyle(PressStyle(resting: Palette.chrome))
            }
        }
    }

    private func ad(_ placement: AdPlacement) -> some View {
        AdCard(placement: placement, fill: Palette.chrome)
            .frame(maxWidth: 440)
            .padding(.top, Space.x16)
    }

    private func connect(_ host: Host) {
        do {
            try model.openTerminal(on: host)
        } catch {
            failure = Describe.store(error)
        }
    }
}

/// A terminal in the list: a tap shows it, × ends it, and holding it offers
/// what the terminal's menu does.
private struct SessionItem: View {
    let session: TerminalSession
    @Environment(AppModel.self) private var model

    var body: some View {
        let name = session.host.title
        HStack(spacing: 0) {
            HoldButton(source: "terminal \(session.id)") {
                items
            } action: {
                model.show(session)
            } content: {
                HStack(spacing: Space.x12) {
                    HostMark(
                        host: session.host, os: session.os(model), dimmed: session.isClosed, size: 32)
                    VStack(alignment: .leading, spacing: Space.x2) {
                        Text(name)
                            .type(.item)
                            .lineLimit(1)
                        SessionState(session: session)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.horizontal, Space.x12)
                .padding(.vertical, Space.x6)
                .frame(minHeight: Dimens.row)
            }
            if session.isClosed {
                IconAction(
                    .refreshCw, String(localized: "重新连接 \(name)"), size: Dimens.icon
                ) {
                    session.start()
                }
            }
            IconAction(
                .x,
                session.isClosed ? String(localized: "关闭 \(name)") : String(localized: "断开 \(name)"),
                size: Dimens.icon
            ) {
                model.close(session)
            }
        }
    }

    private var items: [MenuItem] {
        guard session.isClosed else {
            return [
                MenuItem(String(localized: "断开连接"), .unplug, danger: true) { model.close(session) }
            ]
        }
        return [
            MenuItem(String(localized: "重新连接"), .refreshCw) { session.start() },
            MenuItem(String(localized: "关闭"), .x) { model.close(session) },
        ]
    }
}

/// How a terminal does, under its name: a mark and a line.
private struct SessionState: View {
    let session: TerminalSession

    var body: some View {
        let waits = session.prompt != nil && !session.isClosed
        HStack(spacing: Space.x6) {
            if session.isClosed || waits {
                LucideIcon(
                    waits ? .lock : .unplug, size: 14, color: Palette.warn,
                    weight: Lucide.Weight.strong)
            } else {
                Circle()
                    .fill(session.state == .connected ? Palette.okMark : Palette.warnMark)
                    .frame(width: 8, height: 8)
            }
            Text(waits ? String(localized: "等待输入") : status)
                .type(.note, waits || session.isClosed ? Palette.warn : Palette.textMuted)
                .lineLimit(1)
        }
    }

    private var status: String {
        switch session.state {
        case .connecting: String(localized: "正在连接…")
        case .connected:
            session.latency.map { String(localized: "已连接 · \(String($0)) ms") }
                ?? String(localized: "已连接")
        case .closed(let reason): reason ?? String(localized: "已断开连接")
        }
    }
}
