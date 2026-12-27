import QuickLook
import ShellRSCore
import SwiftUI
import UniformTypeIdentifiers

/// What the files ask of the user, over the whole window and not only the
/// tools: always installed on it, so that opening SFTP never replaces the
/// root view (and consequently never resets a navigation stack or a sheet).
struct FilesPrompts: ViewModifier {
    /// The files in sight, if any.
    let files: FilesModel?
    /// As the tools they are asked from.
    let dark: Bool

    func body(content: Content) -> some View {
        content
            .overlay {
                ZStack {
                    if let files, files.asked == nil {
                        let state = files.folderState(for: files.path.last ?? "/")
                        if let naming = state.naming {
                            NameDialog(naming: naming, state: state) {
                                state.commit(files: files, folder: files.path.last ?? "/")
                            }
                            .transition(.opacity)
                            .transformEnvironment(\.colorScheme) { if dark { $0 = .dark } }
                        }
                    }
                }
            }
            .asks(files?.asked, dark: dark)
            .background {
                if let files {
                    Color.clear
                        .frame(width: 0, height: 0)
                        .modifier(Pickers(files: files, folder: files.path.last ?? "/"))
                }
            }
    }
}

/// The system's own: the files to upload, and what is in one brought down.
private struct Pickers: ViewModifier {
    let files: FilesModel
    let folder: String

    func body(content: Content) -> some View {
        @Bindable var files = files
        @Bindable var state = files.folderState(for: folder)
        content
            .quickLookPreview($files.preview)
            .fileImporter(
                isPresented: $state.importing, allowedContentTypes: [.item],
                allowsMultipleSelection: true
            ) { result in
                switch result {
                case .success(let urls):
                    Task {
                        await files.upload(urls, to: folder)
                    }
                case .failure(let error):
                    state.trouble = FolderState.Trouble(
                        title: String(localized: "无法上传"), message: error.localizedDescription)
                }
            }
    }
}

/// A new folder's name, or a new name for one already there, typed: the name
/// there is chosen to type over. One that will not do says why, and stays to
/// be changed.
private struct NameDialog: View {
    let naming: FolderState.Naming
    @Bindable var state: FolderState
    let commit: () -> Void
    @FocusState private var focused: Int?

    var body: some View {
        QuestionDialog(
            question: Question(
                title: title, answers: [Question.Answer(confirm, .primary, action: commit)],
                cancel: state.stopNaming)
        ) {
            FormField(
                label: String(localized: "名称"), text: $state.name, kind: .plain,
                error: state.problem, done: commit, place: .init(focus: $focused, index: 0))
        }
        .task {
            // Once it is there, and what had the keyboard has let it go.
            focused = 0
            try? await Task.sleep(for: .milliseconds(100))
            UIApplication.shared.sendAction(
                #selector(UIResponder.selectAll(_:)), to: nil, from: nil, for: nil)
        }
    }

    private var title: String {
        switch naming {
        case .newFolder: String(localized: "新建文件夹")
        case .rename(let original): String(localized: "重命名「\(original)」")
        }
    }

    private var confirm: String {
        naming == .newFolder ? String(localized: "创建") : String(localized: "重命名")
    }
}

// MARK: The questions

extension FilesModel {
    /// What it asks now, or has to say: the transfer's first, as it waits.
    fileprivate var asked: Question? {
        if let question { return asked(by: question) }
        if let notice {
            return .problem(String(localized: "传输出错"), notice) { self.notice = nil }
        }
        let folder = path.last ?? "/"
        let state = folderState(for: folder)
        if let trouble = state.trouble {
            return .problem(trouble.title, trouble.message) { state.trouble = nil }
        }
        if !state.deleting.isEmpty { return deleting(state, in: folder) }
        return switch pages.last {
        case .details(let file) where file.confirming: previewing(file)
        case .downloads(let folder): asked(in: folder)
        case .details, .transfers, nil: nil
        }
    }

    private func deleting(_ state: FolderState, in folder: String) -> Question {
        let names = state.deleting
        let cancel = { state.deleting = [] }
        return Question(
            title: names.count == 1
                ? String(localized: "删除「\(names[0])」？")
                : String(localized: "删除 \(names.count) 个项目？"),
            text: String(localized: "远程文件无法恢复，目录会连同其中全部内容一起删除。"),
            answers: [
                Question.Answer(String(localized: "删除"), .danger) {
                    cancel()
                    state.delete(names, files: self, folder: folder)
                }
            ],
            cancel: cancel)
    }

    private func previewing(_ file: FileDetails) -> Question {
        Question(
            title: String(localized: "文件较大，仍要预览吗？"),
            text: String(localized: "预览要先下载整个文件（\(Format.size(file.entry.size))）。"),
            answers: [Question.Answer(String(localized: "预览"), .primary) { self.preview(file) }],
            cancel: { file.confirming = false })
    }

    private func asked(in folder: DownloadsFolder) -> Question? {
        if let failure = folder.failure {
            return .problem(String(localized: "删除失败"), failure) { folder.failure = nil }
        }
        guard let item = folder.deleting else { return nil }
        let cancel = { folder.deleting = nil }
        return Question(
            title: String(localized: "删除“\(item.name)”？"),
            text: item.isFolder
                ? String(localized: "文件夹会连同其中全部内容一起删除，无法恢复。") : String(localized: "删除后无法恢复。"),
            answers: [
                Question.Answer(String(localized: "删除"), .danger) {
                    cancel()
                    folder.delete(item)
                }
            ],
            cancel: cancel)
    }

    /// What the transfer under way asks. 取消 stops the batch with its
    /// progress kept.
    private func asked(by question: TransferQuestion) -> Question {
        let upload = queue.head?.job.direction != .download
        // Whether more of the batch may ask the same, to answer for them too.
        let several = (queue.head?.progress?.total ?? 0) > 1
        let restart = upload ? String(localized: "重新上传") : String(localized: "重新下载")
        let title: String
        var choices: [(text: String, choice: TransferChoice, all: Bool)]
        switch question.kind {
        case .conflict:
            title = String(localized: "同名文件已存在")
            choices = [
                (String(localized: "覆盖"), .overwrite, false),
                (String(localized: "全部覆盖"), .overwrite, true),
                (String(localized: "跳过"), .skip, false),
                (String(localized: "全部跳过"), .skip, true),
            ]
        case .resume:
            title = upload ? String(localized: "发现未完成的上传") : String(localized: "发现未完成的下载")
            choices = [
                (upload ? String(localized: "继续上传") : String(localized: "继续下载"), .resume, false),
                (String(localized: "全部继续"), .resume, true),
                (restart, .restart, false),
                (String(localized: "跳过"), .skip, false),
            ]
        case .invalidResume:
            title = String(localized: "无法继续此文件")
            choices = [(restart, .restart, false), (String(localized: "跳过"), .skip, false)]
        case .error:
            title = upload ? String(localized: "无法上传此项目") : String(localized: "无法下载此项目")
            choices = [
                (String(localized: "重试"), .retry, false), (String(localized: "跳过"), .skip, false),
            ]
        }
        if !several { choices.removeAll(where: \.all) }
        // Not where the app keeps them, but where the user finds them.
        let own = downloadsFolder.path(percentEncoded: false)
        let path =
            question.path.hasPrefix(own)
            ? String(localized: "已下载的文件") + "/"
                + question.path.dropFirst(own.count).drop { $0 == "/" }
            : question.path
        return Question(
            title: title,
            text: "\(path)\n\n\(Describe.firstLink(question.message))",
            answers: choices.enumerated().map { index, each in
                Question.Answer(each.text, index == 0 ? .primary : .secondary) {
                    self.answer(each.choice, toAll: each.all)
                }
            },
            stacked: true,
            cancelText: upload ? String(localized: "取消上传") : String(localized: "取消下载"),
            cancel: { self.answer(.cancel) })
    }
}
