import ShellRSCore
import SwiftUI
import UniformTypeIdentifiers

/// A file or a folder, on the server or here: its `details` under its name.
/// While several are chosen it says whether it is `picked`.
struct FileRow: View {
    let name: String
    let folder: Bool
    let details: String
    var picked: Bool?

    var body: some View {
        HStack(spacing: Space.x12) {
            if folder {
                FolderIcon()
            } else {
                LucideIcon(
                    .file(named: name), size: 24, color: Palette.textMuted,
                    weight: Lucide.Weight.thin)
            }
            VStack(alignment: .leading, spacing: Space.x2) {
                Text(verbatim: name)
                    .type(.item)
                    .truncationMode(.middle)
                if !details.isEmpty {
                    Text(verbatim: details)
                        .type(.data, Palette.textMuted)
                }
            }
            .lineLimit(1)
            .frame(maxWidth: .infinity, alignment: .leading)
            if let picked {
                CheckMark(on: picked)
            } else if folder {
                LucideIcon(
                    .chevronRight, size: 18, color: Palette.textMuted, weight: Lucide.Weight.strong)
            }
        }
        .padding(.horizontal, Space.x12)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.row)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(picked == true ? .isSelected : [])
    }
}

extension Lucide {
    /// The icon for a file, by the kind its name says it is.
    static func file(named name: String) -> Lucide {
        guard let type = UTType(filenameExtension: (name as NSString).pathExtension) else {
            return .file
        }
        if type.conforms(to: .image) { return .fileImage }
        if type.conforms(to: .audio) { return .fileMusic }
        if type.conforms(to: .audiovisualContent) { return .filePlay }
        if type.conforms(to: .archive) { return .fileArchive }
        if type.conforms(to: .text) || type.conforms(to: .pdf) { return .fileText }
        return .file
    }
}

extension DirectoryEntry {
    /// A folder, or a link to one: going in lists what it points at.
    var isFolder: Bool {
        kind == .directory || (kind == .symlink && targetKind == .directory)
    }

    /// A file, or a link to one: what can be looked at.
    var isFile: Bool {
        kind == .file || (kind == .symlink && targetKind == .file)
    }

    /// 「链接 · 289 字节 · 2026/12/1 15:50」.
    var details: String {
        var parts: [String] = []
        if kind == .symlink {
            parts.append(String(localized: "链接"))
        }
        if isFile {
            parts.append(Format.size(size))
        }
        if let modified {
            parts.append(Format.date(Date(timeIntervalSince1970: TimeInterval(modified))))
        }
        return parts.joined(separator: " · ")
    }
}

extension LocalItem {
    var details: String {
        var parts: [String] = []
        if !isFolder, let size {
            parts.append(Format.size(UInt64(max(size, 0))))
        }
        if let modified {
            parts.append(Format.date(modified))
        }
        return parts.joined(separator: " · ")
    }
}

/// A list of files, and its rows: its own, on the tools' ground.
extension View {
    func fileRows() -> some View {
        listRowInsets(EdgeInsets(top: 0, leading: Space.x8, bottom: 0, trailing: Space.x8))
            .listRowSeparator(.hidden)
            .listRowBackground(Palette.chrome)
    }

    func fileList() -> some View {
        listStyle(.plain)
            .scrollContentBackground(.hidden)
            .environment(\.defaultMinListRowHeight, 1)
    }
}
