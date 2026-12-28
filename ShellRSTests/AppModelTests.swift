import Foundation
import ShellRSCore
import Testing

@testable import ShellRS

/// The terminals: a list of them in either layout, the one chosen shown
/// over a narrow window's tabs or on a wide window's terminals' page.
@MainActor
struct AppModelTests {
    let test: TestCore
    let defaults: UserDefaults
    let model: AppModel

    init() throws {
        test = try TestCore()
        defaults = try #require(UserDefaults(suiteName: "AppModelTests.\(UUID().uuidString)"))
        model = AppModel(core: test.core, deviceName: "iPad", defaults: defaults)
    }

    /// Opens a terminal on each of `names`, saved on a port nothing listens
    /// on: what the list does does not need them connected.
    private func open(_ names: String...) async throws -> [TerminalSession] {
        let port = try closedPort()
        let store = test.core.store()
        for name in names {
            let id = try await store.addHost(
                draft: draft(name: name, port: port, auth: .noPassword), password: .keep,
                proxyPassword: .keep)
            try model.connect(try #require(store.host(id: id)))
        }
        return model.sessions
    }

    private var front: String? {
        model.shownSession?.host.name
    }

    @Test(arguments: [AppLayout.compact, AppLayout(width: 1200, regular: true)])
    func closingTheShownTerminalGoesBackToTheList(layout: AppLayout) async throws {
        model.updateLayout(layout)
        let terminals = try await open("a", "b", "c")
        #expect(front == "c")
        #expect(model.terminalShown)

        // One not shown closes without changing the one shown.
        model.close(terminals[0])
        #expect(front == "c")
        #expect(model.terminalShown)
        model.close(terminals[2])
        #expect(model.shownSession == nil)
        #expect(!model.terminalShown)
        #expect(model.sessions.map(\.host.name) == ["b"])
    }

    /// A tap on a host with terminals open already asks: one of them, or
    /// another.
    @Test func aHostWithATerminalOpenAsksBeforeOpeningAnother() async throws {
        let terminals = try await open("web", "db")
        let web = terminals[0].host
        try model.openTerminal(on: web)
        #expect(model.askingToOpen?.id == web.id)
        #expect(model.sessions.count == 2)
        model.askingToOpen = nil

        // A disconnected one still in the list counts, until it is closed.
        try await waitUntil("the terminal closes") { terminals[0].isClosed }
        try model.openTerminal(on: web)
        #expect(model.askingToOpen?.id == web.id)
        model.askingToOpen = nil
        // Another one, as 新开终端 does: both are offered from then on.
        try model.connect(web)
        #expect(model.sessions(on: web).map(\.id) == [terminals[0].id, model.sessions[2].id])
        for session in model.sessions(on: web) {
            model.close(session)
        }
        try model.openTerminal(on: web)
        #expect(model.askingToOpen == nil, "none open: it connects at once")
        #expect(model.sessions(on: web).count == 1)
    }

    /// A host turned to Telnet with its terminal open says it can't connect,
    /// rather than asks.
    @Test func aTelnetHostIsNotAskedAbout() async throws {
        let id = try await open("router")[0].host.id
        let store = test.core.store()
        var telnet = draft(name: "router")
        telnet.protocol = .telnet(userPrompt: "", passwordPrompt: "")
        try await store.updateHost(id: id, draft: telnet, password: .keep, proxyPassword: .keep)
        #expect(throws: StoreError.self) {
            try model.openTerminal(on: try #require(store.host(id: id)))
        }
        #expect(model.askingToOpen == nil)
        #expect(model.sessions.count == 1)
    }

    @Test func aWideWindowsTerminalsPageIsTheirListUntilOneIsShown() async throws {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        let terminals = try await open("a", "b")
        #expect(model.tab == .terminals)
        #expect(model.terminalShown)

        // 收起: the list, the terminal still the one chosen and open.
        model.hideTerminal()
        #expect(!model.terminalShown)
        #expect(model.tab == .terminals)
        #expect(front == "b")
        // ⌘W and the files are for a terminal in sight.
        model.closeShown()
        #expect(model.sessions.count == 2)
        model.toggleSideTools()
        #expect(model.sideTool == nil)
        // Another page and back: still the list.
        model.tab = .hosts
        model.tab = .terminals
        #expect(!model.terminalShown)

        // A tap on one shows it; the page keeps it through another.
        model.show(terminals[0])
        #expect(front == "a")
        #expect(model.terminalShown)
        model.tab = .status
        #expect(!model.terminalShown)
        model.tab = .terminals
        #expect(model.terminalShown)
        // Shown from another page, even the one chosen already.
        model.hideTerminal()
        model.tab = .status
        model.show(terminals[0])
        #expect(model.tab == .terminals)
        #expect(model.terminalShown)
    }

    @Test func numbersAndArrowsPickATerminal() async throws {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        // Nothing open: nothing to pick.
        model.selectNext()
        model.selectTerminal(1)
        #expect(model.shownSession == nil)

        _ = try await open("a", "b", "c")
        model.selectTerminal(1)
        #expect(front == "a")
        // ⌘9 is the last, as in a browser; one not there does nothing.
        model.selectTerminal(9)
        #expect(front == "c")
        model.selectTerminal(5)
        #expect(front == "c")

        model.selectNext()
        #expect(front == "a")
        model.selectPrevious()
        #expect(front == "c")
        model.selectPrevious()
        #expect(front == "b")

        // From the start page, the first or the last.
        model.shownSession = nil
        model.selectPrevious()
        #expect(front == "c")
        // Put away, the one chosen comes out again.
        model.hideTerminal()
        model.selectTerminal(9)
        #expect(model.terminalShown)

        // Over a narrow window's tabs too.
        model.updateLayout(.compact)
        model.hideTerminal()
        model.selectNext()
        #expect(front == "a")
        #expect(model.terminalPresented)
    }

    @Test func onlySshConnects() async throws {
        let store = test.core.store()
        var telnet = draft(name: "router")
        telnet.protocol = .telnet(userPrompt: "", passwordPrompt: "")
        let id = try await store.addHost(draft: telnet, password: .keep, proxyPassword: .keep)
        let host = try #require(store.host(id: id))
        #expect(throws: StoreError.NotSsh) {
            try model.connect(host)
        }
        #expect(model.sessions.isEmpty)
    }

    @Test func theTextSizeStaysInItsRangeAndIsKept() async throws {
        #expect(model.fontSize == 13)
        let a = try #require(try await open("a").first)
        #expect(a.surface.fontSize == 13)

        for _ in 0..<20 {
            model.biggerText()
        }
        #expect(model.fontSize == 28)
        // Every terminal open changes with it.
        #expect(a.surface.view.font.pointSize == 28)
        for _ in 0..<30 {
            model.smallerText()
        }
        #expect(model.fontSize == 10)
        model.defaultText()
        #expect(model.fontSize == 13)

        model.fontSize = 16
        let b = try #require(try await open("b").last)
        #expect(b.surface.fontSize == 16)
        // This device's, kept for the next launch.
        #expect(AppModel(core: test.core, deviceName: "iPad", defaults: defaults).fontSize == 16)
        defaults.set(99.0, forKey: "terminalFontSize")
        #expect(AppModel(core: test.core, deviceName: "iPad", defaults: defaults).fontSize == 13)
    }

    @Test func commandsShowTheListWhereTheWindowHasIt() async throws {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        model.tab = .status
        model.expandSidebar(false)
        // The hosts are a page: the sidebar can stay as it is.
        model.request(.newHost)
        #expect(model.tab == .hosts)
        #expect(!model.sidebarFull)
        #expect(model.hostListRequest == .newHost)
        model.hostListRequest = nil

        // The settings are a page too, not something in the way.
        model.openSettings()
        #expect(model.tab == .settings)
        model.request(.search)
        #expect(model.tab == .hosts)
        #expect(model.hostListRequest == .search)
        model.hostListRequest = nil

        // Nor is a form, which stays as it is under another page.
        let form = HostForm(model, .new(group: nil))
        form.name = "unfinished"
        model.hostListState.forms.open(form)
        model.openSettings()
        #expect(model.tab == .settings)
        #expect(model.hostListState.forms.form === form)
        #expect(form.leaving == nil)
        model.hostListState.forms.close()

        model.toggleSidebar()
        #expect(model.sidebarFull)
        model.toggleSidebar()
        #expect(!model.sidebarFull)

        model.updateLayout(.compact)
        model.toggleSidebar()
        #expect(!model.sidebarFull)
        model.tab = .status
        model.request(.newGroup)
        #expect(model.tab == .hosts)
        #expect(model.hostListRequest == .newGroup)
        model.hostListRequest = nil
        model.openSettings()
        #expect(model.tab == .settings)

        // Not under the terminal over a narrow window.
        model.tab = .hosts
        _ = try await open("a")
        model.request(.search)
        model.openSettings()
        #expect(model.hostListRequest == nil)
        #expect(model.tab == .hosts)
        model.closeShown()
        #expect(model.shownSession == nil)
        #expect(model.sessions.isEmpty)
    }

    @Test func theFilesShowBesideATerminalOfAWideWindow() async throws {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        // The start page has no terminal to show the files of.
        model.toggleSideTools()
        #expect(model.sideTool == nil)
        let a = try await open("a")[0]
        model.showsFiles = true
        #expect(model.sideToolBeside)
        model.toggleSideTools()
        #expect(!model.showsFiles)

        // Kept by host, as the desktop's right sidebar: a host connected
        // after shows none, and its tab and another of the first host's
        // show what their host had.
        model.showsFiles = true
        let b = try await open("b")[1]
        #expect(!model.showsFiles)
        model.shownSession = a
        #expect(model.showsFiles)
        try model.connect(a.host)
        #expect(model.showsFiles)
        model.shownSession = b
        #expect(!model.showsFiles)
        model.showsFiles = true
        model.shownSession = a
        model.showsFiles = false
        model.shownSession = b
        #expect(model.showsFiles)

        // A narrow window has them in the panel under the terminal.
        model.updateLayout(.compact)
        #expect(model.showsFiles)
        #expect(model.sideToolInPanel)
        model.toggleSideTools()
        #expect(!model.showsFiles)
    }

    @Test func theAssistantTakesTheFilesPlaceBesideATerminal() async throws {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        _ = try await open("a")
        model.showsFiles = true
        model.showsAssistant = true
        // One at a time, as the desktop's right sidebar.
        #expect(model.showsAssistant)
        #expect(!model.showsFiles)
        #expect(model.sideToolBeside)
        #expect(model.sidebar == .full)
        // ⌘⌥B puts away whatever it shows, and shows that again.
        model.toggleSideTools()
        #expect(model.sideTool == nil)
        model.toggleSideTools()
        #expect(model.showsAssistant)

        // No room for the sidebar beside it: the sidebar steps aside, and
        // asked for, the assistant goes.
        model.showsAssistant = true
        model.updateLayout(AppLayout(width: 900, regular: true))
        #expect(model.sidebar == .rail)
        #expect(model.sideToolBeside)
        model.expandSidebar(true)
        #expect(model.sidebar == .full)
        #expect(model.sideTool == nil)

        // No room beside the terminal, or a narrow window: in the panel under
        // it, the same conversation. All the way up, the terminal takes no keys.
        model.showsAssistant = true
        for layout in [AppLayout(width: 700, regular: true), .compact] {
            model.updateLayout(layout)
            #expect(model.sideToolInPanel)
            #expect(model.terminalInputAllowed)
            model.panelIsFull = true
            #expect(!model.terminalInputAllowed)
            model.panelIsFull = false
        }
        model.showsAssistant = false
        #expect(!model.sideToolInPanel)
    }

    /// 设置 › 侧栏功能: the desktop's tools in its order at first; what is
    /// changed is kept on this device.
    @Test func theSideToolsOrderAndWhichAreShownAreKept() throws {
        func again() -> AppModel {
            AppModel(core: test.core, deviceName: "iPad", defaults: defaults)
        }
        // Few hosts have a GPU: it is there to turn on.
        #expect(model.orderedSideTools == SideTool.allCases)
        #expect(model.sideToolsShown == SideTool.allCases.dropLast())
        #expect(model.sideToolsAreDefault)
        model.setSideToolShown(.gpu, true)
        #expect(!model.sideToolsAreDefault)
        #expect(again().isSideToolShown(.gpu))
        model.setSideToolShown(.gpu, false)
        #expect(model.sideToolsAreDefault)
        #expect(defaults.object(forKey: "hiddenSideTools") == nil, "as it came is no choice kept")

        model.moveSideTool(.assistant, to: 0)
        model.setSideToolShown(.history, false)
        #expect(Array(model.sideToolsShown.prefix(4)) == [.assistant, .snippets, .files, .tmux])
        #expect(Array(again().orderedSideTools.prefix(4)) == [.assistant, .snippets, .history, .files])
        #expect(!again().isSideToolShown(.history))
        // Moved back where it was, the order is the desktop's again.
        model.moveSideTool(.assistant, to: 3)
        #expect(defaults.stringArray(forKey: "sideToolOrder") == [])
        // A key this version does not know, from a later one, is passed over.
        defaults.set(["kubernetes", "files"], forKey: "sideToolOrder")
        #expect(Array(again().orderedSideTools.prefix(3)) == [.files, .snippets, .history])
        #expect(again().orderedSideTools.count == SideTool.allCases.count)
        model.resetSideTools()
        #expect(model.sideToolsAreDefault)
    }

    /// The bar's 侧栏 opens on the tool the host showed last, else the first;
    /// one no longer offered goes from beside every terminal.
    @Test func theSidebarOpensOnTheToolShownLast() async throws {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        let a = try await open("a")[0]
        let b = try await open("b")[1]
        #expect(model.sideToolsFitBeside)
        model.toggleSideTools()
        #expect(model.sideTool == .snippets)
        #expect(model.sideToolBeside)
        model.sideTool = .history
        model.shownSession = a
        model.sideTool = .history
        model.toggleSideTools()
        #expect(model.sideTool == nil)
        model.toggleSideTools()
        #expect(model.sideTool == .history)

        model.setSideToolShown(.history, false)
        #expect(model.sideTool == nil)
        model.toggleSideTools()
        #expect(model.sideTool == .snippets)
        model.toggleSideTools()
        for tool in SideTool.allCases {
            model.setSideToolShown(tool, false)
        }
        model.toggleSideTools()
        #expect(model.sideTool == nil)
        model.resetSideTools()
        // Hidden, it went from beside the other host's terminal too.
        model.shownSession = b
        #expect(model.sideTool == nil)
    }

    /// With no room beside the terminal, a tool is in the panel under it.
    @Test(arguments: [AppLayout.compact, AppLayout(width: 700, regular: true)])
    func withoutRoomBesideTheTerminalTheToolsGoUnderIt(layout: AppLayout) async throws {
        model.updateLayout(layout)
        _ = try await open("a")
        #expect(!model.sideToolsFitBeside)
        for tool in SideTool.allCases {
            model.sideTool = tool
            #expect(model.sideToolInPanel, "\(tool)")
            #expect(!model.sideToolBeside, "\(tool)")
            #expect(model.sidebar == (model.isWide ? .full : .hidden), "it takes no width")
        }
        // Put away, the terminal takes the panel with it.
        model.hideTerminal()
        #expect(!model.sideToolInPanel)
    }

    /// Gone to another terminal from its title, the panel stays on the same
    /// tool, of the other's host.
    @Test func thePanelStaysAsAnotherTerminalIsGoneTo() async throws {
        model.updateLayout(.compact)
        let a = try await open("a")[0]
        let b = try await open("b")[1]
        model.sideTool = .files
        model.show(a)
        #expect(model.shownSession === a)
        #expect(model.showsFiles)
        model.sideTool = .docker
        model.show(b)
        #expect(model.sideTool == .docker)

        // Beside the terminals each host has its own, as the desktop keeps them.
        model.updateLayout(AppLayout(width: 1200, regular: true))
        model.sideTool = nil
        model.show(a)
        #expect(model.sideTool == .docker)
        model.show(b)
        #expect(model.sideTool == nil)

        // To connect to another host: the hosts, out from under a narrow
        // window's terminal.
        model.showHosts()
        #expect(model.tab == .hosts)
        model.updateLayout(.compact)
        model.show(a)
        model.showHosts()
        #expect(!model.terminalPresented)
        #expect(model.tab == .hosts)
    }

    @Test func theAssistantsSettingsOpenWhereTheWindowHasThem() async throws {
        let a = try await open("a")[0]
        model.showsAssistant = true
        model.openAssistantSettings()
        // A narrow window puts the terminal away first.
        #expect(!model.terminalPresented)
        #expect(model.tab == .settings)
        #expect(model.settingsRoute == .assistant)

        model.updateLayout(AppLayout(width: 1200, regular: true))
        model.show(a)
        model.openAssistantSettings()
        #expect(model.terminalPresented)
        #expect(model.tab == .settings)
        #expect(!model.terminalShown)
        #expect(model.settingsRoute == .assistant)
    }

    @Test func closingATerminalEndsItsConversation() async throws {
        let a = try await open("a")[0]
        let chat = a.openAssistant(model.assistant) { nil }
        #expect(a.openAssistant(model.assistant) { nil } === chat)
        model.close(a)
        #expect(!chat.busy)
        #expect(model.sessions.isEmpty)
    }

    @Test func syncsReviewOpensWhereTheWindowHasTheSettings() {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        model.reviewSync()
        #expect(model.tab == .settings)
        #expect(model.settingsRoute == .sync)
        #expect(model.sync.reviewRequested)

        model.tab = .status
        model.settingsRoute = nil
        model.updateLayout(.compact)
        model.reviewSync()
        #expect(model.tab == .settings)
        #expect(model.settingsRoute == .sync)
    }

    @Test func aWideWindowOpensOnItsTerminalsAndShowsOneThere() async throws {
        // 状态 has nothing to show: a narrow window opens on the hosts.
        #expect(model.tab == .hosts)
        model.updateLayout(AppLayout(width: 1200, regular: true))
        // The start page, the hosts connected lately.
        #expect(model.tab == .terminals)
        #expect(!model.terminalShown)

        // Connecting from another page brings the terminals' page forward.
        model.tab = .status
        let a = try await open("a")[0]
        #expect(model.tab == .terminals)
        #expect(model.terminalShown)

        // Behind another page, the terminal is neither closed by ⌘W nor
        // given its files.
        model.tab = .hosts
        #expect(!model.terminalShown)
        model.closeShown()
        #expect(model.sessions.count == 1)
        model.toggleSideTools()
        #expect(model.sideTool == nil)
        model.showsFiles = true
        #expect(!model.sideToolBeside)
        #expect(!model.sideToolInPanel)
        model.showsFiles = false

        // A terminal chosen by its keys comes with its page, even the one
        // chosen already.
        model.selectTerminal(1)
        #expect(model.tab == .terminals)
        model.tab = .status
        model.selectNext()
        #expect(model.shownSession === a)
        #expect(model.tab == .terminals)
        model.tab = .status
        model.selectTerminal(5)
        #expect(model.tab == .status)
        model.tab = .terminals
        model.closeShown()
        #expect(model.sessions.isEmpty)
        #expect(model.tab == .terminals)

        // Once measured, a window keeps its page as it widens again.
        model.tab = .status
        model.updateLayout(.compact)
        model.updateLayout(AppLayout(width: 1200, regular: true))
        #expect(model.tab == .status)
    }

    @Test func narrowingFromAnotherPageLeavesTheTerminalBehindTheTabs() async throws {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        let a = try await open("a")[0]
        model.tab = .status
        model.updateLayout(.compact)
        #expect(!model.terminalPresented)
        #expect(model.shownSession === a)
        #expect(model.tab == .status)

        // Shown over the tabs, it is the page a wide window widens to.
        model.show(a)
        model.tab = .hosts
        model.updateLayout(AppLayout(width: 1200, regular: true))
        #expect(model.tab == .terminals)
        model.updateLayout(.compact)
        #expect(model.terminalPresented)
    }

    @Test func theCredentialsAreInTheSettingsOfANarrowWindow() {
        model.updateLayout(AppLayout(width: 1200, regular: true))
        model.tab = .credentials
        model.updateLayout(.compact)
        #expect(model.tab == .settings)
        #expect(model.settingsRoute == .credentials)
        model.updateLayout(AppLayout(width: 1200, regular: true))
        #expect(model.tab == .credentials)
        #expect(model.settingsRoute == nil)

        // Sync stays where it was.
        model.tab = .settings
        model.settingsRoute = .sync
        model.updateLayout(.compact)
        model.updateLayout(AppLayout(width: 1200, regular: true))
        #expect(model.tab == .settings)
        #expect(model.settingsRoute == .sync)
    }

    @Test func foldingKeepsSelectionSurfaceAndFilesWhileChangingPresentation() async throws {
        model.updateLayout(AppLayout(width: 900, regular: true))
        let session = try await open("a")[0]
        let surface = session.surface
        surface.feed(Data("survives-folding".utf8))
        let files = session.openFiles()
        files.path = ["/tmp", "/tmp/work"]
        let folder = files.folderState(for: "/tmp/work")
        folder.ask(for: .newFolder)
        folder.name = "unfinished-name"
        folder.selection = ["one.txt"]
        model.showsFiles = true
        #expect(model.sidebarFull)
        // Made room for the files: by the window, not by the user.
        #expect(model.sidebar == .rail)

        for _ in 0..<5 {
            model.updateLayout(.compact)
            #expect(model.terminalPresented)
            #expect(model.shownSession === session)
            #expect(model.showsFiles)
            model.updateLayout(AppLayout(width: 900, regular: true))
        }
        #expect(session.surface === surface)
        #expect(surface.text.contains("survives-folding"))
        #expect(session.openFiles() === files)
        #expect(files.path == ["/tmp", "/tmp/work"])
        #expect(files.folderState(for: "/tmp/work") === folder)
        #expect(folder.name == "unfinished-name")
        #expect(folder.naming == .newFolder)
        #expect(folder.selection == ["one.txt"])

        model.showsFiles = false
        #expect(model.sidebar == .full)
        model.updateLayout(.compact)
        model.hideTerminal()
        #expect(model.shownSession === session)
        #expect(!model.terminalPresented)
        #expect(model.canPresent)
        model.show(session)
        #expect(model.terminalPresented)
        #expect(!model.canPresent)
    }

    @Test func formsSearchAndSettingsRoutesSurviveAChangeOfShell() {
        model.hostListState.query = "production"
        model.hostListState.foldedInSearch = [42]
        model.credentialListState.query = "deploy"
        let form = HostForm(model, .new(group: 42))
        model.hostListState.forms.open(form)
        model.updateLayout(AppLayout(width: 900, regular: true))
        model.updateLayout(.compact)
        #expect(model.hostListState.forms.form === form)
        #expect(model.hostListState.query == "production")
        #expect(model.hostListState.foldedInSearch == [42])
        #expect(model.credentialListState.query == "deploy")

        model.tab = .settings
        model.settingsRoute = .sync
        model.updateLayout(AppLayout(width: 900, regular: true))
        #expect(model.tab == .settings)
        model.updateLayout(.compact)
        #expect(model.tab == .settings)
        #expect(model.settingsRoute == .sync)
    }
}
