import ShellRSCore
import SwiftUI

/// A batch: what it copies which way, how far it got or how it ended, and
/// what can be done with it now; all of that when held. `opened` says whether
/// how each of its items ended shows under it, `nil` when it has none to show.
struct TransferRow: View {
    let entry: TransferEntry
    let files: FilesModel
    var opened: Bool?
    var open: () -> Void = {}

    var body: some View {
        HStack(spacing: 0) {
            HoldButton(source: entry.id) {
                choices
            } action: {
                open()
            } content: {
                HStack(spacing: Space.x12) {
                    LucideIcon(upload ? .upload : .download)
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verbatim: entry.job.title)
                            .type(.item)
                            .lineLimit(1)
                            .truncationMode(.middle)
                        if transferring, let progress = entry.progress {
                            ThinMeter(percent: Double(progress.fraction) * 100, fill: Palette.accent)
                            TransferReading(files: files, id: entry.id, shown: progress)
                        } else {
                            standing
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(.leading, Space.x12)
                .padding(.vertical, Space.x8)
                .frame(minHeight: 68)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    "\(upload ? String(localized: "上传") : String(localized: "下载"))，\(entry.job.title)")
                .accessibilityValue(entry.failure ?? entry.status)
            }
            controls
        }
    }

    private var upload: Bool {
        entry.job.direction == .upload
    }

    private var transferring: Bool {
        entry.state == .active && entry.progress?.phase == .transferring
    }

    /// Where a batch not under way stands, or how it ended; with items to
    /// show under it, an arrow.
    private var standing: some View {
        let failure = entry.failure
        let (icon, color) = mark
        return HStack(spacing: Space.x6) {
            if let icon {
                LucideIcon(icon, size: 14, color: color, weight: Lucide.Weight.strong)
            }
            Text(verbatim: failure ?? words)
                .type(.note, color)
                .lineLimit(failure == nil ? 1 : 3)
                .truncationMode(failure == nil ? .middle : .tail)
            if let opened {
                LucideIcon(
                    opened ? .chevronUp : .chevronDown, size: 14, color: Palette.textMuted,
                    weight: Lucide.Weight.strong)
            }
        }
    }

    private var mark: (Lucide?, Color) {
        if entry.failure != nil { return (.circleAlert, Palette.danger) }
        return switch entry.state {
        case .stopped: (.circlePause, Palette.textMuted)
        case .done where (entry.progress?.failed ?? 0) > 0: (.triangleAlert, Palette.warn)
        case .done: (.circleCheck, Palette.ok)
        case .active where entry.progress?.phase == .reconnecting: (.triangleAlert, Palette.warn)
        case .active, .pending, .removed: (nil, Palette.textMuted)
        }
    }

    private var words: String {
        switch entry.state {
        case .pending, .active:
            let target =
                upload
                ? String(localized: "上传到 \(entry.job.destination)")
                : String(localized: "下载到 \(entry.job.destination)")
            return "\(entry.status) · \(target)"
        case .stopped, .done, .removed:
            return entry.status
        }
    }

    // MARK: What can be done with it

    private var cancelLabel: String {
        entry.job.isPreview
            ? String(localized: "取消预览")
            : upload ? String(localized: "取消上传") : String(localized: "取消下载")
    }

    /// What its end has for it now: a running one stops with its progress
    /// kept, to go on later or be given up; a preview is only given up.
    @ViewBuilder
    private var controls: some View {
        let give = IconAction(.x, cancelLabel, size: Dimens.icon) { files.abandon(entry.id) }
        switch entry.state {
        case .active where entry.job.isPreview, .pending where entry.job.isPreview,
            .stopped where entry.job.isPreview:
            give
        case .active:
            IconAction(.circleStop, String(localized: "停止"), size: Dimens.icon) { files.cancel() }
        case .stopped:
            IconAction(.play, String(localized: "继续"), size: Dimens.icon) { files.resume() }
            give
        case .pending, .done, .removed:
            IconAction(.x, String(localized: "移出队列"), size: Dimens.icon) { files.remove(entry) }
        }
    }

    /// All that can be done with it as it stands.
    private var choices: [MenuItem] {
        let give = MenuItem(cancelLabel, .trash, danger: true) { files.abandon(entry.id) }
        let takeOff = MenuItem(String(localized: "移出队列"), .x) { files.remove(entry) }
        switch entry.state {
        case .active:
            let stop = MenuItem(String(localized: "停止"), .circleStop) { files.cancel() }
            return entry.job.isPreview ? [give] : [stop, give]
        case .stopped:
            return [
                MenuItem(String(localized: "继续"), .play) { files.resume() }, takeOff, .rule, give,
            ]
        case .done:
            guard case .download(_, let folder, _) = entry.job else { return [takeOff] }
            return [
                MenuItem(String(localized: "已下载的文件"), .download) {
                    let own = folder.standardizedFileURL == files.downloadsFolder.standardizedFileURL
                    files.show(
                        .downloads(DownloadsFolder(url: folder, title: own ? nil : folder.lastPathComponent)))
                },
                takeOff,
            ]
        case .pending, .removed:
            return [takeOff]
        }
    }
}

/// How much has gone and how fast, and how long it still takes: at most twice
/// a second, as what changes faster cannot be read.
private struct TransferReading: View {
    let files: FilesModel
    let id: Int
    @State var shown: TransferProgress

    var body: some View {
        HStack(spacing: Space.x8) {
            Text(verbatim: shown.amount)
                .type(.data, Palette.textMuted)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let left = shown.remainingSeconds, left > 0 {
                Text("剩余 \(Format.duration(left))")
                    .type(.note, Palette.textMuted)
            }
        }
        .lineLimit(1)
        .task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(500))
                if let now = files.queue.entries.first(where: { $0.id == id })?.progress {
                    shown = now
                }
            }
        }
    }
}

extension TransferProgress {
    /// 「1.2 / 3.4 MB · 2 MB/s」.
    fileprivate var amount: String {
        let copied = StatusFormat.outOf(Format.size(completedBytes), Format.size(totalBytes))
        return bytesPerSecond > 0 ? "\(copied) · \(Format.size(bytesPerSecond))/s" : copied
    }
}

/// How one item of a batch ended, under its row.
struct TransferItem: View {
    let detail: TransferDetail

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Space.x12) {
                Text(
                    verbatim: detail.path.isEmpty
                        ? String(localized: "整批") : RemotePath.name(detail.path)
                )
                .type(.data)
                .truncationMode(.middle)
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: outcome)
                    .type(.note, detail.outcome == .failed ? Palette.danger : Palette.textMuted)
            }
            .lineLimit(1)
            if let reason = detail.reason {
                Text(verbatim: Describe.failure(reason))
                    .type(.note, Palette.textMuted)
            }
        }
        .padding(.leading, 44)
        .padding(.trailing, Space.x12)
        .padding(.bottom, Space.x8)
        .accessibilityElement(children: .combine)
    }

    private var outcome: String {
        switch detail.outcome {
        case .done: String(localized: "完成")
        case .skipped: String(localized: "已跳过")
        case .failed: String(localized: "失败")
        }
    }
}
