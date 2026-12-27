import SwiftUI

/// The terminal host's files over SFTP, in the panel over a narrow window's
/// terminal or beside a wide one's: its folders from `/` down, the user's
/// home open first, and pages over them.
struct FilesView: View {
    let files: FilesModel

    var body: some View {
        @Bindable var files = files
        NavigationStack(path: $files.steps) {
            page { FolderView(folder: "/", files: files) }
                .swipesBack()
                .navigationDestination(for: FilesModel.Step.self) { step in
                    page {
                        switch step {
                        case .folder(let folder): FolderView(folder: folder, files: files)
                        case .page(.transfers): TransfersView(files: files)
                        case .page(.details(let file)): FileDetailsView(files: files, file: file)
                        case .page(.downloads(let folder)): DownloadsView(folder: folder, files: files)
                        }
                    }
                }
        }
        .onAppear { files.open() }
    }

    /// Each on the tools' ground, over the one it slides across.
    private func page(@ViewBuilder _ content: () -> some View) -> some View {
        content()
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Palette.chrome)
            .toolbar(.hidden, for: .navigationBar)
    }
}
