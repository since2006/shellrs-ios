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
}

extension View {
    /// Asks `question` over itself, where it covers the window, while there
    /// is one.
    func asks(_ question: Question?) -> some View {
        overlay {
            ZStack {
                if let question {
                    QuestionDialog(question: question)
                        .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: pressTime), value: question == nil)
        }
    }
}

private struct QuestionDialog: View {
    let question: Question
    @Environment(\.largeText) private var large

    var body: some View {
        ZStack {
            Palette.scrim
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {}
                .accessibilityHidden(true)
            card
                .padding(Space.x24)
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
        return ViewThatFits(in: .vertical) {
            content
            ScrollView { content }
        }
        .frame(maxWidth: 320)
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
