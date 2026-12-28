import CoreImage
import CoreImage.CIFilterBuiltins
import ShellRSCore
import SwiftUI

/// 同步配置码: this sync's setup code as a QR code another device scans, and
/// to copy or share. The code holds where sync goes and the login to it,
/// sealed with the sync password, which the other device asks for.
struct SyncCodePage: View {
    let slot: FormSlot
    let form: SyncCodeForm
    let place: FormPlace
    @State private var copied = false

    var body: some View {
        FormPage(slot, form, place, String(localized: "同步配置码")) {
            FormSection {
                if let code = form.code {
                    made(code)
                } else if let problem = form.problem {
                    Notice(String(localized: "未能生成配置码：\(problem)"), .bad, copies: true)
                    ActionButton(
                        String(localized: "重试"), kind: .secondary, wide: true, action: form.make)
                } else {
                    DoingLine(text: String(localized: "正在生成配置码…"))
                }
            }
        }
    }

    @ViewBuilder
    private func made(_ code: String) -> some View {
        if let image = QRCode.image(of: code) {
            // On white with the blank border a reader needs, in every
            // appearance: the colors are the data a camera reads.
            Image(uiImage: image)
                .interpolation(.none)
                .resizable()
                .scaledToFit()
                .padding(Space.x16)
                .background(
                    Color.white, in: RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
                )
                .frame(maxWidth: 280)
                .frame(maxWidth: .infinity)
                .accessibilityLabel(Text("配置码的二维码"))
        }
        Text("在另一台设备上扫描这个二维码，或者粘贴配置码，再输入同步密码。")
            .type(.body, Palette.textSoft)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity)
        HStack(spacing: Space.x12) {
            ShareLink(item: code) {
                HStack(spacing: Space.x8) {
                    LucideIcon(
                        .share, size: 18, color: Palette.text, weight: Lucide.Weight.strong)
                    Text("分享").type(.button)
                }
                .padding(.horizontal, Space.x12)
                .frame(maxWidth: .infinity, minHeight: Dimens.touch)
                .overlay {
                    RoundedRectangle(cornerRadius: Radius.md, style: .continuous)
                        .strokeBorder(Palette.line)
                }
            }
            .buttonStyle(PressStyle(resting: Palette.chrome))
            ActionButton(
                copied ? String(localized: "已复制配置码") : String(localized: "复制配置码"),
                icon: copied ? .check : .copy, wide: true
            ) {
                UIPasteboard.general.string = code
                copied = true
            }
        }
        Notice(String(localized: "配置码里有同步位置的地址和登录密钥，已用同步密码加密。不要发到公开的地方。"), .warn)
    }
}

/// Text as a QR code.
enum QRCode {
    /// The code of `text`, a pixel to a module, to be scaled without
    /// smoothing; `nil` for more than a code holds.
    static func image(of text: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        // On a screen nothing wears a code off: the default level keeps
        // the modules of a long code large enough to read.
        filter.correctionLevel = "M"
        guard let output = filter.outputImage,
            let rendered = CIContext().createCGImage(output, from: output.extent)
        else {
            return nil
        }
        return UIImage(cgImage: rendered)
    }
}
