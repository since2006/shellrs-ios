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
    @Environment(\.largeText) private var large

    init(_ label: String, _ value: String, mono: Bool = false) {
        self.label = label
        self.value = value
        self.mono = mono
    }

    var body: some View {
        let stacks = large || value.contains("\n")
        let layout =
            stacks
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.x2))
            : AnyLayout(HStackLayout(spacing: Space.x16))
        layout {
            Text(label)
                .type(.body)
                .layoutPriority(1)
            Text(value)
                .type(mono ? .dataLg : .body, Palette.textMuted)
                .multilineTextAlignment(stacks ? .leading : .trailing)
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
    var danger = false
    let action: () -> Void

    init(_ label: String, danger: Bool = false, action: @escaping () -> Void) {
        self.label = label
        self.danger = danger
        self.action = action
    }

    var body: some View {
        PressRow(action: action) {
            Text(label)
                .type(.body, danger ? Palette.danger : Palette.accent)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// A card's row that goes somewhere or does something: what is in it is its
/// caller's.
struct PressRow<Content: View>: View {
    let action: () -> Void
    @ViewBuilder let content: Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.x12) { content }
                .padding(.horizontal, Space.x16)
                .padding(.vertical, Space.x8)
                .frame(maxWidth: .infinity, minHeight: Dimens.rowSetting)
        }
        .buttonStyle(PressStyle(radius: 0))
    }
}
