import ShellRSCore
import SwiftUI

/// 云同步: how to turn it on while it is off; this device, where sync
/// goes, the other devices, the sync password and turning it off while
/// it is on. What takes typing has a page of its own over it. Errors only
/// show here, as on the desktop.
struct SyncView: View {
    let sync: SyncModel
    let back: (() -> Void)?

    /// What the page asks before it does it.
    private enum Asked {
        case rejoin
        case massDelete(count: UInt32, of: UInt32)
        case remove(SyncDevice)
        case turnOff
    }

    @Environment(AppModel.self) private var model
    @State private var asked: Asked?
    /// A job that failed, in words.
    @State private var trouble: OpenForm.Trouble?
    /// Why what was pasted cannot be joined with.
    @State private var pasted: String?

    private var slot: FormSlot { model.settingsForms }

    var body: some View {
        DetailList(String(localized: "云同步"), back: back) {
            SwiftUI.Group {
                if let location = sync.location {
                    on(location)
                } else {
                    off
                }
            }
        }
        .prompts(question)
        .onChange(of: sync.reviewRequested, initial: true) { _, requested in
            if requested {
                sync.reviewRequested = false
                review()
            }
        }
    }

    // MARK: Off

    /// With another device's setup code, scanned or pasted, only the sync
    /// password is left to type; else a server or a bucket to set it up on.
    @ViewBuilder private var off: some View {
        FormSection(
            String(localized: "加入已有的同步"),
            note: String(localized: "扫描或粘贴另一台设备显示的配置码，快速加入现有同步服务器。"), gap: Space.x8
        ) {
            CardColumn {
                LinkRow(String(localized: "扫描二维码"), icon: .scanQrCode) {
                    pasted = nil
                    slot.open(SyncScanForm(sync))
                }
                CardLine()
                PasteCodeRow { code in
                    pasted = SyncScanForm.problem(with: code)
                    if pasted == nil {
                        slot.open(SyncPasswordForm(sync, PasswordStep(purpose: .code(code))))
                    }
                }
            }
            if let pasted {
                Notice(pasted, .bad)
            }
        }
        .padding(.bottom, Space.x20)
        FormSection(
            String(localized: "开启同步"),
            note: String(localized: "在几台设备之间同步数据，数据使用端到端加密（E2EE）：离开这台设备前就已加密，远端只有密文，只有拥有密码的设备能解开。")
        ) {
            CardColumn {
                LinkRow("WebDAV", note: String(localized: "Nextcloud、群晖等支持 WebDAV 的网盘或服务器。")) {
                    slot.open(SyncLoginForm(sync, .webDav, signingIn: nil))
                }
                CardLine()
                LinkRow(
                    String(localized: "S3 存储桶"),
                    note: String(
                        localized: "AWS S3，或 Cloudflare R2、MinIO、阿里云 OSS、腾讯云 COS 等兼容 S3 的对象存储。")
                ) {
                    slot.open(SyncLoginForm(sync, .s3, signingIn: nil))
                }
            }
        }
    }

    // MARK: On

    @ViewBuilder
    private func on(_ location: SyncLocation) -> some View {
        thisDevice.padding(.bottom, Space.x20)
        FormSection(String(localized: "同步文件夹")) {
            CardColumn { place(location) }
        }
        .padding(.bottom, Space.x20)
        // A folder's path is this device's: it has no setup code.
        if location.signsIn {
            FormSection(
                String(localized: "配置码"),
                note: String(localized: "在另一台设备上扫描或粘贴配置码，再输入同步密码，就能加入这个同步。")
            ) {
                CardColumn {
                    LinkRow(String(localized: "显示配置码…"), icon: .qrCode) {
                        slot.open(SyncCodeForm(sync))
                    }
                }
            }
            .padding(.bottom, Space.x20)
        }
        others
        FormSection(
            String(localized: "同步密码"),
            note: String(localized: "数据密钥一起换新，已移除的设备即使知道旧密码也读不了之后的数据。别的设备下次同步时要输入新密码。")
        ) {
            CardColumn {
                LinkRow(String(localized: "更换同步密码…")) {
                    slot.open(SyncPasswordForm(sync, PasswordStep(purpose: .change)))
                }
                .disabled(sync.jobRunning)
            }
        }
        .padding(.bottom, Space.x20)
        FormSection(note: String(localized: "这台设备上的数据保留不动，之后的改动不再同步。")) {
            CardColumn {
                ActionRow(String(localized: "关闭同步…"), danger: true) { asked = .turnOff }
                    .disabled(sync.jobRunning)
            }
        }
    }

    private var thisDevice: some View {
        FormSection(
            String(localized: "这台设备"),
            note: String(localized: "其他设备上显示为“\(sync.deviceName)”。")
        ) {
            CardColumn {
                SyncStatus(sync: sync)
                if let attention = sync.attention {
                    CardLine()
                    Notice(Describe.attention(attention), .warn)
                        .padding(.horizontal, Space.x16)
                        .padding(.vertical, Space.x12)
                    CardLine()
                    ActionRow(reviewLabel(attention), action: review)
                        .disabled(sync.busy)
                }
                CardLine()
                ActionRow(String(localized: "立即同步"), busy: sync.syncing, action: sync.syncNow)
                    .disabled(sync.busy)
            }
        }
    }

    /// Where sync goes, and the login to change.
    @ViewBuilder
    private func place(_ location: SyncLocation) -> some View {
        switch location {
        case .folder(let path):
            PlaceRow(label: String(localized: "同步文件夹"), value: path)
        case .webDav(let url, let username):
            PlaceRow(label: String(localized: "WebDAV 地址"), value: url)
            CardLine()
            PlaceRow(label: String(localized: "WebDAV 账号"), value: username) { signIn(location) }
                .disabled(sync.jobRunning)
        case .s3(let endpoint, _, let bucket, let prefix, _, let accessKey):
            PlaceRow(
                label: String(localized: "S3 位置"),
                value: "\(prefix.isEmpty ? bucket : "\(bucket)/\(prefix)") · \(endpoint)")
            CardLine()
            PlaceRow(label: String(localized: "S3 访问密钥"), value: accessKey) { signIn(location) }
                .disabled(sync.jobRunning)
        }
    }

    /// Rows of the page's list, for a swipe to remove one.
    @ViewBuilder private var others: some View {
        SectionTitle(String(localized: "其他设备"))
        let devices = sync.devices
        ForEach(Array(devices.enumerated()), id: \.element.id) { index, device in
            DeviceRow(device: device) { asked = .remove(device) }
                .cardPart(first: index == 0, last: index == devices.count - 1)
                .swipeActions {
                    SwipeAction("移除", .circleMinus, Palette.dangerFill) { asked = .remove(device) }
                }
        }
        Hint(
            devices.isEmpty
                ? String(localized: "还没有。在另一台设备上开启同步，选同一个文件夹。")
                : String(localized: "移除丢失的设备后，再更换同步密码。")
        )
        .padding(.horizontal, Space.x4)
        .padding(.top, devices.isEmpty ? 0 : Space.x6)
        .padding(.bottom, Space.x20)
    }

    // MARK: Doing

    private func reviewLabel(_ attention: Attention) -> String {
        switch attention {
        case .needsPassword: String(localized: "输入密码…")
        case .vaultReplaced, .removed: String(localized: "重新加入…")
        case .massDelete: String(localized: "查看…")
        case .loginRefused: String(localized: "重新登录…")
        }
    }

    private func signIn(_ location: SyncLocation) {
        slot.open(SyncLoginForm(sync, RemoteKind(location), signingIn: location))
    }

    /// Settle what sync waits for.
    private func review() {
        guard let attention = sync.attention, let location = sync.location else {
            return
        }
        switch attention {
        case .needsPassword:
            slot.open(
                SyncPasswordForm(sync, PasswordStep(purpose: .join(.newPassword), location: location)))
        case .vaultReplaced:
            slot.open(SyncPasswordForm(sync, PasswordStep(purpose: .join(.reset), location: location)))
        case .removed:
            asked = .rejoin
        case .massDelete(let count, let of):
            asked = .massDelete(count: count, of: of)
        case .loginRefused:
            signIn(location)
        }
    }

    private func attempt(_ failed: String, _ work: @escaping () async throws -> Void) {
        Task {
            do {
                try await work()
            } catch {
                trouble = OpenForm.Trouble(title: failed, reason: Describe.sync(error))
            }
        }
    }

    private var question: Question? {
        if let trouble {
            return .problem(trouble.title, trouble.reason) { self.trouble = nil }
        }
        let no = { asked = nil }
        func answer(_ text: String, _ kind: ButtonKind, _ action: @escaping () -> Void)
            -> Question.Answer
        {
            Question.Answer(text, kind) {
                no()
                action()
            }
        }
        switch asked {
        case nil:
            return nil
        case .rejoin?:
            return Question(
                title: String(localized: "重新加入同步？"),
                text: String(localized: "另一台设备把这台设备移出了同步。重新加入会把这台设备的数据再写回同步文件夹。"),
                answers: [answer(String(localized: "重新加入"), .primary, sync.rejoin)], cancel: no)
        case .massDelete(let count, let of)?:
            return Question(
                title: String(localized: "在所有设备上删除 \(Int(count)) 条记录？"),
                text: String(localized: "共 \(Int(of)) 条记录。如果不是你删的，选「取消」，同步会暂停，直到你确认。"),
                answers: [answer(String(localized: "删除"), .danger, sync.allowMassDeletes)],
                cancel: no)
        case .remove(let device)?:
            return Question(
                title: String(localized: "移除“\(device.name)”？"),
                text: String(localized: "它在同步文件夹里的文件会被删除。如果设备丢失了，接着更换同步密码。"),
                answers: [
                    answer(String(localized: "移除"), .danger) {
                        attempt(String(localized: "设备未能移除")) { try await sync.removeDevice(device) }
                    }
                ], cancel: no)
        case .turnOff?:
            let off = { (deleteFile: Bool) in
                attempt(String(localized: "未能关闭同步")) {
                    try await sync.turnOff(deleteFile: deleteFile)
                }
            }
            return Question(
                title: String(localized: "关闭同步？"),
                text: String(localized: "这台设备上的数据保留不动，之后的改动不再同步。"),
                answers: [
                    answer(String(localized: "关闭同步"), .danger) { off(false) },
                    answer(String(localized: "关闭同步并删除这台设备的同步文件"), .danger) { off(true) },
                ], stacked: true, cancel: no)
        }
    }
}

extension SyncLocation {
    /// Whether getting there takes a login the keychain keeps: a server
    /// or a bucket, not a folder.
    var signsIn: Bool {
        if case .folder = self {
            return false
        }
        return true
    }
}

/// How the last round went, and why it did not.
private struct SyncStatus: View {
    let sync: SyncModel

    var body: some View {
        let (said, dot) = said
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.x12) {
                Text("状态").type(.body)
                HStack(spacing: Space.x8) {
                    if let dot {
                        StatusDot(color: dot)
                    }
                    Text(said)
                        .type(.body, Palette.textMuted)
                        .multilineTextAlignment(.trailing)
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.vertical, Space.x8)
            .frame(minHeight: Dimens.rowSetting)
            .accessibilityElement(children: .combine)
            if !sync.syncing, case .failed(let reason) = sync.phase {
                Notice(reason, .bad, copies: true)
                    .padding(.bottom, Space.x12)
            }
        }
        .padding(.horizontal, Space.x16)
    }

    private var said: (String, Color?) {
        if sync.syncing {
            return (String(localized: "正在同步…"), nil)
        }
        switch sync.phase {
        case .off, .waiting:
            return (String(localized: "尚未同步"), nil)
        case .synced(let date):
            let time = date.formatted(date: .numeric, time: .shortened)
            return (String(localized: "上次同步：\(time)"), Palette.okMark)
        case .failed:
            return (String(localized: "未能同步"), Palette.danger)
        }
    }
}

/// A name over a machine's value, too long to sit beside it, such as an
/// address; with `change`, 更换… beside it.
private struct PlaceRow: View {
    let label: String
    let value: String
    var change: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(label).type(.body)
                Text(verbatim: value)
                    .type(.data, Palette.textMuted)
                    .textSelection(.enabled)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let change {
                ActionButton(String(localized: "更换…"), kind: .plain, action: change)
            }
        }
        .padding(.leading, Space.x16)
        .padding(.trailing, change == nil ? Space.x16 : Space.x4)
        .padding(.vertical, Space.x8)
        .frame(minHeight: Dimens.row)
    }
}

/// Another device in sync: what it is and when it last synced; 移除… from its
/// 更多, or swiped.
private struct DeviceRow: View {
    let device: SyncDevice
    let remove: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(verbatim: device.name).type(.body)
                Text(detail).type(.note, Palette.textMuted)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            IconMenu(
                icon: .ellipsis, label: String(localized: "更多"), size: Dimens.icon,
                items: [
                    MenuItem(String(localized: "移除…"), .circleMinus, danger: true, action: remove)
                ])
        }
        .padding(.leading, Space.x16)
        .padding(.trailing, Space.x4)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.row)
    }

    private var detail: String {
        let platform = Describe.platform(device.platform)
        // Joined and never written since: no time to say, not 1970.
        guard device.lastWriteMs > 0 else {
            return "\(platform) · ShellRS \(device.appVersion)"
        }
        let time = Date(timeIntervalSince1970: Double(device.lastWriteMs) / 1000)
            .formatted(date: .numeric, time: .shortened)
        return String(localized: "\(platform) · ShellRS \(device.appVersion) · 上次同步 \(time)")
    }
}
