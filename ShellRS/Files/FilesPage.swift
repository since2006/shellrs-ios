import Foundation
import Observation
import ShellRSCore

/// A page over the folders.
enum FilesPage: Hashable {
    /// The transfer queue.
    case transfers
    /// A file on the server.
    case details(FileDetails)
    /// What came down.
    case downloads(DownloadsFolder)
}

/// A file on the server, as its folder listed it, and what its page has begun.
@MainActor
@Observable
final class FileDetails {
    let path: String
    let entry: DirectoryEntry
    /// The batch started here: the file brought down to look at, or into
    /// 已下载的文件.
    var job: Int?
    /// A large file's preview waits for the user to say yes.
    var confirming = false

    init(path: String, entry: DirectoryEntry) {
        self.path = path
        self.entry = entry
    }
}

extension FileDetails: Hashable {
    nonisolated static func == (a: FileDetails, b: FileDetails) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// A folder in 已下载的文件, and what is being done in it.
@MainActor
@Observable
final class DownloadsFolder {
    let url: URL
    /// The folder's name, but for the host's own.
    let title: String?
    /// What it holds, once read.
    private(set) var items: [LocalItem]?
    var preview: URL?
    var sharing: LocalItem?
    var deleting: LocalItem?
    var failure: String?

    init(url: URL, title: String? = nil) {
        self.url = url
        self.title = title
    }

    var asks: Bool {
        preview != nil || sharing != nil || deleting != nil || failure != nil
    }

    func load() {
        items = LocalItem.list(url)
    }

    func delete(_ item: LocalItem) {
        do {
            try FileManager.default.removeItem(at: item.url)
        } catch {
            failure = error.localizedDescription
        }
        load()
    }
}

extension DownloadsFolder: Hashable {
    nonisolated static func == (a: DownloadsFolder, b: DownloadsFolder) -> Bool { a === b }
    nonisolated func hash(into hasher: inout Hasher) { hasher.combine(ObjectIdentifier(self)) }
}

/// A file or folder on this device.
struct LocalItem: Identifiable {
    let url: URL
    let isFolder: Bool
    let size: Int?
    let modified: Date?

    var id: URL { url }
    var name: String { url.lastPathComponent }

    /// What `folder` holds, folders first, without the hidden ones or the
    /// partial files of downloads under way.
    static func list(_ folder: URL) -> [LocalItem] {
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        let urls =
            (try? FileManager.default.contentsOfDirectory(
                at: folder, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles])) ?? []
        return
            urls
            .filter { $0.pathExtension != "filepart" }
            .map { url in
                let values = try? url.resourceValues(forKeys: Set(keys))
                return LocalItem(
                    url: url, isFolder: values?.isDirectory ?? false, size: values?.fileSize,
                    modified: values?.contentModificationDate)
            }
            .sorted { a, b in
                if a.isFolder != b.isFolder {
                    return a.isFolder
                }
                return a.name.localizedStandardCompare(b.name) == .orderedAscending
            }
    }
}
