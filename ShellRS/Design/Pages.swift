import SwiftUI
import UIKit

/// The first line of a page: its title, and at its end two icons at most.
struct PageHeader<Actions: View>: View {
    enum Level {
        case page
        /// One of a wide window's columns.
        case pane
        /// One under another, whose way back is its `lead`.
        case under
    }

    let title: String
    let level: Level
    let lead: IconAction?
    @ViewBuilder let actions: Actions

    init(
        _ title: String, level: Level = .page, lead: IconAction? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.title = title
        self.level = level
        self.lead = lead
        self.actions = actions()
    }

    var body: some View {
        HStack(spacing: 0) {
            lead
            Text(title)
                .type(style)
                .lineLimit(1)
                .accessibilityAddTraits(.isHeader)
                .frame(maxWidth: .infinity, alignment: .leading)
            actions
        }
        .padding(.leading, lead == nil ? Space.x20 : Space.x4)
        .padding(.trailing, Space.x8)
        .frame(minHeight: Dimens.header)
        .clearOfWindowControls(.leading)
    }

    private var style: TypeStyle {
        switch level {
        case .page: .pageTitle
        case .pane: .paneTitle
        case .under: .panelTitle
        }
    }
}

extension PageHeader where Actions == EmptyView {
    init(_ title: String, level: Level = .page, lead: IconAction? = nil) {
        self.init(title, level: level, lead: lead) {}
    }
}

/// What a part of a page is, over it.
struct SectionTitle: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .type(.section, Palette.textMuted)
            .accessibilityAddTraits(.isHeader)
            .padding(.horizontal, Space.x4)
            .padding(.bottom, Space.x6)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Finds in a list as one types: over the list, always there. `placeholder`
/// says what it looks for.
struct SearchField: View {
    let placeholder: String
    @Binding var query: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: Space.x12) {
            LucideIcon(.search, size: 18, color: Palette.textMuted)
            TextField(
                placeholder, text: $query,
                prompt: Text(placeholder).foregroundStyle(Palette.textMuted)
            )
            .type(.body)
            .tint(Palette.accent)
            .focused(focused)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            // Found already: only the keyboard is in the way.
            .submitLabel(.search)
            if !query.isEmpty {
                IconAction(.circleX, String(localized: "清除搜索"), size: 18) {
                    query = ""
                }
            }
        }
        .padding(.leading, Space.x12)
        .frame(minHeight: Dimens.touch)
        .background(
            Palette.surface, in: RoundedRectangle(cornerRadius: Radius.md, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: Radius.md + 1, style: .continuous)
                .strokeBorder(Palette.accent, lineWidth: 2)
                .padding(-2)
                .opacity(focused.wrappedValue ? 1 : 0)
                .allowsHitTesting(false)
        }
        // All of it is the field's, not the words alone.
        .contentShape(Rectangle())
        .onTapGesture { focused.wrappedValue = true }
    }
}

/// What a page or a list says when it has nothing: a title, a line about it,
/// and what to do next. A search that finds nothing has no `icon`.
struct EmptyPage<Actions: View>: View {
    var icon: Lucide?
    let title: String
    var text: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        GeometryReader { room in
            ScrollView {
                EmptyWords(icon: icon, title: title, text: text) { actions }
                    .frame(maxWidth: .infinity, minHeight: room.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }
}

/// What an `EmptyPage` says, for a page that has more under it and scrolls by
/// itself.
struct EmptyWords<Actions: View>: View {
    var icon: Lucide?
    let title: String
    var text: String?
    @ViewBuilder let actions: Actions

    var body: some View {
        VStack(spacing: Space.x8) {
            if let icon {
                LucideIcon(icon, size: 32, color: Palette.textMuted, weight: Lucide.Weight.thin)
            }
            Text(title)
                .type(.panelTitle)
                .accessibilityAddTraits(.isHeader)
            if let text {
                Text(text)
                    .type(.body, Palette.textSoft)
                    .frame(maxWidth: 300)
            }
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Space.x12) { actions }
                VStack(spacing: Space.x8) { actions }
            }
            .padding(.top, Space.x8)
        }
        .multilineTextAlignment(.center)
        .padding(.horizontal, Space.x24)
        .padding(.vertical, Space.x32)
    }
}

/// That something is on its way, in the middle of its page: said once it
/// takes a moment.
struct WaitingPage: View {
    let text: String
    @State private var late = false

    var body: some View {
        VStack(spacing: Space.x12) {
            ProgressView()
                .tint(Palette.accent)
            Text(text)
                .type(.body, Palette.textSoft)
                .multilineTextAlignment(.center)
        }
        .padding(Space.x24)
        .opacity(late ? 1 : 0)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task {
            try? await Task.sleep(for: .milliseconds(300))
            late = true
        }
    }
}

extension View {
    /// Says whether what scrolls in it is away from its top, for the line
    /// under what stays in place over it. Never before iOS 18.
    @ViewBuilder
    func onLeavingTop(_ action: @escaping (Bool) -> Void) -> some View {
        if #available(iOS 18, *) {
            onScrollGeometryChange(for: Bool.self) {
                $0.contentOffset.y + $0.contentInsets.top > 1
            } action: { _, away in
                action(away)
            }
        } else {
            self
        }
    }
}

/// The line under what stays in place, while what is under it is scrolled.
struct ScrollEdge: View {
    let shown: Bool

    var body: some View {
        Palette.line
            .frame(height: 1)
            .opacity(shown ? 1 : 0)
    }
}

extension View {
    /// Keeps the swipe from the screen's edge back to the page under, which a
    /// stack drops along with the system's navigation bar. On the stack's
    /// first page, which is there as long as it is. A form in `slot` that
    /// would lose something is asked for instead.
    func swipesBack(_ slot: FormSlot? = nil) -> some View {
        background(SwipesBack(slot: slot).frame(width: 0, height: 0).accessibilityHidden(true))
    }
}

private struct SwipesBack: UIViewControllerRepresentable {
    let slot: FormSlot?

    func makeUIViewController(context: Context) -> Asked { Asked() }

    func updateUIViewController(_ asked: Asked, context: Context) {
        asked.slot = slot
    }

    final class Asked: UIViewController, UIGestureRecognizerDelegate {
        var slot: FormSlot?

        override func viewIsAppearing(_ animated: Bool) {
            super.viewIsAppearing(animated)
            navigationController?.interactivePopGestureRecognizer?.delegate = self
        }

        func gestureRecognizerShouldBegin(_ gesture: UIGestureRecognizer) -> Bool {
            // The first page has none under it: the stack would hang.
            guard (navigationController?.viewControllers.count ?? 0) > 1 else { return false }
            if let slot, !slot.goesWithASwipe {
                slot.back()
                return false
            }
            return true
        }
    }
}
