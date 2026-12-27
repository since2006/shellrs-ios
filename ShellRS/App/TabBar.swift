import SwiftUI

extension AppTab: CaseIterable {
    static let allCases: [AppTab] = [.status, .hosts, .terminals, .credentials, .settings]

    /// A narrow window's: the credentials are in its settings.
    static let tabs: [AppTab] = [.status, .hosts, .terminals, .settings]

    var title: String {
        switch self {
        case .status: String(localized: "状态")
        case .hosts: String(localized: "主机")
        case .terminals: String(localized: "终端")
        case .credentials: String(localized: "凭据")
        case .settings: String(localized: "设置")
        }
    }

    var icon: Lucide {
        switch self {
        case .status: .gauge
        case .hosts: .server
        case .terminals: .terminal
        case .credentials: .keyRound
        case .settings: .settings
        }
    }
}

/// What a page has to say from its tab: how many terminals are open, or that
/// something in the settings waits.
struct TabNews {
    var count = 0
    var waits = false

    /// What VoiceOver says of it, after the name.
    var said: String {
        if count > 0 { return String(localized: "\(count) 个已打开") }
        return waits ? String(localized: "需要处理") : ""
    }
}

extension AppModel {
    func news(of tab: AppTab) -> TabNews {
        TabNews(
            count: tab == .terminals ? sessions.count : 0,
            waits: tab == .settings && sync.attention != nil)
    }
}

extension View {
    /// The phone's tabs at the foot of one of its four pages: what is pushed
    /// over the page goes over them too. Not while the keyboard is up, nor in
    /// a wide window, which has a `Sidebar`.
    func tabBar() -> some View {
        modifier(WithTabBar())
    }

    /// Takes the page back to its top when its tab is tapped again.
    func onTabAgain(_ action: @escaping () -> Void) -> some View {
        modifier(OnTabAgain(action: action))
    }

    /// A button of a page's: which one it is and what its badge says, for
    /// VoiceOver.
    func tabSaid(_ tab: AppTab, here: Bool, news: TabNews) -> some View {
        accessibilityElement(children: .ignore)
            .accessibilityLabel(tab.title)
            .accessibilityValue(news.said)
            .accessibilityAddTraits(here ? [.isButton, .isSelected] : .isButton)
    }
}

private struct WithTabBar: ViewModifier {
    @Environment(\.wideWindow) private var wide
    @State private var typing = false

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) {
                if !wide, !typing {
                    TabBar()
                }
            }
            .onReceive(
                NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)
            ) { _ in typing = true }
            .onReceive(
                NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)
            ) { _ in typing = false }
    }
}

private struct OnTabAgain: ViewModifier {
    let action: () -> Void
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.onChange(of: model.tabAgain) { withAnimation(.easeOut(duration: 0.24), action) }
    }
}

/// The four pages, their names under their icons; beside them on a phone on
/// its side.
struct TabBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.verticalSizeClass) private var height

    var body: some View {
        let low = height == .compact
        let layout =
            low
            ? AnyLayout(HStackLayout(spacing: Space.x8)) : AnyLayout(VStackLayout(spacing: Space.x4))
        HStack(spacing: 0) {
            ForEach(AppTab.tabs, id: \.self) { tab in
                let here = model.tab == tab
                let news = model.news(of: tab)
                Button {
                    model.choose(tab)
                } label: {
                    layout {
                        TabGlyph(tab: tab, here: here, news: news)
                        Text(tab.title)
                            .type(.tab, here ? Palette.text : Palette.textMuted)
                            .lineLimit(1)
                            // Past the name, which stays in the middle.
                            .overlay(alignment: .trailing) {
                                if here {
                                    Cursor(height: 12).offset(x: Space.x6)
                                }
                            }
                    }
                    .frame(maxWidth: .infinity, minHeight: low ? Dimens.touch : Dimens.tabBar)
                }
                .buttonStyle(PressStyle())
                .tabSaid(tab, here: here, news: news)
                .accessibilityShowsLargeContentViewer {
                    Label {
                        Text(tab.title)
                    } icon: {
                        tab.icon.image()
                    }
                }
            }
        }
        // As large as fits four of them.
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .padding(.horizontal, Space.x8)
        .background { Palette.chrome.ignoresSafeArea() }
        .overlay(alignment: .top) {
            Palette.line.frame(height: 1).ignoresSafeArea(edges: .horizontal)
        }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }
}

/// A page's icon, thicker for the one shown, with its badge over the corner.
struct TabGlyph: View {
    let tab: AppTab
    let here: Bool
    let news: TabNews

    var body: some View {
        LucideIcon(
            tab.icon, size: Dimens.iconLg, color: here ? Palette.text : Palette.textMuted,
            weight: here ? Lucide.Weight.strong : Lucide.Weight.normal
        )
        .overlay(alignment: .topLeading) {
            if news.count > 0 {
                CountBadge(count: news.count).offset(x: 14, y: -6)
            } else if news.waits {
                Circle()
                    .fill(Palette.warnMark)
                    .frame(width: 8, height: 8)
                    .offset(x: 17, y: -3)
            }
        }
    }
}

/// How many, over an icon's corner; the button under it says it to VoiceOver.
struct CountBadge: View {
    let count: Int

    var body: some View {
        Text(verbatim: "\(count)")
            .type(.badge, Palette.onAccent)
            .lineLimit(1)
            .fixedSize()
            .padding(.horizontal, 5)
            .frame(minWidth: 18)
            .background(Palette.accent, in: Capsule())
            .accessibilityHidden(true)
    }
}
