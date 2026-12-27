import Observation
import ShellRSCore

/// Per-folder interaction state outlives the pane/screen that happens to show it.
@MainActor
@Observable
final class FolderState {
    enum Listing {
        case loading
        case loaded([DirectoryEntry])
        case failed(String)
    }

    /// A name being typed.
    enum Naming: Equatable {
        case newFolder
        case rename(String)
    }

    /// What went wrong, under what title.
    struct Trouble {
        let title: String
        let message: String
    }

    var listing = Listing.loading
    /// The names chosen, while 选择 is on.
    var selection: Set<String>?
    private(set) var naming: Naming?
    var name = "" {
        didSet { if name != oldValue { problem = nil } }
    }
    /// Why `name` will not do.
    private(set) var problem: String?
    var deleting: [String] = []
    var importing = false
    var trouble: Trouble?
    var dropTargeted = false

    private var entries: [DirectoryEntry] {
        if case .loaded(let entries) = listing { return entries }
        return []
    }

    // MARK: Changing

    /// Asks for a name, the one there now to type over.
    func ask(for naming: Naming) {
        name =
            switch naming {
            case .newFolder: String(localized: "新建文件夹")
            case .rename(let original): original
            }
        problem = nil
        self.naming = naming
    }

    func stopNaming() {
        naming = nil
    }

    /// Takes the name typed: one that will not do says why, and stays to be
    /// changed.
    func commit(files: FilesModel, folder: String) {
        guard let naming else { return }
        let original: String? =
            switch naming {
            case .rename(let original): original
            case .newFolder: nil
            }
        if name != original {
            problem = FileName.problem(name, among: entries.map(\.name))
            if problem != nil { return }
        }
        self.naming = nil
        if name == original { return }
        let name = name
        Task {
            do {
                if let original {
                    try await files.rename(original, to: name, in: folder)
                } else {
                    try await files.createFolder(name, in: folder)
                }
            } catch {
                trouble = Trouble(
                    title: original == nil
                        ? String(localized: "新建失败") : String(localized: "重命名失败"),
                    message: Describe.ssh(error))
            }
        }
    }

    func delete(_ names: [String], files: FilesModel, folder: String) {
        selection = nil
        Task {
            do {
                try await files.delete(names, in: folder)
            } catch {
                trouble = Trouble(
                    title: String(localized: "删除失败"), message: Describe.ssh(error))
            }
        }
    }
}

/// What is wrong with a name typed for a remote file, as the desktop says
/// it.
enum FileName {
    static func problem(_ name: String, among existing: [String]) -> String? {
        if name.isEmpty {
            return String(localized: "名称不能为空")
        }
        if name == "." || name == ".." {
            return String(localized: "名称不能是「.」或「..」")
        }
        if name.contains("/") {
            return String(localized: "名称不能包含「/」")
        }
        if existing.contains(name) {
            return String(localized: "已有名为「\(name)」的项目")
        }
        return nil
    }
}
