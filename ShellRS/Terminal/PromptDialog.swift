import ShellRSCore
import SwiftUI

extension View {
    /// Asks what a login does, over itself, while there is a `prompt`; `login`
    /// is who logs in where. `dark` over a terminal, as that is; from a part
    /// of a window it is asked `over` all of it.
    func asksLogin(
        _ prompt: Prompt?, _ login: String, dark: Bool = false, over: Bool = false,
        answer: @escaping (PromptReply) -> Void
    ) -> some View {
        raises(
            over ? prompt.map { PromptDialog(prompt: $0, login: login, answer: answer).id($0.id) } : nil
        )
        .overlay {
            ZStack {
                if let prompt, !over {
                    PromptDialog(prompt: prompt, login: login, answer: answer)
                        .id(prompt.id)
                        .transition(.opacity)
                        .transformEnvironment(\.colorScheme) { if dark { $0 = .dark } }
                }
            }
            .animation(.easeOut(duration: pressTime), value: prompt?.id)
        }
    }
}

/// What the logins ask, over the whole window: the terminal's in sight, and
/// that of the host 状态 reads once the user answers it.
struct LoginPrompts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        let session = model.sessionAsking
        content
            .asksLogin(asked, model.monitorAnswered?.host.subtitle ?? "") { reply in
                model.monitorAnswered?.answer(reply)
                model.monitorAnswered = nil
            }
            .asksLogin(session?.prompt, session?.host.subtitle ?? "", dark: true) {
                session?.answer($0)
            }
            .onChange(of: asked == nil) { _, gone in
                // Answered or gone meanwhile.
                if gone { model.monitorAnswered = nil }
            }
    }

    private var asked: Prompt? {
        guard case .asking(let prompt) = model.monitorAnswered?.state else { return nil }
        return prompt
    }
}

/// What a login asks: whether to trust the server's key, or a password,
/// passphrase or the server's own questions. 取消 cancels the login.
private struct PromptDialog: View {
    let prompt: Prompt
    let login: String
    let answer: (PromptReply) -> Void
    @State private var answers: [String]
    @FocusState private var focused: Int?

    init(prompt: Prompt, login: String, answer: @escaping (PromptReply) -> Void) {
        self.prompt = prompt
        self.login = login
        self.answer = answer
        let count =
            switch prompt.kind {
            case .password, .passphrase: 1
            case .keyboardInteractive(_, _, let fields, _): fields.count
            case .unknownHost, .hostKeyChanged: 0
            }
        _answers = State(initialValue: Array(repeating: "", count: count))
    }

    var body: some View {
        QuestionDialog(
            question: Question(
                title: title, text: text,
                answers: [Question.Answer(confirm, .primary, action: submit)],
                cancel: { answer(.cancel) })
        ) {
            VStack(alignment: .leading, spacing: Space.x12) { content }
        }
        .task {
            // Once it is there, and what had the keyboard has let it go.
            focused = answers.isEmpty ? nil : 0
        }
    }

    @ViewBuilder
    private var content: some View {
        if answers.isEmpty, let jumpHost = prompt.jumpHost {
            fact(String(localized: "跳板主机"), jumpHost)
        }
        switch prompt.kind {
        case .unknownHost(let host, let port, let algorithm, let print):
            fact(String(localized: "地址"), "\(host):\(port)")
            fact(String(localized: "算法"), algorithm)
            fingerprint(print)
        case .hostKeyChanged(let host, let port, let algorithm, let old, let print):
            fact(String(localized: "地址"), "\(host):\(port)")
            fact(String(localized: "算法"), algorithm)
            Text("已保存指纹").type(.note, Palette.textMuted)
            ForEach(old, id: \.self) { fingerprint($0) }
            Text("服务器当前指纹").type(.note, Palette.textMuted)
            fingerprint(print)
        case .password(let savedRejected):
            field(
                0, String(localized: "密码"), .secret,
                error: savedRejected ? String(localized: "已保存的密码被服务器拒绝，请重新输入") : nil)
        case .passphrase(let keyPath, let savedRejected):
            field(
                0, String(localized: "口令"), .secret,
                error: savedRejected ? String(localized: "已保存的口令无法解开 \(keyPath)，请重新输入") : nil)
        case .keyboardInteractive(_, _, let fields, let savedPasswordRejected):
            ForEach(Array(fields.enumerated()), id: \.offset) { index, each in
                field(index, each.label, each.echo ? .plain : .secret)
            }
            if savedPasswordRejected {
                Notice(String(localized: "已保存的密码被服务器拒绝，请重新输入"), .bad)
            }
        }
    }

    private func field(
        _ index: Int, _ label: String, _ kind: FieldKind, error: String? = nil
    ) -> some View {
        let last = index == answers.count - 1
        return FormField(
            label: label, text: $answers[index], kind: kind, error: error,
            content: kind == .secret ? .password : nil, submit: last ? .go : .next,
            done: { last ? submit() : (focused = index + 1) },
            place: .init(focus: $focused, index: index))
    }

    private func fact(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: Space.x12) {
            Text(label)
                .type(.note, Palette.textMuted)
            Text(verbatim: value)
                .type(.code)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .accessibilityElement(children: .combine)
    }

    private func fingerprint(_ print: String) -> some View {
        Text(verbatim: print)
            .type(.code, Palette.textSoft)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Space.x12)
            .padding(.vertical, Space.x8)
            .background(
                Palette.bg, in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous))
    }

    private var title: String {
        switch prompt.kind {
        case .unknownHost: String(localized: "首次连接此主机")
        case .hostKeyChanged: String(localized: "服务器主机密钥已变更")
        case .password: String(localized: "SSH 登录")
        case .passphrase: String(localized: "私钥口令")
        case .keyboardInteractive(let name, _, _, _):
            name.isEmpty ? String(localized: "SSH 登录") : name
        }
    }

    private var text: String {
        let who = prompt.jumpHost ?? login
        return switch prompt.kind {
        case .unknownHost: String(localized: "确认指纹和服务器的一致后再信任。信任后保存在 ShellRS 里，下次不再询问。")
        case .hostKeyChanged:
            String(localized: "服务器重装过或换过密钥时，更新后即可连接。否则可能有人在冒充这台服务器，请先核实。")
        case .password: who
        case .passphrase(let keyPath, _): String(localized: "请输入 \(keyPath) 的口令")
        case .keyboardInteractive(_, let instructions, _, _):
            instructions.isEmpty ? who : instructions
        }
    }

    private var confirm: String {
        switch prompt.kind {
        case .unknownHost: String(localized: "信任并连接")
        case .hostKeyChanged: String(localized: "更新并连接")
        case .password, .passphrase, .keyboardInteractive: String(localized: "登录")
        }
    }

    private func submit() {
        switch prompt.kind {
        case .unknownHost, .hostKeyChanged:
            answer(.trustAndSave)
        case .password, .passphrase, .keyboardInteractive:
            answer(.answers(answers: answers))
        }
    }
}
