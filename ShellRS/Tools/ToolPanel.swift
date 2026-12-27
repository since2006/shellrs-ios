import SwiftUI

/// The tools of a terminal, drawn up from under it where the window has no
/// room beside it: a handle, the `head`, which moves the panel too, and the
/// `content`. Half up, the terminal is in sight above; pulled up it takes all
/// the room under the terminal's bar, and pulled down it goes. It opens half
/// up if `half`; typing into it takes the whole height, `crowded` without the
/// handle and the head.
struct ToolPanel<Head: View, Content: View>: View {
    let crowded: Bool
    let close: () -> Void
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var full: Bool
    /// The keyboard came up for something in it.
    @State private var typing = false
    /// The finger's way, `nil` as it lifts or the system takes it.
    @GestureState private var pull: Pull?
    /// Pulled all the way down: it goes from where the finger left it.
    @State private var leaving = false

    private struct Pull {
        /// Up or down, not along the tools.
        let ours: Bool
        /// How far up from where the panel rests; down, less than none.
        let by: CGFloat
    }

    init(
        half: Bool, crowded: Bool = false, close: @escaping () -> Void, @ViewBuilder head: () -> Head,
        @ViewBuilder content: () -> Content
    ) {
        _full = State(initialValue: !half)
        self.crowded = crowded
        self.close = close
        self.head = head()
        self.content = content()
    }

    var body: some View {
        GeometryReader { geometry in
            let room = geometry.size.height
            let top = max(room - (crowded ? 0 : Space.x8), 0)
            let middle = ToolPanelSize.half(of: room)
            let rest = full || typing ? top : middle
            let up = leaving ? 0 : min(max(rest + (pull?.by ?? 0), 0), top)
            VStack(spacing: 0) {
                VStack(spacing: 0) {
                    if !crowded {
                        handle
                        head
                    }
                }
                // It goes with the finger, which lifts on what it was put on:
                // no tap of that once it has moved.
                .disabled(pull?.ours == true)
                .contentShape(Rectangle())
                .simultaneousGesture(pulling(from: rest, middle: middle, top: top))
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            // As high as it rests, however far down it is pulled.
            .frame(height: max(up, middle), alignment: .top)
            .background {
                PanelShape()
                    .fill(Palette.chrome)
                    .stroke(Palette.line, lineWidth: 1)
                    .ignoresSafeArea()
            }
            .contentShape(Rectangle())
            .offset(y: room - up)
            .animation(pull == nil ? move : nil, value: up)
            .onChange(of: rest == top, initial: true) { _, all in model.panelIsFull = all }
        }
        .onDisappear { model.panelIsFull = false }
        .onChange(of: Keyboard.shared.up) { _, up in
            typing = up
        }
        .accessibilityElement(children: .contain)
        .accessibilityAction(.escape, close)
    }

    private var move: Animation? { still ? nil : .easeOut(duration: 0.24) }

    /// What the panel is pulled by; a tap puts it half or all the way up.
    private var handle: some View {
        Button {
            full.toggle()
        } label: {
            Capsule()
                .fill(Palette.control)
                .frame(width: 36, height: 4)
                .frame(maxWidth: .infinity)
                .frame(height: 18)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle(pressed: .clear))
        .accessibilityLabel("工具")
        .accessibilityHint("展开或缩到一半")
    }

    private func pulling(from rest: CGFloat, middle: CGFloat, top: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($pull) { drag, pull, _ in
                let ours = pull?.ours ?? Self.isOurs(drag)
                pull = Pull(ours: ours, by: ours ? -drag.translation.height : 0)
            }
            .onEnded { drag in
                guard Self.isOurs(drag) else { return }
                let going = rest - drag.predictedEndTranslation.height
                let to = [0, middle, top].min { abs($0 - going) < abs($1 - going) } ?? rest
                if to == 0 {
                    leaving = true
                    close()
                } else {
                    full = to == top
                }
            }
    }

    private static func isOurs(_ drag: DragGesture.Value) -> Bool {
        abs(drag.translation.height) > abs(drag.translation.width)
    }
}

enum ToolPanelSize {
    /// How high the panel is half up, of `room` under the terminal's bar: the
    /// terminal keeps the rest. All of it where there is too little to halve,
    /// on a phone on its side.
    static func half(of room: CGFloat) -> CGFloat {
        room < 420 ? max(room - Space.x8, 0) : room * 0.62
    }
}

/// Round at the top; its sides and its foot are the window's, out of sight.
private struct PanelShape: Shape {
    func path(in rect: CGRect) -> Path {
        UnevenRoundedRectangle(
            topLeadingRadius: Radius.xl, topTrailingRadius: Radius.xl, style: .continuous
        )
        .path(
            in: CGRect(
                x: rect.minX - 0.5, y: rect.minY + 0.5, width: rect.width + 1,
                height: rect.height + 1))
    }
}
