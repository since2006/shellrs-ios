import ShellRSCore
import SwiftUI

/// Asks, when a host tapped has terminals open already, whether to go to one
/// of them or open another. Over the whole window: the hosts, 状态 and a
/// host's details all open terminals.
struct OpenTerminalPrompt: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.asks(model.askingToOpen.map(question))
    }

    private func question(_ host: Host) -> Question {
        let open = model.sessions(on: host)
        let cancel = { model.askingToOpen = nil }
        let existing = open.enumerated().map { index, session in
            let name =
                open.count == 1
                ? String(localized: "进入已打开的终端")
                : String(localized: "进入终端 \(String(index + 1))")
            // Only one connected is what one expects of an open terminal;
            // which of several is which has to be said.
            let said =
                open.count == 1 && session.state == .connected
                ? name : "\(name) · \(state(of: session))"
            return Question.Answer(said, open.count == 1 ? .primary : .secondary) {
                cancel()
                model.show(session)
            }
        }
        return Question(
            title: String(localized: "“\(host.title)”已有打开的终端"),
            text: String(localized: "进入已打开的终端，还是新开一个？"),
            answers: existing + [
                Question.Answer(String(localized: "新开终端"), .secondary) {
                    cancel()
                    do {
                        try model.connect(host)
                    } catch {
                        model.hostListState.failure = Describe.store(error)
                    }
                }
            ],
            stacked: true,
            cancel: cancel)
    }

    /// In a word: why one ended is too long for a button.
    private func state(of session: TerminalSession) -> String {
        switch session.state {
        case .connecting: String(localized: "正在连接…")
        case .connected: String(localized: "已连接")
        case .closed: String(localized: "已断开连接")
        }
    }
}
