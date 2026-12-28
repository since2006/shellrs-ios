import Foundation
import Observation
import ShellRSCore

/// The host form: a new host, or a saved one's changes, as typed so far.
@Observable
final class HostForm: OpenForm {
    enum Subject {
        /// In the group given, or at the top.
        case new(group: UInt64?)
        case edit(Host)
    }

    enum Kind: CaseIterable {
        case ssh
        case telnet

        fileprivate var usualPort: String { self == .ssh ? "22" : "23" }
    }

    /// How the host logs in. A Telnet host's automatic login is off with
    /// `.noPassword`.
    enum Auth {
        case password
        case noPassword
        case credential
    }

    enum RouteKind {
        case direct
        case jump
        case proxy
        /// The desktop's: a phone keeps one a host has, and offers none to a
        /// host without.
        case proxyCommand
    }

    /// What can be wrong, in the order of the page.
    enum Field: CaseIterable {
        case address
        case port
        case credential
        case jumps
        case proxyAddress
        case proxyPort
        case proxyUser
        case proxyCommand
    }

    /// One of the jump hosts: a deleted one has no host any more, and there
    /// may be two of those.
    struct Jump: Identifiable {
        let id = UUID()
        let host: UInt64?
    }

    /// The one edited; `nil` for a new one.
    let host: Host?
    private let model: AppModel

    var name = ""
    private(set) var kind = Kind.ssh
    var address = ""
    var port = Kind.ssh.usualPort
    var user = ""
    var auth = Auth.password
    var credential: UInt64?
    var password = ""
    /// The password as saved, to tell whether it was changed.
    private var savedPassword: String?
    var userPrompt = ""
    var passwordPrompt = ""
    var routeKind = RouteKind.direct
    /// The routes offered: a proxy command only where the host had one when
    /// the form opened.
    let routes: [RouteKind]
    var jumps: [Jump] = []
    var proxyKind = ProxyKind.socks5
    var proxyAddress = ""
    var proxyPort = ""
    var proxyUser = ""
    var proxyPassword = ""
    private var savedProxyPassword: String?
    var proxyCommand = ""
    var group: UInt64?
    var notes = ""
    private let wasOnStatus: Bool
    /// Whether 状态 shows the host: this device's own, changed once the host
    /// is saved.
    var onStatus: Bool

    /// 测试连接: logs in with what the form holds, saving nothing.
    let test = ConnectionTest()
    @ObservationIgnored private(set) lazy var checks = FormChecks(
        Field.allCases,
        blank: { [unowned self] in $0 == .address && trimmed(address).isEmpty },
        problem: { [unowned self] in problem($0) })
    @ObservationIgnored private var opened: Holds?

    init(_ model: AppModel, _ subject: Subject) {
        self.model = model
        var routes: [RouteKind] = [.direct, .jump, .proxy]
        switch subject {
        case .new(let group):
            host = nil
            wasOnStatus = false
            self.group = group
        case .edit(let host):
            self.host = host
            wasOnStatus = model.status.isShown(host)
            if case .proxyCommand = host.route {
                routes.append(.proxyCommand)
            }
        }
        self.routes = routes
        onStatus = wasOnStatus
        super.init()
        if let host {
            fill(host)
        }
        opened = holds
        if let host {
            Task { await loadSecrets(host) }
        }
    }

    private func fill(_ host: Host) {
        name = host.name
        address = host.address
        port = String(host.port)
        user = host.user
        group = host.group
        notes = host.notes
        if case .telnet(let user, let password) = host.protocol {
            kind = .telnet
            userPrompt = user
            passwordPrompt = password
        }
        switch host.auth {
        case .password:
            auth = .password
        case .noPassword:
            auth = .noPassword
        case .credential(let id):
            auth = .credential
            credential = id
        }
        switch host.route {
        case .direct:
            break
        case .jump(let hosts):
            routeKind = .jump
            jumps = hosts.map { Jump(host: $0) }
        case .proxy(let proxy):
            routeKind = .proxy
            proxyKind = proxy.kind
            proxyAddress = proxy.host
            proxyPort = String(proxy.port)
            proxyUser = proxy.user ?? ""
        case .proxyCommand(let command):
            routeKind = .proxyCommand
            proxyCommand = command
        }
    }

    private func loadSecrets(_ host: Host) async {
        if case .password = host.auth {
            savedPassword = await model.hosts.savedSecret(.hostPassword(host: host.id))
            // Unless something is typed by then.
            if password.isEmpty { password = savedPassword ?? "" }
        }
        if case .proxy = host.route {
            savedProxyPassword = await model.hosts.savedSecret(.proxyPassword(host: host.id))
            if proxyPassword.isEmpty { proxyPassword = savedProxyPassword ?? "" }
        }
    }

    private struct Holds: Equatable {
        let draft: HostDraft
        let auth: Auth
        let onStatus: Bool
    }

    private var holds: Holds { Holds(draft: draft, auth: auth, onStatus: onStatus) }

    override var changed: Bool {
        holds != opened || password != (savedPassword ?? "")
            || proxyPassword != (savedProxyPassword ?? "")
    }

    override func end() {
        test.stop()
    }

    /// The other protocol: its usual port follows, and a credential it cannot
    /// log in with goes.
    func become(_ kind: Kind) {
        if port == self.kind.usualPort {
            port = kind.usualPort
        }
        self.kind = kind
        if let chosen = credential.flatMap(model.hosts.credential), !credentials.contains(chosen) {
            credential = nil
        }
    }

    /// The credentials the host can log in with: a Telnet host types only a
    /// password.
    var credentials: [Credential] {
        model.hosts.credentials.filter { kind == .ssh || $0.kind == .password }
    }

    /// The SSH hosts the route can go through next: not this one, nor one it
    /// already goes through.
    var jumpsToAdd: [Host] {
        model.hosts.hosts.filter { host in
            host.isSsh && host.id != self.host?.id && !jumps.contains { $0.host == host.id }
        }
    }

    /// The host as the form has it; its passwords go apart.
    private var draft: HostDraft {
        HostDraft(
            name: trimmed(name),
            protocol: kind == .ssh
                ? .ssh
                : .telnet(userPrompt: trimmed(userPrompt), passwordPrompt: trimmed(passwordPrompt)),
            address: trimmed(address),
            port: number(port),
            user: trimmed(user),
            auth: hostAuth,
            route: hostRoute,
            group: group,
            notes: trimmed(notes))
    }

    private var hostAuth: HostAuth {
        switch auth {
        case .password: .password
        case .noPassword: .noPassword
        case .credential: credential.map { .credential(id: $0) } ?? .password
        }
    }

    private var hostRoute: HostRoute {
        switch routeKind {
        case .direct:
            .direct
        case .jump:
            .jump(hosts: jumps.map(\.host))
        case .proxyCommand:
            .proxyCommand(command: trimmed(proxyCommand))
        case .proxy:
            .proxy(
                proxy: HostProxy(
                    kind: proxyKind, host: trimmed(proxyAddress), port: number(proxyPort),
                    user: Optional(trimmed(proxyUser)).nonBlank))
        }
    }

    /// What the form logs in with: a change to any of it makes the last
    /// test's outcome stale.
    var loginFields: [String] {
        [
            "\(kind)", address, port, user, "\(auth)", credential.map(String.init) ?? "",
            password, "\(routeKind)", jumps.map(\.id.uuidString).joined(),
            "\(proxyKind)", proxyAddress, proxyPort, proxyUser, proxyPassword,
        ]
    }

    /// Who the test logs in as, and where.
    var login: String {
        [user, address].map(trimmed).filter { !$0.isEmpty }.joined(separator: "@")
    }

    private func problem(_ field: Field) -> String? {
        let proxied = routeKind == .proxy
        switch field {
        case .address:
            return trimmed(address).isEmpty ? Describe.host(.address) : nil
        case .port:
            return number(port) == 0 ? Describe.host(.port) : nil
        case .credential:
            return auth == .credential && credential == nil ? String(localized: "请选择凭据") : nil
        case .jumps:
            guard routeKind == .jump else { return nil }
            if jumps.isEmpty { return Describe.host(.noJumpHosts) }
            return jumps.contains { $0.host.flatMap(model.hosts.host) == nil }
                ? Describe.host(.deletedJumpHost) : nil
        case .proxyAddress:
            return proxied && trimmed(proxyAddress).isEmpty ? Describe.host(.proxyAddress) : nil
        case .proxyPort:
            return proxied && number(proxyPort) == 0 ? Describe.host(.proxyPort) : nil
        case .proxyUser:
            return proxied && trimmed(proxyUser).isEmpty && !proxyPassword.isEmpty
                ? String(localized: "填写代理密码时请同时填写用户名") : nil
        case .proxyCommand:
            return routeKind == .proxyCommand && trimmed(proxyCommand).isEmpty
                ? Describe.host(.proxyCommand) : nil
        }
    }

    func runTest() {
        guard checks.pass() else { return }
        test.run(
            core: model.core, editing: host?.id, draft: draft,
            password: auth == .password && !password.isEmpty ? password : nil)
    }

    /// Saves the host, and then tells `done` which it is.
    func save(_ done: @escaping (UInt64) -> Void) {
        guard checks.pass() else { return }
        attempt(String(localized: "无法保存"), Describe.store) { [self] in
            let id = try await model.hosts.save(
                id: host?.id, draft: draft,
                password: change(password, saved: savedPassword, applies: auth == .password),
                proxyPassword: change(
                    proxyPassword, saved: savedProxyPassword,
                    applies: routeKind == .proxy && !trimmed(proxyUser).isEmpty))
            if onStatus != wasOnStatus, let host = model.hosts.host(id) {
                model.status.setShown(onStatus && host.isSsh, for: host)
            }
            done(id)
        }
    }

    private func number(_ port: String) -> UInt16 {
        UInt16(trimmed(port)) ?? 0
    }

    /// What saving does to a password the form showed as `saved`: an empty one
    /// is asked for at each connection.
    private func change(_ typed: String, saved: String?, applies: Bool) -> SecretChange {
        guard applies, typed != (saved ?? "") else { return .keep }
        return typed.isEmpty ? .clear : .set(value: typed)
    }
}

/// The group form: a new group, or a group's name and place.
@Observable
final class GroupForm: OpenForm {
    enum Subject {
        /// In the group given, or at the top.
        case new(parent: UInt64?)
        case edit(HostGroup)
    }

    enum Field: CaseIterable {
        case name
    }

    /// The one edited; `nil` for a new one.
    let group: HostGroup?
    private let model: AppModel
    var name = ""
    var parent: UInt64?
    @ObservationIgnored private var opened: GroupDraft?
    @ObservationIgnored private(set) lazy var checks = FormChecks(
        Field.allCases, blank: { [unowned self] _ in trimmed(name).isEmpty },
        problem: { [unowned self] _ in
            trimmed(name).isEmpty ? Describe.store(StoreError.GroupName) : nil
        })

    init(_ model: AppModel, _ subject: Subject) {
        self.model = model
        switch subject {
        case .new(let parent):
            group = nil
            self.parent = parent
        case .edit(let group):
            self.group = group
            name = group.name
            parent = group.parent
        }
        super.init()
        opened = draft
    }

    private var draft: GroupDraft { GroupDraft(name: trimmed(name), parent: parent) }

    override var changed: Bool { draft != opened }

    func save(_ done: () -> Void) {
        guard checks.pass() else { return }
        do {
            _ = try model.hosts.saveGroup(id: group?.id, draft: draft)
            done()
        } catch {
            trouble = Trouble(title: String(localized: "无法保存"), reason: Describe.store(error))
        }
    }
}

/// `text` without the spaces and lines around it, as a form saves it.
func trimmed(_ text: String) -> String {
    text.trimmingCharacters(in: .whitespacesAndNewlines)
}
