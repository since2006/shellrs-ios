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

/// What a form has to say to one of its fields: `error`, once it is to be
/// said, and whether the field is `wanted` in sight, as the first that is
/// wrong.
struct FieldCheck {
    var error: String?
    var wanted = false
    /// The user goes on from the field.
    var left: () -> Void = {}
    /// It is in sight.
    var came: () -> Void = {}
}

/// Brings one of what a page scrolls into sight, by its `id`.
struct Sight {
    let bring: (AnyHashable) -> Void
}

extension EnvironmentValues {
    /// The scrolling form's a field is in.
    @Entry var sight: Sight? = nil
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
    /// The form's own word on it, in place of `error`.
    var check: FieldCheck?
    /// What is wrong is said by its caller, where it has the room to.
    var saysError = true
    var note: String?
    /// What the system's autofill takes it for; a login's, not a key's.
    var content: UITextContentType?
    /// Whether a secret is shown, of several shown together; else its own.
    var showing: Binding<Bool>?
    var submit = SubmitLabel.done
    var done: () -> Void = {}
    /// Which of the form's it is, for the form to put the keyboard on.
    var place: Place?
    @State private var ownShown = false
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var enabled
    @Environment(\.sight) private var sight
    @Namespace private var spot

    private var shown: Bool { showing?.wrappedValue ?? ownShown }
    private var wrong: String? { check?.error ?? error }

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
            if let wrong {
                if saysError {
                    Notice(wrong, .bad)
                }
            } else if let note {
                Hint(note)
            }
        }
        .opacity(enabled ? 1 : Opacity.disabled)
        .id(spot)
        .onChange(of: focused) { _, focused in
            if !focused {
                check?.left()
            }
        }
        .onChange(of: check?.wanted ?? false, initial: true) { _, wanted in
            if wanted {
                check?.came()
                focused = true
            }
        }
        // What is wrong comes into sight with its field, once the keyboard
        // is up.
        .task(id: focused && wrong != nil) {
            guard focused, wrong != nil else { return }
            try? await Task.sleep(for: .milliseconds(350))
            if !Task.isCancelled {
                withAnimation { sight?.bring(spot) }
            }
        }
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
                .accessibilityHint(wrong ?? "")
                .padding(.vertical, Space.x8)
                .frame(
                    minHeight: lines > 1 ? CGFloat(lines) * 22 + Space.x16 : nil, alignment: .top)
            if kind == .secret {
                IconAction(
                    shown ? .eyeOff : .eye,
                    shown ? String(localized: "隐藏密码") : String(localized: "显示密码"),
                    size: Dimens.icon
                ) {
                    let typing = focused
                    if let showing {
                        showing.wrappedValue.toggle()
                    } else {
                        ownShown.toggle()
                    }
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
                    wrong != nil ? Palette.danger : focused ? Palette.accent : Palette.control,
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
                .textContentType(content)
        case .secret, .plain:
            typed(prompt)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(content)
        case .address:
            TextField(label, text: $text, prompt: prompt)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
                .textContentType(content)
        case .number:
            TextField(label, text: $text, prompt: prompt)
                .keyboardType(.numberPad)
        case .text:
            typed(prompt)
        }
    }

    @ViewBuilder
    private func typed(_ prompt: Text) -> some View {
        if lines > 1 {
            TextField(label, text: $text, prompt: prompt, axis: .vertical)
                .lineLimit(lines...max(lines, 12))
        } else {
            TextField(label, text: $text, prompt: prompt)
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
        /// Said, neither good nor bad.
        case plain

        var icon: Lucide {
            switch self {
            case .good: .circleCheck
            case .warn: .triangleAlert
            case .bad: .circleAlert
            case .plain: .info
            }
        }

        var color: Color {
            switch self {
            case .good: Palette.ok
            case .warn: Palette.warn
            case .bad: Palette.danger
            case .plain: Palette.textMuted
            }
        }
    }

    let text: String
    let kind: Kind
    var icon: Lucide?
    /// Selected by holding it: what a server said, to look up.
    var copies = false

    init(_ text: String, _ kind: Kind, icon: Lucide? = nil, copies: Bool = false) {
        self.text = text
        self.kind = kind
        self.icon = icon
        self.copies = copies
    }

    var body: some View {
        HStack(alignment: .top, spacing: Space.x8) {
            LucideIcon(icon ?? kind.icon, size: 18, color: kind.color, weight: Lucide.Weight.strong)
            Text(text)
                .type(.note)
                .selectable(copies)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
    }
}
