import SwiftUI
import UIKit

/// An icon on a grid of 24, as lines unless it is `solid`; the icons are in
/// `Lucide.swift`.
struct Lucide: Equatable, Sendable {
    let path: Path
    let solid: Bool

    init(_ data: String, solid: Bool = false) {
        path = Self.path(data)
        self.solid = solid
    }

    /// How thick its lines are: thicker where it is the one chosen.
    enum Weight {
        static let normal = 1.75
        static let strong = 2.0
        static let thin = 1.5
    }

    /// The path `generate.py` wrote: `M`, `L`, `C` and `Z`, all from the
    /// grid's corner, with a space between every two.
    private static func path(_ data: String) -> Path {
        var path = Path()
        var words = data.split(separator: " ")[...]
        func point() -> CGPoint {
            CGPoint(
                x: words.popFirst().flatMap { Double($0) } ?? .nan,
                y: words.popFirst().flatMap { Double($0) } ?? .nan)
        }
        while let word = words.popFirst() {
            switch word {
            case "M": path.move(to: point())
            case "L": path.addLine(to: point())
            case "C":
                let (from, to) = (point(), point())
                path.addCurve(to: point(), control1: from, control2: to)
            case "Z": path.closeSubpath()
            default: assertionFailure("not one of the generator's: \(word)")
            }
        }
        return path
    }
}

/// `icon` in the color of the words beside it. One that stands alone has its
/// `accessibilityLabel` from its caller; it is silent by itself.
struct LucideIcon: View {
    let icon: Lucide
    var size = Dimens.icon
    var color = Palette.textSoft
    var weight = Lucide.Weight.normal

    init(
        _ icon: Lucide, size: CGFloat = Dimens.icon, color: Color = Palette.textSoft,
        weight: Double = Lucide.Weight.normal
    ) {
        self.icon = icon
        self.size = size
        self.color = color
        self.weight = weight
    }

    var body: some View {
        let scale = size / 24
        let path = icon.path.applying(CGAffineTransform(scaleX: scale, y: scale))
        Group {
            if icon.solid {
                path.fill(color)
            } else {
                path.stroke(
                    color,
                    style: StrokeStyle(lineWidth: weight * scale, lineCap: .round, lineJoin: .round))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// A folder: with the marks of the hosts, the only icon that has a color of
/// its own.
struct FolderIcon: View {
    var size: CGFloat = 24

    var body: some View {
        let scale = size / 24
        let path = Lucide.folder.path.applying(CGAffineTransform(scaleX: scale, y: scale))
        path
            .fill(Palette.folder)
            .stroke(
                Palette.folderLine,
                style: StrokeStyle(
                    lineWidth: Lucide.Weight.normal * scale, lineCap: .round, lineJoin: .round))
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

extension Lucide {
    /// For what takes only a picture: a swiped row's buttons, the system's
    /// menus.
    @MainActor
    func image(size: CGFloat = Dimens.iconLg) -> Image {
        let drawn = UIGraphicsImageRenderer(size: CGSize(width: size, height: size)).image { context in
            let scale = size / 24
            let canvas = context.cgContext
            canvas.scaleBy(x: scale, y: scale)
            canvas.addPath(path.cgPath)
            if solid {
                canvas.fillPath()
            } else {
                canvas.setLineWidth(Weight.normal)
                canvas.setLineCap(.round)
                canvas.setLineJoin(.round)
                canvas.strokePath()
            }
        }
        return Image(uiImage: drawn.withRenderingMode(.alwaysTemplate))
    }
}

/// The logo's cursor, after the name of where the user is: the only thing
/// that says so, and used for nothing else. What it says is said again to
/// VoiceOver, by `.isSelected`.
struct Cursor: View {
    var height: CGFloat = 15
    @Environment(\.typeScale) private var scale

    var body: some View {
        Capsule()
            .fill(Palette.accent)
            .frame(width: Dimens.cursor, height: height * scale)
            .accessibilityHidden(true)
    }
}
