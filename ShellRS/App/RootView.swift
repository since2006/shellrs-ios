import ShellRSCore
import SwiftUI
import UIKit

/// The window: a sidebar of pages when it is a wide one, the iPhone's tabs
/// otherwise. The terminals and what is shown are the model's, so they
/// stay as the window narrows or widens.
struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Group {
                    if model.isWide {
                        WideRoot()
                    } else {
                        CompactRoot()
                    }
                }
                .allowsHitTesting(
                    !model.sideToolCoversTerminal
                        && (model.isWide || !model.terminalPresented)
                )
                .accessibilityHidden(
                    model.sideToolCoversTerminal
                        || (!model.isWide && model.terminalPresented))

                // A full-window layer, in the same scene as the workspace. Unlike a
                // modal cover, its teardown cannot race a second terminal presenter.
                if !model.isWide, model.terminalPresented,
                    let session = model.shownSession
                {
                    TerminalScreen(session: session)
                        .id(session.id)
                        .allowsHitTesting(!model.sideToolCoversTerminal)
                        .accessibilityHidden(model.sideToolCoversTerminal)
                        .zIndex(1)
                }
                if model.sideToolCoversTerminal, let tool = model.sideTool,
                    let session = model.shownSession
                {
                    SideToolPane(tool: tool, session: session, place: .over)
                        .background(.background)
                        .zIndex(2)
                }
            }
            .onChange(
                of: AppLayout(width: geometry.size.width, regular: sizeClass == .regular),
                initial: true
            ) { _, layout in
                model.updateLayout(layout)
            }
        }
        .floats()
        .modifier(OpenTerminalPrompt())
        .environment(\.wideWindow, model.isWide)
        .sheet(
            item: Binding(
                get: { model.presentedSheet },
                set: { if $0 == nil { model.dismissSheet() } })
        ) { sheet in
            AppSheetView(sheet: sheet)
                .environment(model)
        }
        .modifier(ActiveTransferPrompts())
        .modifier(HostListPrompts())
        .task { await model.purchases.start() }
        // The ads wait for StoreKit: whoever bought them away never starts the SDK.
        .onChange(of: model.purchases.adRemoval, initial: true) { _, removal in
            Task { await model.ads.purchaseChanged(removal) }
        }
        .focusedSceneValue(\.appModel, model)
        .preferredColorScheme(model.appearance.colorScheme)
        .onChange(of: scenePhase, initial: true) { _, phase in
            switch phase {
            case .active:
                model.cameForward()
            case .background:
                model.wentToBackground()
            default:
                break
            }
        }
    }
}

/// The app's tabs, with the terminal shown over them. The system's container
/// keeps each page as it was; the bar is `TabBar`, at the foot of each.
private struct CompactRoot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Group {
                StatusTab().tag(AppTab.status)
                HostListView().tag(AppTab.hosts)
                SessionsView().tag(AppTab.terminals)
                SettingsView().tag(AppTab.settings)
            }
            .toolbar(.hidden, for: .tabBar)
        }
        .asks(notice)
    }

    /// What sync waits for the user to settle, unless they are at it already
    /// or in a terminal.
    private var notice: Question? {
        let sync = model.sync
        guard let attention = sync.notice, !sync.pageShown, !model.terminalPresented,
            model.presentedSheet == nil
        else { return nil }
        return Question(
            title: String(localized: "同步"),
            text: Describe.attention(attention),
            answers: [
                Question.Answer(String(localized: "处理…"), .primary) {
                    sync.notice = nil
                    model.reviewSync()
                }
            ],
            cancelText: String(localized: "稍后"),
            cancel: { sync.notice = nil })
    }
}

/// File questions and previews also belong to the stable window, not its file pane.
private struct ActiveTransferPrompts: ViewModifier {
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        // Do not replace the content subtree when a file model opens or closes.
        content.modifier(
            WindowTransferPrompts(
                files: model.shownSession?.files,
                active: model.showsFiles && model.presentedSheet == nil
                    && model.terminalShown))
    }
}
