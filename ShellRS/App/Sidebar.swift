import ShellRSCore
import SwiftUI

/// The sidebar of a wide window: its pages, as an admin console's menu, and
/// what sync waits for below them; or their icons alone, to leave a terminal
/// the room.
struct Sidebar: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.sidebar == .full {
                full
            } else {
                rail
            }
        }
        .frame(width: model.sidebar.width)
        .background { Palette.chrome.ignoresSafeArea() }
        .accessibilityElement(children: .contain)
        .accessibilityAddTraits(.isTabBar)
    }

    private var full: some View {
        VStack(spacing: Space.x4) {
            HStack(spacing: Space.x12) {
                Logo(size: 28)
                Text(verbatim: "ShellRS")
                    .type(.panelTitle)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                IconAction(.panelLeftClose, String(localized: "收成图标栏"), size: Dimens.icon) {
                    model.expandSidebar(false)
                }
            }
            .padding(.leading, Space.x8)
            .frame(minHeight: Dimens.header)
            .clearOfWindowControls(.leading)
            ScrollView {
                VStack(spacing: Space.x4) {
                    ForEach(AppTab.allCases, id: \.self) { page($0) }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            // Where a narrow window would ask: a wide one usually has a
            // terminal open, typed into.
            if let attention = model.sync.attention {
                SyncBanner(attention: attention)
            }
        }
        .padding(.horizontal, Space.x12)
        .padding(.bottom, Space.x16)
    }

    private func page(_ tab: AppTab) -> some View {
        let here = model.tab == tab
        let news = model.news(of: tab)
        let color = here ? Palette.text : Palette.textSoft
        return Button {
            model.choose(tab)
        } label: {
            HStack(spacing: Space.x12) {
                LucideIcon(
                    tab.icon, color: color,
                    weight: here ? Lucide.Weight.strong : Lucide.Weight.normal)
                HStack(spacing: Space.x6) {
                    Text(tab.title)
                        .type(here ? .button : .body, color)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if here {
                        Cursor()
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                if news.count > 0 {
                    Text(verbatim: "\(news.count)")
                        .type(.data, Palette.textMuted)
                } else if news.waits {
                    LucideIcon(
                        .circleAlert, size: Dimens.iconSm, color: Palette.warn,
                        weight: Lucide.Weight.strong)
                }
            }
            .padding(.horizontal, Space.x12)
            .frame(minHeight: Dimens.rowCompact)
        }
        .buttonStyle(PressStyle(resting: here ? Palette.selected : .clear))
        .tabSaid(tab, here: here, news: news)
    }

    /// The logo opens the sidebar in full.
    private var rail: some View {
        ScrollView {
            VStack(spacing: Space.x6) {
                Button {
                    model.expandSidebar(true)
                } label: {
                    Logo(size: 30).frame(width: 48, height: Dimens.header)
                }
                .buttonStyle(PressStyle())
                .accessibilityLabel("展开侧栏")
                .help("展开侧栏")
                ForEach(AppTab.allCases, id: \.self) { tab in
                    let here = model.tab == tab
                    let news = model.news(of: tab)
                    Button {
                        model.choose(tab)
                    } label: {
                        TabGlyph(tab: tab, here: here, news: news)
                            .frame(width: 48, height: 48)
                            .overlay(alignment: .trailing) {
                                if here {
                                    Cursor(height: 14).padding(.trailing, Space.x6)
                                }
                            }
                    }
                    .buttonStyle(PressStyle(resting: here ? Palette.selected : .clear))
                    .tabSaid(tab, here: here, news: news)
                    .help(tab.title)
                }
            }
            .padding(.bottom, Space.x16)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .clearOfWindowControls(.top)
    }
}

/// The app's icon, `size` square.
private struct Logo: View {
    let size: CGFloat

    var body: some View {
        Image(.logo)
            .resizable()
            .frame(width: size, height: size)
            .clipShape(RoundedRectangle(cornerRadius: size / 4, style: .continuous))
            .accessibilityHidden(true)
    }
}

extension View {
    /// Moved out of the way of the window's own buttons, where iPadOS puts
    /// them over its corner.
    @ViewBuilder
    func clearOfWindowControls(_ edges: Edge.Set) -> some View {
        if #available(iOS 26, *) {
            containerCornerOffset(edges, sizeToFit: true)
        } else {
            self
        }
    }
}

/// What sync waits for the user to settle, where a narrow window would
/// ask over its page.
private struct SyncBanner: View {
    let attention: Attention
    @Environment(AppModel.self) private var model

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        VStack(alignment: .leading, spacing: Space.x12) {
            HStack(alignment: .top, spacing: Space.x8) {
                LucideIcon(
                    .triangleAlert, size: 18, color: Palette.warn, weight: Lucide.Weight.strong)
                Text(Describe.attention(attention))
                    .type(.note)
            }
            ActionButton(String(localized: "处理…"), kind: .secondary, wide: true) {
                model.reviewSync()
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Space.x12)
        .background(Palette.bg, in: shape)
        .overlay { shape.strokeBorder(Palette.line) }
    }
}
