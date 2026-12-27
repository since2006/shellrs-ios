import ShellRSCore
import SwiftUI
import UIKit
import UniformTypeIdentifiers

/// A remote file's details, and what can be done with it: looked at or
/// downloaded, both into 已下载的文件. A tap on a file shows this rather
/// than bringing it down, which a large one would do slowly and into the
/// device's space.
struct FileDetailsView: View {
    let files: FilesModel
    let file: FileDetails
    @State private var scrolled = false
    @Environment(\.largeText) private var large

    private var entry: DirectoryEntry { file.entry }

    var body: some View {
        VStack(spacing: 0) {
            ToolBar(title: entry.name, subtitle: summary, lead: .back(files)) {
                IconAction(.copy, String(localized: "复制路径"), size: Dimens.icon) {
                    UIPasteboard.general.string = file.path
                }
            }
            ScrollEdge(shown: scrolled)
            ScrollView {
                VStack(spacing: Space.x16) {
                    actions
                    facts
                }
                .padding(.horizontal, Space.x16)
                .padding(.top, Space.x4)
                .padding(.bottom, Space.x24)
            }
            .onLeavingTop { scrolled = $0 }
        }
    }

    // MARK: The parts

    @ViewBuilder
    private var actions: some View {
        if let running = files.running(file) {
            CardColumn { TransferRow(entry: running, files: files) }
        } else {
            let layout =
                large
                ? AnyLayout(VStackLayout(spacing: Space.x8))
                : AnyLayout(HStackLayout(spacing: Space.x12))
            layout {
                ActionButton(String(localized: "预览"), kind: .secondary, icon: .eye, wide: true) {
                    files.askToPreview(file)
                }
                ActionButton(String(localized: "下载"), kind: .secondary, icon: .download, wide: true) {
                    files.download(file)
                }
            }
            .disabled(!entry.isFile)
            if let ended = files.started(file) {
                if let failure = ended.failure {
                    Notice(failure, .bad)
                } else if ended.state == .done, !ended.job.isPreview {
                    Notice(String(localized: "已下载，在「已下载的文件」里"), .good)
                }
            }
        }
    }

    /// Its name in full, size, time, rights, owner and where it is: what the
    /// server said of them.
    private var facts: some View {
        CardColumn {
            FactRow(String(localized: "名称"), entry.name, mono: true, copies: true)
            if entry.kind == .file {
                CardLine()
                // Under 1000 the size is in bytes already.
                FactRow(
                    String(localized: "大小"),
                    entry.size < 1000
                        ? Format.size(entry.size)
                        : String(localized: "\(Format.size(entry.size))（\(entry.size.formatted()) 字节）"))
            }
            if let modified = entry.modified {
                CardLine()
                FactRow(
                    String(localized: "修改时间"),
                    Date(timeIntervalSince1970: TimeInterval(modified))
                        .formatted(date: .long, time: .standard))
            }
            if let permissions = entry.permissions {
                CardLine()
                FactRow(
                    String(localized: "权限"),
                    "\(Format.rights(permissions))  \(String(format: "%03o", permissions & 0o7777))",
                    mono: true)
            }
            if let owner = entry.owner {
                CardLine()
                FactRow(String(localized: "所有者"), owner, mono: true)
            }
            if let group = entry.group {
                CardLine()
                FactRow(String(localized: "组"), group, mono: true)
            }
            CardLine()
            FactRow(
                String(localized: "位置"), RemotePath.parent(file.path), mono: true, copies: true)
        }
    }

    /// 「PNG 图像 · 1.2 MB」: the kind the system knows its extension as,
    /// and its size; a link's own size is not the file's.
    private var summary: String {
        var parts: [String] = []
        let suffix = (entry.name as NSString).pathExtension
        if entry.kind == .symlink {
            parts.append(String(localized: "链接"))
        } else if !suffix.isEmpty, let type = UTType(filenameExtension: suffix), !type.isDynamic,
            let kind = type.localizedDescription
        {
            parts.append(kind)
        }
        if entry.kind == .file {
            parts.append(Format.size(entry.size))
        }
        return parts.joined(separator: " · ")
    }
}
