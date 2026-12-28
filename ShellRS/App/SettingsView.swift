import ShellRSCore
import SwiftUI

/// The pages of the settings; a `wide` window's own are on the settings
/// themselves in a narrow one.
enum SettingsRoute: CaseIterable {
    case appearance
    case terminal
    case sideTools
    /// A narrow window's: a wide one has them in its sidebar.
    case credentials
    case sync
    case assistant
    /// Buying the ads away, in a build that has them.
    case ads
    case about

    var wide: Bool {
        switch self {
        case .appearance, .terminal, .ads, .about: true
        case .sideTools, .credentials, .sync, .assistant: false
        }
    }

    fileprivate var title: String {
        switch self {
        case .appearance: String(localized: "外观")
        case .terminal: String(localized: "终端")
        case .sideTools: String(localized: "侧栏功能")
        case .credentials: String(localized: "凭据")
        case .sync: String(localized: "云同步")
        case .assistant: String(localized: "AI 助手")
        case .ads: String(localized: "去除广告")
        case .about: String(localized: "关于")
        }
    }

    fileprivate var icon: Lucide {
        switch self {
        case .appearance: .sunMoon
        case .terminal: .terminal
        case .sideTools: .wrench
        case .credentials: .keyRound
        case .sync: .cloudSync
        case .assistant: .botMessageSquare
        case .ads: .badgeCheck
        case .about: .info
        }
    }
}

/// 设置: how the app looks, the terminal's text size and tools, the
/// credentials, sync and AI 助手, the ads, and what the app is. A wide window
/// lists them, with the page of the one chosen beside the list or in its
/// place; a narrow one has the short ones on the settings themselves and
/// opens the others over them.
struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.wideWindow) private var wide

    var body: some View {
        Group {
            if wide {
                columns
            } else {
                PageStack(path: path, slot: slot) {
                    SettingsHome { Everything() }
                } page: { step in
                    switch step {
                    case .settings(let route):
                        SettingsPage(route: route, back: back)
                    case .form:
                        OpenPage(slot: slot) { SettingsForm(slot: slot, form: $0, place: .page) }
                    }
                }
            }
        }
        .onAppear(perform: tellSync)
        .onDisappear(perform: tellSync)
        .onChange(of: model.settingsRoute, tellSync)
    }

    /// What sync waits for is said on its own page while that shows, with or
    /// without a form over it.
    private func tellSync() {
        let sync = model.sync
        sync.pageShown = model.tab == .settings && model.settingsRoute == .sync
        if sync.pageShown {
            sync.notice = nil
        }
    }

    /// The list with the page of what is chosen in it, 外观 while nothing is.
    private var columns: some View {
        let beside = model.listBesideDetail
        let route = model.settingsRoute ?? (beside == nil ? nil : .appearance)
        let form = model.settingsForms.form
        return ListAndDetail(beside: beside) {
            SettingsHome { Places(here: beside == nil ? nil : route) }
        } detail: {
            if let route {
                ZStack {
                    // A form over it leaves it where it was read.
                    SettingsPage(route: route, back: beside == nil ? { back() } : nil)
                        .id(route)
                        .opacity(form == nil ? 1 : 0)
                        .allowsHitTesting(form == nil)
                        .accessibilityHidden(form != nil)
                    if let form {
                        SettingsForm(slot: model.settingsForms, form: form, place: .pane)
                            .id(ObjectIdentifier(form))
                    }
                }
            }
        }
    }

    private func back() {
        model.settingsForms.leave { model.settingsRoute = nil }
    }

    // MARK: A narrow window's

    /// The credentials keep their own form.
    private var slot: FormSlot {
        model.settingsRoute == .credentials
            ? model.credentialListState.forms : model.settingsForms
    }

    /// The page over the settings, and the form over that.
    private var path: Binding<[PageStep]> {
        Binding {
            guard let route = model.settingsRoute else { return [] }
            return [.settings(route)] + (slot.form == nil ? [] : [.form])
        } set: { steps in
            if steps.count < 2 { slot.close() }
            if steps.isEmpty { model.settingsRoute = nil }
        }
    }
}

/// The settings themselves, or a wide window's list of them.
private struct SettingsHome<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.wideWindow) private var wide
    @State private var scrolled = false

    private static var top: String { "top" }

    var body: some View {
        VStack(spacing: 0) {
            PageHeader(String(localized: "设置"), level: wide ? .pane : .page)
            ScrollEdge(shown: scrolled)
            ScrollViewReader { place in
                ScrollView {
                    content
                        .padding(.top, Space.x4)
                        .padding(.bottom, Space.x24)
                        .id(Self.top)
                }
                .onLeavingTop { scrolled = $0 }
                .onTabAgain { place.scrollTo(Self.top, anchor: .top) }
            }
        }
        .background(Palette.bg)
    }
}

/// The page of `route`.
private struct SettingsPage: View {
    let route: SettingsRoute
    let back: (() -> Void)?
    @Environment(AppModel.self) private var model

    var body: some View {
        switch route {
        case .appearance:
            DetailPage(route.title, back: back) {
                FormSection(note: String(localized: "终端、终端标题栏和附加键一直是深色。")) {
                    AppearanceChoice()
                }
            }
        case .terminal:
            DetailPage(route.title, back: back) {
                CardColumn { FontSize() }
            }
        case .sideTools:
            SideToolsPage(back: back)
        case .credentials:
            CredentialsPage(back: back)
        case .sync:
            SyncView(sync: model.sync, back: back)
        case .assistant:
            AssistantSettingsView(assistant: model.assistant, back: back)
        case .ads:
            DetailPage(route.title, back: back) { RemovingAds() }
        case .about:
            DetailPage(route.title, back: back) { About() }
        }
    }
}

/// The page of a `form` opened from the settings.
private struct SettingsForm: View {
    let slot: FormSlot
    let form: OpenForm
    let place: FormPlace
    @Environment(AppModel.self) private var model

    var body: some View {
        switch form {
        case let form as CredentialForm:
            CredentialEditor(slot: slot, form: form, place: place) {
                model.credentialListState.chosen = $0
            }
        case let form as ProviderForm:
            ProviderEditor(slot: slot, form: form, place: place)
        default:
            SyncFormPage(slot: slot, form: form, place: place)
        }
    }
}

// MARK: A narrow window's

private struct Everything: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.x20) {
            FormSection(SettingsRoute.appearance.title) { AppearanceChoice() }
            FormSection(SettingsRoute.terminal.title) {
                CardColumn {
                    FontSize(icon: .terminal)
                    CardLine()
                    place(.sideTools)
                }
            }
            FormSection(String(localized: "数据")) {
                CardColumn {
                    place(.credentials)
                    CardLine()
                    place(.sync)
                    CardLine()
                    place(.assistant)
                }
            }
            if model.ads.isAvailable {
                FormSection(SettingsRoute.ads.title) { RemovingAds(icon: SettingsRoute.ads.icon) }
            }
            FormSection(SettingsRoute.about.title) { About() }
        }
        .padding(.horizontal, Space.x16)
    }

    /// The way to a page of the settings, with how it stands.
    private func place(_ route: SettingsRoute) -> some View {
        LinkRow(route.title, icon: route.icon) {
            model.openSettings(route)
        } tail: {
            Standing(route: route)
        }
    }
}

// MARK: A wide window's

private struct Places: View {
    let here: SettingsRoute?
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(spacing: Space.x2) {
            ForEach(routes, id: \.self) { route in
                let chosen = route == here
                Button {
                    model.openSettings(route)
                } label: {
                    HStack(spacing: Space.x12) {
                        LucideIcon(
                            route.icon, color: chosen ? Palette.text : Palette.textSoft,
                            weight: chosen ? Lucide.Weight.strong : Lucide.Weight.normal)
                        HStack(spacing: Space.x6) {
                            Text(route.title)
                                .type(chosen ? .button : .body)
                                .lineLimit(1)
                            if chosen {
                                Cursor()
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Standing(route: route)
                    }
                    .padding(.horizontal, Space.x12)
                    .padding(.vertical, Space.x6)
                    .frame(minHeight: Dimens.rowSetting)
                }
                .buttonStyle(PressStyle(resting: chosen ? Palette.selected : .clear))
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(chosen ? .isSelected : [])
            }
        }
        .padding(.horizontal, Space.x12)
    }

    private var routes: [SettingsRoute] {
        SettingsRoute.allCases.filter {
            $0 != .credentials && ($0 != .ads || model.ads.isAvailable)
        }
    }
}

/// How what a page sets stands, in a word at the end of its row.
private struct Standing: View {
    let route: SettingsRoute
    @Environment(AppModel.self) private var model

    var body: some View {
        if route == .sync, model.sync.attention != nil {
            HStack(spacing: Space.x6) {
                StatusDot(color: Palette.warnMark)
                Text("需要处理").type(.body).lineLimit(1)
            }
            .fixedSize()
        } else if let said {
            Text(said)
                .type(.body, failed ? Palette.danger : Palette.textMuted)
                .lineLimit(1)
                .fixedSize()
        }
    }

    private var failed: Bool {
        let sync = model.sync
        guard route == .sync, sync.location != nil, !sync.syncing else { return false }
        if case .failed = sync.phase { return true }
        return false
    }

    private var said: String? {
        switch route {
        case .appearance: return model.appearance.title
        case .terminal: return FontSize.said(model.fontSize)
        case .sideTools: return String(localized: "\(model.sideToolsShown.count) 项")
        case .credentials:
            let count = model.hosts.credentials.count
            return count == 0 ? nil : String(localized: "settings.credentials", defaultValue: "\(count) 个")
        case .sync:
            let sync = model.sync
            return sync.location == nil
                ? String(localized: "未开启")
                : sync.syncing
                    ? String(localized: "正在同步…")
                    : failed ? String(localized: "未能同步") : String(localized: "已开启")
        case .assistant:
            return model.assistant.enabled ? String(localized: "已启用") : String(localized: "未启用")
        case .ads:
            return model.purchases.adsRemoved ? String(localized: "已去除广告") : nil
        case .about: return About.version
        }
    }
}

// MARK: What they set

private struct AppearanceChoice: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        Segments(AppAppearance.allCases, chosen: $model.appearance) { $0.title }
    }
}

private struct FontSize: View {
    var icon: Lucide?
    @Environment(AppModel.self) private var model

    static func said(_ size: Double) -> String {
        String(localized: "\(Int(size)) pt")
    }

    var body: some View {
        StepperRow(
            label: String(localized: "字号"), value: Self.said(model.fontSize), icon: icon,
            less: model.fontSize > AppModel.fontSizes.lowerBound ? { model.smallerText() } : nil,
            more: model.fontSize < AppModel.fontSizes.upperBound ? { model.biggerText() } : nil)
    }
}

/// The ads: buying them away, restoring that, and what came of either.
private struct RemovingAds: View {
    var icon: Lucide?
    @Environment(AppModel.self) private var model

    var body: some View {
        let purchases = model.purchases
        FormSection(
            note: String(localized: "ShellRS 的全部功能免费，广告用来支持开发。去除广告是一次性购买，同一 Apple 账户的设备都可以恢复。"),
            gap: Space.x8
        ) {
            if purchases.configuration.isConfigured {
                CardColumn {
                    if purchases.adsRemoved {
                        HStack(spacing: Space.x12) {
                            LucideIcon(.badgeCheck, color: Palette.ok)
                            Text("已去除广告").type(.body)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, Space.x16)
                        .frame(minHeight: Dimens.rowSetting)
                    } else {
                        PressRow {
                            Task { await purchases.purchase() }
                        } content: {
                            if let icon {
                                LucideIcon(icon)
                            }
                            Text("去除广告")
                                .type(.body)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            if purchases.working {
                                ProgressView().tint(Palette.accent)
                            } else if let price = purchases.product?.displayPrice {
                                Text(verbatim: price).type(.body, Palette.textMuted)
                            }
                        }
                        .disabled(purchases.working || purchases.adRemoval == .unknown)
                    }
                    CardLine()
                    ActionRow(String(localized: "恢复购买")) {
                        Task { await purchases.restore() }
                    }
                    .disabled(purchases.working)
                }
            }
            if let notice = purchases.notice {
                Notice(notice, .plain)
            }
        }
    }
}

private struct About: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        CardColumn {
            FactRow(String(localized: "版本"), "\(Self.version) (\(Self.build))", mono: true)
            CardLine()
            out(String(localized: "官网"), "shellrs.com", Self.website)
            CardLine()
            out(String(localized: "源代码"), "GitHub", Self.source)
        }
    }

    private func out(_ label: String, _ value: String, _ url: URL) -> some View {
        LinkRow(label, value: value, end: .squareArrowOutUpRight) { openURL(url) }
            .accessibilityAddTraits(.isLink)
    }

    private static let website = URL(string: "https://shellrs.com")!
    private static let source = URL(string: "https://github.com/since2006/shellrs-ios")!

    static var version: String { told("CFBundleShortVersionString") }
    private static var build: String { told("CFBundleVersion") }

    private static func told(_ key: String) -> String {
        Bundle.main.infoDictionary?[key] as? String ?? "?"
    }
}
