import SwiftUI

/// Layout belongs to the window's available space, never to a device name or idiom.
struct AppLayout: Equatable {
    /// A menu of pages, not the host list it once was; and that menu's icons
    /// alone.
    static let sidebarWidth = 220.0
    static let railWidth = 64.0
    static let terminalMinimum = 400.0
    static let filesMinimum = 320.0
    /// AI 助手 beside a terminal: wider than the files, as the desktop's.
    static let assistantMinimum = 360.0
    /// A list with the details of what is chosen in it beside it, the least
    /// it makes do with for them, and the least those take.
    static let listWidth = 380.0
    static let listMinimum = 320.0
    static let detailMinimum = 400.0
    static let divider = 1.0

    let width: Double
    let regular: Bool

    static let compact = AppLayout(width: 0, regular: false)

    var isWide: Bool {
        regular && width >= Self.sidebarWidth + Self.terminalMinimum + Self.divider
    }

    /// A terminal and a pane `pane` wide beside it, the sidebar put away.
    func fitsBesideTerminal(pane: Double) -> Bool {
        isWide && width >= Self.terminalMinimum + pane + Self.divider
    }

    /// What of the sidebar shows: as the user has it, `full` or its icons
    /// alone; and beside a terminal with a pane `pane` wide, as much of that
    /// as they leave room for, down to nothing.
    func sidebar(full: Bool, pane: Double?) -> SidebarSize {
        let asked = full ? SidebarSize.full : .rail
        let room = !isWide ? 0 : pane.map { width - Self.terminalMinimum - Self.divider - $0 } ?? width
        if room >= asked.width + Self.divider { return asked }
        return room >= Self.railWidth + Self.divider ? .rail : .hidden
    }

    /// How wide a list is with the details of what is chosen in it beside it
    /// and `sidebar` before it: as designed, or less for the details to have
    /// what they need; `nil` where there is not room for both.
    func listBesideDetail(sidebar: SidebarSize) -> Double? {
        let before = sidebar == .hidden ? 0 : sidebar.width + Self.divider
        let room = width - before - Self.divider - Self.detailMinimum
        return isWide && room >= Self.listMinimum ? min(room, Self.listWidth) : nil
    }

    var fitsFilesBesideTerminal: Bool {
        fitsBesideTerminal(pane: Self.filesMinimum)
    }
}

/// How much of a wide window's sidebar shows: with the pages' names, their
/// icons alone, or nothing.
enum SidebarSize {
    case full
    case rail
    case hidden

    var width: Double {
        switch self {
        case .full: AppLayout.sidebarWidth
        case .rail: AppLayout.railWidth
        case .hidden: 0
        }
    }
}

/// A terminal is rectangular: keep the entire viewport clear of folds and cameras.
/// Keeping all four remainders allows a later obstruction to select a different side.
enum UnobscuredRegion {
    static func largest(in bounds: CGRect, avoiding obstacles: [CGRect]) -> CGRect {
        var candidates = [bounds]
        for obstacle in obstacles where !obstacle.isNull && !obstacle.isEmpty {
            candidates = candidates.flatMap { candidate -> [CGRect] in
                let cut = candidate.intersection(obstacle)
                guard !cut.isNull, !cut.isEmpty else { return [candidate] }
                return [
                    CGRect(
                        x: candidate.minX, y: candidate.minY,
                        width: candidate.width, height: cut.minY - candidate.minY),
                    CGRect(
                        x: candidate.minX, y: cut.maxY,
                        width: candidate.width, height: candidate.maxY - cut.maxY),
                    CGRect(
                        x: candidate.minX, y: candidate.minY,
                        width: cut.minX - candidate.minX, height: candidate.height),
                    CGRect(
                        x: cut.maxX, y: candidate.minY,
                        width: candidate.maxX - cut.maxX, height: candidate.height),
                ].filter { $0.width > 0 && $0.height > 0 }
            }
        }
        return candidates.sorted {
            let a = $0.width * $0.height
            let b = $1.width * $1.height
            if a != b { return a > b }
            if $0.minY != $1.minY { return $0.minY < $1.minY }
            return $0.minX < $1.minX
        }.first ?? CGRect(origin: bounds.origin, size: .zero)
    }
}

struct UnobscuredArea<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        GeometryReader { geometry in
            let frame = frame(in: geometry)
            content()
                .frame(width: frame.width, height: frame.height)
                .offset(x: frame.minX, y: frame.minY)
        }
    }

    private func frame(in geometry: GeometryProxy) -> CGRect {
        let bounds = CGRect(origin: .zero, size: geometry.size)
        if #available(iOS 27.1, *) {
            let regions =
                geometry.reservedRegions(kind: .division)
                + geometry.reservedRegions(kind: .occlusion)
            let obstacles = regions.map { region in
                CGRect(
                    x: region.frame.minX - region.margins.leading,
                    y: region.frame.minY - region.margins.top,
                    width: region.frame.width + region.margins.leading + region.margins.trailing,
                    height: region.frame.height + region.margins.top + region.margins.bottom)
            }
            return UnobscuredRegion.largest(in: bounds, avoiding: obstacles)
        }
        return bounds
    }
}
