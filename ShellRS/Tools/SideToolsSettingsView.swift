import SwiftUI

/// 设置 › 侧栏功能: which tools a terminal offers, and in what order. This
/// device's own, not synced.
struct SideToolsPage: View {
    let back: (() -> Void)?
    @Environment(AppModel.self) private var model

    var body: some View {
        let tools = model.orderedSideTools
        DetailList(
            String(localized: "侧栏功能"), note: String(localized: "显示或隐藏侧栏功能，按住拖动可调整顺序。"),
            back: back
        ) {
            ForEach(Array(tools.enumerated()), id: \.element) { index, tool in
                SideToolRow(tool: tool, index: index, last: tools.count - 1)
            }
            .onMove { from, to in
                guard let index = from.first else { return }
                // `to` counts the row moved, still in its old place.
                model.moveSideTool(tools[index], to: to > index ? to - 1 : to)
            }
            CardColumn {
                ActionRow(String(localized: "恢复默认")) {
                    withAnimation { model.resetSideTools() }
                }
                .disabled(model.sideToolsAreDefault)
            }
            .padding(.top, Space.x20)
        }
    }
}

/// A tool in 侧栏功能, offered or not at a tap. Held, it is dragged to its
/// place; VoiceOver has 上移 and 下移 among the row's actions.
private struct SideToolRow: View {
    let tool: SideTool
    let index: Int
    let last: Int
    @Environment(AppModel.self) private var model

    var body: some View {
        let shown = Binding(
            get: { model.isSideToolShown(tool) }, set: { model.setSideToolShown(tool, $0) })
        Button {
            shown.wrappedValue.toggle()
        } label: {
            HStack(spacing: Space.x12) {
                LucideIcon(tool.icon)
                VStack(alignment: .leading, spacing: Space.x2) {
                    Text(verbatim: tool.title).type(.body)
                    Hint(tool.summary)
                }
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                ToggleMark(on: shown.wrappedValue)
                LucideIcon(.gripVertical, color: Palette.textMuted)
            }
            .padding(.horizontal, Space.x16)
            .padding(.vertical, Space.x8)
            .frame(minHeight: 64)
        }
        .buttonStyle(PressStyle(radius: 0))
        .accessibilityRepresentation {
            Toggle(isOn: shown) {
                Text(verbatim: tool.title)
                Text(verbatim: tool.summary)
            }
        }
        .accessibilityActions {
            if index > 0 {
                Button("上移") { model.moveSideTool(tool, to: index - 1) }
            }
            if index < last {
                Button("下移") { model.moveSideTool(tool, to: index + 1) }
            }
        }
        .cardPart(first: index == 0, last: index == last)
    }
}
