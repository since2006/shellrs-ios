import GameController
import SwiftUI
import UIKit

/// The on-screen keyboard, the same for all that types: whether it is up, and
/// whether there is one at all rather than a keyboard attached.
@Observable
@MainActor
final class Keyboard {
    static let shared = Keyboard()

    /// It is up, with keys: not the row an attached one leaves at the foot.
    private(set) var up = false
    /// Whether typing brings it up, as last seen; nothing seen, or a keyboard
    /// attached or gone since, `nil`.
    @ObservationIgnored private var seen: Bool?

    /// Whether a keyboard is attached. The tests say so themselves: a
    /// simulator has the Mac's, once typed into.
    @ObservationIgnored var attached: () -> Bool = { GCKeyboard.coalesced != nil }

    /// Whether typing takes room of the screen.
    var typesOnScreen: Bool { seen ?? !attached() }

    private init() {
        let center = NotificationCenter.default
        center.addObserver(
            self, selector: #selector(moves), name: UIResponder.keyboardWillChangeFrameNotification,
            object: nil)
        for name in [Notification.Name.GCKeyboardDidConnect, .GCKeyboardDidDisconnect] {
            center.addObserver(self, selector: #selector(attachedOrGone), name: name, object: nil)
        }
    }

    @objc private func moves(_ notification: Notification) {
        guard let end = notification.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect
        else {
            return
        }
        let scenes = UIApplication.shared.connectedScenes.lazy.compactMap { $0 as? UIWindowScene }
        guard let screen = notification.object as? UIScreen ?? scenes.first?.screen else {
            return
        }
        let height = screen.bounds.intersection(end).height
        // Put away, it says nothing of what comes up next.
        if height > 0 {
            seen = height > Self.leastHeight
        }
        let shown = height > Self.leastHeight
        if up != shown {
            up = shown
        }
    }

    @objc private func attachedOrGone() {
        seen = nil
    }

    private static let leastHeight: CGFloat = 120
}

/// What a terminal and the keys over the keyboard share.
@Observable
@MainActor
final class TerminalKeys {
    /// What is typed goes to the terminal.
    var focused = false
    /// ctrl is held for the next key.
    var ctrl = false
}

/// A key a phone's keyboard lacks.
enum TerminalKey: Hashable {
    /// Typed as it says.
    case typed(String)
    case esc
    case ctrl
    case tab
    case left
    case down
    case up
    case right
    /// F1 to F10.
    case function(Int)

    static let bar: [TerminalKey] =
        [
            .esc, .ctrl, .tab, .left, .down, .up, .right, .typed("|"), .typed("/"), .typed("~"),
            .typed("-"),
        ] + (1...10).map { .function($0) }

    /// What it says; an arrow has its icon instead.
    var label: String {
        switch self {
        case .typed(let text): text
        case .esc: "esc"
        case .ctrl: "ctrl"
        case .tab: "tab"
        case .function(let number): "F\(number)"
        case .left, .down, .up, .right: ""
        }
    }

    var icon: Lucide? {
        switch self {
        case .left: .arrowLeft
        case .down: .arrowDown
        case .up: .arrowUp
        case .right: .arrowRight
        default: nil
        }
    }

    /// What VoiceOver says.
    var said: String {
        switch self {
        case .left: String(localized: "向左")
        case .down: String(localized: "向下")
        case .up: String(localized: "向上")
        case .right: String(localized: "向右")
        default: label
        }
    }
}

/// The keys a phone's keyboard lacks, in a row over it: esc, ctrl, tab, the
/// arrows, a few symbols and F1–F10, sliding where they do not all fit. At
/// its start, staying there, 命令片段 if `snippets`; at its end what puts the
/// keyboard away. A keyboard attached has them all, and shows none of this.
struct KeyBar: View {
    let surface: TerminalSurface
    let snippets: (() -> Void)?

    var body: some View {
        HStack(spacing: 0) {
            if let snippets {
                IconAction(
                    .codeXml, SideTool.snippets.title, on: true, size: Dimens.icon, action: snippets)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(TerminalKey.bar, id: \.self) { key in
                        KeyCap(key: key, held: key == .ctrl && surface.keys.ctrl) {
                            surface.press(key)
                        }
                    }
                }
                .padding(.horizontal, snippets == nil ? Space.x6 : Space.x2)
            }
            IconAction(.keyboardOff, String(localized: "收起键盘"), size: Dimens.icon) {
                surface.dismissInput()
            }
        }
        .frame(height: Dimens.keyBar)
        .background { Palette.chrome.ignoresSafeArea(edges: .horizontal) }
        .overlay(alignment: .top) {
            Palette.line.frame(height: 1).ignoresSafeArea(edges: .horizontal)
        }
    }
}

/// A key, as high as the bar to the touch. It types as the finger leaves it,
/// so that sliding the row types nothing; held, an arrow types until then.
private struct KeyCap: View {
    let key: TerminalKey
    let held: Bool
    let press: () -> Void
    @State private var repeated = false
    @State private var repeating: Task<Void, Never>?

    var body: some View {
        Button {
            if !repeated {
                press()
            }
        } label: {
            Group {
                if let icon = key.icon {
                    LucideIcon(
                        icon, size: Dimens.iconSm, color: ink, weight: Lucide.Weight.strong)
                } else {
                    Text(verbatim: key.label)
                        .type(.key, ink)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.horizontal, Space.x6)
            .frame(minWidth: 32, minHeight: Dimens.key, maxHeight: Dimens.key)
        }
        .buttonStyle(KeyStyle(held: held, down: down))
        // As large as leaves a few of them in sight.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel(Text(verbatim: key.said))
        .accessibilityValue(held ? Text("已按住") : Text(verbatim: ""))
    }

    private var ink: Color { held ? Palette.onAccent : Palette.text }

    private func down(_ is: Bool) {
        repeating?.cancel()
        repeating = nil
        guard `is` else {
            return
        }
        repeated = false
        guard key.icon != nil else {
            return
        }
        repeating = Task {
            try? await Task.sleep(for: .milliseconds(350))
            while !Task.isCancelled {
                repeated = true
                press()
                try? await Task.sleep(for: .milliseconds(60))
            }
        }
    }
}

private struct KeyStyle: ButtonStyle {
    let held: Bool
    let down: (Bool) -> Void

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                held ? Palette.accent : configuration.isPressed ? Palette.control : Palette.selected,
                in: RoundedRectangle(cornerRadius: Radius.sm, style: .continuous)
            )
            .padding(.horizontal, Space.x2)
            .frame(maxHeight: .infinity)
            .contentShape(Rectangle())
            .onChange(of: configuration.isPressed) { _, pressed in down(pressed) }
    }
}
