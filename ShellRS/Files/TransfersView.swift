import ShellRSCore
import SwiftUI

/// The transfer queue: each batch as it stands, and what to do with it.
struct TransfersView: View {
    let files: FilesModel
    /// The batches how each of whose items ended shows.
    @State private var opened: Set<Int> = []
    @State private var scrolled = false

    var body: some View {
        VStack(spacing: 0) {
            ToolBar(title: String(localized: "传输队列"), lead: .back(files)) {
                IconAction(.listX, String(localized: "清除已完成"), size: Dimens.icon) {
                    files.clearFinished()
                }
                .disabled(!files.queue.hasFinished)
            }
            if files.queue.entries.isEmpty {
                EmptyPage(icon: .arrowUpDown, title: String(localized: "没有传输")) {}
            } else {
                ScrollEdge(shown: scrolled)
                List {
                    SwiftUI.Group {
                        ForEach(files.queue.entries) { entry in
                            let open = opened.contains(entry.id)
                            TransferRow(
                                entry: entry, files: files, opened: entry.items.isEmpty ? nil : open
                            ) {
                                opened.formSymmetricDifference([entry.id])
                            }
                            if open {
                                ForEach(Array(entry.items.enumerated()), id: \.offset) { _, item in
                                    TransferItem(detail: item)
                                }
                            }
                        }
                        Color.clear.frame(height: Space.x16)
                    }
                    .fileRows()
                }
                .fileList()
                .onLeavingTop { scrolled = $0 }
            }
        }
    }
}

extension IconAction {
    /// The way back from a page over the folders.
    @MainActor
    static func back(_ files: FilesModel) -> IconAction {
        IconAction(.arrowLeft, String(localized: "返回")) { files.back() }
    }
}
