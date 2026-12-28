import SwiftUI

#if canImport(GoogleMobileAds)
    import GoogleMobileAds
    import UIKit

    /// A native ad laid out for a list row: its picture or video on the
    /// left, its words beside it, marked 广告.
    struct NativeAdCard: UIViewRepresentable {
        let ad: LoadedAd

        func makeUIView(context: Context) -> NativeAdCardView {
            NativeAdCardView()
        }

        func updateUIView(_ view: NativeAdCardView, context: Context) {
            view.scale = context.environment.typeScale
            if let nativeAd = ad.content as? NativeAd {
                view.show(nativeAd)
            }
        }

        func sizeThatFits(
            _ proposal: ProposedViewSize, uiView: NativeAdCardView, context: Context
        ) -> CGSize? {
            let width = proposal.width ?? 360
            let height = uiView.systemLayoutSizeFitting(
                CGSize(width: width, height: UIView.layoutFittingCompressedSize.height),
                withHorizontalFittingPriority: .required,
                verticalFittingPriority: .fittingSizeLevel
            ).height
            return CGSize(width: width, height: height)
        }
    }

    /// The SDK's view of a native ad. Every asset the ad has is shown: the
    /// media at least 120 by 120 points, as the SDK requires; the AdChoices
    /// mark in the top right, inside the padding so that a list row's
    /// rounded corner never clips it, and the first line of words clear of it.
    final class NativeAdCardView: NativeAdView {
        private static let padding = Space.x12
        private static let mediaSide: CGFloat = 120
        private static let choicesSide: CGFloat = 15

        private let media = MediaView()
        private let choices = ChoicesView()
        /// The SDK centres what it puts in the AdChoices view on it, and that
        /// can be wider than the view (谷歌广告 is 49 points): the view takes
        /// its width, so that it stays inside the padding.
        private lazy var choicesWidth = choices.widthAnchor.constraint(
            equalToConstant: Self.choicesSide)
        private let badge = InsetLabel(insets: UIEdgeInsets(top: 1, left: 6, bottom: 1, right: 6))
        private let advertiser = UILabel()
        private let headline = UILabel()
        private let body = UILabel()
        private let action = UILabel()

        /// How much larger than normal the text is.
        var scale: CGFloat = 0 {
            didSet {
                guard scale != oldValue else { return }
                let note = UIFont.systemFont(ofSize: TypeStyle.note.size * scale)
                let strong = UIFont.systemFont(
                    ofSize: TypeStyle.button.size * scale, weight: .semibold)
                for label in [badge, advertiser, body] { label.font = note }
                for label in [headline, action] { label.font = strong }
            }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            backgroundColor = .clear

            media.contentMode = .scaleAspectFit
            media.backgroundColor = UIColor(Palette.surface)
            media.clipsToBounds = true
            media.layer.cornerRadius = Radius.sm

            badge.text = String(localized: "广告")
            badge.textColor = UIColor(Palette.textSoft)
            badge.layer.cornerRadius = 4
            badge.layer.borderWidth = 1
            outline()
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) {
                (view: NativeAdCardView, _) in view.outline()
            }
            badge.setContentHuggingPriority(.required, for: .horizontal)
            badge.setContentCompressionResistancePriority(.required, for: .horizontal)

            style(advertiser, Palette.textMuted, lines: 1)
            style(headline, Palette.text, lines: 2)
            style(body, Palette.textSoft, lines: 2)
            style(action, Palette.accent, lines: 1)
            // The SDK handles the taps on the whole ad.
            action.isUserInteractionEnabled = false

            let marks = UIStackView(arrangedSubviews: [badge, advertiser])
            marks.axis = .horizontal
            marks.spacing = 6
            marks.alignment = .center

            let words = UIStackView(arrangedSubviews: [marks, headline, body, action])
            words.axis = .vertical
            words.alignment = .leading
            words.spacing = Space.x6

            for view in [media, words, choices] as [UIView] {
                view.translatesAutoresizingMaskIntoConstraints = false
                addSubview(view)
            }
            let padding = Self.padding
            NSLayoutConstraint.activate([
                media.leadingAnchor.constraint(equalTo: leadingAnchor, constant: padding),
                media.topAnchor.constraint(equalTo: topAnchor, constant: padding),
                media.widthAnchor.constraint(equalToConstant: Self.mediaSide),
                media.heightAnchor.constraint(equalToConstant: Self.mediaSide),
                bottomAnchor.constraint(greaterThanOrEqualTo: media.bottomAnchor, constant: padding),

                choices.topAnchor.constraint(equalTo: topAnchor, constant: padding),
                choices.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding),
                choicesWidth,
                choices.heightAnchor.constraint(equalToConstant: Self.choicesSide),

                words.leadingAnchor.constraint(equalTo: media.trailingAnchor, constant: padding),
                words.topAnchor.constraint(equalTo: topAnchor, constant: padding),
                words.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -padding),
                // Only the line beside the mark gives way to it.
                marks.trailingAnchor.constraint(lessThanOrEqualTo: choices.leadingAnchor, constant: -4),
                bottomAnchor.constraint(greaterThanOrEqualTo: words.bottomAnchor, constant: padding),
            ])

            mediaView = media
            headlineView = headline
            advertiserView = advertiser
            bodyView = body
            callToActionView = action
            // Before the ad is set, or the SDK places the mark itself.
            adChoicesView = choices
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let content = choices.subviews.map(\.frame.width).max() ?? 0
            let width = max(Self.choicesSide, content.rounded(.up))
            if choicesWidth.constant != width {
                choicesWidth.constant = width
                super.layoutSubviews()
            }
        }

        func show(_ ad: NativeAd) {
            guard nativeAd !== ad else { return }
            headline.text = ad.headline
            media.mediaContent = ad.mediaContent
            advertiser.text = ad.advertiser
            advertiser.isHidden = ad.advertiser == nil
            body.text = ad.body
            body.isHidden = ad.body == nil
            action.text = ad.callToAction
            action.isHidden = ad.callToAction == nil
            // Last: it registers the views above and makes the ad clickable.
            nativeAd = ad
        }

        private func style(_ label: UILabel, _ color: Color, lines: Int) {
            label.textColor = UIColor(color)
            label.numberOfLines = lines
        }

        /// A layer's color does not follow the appearance by itself.
        private func outline() {
            badge.layer.borderColor =
                UIColor(Palette.control).resolvedColor(with: traitCollection).cgColor
        }
    }

    /// The SDK puts its mark in it when it likes, which lays out this view
    /// alone: the card is to make room for the mark too.
    private final class ChoicesView: AdChoicesView {
        private var laidOut: CGFloat = 0

        override func layoutSubviews() {
            super.layoutSubviews()
            let width = subviews.map(\.frame.width).max() ?? 0
            if laidOut != width {
                laidOut = width
                superview?.setNeedsLayout()
            }
        }
    }

    /// A label with room around its text, for the 广告 mark.
    private final class InsetLabel: UILabel {
        private let insets: UIEdgeInsets

        init(insets: UIEdgeInsets) {
            self.insets = insets
            super.init(frame: .zero)
        }

        @available(*, unavailable)
        required init?(coder: NSCoder) {
            fatalError("init(coder:) has not been implemented")
        }

        override func drawText(in rect: CGRect) {
            super.drawText(in: rect.inset(by: insets))
        }

        override var intrinsicContentSize: CGSize {
            let size = super.intrinsicContentSize
            return CGSize(
                width: size.width + insets.left + insets.right,
                height: size.height + insets.top + insets.bottom)
        }
    }
#else
    /// Without the ads SDK there is never an ad to show.
    struct NativeAdCard: View {
        let ad: LoadedAd

        var body: some View {
            EmptyView()
        }
    }
#endif
