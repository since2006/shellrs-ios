import ShellRSCore
import SwiftUI

/// The page of a step of sync: what takes typing, or shows a code.
struct SyncFormPage: View {
    let slot: FormSlot
    let form: OpenForm
    let place: FormPlace

    var body: some View {
        switch form {
        case let form as SyncLoginForm: SyncLoginPage(slot: slot, form: form, place: place)
        case let form as SyncPasswordForm: SyncPasswordPage(slot: slot, form: form, place: place)
        case let form as SyncScanForm: SyncScanPage(slot: slot, form: form, place: place)
        case let form as SyncCodeForm: SyncCodePage(slot: slot, form: form, place: place)
        default: EmptyView()
        }
    }
}

/// The page of a WebDAV server's or an S3 bucket's login. Signing in anew,
/// where sync goes stays.
private struct SyncLoginPage: View {
    let slot: FormSlot
    @Bindable var form: SyncLoginForm
    let place: FormPlace

    private var fixed: Bool { form.signingIn != nil }

    var body: some View {
        FormPage(slot, form, place, title) {
            FormSection(note: note) {
                switch form.kind {
                case .webDav: webDav
                case .s3: s3
                }
            }
            .disabled(form.busy)
            TryRow(
                label: String(localized: "测试连接"),
                doing: form.testing != nil ? String(localized: "正在测试…") : nil, stop: form.forget
            ) {
                endTyping()
                form.test()
            } outcome: {
                switch form.tested {
                case .connected?:
                    Notice(String(localized: "连接成功，可以在这里读写。"), .good)
                case .failed(let reason)?:
                    Notice(String(localized: "连接失败：\(reason)"), .bad, copies: true)
                case nil:
                    EmptyView()
                }
            }
            FormAction(fixed ? String(localized: "保存") : String(localized: "下一步"), form) {
                form.commit(slot)
            }
        }
        // What was tried is not what the form holds any more.
        .onChange(of: form.login) { form.forget() }
    }

    @ViewBuilder private var webDav: some View {
        FormField(
            label: String(localized: "地址"), text: $form.url, kind: .address,
            placeholder: "https://dav.example.com/ShellRS", check: form.checks.on(.url),
            content: .URL
        )
        .disabled(fixed)
        FormField(
            label: String(localized: "用户名"), text: $form.username, kind: .plain,
            check: form.checks.on(.username), content: .username)
        FormField(
            label: String(localized: "密码"), text: $form.password, kind: .secret,
            placeholder: String(localized: "必填"), check: form.checks.on(.password),
            content: .password)
    }

    @ViewBuilder private var s3: some View {
        SwiftUI.Group {
            FormField(
                label: String(localized: "服务地址"), text: $form.endpoint, kind: .address,
                placeholder: "https://s3.us-east-1.amazonaws.com", check: form.checks.on(.endpoint),
                content: .URL)
            FormField(
                label: String(localized: "区域"), text: $form.region, kind: .plain,
                placeholder: "us-east-1")
            FormField(
                label: String(localized: "存储桶"), text: $form.bucket, kind: .plain,
                check: form.checks.on(.bucket))
            FormField(label: String(localized: "桶里的文件夹"), text: $form.prefix, kind: .plain)
            CardColumn {
                SwitchRow(String(localized: "路径式地址（MinIO 等自建的服务要打开）"), on: $form.pathStyle)
            }
        }
        .disabled(fixed)
        FormField(
            label: "Access Key ID", text: $form.accessKey, kind: .plain,
            check: form.checks.on(.accessKey))
        FormField(
            label: "Secret Access Key", text: $form.secretKey, kind: .secret,
            placeholder: String(localized: "必填"), check: form.checks.on(.secretKey))
    }

    private var title: String {
        switch form.kind {
        case .webDav:
            fixed ? String(localized: "重新登录 WebDAV") : String(localized: "连接 WebDAV")
        case .s3:
            fixed ? String(localized: "更换 S3 访问密钥") : String(localized: "连接 S3")
        }
    }

    private var note: String {
        switch form.kind {
        case .webDav:
            String(localized: "地址是服务器上放同步数据的文件夹，不存在会自动建。Nextcloud 要用「设置 › 安全」里生成的应用密码。")
        case .s3:
            String(localized: "区域留空就是 us-east-1，Cloudflare R2 填 auto。阿里云 OSS、腾讯云 COS 等填它们兼容 S3 的服务地址。")
        }
    }
}

/// The sync password's page: a new one to set sync up or change it, or the
/// one there is to join.
private struct SyncPasswordPage: View {
    let slot: FormSlot
    @Bindable var form: SyncPasswordForm
    let place: FormPlace

    var body: some View {
        FormPage(slot, form, place, title) {
            FormSection {
                Hint(about)
                field(
                    form.isNew ? String(localized: "新的同步密码") : String(localized: "同步密码"),
                    $form.password, .password)
                if form.isNew {
                    field(String(localized: "再输入一次"), $form.repeated, .repeated)
                    ActionButton(
                        String(localized: "生成随机密码"), kind: .secondary, icon: .dices, wide: true,
                        action: form.random
                    )
                    .disabled(form.busy)
                }
                Notice(String(localized: "忘了同步密码就无法找回，记在安全的地方。"), .plain, icon: .lock)
                if form.busy {
                    DoingLine(text: working)
                }
                FormAction(commit, form) { form.commit(slot) }
            }
        }
    }

    /// A password as it is typed, shown when asked to, both at once. A new one
    /// is for the system to offer to keep.
    private func field(
        _ label: String, _ text: Binding<String>, _ field: SyncPasswordForm.Field
    ) -> some View {
        FormField(
            label: label, text: text, kind: .secret, check: form.checks.on(field),
            content: form.isNew ? .newPassword : .password, showing: $form.showing
        )
        .disabled(form.busy)
    }

    private var title: String {
        switch form.purpose {
        case .create: String(localized: "创建同步")
        case .join(.first), .code: String(localized: "加入同步")
        case .join(.newPassword): String(localized: "输入新的同步密码")
        case .join(.reset): String(localized: "重新加入同步")
        case .change: String(localized: "更换同步密码")
        }
    }

    private var about: String {
        switch form.purpose {
        case .create:
            String(localized: "这个文件夹里还没有同步。设一个同步密码，别的设备加入时要输入它。")
        case .join(.first):
            String(localized: "这个文件夹里已有同步。输入创建时设的同步密码，这台设备上的数据会和其他设备的合并。")
        case .join(.newPassword):
            String(localized: "同步密码已在别的设备上更改，输入新密码后继续同步。")
        case .join(.reset):
            String(localized: "同步已在别的设备上重置。输入现在的同步密码重新加入，这台设备上的数据会和其他设备的合并。")
        case .code:
            String(localized: "输入这个同步的同步密码，这台设备上的数据会和其他设备的合并。")
        case .change:
            String(localized: "同时换一把新的数据密钥：已移除的设备即使知道旧密码，也读不了之后的数据。别的设备下次同步时要输入新密码。")
        }
    }

    private var commit: String {
        switch form.purpose {
        case .create: String(localized: "创建同步")
        case .join(.newPassword): String(localized: "继续同步")
        case .join, .code: String(localized: "加入同步")
        case .change: String(localized: "更换")
        }
    }

    private var working: String {
        switch form.purpose {
        case .create: String(localized: "正在创建同步…")
        case .join, .code: String(localized: "正在加入同步…")
        case .change: String(localized: "正在更换…")
        }
    }
}
