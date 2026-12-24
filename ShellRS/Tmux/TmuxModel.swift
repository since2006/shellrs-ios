import Foundation
import Observation
import ShellRSCore

/// tmux beside a terminal: its host's sessions with the one the terminal is
/// in, as the desktop's right sidebar has them: those of the user the
/// terminal is now, another than the login after `sudo -i`. Read on a
/// channel of the terminal's own connection when the tool shows, on 刷新 and
/// after a command.
///
/// A terminal not in tmux is attached by typing the command into it
/// (`type`, which says why not): only the terminal can hold the session. In
/// one that is, what is typed goes to the program in the pane, so its tmux
/// client is told beside the shell. As Android's `TmuxModel`.
@MainActor
@Observable
final class TmuxModel {
    struct Read: Equatable {
        let version: String
        let sessions: [TmuxSession]
        /// The id of the session the terminal is in.
        let current: String?
        /// The terminal's own tmux client, while it is in one.
        let client: String?
        /// Whose sessions they are, when not the login's.
        let user: TmuxUser?
    }

    /// The host's sessions as last read; none before, without tmux there, and
    /// where they are not the login's to see.
    private(set) var read: Read?
    /// Why the last reading gave none.
    private(set) var unread: ToolProblem?
    private(set) var reading = false
    /// What a command could not do, until the user has seen it.
    var problem: String?
    /// What a command did that nothing else shows, until said.
    var notice: String?

    @ObservationIgnored private let exec: HostExec
    @ObservationIgnored private let type: (String) -> String?
    @ObservationIgnored private var job: Task<Void, Never>?

    /// The user the commands run as, when not the login.
    private var uid: UInt32? { read?.user?.uid }

    /// tmux attaches a moment after its command is typed.
    private static let afterTyping: Duration = .seconds(1)

    init(exec: @escaping HostExec, type: @escaping (String) -> String?) {
        self.exec = exec
        self.type = type
    }

    /// Reads the sessions again, `after` a while.
    func refresh(after: Duration = .zero) {
        job?.cancel()
        reading = true
        if unread == .notConnected {
            unread = nil
        }
        job = Task {
            try? await Task.sleep(for: after)
            let parsed: Result<TmuxReading, Error>
            do {
                parsed = .success(parseTmux(output: try await exec(tmuxCommand())))
            } catch {
                parsed = .failure(error)
            }
            guard !Task.isCancelled else { return }
            reading = false
            switch parsed {
            case .success(.sessions(let version, let sessions, let current, let client, let user)):
                read = Read(
                    version: version, sessions: sessions, current: current, client: client, user: user)
                unread = nil
            case .success(.missing):
                read = nil
                unread = .missing
            case .success(.denied(let user)):
                // What was read before is another user's.
                read = nil
                unread = .failed(String(localized: "终端当前是 \(user.name)，登录用户无权查看它的 tmux 会话。"))
            case .success(.failed(let refusal)):
                unread = .failed(String(localized: "无法列出 tmux 会话：\(Describe.tmux(refusal))"))
            case .success(.unsupported):
                unread = .unsupported(nil)
            case .failure(let error):
                unread = ToolProblem(error)
            }
        }
    }

    /// The terminal into `session`; `entered` once it is.
    func attach(_ session: TmuxSession, entered: @escaping () -> Void) {
        guard let read else { return }
        if read.current == session.id {
            entered()
            return
        }
        let failed = { (why: String) in String(localized: "无法连接 tmux 会话“\(session.name)”：\(why)") }
        if let client = read.client {
            tell(tmuxSwitchCommand(client: client, id: session.id, user: uid), failed: failed, done: entered)
        } else {
            enter(tmuxAttachTyped(session: session), failed: failed, done: entered)
        }
    }

    /// The terminal into a new session called `name`, or numbered by tmux.
    func start(_ name: String?, entered: @escaping () -> Void) {
        guard let read else { return }
        let failed = { (why: String) in String(localized: "无法新建 tmux 会话：\(why)") }
        if let client = read.client {
            tell(tmuxNewCommand(name: name, client: client, user: uid), failed: failed, done: entered)
        } else if let command = tmuxNewTyped(name: name) {
            enter(command, failed: failed, done: entered)
        }
    }

    /// The terminal out of its session, which runs on.
    func detach() {
        guard let client = read?.client else { return }
        tell(tmuxDetachCommand(client: client, user: uid), failed: { String(localized: "无法退出 tmux 会话：\($0)") })
    }

    func rename(_ session: TmuxSession, to name: String) {
        tell(
            tmuxRenameCommand(id: session.id, name: name, user: uid),
            failed: { String(localized: "无法重命名 tmux 会话“\(session.name)”：\($0)") })
    }

    /// Ends `session` and every program in it.
    func kill(_ session: TmuxSession) {
        tell(
            tmuxKillCommand(id: session.id, user: uid),
            failed: { String(localized: "无法结束 tmux 会话“\(session.name)”：\($0)") }
        ) { [weak self] in
            self?.notice = String(localized: "tmux 会话“\(session.name)”已结束")
        }
    }

    /// Why a session cannot be called `name`, a new one or `renaming`: none
    /// when it can. An empty name lets tmux number a new one.
    func nameProblem(_ name: String, renaming: TmuxSession? = nil) -> String? {
        if name.isEmpty {
            return renaming == nil ? nil : String(localized: "请输入会话名称")
        }
        if !isTmuxName(name: name) {
            return String(localized: "名称只能用字母、数字、- 和 _，且不能以 - 开头")
        }
        if read?.sessions.contains(where: { $0.name == name && $0.id != renaming?.id }) == true {
            return String(localized: "已有名为“\(name)”的会话")
        }
        return nil
    }

    /// Types `command` into the terminal and runs it.
    private func enter(_ command: String, failed: (String) -> String, done: () -> Void) {
        if let why = type(command) {
            problem = failed(why)
            return
        }
        refresh(after: Self.afterTyping)
        done()
    }

    /// Runs `command` beside the shell, and reads the sessions again.
    private func tell(
        _ command: String?, failed: @escaping (String) -> String, done: @escaping () -> Void = {}
    ) {
        guard let command else { return }
        Task {
            let why: String?
            do {
                why = tmuxRefusal(output: try await exec(command)).map(Describe.tmux)
            } catch {
                why = Describe.ssh(error)
            }
            if let why {
                problem = failed(why)
            } else {
                done()
            }
            refresh()
        }
    }
}
