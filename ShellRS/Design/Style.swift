import SwiftUI
import UIKit

extension Palette {
    /// A color that follows the appearance around it: 0xAARRGGBB each.
    static func adaptive(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { UIColor(argb: $0.userInterfaceStyle == .dark ? dark : light) })
    }

    static func fixed(_ argb: UInt32) -> Color {
        Color(uiColor: UIColor(argb: argb))
    }
}

extension UIColor {
    fileprivate convenience init(argb: UInt32) {
        self.init(
            red: CGFloat((argb >> 16) & 0xff) / 255,
            green: CGFloat((argb >> 8) & 0xff) / 255,
            blue: CGFloat(argb & 0xff) / 255,
            alpha: CGFloat(argb >> 24) / 255)
    }
}

/// How a piece of text is set, at the system's normal text size; it grows
/// with that, up to twice.
struct TypeStyle {
    let size: CGFloat
    /// From one line to the next.
    let line: CGFloat
    let weight: Font.Weight
    /// In JetBrains Mono: what machines say, that has to be read letter by
    /// letter or lined up.
    var mono = false

    /// The font at `scale` times its size: not one that grows by itself, as
    /// the lines are to grow with it.
    fileprivate func font(scale: CGFloat) -> Font {
        guard mono else {
            return .system(size: size * scale, weight: weight)
        }
        return .custom(MonoFont.name(weight), fixedSize: size * scale)
    }

    /// What its lines take by themselves, to its size.
    fileprivate var natural: CGFloat {
        mono ? 1.32 : 1.193
    }
}

/// JetBrains Mono, in the app's bundle: `UIAppFonts` lists the files.
enum MonoFont {
    static let names = ["JetBrainsMono-Regular", "JetBrainsMono-Medium", "JetBrainsMono-Bold"]

    fileprivate static func name(_ weight: Font.Weight) -> String {
        switch weight {
        case .bold: names[2]
        case .medium, .semibold: names[1]
        default: names[0]
        }
    }
}

extension View {
    /// Its text as `style` has it, in `color`.
    func type(_ style: TypeStyle, _ color: Color = Palette.text) -> some View {
        modifier(Typed(style: style)).foregroundStyle(color)
    }
}

private struct Typed: ViewModifier {
    let style: TypeStyle
    @Environment(\.typeScale) private var scale

    func body(content: Content) -> some View {
        // The room a line has around it goes half over it, half under it,
        // the first and the last as well.
        let spare = max(0, (style.line - style.size * style.natural) * scale)
        content
            .font(style.font(scale: scale))
            .lineSpacing(spare)
            .padding(.vertical, spare / 2)
    }
}

extension EnvironmentValues {
    /// How much larger than normal the system's text is, up to twice.
    var typeScale: CGFloat {
        TypeScale.of(dynamicTypeSize)
    }

    /// Whether the text is so large that what stands side by side has to
    /// stack.
    var largeText: Bool {
        typeScale > 1.3
    }
}

enum TypeScale {
    /// As the system's body text grows.
    static func of(_ size: DynamicTypeSize) -> CGFloat {
        switch size {
        case .xSmall: 14 / 17
        case .small: 15 / 17
        case .medium: 16 / 17
        case .large: 1
        case .xLarge: 19 / 17
        case .xxLarge: 21 / 17
        case .xxxLarge: 23 / 17
        case .accessibility1: 28 / 17
        case .accessibility2: 33 / 17
        default: 2
        }
    }
}

/// How long a press and a choice take to show.
let pressTime = 0.12

/// Pressed by touch, its background turns to `pressed` for as long as it is.
struct PressStyle: ButtonStyle {
    var radius = Radius.md
    var resting = Color.clear
    var pressed = Palette.selected

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        configuration.label
            .background {
                ZStack {
                    shape.fill(resting)
                    shape.fill(pressed).opacity(configuration.isPressed ? 1 : 0)
                }
                .animation(.easeOut(duration: pressTime), value: configuration.isPressed)
            }
            .contentShape(shape)
            .contentShape(.hoverEffect, shape)
            .hoverEffect()
    }
}
