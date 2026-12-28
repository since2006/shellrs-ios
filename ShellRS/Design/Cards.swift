import SwiftUI

/// Rows that belong together, in a frame, a `CardLine` between each two.
struct CardColumn<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        VStack(spacing: 0) { content }
            .frame(maxWidth: .infinity)
            .background(Palette.chrome)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
    }
}

struct CardLine: View {
    var body: some View {
        Palette.line.frame(height: 1)
    }
}

/// A fact in a card: its name, and what it is at the row's end; under it
/// when the text is large.
struct FactRow: View {
    let label: String
    let value: String
    var mono = false
    /// Selected by holding it.
    var copies = false
    /// Either side may be too long for one line: then each has its own.
    var long = false
    @Environment(\.largeText) private var large

    init(
        _ label: String, _ value: String, mono: Bool = false, copies: Bool = false,
        long: Bool = false
    ) {
        self.label = label
        self.value = value
        self.mono = mono
        self.copies = copies
        self.long = long
    }

    var body: some View {
        if long, !value.contains("\n") {
            ViewThatFits(in: .horizontal) {
                row(stacks: false)
                row(stacks: true)
            }
        } else {
            row(stacks: large || value.contains("\n"))
        }
    }

    private func row(stacks: Bool) -> some View {
        let layout =
            stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x2))
            : AnyLayout(HStackLayout(spacing: Space.x16))
        return layout {
            Text(label)
                .type(.body)
                .layoutPriority(1)
            Text(value)
                .type(mono ? .dataLg : .body, Palette.textMuted)
                .multilineTextAlignment(stacks ? .leading : .trailing)
                .selectable(copies)
                .frame(maxWidth: .infinity, alignment: stacks ? .leading : .trailing)
        }
        .padding(.horizontal, Space.x16)
        .padding(.vertical, Space.x12)
        .frame(minHeight: Dimens.rowSetting)
        .accessibilityElement(children: .combine)
    }
}

/// Something in a card that is on or off: a tap anywhere on the row
/// switches it.
struct SwitchRow: View {
    let label: String
    @Binding var on: Bool

    init(_ label: String, on: Binding<Bool>) {
        self.label = label
        _on = on
    }

    var body: some View {
        PressRow {
            on.toggle()
        } content: {
            Text(label)
                .type(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            ToggleMark(on: on)
        }
        .accessibilityRepresentation {
            Toggle(label, isOn: $on)
        }
    }
}

/// Something a card's row does: in the accent, or red for what deletes.
struct ActionRow: View {
    let label: String
    var icon: Lucide?
    var danger = false
    /// It is at it: it turns at the row's end.
    var busy = false
    let action: () -> Void

    init(
        _ label: String, icon: Lucide? = nil, danger: Bool = false, busy: Bool = false,
        action: @escaping () -> Void
    ) {
        self.label = label
        self.icon = icon
        self.danger = danger
        self.busy = busy
        self.action = action
    }

    var body: some View {
        let color = danger ? Palette.danger : Palette.accent
        PressRow(action: action) {
            if let icon {
                LucideIcon(icon, color: color)
            }
            Text(label)
                .type(.body, color)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            if busy {
                ProgressView().tint(Palette.accent)
            }
        }
    }
}

/// A card's row that goes somewhere or does something: what is in it is its
/// caller's.
struct PressRow<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: Content
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.x12) { content }
                .padding(.horizontal, Space.x16)
                .padding(.vertical, Space.x8)
                .frame(maxWidth: .infinity, minHeight: Dimens.rowSetting)
                .opacity(enabled ? 1 : Opacity.disabled)
        }
        .buttonStyle(PressStyle(radius: 0))
    }
}

extension View {
    @ViewBuilder
    func selectable(_ on: Bool) -> some View {
        if on {
            textSelection(.enabled)
        } else {
            self
        }
    }
}

/// A card of readings: its `title` with `note` beside it, and how it is now
/// at the end, marked when `alert`.
struct ReadingCard<Content: View>: View {
    let title: String
    var note: String?
    var value: String?
    var alert = false
    @ViewBuilder let content: Content

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        VStack(alignment: .leading, spacing: Space.x12) {
            HStack(alignment: .firstTextBaseline, spacing: Space.x8) {
                Text(title)
                    .type(.itemStrong)
                    .layoutPriority(1)
                Text(note ?? "")
                    .type(.note, Palette.textMuted)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let value {
                    HStack(spacing: Space.x6) {
                        if alert {
                            LucideIcon(
                                .triangleAlert, size: 14, color: Palette.danger,
                                weight: Lucide.Weight.strong)
                        }
                        Text(value).type(.figureStrong)
                    }
                    .fixedSize()
                }
            }
            .lineLimit(1)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            content
        }
        .padding(Space.x16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.chrome, in: shape)
        .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
    }
}

extension TypeStyle {
    /// `dataLg` where it is what a card or a ring is about.
    static let figureStrong = TypeStyle(size: 14, line: 20, weight: .bold, mono: true)
}

/// A figure of a `FigureGrid`: its name, what it is, and whether it is worth
/// a second look.
struct Figure {
    let name: String
    let value: String
    var alert = false

    init(_ name: String, _ value: String, alert: Bool = false) {
        self.name = name
        self.value = value
        self.alert = alert
    }
}

/// Figures side by side, their names over them: three in a row, one by
/// itself, else two; three one under another when the text is large.
struct FigureGrid: View {
    let figures: [Figure]
    @Environment(\.largeText) private var large

    init(_ figures: Figure...) {
        self.figures = figures
    }

    init(_ figures: [Figure]) {
        self.figures = figures
    }

    var body: some View {
        let columns =
            switch figures.count {
            case 1: 1
            case 3: large ? 1 : 3
            default: 2
            }
        VStack(spacing: Space.x12) {
            ForEach(Array(stride(from: 0, to: figures.count, by: columns)), id: \.self) { first in
                HStack(alignment: .top, spacing: Space.x12) {
                    ForEach(first..<first + columns, id: \.self) { index in
                        if figures.indices.contains(index) {
                            figure(figures[index])
                        } else {
                            Color.clear.frame(maxWidth: .infinity, maxHeight: 0)
                        }
                    }
                }
            }
        }
    }

    private func figure(_ figure: Figure) -> some View {
        VStack(alignment: .leading, spacing: Space.x2) {
            Text(figure.name).type(.note, Palette.textMuted)
            HStack(spacing: Space.x6) {
                Text(figure.value)
                    .type(.dataLg)
                    .minimumScaleFactor(0.8)
                if figure.alert {
                    LucideIcon(
                        .triangleAlert, size: 14, color: Palette.warn, weight: Lucide.Weight.strong)
                }
            }
        }
        .lineLimit(1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}
