import SwiftUI
import UIKit

/// What came of something, in a line that goes by itself: at the foot of the
/// page it is of, one at a time.
struct Toast: View {
    let text: String
    var kind = Notice.Kind.good

    var body: some View {
        HStack(spacing: Space.x12) {
            LucideIcon(kind.icon, size: 20, color: kind.color, weight: Lucide.Weight.strong)
            Text(text)
                .type(.body)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, Space.x16)
        .padding(.vertical, Space.x12)
        .frame(minHeight: 48)
        .floatingCard(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

extension View {
    /// Says `text` along the foot for three seconds; for as long as it takes
    /// with VoiceOver, until it is tapped.
    func toast(_ text: Binding<String?>, _ kind: Notice.Kind = .good) -> some View {
        modifier(Toasts(text: text, kind: kind))
    }
}

private struct Toasts: ViewModifier {
    @Binding var text: String?
    let kind: Notice.Kind

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .bottom) {
                if let said = text {
                    Button {
                        text = nil
                    } label: {
                        Toast(text: said, kind: kind)
                    }
                    .buttonStyle(.plain)
                    .frame(maxWidth: 420)
                    .padding(Space.x16)
                    .transition(.opacity)
                }
            }
            .animation(.easeOut(duration: pressTime), value: text)
            .task(id: text) {
                guard let said = text else { return }
                UIAccessibility.post(notification: .announcement, argument: said)
                guard !UIAccessibility.isVoiceOverRunning else { return }
                try? await Task.sleep(for: .seconds(3))
                if !Task.isCancelled { text = nil }
            }
    }
}
