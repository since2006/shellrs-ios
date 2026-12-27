import SwiftUI

/// Two to four that exclude each other, chosen at once; each may say how many
/// are under it. More than fit slide.
struct Segments<Value: Hashable>: View {
    let values: [Value]
    @Binding var chosen: Value
    var count: ((Value) -> Int)?
    let label: (Value) -> String
    @Environment(\.typeScale) private var scale

    init(
        _ values: [Value], chosen: Binding<Value>, count: ((Value) -> Int)? = nil,
        label: @escaping (Value) -> String
    ) {
        self.values = values
        _chosen = chosen
        self.count = count
        self.label = label
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        ViewThatFits(in: .horizontal) {
            row
            ScrollView(.horizontal, showsIndicators: false) { row }
        }
        .background(Palette.surface)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
        .accessibilityElement(children: .contain)
    }

    private var row: some View {
        HStack(spacing: Space.x2) {
            ForEach(values, id: \.self) { segment($0) }
        }
        .padding(3)
    }

    private func segment(_ value: Value) -> some View {
        let here = value == chosen
        return Button {
            chosen = value
        } label: {
            HStack(spacing: Space.x4) {
                Text(label(value))
                    .type(here ? .button : .body, here ? Palette.text : Palette.textSoft)
                if let count {
                    Text(String(count(value)))
                        .type(.dataSm, Palette.textMuted)
                }
                if here {
                    Cursor(height: 14)
                }
            }
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, count == nil ? Space.x12 : Space.x4)
            .frame(maxWidth: .infinity, minHeight: 38)
        }
        .buttonStyle(PressStyle(radius: Radius.sm, resting: here ? Palette.selected : .clear))
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(here ? .isSelected : [])
    }
}

/// One of several, from a menu under it: it says which.
struct ChoiceButton<Value: Hashable>: View {
    let values: [Value]
    @Binding var chosen: Value
    /// What it chooses, for VoiceOver.
    let title: String
    let label: (Value) -> String

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        MenuButton(label: title, value: label(chosen)) {
            values.map { value in
                .choice(label(value), chosen: value == chosen) { chosen = value }
            }
        } content: {
            HStack(spacing: Space.x8) {
                Text(label(chosen))
                    .type(.note)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                LucideIcon(
                    .chevronDown, size: 16, color: Palette.textMuted, weight: Lucide.Weight.strong)
            }
            .padding(.horizontal, Space.x12)
            .frame(minHeight: Dimens.touch)
            .overlay { shape.strokeBorder(Palette.line) }
        }
    }
}

@MainActor
extension MenuItem {
    /// One of several to choose from, a check after the one that is.
    static func choice(
        _ title: String, chosen: Bool, note: String? = nil, icon: Lucide? = nil, mono: Bool = false,
        action: @escaping () -> Void
    ) -> MenuItem {
        MenuItem(title, action: action) {
            HStack(spacing: Space.x12) {
                if let icon {
                    LucideIcon(icon, color: Palette.text)
                }
                VStack(alignment: .leading, spacing: Space.x2) {
                    Text(title)
                        .type(mono ? .dataLg : .body)
                        .multilineTextAlignment(.leading)
                    if let note {
                        Text(note)
                            .type(.note, Palette.textMuted)
                            .multilineTextAlignment(.leading)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if chosen {
                    LucideIcon(
                        .check, size: 18, color: Palette.accent, weight: Lucide.Weight.strong)
                }
            }
            .padding(.vertical, note == nil ? 0 : Space.x8)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(chosen ? .isSelected : [])
        }
    }

    /// What those under it are.
    static func heading(_ text: String) -> MenuItem {
        var item = MenuItem(text, action: {}) {
            Text(text)
                .type(.section, Palette.textMuted)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .bottomLeading)
                .accessibilityAddTraits(.isHeader)
        }
        item.says = true
        return item
    }
}
