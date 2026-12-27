import ShellRSCore
import SwiftUI
import UIKit

/// A remote folder: tap a folder to go in, a file for its details; swipe or
/// hold for the rest, or select several to download or delete. The batch
/// under way stays at the foot, whatever folder shows.
struct FolderView: View {
    let folder: String
    let files: FilesModel
    @AppStorage("files.showHidden") private var showHidden = false
    @State private var scrolled = false

    private var state: FolderState { files.folderState(for: folder) }

    var body: some View {
        VStack(spacing: 0) {
            bar
            ScrollEdge(shown: scrolled)
            List {
                SwiftUI.Group {
                    // A folder not reachable now shows why, not what it had.
                    ForEach(connected || files.state == .reconnecting ? shown : [], id: \.name) {
                        row($0)
                    }
                    Color.clear.frame(height: Space.x16)
                }
                .toolRows()
            }
            .toolList()
            .onLeavingTop { scrolled = $0 }
            .refreshable { await load() }
            .overlay { overlay }
            .modifier(DropsFiles(files: files, folder: folder, state: state))
            foot
        }
        .task(id: Reading(revision: files.revision(of: folder), connected: connected)) {
            await load()
        }
        .onChange(of: connected) { _, connected in
            // Nothing can be done with what is selected until it is back.
            if !connected { state.selection = nil }
        }
    }

    // MARK: The list

    private var connected: Bool {
        files.state == .connected
    }

    private var entries: [DirectoryEntry] {
        guard case .loaded(let entries) = state.listing else {
            return []
        }
        return entries.filter { $0.name != "." && $0.name != ".." }
    }

    /// Folders first, then files, by name as Finder sorts them.
    private var shown: [DirectoryEntry] {
        entries
            .filter { showHidden || !$0.name.hasPrefix(".") }
            .sorted { a, b in
                if a.isFolder != b.isFolder {
                    return a.isFolder
                }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
    }

    @ViewBuilder
    private func row(_ entry: DirectoryEntry) -> some View {
        if let selection = state.selection {
            let picked = selection.contains(entry.name)
            Button {
                state.selection = selection.symmetricDifference([entry.name])
            } label: {
                FileRow(
                    name: entry.name, folder: entry.isFolder, details: entry.details, picked: picked)
            }
            .buttonStyle(PressStyle())
        } else {
            let path = RemotePath.join(folder, entry.name)
            HoldButton(source: path) {
                choices(entry, path)
            } action: {
                if entry.isFolder {
                    files.path = RemotePath.ancestors(of: path)
                } else {
                    // Not brought down on a tap: a large one would come down
                    // by mistake.
                    files.show(.details(FileDetails(path: path, entry: entry)))
                }
            } content: {
                FileRow(name: entry.name, folder: entry.isFolder, details: entry.details)
            }
            .swipeActions {
                SwipeAction("删除", .trash, Palette.dangerFill) { state.deleting = [entry.name] }
            }
            .swipeActions(edge: .leading) {
                SwipeAction("下载", .download, Palette.control) { files.download([path]) }
            }
        }
    }

    private func choices(_ entry: DirectoryEntry, _ path: String) -> [MenuItem] {
        var items: [MenuItem] = []
        if entry.isFile {
            items.append(
                MenuItem(String(localized: "预览"), .eye) {
                    let file = FileDetails(path: path, entry: entry)
                    files.show(.details(file))
                    files.askToPreview(file)
                })
        }
        return items + [
            MenuItem(String(localized: "下载"), .download) { files.download([path]) },
            MenuItem(String(localized: "重命名…"), .pencil) { state.ask(for: .rename(entry.name)) },
            MenuItem(String(localized: "复制路径"), .copy) { UIPasteboard.general.string = path },
            .rule,
            MenuItem(String(localized: "删除"), .trash, danger: true) { state.deleting = [entry.name] },
        ]
    }

    /// What it shows instead of its list: the session not up, the folder not
    /// read, or nothing in it to show.
    @ViewBuilder
    private var overlay: some View {
        switch files.state {
        case .connecting:
            WaitingPage(text: String(localized: "正在连接 SFTP…"))
        case .disconnected(let reason):
            EmptyPage(icon: .unplug, title: String(localized: "SFTP 已断开"), text: reason) {
                ActionButton(String(localized: "重新连接")) { files.open() }
            }
        case .connected, .reconnecting:
            switch state.listing {
            case .loading:
                WaitingPage(text: String(localized: "正在读取目录…"))
            case .failed(let reason):
                EmptyPage(icon: .folderX, title: String(localized: "无法读取目录"), text: reason) {
                    ActionButton(String(localized: "重试"), kind: .secondary) {
                        Task { await load() }
                    }
                }
            case .loaded where entries.isEmpty:
                EmptyWords(icon: .folder, title: String(localized: "空目录")) {}
                    .allowsHitTesting(false)
            case .loaded where shown.isEmpty:
                EmptyWords(icon: .eyeOff, title: String(localized: "只有隐藏文件")) {}
                    .allowsHitTesting(false)
            case .loaded:
                EmptyView()
            }
        }
    }

    /// When the folder is read again.
    private struct Reading: Equatable {
        let revision: Int
        let connected: Bool
    }

    private func load() async {
        guard connected else {
            return
        }
        do {
            let entries = try await files.list(folder)
            guard !Task.isCancelled else { return }
            state.listing = .loaded(entries)
        } catch {
            guard !Task.isCancelled else { return }
            state.listing = .failed(Describe.ssh(error))
        }
        // What went from the folder is no longer selected.
        state.selection?.formIntersection(self.entries.map(\.name))
    }

    // MARK: The bars

    @ViewBuilder
    private var bar: some View {
        if let selection = state.selection {
            ToolBar(title: String(localized: "已选择 \(selection.count) 项")) {
                ActionButton(String(localized: "完成"), kind: .plain) { state.selection = nil }
            }
        } else {
            let root = folder == "/"
            ToolBar(
                title: root ? "/" : RemotePath.name(folder), subtitle: root ? nil : folder, mono: true,
                lead: root ? nil : IconAction(.arrowLeft, String(localized: "上一级")) { files.back() },
                menu: .init(label: String(localized: "位置"), items: places)
            ) {
                queueAction
                IconMenu(
                    icon: .ellipsis, label: String(localized: "更多"), size: Dimens.icon, items: more)
            }
        }
    }

    /// What the folder's name opens: its path to copy, home, and the folders
    /// above it.
    private func places() -> [MenuItem] {
        var items = [
            MenuItem(String(localized: "复制路径"), .copy) { UIPasteboard.general.string = folder },
            MenuItem(String(localized: "主目录"), .house) {
                files.path = RemotePath.ancestors(of: files.home)
            },
        ]
        guard folder != "/" else { return items }
        items.append(.rule)
        for parent in (["/"] + RemotePath.ancestors(of: folder).dropLast()).reversed() {
            let name = parent == "/" ? "/" : RemotePath.name(parent)
            items.append(
                MenuItem(name) {
                    files.path = RemotePath.ancestors(of: parent)
                } row: {
                    HStack(spacing: Space.x12) {
                        FolderIcon(size: Dimens.icon)
                        Text(verbatim: name)
                            .type(.body)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                })
        }
        return items
    }

    /// 传输队列, with how many batches have not ended over its corner.
    private var queueAction: some View {
        let count = files.queue.unfinishedCount
        let title = String(localized: "传输队列")
        return IconAction(
            .arrowUpDown, count == 0 ? title : "\(title) · \(String(localized: "\(count) 批没传完"))",
            size: Dimens.icon
        ) {
            files.show(.transfers)
        }
        .overlay(alignment: .topTrailing) {
            if count > 0 {
                CountBadge(count: count)
                    .offset(y: 2)
                    .allowsHitTesting(false)
            }
        }
    }

    /// Select, a new folder, upload, the queue and what came down, and hidden
    /// files.
    private var more: [MenuItem] {
        var select = MenuItem(String(localized: "选择"), .listChecks) { state.selection = [] }
        select.enabled = connected && !shown.isEmpty
        var create = MenuItem(String(localized: "新建文件夹…"), .folderPlus) { state.ask(for: .newFolder) }
        create.enabled = connected
        var upload = MenuItem(String(localized: "上传文件…"), .upload) { state.importing = true }
        upload.enabled = connected
        return [
            select, create, upload,
            .rule,
            MenuItem(String(localized: "传输队列"), .arrowUpDown) { files.show(.transfers) },
            MenuItem(String(localized: "已下载的文件"), .download) {
                files.show(.downloads(DownloadsFolder(url: files.downloadsFolder)))
            },
            .rule,
            MenuItem(String(localized: "显示隐藏文件")) {
                showHidden.toggle()
            } row: {
                HStack(spacing: Space.x12) {
                    LucideIcon(.eye, color: Palette.text)
                    Text("显示隐藏文件")
                        .type(.body)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    if showHidden {
                        LucideIcon(
                            .check, size: 18, color: Palette.accent, weight: Lucide.Weight.strong)
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(showHidden ? .isSelected : [])
            },
        ]
    }

    /// What stays under the list: what to do with all that is selected, or
    /// the batch under way.
    @ViewBuilder
    private var foot: some View {
        if let selection = state.selection {
            ScrollEdge(shown: true)
            HStack(spacing: 0) {
                BarAction(title: String(localized: "下载"), icon: .download) {
                    files.download(selection.map { RemotePath.join(folder, $0) })
                    state.selection = nil
                }
                BarAction(title: String(localized: "删除"), icon: .trash, color: Palette.danger) {
                    state.deleting = Array(selection)
                }
            }
            .disabled(selection.isEmpty)
            .padding(.horizontal, Space.x8)
            .padding(.vertical, Space.x4)
        } else if let head = files.queue.head, head.state == .active {
            ScrollEdge(shown: true)
            TransferRow(entry: head, files: files) { files.show(.transfers) }
                .padding(.horizontal, Space.x8)
        }
    }
}

/// What to do with all that is selected.
private struct BarAction: View {
    let title: String
    let icon: Lucide
    var color = Palette.text
    let action: () -> Void
    @Environment(\.isEnabled) private var enabled

    var body: some View {
        Button(action: action) {
            HStack(spacing: Space.x8) {
                LucideIcon(icon, color: color)
                Text(verbatim: title)
                    .type(.button, color)
                    .lineLimit(1)
            }
            .padding(.horizontal, Space.x12)
            .frame(maxWidth: .infinity, minHeight: Dimens.rowSetting)
        }
        .buttonStyle(PressStyle())
        .opacity(enabled ? 1 : Opacity.disabled)
    }
}

/// Files dragged in from another app go up into the folder.
private struct DropsFiles: ViewModifier {
    let files: FilesModel
    let folder: String
    let state: FolderState

    func body(content: Content) -> some View {
        let connected = files.state == .connected
        content
            .dropDestination(for: DroppedFile.self) { dropped, _ in
                guard connected, !dropped.isEmpty else {
                    return false
                }
                files.upload(dropped: dropped.map(\.url), to: folder)
                return true
            } isTargeted: { targeted in
                state.dropTargeted = targeted && connected
            }
            .overlay {
                if state.dropTargeted {
                    let shape = RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                    shape
                        .fill(Palette.accent.opacity(0.08))
                        .strokeBorder(Palette.accent, lineWidth: 2)
                        .padding(Space.x4)
                        .allowsHitTesting(false)
                }
            }
    }
}

/// A file or folder dragged in from another app, kept as it lands: the
/// app it came from takes it back once the drop is over.
struct DroppedFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .item) { received in
            DroppedFile(url: try LocalFolders.keep(received.file))
        }
    }
}
