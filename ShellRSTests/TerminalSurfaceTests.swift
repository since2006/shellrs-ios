import Testing
import UIKit

@testable import ShellRS

@MainActor
@Suite(.serialized)
struct TerminalSurfaceTests {
    @Test func anOldHostCannotDetachTheSurfaceFromItsSuccessor() {
        let surface = TerminalSurface(fontSize: 13)
        surface.feed(Data("still-here".utf8))
        let old = TerminalSurfaceHost(surface: surface)
        let next = TerminalSurfaceHost(surface: surface)
        #expect(old.subviews.isEmpty)
        #expect(surface.view.superview === next)
        surface.detach(from: old)
        #expect(surface.view.superview === next)
        #expect(surface.text.contains("still-here"))
        surface.detach(from: next)
        #expect(surface.view.superview == nil)
    }

    @Test func resizingReportsPixelsEvenWhenTheCharacterGridDoesNotChange() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.isHidden = false
        defer { window.isHidden = true }

        let surface = TerminalSurface(fontSize: 13)
        let host = TerminalSurfaceHost(surface: surface)
        controller.view.addSubview(host)
        var reported: [TerminalSize] = []
        surface.onResize = { reported.append($0) }

        func layout(width: CGFloat, height: CGFloat) {
            host.frame = CGRect(x: 0, y: 0, width: width, height: height)
            host.layoutIfNeeded()
            surface.view.setNeedsLayout()
            surface.view.layoutIfNeeded()
        }

        layout(width: 500, height: 300)
        let first = try #require(reported.last)
        let count = reported.count
        layout(width: 500, height: 300)
        #expect(reported.count == count)
        layout(width: 501, height: 300)
        let last = try #require(reported.last)
        #expect(last.columns == first.columns)
        #expect(last.rows == first.rows)
        #expect(last.width != first.width)
        #expect(reported.count == count + 1)
        layout(width: 0, height: 0)
        #expect(reported.count == count + 1)
        #expect(reported.allSatisfy { $0.isValid })
    }

    @Test func changingHostsBehindAFormDoesNotStealItsKeyboardFocus() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let surface = TerminalSurface(fontSize: 13)
        let old = TerminalSurfaceHost(surface: surface)
        controller.view.addSubview(old)
        old.frame = CGRect(x: 0, y: 0, width: 500, height: 300)
        surface.focus()
        surface.setFocusAllowed(false)
        #expect(!surface.view.isFirstResponder)

        let field = UITextField(frame: CGRect(x: 0, y: 320, width: 200, height: 44))
        controller.view.addSubview(field)
        field.becomeFirstResponder()
        let next = TerminalSurfaceHost(surface: surface, allowsFocus: false)
        controller.view.addSubview(next)
        next.frame = old.frame
        next.layoutIfNeeded()
        surface.detach(from: old)
        surface.attachedToWindow()
        #expect(field.isFirstResponder)
        #expect(!surface.view.isFirstResponder)
        #expect(surface.view.superview === next)
    }

    /// The keys over the keyboard send what the terminal's own do: the arrows
    /// by the program's mode, ctrl for the next key alone.
    @Test func theKeysOverTheKeyboardTypeAsAKeyboardDoes() {
        let surface = TerminalSurface(fontSize: 13)
        // SwiftTerm's own row is not there.
        #expect(surface.view.inputAccessoryView == nil)
        var typed = ""
        surface.onInput = { typed += String(decoding: $0, as: UTF8.self) }
        func sent(_ keys: TerminalKey...) -> String {
            typed = ""
            keys.forEach(surface.press)
            return typed
        }
        #expect(sent(.esc, .tab, .typed("|"), .typed("~")) == "\u{1b}\t|~")
        #expect(sent(.up, .down, .right, .left) == "\u{1b}[A\u{1b}[B\u{1b}[C\u{1b}[D")
        surface.feed(Data("\u{1b}[?1h".utf8))
        #expect(sent(.up) == "\u{1b}OA")
        #expect(sent(.function(1), .function(5), .function(10)) == "\u{1b}OP\u{1b}[15~\u{1b}[21~")

        #expect(sent(.ctrl, .left, .left) == "\u{1b}[1;5D\u{1b}OD")
        #expect(sent(.ctrl, .function(1), .ctrl, .function(5)) == "\u{1b}[1;5P\u{1b}[15;5~")
        #expect(!surface.keys.ctrl)
        // Held, for a letter of the keyboard's; tapped again, let go.
        typed = ""
        surface.press(.ctrl)
        #expect(surface.keys.ctrl)
        surface.view.insertText("c")
        #expect(typed == "\u{03}")
        #expect(!surface.keys.ctrl)
        #expect(sent(.ctrl, .ctrl, .typed("-")) == "-")
    }

    /// The desktop's default theme, whatever the system's appearance.
    @Test func theTerminalHasTheDesktopsColors() {
        let view = TerminalSurface(fontSize: 13).view
        func hex(_ color: UIColor) -> String {
            var (red, green, blue): (CGFloat, CGFloat, CGFloat) = (0, 0, 0)
            color.getRed(&red, green: &green, blue: &blue, alpha: nil)
            return [red, green, blue].map { String(format: "%02X", Int(($0 * 255).rounded())) }.joined()
        }
        #expect(hex(view.nativeBackgroundColor) == "1E1E1F")
        #expect(hex(view.nativeForegroundColor) == "E0E0E4")
        #expect(hex(view.caretColor) == "00D9C5")
        #expect(view.font.fontName == "JetBrainsMono-Regular")
    }

    /// Gone from one terminal to another while typing, the keyboard goes along.
    @Test func theNextTerminalTakesTheKeysOver() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let first = TerminalSurface(fontSize: 13)
        let next = TerminalSurface(fontSize: 13)
        func show(_ surface: TerminalSurface) -> TerminalSurfaceHost {
            let host = TerminalSurfaceHost(surface: surface)
            controller.view.addSubview(host)
            host.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
            return host
        }
        let old = show(first)
        first.focus()
        #expect(first.keys.focused)
        first.giveInput(to: next)
        let host = show(next)
        #expect(next.view.isFirstResponder)
        #expect(next.keys.focused)
        #expect(!first.keys.focused)
        first.detach(from: old)
        // Shown again, the first does not bring the keyboard up by itself.
        next.dismissInput()
        next.detach(from: host)
        _ = show(first)
        #expect(!first.view.isFirstResponder)
    }

    /// Gone to from the list, a terminal takes the keys once it shows and
    /// nothing is in front of it; its keyboard put away, it stays so.
    @Test func aTerminalGoneToTakesTheKeysOnceItShows() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let surface = TerminalSurface(fontSize: 13)
        func show(allowsFocus: Bool = true) -> TerminalSurfaceHost {
            let host = TerminalSurfaceHost(surface: surface, allowsFocus: allowsFocus)
            controller.view.addSubview(host)
            host.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
            return host
        }
        surface.takeInput()
        #expect(!surface.view.isFirstResponder)
        var host = show()
        #expect(surface.view.isFirstResponder)

        surface.dismissInput()
        surface.detach(from: host)
        surface.takeInput()
        host = show(allowsFocus: false)
        #expect(!surface.view.isFirstResponder)
        surface.setFocusAllowed(true)
        #expect(surface.view.isFirstResponder)
        surface.dismissInput()
        surface.setFocusAllowed(false)
        surface.setFocusAllowed(true)
        #expect(!surface.view.isFirstResponder)
    }

    /// The keyboard comes up in English, whatever was typed with elsewhere,
    /// then as the user left it in that terminal.
    @Test func theKeyboardStartsInEnglishThenStaysAsLeft() {
        final class Mode: UITextInputMode {
            private var language = ""
            override var primaryLanguage: String? { language }
            static func of(_ language: String) -> Mode {
                let mode = Mode()
                mode.language = language
                return mode
            }
        }
        let (pinyin, emoji, english) = (Mode.of("zh-Hans"), Mode.of("emoji"), Mode.of("en-US"))
        let all = [pinyin, emoji, english]
        #expect(TerminalSurface.keyboard(last: nil, among: all) === english)
        #expect(TerminalSurface.keyboard(last: pinyin, among: all) === pinyin)
        // Removed in the system's settings since.
        #expect(TerminalSurface.keyboard(last: pinyin, among: [emoji, english]) === english)
        #expect(TerminalSurface.keyboard(last: nil, among: [pinyin, emoji]) == nil)
    }

    /// What AI 助手's `read_terminal` gets: the last lines, a line the
    /// terminal wrapped as the one it is, the blank ones under the last left
    /// out, and whether a full-screen program shows.
    @Test func theAssistantReadsTheLastLinesAsTheyWereWritten() {
        let surface = TerminalSurface(fontSize: 13)
        let long = String(repeating: "x", count: 300)
        surface.feed(Data("one\r\ntwo  \r\n\(long)\r\n\r\nthree\r\n\r\n\r\n".utf8))
        #expect(surface.recentText(lines: 2) == .init(text: "\nthree", fullScreen: false))
        #expect(surface.recentText(lines: 5).text == "one\ntwo\n\(long)\n\nthree")
        #expect(surface.recentText(lines: 0).text == "three")

        surface.feed(Data("\u{1b}[?1049h\u{1b}[Htop - load 0.42".utf8))
        let screen = surface.recentText(lines: 200)
        #expect(screen.fullScreen)
        #expect(screen.text == "top - load 0.42")
        surface.feed(Data("\u{1b}[?1049l".utf8))
        #expect(!surface.recentText(lines: 1).fullScreen)
    }

    /// 插入终端: the command takes the place of what was typed on the
    /// shell's line, and nothing runs it; not over a full-screen program,
    /// and a command of several lines only where the program takes a paste
    /// whole.
    @Test func aCommandGoesOnTheShellsLineOnlyWhereItCan() {
        let surface = TerminalSurface(fontSize: 13)
        var typed: [Data] = []
        surface.onInput = { typed.append($0) }
        #expect(surface.insertCommand("df -h") == nil)
        #expect(typed == [Data("\u{05}\u{15}df -h".utf8)])

        #expect(surface.insertCommand("cd /tmp\nls") == .multiline)
        surface.feed(Data("\u{1b}[?2004h".utf8))
        #expect(surface.insertCommand("cd /tmp\nls") == nil)
        #expect(typed.last == Data("\u{05}\u{15}\u{1b}[200~cd /tmp\rls\u{1b}[201~".utf8))

        surface.feed(Data("\u{1b}[?1049h".utf8))
        #expect(surface.insertCommand("df -h") == .fullScreen)
        #expect(typed.count == 2)
    }

    /// 执行 presses Enter after it, several lines or not.
    @Test func aCommandToRunIsFollowedByEnter() {
        let surface = TerminalSurface(fontSize: 13)
        var typed: [Data] = []
        surface.onInput = { typed.append($0) }
        #expect(surface.insertCommand("df -h", run: true) == nil)
        #expect(surface.insertCommand("cd /tmp\nls", run: true) == nil)
        #expect(typed == [Data("\u{05}\u{15}df -h\r".utf8), Data("\u{05}\u{15}cd /tmp\rls\r".utf8)])
        surface.feed(Data("\u{1b}[?1049h".utf8))
        #expect(surface.insertCommand("df -h", run: true) == .fullScreen)
        #expect(typed.count == 2)
    }

    /// The tools' panel under the terminal has the on-screen keyboard's room:
    /// the terminal does not take the keys, not even as UIKit gives them
    /// back when a menu closes, until the user asks for them.
    @Test func thePanelKeepsTheKeyboardDownUntilAskedFor() throws {
        let scene = try #require(UIApplication.shared.connectedScenes.first as? UIWindowScene)
        let window = UIWindow(windowScene: scene)
        let controller = UIViewController()
        window.rootViewController = controller
        window.makeKeyAndVisible()
        defer { window.isHidden = true }
        let surface = TerminalSurface(fontSize: 13)
        let host = TerminalSurfaceHost(surface: surface)
        controller.view.addSubview(host)
        host.frame = CGRect(x: 0, y: 0, width: 400, height: 300)
        var wanted = 0
        surface.onKeyboardWanted = { wanted += 1 }
        func keyboard(_ height: CGFloat) {
            let screen = scene.screen.bounds
            NotificationCenter.default.post(
                name: UIResponder.keyboardWillChangeFrameNotification, object: nil,
                userInfo: [
                    UIResponder.keyboardFrameEndUserInfoKey: CGRect(
                        x: 0, y: screen.height - height, width: screen.width, height: height)
                ])
        }

        surface.focus()
        keyboard(330)
        #expect(surface.view.isFirstResponder)
        surface.setYieldsKeyboard(true)
        keyboard(0)
        #expect(!surface.view.isFirstResponder)
        surface.focus()
        #expect(!surface.view.becomeFirstResponder())
        surface.takeInput()
        #expect(!surface.view.isFirstResponder)
        #expect(wanted == 0)
        // As a tap on it does.
        surface.focus(asked: true)
        #expect(surface.view.isFirstResponder)
        #expect(wanted == 1)

        // Only the row of keys over an attached keyboard: it takes no room.
        keyboard(60)
        surface.setYieldsKeyboard(true)
        #expect(surface.view.isFirstResponder)
        surface.setYieldsKeyboard(false)
    }
}
