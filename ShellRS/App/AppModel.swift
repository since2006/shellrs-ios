import Foundation
import Observation
import ShellRSCore
import UIKit

/// What the window shows: a narrow one's tabs, or the page chosen in the
/// sidebar of a wide one, as an admin console's menu. A narrow window has
/// no tab for the credentials: they are in its settings.
enum AppTab: Hashable {
    case status
    case hosts
    /// The terminals open, one of them shown in their place until 收起;
    /// on a wide window the hosts connected lately while none is open.
    case terminals
    case credentials
    case settings
}

/// What a command asks of the host list.
enum HostListRequest: Equatable {
    case newHost
    case newGroup
    case search
}

/// What the app holds while it runs: the core, the saved hosts, sync and
/// the terminals open.
@MainActor
@Observable
final class AppModel {
    let core: Core
    let hosts: HostsModel
    let purchases: PurchaseModel
    let ads: AdsModel
    let sync: SyncModel
    let status: StatusModel
    /// AI 助手: the model services and this device's choices.
    let assistant: AssistantModel
    /// 命令片段, kept with the hosts and synced with them.
    let snippets: SnippetsModel
    /// 状态 first, once it has hosts to show; the hosts until then. A wide
    /// window opens on its terminals: the hosts connected lately.
    var tab = AppTab.hosts
    /// The page of the settings shown: over them, or beside them where a wide
    /// window has the room; `nil` for them alone.
    var settingsRoute: SettingsRoute?
    /// The form open over a page of the settings: a model service, a step of
    /// setting sync up.
    let settingsForms = FormSlot()
    /// The forms open in a terminal's tools: a snippet or a category, and a
    /// model service.
    let snippetForms = FormSlot()
    let assistantForms = FormSlot()
    var statusPath: [StatusRoute] = []
    /// The terminals open, oldest first.
    private(set) var sessions: [TerminalSession] = []
    /// The terminal chosen last: over the tabs of a narrow window, in the
    /// place of the list on a wide window's terminals' page.
    var shownSession: TerminalSession? {
        didSet {
            if shownSession !== oldValue {
                if let shownSession, let oldValue, terminalPresented {
                    oldValue.surface.giveInput(to: shownSession.surface)
                } else {
                    oldValue?.surface.dismissInput()
                }
                terminalPresented = shownSession != nil
                // A wide window shows it on its terminals' page.
                if isWide, shownSession != nil {
                    tab = .terminals
                }
            }
        }
    }
    /// Whether the terminal chosen is shown rather than the list of them,
    /// in either layout. The choice survives 收起 and changes of layout.
    var terminalPresented = false
    private(set) var layout = AppLayout.compact
    /// Whether the window has been measured: the first time, a wide one
    /// opens on its terminals.
    @ObservationIgnored private var laidOut = false
    let hostListState = HostListState()
    let credentialListState = CredentialListState()
    /// Whether the window is a wide one: a sidebar and the page chosen in
    /// it beside, rather than the iPhone's tabs.
    var isWide: Bool { layout.isWide }
    /// Whether a wide window's sidebar has the pages' names, as the user has
    /// it, or their icons alone.
    private(set) var sidebarFull = true
    /// Goes up as the tab shown is tapped again, which takes its page back to
    /// the top.
    private(set) var tabAgain = 0
    /// The tool that shows with the terminal shown: beside it on a wide
    /// window as the desktop's right sidebar, else in the panel drawn up from
    /// under it.
    /// Kept by host as the desktop keeps its right sidebar: a terminal shown
    /// shows what its host's showed, and a host never shown one shows none.
    var sideTool: SideTool? {
        get {
            shownSession.flatMap { sideTools[$0.host.id] }
        }
        set {
            guard let host = shownSession?.host.id else {
                return
            }
            sideTools[host] = newValue
        }
    }
    /// What each host's terminals show beside them, while the app runs: its
    /// terminals do not outlive it either.
    private var sideTools: [UInt64: SideTool] = [:] {
        didSet {
            for (host, tool) in sideTools where oldValue[host] != tool {
                lastSideTools[host] = tool
            }
        }
    }
    /// The tool each host showed last, for the tools to open on again.
    @ObservationIgnored private var lastSideTools: [UInt64: SideTool] = [:]

    /// 设置 › 侧栏功能: the tools' order, by `SideTool.key`; empty for the
    /// desktop's. This device's own, not synced.
    private var toolOrder: [String] {
        didSet { defaults.set(toolOrder, forKey: Self.sideToolOrderKey) }
    }
    /// 设置 › 侧栏功能: the tools not offered, by `SideTool.key`.
    private var hiddenTools: Set<String> {
        didSet {
            // As it came is no choice of the user's.
            defaults.set(
                hiddenTools == SideTool.hiddenAtFirst ? nil : hiddenTools.sorted(),
                forKey: Self.hiddenSideToolsKey)
        }
    }

    /// Every tool in the order 设置 › 侧栏功能 gives them: the keys it
    /// keeps, unknown ones passed over, the rest after in the desktop's order.
    var orderedSideTools: [SideTool] {
        var tools: [SideTool] = []
        for tool in toolOrder.compactMap(SideTool.init(rawValue:)) + SideTool.allCases
        where !tools.contains(tool) {
            tools.append(tool)
        }
        return tools
    }

    /// The tools a terminal offers, in their order.
    var sideToolsShown: [SideTool] {
        orderedSideTools.filter { !hiddenTools.contains($0.key) }
    }

    func isSideToolShown(_ tool: SideTool) -> Bool {
        !hiddenTools.contains(tool.key)
    }

    /// Offers `tool` beside the terminals or not; one put away while beside
    /// a terminal goes.
    func setSideToolShown(_ tool: SideTool, _ shown: Bool) {
        if shown {
            hiddenTools.remove(tool.key)
        } else {
            hiddenTools.insert(tool.key)
            sideTools = sideTools.filter { $0.value != tool }
        }
    }

    /// Moves `tool` to `index` among them all, as 设置 › 侧栏功能 orders them.
    func moveSideTool(_ tool: SideTool, to index: Int) {
        var order = orderedSideTools
        order.removeAll { $0 == tool }
        order.insert(tool, at: min(max(index, 0), order.count))
        // The desktop's own order is no choice of the user's.
        toolOrder = order == SideTool.allCases ? [] : order.map(\.key)
    }

    /// Whether 侧栏功能 is as it came: the desktop's tools, in its order.
    var sideToolsAreDefault: Bool {
        orderedSideTools == SideTool.allCases && hiddenTools == SideTool.hiddenAtFirst
    }

    func resetSideTools() {
        toolOrder = []
        hiddenTools = SideTool.hiddenAtFirst
    }

    /// Whether the files of the terminal shown are shown with it.
    var showsFiles: Bool {
        get { sideTool == .files }
        set { show(.files, newValue) }
    }

    /// Whether AI 助手 is shown with the terminal shown.
    var showsAssistant: Bool {
        get { sideTool == .assistant }
        set { show(.assistant, newValue) }
    }

    private func show(_ tool: SideTool, _ shown: Bool) {
        if shown {
            sideTool = tool
        } else if sideTool == tool {
            sideTool = nil
        }
    }

    /// The terminal in sight whose login asks something. It is asked over the
    /// window, outside both layout branches: a fold never answers or cancels it,
    /// and it can wait behind an editor.
    var sessionAsking: TerminalSession? {
        guard terminalPresented, let shownSession, shownSession.prompt != nil else { return nil }
        return shownSession
    }

    /// The host 状态 reads whose login the user is answering.
    var monitorAnswered: HostMonitor?

    func updateLayout(_ layout: AppLayout) {
        let wasWide = isWide
        let first = !laidOut
        laidOut = true
        self.layout = layout
        if first, isWide {
            // As the desktop's start page: the hosts connected lately.
            tab = .terminals
        } else if wasWide && !isWide {
            // The terminal over the tabs only if it was the page shown.
            terminalPresented = terminalPresented && shownSession != nil && tab == .terminals
            if tab == .credentials {
                tab = .settings
                settingsRoute = .credentials
            } else if settingsRoute?.wide == true {
                // A narrow window has these on the settings themselves.
                settingsRoute = nil
            }
        } else if !wasWide && isWide {
            if terminalPresented {
                tab = .terminals
            } else if settingsRoute == .credentials {
                settingsRoute = nil
                if tab == .settings {
                    tab = .credentials
                }
            }
        }
    }

    /// Shows `session` in the place of the list, as a tap on it does. Gone to
    /// from another terminal with its tools drawn up, they stay on the same one,
    /// of this one's host. It is typed into straight away, as one just
    /// connected is; one still connecting is once it has.
    func show(_ session: TerminalSession) {
        let tool = sideToolInPanel ? sideTool : nil
        let inSight = terminalShown && shownSession === session
        shownSession = session
        if let tool {
            sideTool = tool
        }
        terminalsForward()
        if !inSight, session.state == .connected {
            session.surface.takeInput()
        }
    }

    /// 收起: back to the list, the terminal still chosen and connected.
    func hideTerminal() {
        shownSession?.surface.dismissInput()
        terminalPresented = false
    }

    /// The tool beside the terminal in sight, if one is.
    private var toolInSight: SideTool? {
        terminalShown ? sideTool : nil
    }

    /// What of the sidebar is in sight: less than asked for where the tool
    /// beside the terminal needs the room.
    var sidebar: SidebarSize {
        layout.sidebar(full: sidebarFull, pane: sideToolBeside ? toolInSight?.width : nil)
    }

    /// How wide a list is with the details of what is chosen beside it; `nil`
    /// where those take the list's place.
    var listBesideDetail: Double? {
        layout.listBesideDetail(sidebar: sidebar)
    }

    /// A tab or a page of the sidebar tapped.
    func choose(_ tab: AppTab) {
        if tab == self.tab {
            tabAgain += 1
        } else {
            self.tab = tab
        }
    }

    /// Whether a wide window has room for a tool beside the terminal, which
    /// the button in its bar shows then; else in the panel under it.
    var sideToolsFitBeside: Bool {
        layout.fitsFilesBesideTerminal
    }

    /// Whether the tool shown is beside the terminal, with room for both.
    var sideToolBeside: Bool {
        toolInSight.map { layout.fitsBesideTerminal(pane: $0.width) } ?? false
    }

    /// Whether the tool shown is in the panel drawn up from under the
    /// terminal, as on an iPhone: no room beside it.
    var sideToolInPanel: Bool {
        toolInSight != nil && !sideToolBeside
    }

    /// Whether that panel leaves nothing of the terminal in sight.
    var panelIsFull = false

    /// Whether the terminal chosen is in sight: over a narrow window's
    /// tabs, or on a wide window's terminals' page.
    var terminalShown: Bool {
        shownSession != nil && terminalPresented && (!isWide || tab == .terminals)
    }

    /// Not while something else is in front: a keyboard attached would type
    /// into it unseen.
    var terminalInputAllowed: Bool {
        guard sessionAsking == nil, !(sideToolInPanel && panelIsFull) else {
            return false
        }
        if showsFiles, let files = shownSession?.files, files.asks {
            return false
        }
        return hostListState.deleting == nil && credentialListState.deleting == nil
    }

    /// The sidebar in full, or its icons alone. In full where the tool shown
    /// leaves no room for that, the tool goes.
    func expandSidebar(_ full: Bool) {
        sidebarFull = full
        if full, sidebar != .full {
            sideTool = nil
        }
    }
    /// What a command asks of the host list, which does it once shown.
    var hostListRequest: HostListRequest?
    /// The terminals' text size in points, the same in all of them; this
    /// device's own, not synced.
    var fontSize: Double {
        didSet {
            defaults.set(fontSize, forKey: Self.fontSizeKey)
            for session in sessions {
                session.surface.fontSize = fontSize
            }
        }
    }

    /// Kept locally with the terminal size, independent of cloud sync.
    var appearance: AppAppearance {
        didSet { defaults.set(appearance.rawValue, forKey: Self.appearanceKey) }
    }

    /// The desktop's default text size and range.
    static let defaultFontSize = 13.0
    static let fontSizes = 10.0...28.0
    private static let fontSizeKey = "terminalFontSize"
    private static let appearanceKey = "appAppearance"
    private static let sideToolOrderKey = "sideToolOrder"
    private static let hiddenSideToolsKey = "hiddenSideTools"
    @ObservationIgnored private let defaults: UserDefaults

    init(
        core: Core, deviceName: String, defaults: UserDefaults = .standard,
        purchases: PurchaseModel = PurchaseModel(), ads: AdsModel = AdsModel()
    ) {
        self.purchases = purchases
        self.ads = ads
        self.core = core
        self.defaults = defaults
        appearance = defaults.string(forKey: Self.appearanceKey).flatMap(AppAppearance.init(rawValue:)) ?? .system
        let saved = defaults.double(forKey: Self.fontSizeKey)
        fontSize = Self.fontSizes.contains(saved) ? saved : Self.defaultFontSize
        toolOrder = defaults.stringArray(forKey: Self.sideToolOrderKey) ?? []
        hiddenTools = defaults.stringArray(forKey: Self.hiddenSideToolsKey).map(Set.init) ?? SideTool.hiddenAtFirst
        hosts = HostsModel(store: core.store())
        let snippets = SnippetsModel(store: hosts.store)
        self.snippets = snippets
        sync = SyncModel(service: core.sync(), deviceName: deviceName)
        let status = StatusModel(core: core, hosts: hosts, defaults: defaults)
        self.status = status
        let assistant = AssistantModel(core: core, store: hosts.store, defaults: defaults)
        self.assistant = assistant
        hosts.onChange = { [sync, status, assistant, snippets] in
            sync.storeChanged()
            status.hostsChanged()
            assistant.reload()
            snippets.reload()
        }
        if !status.shownHosts.isEmpty {
            tab = .status
        }
        assistant.onConversationDeleted = { [weak self] id in
            for session in self?.sessions ?? [] {
                session.assistant?.conversationGone(id)
            }
        }
    }

    /// Opens the core on the app's data folder and keychain.
    static func open() throws -> AppModel {
        LocalFolders.clearLeftovers()
        let deviceName = UIDevice.current.name
        let config = CoreConfig(
            dataDir: DataFolder.url.path,
            deviceName: deviceName,
            platform: "ios",
            appVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString")
                as? String ?? "0"
        )
        return AppModel(
            core: try Core(config: config, keychain: AppKeychain()), deviceName: deviceName)
    }

    /// Opens a terminal on `host` and shows it. Only SSH connects here: a
    /// Telnet host fails with `StoreError.NotSsh`.
    func connect(_ host: Host) throws {
        guard host.isSsh else {
            throw StoreError.NotSsh
        }
        let session = TerminalSession(host: host, core: core, fontSize: fontSize)
        session.onClose = { [weak self, weak session] in
            if let self, let session {
                close(session)
            }
        }
        sessions.append(session)
        shownSession = session
        session.start()
    }

    /// The host a terminal is wanted on that has some open already, until the
    /// user chose one of them or another.
    var askingToOpen: Host?

    /// The terminals open on `host`, the disconnected ones too, in the list's
    /// order.
    func sessions(on host: Host) -> [TerminalSession] {
        sessions.filter { $0.host.id == host.id }
    }

    /// Opens a terminal on `host`, as a tap on it in the hosts does. One with
    /// terminals open already asks first, through `askingToOpen`.
    func openTerminal(on host: Host) throws {
        if host.isSsh, !sessions(on: host).isEmpty {
            askingToOpen = host
        } else {
            try connect(host)
        }
    }

    /// The app came back to the foreground: the connections may have died
    /// while it was away, and sync may be due.
    func cameForward() {
        Task {
            await purchases.refresh()
            await ads.cameForward()
        }
        for session in sessions {
            Task {
                await session.checkAlive()
            }
        }
        sync.cameForward()
        status.cameForward()
    }

    /// The app is going to the background, where iOS soon suspends it.
    func wentToBackground() {
        sync.goingToBackground()
        status.wentToBackground()
    }

    /// Whether a command may show the host list or the settings now: not
    /// under the terminal over a narrow window, nor behind what a login asks.
    var canPresent: Bool {
        sessionAsking == nil && (isWide || !terminalPresented)
    }

    /// Shows the host list, and has it do `request`: ⌘N, ⌘⇧N, ⌘K.
    func request(_ request: HostListRequest) {
        guard canPresent else {
            return
        }
        tab = .hosts
        hostListRequest = request
    }

    /// ⌘,: the settings' page or tab.
    func openSettings() {
        guard canPresent else {
            return
        }
        tab = .settings
    }

    /// Goes to `route` of the settings, `nil` for them alone, and does
    /// `then`; from the form open in them if there is one, which may ask
    /// first.
    func openSettings(_ route: SettingsRoute?, then: @escaping () -> Void = {}) {
        tab = .settings
        settingsForms.leave {
            self.settingsRoute = route
            then()
        }
    }

    /// 去除广告 under an ad: the settings, where the purchase is.
    func openAdSettings() {
        guard canPresent else { return }
        openSettings(isWide ? .ads : nil)
    }

    /// Shows what `host` is on a wide window's hosts, as from the credential
    /// it uses.
    func showHost(_ host: Host) {
        tab = .hosts
        hostListState.forms.leave { self.hostListState.chosen = host.id }
    }

    /// ⌘B: only a wide window has the sidebar.
    func toggleSidebar() {
        if isWide {
            expandSidebar(sidebar != .full)
        }
    }

    /// 连接其他主机: the hosts, out from under a narrow window's terminal.
    func showHosts() {
        if !isWide {
            hideTerminal()
        }
        tab = .hosts
    }

    /// The terminal bar's 工具 and ⌘⌥B: the tools of the terminal shown put
    /// away, or shown on the one its host showed last, else the first offered.
    func toggleSideTools() {
        guard terminalShown else {
            return
        }
        if sideTool != nil {
            sideTool = nil
            return
        }
        let shown = sideToolsShown
        let last = shownSession.flatMap { lastSideTools[$0.host.id] }
        sideTool = last.flatMap { shown.contains($0) ? $0 : nil } ?? shown.first
    }

    /// The AI 助手 settings, as the panel beside a terminal opens them to
    /// set it up: a narrow window puts the terminal away first.
    func openAssistantSettings() {
        if !isWide {
            hideTerminal()
        }
        openSettings(.assistant)
    }

    /// ⌘W: closes the terminal in sight, not one put away or behind
    /// another page of a wide window.
    func closeShown() {
        if let shownSession, terminalShown {
            close(shownSession)
        }
    }

    /// ⌘= / ⌘- / ⌘0: a point bigger or smaller, within the range, or back
    /// to the default.
    func biggerText() {
        fontSize = min(fontSize + 1, Self.fontSizes.upperBound)
    }

    func smallerText() {
        fontSize = max(fontSize - 1, Self.fontSizes.lowerBound)
    }

    func defaultText() {
        fontSize = Self.defaultFontSize
    }

    /// Opens the sync page on what sync waits for the user to settle.
    func reviewSync() {
        openSettings(.sync) { self.sync.reviewRequested = true }
    }

    /// Ends `session` and forgets it. Closing the terminal shown goes back
    /// to the list, in either layout.
    func close(_ session: TerminalSession) {
        guard let index = sessions.firstIndex(where: { $0 === session }) else {
            return
        }
        end(session)
        sessions.remove(at: index)
        if shownSession === session {
            shownSession = nil
        }
    }

    /// Shows the `number`th terminal, from 1: ⌘1 to ⌘8 go to that one and
    /// ⌘9 to the last, as in a browser. One that is not there does nothing.
    func selectTerminal(_ number: Int) {
        if number == 9 {
            shownSession = sessions.last ?? shownSession
        } else if sessions.indices.contains(number - 1) {
            shownSession = sessions[number - 1]
        } else {
            return
        }
        terminalsForward()
    }

    /// Shows the next terminal, round to the first.
    func selectNext() {
        step(by: 1)
    }

    /// Shows the previous terminal, round to the last.
    func selectPrevious() {
        step(by: -1)
    }

    private func step(by offset: Int) {
        guard !sessions.isEmpty else {
            return
        }
        defer { terminalsForward() }
        guard let index = sessions.firstIndex(where: { $0 === shownSession }) else {
            shownSession = offset > 0 ? sessions.first : sessions.last
            return
        }
        let count = sessions.count
        shownSession = sessions[(index + offset + count) % count]
    }

    /// A terminal chosen is shown, even the one chosen already: over a
    /// narrow window's tabs, on a wide window's terminals' page.
    private func terminalsForward() {
        guard shownSession != nil else { return }
        terminalPresented = true
        if isWide {
            tab = .terminals
        }
    }

    private func end(_ session: TerminalSession) {
        session.files?.end()
        session.assistant?.end()
        session.disconnect()
    }
}

/// Where the core keeps its data: Application Support/ShellRS.
enum DataFolder {
    static var url: URL {
        URL.applicationSupportDirectory.appending(path: "ShellRS", directoryHint: .isDirectory)
    }
}
