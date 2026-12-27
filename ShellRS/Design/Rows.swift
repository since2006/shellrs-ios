import SwiftUI

/// What folds away what is under it: its name, and how many that is.
struct FoldLine: View {
    let name: String
    let count: Int
    let open: Bool

    var body: some View {
        HStack(spacing: Space.x8) {
            FoldMark(open: open)
            Text(name)
                .type(.button)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .leading)
            Text(String(count))
                .type(.data, Palette.textMuted)
        }
        .padding(.horizontal, Space.x12)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.rowCompact)
    }
}

/// Down while what is under it shows, else to the right.
struct FoldMark: View {
    let open: Bool

    var body: some View {
        LucideIcon(.chevronRight, size: 18, color: Palette.textMuted, weight: Lucide.Weight.strong)
            .rotationEffect(.degrees(open ? 90 : 0))
    }
}

extension View {
    /// How far in a row at `depth` is, and the lines from what it is in to it.
    func inTree(_ depth: Int) -> some View {
        let steps = min(depth, TreeRow.deepest)
        let indent: CGFloat = 25
        return padding(.leading, Space.x4 + indent * CGFloat(steps))
            .padding(.trailing, Space.x8)
            .background(alignment: .leading) {
                HStack(spacing: indent - 1) {
                    ForEach(0..<steps, id: \.self) { _ in
                        Palette.line.frame(width: 1)
                    }
                }
                .padding(.leading, 24)
            }
    }
}

/// How something does, in a colour: what it says is said beside it in words.
struct StatusDot: View {
    let color: Color

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 8, height: 8)
            .accessibilityHidden(true)
    }
}

/// What a row swiped aside does.
struct SwipeAction: View {
    let title: LocalizedStringKey
    let icon: Lucide
    let fill: Color
    let action: () -> Void

    init(_ title: LocalizedStringKey, _ icon: Lucide, _ fill: Color, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.fill = fill
        self.action = action
    }

    var body: some View {
        // Not `.destructive`: that takes the row away before it is asked.
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                icon.image()
            }
        }
        .tint(fill)
    }
}
