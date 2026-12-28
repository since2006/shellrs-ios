import Foundation
import Observation
import ShellRSCore

/// What the model service form holds, as the desktop's dialog does: a
/// preset only fills in the API type and the address, and which one the
/// form shows follows the address. A new service starts as OpenAI's. 刷新模型
/// reads the models the service lists, 测试连接 asks it one short question
/// with the first; neither saves anything.
@Observable
final class ProviderForm: OpenForm {
    enum Field: CaseIterable {
        case name
        case address
        case models
    }

    /// What 刷新模型 or 测试连接 came to, in words.
    struct Outcome: Equatable {
        let text: String
        let kind: Notice.Kind
    }

    /// The one edited; `nil` for a new one.
    let provider: AiProvider?
    private let assistant: AssistantModel

    var name: String
    /// 接口类型.
    var apiType: AiProtocol
    private(set) var baseUrl: String
    /// The key typed: empty keeps the one saved.
    var apiKey = ""
    /// In the user's order; empty rows are left out when saved.
    var models: [ModelRow]

    /// The row just added, for its field to be typed in.
    var newRow: UUID?

    private(set) var fetching: Task<Void, Never>?
    private(set) var fetched: Outcome?
    private(set) var checking: Task<Void, Never>?
    private(set) var checked: Outcome?

    @ObservationIgnored private(set) lazy var checks = FormChecks(
        Field.allCases,
        blank: { [unowned self] in trimmed($0 == .name ? name : baseUrl).isEmpty },
        problem: { [unowned self] in problem($0) })
    @ObservationIgnored private var opened: AiProviderDraft?

    /// A row of the models, with an id of its own for the list.
    struct ModelRow: Identifiable, Equatable {
        let id = UUID()
        var name: String
    }

    init(_ provider: AiProvider?, _ assistant: AssistantModel) {
        self.provider = provider
        self.assistant = assistant
        let openAi = aiPresetService(preset: .openAi)
        name = provider?.name ?? AiPreset.openAi.label
        apiType = provider?.protocol ?? openAi?.protocol ?? .openAi
        baseUrl = provider?.baseUrl ?? openAi?.baseUrl ?? ""
        models = (provider?.models ?? []).map { ModelRow(name: $0) }
        super.init()
        opened = draft
    }

    override var changed: Bool { draft != opened || !apiKey.isEmpty }

    private func problem(_ field: Field) -> String? {
        let problem: AiProviderProblem? =
            switch field {
            case .name: trimmed(name).isEmpty ? .name : nil
            // As the core takes an address: http or https, and a host.
            case .address:
                trimmed(baseUrl).lowercased().contains(/^https?:\/\/[^\/]/) ? nil : .baseUrl
            case .models: draft.models.isEmpty ? .model : nil
            }
        return problem.map(Describe.aiProvider)
    }

    /// The preset whose address this is, whatever the API type; else 自定义.
    var preset: AiPreset {
        aiPresetOf(baseUrl: baseUrl)
    }

    /// The address as typed: one a preset gives brings its name, while the
    /// name is none of the user's own.
    func typeAddress(_ value: String) {
        let before = preset
        baseUrl = value
        let now = preset
        if now != before, now != .custom {
            followName(now)
        }
    }

    /// A preset's API type, address and name; 自定义 empties the address, to
    /// be typed.
    func choose(_ preset: AiPreset) {
        followName(preset)
        if let service = aiPresetService(preset: preset) {
            apiType = service.protocol
            baseUrl = service.baseUrl
        } else {
            baseUrl = ""
        }
    }

    /// The preset's name, while the form's is empty or one a preset gave.
    /// 自定义 empties it.
    private func followName(_ preset: AiPreset) {
        let typed = trimmed(name)
        let given = aiPresets().contains { $0 != .custom && $0.label == typed }
        if typed.isEmpty || given {
            name = preset == .custom ? "" : preset.label
        }
    }

    /// 添加模型: an empty row at the end, to be typed in.
    func addModel() {
        let row = ModelRow(name: "")
        models.append(row)
        newRow = row.id
    }

    /// 刷新模型's result: of the models the service `listed`, those its
    /// preset adds (each common family's newest, for a service that lists a
    /// great many; else all), after the ones the form has; what came of it,
    /// in words.
    func addListed(_ listed: [String]) -> String {
        guard !listed.isEmpty else {
            return String(localized: "服务没有列出模型，请自己填写")
        }
        let common = aiCommonModels(preset: preset, listed: listed)
        models.removeAll { trimmed($0.name).isEmpty }
        var have = Set(models.map { trimmed($0.name) })
        var added = 0
        for model in common ?? listed where have.insert(model).inserted {
            models.append(ModelRow(name: model))
            added += 1
        }
        guard let common else {
            return String(localized: "服务列出 \(listed.count) 个模型，新加了 \(added) 个")
        }
        if common.isEmpty {
            return String(localized: "服务列出 \(listed.count) 个模型，没有常用系列的，请自己填写")
        }
        return String(
            localized: "服务列出 \(listed.count) 个模型，只加常用系列的最新一代：\(common.count) 个里新加了 \(added) 个")
    }

    /// The service as saving checks it: trimmed, the empty rows left out.
    var draft: AiProviderDraft {
        AiProviderDraft(
            name: trimmed(name), protocol: apiType,
            baseUrl: trimmed(baseUrl),
            models: models.map { trimmed($0.name) }.filter {
                !$0.isEmpty
            })
    }

    /// What 测试连接 tried: when it changes, the result is another service's.
    var tried: [String] {
        ["\(apiType)", baseUrl, apiKey, draft.models.first ?? ""]
    }

    /// 刷新模型. A service without a list is no failure: its models are typed.
    func fetch() {
        fetched = nil
        fetching = Task {
            let outcome: Outcome
            do {
                let listed = try await assistant.listModels(
                    protocol: apiType, baseUrl: baseUrl, apiKey: apiKey,
                    publicId: provider?.publicId)
                guard !Task.isCancelled else { return }
                outcome = Outcome(text: addListed(listed), kind: .plain)
            } catch AssistantError.Provider(.notFound, _, _) {
                outcome = Outcome(text: String(localized: "这个服务不提供模型列表，请自己填写"), kind: .plain)
            } catch {
                outcome = Outcome(text: Describe.assistant(error), kind: .bad)
            }
            guard !Task.isCancelled else { return }
            fetched = outcome
            fetching = nil
        }
    }

    func stopFetching() {
        fetching?.cancel()
        fetching = nil
    }

    /// 测试连接.
    func check() {
        forget()
        guard let first = draft.models.first else {
            checked = Outcome(text: Describe.aiProvider(.model), kind: .bad)
            return
        }
        checking = Task {
            let outcome: Outcome
            do {
                try await assistant.check(
                    protocol: apiType, baseUrl: baseUrl, model: first, apiKey: apiKey,
                    publicId: provider?.publicId)
                outcome = Outcome(text: String(localized: "连接成功，\(first) 可以使用"), kind: .good)
            } catch {
                outcome = Outcome(text: Describe.assistant(error), kind: .bad)
            }
            guard !Task.isCancelled else { return }
            checked = outcome
            checking = nil
        }
    }

    /// What was tried is not what the form holds any more, or is given up.
    func forget() {
        checking?.cancel()
        checking = nil
        checked = nil
    }

    override func end() {
        stopFetching()
        forget()
    }

    func save(_ done: @escaping () -> Void) {
        guard checks.pass() else { return }
        attempt(String(localized: "无法保存"), Describe.store) { [self] in
            _ = try await assistant.save(publicId: provider?.publicId, draft: draft, apiKey: apiKey)
            done()
        }
    }
}
