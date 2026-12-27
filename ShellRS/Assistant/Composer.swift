import GameController
import ShellRSCore
import SwiftUI

/// The box to ask in, as the desktop's (after Codex's): 批准方式 and the
/// model under it. Without a connection, a line says so in its place.
struct Composer: View {
    let chat: ChatModel
    let session: TerminalSession
    let typing: FocusState<Bool>.Binding
    @Binding var asked: Asked?
    /// Words for the user to see, in a dialog of their own.
    @Binding var said: String?

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        Group {
            if session.state == .connected {
                field
                    .background(Palette.surface, in: shape)
                    .overlay {
                        shape.strokeBorder(typing.wrappedValue ? Palette.accent : Palette.line)
                            .allowsHitTesting(false)
                    }
            } else {
                away
                    .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
            }
        }
        .padding(.horizontal, Space.x12)
        .padding(.top, Space.x8)
        .padding(.bottom, Space.x12)
        .background(Palette.chrome)
    }

    private var away: some View {
        HStack(spacing: Space.x12) {
            if session.isClosed {
                LucideIcon(.unplug, color: Palette.textMuted)
                Text("终端没有连接，连上后才能问")
                    .type(.note, Palette.textSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
                ActionButton(String(localized: "重新连接"), kind: .plain) { session.start() }
            } else {
                ProgressView().tint(Palette.accent)
                Text("正在连接…")
                    .type(.note, Palette.textSoft)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.leading, Space.x16)
        .padding(.trailing, Space.x8)
        .frame(minHeight: 52)
    }

    private var field: some View {
        @Bindable var chat = chat
        let prompt = String(localized: "问问这台主机的事…")
        return VStack(spacing: 0) {
            TextField(
                prompt, text: $chat.draft, prompt: Text(prompt).foregroundStyle(Palette.textMuted),
                axis: .vertical
            )
            .type(.body)
            .tint(Palette.accent)
            .lineLimit(1...6)
            .focused(typing)
            .padding(.horizontal, Space.x16)
            .padding(.vertical, Space.x12)
            HStack(spacing: Space.x4) {
                approval
                Spacer(minLength: 0)
                choice
                button
            }
            .padding(.leading, Space.x4)
            .padding(.trailing, Space.x6)
            .padding(.bottom, Space.x6)
        }
    }

    // MARK: What it is asked with

    /// 批准方式's three, each with what it means, 完全访问权限 in the colour
    /// of harm.
    private var approval: some View {
        let color = chat.approval == .fullAccess ? Palette.warn : Palette.textSoft
        return MenuButton(
            label: String(localized: "批准方式"), value: chat.approval.label, width: 300,
            items: approvals
        ) {
            HStack(spacing: Space.x6) {
                LucideIcon(chat.approval.icon, size: Dimens.iconSm, color: color)
                Text(verbatim: chat.approval.label)
                    .type(.note, color)
                    .lineLimit(1)
            }
            .padding(.horizontal, Space.x8)
            .frame(minHeight: Dimens.touch)
        }
        .layoutPriority(1)
    }

    private func approvals() -> [MenuItem] {
        [.heading(String(localized: "应如何批准 AI 助手的操作？"))]
            + Approval.all.map { each in
                .choice(
                    each.label, chosen: each == chat.approval, note: each.note, icon: each.icon
                ) {
                    if each == .fullAccess, chat.approval != .fullAccess {
                        asked = Asked(
                            title: String(localized: "改为完全访问权限？"),
                            message: String(
                                localized:
                                    "模型执行任何命令、读取任何文件都不再询问，包括删除文件、停止服务和重启。服务器上的内容可能诱导模型做这些事。"),
                            button: String(localized: "改为完全访问权限"), danger: true
                        ) { chat.setApproval(.fullAccess) }
                    } else {
                        chat.setApproval(each)
                    }
                }
            }
    }

    /// Each model service's models under its name, the one used checked, and
    /// what the conversation took.
    private var choice: some View {
        let name = chat.model?.model ?? ""
        return MenuButton(
            label: String(localized: "模型"), value: name, width: 300, items: models
        ) {
            HStack(spacing: Space.x4) {
                Text(verbatim: name)
                    .type(.data, Palette.textSoft)
                    .lineLimit(1)
                    .truncationMode(.middle)
                LucideIcon(
                    .chevronDown, size: 14, color: Palette.textSoft, weight: Lucide.Weight.strong)
            }
            .padding(.horizontal, Space.x8)
            .frame(minHeight: Dimens.touch)
        }
    }

    private func models() -> [MenuItem] {
        let chosen = chat.model
        var items: [MenuItem] = []
        for group in chat.choices {
            items.append(.heading(group.provider.name))
            items += group.models.map { choice in
                var item = MenuItem.choice(
                    choice.model, chosen: choice.isSame(as: chosen), mono: true
                ) { chat.choose(choice) }
                item.enabled = !chat.busy
                return item
            }
        }
        let usage = chat.usage
        let total = usage.input + usage.output + usage.cacheRead + usage.cacheWrite
        if total > 0 || chat.usageUnknown {
            items.append(.rule)
            items.append(
                MenuItem(
                    total > 0
                        ? String(localized: "用量 \(tokens(total)) tokens") : String(localized: "用量"),
                    .gauge
                ) { said = usageWords })
        }
        return items
    }

    private var usageWords: String {
        let usage = chat.usage
        var lines: [String] = []
        if chat.usageUnknown {
            lines.append(String(localized: "这个模型服务没有返回用量"))
        }
        lines += [
            String(localized: "输入 \(tokens(usage.input)) · 输出 \(tokens(usage.output))"),
            String(
                localized:
                    "缓存读取 \(tokens(usage.cacheRead)) · 缓存写入 \(tokens(usage.cacheWrite))"),
        ]
        if let context = chat.context {
            lines.append(String(localized: "上下文 \(tokens(context.used)) / \(tokens(context.window))"))
        }
        return lines.joined(separator: "\n")
    }

    // MARK: Asking

    @ViewBuilder
    private var button: some View {
        if chat.busy {
            RoundAction(nil, String(localized: "停止")) { chat.stop() }
        } else {
            RoundAction(
                .arrowUp,
                String(
                    localized: "assistant.send", defaultValue: "发送", comment: "Sends the question")
            ) {
                if chat.send(chat.draft) {
                    chat.draft = ""
                    // The answer gets the room; typing on a keyboard attached
                    // goes on.
                    if GCKeyboard.coalesced == nil {
                        typing.wrappedValue = false
                    }
                }
            }
            .keyboardShortcut(.return, modifiers: .command)
            .disabled(
                chat.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !chat.canSend)
        }
    }
}

/// The one thing to do in a box, round and filled at its end.
private struct RoundAction: View {
    let icon: Lucide?
    let label: String
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    init(_ icon: Lucide?, _ label: String, action: @escaping () -> Void) {
        self.icon = icon
        self.label = label
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Group {
                if let icon {
                    LucideIcon(
                        icon, size: 20, color: Palette.onAccent, weight: Lucide.Weight.strong)
                } else {
                    // Stops, as a player's button does.
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(Palette.onAccent)
                        .frame(width: 13, height: 13)
                }
            }
            .frame(width: 40, height: 40)
        }
        .buttonStyle(PressStyle(radius: 20, resting: Palette.accent, pressed: Palette.onAccent.opacity(0.16)))
        .opacity(enabled ? 1 : Opacity.disabled)
        .accessibilityLabel(label)
    }
}

/// Tokens as the desktop counts them: 950, 12.3K, 1.2M.
func tokens(_ count: UInt64) -> String {
    func short(_ value: Double, _ unit: String) -> String {
        let text = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
        return (text.hasSuffix(".0") ? String(text.dropLast(2)) : text) + unit
    }
    if count < 1_000 {
        return String(count)
    }
    if count < 1_000_000 {
        return short(Double(count) / 1_000, "K")
    }
    return short(Double(count) / 1_000_000, "M")
}
