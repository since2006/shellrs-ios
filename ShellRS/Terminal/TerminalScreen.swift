import ShellRSCore
import SwiftUI

/// A terminal with its bar, over the whole of a narrow window or on a wide
/// one's terminals' page: the keys a phone lacks over its keyboard, and its
/// tools in a panel drawn up from under it where they have no room beside it.
/// All of it dark whatever the system's appearance.
struct TerminalScreen: View {
    let session: TerminalSession
    @Environment(AppModel.self) private var model
    @Environment(\.verticalSizeClass) private var height
    @Environment(\.accessibilityReduceMotion) private var still
    /// The room under the bar, whatever the keyboard takes of it.
    @State private var room: CGFloat = 0

    var body: some View {
        let tool = model.sideToolInPanel ? model.sideTool : nil
        let typing =
            tool == nil && !session.isClosed && session.prompt == nil
            && session.surface.keys.focused && Keyboard.shared.up
        // A phone on its side, with its keyboard up, has room for what is typed
        // into and the keys, not for the bars over them.
        let crowded = height == .compact && Keyboard.shared.up && (typing || tool != nil)
        VStack(spacing: 0) {
            if !crowded {
                TerminalBar(session: session)
            }
            ZStack(alignment: .top) {
                VStack(spacing: 0) {
                    terminal
                    if session.isClosed {
                        ClosedBar(session: session)
                    } else if typing {
                        KeyBar(surface: session.surface, snippets: snippets)
                    }
                }
                .frame(height: tool == nil ? nil : max(room - ToolPanelSize.half(of: room), 0))
                if let tool {
                    panel(tool, crowded: crowded)
                        .transition(.move(edge: .bottom))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background {
                Color.clear
                    .onGeometryChange(for: CGFloat.self) {
                        $0.size.height
                    } action: {
                        room = $0
                    }
                    .ignoresSafeArea(.keyboard)
            }
            .animation(still ? nil : .easeOut(duration: 0.24), value: tool == nil)
        }
        .background { Palette.termBg.ignoresSafeArea(edges: model.isWide ? .bottom : .all) }
        .environment(\.colorScheme, .dark)
        // Shown, it takes an attached keyboard's keys, to type in straight away.
        .onChange(of: session.id, initial: true) { session.surface.focusForKeyboard() }
    }

    private var terminal: some View {
        UnobscuredArea {
            TerminalSurfaceView(surface: session.surface)
                // A new session owns a different UIKit surface.
                .id(session.id)
                .overlay {
                    if session.state == .connecting, session.prompt == nil {
                        HStack(spacing: Space.x12) {
                            ProgressView()
                                .tint(Palette.accent)
                            Text("正在连接…")
                                .type(.body, Palette.textSoft)
                        }
                    }
                }
        }
        .padding(EdgeInsets(top: Space.x4, leading: Space.x8, bottom: 0, trailing: Space.x4))
    }

    private var snippets: (() -> Void)? {
        model.sideToolsShown.contains(.snippets) ? { model.sideTool = .snippets } : nil
    }

    private func panel(_ tool: SideTool, crowded: Bool) -> some View {
        ToolPanel(half: tool.types, crowded: crowded) {
            model.sideTool = nil
        } head: {
            ToolStrip(tools: model.sideToolsShown, shown: tool, session: session) {
                model.sideTool = $0
            }
        } content: {
            SideToolPane(tool: tool, session: session) {
                // For what was typed to be seen, and finished.
                session.surface.focus(asked: true)
                model.sideTool = nil
            }
        }
    }
}

/// Why the terminal closed, and what to do now.
private struct ClosedBar: View {
    let session: TerminalSession
    @Environment(AppModel.self) private var model
    @Environment(\.largeText) private var large

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        Group {
            // A long reason, or large words, over the buttons.
            if large || reason.count > 24 {
                VStack(alignment: .trailing, spacing: 0) {
                    said
                    HStack(spacing: Space.x8) { buttons }
                }
                .padding(.top, Space.x4)
            } else {
                HStack(spacing: Space.x8) {
                    said
                    buttons
                }
            }
        }
        .padding(.leading, Space.x16)
        .padding(.trailing, Space.x8)
        .frame(minHeight: 48)
        .background(Palette.chrome, in: shape)
        .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
        .padding(Space.x16)
    }

    private var reason: String {
        if case .closed(let reason?) = session.state { return reason }
        return String(localized: "已断开连接")
    }

    private var said: some View {
        HStack(spacing: Space.x12) {
            LucideIcon(.unplug, color: Palette.warn, weight: Lucide.Weight.strong)
            Text(reason)
                .type(.body)
                .lineLimit(4)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, Space.x8)
    }

    @ViewBuilder
    private var buttons: some View {
        ActionButton(String(localized: "关闭"), kind: .plain) { model.close(session) }
        ActionButton(String(localized: "重新连接"), kind: .plain) { session.start() }
    }
}
