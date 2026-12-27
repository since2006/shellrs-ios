import SwiftUI

/// A wide window, as an admin console: what the app has in a sidebar, the
/// page chosen beside it, each the narrow window's tab of the same name, and
/// at the end the tool of the terminal shown. Its terminals' page is the list of them, or the one
/// chosen until 收起, or the hosts connected lately while none is open.
struct WideRoot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: 0) {
            if model.sidebar != .hidden {
                Sidebar()
                divider
            }
            page
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            // Only with a terminal shown: the start page has none to show
            // the tools of.
            if model.sideToolBeside, let tool = model.sideTool, let session = model.shownSession {
                divider
                VStack(spacing: 0) {
                    ToolStrip(tools: model.sideToolsShown, shown: tool, session: session) {
                        model.sideTool = $0
                    }
                    SideToolPane(tool: tool, session: session)
                }
                .frame(width: tool.width)
                .background { Palette.chrome.ignoresSafeArea() }
            }
        }
        .background { Palette.bg.ignoresSafeArea() }
    }

    private var divider: some View {
        Palette.line
            .frame(width: AppLayout.divider)
            .ignoresSafeArea()
    }

    @ViewBuilder
    private var page: some View {
        switch model.tab {
        case .status:
            StatusTab()
        case .hosts:
            HostListView()
        case .terminals:
            TerminalWorkspace()
        case .credentials:
            NavigationStack {
                CredentialList()
            }
        case .settings:
            SettingsView()
        }
    }
}
