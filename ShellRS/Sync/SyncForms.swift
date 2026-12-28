import Foundation
import Observation
import ShellRSCore

/// A WebDAV server or an S3 bucket.
enum RemoteKind {
    case webDav
    case s3

    /// The kind `location` is; a folder signs in to nothing, and is
    /// taken for WebDAV.
    init(_ location: SyncLocation) {
        if case .s3 = location {
            self = .s3
        } else {
            self = .webDav
        }
    }
}

/// A WebDAV server's or an S3 bucket's login: to set sync up there, then the
/// sync password; or to sign in anew where sync goes, `signingIn`.
@Observable
final class SyncLoginForm: OpenForm {
    /// How 测试连接 went.
    enum Tested {
        case connected
        case failed(String)
    }

    enum Field {
        case url
        case username
        case password
        case endpoint
        case bucket
        case accessKey
        case secretKey
    }

    private let sync: SyncModel
    let kind: RemoteKind
    let signingIn: SyncLocation?

    var url = ""
    var username = ""
    var password = ""
    var endpoint = ""
    var region = ""
    var bucket = ""
    var prefix = ""
    var pathStyle = false
    var accessKey = ""
    var secretKey = ""

    /// 测试连接 under way.
    private(set) var testing: Task<Void, Never>?
    private(set) var tested: Tested?

    @ObservationIgnored private(set) lazy var checks = FormChecks(
        kind == .webDav
            ? [.url, .username, .password] : [.endpoint, .bucket, .accessKey, .secretKey],
        blank: { [unowned self] in trimmed(typed($0)).isEmpty },
        problem: { [unowned self] in problem($0) })
    @ObservationIgnored private var opened: [String] = []

    /// The folder in the bucket a new sync goes in, as on the desktop: left
    /// as it is, both find the same one.
    private static let s3Folder = "ShellRS"

    init(_ sync: SyncModel, _ kind: RemoteKind, signingIn: SyncLocation?) {
        self.sync = sync
        self.kind = kind
        self.signingIn = signingIn
        switch signingIn {
        case .webDav(let url, let username):
            self.url = url
            self.username = username
        case .s3(let endpoint, let region, let bucket, let prefix, let pathStyle, let accessKey):
            self.endpoint = endpoint
            self.region = region
            self.bucket = bucket
            self.prefix = prefix
            self.pathStyle = pathStyle
            self.accessKey = accessKey
        case .folder:
            break
        case nil:
            if kind == .s3 { prefix = Self.s3Folder }
        }
        super.init()
        opened = login
    }

    /// What the login is, for a test to be of.
    var login: [String] {
        [
            url, username, password, endpoint, region, bucket, prefix, "\(pathStyle)", accessKey,
            secretKey,
        ]
    }

    override var changed: Bool { login != opened }

    private func typed(_ field: Field) -> String {
        switch field {
        case .url: url
        case .username: username
        case .password: password
        case .endpoint: endpoint
        case .bucket: bucket
        case .accessKey: accessKey
        case .secretKey: secretKey
        }
    }

    private func problem(_ field: Field) -> String? {
        // The core says the first that is wrong: each is asked of with the
        // others filled in.
        let filled = { [self] (of: Field, with: String) in of == field ? typed(of) : with }
        do {
            _ = try check(
                url: filled(.url, "https://dav.example.com"), username: filled(.username, "x"),
                password: filled(.password, "x"),
                endpoint: filled(.endpoint, "https://s3.example.com"),
                bucket: filled(.bucket, "x"), accessKey: filled(.accessKey, "x"),
                secretKey: filled(.secretKey, "x"))
            return nil
        } catch {
            return Describe.login(error)
        }
    }

    private func check(
        url: String, username: String, password: String, endpoint: String, bucket: String,
        accessKey: String, secretKey: String
    ) throws -> CheckedLogin {
        switch kind {
        case .webDav:
            try checkWebdavLogin(url: url, username: username, password: password)
        case .s3:
            try checkS3Login(
                login: S3Login(
                    endpoint: endpoint, region: region, bucket: bucket, prefix: prefix,
                    pathStyle: pathStyle, accessKey: accessKey, secretKey: secretKey))
        }
    }

    /// The fields as typed, checked; `nil` after saying what is wrong.
    private func checked() -> CheckedLogin? {
        guard checks.pass() else { return nil }
        do {
            return try check(
                url: url, username: username, password: password, endpoint: endpoint,
                bucket: bucket, accessKey: accessKey, secretKey: secretKey)
        } catch {
            trouble = Trouble(title: String(localized: "连接失败"), reason: Describe.login(error))
            return nil
        }
    }

    func test() {
        forget()
        guard let login = checked() else { return }
        testing = Task {
            let result: Tested
            do {
                try await sync.testConnection(login.location, login: login.login)
                result = .connected
            } catch {
                result = .failed(Describe.sync(error))
            }
            guard !Task.isCancelled else { return }
            tested = result
            testing = nil
        }
    }

    /// What was tried is not what the form holds any more, or is given up.
    func forget() {
        testing?.cancel()
        testing = nil
        tested = nil
    }

    override func end() {
        forget()
    }

    /// Signs in anew; or, setting up, goes to the sync password, to join
    /// where sync is there already.
    func commit(_ slot: FormSlot) {
        guard let login = checked() else { return }
        forget()
        attempt(String(localized: "连接失败"), Describe.sync) { [self] in
            if signingIn != nil {
                try await sync.changeLogin(login.location, login: login.login)
                slot.close(self)
                return
            }
            let present = try await sync.inspect(login.location, login: login.login)
            guard slot.form === self else { return }
            slot.step(
                SyncPasswordForm(
                    sync,
                    PasswordStep(
                        purpose: present ? .join(.first) : .create, location: login.location,
                        login: login.login),
                    before: self))
        }
    }
}

/// What a sync password is asked for.
struct PasswordStep {
    enum Purpose {
        /// Set sync up with a new one.
        case create
        case join(JoinReason)
        /// Join the sync this setup code is of: the place and the login
        /// are in the code, which the password opens.
        case code(String)
        /// 更换同步密码.
        case change
    }

    let purpose: Purpose
    /// Where sync is set up or joined; `nil` to change the password, and
    /// for a setup code, which says where.
    var location: SyncLocation?
    /// The server's or the bucket's login, typed the step before; `nil`
    /// for the one the keychain keeps.
    var login: String?
}

/// Why the sync password is asked for, to join.
enum JoinReason {
    /// This device joins the sync it found.
    case first
    /// The password was changed on another device.
    case newPassword
    /// Sync was reset on another device.
    case reset
}

/// The sync password: a new one typed twice to set sync up or change it, or
/// the one there is to join. After the login, or a code scanned, it is the
/// step after `before`.
@Observable
final class SyncPasswordForm: OpenForm {
    enum Field: CaseIterable {
        case password
        case repeated
    }

    private let sync: SyncModel
    private let step: PasswordStep
    private let earlier: OpenForm?
    override var before: OpenForm? { earlier }

    var password = ""
    var repeated = ""
    /// Both are shown, or neither.
    var showing = false
    /// Why the sync could not be joined with this password: said with it,
    /// until another is typed.
    private var refused: (password: String, reason: String)?

    @ObservationIgnored private(set) lazy var checks = FormChecks(
        isNew ? Field.allCases : [.password],
        blank: { [unowned self] in ($0 == .password ? password : repeated).isEmpty },
        problem: { [unowned self] in problem($0) })

    init(_ sync: SyncModel, _ step: PasswordStep, before: OpenForm? = nil) {
        self.sync = sync
        self.step = step
        earlier = before
        super.init()
    }

    var purpose: PasswordStep.Purpose { step.purpose }

    /// It takes a new password, typed twice.
    var isNew: Bool {
        switch purpose {
        case .create, .change: true
        case .join, .code: false
        }
    }

    override var changed: Bool { !password.isEmpty || !repeated.isEmpty }

    private func problem(_ field: Field) -> String? {
        if field == .password, let refused, refused.password == password {
            return refused.reason
        }
        // Of the first, whatever the second is so far.
        let problem =
            isNew
            ? checkNewSyncPassword(
                password: password, repeat: field == .password ? password : repeated)
            : checkSyncPassword(password: password)
        guard let problem else { return nil }
        let of: Field = problem == .mismatch ? .repeated : .password
        return of == field ? Describe.password(problem) : nil
    }

    func random() {
        let generated = randomSyncPassword()
        password = generated
        repeated = generated
        showing = true
    }

    func commit(_ slot: FormSlot) {
        guard checks.pass() else { return }
        let password = password
        attempt(failed, Describe.sync) { [self] in
            do {
                try await send(password)
                slot.close(self)
            } catch let failure as SyncFailure {
                switch failure {
                case .WrongPassword, .SetupCodeWrongPassword:
                    // Said at the field, not over the page.
                    refused = (password, Describe.sync(failure))
                    _ = checks.pass()
                default:
                    throw failure
                }
            }
        }
    }

    private func send(_ password: String) async throws {
        switch purpose {
        case .create:
            guard let location = step.location else { return }
            try await sync.create(location, login: step.login, password: password)
        case .join(let reason):
            guard let location = step.location else { return }
            try await sync.join(
                location, login: step.login, password: password, fresh: reason != .newPassword)
        case .code(let code):
            try await sync.join(code: code, password: password)
        case .change:
            try await sync.changePassword(password)
        }
    }

    private var failed: String {
        switch purpose {
        case .create: String(localized: "未能创建同步")
        case .join, .code: String(localized: "未能加入同步")
        case .change: String(localized: "未能更换同步密码")
        }
    }
}

/// 扫描二维码: a setup code in front of the camera, then only the sync
/// password.
@Observable
final class SyncScanForm: OpenForm {
    private let sync: SyncModel
    /// Why what was pasted cannot be joined with.
    private(set) var problem: String?

    init(_ sync: SyncModel) {
        self.sync = sync
        super.init()
    }

    /// Goes on with `text`, once it is a code that can be joined with. One
    /// `scanned` that is not a setup code is not a word; one that is but
    /// cannot be used, cut short or from a newer ShellRS, says why, as
    /// anything pasted does.
    @discardableResult
    func use(_ text: String, scanned: Bool, _ slot: FormSlot) -> Bool {
        guard slot.form === self, !scanned || isSyncSetupCode(text: text) else { return false }
        problem = Self.problem(with: text)
        guard problem == nil else { return false }
        slot.step(SyncPasswordForm(sync, PasswordStep(purpose: .code(text)), before: self))
        return true
    }

    /// Why `text` is no setup code to join with; `nil` for one that is.
    static func problem(with text: String) -> String? {
        do {
            try checkSyncSetupCode(code: text)
            return nil
        } catch {
            return Describe.sync(error)
        }
    }
}

/// 同步配置码: this sync's setup code, made once for the page. The code is
/// the login to one who knows the password, and is printed nowhere.
@Observable
final class SyncCodeForm: OpenForm {
    private let sync: SyncModel
    /// `nil` while it is being made, and where it could not be.
    private(set) var code: String?
    private(set) var problem: String?
    @ObservationIgnored private var making: Task<Void, Never>?

    init(_ sync: SyncModel) {
        self.sync = sync
        super.init()
        make()
    }

    /// The place is read once for it.
    func make() {
        problem = nil
        making = Task {
            do {
                let made = try await sync.setupCode()
                if !Task.isCancelled { code = made }
            } catch {
                if !Task.isCancelled { problem = Describe.sync(error) }
            }
        }
    }

    override func end() {
        making?.cancel()
        code = nil
    }
}
