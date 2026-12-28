import SwiftUI
import UIKit

/// A part of a form or of a page of cards: what it is over it, and what is
/// said of it, `note`, under it.
struct FormSection<Content: View>: View {
    var title: String?
    var note: String?
    var gap: CGFloat
    /// It begins with a field's name, which would be read as one with `title`
    /// right under it.
    var named: Bool
    @ViewBuilder let content: Content

    init(
        _ title: String? = nil, note: String? = nil, gap: CGFloat = Space.x16, named: Bool = false,
        @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.note = note
        self.gap = gap
        self.named = named
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                SectionTitle(title)
                    .padding(.bottom, named ? Space.x6 : 0)
            }
            VStack(alignment: .leading, spacing: gap) { content }
            if let note {
                Hint(note)
                    .padding(.horizontal, Space.x4)
                    .padding(.top, Space.x6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// What is said of something, under it.
struct Hint: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .type(.note, Palette.textMuted)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Two of a form's side by side, the `second` as wide as `width`; one under
/// another when the text is large.
struct FieldPair<First: View, Second: View>: View {
    var width: CGFloat = 96
    @ViewBuilder let first: First
    @ViewBuilder let second: Second
    @Environment(\.largeText) private var large

    var body: some View {
        let layout =
            large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x16))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.x12))
        layout {
            first
            second.frame(maxWidth: large ? .infinity : width)
        }
    }
}

/// One of a form's that is chosen, not typed: its label over the box, which
/// says the one that is and opens a menu of `values`. One that is none of
/// them, or none yet, is the `placeholder`.
struct SelectField<Value: Hashable>: View {
    let label: String
    let values: [Value]
    let chosen: Value
    var placeholder = ""
    var error: String?
    var note: String?
    let name: (Value) -> String
    let choose: (Value) -> Void
    @Environment(\.isEnabled) private var enabled
    @Environment(Floating.self) private var floating
    @State private var width: CGFloat = 240

    var body: some View {
        let said = values.contains(chosen) ? name(chosen) : nil
        VStack(alignment: .leading, spacing: Space.x6) {
            Text(label)
                .type(.note, Palette.textSoft)
                // The box says its name itself.
                .accessibilityHidden(true)
            MenuButton(label: label, value: said ?? placeholder, width: min(width, 360)) {
                values.map { value in
                    .choice(name(value), chosen: value == chosen) { choose(value) }
                }
            } content: {
                HStack(spacing: Space.x8) {
                    Text(said ?? placeholder)
                        .type(.body, said == nil ? Palette.textMuted : Palette.text)
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    LucideIcon(
                        .chevronDown, size: 18, color: Palette.textMuted, weight: Lucide.Weight.strong)
                }
                .padding(.horizontal, Space.x12)
                .padding(.vertical, Space.x8)
                .frame(minHeight: Dimens.touch)
                .overlay { edge }
            }
            .accessibilityHint(error ?? "")
            .onGeometryChange(for: CGFloat.self) {
                $0.size.width
            } action: {
                width = $0
            }
            if let error {
                Notice(error, .bad)
            } else if let note {
                Hint(note)
            }
        }
        .opacity(enabled ? 1 : Opacity.disabled)
    }

    private var edge: some View {
        let open = floating.shown?.source == AnyHashable(label)
        return RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
            .strokeBorder(
                error != nil ? Palette.danger : open ? Palette.accent : Palette.control,
                lineWidth: open ? 2 : 1)
    }
}

/// A card's row that goes to more of what it names: `value` in a word, or a
/// `note` under the name.
struct LinkRow<Tail: View>: View {
    let label: String
    var icon: Lucide?
    var note: String?
    /// The note is a machine's: an address, a model.
    var mono: Bool
    var value: String?
    /// What a tap does, at the row's end: it goes on to a page, unless it
    /// leaves the app or opens a menu.
    var end: Lucide
    let action: () -> Void
    /// Before that, in place of `value`.
    @ViewBuilder let tail: Tail
    @Environment(\.largeText) private var large

    init(
        _ label: String, icon: Lucide? = nil, note: String? = nil, mono: Bool = false,
        value: String? = nil, end: Lucide = .chevronRight, action: @escaping () -> Void,
        @ViewBuilder tail: () -> Tail
    ) {
        self.label = label
        self.icon = icon
        self.note = note
        self.mono = mono
        self.value = value
        self.end = end
        self.action = action
        self.tail = tail()
    }

    var body: some View {
        PressRow(action: action) {
            if let icon {
                LucideIcon(icon)
            }
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(label)
                    .type(.body)
                if let note {
                    Text(note)
                        .type(mono ? .data : .note, Palette.textMuted)
                }
                // Beside the name neither would have room.
                if let value, large {
                    Text(value).type(.body, Palette.textMuted)
                }
            }
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let value, !large {
                Text(value)
                    .type(.body, Palette.textMuted)
                    .lineLimit(1)
            }
            tail
            LucideIcon(end, size: 18, color: Palette.textMuted, weight: Lucide.Weight.strong)
        }
        .accessibilityElement(children: .combine)
    }
}

extension LinkRow where Tail == EmptyView {
    init(
        _ label: String, icon: Lucide? = nil, note: String? = nil, mono: Bool = false,
        value: String? = nil, end: Lucide = .chevronRight, action: @escaping () -> Void
    ) {
        self.init(
            label, icon: icon, note: note, mono: mono, value: value, end: end, action: action
        ) {}
    }
}

/// One of a card's that exclude each other, what it means under its name; a
/// check after the one that is.
struct ChoiceRow: View {
    let label: String
    let note: String?
    let chosen: Bool
    let action: () -> Void

    var body: some View {
        PressRow(action: action) {
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(label)
                    .type(.body)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let note {
                    Hint(note)
                }
            }
            .multilineTextAlignment(.leading)
            // Its room is kept: the words stay where they are.
            LucideIcon(.check, color: Palette.accent, weight: Lucide.Weight.strong)
                .opacity(chosen ? 1 : 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }
}

/// A number in a card, a step less or more at a tap; `nil` where it goes no
/// further.
struct StepperRow: View {
    let label: String
    let value: String
    var icon: Lucide?
    let less: (() -> Void)?
    let more: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            if let icon {
                LucideIcon(icon).padding(.trailing, Space.x12)
            }
            Text(label)
                .type(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            step(.minus, less)
            Text(value)
                .type(.dataLg)
                .frame(minWidth: 48)
            step(.plus, more)
        }
        .padding(.leading, Space.x16)
        .padding(.trailing, Space.x4)
        .frame(minHeight: Dimens.rowSetting)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .accessibilityAdjustableAction { direction in
            switch direction {
            case .increment: more?()
            case .decrement: less?()
            @unknown default: break
            }
        }
    }

    private func step(_ icon: Lucide, _ action: (() -> Void)?) -> some View {
        IconAction(icon, label, size: Dimens.icon) { action?() }
            .disabled(action == nil)
    }
}

/// Something that takes a moment and can be given up: its button, or while it
/// is at it what it is doing with 停止 beside it. What came of it is under it,
/// `outcome`.
struct TryRow<Outcome: View>: View {
    let label: String
    var icon: Lucide?
    /// What it is doing, while it is at it.
    let doing: String?
    let stop: () -> Void
    let run: () -> Void
    @ViewBuilder let outcome: Outcome

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x8) {
            if let doing {
                DoingLine(text: doing, stop: stop)
            } else {
                ActionButton(label, kind: .secondary, icon: icon, wide: true, action: run)
            }
            outcome
        }
    }
}

/// What is under way, turning; with `stop`, 停止 beside it.
struct DoingLine: View {
    let text: String
    var stop: (() -> Void)?

    var body: some View {
        HStack(spacing: Space.x12) {
            ProgressView().tint(Palette.accent)
            Text(text)
                .type(.body, Palette.textSoft)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let stop {
                ActionButton(String(localized: "停止"), kind: .plain, action: stop)
            }
        }
        .frame(minHeight: Dimens.touch)
    }
}

/// A card's rows that are dragged into their order by the handle each is
/// given; what follows them gets a line of its own. VoiceOver, which cannot
/// drag, has 上移 and 下移 on the handle. `move` hears of each step from one
/// place to the next.
struct ReorderRows<Item: Identifiable, Row: View>: View {
    let items: [Item]
    let move: (_ from: Int, _ to: Int) -> Void
    @ViewBuilder let row: (Int, Item, DragHandle) -> Row
    @State private var dragging: Item.ID?
    /// How far the row dragged is from its place.
    @State private var offset: CGFloat = 0
    /// How far the places it went past have brought it.
    @State private var passed: CGFloat = 0
    @State private var heights: [Item.ID: CGFloat] = [:]

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let held = dragging == item.id
                VStack(spacing: 0) {
                    row(index, item, handle(index, item))
                    CardLine()
                }
                .background(held ? Palette.selected : Palette.chrome)
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    heights[item.id] = $0
                }
                .offset(y: held ? offset : 0)
                .zIndex(held ? 1 : 0)
            }
        }
    }

    private func handle(_ index: Int, _ item: Item) -> DragHandle {
        DragHandle(
            up: index > 0 ? { move(index, index - 1) } : nil,
            down: index < items.count - 1 ? { move(index, index + 1) } : nil,
            dragged: { drag(item, by: $0) },
            dropped: {
                withAnimation(.easeOut(duration: pressTime)) {
                    dragging = nil
                    offset = 0
                }
                passed = 0
            })
    }

    private func drag(_ item: Item, by distance: CGFloat) {
        if dragging != item.id {
            dragging = item.id
            passed = 0
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        guard let index = items.firstIndex(where: { $0.id == item.id }) else { return }
        offset = distance - passed
        let next = offset > 0 ? index + 1 : index - 1
        // Past the middle of the one it takes the place of.
        guard items.indices.contains(next), let height = heights[items[next].id],
            abs(offset) > height / 2
        else { return }
        let step = offset > 0 ? height : -height
        passed += step
        offset -= step
        withAnimation(.easeOut(duration: pressTime)) { move(index, next) }
    }
}

/// What a row is dragged by; `up` and `down` move it for who cannot drag.
struct DragHandle: View {
    let up: (() -> Void)?
    let down: (() -> Void)?
    let dragged: (CGFloat) -> Void
    let dropped: () -> Void
    /// Ends as well when the system takes the touch away.
    @GestureState private var held = false

    var body: some View {
        LucideIcon(.gripVertical, color: Palette.textMuted)
            .frame(width: 28, height: Dimens.touch)
            .contentShape(Rectangle())
            .highPriorityGesture(
                DragGesture(minimumDistance: 2, coordinateSpace: .global)
                    .updating($held) { _, held, _ in held = true }
                    .onChanged { dragged($0.translation.height) }
            )
            .onChange(of: held) { _, held in
                if !held { dropped() }
            }
            .accessibilityElement()
            .accessibilityLabel(String(localized: "拖动排序"))
            .accessibilityActions {
                if let up { Button("上移", action: up) }
                if let down { Button("下移", action: down) }
            }
    }
}

extension View {
    /// A row of a list drawn as a part of one card, `first` or `last` of it.
    func cardPart(first: Bool, last: Bool, fill: Color = Palette.chrome) -> some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: first ? Radius.lg : 0, bottomLeadingRadius: last ? Radius.lg : 0,
            bottomTrailingRadius: last ? Radius.lg : 0, topTrailingRadius: first ? Radius.lg : 0,
            style: .continuous)
        return background(fill)
            .clipShape(shape)
            .overlay {
                CardPartEdge(first: first, last: last).allowsHitTesting(false)
            }
    }
}

/// The edge of such a part: the card's sides, and its top or a line over it.
private struct CardPartEdge: View {
    let first: Bool
    let last: Bool

    var body: some View {
        let shape = UnevenRoundedRectangle(
            topLeadingRadius: first ? Radius.lg : 0, bottomLeadingRadius: last ? Radius.lg : 0,
            bottomTrailingRadius: last ? Radius.lg : 0, topTrailingRadius: first ? Radius.lg : 0,
            style: .continuous)
        // The bottom of all but the last is the next one's top.
        shape.strokeBorder(Palette.line)
            .padding(.bottom, last ? 0 : -1)
            .clipped()
    }
}
