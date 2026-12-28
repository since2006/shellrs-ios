import ShellRSCore
import SwiftUI
import UIKit

/// The conversation beside a terminal, as the desktop's right sidebar has
/// it, or over the terminal where the two do not fit side by side: the
/// messages, the calls the model made and the ones it waits for the user
/// on, and the box to ask in, with the conversation's 批准方式, its model
/// and what it took. Its tools act on the terminal's host.
struct AssistantPane: View {
    let session: TerminalSession
    /// A tap left a command on the terminal's line.
    let typed: () -> Void

    @Environment(AppModel.self) private var model
    @State private var steps: [Step] = []
    /// Why the terminal would not take a command.
    @State private var refused: String?
    @State private var problem: String?
    @State private var asked: Asked?
    @FocusState private var typing: Bool

    private enum Step {
        case history
    }

    var body: some View {
        let assistant = model.assistant
        let hosts = model.hosts
        let id = session.host.id
        let chat = session.openAssistant(assistant) { hosts.host(id) }
        ToolForms(slot: model.assistantForms) { form in
            if let form = form as? ProviderForm {
                ProviderEditor(slot: model.assistantForms, form: form, place: .tool)
            }
        } tool: {
            ToolStack(steps: $steps) {
                conversation(chat, assistant)
            } page: { step in
                switch step {
                case .history:
                    HistoryPage(chat: chat, back: .back($steps), asked: $asked, problem: $problem)
                }
            }
        }
        // A link in an answer asks first: the model wrote it, maybe from
        // what is on the server.
        .environment(
            \.openURL,
            OpenURLAction { url in
                asked = Asked(
                    title: String(localized: "打开这个链接？"), message: url.absoluteString,
                    button: String(localized: "打开")
                ) { UIApplication.shared.open(url) }
                return .handled
            }
        )
        .raises(.tool($asked, $problem))
    }

    private func conversation(_ chat: ChatModel, _ assistant: AssistantModel) -> some View {
        let ready = assistant.enabled && !assistant.providers.isEmpty
        return ToolPage(
            title: !ready ? SideTool.assistant.title
                : chat.title.isEmpty ? String(localized: "新对话") : chat.title
        ) {
            if ready {
                IconAction(.rotateCcwClock, String(localized: "历史对话"), size: Dimens.icon) {
                    typing = false
                    steps.append(.history)
                }
                IconAction(.messageSquarePlus, String(localized: "新建对话"), size: Dimens.icon) {
                    chat.newConversation()
                }
                .disabled(chat.busy)
            }
        } content: {
            if !assistant.enabled {
                EmptyPage(
                    icon: .botMessageSquare, title: String(localized: "AI 助手还没有启用"),
                    text: String(localized: "到「设置 › AI 助手」添加模型服务，再打开「启用 AI 助手」。")
                ) {
                    ActionButton(String(localized: "打开设置")) { model.openAssistantSettings() }
                }
            } else if assistant.providers.isEmpty {
                EmptyPage(
                    icon: .botMessageSquare, title: String(localized: "还没有模型服务"),
                    text: String(localized: "添加一个，就能在这里问这台主机的事。")
                ) {
                    ActionButton(String(localized: "添加模型服务…")) {
                        model.assistantForms.open(ProviderForm(nil, assistant))
                    }
                }
            } else {
                ConversationView(chat: chat, session: session) { why in
                    refused = why
                    if why == nil { typed() }
                }
                .toast($refused, .warn)
                // A tap on the conversation hides the keyboard, as dragging it
                // down does; its buttons go first.
                .contentShape(Rectangle())
                .onTapGesture {
                    typing = false
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    Composer(
                        chat: chat, session: session, typing: $typing, asked: $asked,
                        said: $problem)
                }
            }
        }
    }
}

/// This host's saved conversations: a tap goes on with one.
private struct HistoryPage: View {
    let chat: ChatModel
    let back: IconAction
    @Binding var asked: Asked?
    @Binding var problem: String?
    @State private var conversations: [ConversationInfo]?

    var body: some View {
        ToolPage(title: String(localized: "历史对话"), lead: back) {
        } content: {
            if let conversations, conversations.isEmpty {
                EmptyPage(icon: .messageSquare, title: String(localized: "这台主机还没有对话")) {}
            } else {
                ToolList {
                    ForEach(conversations ?? [], id: \.publicId) { row($0) }
                }
            }
        }
        .onAppear { conversations = chat.history() }
    }

    private func row(_ info: ConversationInfo) -> some View {
        ToolRow(
            source: info.publicId, name: Self.name(info),
            details: "\(info.model) · \(Self.date(info.updatedMs))",
            here: info.publicId == chat.conversation
        ) {
            [
                MenuItem(String(localized: "删除"), .trash, danger: true) { delete(info) }
            ]
        } action: {
            chat.open(info)
            back.action()
        } lead: {
        } tail: {
        }
        .disabled(chat.busy)
        .swipeActions {
            SwipeAction("删除", .trash, Palette.dangerFill) { delete(info) }
        }
    }

    private func delete(_ info: ConversationInfo) {
        asked = Asked(
            title: String(localized: "删除对话「\(Self.name(info))」？"),
            message: String(localized: "只删除这台设备上的这个对话，不能恢复。"),
            button: String(localized: "删除"), danger: true
        ) {
            do {
                try chat.delete(info)
            } catch {
                problem = Describe.assistant(error)
            }
            conversations = chat.history()
        }
    }

    private static func name(_ info: ConversationInfo) -> String {
        info.title.isEmpty ? String(localized: "（未命名）") : info.title
    }

    private static func date(_ milliseconds: Int64) -> String {
        Date(timeIntervalSince1970: Double(milliseconds) / 1000)
            .formatted(date: .abbreviated, time: .shortened)
    }
}
