import SwiftUI
import UIKit

/// What a button is for: at most one `primary` on a page; `danger` only in
/// a question asked first.
enum ButtonKind {
    case primary
    case secondary
    case plain
    case danger

    fileprivate var words: Color {
        switch self {
        case .primary: Palette.onAccent
        case .secondary: Palette.text
        case .plain: Palette.accent
        case .danger: Palette.onDanger
        }
    }

    fileprivate var fill: Color {
        switch self {
        case .primary: Palette.accent
        case .secondary: Palette.chrome
        case .plain: .clear
        case .danger: Palette.dangerFill
        }
    }

    fileprivate var pressed: Color {
        switch self {
        case .primary, .danger: words.opacity(0.16)
        case .secondary, .plain: Palette.selected
        }
    }
}

/// A button that says what it does: 连接, 保存, 删除. `wide`, it takes the
/// width there is.
struct ActionButton: View {
    let text: String
    var kind = ButtonKind.primary
    var icon: Lucide?
    var wide = false
    /// It is doing it: it turns, as wide as it was, and takes no other tap.
    var busy = false
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    init(
        _ text: String, kind: ButtonKind = .primary, icon: Lucide? = nil, wide: Bool = false,
        busy: Bool = false, action: @escaping () -> Void
    ) {
        self.text = text
        self.kind = kind
        self.icon = icon
        self.wide = wide
        self.busy = busy
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.x8) {
                if let icon {
                    LucideIcon(icon, size: 18, color: kind.words, weight: Lucide.Weight.strong)
                }
                Text(text)
                    .type(.button, kind.words)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .opacity(busy ? 0 : 1)
            .overlay {
                if busy {
                    ProgressView().tint(kind.words)
                }
            }
            .padding(.horizontal, kind == .plain ? Space.x8 : Space.x20)
            .padding(.vertical, Space.x8)
            .frame(maxWidth: wide ? .infinity : nil, minHeight: Dimens.touch)
            .overlay {
                if kind == .secondary {
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .strokeBorder(Palette.line)
                }
            }
        }
        .buttonStyle(PressStyle(resting: kind.fill, pressed: kind.pressed))
        .allowsHitTesting(!busy)
        .opacity(enabled || busy ? 1 : Opacity.disabled)
    }
}

/// A button that is an icon alone: `label` says what it does to VoiceOver,
/// and to a finger held on it with large text.
struct IconAction: View {
    let icon: Lucide
    let label: String
    /// What it controls is showing.
    var on = false
    var size = Dimens.iconLg
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    init(
        _ icon: Lucide, _ label: String, on: Bool = false, size: CGFloat = Dimens.iconLg,
        action: @escaping () -> Void
    ) {
        self.icon = icon
        self.label = label
        self.on = on
        self.size = size
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            LucideIcon(icon, size: size, color: on ? Palette.accent : Palette.textSoft)
                .frame(width: Dimens.touch, height: Dimens.touch)
        }
        .buttonStyle(PressStyle())
        .opacity(enabled ? 1 : Opacity.disabled)
        .accessibilityLabel(label)
        .accessibilityShowsLargeContentViewer {
            Label {
                Text(label)
            } icon: {
                icon.image()
            }
        }
    }
}

/// Copies `text`: nothing on the page shows that it did, so its icon says so
/// for a moment.
struct CopyAction: View {
    let label: String
    let text: () -> String
    @State private var copied = 0
    @State private var shown = false

    init(_ label: String, _ text: @escaping @autoclosure () -> String) {
        self.label = label
        self.text = text
    }

    var body: some View {
        IconAction(shown ? .check : .copy, label, on: shown, size: Dimens.icon) {
            UIPasteboard.general.string = text()
            copied += 1
            UIAccessibility.post(
                notification: .announcement, argument: String(localized: "已复制"))
        }
        .task(id: copied) {
            guard copied > 0 else { return }
            shown = true
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { shown = false }
        }
    }
}

/// An icon that opens a menu beside itself.
struct IconMenu: View {
    let icon: Lucide
    let label: String
    var size = Dimens.iconLg
    let items: [MenuItem]
    @Environment(Floating.self) private var floating
    @Environment(\.colorScheme) private var scheme
    @State private var frame = CGRect.zero

    var body: some View {
        IconAction(icon, label, size: size) {
            floating.show(items, at: .under(frame), scheme: scheme)
        }
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            frame = $0
        }
    }
}

/// A button, `content` on nothing, with a menu of `items` where it starts,
/// under it or over it. `label` is what it chooses, `value` what is chosen.
struct MenuButton<Content: View>: View {
    let label: String
    let value: String
    var width: CGFloat = 240
    let items: () -> [MenuItem]
    @ViewBuilder let content: Content
    @Environment(Floating.self) private var floating
    @Environment(\.colorScheme) private var scheme
    @State private var frame = CGRect.zero

    var body: some View {
        Button {
            floating.show(items(), at: .below(frame), from: label, width: width, scheme: scheme)
        } label: {
            content
        }
        .buttonStyle(
            PressStyle(
                resting: floating.shown?.source == AnyHashable(label) ? Palette.selected : .clear)
        )
        .accessibilityLabel(label)
        .accessibilityValue(value)
        .onGeometryChange(for: CGRect.self) {
            $0.frame(in: .global)
        } action: {
            frame = $0
        }
    }
}

/// Whether something is on, drawn alone: the row it ends takes the tap and
/// says it to VoiceOver.
struct ToggleMark: View {
    let on: Bool

    var body: some View {
        Capsule()
            .fill(on ? Palette.accent : .clear)
            .strokeBorder(on ? Palette.accent : Palette.control)
            .frame(width: 48, height: 28)
            .overlay(alignment: on ? .trailing : .leading) {
                Circle()
                    .fill(on ? Palette.onAccent : Palette.control)
                    .frame(width: 20, height: 20)
                    .padding(.horizontal, Space.x4)
            }
            .animation(.easeOut(duration: pressTime), value: on)
            .accessibilityHidden(true)
    }
}

/// Whether one of several is chosen, drawn alone, as `ToggleMark`.
struct CheckMark: View {
    let on: Bool

    var body: some View {
        Circle()
            .fill(on ? Palette.accent : .clear)
            .strokeBorder(on ? Palette.accent : Palette.control, lineWidth: 1.5)
            .frame(width: 22, height: 22)
            .overlay {
                if on {
                    LucideIcon(.check, size: 15, color: Palette.onAccent, weight: 3)
                }
            }
            .accessibilityHidden(true)
    }
}

extension View {
    /// The system's filled button in the accent, on the pages that are not
    /// redrawn yet: its white words would be lost on the dark one's cyan.
    func filledButton() -> some View {
        buttonStyle(.borderedProminent).foregroundStyle(Palette.onAccent)
    }
}
