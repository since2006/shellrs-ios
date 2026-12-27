import SwiftUI

/// One of a menu's: what it does, in a word or two, or the line that keeps
/// the last apart. What deletes is last and `danger`.
struct MenuItem: Identifiable {
    let id = UUID()
    let title: String
    let icon: Lucide?
    let danger: Bool
    let action: () -> Void

    init(_ title: String, _ icon: Lucide, danger: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.danger = danger
        self.action = action
    }

    private init() {
        title = ""
        icon = nil
        danger = false
        action = {}
    }

    static var rule: MenuItem { MenuItem() }
}

/// The menu a window shows over all it has: `floats()` puts it there.
@Observable
@MainActor
final class Floating {
    enum Place: Equatable {
        /// Where a finger was held, on the screen.
        case at(CGPoint)
        /// Under a button, ending where it ends.
        case under(CGRect)
    }

    struct Shown {
        let items: [MenuItem]
        let place: Place
        /// What was held: it stays pressed while its menu shows.
        let source: AnyHashable?
    }

    private(set) var shown: Shown?

    func show(_ items: [MenuItem], at place: Place, from source: AnyHashable? = nil) {
        shown = Shown(items: items, place: place, source: source)
    }

    func dismiss() {
        shown = nil
    }
}

extension View {
    /// Shows its menus over itself, where it covers the window.
    func floats() -> some View {
        modifier(Floats())
    }
}

private struct Floats: ViewModifier {
    @State private var floating = Floating()

    func body(content: Content) -> some View {
        content
            .environment(floating)
            .overlay {
                ZStack {
                    if let shown = floating.shown {
                        FloatingMenu(shown: shown) { floating.dismiss() }
                            .transition(.opacity)
                    }
                }
                .animation(.easeOut(duration: pressTime), value: floating.shown == nil)
            }
    }
}

extension View {
    /// What floats over a page: a card with a shadow of its own, not of the
    /// words on it.
    func floatingCard(_ shape: RoundedRectangle) -> some View {
        background {
            shape.fill(Palette.chrome)
                .shadow(color: .black.opacity(0.28), radius: 20, y: 12)
        }
        .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
    }
}

private struct FloatingMenu: View {
    let shown: Floating.Shown
    let dismiss: () -> Void
    @Environment(\.typeScale) private var scale

    var body: some View {
        GeometryReader { room in
            let origin = room.frame(in: .global).origin
            // A touch anywhere else puts it away.
            Button(action: dismiss) {
                Color.black.opacity(0.001)
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .simultaneousGesture(DragGesture(minimumDistance: 8).onChanged { _ in dismiss() })
            .ignoresSafeArea()
            .accessibilityLabel("取消")
            // After the menu.
            .accessibilitySortPriority(-1)
            MenuPlace(place: shown.place, origin: origin) {
                menu
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, dismiss)
        .onAppear { UIAccessibility.post(notification: .screenChanged, argument: nil) }
    }

    private var menu: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        return ViewThatFits(in: .vertical) {
            rows
            ScrollView { rows }
        }
        .frame(width: 240 * min(scale, 1.3))
        .floatingCard(shape)
    }

    private var rows: some View {
        VStack(spacing: 0) {
            ForEach(shown.items) { item in
                if let icon = item.icon {
                    row(item, icon)
                } else {
                    Palette.line
                        .frame(height: 1)
                        .padding(.horizontal, Space.x12)
                        .padding(.vertical, Space.x6)
                }
            }
        }
        .padding(Space.x6)
    }

    private func row(_ item: MenuItem, _ icon: Lucide) -> some View {
        let color = item.danger ? Palette.danger : Palette.text
        return Button {
            dismiss()
            item.action()
        } label: {
            HStack(spacing: Space.x12) {
                LucideIcon(icon, color: color)
                Text(item.title)
                    .type(.body, color)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Space.x12)
            .frame(minHeight: Dimens.rowCompact)
        }
        .buttonStyle(PressStyle(radius: Radius.sm))
    }
}

/// Puts a menu beside where it was asked for, all of it in sight: down and
/// to the right of a finger, else up or to the left.
struct MenuPlace: Layout {
    let place: Floating.Place
    /// Where the room starts on the screen.
    let origin: CGPoint
    static let margin = Space.x8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(
        in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()
    ) {
        let room = CGSize(
            width: bounds.width - 2 * Self.margin, height: bounds.height - 2 * Self.margin)
        for menu in subviews {
            let size = menu.sizeThatFits(ProposedViewSize(room))
            let corner = Self.corner(of: size, at: place, from: origin, in: bounds.size)
            menu.place(
                at: CGPoint(x: bounds.minX + corner.x, y: bounds.minY + corner.y),
                proposal: ProposedViewSize(size))
        }
    }

    static func corner(
        of size: CGSize, at place: Floating.Place, from origin: CGPoint, in room: CGSize
    ) -> CGPoint {
        var x: CGFloat
        var y: CGFloat
        /// Where it ends if there is no room under where it was asked for.
        let above: CGFloat
        switch place {
        case .at(let point):
            x = point.x - origin.x
            y = point.y - origin.y
            above = y
        case .under(let frame):
            x = frame.maxX - origin.x - size.width
            y = frame.maxY - origin.y + Space.x4
            above = frame.minY - origin.y - Space.x4
        }
        if y + size.height > room.height - margin, above - size.height >= margin {
            y = above - size.height
        }
        x = max(margin, min(x, room.width - margin - size.width))
        y = max(margin, min(y, room.height - margin - size.height))
        return CGPoint(x: x, y: y)
    }
}

/// A button that also has a menu of `items`, shown where it is held or
/// clicked with the second button, and stays pressed while that shows.
/// `source` tells it from the others.
struct HoldButton<Source: Hashable, Content: View>: View {
    let source: Source
    var resting = Color.clear
    let items: () -> [MenuItem]
    let action: () -> Void
    @ViewBuilder let content: Content
    @Environment(Floating.self) private var floating

    var body: some View {
        Button {
            // The finger that held it leaves it as a tap would.
            if floating.shown == nil {
                action()
            }
        } label: {
            content
        }
        .buttonStyle(
            PressStyle(
                resting: floating.shown?.source == AnyHashable(source) ? Palette.selected : resting)
        )
        .modifier(Holding(items: items, source: source))
    }
}

private struct Holding: ViewModifier {
    let items: () -> [MenuItem]
    let source: AnyHashable

    func body(content: Content) -> some View {
        if #available(iOS 18, *) {
            content.modifier(Holds(items: items, source: source))
        } else {
            // The system's own: before iOS 18 nothing says where it is held.
            content.contextMenu {
                ForEach(items()) { item in
                    if let icon = item.icon {
                        Button(role: item.danger ? .destructive : nil, action: item.action) {
                            Label {
                                Text(item.title)
                            } icon: {
                                icon.image()
                            }
                        }
                    } else {
                        Divider()
                    }
                }
            }
        }
    }
}

@available(iOS 18, *)
private struct Holds: ViewModifier {
    let items: () -> [MenuItem]
    let source: AnyHashable
    @Environment(Floating.self) private var floating

    func body(content: Content) -> some View {
        content
            .gesture(
                Hold { point in
                    show(point)
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
            )
            .gesture(SecondClick(action: show))
    }

    private func show(_ point: CGPoint) {
        let items = items()
        if !items.isEmpty {
            floating.show(items, at: .at(point), from: source)
        }
    }
}

@available(iOS 18, *)
private struct Hold: UIGestureRecognizerRepresentable {
    let action: (CGPoint) -> Void

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Together {
        Together()
    }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.delegate = context.coordinator
        return recognizer
    }

    func handleUIGestureRecognizerAction(
        _ recognizer: UILongPressGestureRecognizer, context: Context
    ) {
        if recognizer.state == .began {
            action(context.converter.location(in: .global))
        }
    }
}

/// Beside the button's own press, which would otherwise take the touch.
private final class Together: NSObject, UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ recognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

@available(iOS 18, *)
private struct SecondClick: UIGestureRecognizerRepresentable {
    let action: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UITapGestureRecognizer {
        let recognizer = UITapGestureRecognizer()
        recognizer.buttonMaskRequired = .secondary
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UITapGestureRecognizer, context: Context) {
        if recognizer.state == .ended {
            action(context.converter.location(in: .global))
        }
    }
}
