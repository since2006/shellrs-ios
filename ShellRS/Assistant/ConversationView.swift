import ShellRSCore
import SwiftUI

/// The messages, the answer streaming in, and how the turn stands; it
/// follows the latest until scrolled up.
struct ConversationView: View {
    let chat: ChatModel
    let session: TerminalSession
    /// A command went to the terminal's line, or why it did not.
    let entered: (String?) -> Void
    @State private var follow = true

    private static let bottom = "bottom"

    var body: some View {
        let shown = chat.messages.filter { $0.role != .toolResults }
        let results = chat.results
        let asked = shown.filter { $0.role == .user }.count
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: Space.x16) {
                    ForEach(shown, id: \.seq) { message in
                        switch message.role {
                        case .user:
                            UserBubble(text: message.text)
                        case .assistant:
                            Answer(
                                chat: chat, session: session, message: message, results: results,
                                insert: insert,
                                entered: entered)
                        case .toolResults:
                            EmptyView()
                        }
                    }
                    if chat.busy, !chat.streaming.isEmpty || !chat.thinking.isEmpty {
                        Streaming(chat: chat, insert: insert)
                            .id(chat.streamKey)
                    }
                    Now(chat: chat)
                    Color.clear
                        .frame(height: 1)
                        .id(Self.bottom)
                }
                .padding(.horizontal, Space.x16)
                .padding(.vertical, Space.x8)
            }
            .defaultScrollAnchor(.bottom)
            .scrollDismissesKeyboard(.interactively)
            .modifier(FollowsLatest(follow: $follow))
            // What the user just asked, or another conversation, is shown at
            // the bottom.
            .onChange(of: asked) { follow = true }
            .onChange(of: chat.conversation) { follow = true }
            // Following, whatever made the list longer: streamed words, a
            // call's card, a finished answer.
            .onChange(of: Growth(chat: chat, shown: shown.count), initial: true) {
                if follow {
                    proxy.scrollTo(Self.bottom, anchor: .bottom)
                }
            }
            .onChange(of: follow) {
                if follow {
                    withAnimation {
                        proxy.scrollTo(Self.bottom, anchor: .bottom)
                    }
                }
            }
            .overlay(alignment: .bottomTrailing) {
                if !follow {
                    IconAction(.arrowDown, String(localized: "跳到最新"), size: Dimens.icon) {
                        follow = true
                    }
                    .floatingCard(RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
                    .padding(Space.x12)
                }
            }
        }
    }

    private func insert(_ code: String) {
        entered(session.enterCommand(code, run: false))
    }

    /// What makes the conversation longer.
    private struct Growth: Equatable {
        let shown: Int
        let streaming: Int
        let thinking: Int
        let calls: [String]
        let busy: Bool
        let status: ChatModel.Status?

        @MainActor
        init(chat: ChatModel, shown: Int) {
            self.shown = shown
            streaming = chat.streaming.count
            thinking = chat.thinking.count
            calls = chat.calls.map { "\($0.key):\($0.value.phase)" }.sorted()
            busy = chat.busy
            status = chat.status
        }
    }
}

/// Stops following the latest once the user scrolls, and follows again
/// back at the bottom. iOS 17 has no way to tell, and always follows.
private struct FollowsLatest: ViewModifier {
    @Binding var follow: Bool

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content
                .onScrollPhaseChange { _, phase in
                    if phase == .interacting {
                        follow = false
                    }
                }
                .onScrollGeometryChange(for: Bool.self) { geometry in
                    geometry.contentOffset.y + geometry.containerSize.height
                        >= geometry.contentSize.height - 24
                } action: { _, atBottom in
                    if atBottom {
                        follow = true
                    }
                }
        } else {
            content
        }
    }
}

/// What the user asked.
private struct UserBubble: View {
    let text: String

    var body: some View {
        Text(verbatim: text)
            .type(.body)
            .textSelection(.enabled)
            .padding(.horizontal, 14)
            .padding(.vertical, Space.x8)
            .background(
                Palette.selected,
                in: UnevenRoundedRectangle(
                    topLeadingRadius: Radius.lg, bottomLeadingRadius: Radius.lg,
                    bottomTrailingRadius: 4, topTrailingRadius: Radius.lg, style: .continuous)
            )
            .padding(.leading, 48)
            .frame(maxWidth: .infinity, alignment: .trailing)
    }
}

/// A model's answer: its words, then the calls it made, each with how it
/// went.
private struct Answer: View {
    let chat: ChatModel
    let session: TerminalSession
    let message: AssistantMessage
    let results: [String: AssistantToolResult]
    let insert: (String) -> Void
    let entered: (String?) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            if !message.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                MarkdownText(text: message.text, insert: insert)
            }
            ForEach(message.calls, id: \.id) { call in
                CallRow(
                    chat: chat, session: session, tool: call, result: results[call.id],
                    entered: entered)
            }
        }
    }
}

/// A call the model made: what it does in a line, how it went; tapped, the
/// command and what came back. Asked about, its card.
private struct CallRow: View {
    let chat: ChatModel
    let session: TerminalSession
    let tool: AssistantToolCall
    let result: AssistantToolResult?
    let entered: (String?) -> Void
    @State private var expanded = false

    var body: some View {
        let live = chat.calls[tool.id]
        if let call = live?.call ?? callOf(tool) {
            let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
            if let live, live.phase == .asking {
                ApprovalCard(
                    chat: chat, session: session, id: tool.id, live: live, entered: entered)
            } else {
                VStack(alignment: .leading, spacing: 0) {
                    Button {
                        expanded.toggle()
                    } label: {
                        HStack(spacing: Space.x8) {
                            LucideIcon(call.icon, size: Dimens.iconSm, color: Palette.textSoft)
                            Text(verbatim: call.summary)
                                .type(call.isCommand ? .code : .note, Palette.textSoft)
                                .lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            CallState(live: live, result: result)
                        }
                        .padding(.horizontal, Space.x12)
                        .frame(minHeight: Dimens.touch)
                    }
                    .buttonStyle(PressStyle(radius: 0))
                    .accessibilityElement(children: .combine)
                    .accessibilityValue(expanded ? Text("已展开") : Text("已折叠"))
                    if expanded {
                        CardLine()
                        details(call)
                    }
                }
                .clipShape(shape)
                .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
            }
        }
    }

    private func details(_ call: AssistantCall) -> some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            switch call {
            case .runCommand(let command, let cwd, _):
                Text(verbatim: "$ " + (cwd.map { "cd -- '\($0)' && " } ?? "") + command)
                    .type(.code)
            case .readFile(let path):
                Text(verbatim: path)
                    .type(.code)
            case .readTerminal:
                EmptyView()
            }
            if let output = result?.output.trimmingTrailingWhitespace, !output.isEmpty {
                let lines = output.count { $0 == "\n" } + 1
                ScrollView(lines > Self.lines ? [.horizontal, .vertical] : .horizontal) {
                    Text(verbatim: output)
                        .type(.code, Palette.textMuted)
                        .fixedSize()
                }
                .frame(maxHeight: lines > Self.lines ? 280 : nil)
            }
        }
        .textSelection(.enabled)
        .padding(Space.x12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.bg)
    }

    /// More of an output than this scrolls.
    private static let lines = 14
}

/// How a call stands, in a word.
private struct CallState: View {
    let live: ChatModel.LiveCall?
    let result: AssistantToolResult?

    var body: some View {
        if let status = result?.status {
            switch status {
            case .ok: said(String(localized: "完成"))
            case .error: said(String(localized: "失败"), Palette.danger)
            case .denied: said(String(localized: "已拒绝"))
            case .cancelled: said(String(localized: "已取消"))
            }
        } else if live?.phase == .running {
            said(String(localized: "执行中…"))
        }
    }

    private func said(_ words: String, _ color: Color = Palette.textMuted) -> some View {
        Text(verbatim: words)
            .type(.note, color)
            .fixedSize()
    }
}

/// What the model would run or read, asked about: where, what, whether it
/// may do harm, and the user's answers.
private struct ApprovalCard: View {
    let chat: ChatModel
    let session: TerminalSession
    let id: String
    let live: ChatModel.LiveCall
    let entered: (String?) -> Void

    var body: some View {
        let call = live.call
        let kinds: [String]? =
            if case .runCommand(let command, _, _) = call {
                assistantCommandKinds(command: command)
            } else {
                nil
            }
        CardColumn {
            VStack(alignment: .leading, spacing: Space.x12) {
                HStack(alignment: .top, spacing: Space.x8) {
                    LucideIcon(
                        live.dangerous ? .shieldAlert : .circleQuestionMark, size: 18,
                        color: live.dangerous ? Palette.warn : Palette.textSoft,
                        weight: Lucide.Weight.strong)
                    Text(ask(call))
                        .type(.note)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                Text(verbatim: call.subject)
                    .type(.code)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if case .runCommand(_, let cwd?, _) = call {
                    Text("目录：\(cwd)")
                        .type(.note, Palette.textMuted)
                }
                HStack(spacing: Space.x12) {
                    ActionButton(String(localized: "拒绝"), kind: .secondary, wide: true) {
                        chat.deny(id)
                    }
                    ActionButton(
                        call.isFile ? String(localized: "读取") : String(localized: "执行"), wide: true
                    ) {
                        chat.approve(id, remember: false)
                    }
                }
                VStack(spacing: 0) {
                    ActionButton(always(call, kinds), kind: .plain, wide: true) {
                        chat.approve(id, remember: true)
                    }
                    if call.isCommand {
                        ActionButton(String(localized: "插入终端"), kind: .plain, wide: true) {
                            entered(chat.insert(id))
                        }
                        .disabled(session.state != .connected)
                    }
                    if let kinds, !kinds.isEmpty {
                        Text("之后本对话里的 \(kinds.joined(separator: String(localized: "、"))) 命令都直接执行")
                            .type(.note, Palette.textMuted)
                            .multilineTextAlignment(.center)
                            .padding(.top, Space.x4)
                    }
                }
            }
            .padding(Space.x16)
        }
    }

    private func ask(_ call: AssistantCall) -> String {
        guard live.dangerous else {
            return call.isFile
                ? String(localized: "AI 助手想读取这个文件") : String(localized: "AI 助手想执行这条命令")
        }
        return call.isFile
            ? String(localized: "这个文件可能有密码、密钥这类机密，请看清再读取。")
            : String(localized: "这条命令可能删除、改写或停止服务器上的东西，请看清再执行。")
    }

    private func always(_ call: AssistantCall, _ kinds: [String]?) -> String {
        call.isFile
            ? String(localized: "读取，本对话不再问这个文件")
            : kinds != nil
                ? String(localized: "执行，本对话不再问相似命令")
                : String(localized: "执行，本对话不再问这条命令")
    }
}

/// The answer streaming in, and its reasoning folded.
private struct Streaming: View {
    let chat: ChatModel
    let insert: (String) -> Void
    @State private var reasoning = false

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            if !chat.thinking.isEmpty {
                Button {
                    reasoning.toggle()
                } label: {
                    HStack(spacing: Space.x4) {
                        FoldMark(open: reasoning)
                        Text("推理过程").type(.note, Palette.textMuted)
                    }
                    .padding(.trailing, Space.x8)
                    .frame(minHeight: Dimens.touch)
                }
                .buttonStyle(PressStyle())
                .accessibilityValue(reasoning ? Text("已展开") : Text("已折叠"))
                if reasoning {
                    Text(verbatim: chat.thinking)
                        .type(.note, Palette.textMuted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            if !chat.streaming.isEmpty {
                MarkdownText(text: chat.streaming, streaming: true, insert: insert)
            }
        }
    }
}

/// How the turn stands: waiting for words, retrying, ended or failed.
private struct Now: View {
    let chat: ChatModel
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            if chat.busy, chat.streaming.isEmpty,
                !chat.calls.values.contains(where: { $0.phase == .asking })
            {
                HStack(spacing: Space.x8) {
                    ProgressView()
                        .controlSize(.small)
                        .tint(Palette.accent)
                    Text("正在思考…")
                        .type(.note, Palette.textMuted)
                }
            }
            switch chat.status {
            case .retrying(let attempt, let of):
                Text("重试中（\(String(attempt))/\(String(of))）…")
                    .type(.note, Palette.textMuted)
            case .ended(_, let text):
                Text(verbatim: text)
                    .type(.note, Palette.textMuted)
                if chat.status?.canContinue == true {
                    ActionButton(ChatModel.goOnWords, kind: .secondary) {
                        chat.goOn()
                    }
                    .disabled(!chat.canSend)
                }
            case .failed(let text, let keyRejected):
                Notice(text, .bad)
                    .textSelection(.enabled)
                if keyRejected, let provider = chat.model?.provider {
                    ActionButton(String(localized: "编辑模型服务"), kind: .secondary) {
                        model.assistantForms.open(ProviderForm(provider, model.assistant))
                    }
                }
            case nil:
                EmptyView()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
