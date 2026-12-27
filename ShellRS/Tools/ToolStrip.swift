import SwiftUI

/// The tools' icons in a row, at the top of the panel under a terminal or of
/// the sidebar beside it, as the desktop's right sidebar has it: a tap shows
/// another in place of the one there. They share the width; more than fit
/// scroll, with half of one at the edge to say so.
struct ToolStrip: View {
    let tools: [SideTool]
    let shown: SideTool
    let session: TerminalSession
    let select: (SideTool) -> Void

    /// How wide each of `count` tools' icons is in `room`: their share of it,
    /// 56 at most and 32 at least; where that is not enough, 44 or so, for the
    /// last in sight to be cut in half.
    static func iconWidth(room: Double, count: Int) -> Double {
        let even = room / Double(max(count, 1))
        return even >= 32 ? min(even, 56) : room / ((room / 44 - 0.5).rounded(.down) + 0.5)
    }

    var body: some View {
        GeometryReader { geometry in
            let width = Self.iconWidth(room: geometry.size.width - 2 * Space.x8, count: tools.count)
            ScrollViewReader { scroll in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(tools, id: \.self) { tool in
                            button(tool, width: width)
                        }
                    }
                    .padding(.horizontal, Space.x8)
                }
                .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
                .onChange(of: shown, initial: true) {
                    scroll.scrollTo(shown, anchor: .center)
                }
            }
        }
        .frame(height: Dimens.toolStrip)
        .overlay(alignment: .bottom) {
            Palette.line.frame(height: 1).ignoresSafeArea(edges: .horizontal)
        }
        .accessibilityElement(children: .contain)
    }

    private func button(_ tool: SideTool, width: Double) -> some View {
        let here = tool == shown
        let offered = here || tool.opens(on: session)
        return Button {
            select(tool)
        } label: {
            LucideIcon(
                tool.icon, color: here ? Palette.text : Palette.textMuted,
                weight: here ? Lucide.Weight.strong : Lucide.Weight.normal
            )
            .overlay {
                if here {
                    Cursor(height: 14).offset(x: 14.5)
                }
            }
            .frame(width: width, height: Dimens.toolStrip)
        }
        .buttonStyle(PressStyle(radius: Radius.sm))
        .disabled(!offered)
        .opacity(offered ? 1 : Opacity.disabled)
        .accessibilityLabel(Text(verbatim: tool.title))
        .accessibilityAddTraits(here ? .isSelected : [])
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(verbatim: tool.title)
            } icon: {
                tool.icon.image()
            }
        }
    }
}
