import Observation
import ShellRSCore
import SwiftUI

/// These sheets are presented above the layout branches. Their identity and local
/// form state survive a change of shell, including passwords that stay in memory.
enum AppSheet: Identifiable {
    case host(HostEditor.Subject)
    case group(GroupEditor.Subject)
    case credential(CredentialEditor.Subject)
    case sync(SyncView.Sheet)
    case aiProvider(ProviderEditor.Subject)
    case snippet(SnippetEditor.Subject)
    case snippetCategory(SnippetCategoryEditor.Subject)

    var id: String {
        switch self {
        case .host(let subject): "host:\(subject.id)"
        case .group(let subject): "group:\(subject.id)"
        case .credential(let subject): "credential:\(subject.id)"
        case .sync(let sheet): "sync:\(sheet.id)"
        case .aiProvider(let subject): "aiProvider:\(subject.id)"
        case .snippet(let subject): "snippet:\(subject.id)"
        case .snippetCategory(let subject): "snippetCategory:\(subject.id)"
        }
    }
}

struct AppSheetView: View {
    let sheet: AppSheet
    @Environment(AppModel.self) private var model

    var body: some View {
        switch sheet {
        case .host(let subject): HostEditor(subject: subject)
        case .group(let subject): GroupEditor(subject: subject)
        case .credential(let subject): CredentialEditor(subject: subject)
        case .sync(let sheet):
            SyncSheetView(sync: model.sync, sheet: sheet) { model.sheet = nil }
        case .aiProvider(let subject): ProviderEditor(subject: subject)
        case .snippet(let subject): SnippetEditor(subject: subject)
        case .snippetCategory(let subject): SnippetCategoryEditor(subject: subject)
        }
    }
}

@Observable
final class HostListState {
    var query = ""
    /// The groups folded in the search's results, for this search only.
    var foldedInSearch: Set<UInt64> = []
    /// Rows are dragged where they go, and do nothing else.
    var sorting = false
    /// The host a wide window shows, once one is chosen.
    var chosen: UInt64?
    var deleting: HostDeletion?
    var failure: String?
}

@Observable
final class CredentialListState {
    var query = ""
    var deleting: Credential?
    var failure: String?
}
