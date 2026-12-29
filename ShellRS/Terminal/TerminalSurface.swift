import SwiftTerm
import SwiftUI
import UIKit

/// SwiftTerm's view and what it asks of the app. The only file that sees
/// SwiftTerm: its `Terminal` and `TerminalOptions` are not the core's.
///
/// It outlives SwiftUI's views, so the screen keeps its text when the
/// terminal is hidden and shown again.
@MainActor
final class TerminalSurface: NSObject, TerminalViewDelegate {
    let view: TerminalView
    private var lastReportedSize: TerminalSize?
    private var restoreInput = false
    /// Another terminal shown in its place took the keys over: it does not
    /// take them back as it is shown again.
    private var gaveInput = false
    private var focusAllowed = true
    /// The tools' panel has the room of the on-screen keyboard, until the
    /// terminal is tapped to type into.
    private var yieldsKeyboard = false
    /// What the keys over the keyboard go by.
    let keys = TerminalKeys()
    /// The terminal was tapped, to type into in the panel's place.
    var onKeyboardWanted: () -> Void = {}
    /// Bytes the user typed or pasted.
    var onInput: (Data) -> Void = { _ in }
    /// The columns, rows and pixels the terminal now has.
    var onResize: (TerminalSize) -> Void = { _ in }
    /// The title the program in the terminal set.
    var onTitle: (String) -> Void = { _ in }

    /// The text size in points. The terminal then has other columns and
    /// rows: SwiftTerm reports them through `sizeChanged`, as it reports a
    /// new window size.
    var fontSize: Double {
        didSet {
            if fontSize != oldValue {
                setFonts()
            }
        }
    }

    init(fontSize: Double) {
        self.fontSize = fontSize
        let view = ResizingTerminalView(
            frame: CGRect(x: 0, y: 0, width: 320, height: 480), font: Self.font(fontSize))
        self.view = view
        super.init()
        // Watching from here on: the first time it comes up counts too.
        _ = Keyboard.shared
        setFonts()
        // The app's own row of keys is `KeyBar`.
        view.inputAccessoryView = nil
        view.geometryChanged = { [weak self] in self?.reportSize() }
        view.terminalDelegate = self
        Self.color(view)
        view.keyboardDismissMode = .interactive
        view.focusChanged = { [weak self] in self?.keys.focused = $0 }
        view.refusesKeys = { [weak self] in self?.keepsKeyboardDown == true }
        // Beside SwiftTerm's own, which takes the keys: refused those.
        let tap = UITapGestureRecognizer(target: self, action: #selector(tapped))
        tap.cancelsTouchesInView = false
        tap.delegate = self
        view.addGestureRecognizer(tap)
        NotificationCenter.default.addObserver(
            self, selector: #selector(ctrlLetGo), name: .terminalViewControlModifierReset, object: view)
    }

    /// The size the terminal has now.
    var size: TerminalSize {
        let dimensions = view.terminalDimensions
        let scale = view.traitCollection.displayScale
        return TerminalSize(
            columns: UInt32(max(dimensions.cols, 1)),
            rows: UInt32(max(dimensions.rows, 1)),
            width: Self.pixels(view.bounds.width * scale),
            height: Self.pixels(view.bounds.height * scale))
    }

    private static func pixels(_ value: CGFloat) -> UInt32 {
        guard value.isFinite, value > 0 else { return 0 }
        return UInt32(min(value.rounded(.down), CGFloat(UInt32.max)))
    }

    private func reportSize() {
        guard view.window != nil else { return }
        let size = size
        guard size.isValid, size != lastReportedSize else { return }
        lastReportedSize = size
        onResize(size)
    }

    /// A surface has exactly one UIKit owner, even if SwiftUI creates the new
    /// shell before dismantling the old one. An old host cannot detach its successor.
    func attach(to host: UIView) {
        guard view.superview !== host else { return }
        restoreInput = restoreInput || view.isFirstResponder
        view.removeFromSuperview()
        host.addSubview(view)
        // A newly created SwiftUI host initially has zero bounds. Keep the
        // emulator's old grid until its successor has a real viewport.
        if !host.bounds.isEmpty { view.frame = host.bounds }
        view.autoresizingMask = []
    }

    func detach(from host: UIView) {
        guard view.superview === host else { return }
        restoreInput = !gaveInput && (restoreInput || view.isFirstResponder)
        gaveInput = false
        view.removeFromSuperview()
    }

    /// Shown in this one's place, `next` is typed into straight away if this
    /// one was: the keyboard stays up from one to the other.
    func giveInput(to next: TerminalSurface) {
        next.restoreInput = restoreInput || view.isFirstResponder
        restoreInput = false
        gaveInput = true
    }

    /// Gone to by the user, it is typed into straight away: the keyboard comes
    /// up as it shows, or once what is in front of it goes. Not in the place
    /// of its tools' panel.
    func takeInput() {
        restoreInput = true
        attachedToWindow()
    }

    func attachedToWindow() {
        guard focusAllowed, view.window != nil else { return }
        if restoreInput {
            restoreInput = false
            focus()
        } else {
            focusForKeyboard()
        }
    }

    func setFocusAllowed(_ allowed: Bool) {
        guard focusAllowed != allowed else { return }
        focusAllowed = allowed
        if allowed {
            attachedToWindow()
        } else if view.isFirstResponder {
            restoreInput = true
            _ = view.resignFirstResponder()
        }
    }

    /// What was copied, as typed: whole, where the program takes a paste so.
    func paste() {
        view.paste(nil)
    }

    /// Shows what the server sent.
    func feed(_ bytes: Data) {
        view.feed(byteArray: ArraySlice(bytes))
    }

    /// Writes a line of the app's own into the terminal, dimmed, as the
    /// desktop writes its notices.
    func notice(_ text: String) {
        view.feed(text: "\r\n\u{1b}[2m\(text)\u{1b}[0m\r\n")
    }

    /// The text on the screen and above it.
    var text: String {
        String(decoding: view.getBufferAsData(), as: UTF8.self)
    }

    /// What a terminal shows, for AI 助手's `read_terminal`.
    struct Recent: Equatable {
        var text: String
        /// A full-screen program's screen: its buffer keeps nothing above.
        var fullScreen: Bool
    }

    /// The last `lines` lines as plain text, wrapped lines joined and the
    /// blank ones under the last left out.
    func recentText(lines: Int) -> Recent {
        guard let snapshot = view.terminalContentSnapshot(region: .history(maximumScrollbackRows: .max))
        else {
            return Recent(text: "", fullScreen: false)
        }
        var all: [String] = []
        for row in snapshot.rows {
            if row.isWrapped, let last = all.popLast() {
                all.append(last + row.text)
            } else {
                all.append(row.text)
            }
        }
        all = all.map(\.trimmingTrailingWhitespace)
        while all.last?.isEmpty == true {
            all.removeLast()
        }
        return Recent(
            text: all.suffix(max(lines, 1)).joined(separator: "\n"),
            fullScreen: snapshot.inputState.isAlternateBuffer)
    }

    /// Why a command could not go on the shell's line.
    enum InsertProblem {
        case fullScreen
        case multiline
    }

    /// Puts `command` on the shell's line in place of what was typed there
    /// (Ctrl+E, Ctrl+U), and with `run` presses Enter, as the desktop's
    /// 插入终端, 命令片段 and 历史命令 do: not over a full-screen program, and
    /// not a command of several lines left on the line unless the program
    /// takes a paste whole (without one, its first line break would run
    /// it). Nil when it went in. As Android's `insertCommand`.
    func insertCommand(_ command: String, run: Bool = false) -> InsertProblem? {
        let state = view.terminalInputStateSnapshot()
        if state?.isAlternateBuffer == true {
            return .fullScreen
        }
        let bracketed = state?.bracketedPasteMode == true
        if !run, command.contains(where: \.isNewline), !bracketed {
            return .multiline
        }
        // As a paste: lines end in Enter, and nothing in it can end the paste.
        let lines = command.replacingOccurrences(of: "\r\n", with: "\r")
            .replacingOccurrences(of: "\n", with: "\r")
            .filter { $0 != "\u{1b}" }
        let text = bracketed ? "\u{1b}[200~\(lines)\u{1b}[201~" : lines
        onInput(Data("\u{05}\u{15}".utf8) + Data(text.utf8) + Data((run ? "\r" : "").utf8))
        return nil
    }

    /// Whether the panel keeps the on-screen keyboard away; one attached
    /// takes no room.
    private var keepsKeyboardDown: Bool {
        yieldsKeyboard && Keyboard.shared.typesOnScreen
    }

    /// A tap on the terminal over its panel: the panel goes, and the keyboard
    /// comes in its place.
    @objc private func tapped() {
        guard keepsKeyboardDown else { return }
        yieldsKeyboard = false
        onKeyboardWanted()
        focus()
    }

    func setYieldsKeyboard(_ yields: Bool) {
        guard yieldsKeyboard != yields else { return }
        yieldsKeyboard = yields
        if keepsKeyboardDown {
            dismissInput()
        }
    }

    /// Takes the keys; not from the panel under it unless the user `asked`.
    func focus(asked: Bool = false) {
        if asked, !focusAllowed {
            // As what is in front of it goes.
            restoreInput = true
            return
        }
        guard focusAllowed, view.window != nil else { return }
        if asked, keepsKeyboardDown {
            tapped()
            return
        }
        _ = view.becomeFirstResponder()
    }

    /// The keyboard a terminal comes up with, of those the user has: English
    /// to begin with, as commands are, then the `last` one used in it. Nil,
    /// without an English one: the system's choice.
    static func keyboard(last: UITextInputMode?, among all: [UITextInputMode]) -> UITextInputMode? {
        if let last, all.contains(last) {
            return last
        }
        return all.first { $0.primaryLanguage?.hasPrefix("en") == true }
    }

    /// Explicitly hiding or leaving a terminal ends its input intent. A later
    /// resize may restore active input, but must not resurrect a dismissed keyboard.
    func dismissInput() {
        restoreInput = false
        _ = view.resignFirstResponder()
    }

    // MARK: The keys over the keyboard

    /// Sends `key`; ctrl is held for the next one, or let go.
    func press(_ key: TerminalKey) {
        if key == .ctrl {
            keys.ctrl.toggle()
            view.controlModifier = keys.ctrl
            return
        }
        let ctrl = keys.ctrl
        view.controlModifier = false
        switch key {
        case .ctrl: break
        case .typed(let text): view.insertText(text)
        case .esc: view.send(EscapeSequences.cmdEsc)
        case .tab: view.send(EscapeSequences.cmdTab)
        case .up: ctrl ? view.send(txt: "\u{1b}[1;5A") : view.sendKeyUp()
        case .down: ctrl ? view.send(txt: "\u{1b}[1;5B") : view.sendKeyDown()
        case .right: ctrl ? view.send(txt: "\u{1b}[1;5C") : view.sendKeyRight()
        case .left: ctrl ? view.send(txt: "\u{1b}[1;5D") : view.sendKeyLeft()
        case .function(let number): view.send(Self.function(number, ctrl: ctrl))
        }
    }

    /// What F`number` sends, as xterm does: with ctrl, that as its modifier.
    private static func function(_ number: Int, ctrl: Bool) -> [UInt8] {
        let plain = EscapeSequences.cmdF[number - 1]
        guard ctrl, let last = plain.last else {
            return plain
        }
        // F1 to F4 have no number of their own, the rest end in ~.
        return number <= 4
            ? Array("\u{1b}[1;5".utf8) + [last] : plain.dropLast() + Array(";5".utf8) + [last]
    }

    /// SwiftTerm let ctrl go, once a key typed took it.
    @objc private func ctrlLetGo() {
        if keys.ctrl {
            keys.ctrl = false
        }
    }

    /// Takes the keys if a keyboard is attached, once the view is in the
    /// window: shown, the terminal is typed into straight away. Without a
    /// keyboard it stays as it is, rather than bring up the on-screen one.
    func focusForKeyboard() {
        guard Keyboard.shared.attached() else {
            return
        }
        DispatchQueue.main.async {
            guard self.view.window != nil else { return }
            self.focus()
        }
    }

    // MARK: Looks

    private func setFonts() {
        view.setFonts(
            normal: Self.font(fontSize), bold: Self.font(fontSize, bold: true),
            italic: Self.font(fontSize, italic: true),
            boldItalic: Self.font(fontSize, bold: true, italic: true))
    }

    /// JetBrains Mono, a cell a character: it joins some, as -> and !=, unless
    /// told not to. It comes without an italic: the upright one leans.
    private static func font(_ size: Double, bold: Bool = false, italic: Bool = false) -> UIFont {
        let off = ["calt", "liga"].map {
            [kCTFontOpenTypeFeatureTag: $0 as CFString, kCTFontOpenTypeFeatureValue: 0 as CFNumber]
                as CFDictionary
        }
        var descriptor = UIFontDescriptor(fontAttributes: [
            .name: MonoFont.names[bold ? 2 : 0],
            UIFontDescriptor.AttributeName(rawValue: kCTFontFeatureSettingsAttribute as String): off,
        ])
        if italic {
            descriptor = descriptor.withMatrix(CGAffineTransform(a: 1, b: 0, c: 0.2, d: 1, tx: 0, ty: 0))
        }
        return UIFont(descriptor: descriptor, size: size)
    }

    /// The desktop's default theme, ShellRS Dark, with the logo's cursor;
    /// dark whatever the system's appearance.
    private static func color(_ view: TerminalView) {
        let dark = UITraitCollection(userInterfaceStyle: .dark)
        func color(_ color: SwiftUI.Color) -> UIColor {
            UIColor(color).resolvedColor(with: dark)
        }
        view.installColors(
            [
                Palette.ansi0, Palette.ansi1, Palette.ansi2, Palette.ansi3, Palette.ansi4,
                Palette.ansi5, Palette.ansi6, Palette.ansi7, Palette.ansi8, Palette.ansi9,
                Palette.ansi10, Palette.ansi11, Palette.ansi12, Palette.ansi13, Palette.ansi14,
                Palette.ansi15,
            ].map {
                var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
                color($0).getRed(&red, green: &green, blue: &blue, alpha: nil)
                return Color(
                    red8: UInt16((red * 255).rounded()), green8: UInt16((green * 255).rounded()),
                    blue8: UInt16((blue * 255).rounded()))
            })
        view.nativeBackgroundColor = color(Palette.termBg)
        view.nativeForegroundColor = color(Palette.termText)
        view.caretColor = color(Palette.accent)
        view.caretTextColor = color(Palette.onAccent)
    }

    // MARK: TerminalViewDelegate

    func sizeChanged(source: TerminalView, newCols: Int, newRows: Int) {
        reportSize()
    }

    func setTerminalTitle(source: TerminalView, title: String) {
        onTitle(title)
    }

    func hostCurrentDirectoryUpdate(source: TerminalView, directory: String?) {}

    func send(source: TerminalView, data: ArraySlice<UInt8>) {
        onInput(Data(data))
    }

    func scrolled(source: TerminalView, position: Double) {}

    /// Web links open in the browser; nothing else a program prints opens.
    func requestOpenLink(source: TerminalView, link: String, params: [String: String]) {
        guard let url = URL(string: link), ["http", "https"].contains(url.scheme?.lowercased())
        else {
            return
        }
        UIApplication.shared.open(url)
    }

    /// OSC 52: what a program copies goes on the clipboard. Reading it back
    /// stays denied (SwiftTerm's default).
    func clipboardCopy(source: TerminalView, content: Data) {
        if let text = String(data: content, encoding: .utf8) {
            UIPasteboard.general.string = text
        }
    }

    func rangeChanged(source: TerminalView, startY: Int, endY: Int) {}
}

extension TerminalSurface: UIGestureRecognizerDelegate {
    func gestureRecognizer(
        _ gestureRecognizer: UIGestureRecognizer,
        shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer
    ) -> Bool {
        true
    }
}

/// The terminal's size in characters and pixels.
struct TerminalSize: Equatable {
    var columns: UInt32
    var rows: UInt32
    var width: UInt32
    var height: UInt32

    var isValid: Bool { columns > 0 && rows > 0 && width > 0 && height > 0 }
}

/// SwiftTerm reports character-grid changes. Pixel-only changes and a new display
/// scale must also reach the remote PTY, after UIKit has completed its layout.
private final class ResizingTerminalView: TerminalView {
    var geometryChanged: () -> Void = {}
    /// Whether the terminal leaves the keys alone: UIKit gives them back to
    /// it by itself, as a menu of the bar closes.
    var refusesKeys: () -> Bool = { false }
    /// It takes the keys, or no longer does.
    var focusChanged: (Bool) -> Void = { _ in }

    /// The keyboard it was last typed into with.
    private var lastKeyboard: UITextInputMode?
    /// The keyboard to come up with, only as it takes the keys: said any
    /// later, it would undo the user's switching to another.
    private var startingKeyboard: UITextInputMode?

    override var textInputMode: UITextInputMode? {
        startingKeyboard ?? super.textInputMode
    }

    override func becomeFirstResponder() -> Bool {
        guard !refusesKeys() else { return false }
        if !isFirstResponder {
            startingKeyboard = TerminalSurface.keyboard(
                last: lastKeyboard, among: UITextInputMode.activeInputModes)
        }
        defer { startingKeyboard = nil }
        guard super.becomeFirstResponder() else { return false }
        focusChanged(true)
        return true
    }

    override func resignFirstResponder() -> Bool {
        let keyboard = isFirstResponder ? textInputMode : nil
        guard super.resignFirstResponder() else { return false }
        lastKeyboard = keyboard ?? lastKeyboard
        focusChanged(false)
        return true
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        geometryChanged()
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        setNeedsLayout()
    }
}

final class TerminalSurfaceHost: UIView {
    let surface: TerminalSurface
    var allowsFocus: Bool

    init(surface: TerminalSurface, allowsFocus: Bool = true) {
        self.surface = surface
        self.allowsFocus = allowsFocus
        super.init(frame: .zero)
        surface.attach(to: self)
        surface.setFocusAllowed(allowsFocus)
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil, surface.view.superview === self {
            surface.setFocusAllowed(allowsFocus)
            surface.attachedToWindow()
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if surface.view.superview === self, !bounds.isEmpty {
            surface.view.frame = bounds
        }
    }
}

/// The surface in SwiftUI.
struct TerminalSurfaceView: UIViewRepresentable {
    let surface: TerminalSurface
    @Environment(AppModel.self) private var model

    func makeUIView(context: Context) -> TerminalSurfaceHost {
        surface.onKeyboardWanted = { [weak model] in
            guard let model, model.sideToolInPanel else { return }
            model.sideTool = nil
        }
        surface.setYieldsKeyboard(model.sideToolInPanel)
        return TerminalSurfaceHost(surface: surface, allowsFocus: model.terminalInputAllowed)
    }

    func updateUIView(_ view: TerminalSurfaceHost, context: Context) {
        surface.setYieldsKeyboard(model.sideToolInPanel)
        view.allowsFocus = model.terminalInputAllowed
        if surface.view.superview === view { surface.setFocusAllowed(view.allowsFocus) }
    }

    static func dismantleUIView(_ view: TerminalSurfaceHost, coordinator: ()) {
        view.surface.detach(from: view)
    }
}
