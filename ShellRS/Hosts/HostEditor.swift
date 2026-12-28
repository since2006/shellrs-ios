import ShellRSCore
import SwiftUI

/// The host form's page: a new host, or a saved one's changes; `saved` hears
/// which it is.
struct HostEditor: View {
    let slot: FormSlot
    @Bindable var form: HostForm
    let place: FormPlace
    let saved: (UInt64) -> Void
    @Environment(AppModel.self) private var model

    var body: some View {
        FormPage(
            slot, form, place,
            form.host == nil ? String(localized: "新建主机") : String(localized: "编辑主机"),
            save: {
                form.save { id in
                    slot.close(form)
                    saved(id)
                }
            }
        ) {
            basics
            if form.kind == .ssh {
                FormSection(
                    note: String(localized: "在「状态」页查看这台主机的 CPU、内存、网络和磁盘，只支持 Linux 主机。只保存在这台设备上，不同步。")
                ) {
                    CardColumn {
                        SwitchRow(String(localized: "在状态页面中显示"), on: $form.onStatus)
                    }
                }
            }
            FormSection(
                String(localized: "登录"), named: form.kind == .ssh && form.auth != .credential
            ) {
                switch form.kind {
                case .ssh: sshLogin
                case .telnet: telnetLogin
                }
            }
            route
            FormSection(
                note: form.host != nil ? String(localized: "已打开的连接不受影响，下次连接时使用新的设置。") : nil
            ) {
                if form.kind == .ssh {
                    HostTest(form: form)
                }
            }
        }
        // What was tried is not what the form holds any more.
        .onChange(of: form.loginFields) { form.test.reset() }
        .asksLogin(form.test.prompt, form.login, over: place == .pane) { form.test.answer($0) }
    }

    @ViewBuilder private var basics: some View {
        FormSection(String(localized: "基本"), named: true) {
            FormField(
                label: String(localized: "名称"), text: $form.name,
                placeholder: String(localized: "可选，默认用地址"))
            Segments(
                HostForm.Kind.allCases,
                chosen: Binding(get: { form.kind }, set: { form.become($0) })
            ) { $0 == .ssh ? "SSH" : "Telnet" }
            AddressFields(
                label: String(localized: "地址"), placeholder: String(localized: "主机名或 IP 地址"),
                address: $form.address, port: $form.port,
                addressCheck: form.checks.on(.address), portCheck: form.checks.on(.port))
            if form.kind == .telnet {
                Notice(String(localized: "Telnet 主机暂时只能在电脑上连接。"), .warn)
            }
            let groups = HostTree.groupOptions(model.hosts.groups)
            SelectField(
                label: String(localized: "分组"), values: [nil] + groups.map { Optional($0.id) },
                chosen: form.group
            ) { id in
                groups.first { $0.id == id }?.path ?? String(localized: "（无分组）")
            } choose: {
                form.group = $0
            }
            FormField(
                label: String(localized: "备注"), text: $form.notes,
                placeholder: String(localized: "可选"), lines: 2)
        }
    }

    // MARK: Logging in

    @ViewBuilder private var sshLogin: some View {
        if form.auth != .credential {
            FormField(
                label: String(localized: "用户名"), text: $form.user, kind: .plain,
                placeholder: "root", content: .username)
        }
        Segments([.password, .credential, .noPassword], chosen: $form.auth) {
            switch $0 {
            case .password: String(localized: "密码")
            case .credential: String(localized: "使用凭据")
            case .noPassword: String(localized: "无密码")
            }
        }
        switch form.auth {
        case .password:
            FormField(
                label: String(localized: "密码"), text: $form.password, kind: .secret,
                placeholder: String(localized: "留空则每次连接时询问"),
                note: String(localized: "密码保存在系统钥匙串，不会写入 ShellRS 的数据库。"), content: .password)
        case .credential:
            credential
        case .noPassword:
            Hint(String(localized: "只尝试服务器免认证，不询问密码；要用私钥请改用「使用凭据」。"))
        }
    }

    /// A Telnet host's automatic login: the user and password, typed here or
    /// a credential's, and the prompts it answers.
    @ViewBuilder private var telnetLogin: some View {
        CardColumn {
            SwitchRow(
                String(localized: "Telnet 自动登录"),
                on: Binding(
                    get: { form.auth != .noPassword },
                    set: { form.auth = $0 ? .password : .noPassword }))
        }
        if form.auth != .noPassword {
            Segments([.password, .credential], chosen: $form.auth) {
                $0 == .password ? String(localized: "手动输入") : String(localized: "使用凭据")
            }
            if form.auth == .password {
                FormField(
                    label: String(localized: "用户名"), text: $form.user, kind: .plain,
                    placeholder: String(localized: "可选"), content: .username)
                FormField(
                    label: String(localized: "密码"), text: $form.password, kind: .secret,
                    placeholder: String(localized: "可选，留空则连接后自己输入"), content: .password)
            } else {
                credential
            }
            FormField(
                label: String(localized: "用户名提示文本"), text: $form.userPrompt, kind: .plain,
                placeholder: "login:")
            FormField(
                label: String(localized: "密码提示文本"), text: $form.passwordPrompt, kind: .plain,
                placeholder: "Password:",
                note: String(localized: "留空使用常见提示，匹配时忽略大小写。用户名可留空以支持仅密码登录。"))
        }
    }

    /// The credential the host logs in with, and what that comes to.
    private var credential: some View {
        let options = form.credentials
        return SelectField(
            label: String(localized: "凭据"), values: options.map { Optional($0.id) },
            chosen: form.credential, placeholder: String(localized: "请选择凭据"),
            error: form.checks.of(.credential), note: credentialNote(options)
        ) { id in
            options.first { $0.id == id }.map {
                String(localized: "\($0.name)（\($0.summary)）")
            } ?? ""
        } choose: {
            form.credential = $0
        }
        .disabled(options.isEmpty)
        .wanted(by: form.checks.on(.credential))
    }

    private func credentialNote(_ options: [Credential]) -> String? {
        if let chosen = form.credential.flatMap(model.hosts.credential) {
            return switch chosen.kind {
            case .password: String(localized: "以 \(chosen.user) 登录，使用凭据保存的密码")
            case .key: String(localized: "以 \(chosen.user) 登录，使用 ShellRS 保存的私钥")
            case .agent: String(localized: "手机上没有 SSH Agent，请改用密钥凭据")
            }
        }
        guard options.isEmpty else { return nil }
        return form.kind == .ssh
            ? String(localized: "还没有凭据，可在「设置 › 凭据」新建")
            : String(localized: "还没有密码凭据，可在「设置 › 凭据」新建")
    }

    // MARK: Route

    @ViewBuilder private var route: some View {
        FormSection(String(localized: "连接方式")) {
            Segments(form.routes, chosen: $form.routeKind) {
                switch $0 {
                case .direct: String(localized: "直接连接")
                case .jump: String(localized: "SSH 跳板")
                case .proxy: String(localized: "代理连接")
                case .proxyCommand: String(localized: "代理命令")
                }
            }
            switch form.routeKind {
            case .direct:
                EmptyView()
            case .jump:
                Jumps(form: form)
            case .proxy:
                proxy
            case .proxyCommand:
                FormField(
                    label: String(localized: "命令"), text: $form.proxyCommand, kind: .plain,
                    mono: true, lines: 2, check: form.checks.on(.proxyCommand),
                    note: String(
                        localized:
                            "同 OpenSSH 的 ProxyCommand，在电脑上设置。手机上不能运行代理命令，这台主机只能在电脑上连接。"))
            }
        }
    }

    @ViewBuilder private var proxy: some View {
        Segments([.http, .socks5], chosen: $form.proxyKind) {
            $0 == .http ? String(localized: "HTTP 代理") : String(localized: "SOCKS5 代理")
        }
        AddressFields(
            label: String(localized: "代理地址"), placeholder: String(localized: "例如 127.0.0.1"),
            address: $form.proxyAddress, port: $form.proxyPort,
            addressCheck: form.checks.on(.proxyAddress), portCheck: form.checks.on(.proxyPort))
        FormField(
            label: String(localized: "用户名"), text: $form.proxyUser, kind: .plain,
            placeholder: String(localized: "可选"), check: form.checks.on(.proxyUser))
        FormField(
            label: String(localized: "密码"), text: $form.proxyPassword, kind: .secret,
            placeholder: String(localized: "可选"),
            note: String(localized: "目标地址由代理服务器解析；代理不需要认证时，用户名和密码留空。"))
    }
}

/// An address and its port beside it, what is wrong with either under both:
/// beside it a port's has no room.
private struct AddressFields: View {
    let label: String
    let placeholder: String
    @Binding var address: String
    @Binding var port: String
    let addressCheck: FieldCheck
    let portCheck: FieldCheck

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x6) {
            FieldPair {
                FormField(
                    label: label, text: $address, kind: .address, placeholder: placeholder,
                    check: addressCheck, saysError: false, content: .URL)
            } second: {
                FormField(
                    label: String(localized: "端口"), text: $port, kind: .number, check: portCheck,
                    saysError: false)
            }
            ForEach([addressCheck.error, portCheck.error].compactMap(\.self), id: \.self) {
                Notice($0, .bad)
            }
        }
    }
}

/// The jump hosts in order, each dragged to its place and removed, and those
/// that can be added.
private struct Jumps: View {
    let form: HostForm
    @Environment(AppModel.self) private var model
    @Environment(Floating.self) private var floating
    @Environment(\.colorScheme) private var scheme
    @State private var frame = CGRect.zero

    var body: some View {
        let candidates = form.jumpsToAdd
        VStack(alignment: .leading, spacing: Space.x6) {
            CardColumn {
                ReorderRows(items: form.jumps) { from, to in
                    form.jumps.insert(form.jumps.remove(at: from), at: to)
                } row: { index, jump, handle in
                    JumpRow(host: jump.host.flatMap(model.hosts.host), handle: handle) {
                        form.jumps.removeAll { $0.id == jump.id }
                    }
                }
                ActionRow(String(localized: "添加跳板主机"), icon: .plus) {
                    floating.show(
                        candidates.map(item), at: .below(frame), width: min(frame.width, 360),
                        scheme: scheme)
                }
                .disabled(candidates.isEmpty)
                .onGeometryChange(for: CGRect.self) {
                    $0.frame(in: .global)
                } action: {
                    frame = $0
                }
            }
            if let wrong = form.checks.of(.jumps) {
                Notice(wrong, .bad)
            } else {
                Hint(note(candidates))
            }
        }
        .wanted(by: form.checks.on(.jumps))
    }

    private func item(_ host: Host) -> MenuItem {
        MenuItem(host.title) {
            form.jumps.append(HostForm.Jump(host: host.id))
        } row: {
            HStack(spacing: Space.x12) {
                HostMark(host: host, size: 28)
                HostWords(host: host)
            }
            .padding(.vertical, Space.x8)
            .accessibilityElement(children: .combine)
        }
    }

    private func note(_ candidates: [Host]) -> String {
        !candidates.isEmpty
            ? String(localized: "依次经过跳板主机连接到当前主机，可添加多台。")
            : form.jumps.isEmpty
                ? String(localized: "还没有其他主机可做跳板") : String(localized: "其他主机都已添加")
    }
}

/// One of the jump hosts; one no longer there says so.
private struct JumpRow: View {
    let host: Host?
    let handle: DragHandle
    let remove: () -> Void

    var body: some View {
        HStack(spacing: Space.x12) {
            handle
            if let host {
                HostMark(host: host, size: 28)
                HostWords(host: host)
            } else {
                Text("已删除的主机")
                    .type(.body, Palette.danger)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            IconAction(.x, String(localized: "移除"), size: Dimens.icon, action: remove)
        }
        .padding(.leading, Space.x12)
        .padding(.trailing, Space.x4)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.row)
    }
}

private struct HostWords: View {
    let host: Host

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x2) {
            Text(host.title)
                .type(.body)
            Text(verbatim: host.login)
                .type(.data, Palette.textMuted)
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// 测试连接, as the desktop's host form has it: log in with what the form
/// holds, saving nothing.
private struct HostTest: View {
    let form: HostForm

    var body: some View {
        let test = form.test
        TryRow(
            label: String(localized: "测试连接"), icon: .squareTerminal,
            doing: test.running ? String(localized: "正在连接…") : nil, stop: test.stop
        ) {
            endTyping()
            form.runTest()
        } outcome: {
            switch test.outcome {
            case .connected(let latency)?:
                Notice(
                    latency.map { String(localized: "连接成功，延迟 \(String($0)) ms") }
                        ?? String(localized: "连接成功"), .good)
            case .failed(let reason)?:
                Notice(reason, .bad, copies: true)
            case nil:
                EmptyView()
            }
            Hint(String(localized: "用表单里现在的设置登录一次，不保存主机。"))
        }
    }
}

/// The group form's page: a new group, or a group's name and place.
struct GroupEditor: View {
    let slot: FormSlot
    @Bindable var form: GroupForm
    let place: FormPlace
    @Environment(AppModel.self) private var model

    var body: some View {
        let save = { form.save { slot.close(form) } }
        FormPage(
            slot, form, place,
            form.group == nil ? String(localized: "新建分组") : String(localized: "重命名分组"),
            save: save
        ) {
            FormSection {
                FormField(
                    label: String(localized: "名称"), text: $form.name,
                    placeholder: String(localized: "例如 生产"), check: form.checks.on(.name),
                    done: save)
                let groups = HostTree.groupOptions(model.hosts.groups, excluding: form.group?.id)
                SelectField(
                    label: String(localized: "上级分组"), values: [nil] + groups.map { Optional($0.id) },
                    chosen: form.parent
                ) { id in
                    groups.first { $0.id == id }?.path ?? String(localized: "（顶层）")
                } choose: {
                    form.parent = $0
                }
            }
        }
    }
}
