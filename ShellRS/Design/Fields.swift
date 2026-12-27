import SwiftUI

/// What a field takes from the keyboard.
enum FieldKind {
    case text
    /// A host name or IP address: no capitals, no corrections.
    case address
    /// A user name or anything else typed as is.
    case plain
    case number
    /// A password or passphrase, hidden unless the user shows it.
    case secret
}

/// One of a form's: its label over the box, always there; under it `error`,
/// why what is in it will not do, or `note` about it. `done` is the
/// keyboard's own button.
struct FormField: View {
    let label: String
    @Binding var text: String
    var kind = FieldKind.text
    var placeholder = ""
    /// What a machine reads, a command or a key, in its own face.
    var mono = false
    /// More than one: so many lines high at least.
    var lines = 1
    var error: String?
    var note: String?
    var submit = SubmitLabel.done
    var done: () -> Void = {}
    /// Which of the form's it is, for the form to put the keyboard on.
    var place: Place?
    @State private var shown = false
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled

    struct Place {
        let focus: FocusState<Int?>.Binding
        let index: Int
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.x6) {
            Text(label)
                .type(.note, Palette.textSoft)
                // The box says its name itself.
                .accessibilityHidden(true)
            box
            if let error {
                Notice(error, .bad)
            } else if let note {
                Text(note)
                    .type(.note, Palette.textMuted)
            }
        }
        .opacity(enabled ? 1 : Opacity.disabled)
    }

    private var box: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
        return HStack(spacing: 0) {
            field
                .type(mono ? .code : .body)
                .tint(Palette.accent)
                .focused($focused)
                .modifier(Placed(place: place))
                .submitLabel(submit)
                .onSubmit(done)
                .accessibilityLabel(label)
                .accessibilityHint(error ?? "")
                .padding(.vertical, Space.x8)
            if kind == .secret {
                IconAction(
                    shown ? .eyeOff : .eye,
                    shown ? String(localized: "隐藏密码") : String(localized: "显示密码"),
                    size: Dimens.icon
                ) {
                    let typing = focused
                    shown.toggle()
                    // Another field takes its place: the keyboard stays.
                    focused = typing
                }
            }
        }
        .padding(.leading, Space.x12)
        .padding(.trailing, kind == .secret ? 0 : Space.x12)
        .frame(minHeight: Dimens.touch)
        .background(Palette.bg, in: shape)
        .overlay {
            shape
                .strokeBorder(
                    error != nil ? Palette.danger : focused ? Palette.accent : Palette.control,
                    lineWidth: focused ? 2 : 1
                )
                .allowsHitTesting(false)
        }
        .contentShape(shape)
        .onTapGesture { focused = true }
    }

    @ViewBuilder
    private var field: some View {
        let prompt = Text(placeholder).foregroundStyle(Palette.textMuted)
        switch kind {
        case .secret where !shown:
            SecureField(label, text: $text, prompt: prompt)
                .textContentType(.password)
        case .secret, .plain:
            TextField(label, text: $text, prompt: prompt)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        case .address:
            TextField(label, text: $text, prompt: prompt)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
        case .number:
            TextField(label, text: $text, prompt: prompt)
                .keyboardType(.numberPad)
        case .text:
            if lines > 1 {
                TextField(label, text: $text, prompt: prompt, axis: .vertical)
                    .lineLimit(lines...max(lines, 12))
            } else {
                TextField(label, text: $text, prompt: prompt)
            }
        }
    }
}

private struct Placed: ViewModifier {
    let place: FormField.Place?

    func body(content: Content) -> some View {
        if let place {
            content.focused(place.focus, equals: place.index)
        } else {
            content
        }
    }
}

/// A line that stays on the page: how something is, or what is wrong and what
/// to do; its icon has the color.
struct Notice: View {
    enum Kind {
        case good
        case warn
        case bad

        fileprivate var icon: Lucide {
            switch self {
            case .good: .circleCheck
            case .warn: .triangleAlert
            case .bad: .circleAlert
            }
        }

        fileprivate var color: Color {
            switch self {
            case .good: Palette.ok
            case .warn: Palette.warn
            case .bad: Palette.danger
            }
        }
    }

    let text: String
    let kind: Kind

    init(_ text: String, _ kind: Kind) {
        self.text = text
        self.kind = kind
    }

    var body: some View {
        HStack(alignment: .top, spacing: Space.x8) {
            LucideIcon(kind.icon, size: 18, color: kind.color, weight: Lucide.Weight.strong)
            Text(text)
                .type(.note)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
