import ShellRSCore
import SwiftUI
import UIKit

/// 扫描二维码: the camera, which ends with the page or once the code is in; or
/// a code pasted, for want of one.
struct SyncScanPage: View {
    let slot: FormSlot
    let form: SyncScanForm
    let place: FormPlace
    /// `nil` while the user is being asked.
    @State private var access: CodeScanner.Access?

    var body: some View {
        FormPage(slot, form, place, String(localized: "扫描二维码")) {
            FormSection {
                switch access {
                case nil, .granted?:
                    finder
                        .aspectRatio(1, contentMode: .fit)
                        .frame(maxWidth: 420)
                        .background(Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: Radius.lg, style: .continuous))
                        .frame(maxWidth: .infinity)
                    Hint(String(localized: "在已开启同步的设备上打开「云同步」，点「显示配置码…」，把二维码放进取景框。"))
                case .denied?:
                    Notice(
                        String(localized: "ShellRS 没有相机权限。在系统设置里允许后可以扫码，也可以粘贴配置码。"), .warn)
                    ActionButton(String(localized: "打开设置"), kind: .secondary, wide: true) {
                        if let settings = URL(string: UIApplication.openSettingsURLString) {
                            UIApplication.shared.open(settings)
                        }
                    }
                case .unsupported?:
                    Notice(String(localized: "这台设备不能扫码，可以粘贴配置码。"), .warn)
                }
                VStack(alignment: .leading, spacing: Space.x8) {
                    CardColumn {
                        PasteCodeRow { form.use($0, scanned: false, slot) }
                    }
                    if let problem = form.problem {
                        Notice(problem, .bad)
                    }
                }
            }
        }
        .task { access = await CodeScanner.access() }
    }

    @ViewBuilder private var finder: some View {
        // The camera is on only while this page is the one shown.
        if access == .granted, slot.form === form {
            CodeScanner { form.use($0, scanned: true, slot) }
        } else {
            ZStack {
                Color.black
                ProgressView().tint(.white)
            }
        }
    }
}

/// 粘贴配置码 in a card. The button is the system's own, with which what is
/// pasted needs no asking.
struct PasteCodeRow: View {
    let paste: (String) -> Void

    var body: some View {
        HStack(spacing: Space.x12) {
            LucideIcon(.clipboardPaste)
            Text("粘贴配置码")
                .type(.body)
                .frame(maxWidth: .infinity, alignment: .leading)
            PasteControl(paste: paste)
                .fixedSize()
        }
        .padding(.leading, Space.x16)
        .padding(.trailing, Space.x8)
        .padding(.vertical, Space.x6)
        .frame(minHeight: Dimens.rowSetting)
    }
}

private struct PasteControl: UIViewRepresentable {
    let paste: (String) -> Void

    func makeCoordinator() -> Target { Target(paste) }

    func makeUIView(context: Context) -> UIPasteControl {
        let look = UIPasteControl.Configuration()
        look.displayMode = .labelOnly
        look.cornerStyle = .fixed
        look.cornerRadius = Radius.md
        look.baseBackgroundColor = UIColor(Palette.surface)
        look.baseForegroundColor = UIColor(Palette.accent)
        let control = UIPasteControl(configuration: look)
        control.target = context.coordinator
        return control
    }

    func updateUIView(_ control: UIPasteControl, context: Context) {
        context.coordinator.paste = paste
    }

    /// Hears of what is pasted.
    final class Target: UIResponder {
        var paste: (String) -> Void

        init(_ paste: @escaping (String) -> Void) {
            self.paste = paste
            super.init()
            pasteConfiguration = UIPasteConfiguration(forAccepting: NSString.self)
        }

        override func paste(itemProviders: [NSItemProvider]) {
            guard let text = itemProviders.first(where: { $0.canLoadObject(ofClass: NSString.self) })
            else { return paste("") }
            _ = text.loadObject(ofClass: NSString.self) { [weak self] read, _ in
                let read = read as? String ?? ""
                Task { @MainActor in self?.paste(read) }
            }
        }
    }
}
