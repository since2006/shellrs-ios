import QuickLook
import SwiftUI
import UIKit

/// What the user downloaded from a host, on this device: its folder in
/// 已下载的文件, laid out as on the server. Tap a file to look at it; hold it
/// to share it, or swipe to delete it. The Files app shows the same folders.
struct DownloadsView: View {
    let folder: DownloadsFolder
    let files: FilesModel
    @State private var scrolled = false

    var body: some View {
        @Bindable var folder = folder
        let items = folder.items ?? []
        VStack(spacing: 0) {
            ToolBar(title: folder.title ?? String(localized: "已下载的文件"), lead: .back(files)) {}
            ScrollEdge(shown: scrolled)
            List {
                SwiftUI.Group {
                    ForEach(items) { row($0) }
                    Color.clear.frame(height: Space.x16)
                }
                .fileRows()
            }
            .fileList()
            .onLeavingTop { scrolled = $0 }
            .refreshable { folder.load() }
            .overlay {
                if folder.items?.isEmpty == true {
                    EmptyWords(
                        icon: .download, title: String(localized: "还没有下载的文件"),
                        text: String(localized: "「文件」App 的 ShellRS 文件夹里也能看到下载的文件。")
                    ) {}
                    .allowsHitTesting(false)
                }
            }
        }
        // Read again when a download finished.
        .task(id: files.downloads) { folder.load() }
        .quickLookPreview($folder.preview, in: items.filter { !$0.isFolder }.map(\.url))
        .sheet(item: $folder.sharing) { item in
            ShareSheet(url: item.url)
                .presentationDetents([.medium, .large])
        }
    }

    private func row(_ item: LocalItem) -> some View {
        HoldButton(source: item.id) {
            let delete = MenuItem(String(localized: "删除"), .trash, danger: true) {
                folder.deleting = item
            }
            return [MenuItem(String(localized: "分享"), .share) { folder.sharing = item }, .rule, delete]
        } action: {
            if item.isFolder {
                files.show(.downloads(DownloadsFolder(url: item.url, title: item.name)))
            } else {
                folder.preview = item.url
            }
        } content: {
            FileRow(name: item.name, folder: item.isFolder, details: item.details)
        }
        .swipeActions {
            SwipeAction("删除", .trash, Palette.dangerFill) { folder.deleting = item }
        }
    }
}

/// The system's own way to hand a file on.
private struct ShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ sheet: UIActivityViewController, context: Context) {}
}

/// What a swiped row offers.
struct SwipeAction: View {
    let title: LocalizedStringKey
    let icon: Lucide
    let fill: Color
    let action: () -> Void

    init(_ title: LocalizedStringKey, _ icon: Lucide, _ fill: Color, action: @escaping () -> Void) {
        self.title = title
        self.icon = icon
        self.fill = fill
        self.action = action
    }

    var body: some View {
        // Not `.destructive`: that takes the row away before it is asked.
        Button(action: action) {
            Label {
                Text(title)
            } icon: {
                icon.image()
            }
        }
        .tint(fill)
    }
}
