import SwiftUI

/// The ad of `placement`, between two sections of a page: a card like those
/// beside it, or the banner as the SDK draws it, with the way to remove the
/// ads under it. Nothing while there is no ad.
struct AdCard: View {
    let placement: AdPlacement
    @Environment(AppModel.self) private var model

    var body: some View {
        if let ad = model.ads.ad(for: placement) {
            VStack(alignment: .leading, spacing: Space.x6) {
                switch placement.format {
                case .native:
                    CardColumn {
                        NativeAdCard(ad: ad)
                            .id(ad.id)
                    }
                case .banner:
                    BannerAdCard(ad: ad)
                        .id(ad.id)
                }
                RemoveAdsLink()
                    .padding(.horizontal, Space.x4)
            }
        }
    }
}

/// The native ad of `placement` as a cell of a grid of cards, as 状态's on
/// a wide window: a card like the others, as tall as those in its row, the
/// way to remove the ads at its foot. Nothing while there is no ad.
struct AdGridCard: View {
    let placement: AdPlacement
    @Environment(AppModel.self) private var model

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.lg, style: .continuous)
        if placement.format == .native, let ad = model.ads.ad(for: placement) {
            VStack(alignment: .leading, spacing: 0) {
                NativeAdCard(ad: ad)
                    .id(ad.id)
                Spacer(minLength: 0)
                // In line with the ad's picture, inside its padding.
                RemoveAdsLink()
                    .padding([.horizontal, .bottom], Space.x12)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.chrome)
            .clipShape(shape)
            .overlay { shape.strokeBorder(Palette.line).allowsHitTesting(false) }
        }
    }
}

/// 去除广告: the settings, where buying and restoring it are.
private struct RemoveAdsLink: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if model.purchases.configuration.isConfigured {
            Button {
                model.openAdSettings()
            } label: {
                Text("去除广告").type(.note, Palette.accent)
            }
            // A style of its own: a list's row takes the taps of the whole
            // row for the system's, the ad's as well.
            .buttonStyle(PressStyle(radius: Radius.sm))
        }
    }
}

extension View {
    /// Loads the ad of `placement` while this is shown and `active`: on
    /// showing it, and again once the ads are ready.
    func loadsAd(_ placement: AdPlacement, when active: Bool = true) -> some View {
        modifier(AdLoading(placement: placement, active: active))
    }
}

private struct AdLoading: ViewModifier {
    let placement: AdPlacement
    let active: Bool
    @Environment(AppModel.self) private var model

    func body(content: Content) -> some View {
        content.task(id: active && model.ads.ready) {
            if active {
                await model.ads.prepare(placement)
            }
        }
    }
}
