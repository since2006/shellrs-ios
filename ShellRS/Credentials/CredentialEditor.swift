import ShellRSCore
import SwiftUI

/// The credential form's page: a new credential, or a saved one's changes;
/// `saved` hears which it is.
struct CredentialEditor: View {
    let slot: FormSlot
    @Bindable var form: CredentialForm
    let place: FormPlace
    let saved: (UInt64) -> Void
    @Environment(AppModel.self) private var model
    @State private var importing = false

    var body: some View {
        FormPage(
            slot, form, place,
            form.credential == nil ? String(localized: "新建凭据") : String(localized: "编辑凭据"),
            save: {
                form.save { id in
                    slot.close(form)
                    saved(id)
                }
            }
        ) {
            FormSection {
                FormField(
                    label: String(localized: "名称"), text: $form.name,
                    placeholder: String(localized: "例如 生产环境 root"), check: form.checks.on(.name))
                Segments(kinds, chosen: $form.kind) { $0.label }
                FormField(
                    label: String(localized: "用户名"), text: $form.user, kind: .plain,
                    placeholder: "root", content: .username)
                switch form.kind {
                case .password:
                    FormField(
                        label: String(localized: "密码"), text: $form.password, kind: .secret,
                        note: Self.secretNote, content: .password)
                case .key:
                    EmptyView()
                case .agent:
                    Notice(String(localized: "手机上没有 SSH Agent，请改用密钥凭据"), .warn)
                }
            }
            if form.kind == .key {
                FormSection(String(localized: "私钥"), note: usage) { key }
            } else if let usage {
                Hint(usage)
            }
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.item]) { form.read($0) }
    }

    private static var secretNote: String {
        String(localized: "密码和口令保存在系统钥匙串，不会写入 ShellRS 的数据库。")
    }

    /// An agent's only from the desktop, kept as it is.
    private var kinds: [CredentialKind] {
        form.credential?.kind == .agent ? [.password, .key, .agent] : [.password, .key]
    }

    /// What the form says about the hosts using the credential.
    private var usage: String? {
        let hosts = form.credential.map { model.hosts.hostsUsing($0).count } ?? 0
        guard hosts > 0 else { return nil }
        let used = String(localized: "有 \(hosts) 台主机使用此凭据。")
        return form.kind == .key && form.source != .kept
            ? used + String(localized: "换成新私钥后，要把它的公钥加到这些主机上，它们才能再登录。") : used
    }

    // MARK: The key

    @ViewBuilder private var key: some View {
        Segments(
            form.credential?.kind == .key ? [.kept, .paste, .generate] : [.paste, .generate],
            chosen: Binding(get: { form.source }, set: { form.choose($0) })
        ) {
            switch $0 {
            case .kept: String(localized: "保持不变")
            case .paste: String(localized: "粘贴")
            case .generate: String(localized: "生成新密钥")
            }
        }
        switch form.source {
        case .kept:
            if let publicKey = form.publicKey {
                PublicKey(key: publicKey)
            }
            passphrase(String(localized: "留空则每次连接都询问"))
            Hint(String(localized: "这把私钥由 ShellRS 保存，删除凭据时会一起删除。"))
        case .paste:
            pasted
        case .generate:
            generated
        }
    }

    /// A private key's text, or a file's: what it is is said as it comes.
    @ViewBuilder private var pasted: some View {
        FormField(
            label: String(localized: "私钥内容"), text: $form.keyText, kind: .plain,
            placeholder: String(localized: "粘贴私钥，以 -----BEGIN 开头"), mono: true, lines: 5,
            check: keyCheck)
        if case .success(let info) = form.pasted {
            if info.encrypted {
                Notice(String(localized: "私钥已加密，需要口令"), .plain, icon: .lock)
                passphrase(String(localized: "留空则每次连接都询问"))
            } else {
                Notice(String(localized: "私钥可用"), .good)
            }
        }
        ActionButton(
            String(localized: "从文件读取…"), kind: .secondary, icon: .fileText, wide: true
        ) {
            importing = true
        }
    }

    private var keyCheck: FieldCheck {
        var check = form.checks.on(.key)
        if case .failure(let problem) = form.pasted {
            check.error = Describe.key(problem)
        }
        return check
    }

    @ViewBuilder private var generated: some View {
        SelectField(
            label: String(localized: "算法"), values: [KeyAlgorithm.ed25519, .rsa],
            chosen: form.algorithm,
            note: form.algorithm == .rsa
                ? String(localized: "只在服务器不支持 Ed25519 时选它（OpenSSH 6.5 以前）。") : nil
        ) {
            $0 == .rsa ? "RSA" : "Ed25519"
        } choose: {
            form.choose($0)
        }
        .wanted(by: form.checks.on(.key))
        passphrase(String(localized: "留空则不加密"))
        if let made = form.newKey {
            Notice(String(localized: "密钥已生成，保存后生效。"), .good)
            VStack(alignment: .leading, spacing: Space.x6) {
                PublicKey(key: made.publicKey(comment: form.comment))
                Hint(String(localized: "把公钥加到服务器的 ~/.ssh/authorized_keys，就能用这把密钥登录。"))
            }
        } else {
            DoingLine(text: String(localized: "正在生成密钥…"))
        }
    }

    private func passphrase(_ placeholder: String) -> some View {
        FormField(
            label: String(localized: "私钥口令"), text: $form.passphrase, kind: .secret,
            placeholder: placeholder, note: Self.secretNote)
    }
}

/// A public key, to copy or share and add to a server's authorized_keys.
struct PublicKey: View {
    let key: String

    var body: some View {
        HStack(spacing: 0) {
            Text(verbatim: key)
                .type(.code)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            ShareAction(label: String(localized: "分享"), text: key)
            CopyAction(String(localized: "复制公钥"), key)
        }
        .padding(.leading, Space.x12)
        .printed()
    }
}

/// Hands `text` to the system's share sheet.
struct ShareAction: View {
    let label: String
    let text: String

    var body: some View {
        ShareLink(item: text) {
            LucideIcon(.share, color: Palette.textSoft)
                .frame(width: Dimens.touch, height: Dimens.touch)
        }
        .buttonStyle(PressStyle())
        .accessibilityLabel(label)
    }
}
