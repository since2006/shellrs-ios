import CoreGraphics
import Testing

@testable import ShellRS

struct AppLayoutTests {
    @Test func aSidebarNeedsRoomForBothColumnsAndARegularSizeClass() {
        #expect(!AppLayout(width: 620, regular: true).isWide)
        #expect(AppLayout(width: 621, regular: true).isWide)
        #expect(!AppLayout(width: 1200, regular: false).isWide)
        #expect(!AppLayout(width: .nan, regular: true).isWide)
    }

    /// In full, its icons alone, or nothing: what a terminal and the tool
    /// beside it leave of what was asked for.
    @Test func theSidebarMakesRoomInSteps() {
        let files = AppLayout.filesMinimum
        let upright = AppLayout(width: 834, regular: true)
        #expect(upright.sidebar(full: true, pane: nil) == .full)
        #expect(upright.sidebar(full: false, pane: nil) == .rail)
        #expect(upright.sidebar(full: true, pane: files) == .rail)
        #expect(upright.sidebar(full: true, pane: AppLayout.assistantMinimum) == .rail)
        // 400 + 320 + 220 and a line between each two.
        #expect(AppLayout(width: 941, regular: true).sidebar(full: true, pane: files) == .rail)
        #expect(AppLayout(width: 942, regular: true).sidebar(full: true, pane: files) == .full)
        #expect(AppLayout(width: 942, regular: true).sidebar(full: false, pane: files) == .rail)
        #expect(AppLayout(width: 785, regular: true).sidebar(full: true, pane: files) == .hidden)
        #expect(AppLayout(width: 786, regular: true).sidebar(full: true, pane: files) == .rail)
        #expect(AppLayout.compact.sidebar(full: true, pane: nil) == .hidden)
        #expect(!AppLayout(width: 720, regular: true).fitsFilesBesideTerminal)
        #expect(AppLayout(width: 721, regular: true).fitsFilesBesideTerminal)
    }

    /// AI 助手 is wider than the files, as on the desktop: it needs more
    /// room beside the terminal, and more still with the sidebar.
    @Test func theAssistantNeedsMoreRoomThanTheFiles() {
        let assistant = AppLayout.assistantMinimum
        #expect(!AppLayout(width: 760, regular: true).fitsBesideTerminal(pane: assistant))
        #expect(AppLayout(width: 761, regular: true).fitsBesideTerminal(pane: assistant))
        #expect(AppLayout(width: 981, regular: true).sidebar(full: true, pane: assistant) == .rail)
        #expect(AppLayout(width: 982, regular: true).sidebar(full: true, pane: assistant) == .full)
        #expect(!AppLayout.compact.fitsBesideTerminal(pane: assistant))
    }

    /// The details of what is chosen in a list beside it, or in its place.
    @Test func detailsStandBesideAListWhereThereIsRoom() {
        #expect(AppLayout(width: 1194, regular: true).listBesideDetail(sidebar: .full) == 380)
        #expect(AppLayout(width: 834, regular: true).listBesideDetail(sidebar: .full) == nil)
        // The list a little narrower for them.
        #expect(AppLayout(width: 834, regular: true).listBesideDetail(sidebar: .rail) == 368)
        #expect(AppLayout(width: 785, regular: true).listBesideDetail(sidebar: .rail) == nil)
        #expect(AppLayout(width: 786, regular: true).listBesideDetail(sidebar: .rail) == 320)
        #expect(AppLayout(width: 1200, regular: false).listBesideDetail(sidebar: .hidden) == nil)
    }

    @Test func aTerminalAvoidsHorizontalAndVerticalFolds() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        let horizontal = CGRect(x: 0, y: 280, width: 800, height: 40)
        #expect(
            UnobscuredRegion.largest(in: bounds, avoiding: [horizontal])
                == CGRect(x: 0, y: 0, width: 800, height: 280))
        let vertical = CGRect(x: 380, y: 0, width: 40, height: 600)
        #expect(
            UnobscuredRegion.largest(in: bounds, avoiding: [vertical])
                == CGRect(x: 0, y: 0, width: 380, height: 600))
    }

    @Test func camerasAndMultipleObstructionsLeaveOneUsableRectangle() {
        let bounds = CGRect(x: 0, y: 0, width: 800, height: 600)
        let obstacles = [
            CGRect(x: 0, y: 280, width: 800, height: 40),
            CGRect(x: 0, y: 0, width: 80, height: 80),
        ]
        let result = UnobscuredRegion.largest(in: bounds, avoiding: obstacles)
        #expect(result == CGRect(x: 0, y: 320, width: 800, height: 280))
        #expect(obstacles.allSatisfy { result.intersection($0).isEmpty })
        #expect(UnobscuredRegion.largest(in: bounds, avoiding: [.zero, .null]) == bounds)
        #expect(UnobscuredRegion.largest(in: bounds, avoiding: [bounds]).isEmpty)
    }
}
