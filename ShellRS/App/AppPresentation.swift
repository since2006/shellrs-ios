import Observation
import ShellRSCore
import SwiftUI

extension EnvironmentValues {
    /// Whether the window is a pad's, with the side bar; the root view says.
    @Entry var wideWindow = false
}

/// What 主机 keeps while other pages show, or the window changes.
@MainActor
@Observable
final class HostListState {
    var query = ""
    /// The groups folded in the search's results, for this search only.
    var foldedInSearch: Set<UInt64> = []
    /// Rows are dragged where they go, and do nothing else.
    var sorting = false
    /// The host a wide window shows, once one is chosen.
    var chosen: UInt64?
    /// The form open: a host's or a group's.
    let forms = FormSlot()
    var deleting: HostDeletion?
    var failure: String?
}

/// What 凭据 keeps so.
@MainActor
@Observable
final class CredentialListState {
    var query = ""
    /// The credential a wide window shows, once one is chosen.
    var chosen: UInt64?
    let forms = FormSlot()
    var deleting: Credential?
    var failure: String?
}
