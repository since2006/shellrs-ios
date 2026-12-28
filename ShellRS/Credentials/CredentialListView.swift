import ShellRSCore
import SwiftUI
import UIKit

/// What can be done with a credential.
private struct CredentialActions {
    /// A tap on the row: its form, or on a wide window its details.
    let open: (Credential) -> Void
    let edit: (Credential) -> Void
    let copyPublicKey: (Credential) -> Void
    /// Asks first.
    let delete: (Credential) -> Void
    let new: (_ generate: Bool) -> Void

    /// What a credential held offers.
    func menu(_ credential: Credential) -> [MenuItem] {
        var items = [
            MenuItem(String(localized: "编辑凭据…"), .pencil) { edit(credential) }
        ]
        if credential.kind == .key {
            items.append(MenuItem(String(localized: "复制公钥"), .copy) { copyPublicKey(credential) })
        }
        return items + [
            .rule, MenuItem(String(localized: "删除"), .trash, danger: true) { delete(credential) },
        ]
    }
}

/// 凭据: the saved credentials, a username with a password or a private key
/// that several hosts share. A tap edits one; a wide window shows what it is
/// beside the list, or in its place where the two do not fit. Over a narrow
/// window's settings, it goes back to them with `back`.
struct CredentialsPage: View {
    var back: (() -> Void)?
    @Environment(AppModel.self) private var model
    @Environment(\.wideWindow) private var wide

    var body: some View {
        Group {
            if wide {
                columns
            } else {
                CredentialColumn(shown: nil, actions: actions, back: back)
            }
        }
        .prompts(question)
    }

    /// The list with what is chosen in it, or the form open for it.
    private var columns: some View {
        let state = model.credentialListState
        let picked = state.chosen.flatMap(model.hosts.credential)
        let width = model.listBesideDetail
        let shown = width == nil ? picked : picked ?? model.hosts.credentials.first
        let open = state.forms.form as? CredentialForm
        let marked = open == nil ? shown : open?.credential
        return ListAndDetail(beside: width) {
            CredentialColumn(shown: width == nil ? nil : marked?.id, actions: actions)
        } detail: {
            if let open {
                CredentialEditor(slot: state.forms, form: open, place: .pane) { state.chosen = $0 }
                    .id(ObjectIdentifier(open))
            } else if let shown {
                CredentialDetail(
                    credential: shown, actions: actions,
                    back: width == nil ? { state.chosen = nil } : nil
                )
                // Another one's is read from its top.
                .id(shown.id)
            }
        }
    }

    private var actions: CredentialActions {
        let state = model.credentialListState
        let edit = { (credential: Credential) in
            state.forms.open(CredentialForm(model, .edit(credential)))
        }
        return CredentialActions(
            open: { credential in
                if wide {
                    state.forms.leave { state.chosen = credential.id }
                } else {
                    edit(credential)
                }
            },
            edit: edit,
            copyPublicKey: { credential in
                Task {
                    if let key = await model.hosts.store.publicKey(credential: credential.id) {
                        UIPasteboard.general.string = key
                    } else {
                        state.failure = String(localized: "这把私钥要口令才能读出公钥")
                    }
                }
            },
            delete: { state.deleting = $0 },
            new: { state.forms.open(CredentialForm(model, .new(generate: $0))) })
    }

    private var question: Question? {
        let state = model.credentialListState
        if let failure = state.failure {
            return .problem(String(localized: "出错了"), failure) { state.failure = nil }
        }
        return state.deleting.map { credential in
            Question(
                title: String(localized: "删除“\(credential.name)”？"),
                text: Describe.deleting(
                    credential, usedBy: model.hosts.hostsUsing(credential).count),
                answers: [
                    Question.Answer(String(localized: "删除"), .danger) {
                        state.deleting = nil
                        do {
                            try model.hosts.delete(credential)
                        } catch {
                            state.failure = Describe.store(error)
                        }
                    }
                ]
            ) { state.deleting = nil }
        }
    }
}

/// The list with its title, 新建 and search.
private struct CredentialColumn: View {
    /// The one whose details are beside the list.
    let shown: UInt64?
    let actions: CredentialActions
    var back: (() -> Void)?
    @Environment(AppModel.self) private var model
    @Environment(\.wideWindow) private var wide
    @FocusState private var finding: Bool
    @State private var scrolled = false

    private static let top = "top"

    var body: some View {
        @Bindable var state = model.credentialListState
        let all = model.hosts.credentials
        let found = all.filter { $0.matches(state.query) }
        VStack(spacing: 0) {
            PageHeader(
                String(localized: "凭据"), level: back == nil ? .pane : .under,
                lead: back.map { IconAction(.arrowLeft, String(localized: "返回"), action: $0) }
            ) {
                IconMenu(
                    icon: .plus, label: String(localized: "新建"),
                    size: wide ? Dimens.icon : Dimens.iconLg,
                    items: [
                        MenuItem(String(localized: "新建凭据…"), .keyRound) { actions.new(false) },
                        MenuItem(String(localized: "生成密钥…"), .dices) { actions.new(true) },
                    ])
            }
            if all.isEmpty {
                EmptyPage(
                    icon: .keyRound, title: String(localized: "还没有凭据"),
                    text: String(localized: "保存一套用户名和密码或私钥，让多台主机共用。")
                ) {
                    ActionButton(String(localized: "新建凭据")) { actions.new(false) }
                }
            } else {
                SearchField(
                    placeholder: String(localized: "搜索凭据"), query: $state.query, focused: $finding
                )
                .padding(.horizontal, Space.x16)
                .padding(.vertical, Space.x4)
                ScrollEdge(shown: scrolled)
                if found.isEmpty {
                    NothingFound(query: $state.query)
                } else {
                    list(found)
                }
            }
        }
        .background(Palette.bg)
    }

    private func list(_ found: [Credential]) -> some View {
        ScrollViewReader { place in
            List {
                Group {
                    Color.clear.frame(height: Space.x8).id(Self.top)
                    ForEach(found, id: \.id) { credential in
                        CredentialRow(
                            credential: credential, users: model.hosts.hostsUsing(credential).count,
                            here: credential.id == shown, actions: actions)
                    }
                    Hint(String(localized: "用户名和密码或私钥，多台主机可以共用。"))
                        .padding(.horizontal, Space.x20)
                        .padding(.vertical, Space.x12)
                }
                .listRowInsets(EdgeInsets())
                .listRowSeparator(.hidden)
                .listRowBackground(Palette.bg)
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
            .scrollDismissesKeyboard(.immediately)
            .onLeavingTop { scrolled = $0 }
            .onTabAgain { place.scrollTo(Self.top, anchor: .top) }
        }
    }
}

/// A credential: what it is, who logs in with it and on how many hosts. Held,
/// or swiped, for the rest.
private struct CredentialRow: View {
    let credential: Credential
    let users: Int
    let here: Bool
    let actions: CredentialActions

    var body: some View {
        HoldButton(
            source: "credential \(credential.id)", resting: here ? Palette.selected : .clear
        ) {
            actions.menu(credential)
        } action: {
            actions.open(credential)
        } content: {
            HStack(spacing: Space.x12) {
                LucideIcon(credential.kind.icon)
                VStack(alignment: .leading, spacing: Space.x2) {
                    HStack(spacing: Space.x6) {
                        Text(verbatim: credential.name).type(.item)
                        if here {
                            Cursor()
                        }
                    }
                    Text(verbatim: credential.summary).type(.note, Palette.textMuted)
                }
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
                if users > 0 {
                    Text("\(users) 台")
                        .type(.note, Palette.textMuted)
                        .fixedSize()
                }
            }
            .padding(.horizontal, Space.x12)
            .padding(.vertical, Space.x6)
            .frame(minHeight: Dimens.row)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(here ? .isSelected : [])
        .inTree(0)
        .swipeActions {
            SwipeAction("删除", .trash, Palette.dangerFill) { actions.delete(credential) }
        }
        .swipeActions(edge: .leading) {
            SwipeAction("编辑", .pencil, Palette.control) { actions.edit(credential) }
        }
    }
}

/// What a credential is, beside the list on a wide window: the login, its
/// public key, and the hosts that use it.
private struct CredentialDetail: View {
    let credential: Credential
    let actions: CredentialActions
    let back: (() -> Void)?
    @Environment(AppModel.self) private var model
    /// Whether its password or passphrase is kept, once known.
    @State private var kept: Bool?
    @State private var publicKey: String?

    var body: some View {
        DetailPage(credential.name, note: credential.kind.about, back: back) {
            FormSection(String(localized: "登录")) {
                CardColumn {
                    FactRow(String(localized: "用户名"), credential.user, mono: true)
                    if let algorithm = publicKey.flatMap(Self.algorithm) {
                        CardLine()
                        FactRow(String(localized: "算法"), algorithm)
                    }
                    if let kept, credential.kind != .agent {
                        CardLine()
                        FactRow(
                            credential.kind == .key
                                ? String(localized: "私钥口令") : String(localized: "密码"),
                            kept ? String(localized: "已保存") : String(localized: "未保存"))
                    }
                }
            }
            if let publicKey {
                FormSection(
                    String(localized: "公钥"), note: String(localized: "把公钥加到主机上，才能用这把私钥登录。")
                ) {
                    PublicKey(key: publicKey)
                }
            }
            users
            CardColumn {
                ActionRow(String(localized: "删除凭据…"), danger: true) { actions.delete(credential) }
            }
        } actions: {
            ActionButton(String(localized: "编辑"), kind: .secondary) { actions.edit(credential) }
        }
        .task(id: credential) { await load() }
    }

    @ViewBuilder private var users: some View {
        let hosts = model.hosts.hostsUsing(credential).compactMap(model.hosts.host)
        if !hosts.isEmpty {
            FormSection(String(localized: "在用它的主机 \(hosts.count)")) {
                CardColumn {
                    ForEach(Array(hosts.enumerated()), id: \.element.id) { index, host in
                        if index > 0 { CardLine() }
                        PressRow {
                            model.showHost(host)
                        } content: {
                            HostMark(host: host, size: 28)
                            Text(host.title)
                                .type(.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text(verbatim: host.login)
                                .type(.data, Palette.textMuted)
                        }
                        .lineLimit(1)
                    }
                }
            }
        }
    }

    private func load() async {
        // Only whether there is one: it is shown in the form.
        let secret: String? =
            switch credential.kind {
            case .password:
                await model.hosts.savedSecret(.credentialPassword(credential: credential.id))
            case .key:
                await model.hosts.savedSecret(.passphrase(credential: credential.id))
            case .agent: nil
            }
        kept = secret?.isEmpty == false
        publicKey =
            credential.kind == .key
            ? await model.hosts.store.publicKey(credential: credential.id) : nil
    }

    /// What kind of key a line of authorized_keys is of, as people call it;
    /// `nil` for one of no name here.
    private static func algorithm(_ publicKey: String) -> String? {
        switch publicKey.split(separator: " ").first {
        case "ssh-ed25519": "Ed25519"
        case "ssh-rsa": "RSA"
        case "ecdsa-sha2-nistp256", "ecdsa-sha2-nistp384", "ecdsa-sha2-nistp521": "ECDSA"
        default: nil
        }
    }
}

extension Credential {
    /// Whether what was typed in the search field finds it: in its name,
    /// user or kind, ignoring case, as on the desktop.
    func matches(_ query: String) -> Bool {
        let query = query.trimmingCharacters(in: .whitespaces).lowercased()
        return query.isEmpty
            || [name, user, kind.label].contains { $0.lowercased().contains(query) }
    }
}

extension CredentialKind {
    fileprivate var icon: Lucide {
        switch self {
        case .password: .lock
        case .key: .keyRound
        case .agent: .idCard
        }
    }

    /// In a line, under its name.
    fileprivate var about: String {
        switch self {
        case .password: String(localized: "密码 · 由 ShellRS 保存")
        case .key: String(localized: "私钥 · 由 ShellRS 保存")
        case .agent: String(localized: "SSH Agent · 只能在电脑上用")
        }
    }
}
