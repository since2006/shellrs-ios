import ShellRSCore
import SwiftUI

/// A wide window's terminals' page: the terminals open and the hosts
/// connected lately, or the terminal chosen in their place until 收起.
struct TerminalWorkspace: View {
    @Environment(AppModel.self) private var model
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        if model.terminalShown, let session = model.shownSession {
            TerminalScreen(session: session)
                // Over it under the status bar, the strip the sidebar and the
                // tools beside it go on in.
                .background {
                    (scheme == .dark ? Palette.bg : Palette.chrome).ignoresSafeArea(edges: .top)
                }
        } else {
            SessionsPage()
        }
    }
}

/// A tool of a terminal: its page. `typed` once a tap in it left something on
/// the terminal's line.
struct SideToolPane: View {
    let tool: SideTool
    let session: TerminalSession
    var typed: () -> Void = {}
    @Environment(AppModel.self) private var model

    var body: some View {
        page
            // Another terminal's is another host's: opened afresh, not this one
            // updated.
            .id(session.id)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    @ViewBuilder
    private var page: some View {
        switch tool {
        case .snippets: SnippetsPane(session: session, typed: typed)
        case .history:
            HistoryPane(
                history: session.openHistory(store: model.hosts.store), session: session, typed: typed)
        case .files: FilesPane(session: session)
        case .assistant: AssistantPane(session: session, typed: typed)
        case .tmux: TmuxPane(tmux: session.openTmux(), session: session, typed: typed)
        case .docker: DockerPane(docker: session.openDocker(), session: session)
        case .services: ServicesPane(services: session.openServices(), session: session)
        case .processes: ProcessesPane(processes: session.openProcesses(), session: session)
        case .connections: ConnectionsPane(connections: session.openConnections(), session: session)
        case .monitor: MonitorPane(monitor: session.openMonitor(), session: session)
        case .gpu: GpuPane(gpu: session.openGpu(), session: session)
        }
    }
}

/// The files beside a terminal, on its connection: they follow the
/// terminal shown, each its own.
struct FilesPane: View {
    let session: TerminalSession

    var body: some View {
        // As the files say it once opened on a closed terminal: not opened
        // here, as that would open them for nothing.
        if session.files == nil, session.isClosed {
            VStack(spacing: 0) {
                ToolBar(title: String(localized: "文件")) {}
                EmptyPage(
                    icon: .unplug, title: String(localized: "SFTP 已断开"),
                    text: String(localized: "终端未连接，重新连接终端后才能浏览文件")
                ) {}
            }
        } else {
            FilesView(files: session.openFiles())
        }
    }
}
