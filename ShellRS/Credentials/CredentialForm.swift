import Foundation
import Observation
import ShellRSCore

/// The credential form: a username with a password, or with a private key
/// pasted, read from a file or made here; as typed so far.
@Observable
final class CredentialForm: OpenForm {
    enum Subject {
        /// A new one; with `generate`, a key made here.
        case new(generate: Bool)
        case edit(Credential)
    }

    /// Where a key credential's private key comes from.
    enum KeySource {
        /// The one it has.
        case kept
        case paste
        case generate
    }

    enum Field: CaseIterable {
        case name
        case key
    }

    /// The one edited; `nil` for a new one.
    let credential: Credential?
    private let model: AppModel

    var name = ""
    var kind = CredentialKind.password
    var user = ""
    var password = ""
    /// The password as saved, to tell whether it was changed.
    private var savedPassword: String?
    private(set) var source = KeySource.paste
    var keyText = "" {
        didSet { pasted = Self.check(keyText) }
    }
    /// What the pasted text is, once there is some.
    private(set) var pasted: Result<PrivateKeyInfo, KeyProblem>?
    private(set) var algorithm = KeyAlgorithm.ed25519
    /// The key made here; `nil` while it is being made.
    private(set) var newKey: NewKey?
    @ObservationIgnored private var making: Task<Void, Never>?
    var passphrase = ""
    private var savedPassphrase: String?
    /// The kept key's, when it can be told without the passphrase.
    private(set) var publicKey: String?

    @ObservationIgnored private(set) lazy var checks = FormChecks(
        Field.allCases,
        blank: { [unowned self] in $0 == .key || comment.isEmpty },
        problem: { [unowned self] in problem($0) })
    @ObservationIgnored private var opened: Holds?

    init(_ model: AppModel, _ subject: Subject) {
        self.model = model
        switch subject {
        case .new(let generate):
            credential = nil
            if generate {
                kind = .key
                source = .generate
            }
        case .edit(let credential):
            self.credential = credential
            name = credential.name
            kind = credential.kind
            user = credential.user
            if credential.kind == .key {
                source = .kept
            }
        }
        super.init()
        opened = holds
        if let credential {
            Task { await loadSecrets(credential) }
        }
        makeKey()
    }

    private func loadSecrets(_ credential: Credential) async {
        switch credential.kind {
        case .password:
            savedPassword = await model.hosts.savedSecret(
                .credentialPassword(credential: credential.id))
            // Unless something is typed by then.
            if password.isEmpty { password = savedPassword ?? "" }
        case .key:
            savedPassphrase = await model.hosts.savedSecret(.passphrase(credential: credential.id))
            if passphrase.isEmpty { passphrase = savedPassphrase ?? "" }
            publicKey = await model.hosts.store.publicKey(credential: credential.id)
        case .agent:
            break
        }
    }

    private struct Holds: Equatable {
        let name: String
        let kind: CredentialKind
        let user: String
        let source: KeySource
        let keyText: String
    }

    private var holds: Holds {
        Holds(name: comment, kind: kind, user: trimmed(user), source: source, keyText: keyText)
    }

    override var changed: Bool {
        holds != opened || password != (savedPassword ?? "")
            || passphrase != (savedPassphrase ?? "")
    }

    /// What a generated key's public key ends in: the credential's name, as
    /// the desktop puts it.
    var comment: String { trimmed(name) }

    func choose(_ source: KeySource) {
        self.source = source
        makeKey()
    }

    func choose(_ algorithm: KeyAlgorithm) {
        self.algorithm = algorithm
        makeKey()
    }

    /// Another kind of key is made anew, and one made for nothing goes.
    private func makeKey() {
        making?.cancel()
        newKey = nil
        guard source == .generate else { return }
        let algorithm = algorithm
        making = Task {
            do {
                let made = try await model.hosts.store.generateKey(algorithm: algorithm)
                if !Task.isCancelled { newKey = made }
            } catch {
                guard !Task.isCancelled else { return }
                trouble = Trouble(title: String(localized: "出错了"), reason: Describe.store(error))
            }
        }
    }

    /// The text of a key file the user picked, read this once: the file
    /// itself is never changed.
    func read(_ file: Result<URL, Error>) {
        let title = String(localized: "出错了")
        switch file {
        case .failure(let error):
            trouble = Trouble(title: title, reason: error.localizedDescription)
        case .success(let url):
            let access = url.startAccessingSecurityScopedResource()
            defer {
                if access { url.stopAccessingSecurityScopedResource() }
            }
            guard let data = try? Data(contentsOf: url), data.count <= Self.keyFileLimit,
                let text = String(data: data, encoding: .utf8)
            else {
                trouble = Trouble(title: title, reason: String(localized: "无法读取这个文件，请选择私钥文件"))
                return
            }
            keyText = text
        }
    }

    /// Larger than any private key.
    private static let keyFileLimit = 64 * 1024

    override func end() {
        making?.cancel()
        newKey = nil
    }

    private func problem(_ field: Field) -> String? {
        switch field {
        case .name:
            return comment.isEmpty ? Describe.store(StoreError.Credential(problem: .name)) : nil
        case .key:
            guard kind == .key else { return nil }
            switch source {
            case .kept:
                return nil
            case .paste:
                switch pasted {
                case nil: return Describe.key(.Empty)
                case .failure(let problem): return Describe.key(problem)
                case .success: return nil
                }
            case .generate:
                return newKey == nil ? String(localized: "密钥还在生成，请稍候") : nil
            }
        }
    }

    /// Saves the credential, and then tells `done` which it is.
    func save(_ done: @escaping (UInt64) -> Void) {
        guard checks.pass() else { return }
        let phrase = passphrase.isEmpty ? nil : passphrase
        let key: KeyChange =
            switch (kind, source, newKey) {
            case (.key, .kept, _): .keep(passphrase: change(passphrase, saved: savedPassphrase))
            case (.key, .paste, _): .text(text: keyText, passphrase: phrase)
            case (.key, .generate, let made?): .generated(key: made, passphrase: phrase)
            default: .keep(passphrase: .keep)
            }
        attempt(String(localized: "无法保存"), Describe.store) { [self] in
            done(
                try await model.hosts.saveCredential(
                    id: credential?.id,
                    draft: CredentialDraft(name: comment, kind: kind, user: trimmed(user)), key: key,
                    password: kind == .password ? change(password, saved: savedPassword) : .keep))
        }
    }

    /// What saving does to a secret the form showed as `saved`.
    private func change(_ typed: String, saved: String?) -> SecretChange {
        guard typed != (saved ?? "") else { return .keep }
        return typed.isEmpty ? .clear : .set(value: typed)
    }

    private static func check(_ text: String) -> Result<PrivateKeyInfo, KeyProblem>? {
        guard !trimmed(text).isEmpty else { return nil }
        return Result { try checkPrivateKey(text: text) }
            .mapError { $0 as? KeyProblem ?? .Unreadable }
    }
}
