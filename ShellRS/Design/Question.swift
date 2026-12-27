import SwiftUI
import UIKit

/// A question the user has to answer first. `title` asks it, naming what it
/// is about; `text` says what follows. The `answers` stand beside 取消, or
/// `stacked` over it, for more than one or longer ones. A tap outside does
/// nothing; 取消, Esc and VoiceOver's escape are `cancel`.
struct Question {
    /// One of a question's answers.
    struct Answer: Identifiable {
        let id = UUID()
        let text: String
        let kind: ButtonKind
        let action: () -> Void

        init(_ text: String, _ kind: ButtonKind, action: @escaping () -> Void) {
            self.text = text
            self.kind = kind
            self.action = action
        }
    }

    let title: String
    var text: String?
    let answers: [Answer]
    var stacked = false
    var cancelText = String(localized: "取消")
    let cancel: () -> Void

    /// Something went wrong, said until the user has seen it.
    static func problem(_ title: String, _ text: String, seen: @escaping () -> Void) -> Question {
        Question(title: title, text: text, answers: [], cancelText: String(localized: "好"), cancel: seen)
    }
}

extension View {
    /// Asks `question` over itself, where it covers the window, while there
    /// is one; `dark` over a terminal, as that is.
    func asks(_ question: Question?, dark: Bool = false) -> some View {
        overlay {
            ZStack {
                if let question {
                    QuestionDialog(question: question) {}
                        .transition(.opacity)
                        .transformEnvironment(\.colorScheme) { if dark { $0 = .dark } }
                }
            }
            .animation(.easeOut(duration: pressTime), value: question == nil)
        }
    }
}

/// What is asked over the whole window, by something in it.
struct Raised: PreferenceKey {
    static var defaultValue: AnyView? { nil }

    static func reduce(value: inout AnyView?, nextValue: () -> AnyView?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// Asks `question` over the window this is in, which has `floats()`, while
    /// there is one: as light or as dark as this is.
    func raises(_ question: Question?) -> some View {
        raises(question.map { QuestionDialog(question: $0) {} })
    }

    func raises(_ dialog: (some View)?) -> some View {
        modifier(Raises(dialog: dialog))
    }
}

private struct Raises<Dialog: View>: ViewModifier {
    let dialog: Dialog?
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content.transformPreference(Raised.self) { raised in
            if raised == nil, let dialog {
                raised = AnyView(dialog.environment(\.colorScheme, scheme))
            }
        }
    }
}

/// A question answered with a name, typed: the one there is chosen, to type
/// over. One that will not do says why, and stays to be changed.
struct NameDialog: View {
    let title: String
    let confirm: String
    @Binding var name: String
    var placeholder = ""
    var error: String?
    var note: String?
    let commit: () -> Void
    let cancel: () -> Void
    @FocusState private var focused: Int?

    var body: some View {
        QuestionDialog(
            question: Question(
                title: title, answers: [Question.Answer(confirm, .primary, action: commit)],
                cancel: cancel)
        ) {
            FormField(
                label: String(localized: "名称"), text: $name, kind: .plain,
                placeholder: placeholder, error: error, note: note, done: commit,
                place: .init(focus: $focused, index: 0))
        }
        .task {
            // Once it is there, and what had the keyboard has let it go.
            focused = 0
            try? await Task.sleep(for: .milliseconds(100))
            UIApplication.shared.sendAction(
                #selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
        }
    }
}

/// A question's card in the middle of what it is over, which cannot be
/// reached meanwhile; `extra` between its words and its answers.
struct QuestionDialog<Extra: View>: View {
    let question: Question
    @ViewBuilder let extra: Extra
    @Environment(\.largeText) private var large
    @Environment(\.verticalSizeClass) private var vertical
    /// How high what it says is.
    @State private var height = CGFloat.infinity

    var body: some View {
        ZStack {
            Palette.scrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}
                .accessibilityHidden(true)
            card
                .padding(.horizontal, Space.x24)
                // A phone on its side, with its keyboard up, has little to spare.
                .padding(.vertical, vertical == .compact ? Space.x8 : Space.x24)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isModal)
        .accessibilityAction(.escape, question.cancel)
        .onAppear {
            // The keyboard would cover it, and still type into what is under.
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
            UIAccessibility.post(notification: .screenChanged, argument: nil)
        }
    }

    private var card: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.xl, style: .continuous)
        // One view, whether it scrolls or not: as the keyboard comes up for a
        // field in it and leaves less room, the field stays the same.
        return ScrollView {
            content
                .onGeometryChange(for: CGFloat.self) {
                    $0.size.height
                } action: {
                    height = $0
                }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxWidth: 320, maxHeight: height)
        .clipShape(shape)
        .floatingCard(shape)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: Space.x20) {
            VStack(alignment: .leading, spacing: Space.x8) {
                Text(question.title)
                    .type(.panelTitle)
                    .accessibilityAddTraits(.isHeader)
                if let text = question.text {
                    Text(text)
                        .type(.body, Palette.textSoft)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            extra
            if question.stacked || large {
                VStack(spacing: Space.x8) {
                    ForEach(question.answers) { button($0) }
                    cancel(question.stacked ? .plain : .secondary)
                }
            } else {
                HStack(spacing: Space.x12) {
                    cancel(.secondary)
                    ForEach(question.answers) { button($0) }
                }
            }
        }
        .padding(Space.x20)
    }

    private func cancel(_ kind: ButtonKind) -> some View {
        ActionButton(question.cancelText, kind: kind, wide: true, action: question.cancel)
            .keyboardShortcut(.cancelAction)
    }

    private func button(_ answer: Question.Answer) -> some View {
        ActionButton(answer.text, kind: answer.kind, wide: true, action: answer.action)
    }
}
