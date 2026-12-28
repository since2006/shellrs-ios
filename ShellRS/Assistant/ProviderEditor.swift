import ShellRSCore
import SwiftUI

/// The page of the model service form, as the desktop's dialog: in the
/// settings, or beside a terminal in the assistant.
struct ProviderEditor: View {
    let slot: FormSlot
    @Bindable var form: ProviderForm
    let place: FormPlace

    var body: some View {
        FormPage(
            slot, form, place,
            form.provider == nil ? String(localized: "新建模型服务") : String(localized: "编辑模型服务"),
            save: { form.save { slot.close(form) } }
        ) {
            FormSection { service }
            FormSection(String(localized: "模型")) { Models(form: form) }
            FormSection(note: String(localized: "用第一个模型发一次简短的请求，不保存。")) {
                TryRow(
                    label: String(localized: "测试连接"), icon: .botMessageSquare,
                    doing: form.checking != nil ? String(localized: "正在测试…") : nil,
                    stop: form.forget
                ) {
                    endTyping()
                    form.check()
                } outcome: {
                    if let checked = form.checked {
                        // Held, it is selected, to copy what the service said.
                        Notice(checked.text, checked.kind, copies: checked.kind == .bad)
                    }
                }
            }
        }
        // What was tried is not what the form holds any more.
        .onChange(of: form.tried) { form.forget() }
    }

    @ViewBuilder private var service: some View {
        FormField(
            label: String(localized: "名称"), text: $form.name,
            placeholder: String(localized: "如 DeepSeek"), check: form.checks.on(.name))
        SelectField(label: String(localized: "预设"), values: aiPresets(), chosen: form.preset) {
            $0.label
        } choose: {
            form.choose($0)
        }
        SelectField(
            label: String(localized: "接口类型"), values: AiProtocol.all, chosen: form.apiType
        ) {
            $0.label
        } choose: {
            form.apiType = $0
        }
        FormField(
            label: String(localized: "地址"),
            text: Binding(get: { form.baseUrl }, set: { form.typeAddress($0) }), kind: .address,
            placeholder: "https://", check: form.checks.on(.address), note: endpoint)
        FormField(
            label: "API Key", text: $form.apiKey, kind: .secret,
            placeholder: form.provider == nil
                ? String(localized: "本地服务可以不填") : String(localized: "留空则保持原来的 API Key"))
    }

    private var endpoint: String {
        let address = trimmed(form.baseUrl)
        return address.isEmpty
            ? String(localized: "请求发到地址后面加 \(form.apiType.path)；地址里已有版本号（如 /v1、/v4）时不再加 /v1")
            : String(localized: "请求发到 \(aiEndpoint(protocol: form.apiType, baseUrl: address))")
    }
}

/// The service's models, typed or read from it, dragged into the user's
/// order.
private struct Models: View {
    @Bindable var form: ProviderForm
    @FocusState private var typing: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            CardColumn {
                ReorderRows(items: form.models) { from, to in
                    form.models.insert(form.models.remove(at: from), at: to)
                } row: { _, model, handle in
                    row(model, handle)
                }
                ActionRow(String(localized: "添加模型"), icon: .plus) { form.addModel() }
                CardLine()
                if form.fetching != nil {
                    DoingLine(text: String(localized: "正在读取模型…"), stop: form.stopFetching)
                        .padding(.leading, Space.x16)
                        .padding(.trailing, Space.x4)
                        .frame(minHeight: Dimens.rowSetting)
                } else {
                    ActionRow(String(localized: "刷新模型"), icon: .refreshCw, action: form.fetch)
                }
            }
            if let wrong = form.checks.of(.models) {
                Notice(wrong, .bad)
            } else if let fetched = form.fetched {
                Notice(fetched.text, fetched.kind, copies: fetched.kind == .bad)
            } else if form.models.isEmpty {
                Hint(String(localized: "还没有模型。点「添加模型」填写，或点「刷新模型」从服务读取。"))
            }
        }
        .wanted(by: form.checks.on(.models))
        .onChange(of: form.newRow) { _, added in
            if let added {
                typing = added
                form.newRow = nil
            }
        }
    }

    /// A model's name, typed in its row of the card.
    private func row(_ model: ProviderForm.ModelRow, _ handle: DragHandle) -> some View {
        let label = String(localized: "模型名称")
        let name = Binding {
            form.models.first { $0.id == model.id }?.name ?? ""
        } set: { typed in
            if let index = form.models.firstIndex(where: { $0.id == model.id }) {
                form.models[index].name = typed
            }
        }
        return HStack(spacing: Space.x12) {
            handle
            TextField(label, text: name, prompt: Text(label).foregroundStyle(Palette.textMuted))
                .type(.code)
                .tint(Palette.accent)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .submitLabel(.done)
                .focused($typing, equals: model.id)
            IconAction(.x, String(localized: "移除"), size: Dimens.icon) {
                form.models.removeAll { $0.id == model.id }
            }
        }
        .padding(.leading, Space.x12)
        .padding(.trailing, Space.x4)
        .frame(minHeight: Dimens.rowSetting)
    }
}
