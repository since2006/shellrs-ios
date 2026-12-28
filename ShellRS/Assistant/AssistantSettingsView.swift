import ShellRSCore
import SwiftUI

/// 设置 › AI 助手, as the desktop's: 启用 AI 助手 first, then the model
/// services (which sync), the model new conversations use and 批准方式
/// (this device's own), and deleting every conversation.
struct AssistantSettingsView: View {
    let assistant: AssistantModel
    let back: (() -> Void)?

    /// What the page asks before it does it.
    private enum Asked {
        case delete(AiProvider)
        case fullAccess
        case deleteAll
    }

    @Environment(AppModel.self) private var model
    @State private var asked: Asked?
    @State private var failure: String?

    var body: some View {
        @Bindable var assistant = assistant
        DetailList(String(localized: "AI 助手"), back: back) {
            FormSection(
                note: String(localized: "打开后才能在 SSH 终端旁使用 AI 助手：它读取终端，按批准方式在这台主机上执行命令、读取文件。")
            ) {
                CardColumn {
                    SwitchRow(String(localized: "启用 AI 助手"), on: $assistant.enabled)
                }
            }
            .padding(.bottom, Space.x20)
            providers
            if let chosen = assistant.defaultModel {
                FormSection(
                    String(localized: "默认模型"), note: String(localized: "新对话用这个模型，每个对话里也可以换。")
                ) {
                    CardColumn { DefaultModel(assistant: assistant, chosen: chosen) }
                }
                .padding(.bottom, Space.x20)
            }
            FormSection(String(localized: "批准方式")) {
                CardColumn { approvals }
            }
            .padding(.bottom, Space.x20)
            FormSection(String(localized: "对话"), note: String(localized: "对话只存在这台设备上，不同步。")) {
                CardColumn {
                    ActionRow(String(localized: "删除全部对话…"), danger: true) { asked = .deleteAll }
                }
            }
        }
        .prompts(question)
    }

    /// Rows of the page's list, for a swipe to edit or delete one.
    @ViewBuilder private var providers: some View {
        SectionTitle(String(localized: "模型服务"))
        ForEach(Array(assistant.providers.enumerated()), id: \.element.publicId) { index, provider in
            LinkRow(provider.name, note: provider.summary, mono: true) { edit(provider) }
                .cardPart(first: index == 0, last: false)
                .swipeActions {
                    SwipeAction("删除", .trash, Palette.dangerFill) { asked = .delete(provider) }
                }
                .swipeActions(edge: .leading) {
                    SwipeAction("编辑", .pencil, Palette.control) { edit(provider) }
                }
        }
        ActionRow(String(localized: "新建模型服务…"), icon: .plus) { edit(nil) }
            .cardPart(first: assistant.providers.isEmpty, last: true)
        Hint(
            assistant.providers.isEmpty
                ? String(localized: "还没有模型服务。添加 Anthropic、OpenAI 或兼容它们的服务，如 DeepSeek、电脑上的 Ollama。")
                : String(localized: "模型服务和它们的 API Key 开启同步时会同步到其他设备。")
        )
        .padding(.horizontal, Space.x4)
        .padding(.top, Space.x6)
        .padding(.bottom, Space.x20)
    }

    @ViewBuilder private var approvals: some View {
        ForEach(Array(Approval.all.enumerated()), id: \.element) { index, approval in
            if index > 0 { CardLine() }
            ChoiceRow(
                label: approval.label, note: approval.note, chosen: assistant.approval == approval
            ) {
                if approval == .fullAccess, assistant.approval != .fullAccess {
                    asked = .fullAccess
                } else {
                    assistant.approval = approval
                }
            }
        }
    }

    private func edit(_ provider: AiProvider?) {
        model.settingsForms.open(ProviderForm(provider, assistant))
    }

    private var question: Question? {
        if let failure {
            return .problem(String(localized: "出错了"), failure) { self.failure = nil }
        }
        let no = { asked = nil }
        switch asked {
        case nil:
            return nil
        case .delete(let provider)?:
            return Question(
                title: String(localized: "删除模型服务「\(provider.name)」？"),
                text: String(localized: "它的 API Key 也会从钥匙串删除，开启同步时其他设备上的也会删除。用过它的对话还在。"),
                answers: [
                    Question.Answer(String(localized: "删除"), .danger) {
                        no()
                        do {
                            try assistant.delete(provider)
                        } catch {
                            failure = Describe.store(error)
                        }
                    }
                ], cancel: no)
        case .fullAccess?:
            return Question(
                title: String(localized: "改为完全访问权限？"),
                text: String(
                    localized: "模型执行任何命令、读取任何文件都不再询问，包括删除文件、停止服务和重启。服务器上的内容可能诱导模型做这些事。"),
                answers: [
                    Question.Answer(String(localized: "改为完全访问权限"), .danger) {
                        no()
                        assistant.approval = .fullAccess
                    }
                ], cancel: no)
        case .deleteAll?:
            return Question(
                title: String(localized: "删除全部对话？"),
                text: String(localized: "这台设备上保存的 AI 助手对话都会删除，不能恢复。"),
                answers: [
                    Question.Answer(String(localized: "删除全部对话"), .danger) {
                        no()
                        do {
                            try assistant.deleteAllConversations()
                        } catch {
                            failure = Describe.assistant(error)
                        }
                    }
                ], cancel: no)
        }
    }
}

/// The model new conversations use, picked from each service's.
private struct DefaultModel: View {
    let assistant: AssistantModel
    let chosen: ModelChoice
    @Environment(Floating.self) private var floating
    @Environment(\.colorScheme) private var scheme
    @State private var frame = CGRect.zero

    var body: some View {
        LinkRow(chosen.model, value: chosen.provider.name, end: .chevronsUpDown) {
            floating.show(items, at: .under(frame), width: 280, scheme: scheme)
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            frame = $0
        }
    }

    private var items: [MenuItem] {
        assistant.choices.flatMap { provider, models in
            [.heading(provider.name)]
                + models.map { choice in
                    .choice(choice.model, chosen: choice.isSame(as: chosen), mono: true) {
                        assistant.setDefaultModel(choice)
                    }
                }
        }
    }
}
