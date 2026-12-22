import SwiftUI
import UIKit

/// Everything a design needs to render. Photos and the logo stay on this iPhone.
struct DesignContext {
    var campaign: Campaign
    var profile: BusinessProfile
    /// Items for the price-list style (featured items, or the whole active catalogue).
    var priceItems: [Product]
    var logo: UIImage?
    var photo: UIImage?
}

// MARK: - Colours

struct DesignColors {
    var background: [Color]
    var text: Color
    var secondaryText: Color
    /// Highlight fill for offer seals, CTA pills and ribbons.
    var badge: Color
    var badgeText: Color

    static let ink = Color(hex: "#111827")

    static func resolve(_ palette: DesignPaletteID, style: DesignStyle, brandHex: String) -> DesignColors {
        let brand = UIColor(hex: brandHex) ?? UIColor(rgb: 0x4F46E5)
        let brandIsLight = brand.relativeLuminance > 0.45
        let white = Color.white

        var colors: DesignColors
        switch palette {
        case .brand:
            colors = DesignColors(
                background: [Color(uiColor: brand), Color(uiColor: brand.scaledBrightness(0.62))],
                text: brandIsLight ? ink : white,
                secondaryText: brandIsLight ? ink.opacity(0.75) : white.opacity(0.85),
                badge: brandIsLight ? ink : Color(hex: "#FDE047"),
                badgeText: brandIsLight ? white : ink)
        case .sunset:
            colors = DesignColors(background: [Color(hex: "#F97316"), Color(hex: "#BE185D")], text: white,
                                  secondaryText: white.opacity(0.88), badge: white, badgeText: Color(hex: "#BE185D"))
        case .ocean:
            colors = DesignColors(background: [Color(hex: "#0284C7"), Color(hex: "#1E3A8A")], text: white,
                                  secondaryText: white.opacity(0.85), badge: Color(hex: "#FDE047"), badgeText: Color(hex: "#1E3A8A"))
        case .forest:
            colors = DesignColors(background: [Color(hex: "#15803D"), Color(hex: "#064E3B")], text: white,
                                  secondaryText: white.opacity(0.85), badge: Color(hex: "#FDE68A"), badgeText: Color(hex: "#064E3B"))
        case .midnight:
            colors = DesignColors(background: [Color(hex: "#312E81"), Color(hex: "#0F172A")], text: white,
                                  secondaryText: white.opacity(0.8), badge: Color(hex: "#F59E0B"), badgeText: Color(hex: "#0F172A"))
        case .festive:
            colors = DesignColors(background: [Color(hex: "#9F1239"), Color(hex: "#4C0519")], text: Color(hex: "#FFF7ED"),
                                  secondaryText: Color(hex: "#FED7AA"), badge: Color(hex: "#FBBF24"), badgeText: Color(hex: "#4C0519"))
        case .clean:
            colors = DesignColors(background: [Color(hex: "#FFFFFF"), Color(hex: "#F5F5F4")], text: ink,
                                  secondaryText: Color(hex: "#4B5563"), badge: Color(uiColor: brand),
                                  badgeText: brandIsLight ? ink : white)
        }

        // Minimal is always a light page; the palette only picks its accent.
        if style == .minimal {
            let accent: Color = palette == .clean || palette == .brand ? Color(uiColor: brand) : colors.background[0]
            let accentIsLight = palette == .clean || palette == .brand ? brandIsLight : false
            colors = DesignColors(background: [Color(hex: "#FAFAF9"), Color(hex: "#FAFAF9")], text: ink,
                                  secondaryText: Color(hex: "#57534E"), badge: accent, badgeText: accentIsLight ? ink : white)
        }
        return colors
    }
}

extension UIColor {
    /// WCAG relative luminance (0 = black, 1 = white).
    var relativeLuminance: CGFloat {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        func channel(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(red) + 0.7152 * channel(green) + 0.0722 * channel(blue)
    }
}

// MARK: - Canvas

/// Renders a poster, story, social post, hoarding or landscape design at its layout size.
/// The same view is shown scaled in the editor and rendered by `ImageRenderer` for export.
struct DesignCanvas: View {
    let context: DesignContext

    private var campaign: Campaign { context.campaign }
    private var profile: BusinessProfile { context.profile }
    private var format: DesignFormat { campaign.format }
    private var size: CGSize { format.canvasSize }
    private var colors: DesignColors { DesignColors.resolve(campaign.palette, style: campaign.style, brandHex: profile.accentColor) }
    /// Type scale per format (the square has less height to work with).
    private var k: CGFloat {
        switch format {
        case .poster: 1
        case .story: 1.05
        case .square: 0.86
        case .banner: 1
        case .landscape: 0.95
        }
    }

    var body: some View {
        ZStack {
            DesignBackground(style: campaign.style, colors: colors, size: size, isWide: format.isWide)
            if format.isWide { wideLayout } else { tallLayout }
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .environment(\.colorScheme, .light)
        .environment(\.dynamicTypeSize, .large)
    }

    // MARK: Building blocks

    private var hasOffer: Bool { !campaign.offerText.trimmed.isEmpty }

    private var contactText: String? {
        guard campaign.showContact else { return nil }
        let place = profile.address.isEmpty ? profile.city : profile.address
        let parts = [profile.phone, place].filter { !$0.isEmpty }
        return parts.isEmpty ? nil : parts.joined(separator: "  ·  ")
    }

    private func brandRow(size logoSize: CGFloat, color: Color? = nil, centered: Bool = false) -> some View {
        HStack(spacing: 8) {
            LogoMark(profile: profile, logo: context.logo, size: logoSize, fill: colors.badge, textColor: colors.badgeText)
            Text(profile.name)
                .font(.system(size: logoSize * 0.5, weight: .semibold))
                .foregroundStyle(color ?? colors.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: centered ? .center : .leading)
    }

    @ViewBuilder
    private func cta(_ fontSize: CGFloat) -> some View {
        if !campaign.callToAction.trimmed.isEmpty {
            Text(campaign.callToAction)
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(colors.badgeText)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .padding(.horizontal, fontSize * 0.9)
                .padding(.vertical, fontSize * 0.45)
                .background(colors.badge, in: Capsule())
        }
    }

    @ViewBuilder
    private func contact(_ fontSize: CGFloat, alignment: TextAlignment = .leading) -> some View {
        if let contactText {
            Text(contactText)
                .font(.system(size: fontSize, weight: .medium))
                .foregroundStyle(colors.secondaryText)
                .multilineTextAlignment(alignment)
                .lineLimit(2)
                .minimumScaleFactor(0.7)
        }
    }

    @ViewBuilder
    private func optionalText(_ text: String, size: CGFloat, weight: Font.Weight = .regular, color: Color,
                              design: Font.Design = .default, lines: Int = 2, alignment: TextAlignment = .leading) -> some View {
        if !text.trimmed.isEmpty {
            Text(text)
                .font(.system(size: size, weight: weight, design: design))
                .foregroundStyle(color)
                .multilineTextAlignment(alignment)
                .lineLimit(lines)
                .minimumScaleFactor(0.5)
        }
    }

    private func footer(ctaSize: CGFloat, contactSize: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                cta(ctaSize)
                contact(contactSize)
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Tall formats (poster, story, square)

    @ViewBuilder
    private var tallLayout: some View {
        switch campaign.style {
        case .boldOffer: boldOfferTall
        case .festive: festiveTall
        case .minimal: minimalTall
        case .spotlight: spotlightTall
        case .grandOpening: grandOpeningTall
        case .priceBoard: priceBoardTall
        }
    }

    private var boldOfferTall: some View {
        VStack(alignment: .leading, spacing: 8 * k) {
            brandRow(size: 32 * k)
            Spacer(minLength: 8)
            optionalText(campaign.headline.uppercased(), size: 24 * k, weight: .heavy, color: colors.text)
                .tracking(0.5)
            if hasOffer {
                Text(campaign.offerText)
                    .font(.system(size: 66 * k, weight: .black))
                    .foregroundStyle(colors.badge)
                    .lineLimit(2)
                    .minimumScaleFactor(0.35)
            }
            optionalText(campaign.subheadline, size: 18 * k, weight: .semibold, color: colors.text)
            optionalText(campaign.details, size: 14 * k, color: colors.secondaryText)
            Spacer(minLength: 8)
            footer(ctaSize: 15 * k, contactSize: 11 * k)
        }
        .padding(26 * k)
    }

    private var festiveTall: some View {
        let isSquare = format == .square
        return VStack(spacing: (isSquare ? 6 : 10) * k) {
            Spacer(minLength: (isSquare ? 22 : 34) * k)
            brandRow(size: 28 * k, centered: true)
            optionalText(campaign.headline, size: (isSquare ? 34 : 40) * k, weight: .bold, color: colors.text, design: .serif, alignment: .center)
            optionalText(campaign.subheadline, size: 16 * k, weight: .medium, color: colors.secondaryText, design: .serif, alignment: .center)
                .italic()
            if hasOffer {
                OfferSeal(text: campaign.offerText, diameter: (isSquare ? 96 : 128) * k, colors: colors)
                    .padding(.vertical, (isSquare ? 0 : 4) * k)
            }
            if !isSquare {
                optionalText(campaign.details, size: 13 * k, color: colors.secondaryText, alignment: .center)
            }
            Spacer(minLength: 4)
            HStack(alignment: .bottom, spacing: 14) {
                VStack(spacing: 8) {
                    cta(14 * k)
                    contact(10.5 * k, alignment: .center)
                }
            }
        }
        .padding(24 * k)
    }

    private var minimalTall: some View {
        VStack(alignment: .leading, spacing: 10 * k) {
            brandRow(size: 30 * k)
            Spacer(minLength: 8)
            Rectangle().fill(colors.badge).frame(width: 44 * k, height: 5 * k)
            optionalText(campaign.headline, size: 36 * k, weight: .bold, color: colors.text, lines: 3)
            optionalText(campaign.subheadline, size: 17 * k, color: colors.secondaryText)
            if hasOffer {
                Text(campaign.offerText)
                    .font(.system(size: 44 * k, weight: .heavy))
                    .foregroundStyle(colors.badge)
                    .lineLimit(2)
                    .minimumScaleFactor(0.4)
            }
            optionalText(campaign.details, size: 14 * k, color: colors.secondaryText)
            Spacer(minLength: 8)
            footer(ctaSize: 14 * k, contactSize: 11 * k)
        }
        .padding(28 * k)
    }

    private var spotlightTall: some View {
        let photoHeight = size.height * (format == .story ? 0.5 : 0.47)
        return VStack(spacing: 0) {
            ZStack(alignment: .topLeading) {
                SpotlightPhoto(photo: context.photo, category: profile.category, colors: colors)
                    .frame(width: size.width, height: photoHeight)
                    .clipped()
                LinearGradient(colors: [.black.opacity(0.45), .clear], startPoint: .top, endPoint: .center)
                brandRow(size: 28 * k, color: .white)
                    .padding(18 * k)
            }
            .frame(width: size.width, height: photoHeight)
            .overlay(alignment: .bottomTrailing) {
                if hasOffer {
                    Text(campaign.offerText)
                        .font(.system(size: 24 * k, weight: .black))
                        .foregroundStyle(colors.badgeText)
                        .lineLimit(2)
                        .minimumScaleFactor(0.5)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 14 * k)
                        .padding(.vertical, 10 * k)
                        .frame(maxWidth: size.width * 0.6)
                        .background(colors.badge, in: RoundedRectangle(cornerRadius: 12 * k))
                        .padding(16 * k)
                        .offset(y: 26 * k)
                }
            }
            .zIndex(1)
            VStack(alignment: .leading, spacing: 8 * k) {
                Spacer(minLength: hasOffer ? 22 * k : 4)
                optionalText(campaign.headline, size: 28 * k, weight: .bold, color: colors.text)
                optionalText(campaign.subheadline, size: 15 * k, weight: .medium, color: colors.secondaryText)
                optionalText(campaign.details, size: 13 * k, color: colors.secondaryText)
                Spacer(minLength: 6)
                footer(ctaSize: 13 * k, contactSize: 10.5 * k)
            }
            .padding(.horizontal, 22 * k)
            .padding(.bottom, 20 * k)
        }
    }

    private var grandOpeningTall: some View {
        VStack(spacing: 10 * k) {
            Spacer(minLength: 8)
            LogoMark(profile: profile, logo: context.logo, size: 62 * k, fill: colors.badge, textColor: colors.badgeText)
            Text(profile.name)
                .font(.system(size: 17 * k, weight: .semibold))
                .foregroundStyle(colors.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if !campaign.headline.trimmed.isEmpty {
                Text(campaign.headline.uppercased())
                    .font(.system(size: 30 * k, weight: .black))
                    .tracking(1)
                    .foregroundStyle(colors.badgeText)
                    .lineLimit(2)
                    .minimumScaleFactor(0.4)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 34 * k)
                    .padding(.vertical, 10 * k)
                    .background(RibbonShape().fill(colors.badge))
            }
            Text(campaign.startDate.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                .font(.system(size: 18 * k, weight: .bold))
                .foregroundStyle(colors.text)
            optionalText(campaign.subheadline, size: 15 * k, weight: .medium, color: colors.secondaryText, alignment: .center)
            if hasOffer {
                Text(campaign.offerText)
                    .font(.system(size: 17 * k, weight: .heavy))
                    .foregroundStyle(colors.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .padding(.horizontal, 16 * k)
                    .padding(.vertical, 7 * k)
                    .overlay(Capsule().strokeBorder(colors.text.opacity(0.7), lineWidth: 1.5))
            }
            optionalText(campaign.details, size: 13 * k, color: colors.secondaryText, alignment: .center)
            Spacer(minLength: 8)
            HStack(alignment: .bottom, spacing: 14) {
                VStack(spacing: 6) {
                    optionalText(campaign.callToAction, size: 14 * k, weight: .bold, color: colors.text, lines: 1, alignment: .center)
                    contact(10.5 * k, alignment: .center)
                }
            }
        }
        .padding(24 * k)
    }

    private var maxPriceRows: Int {
        switch format {
        case .story: 12
        case .poster: 8
        case .square: 5
        case .banner: 6
        case .landscape: 8
        }
    }

    private var priceBoardTall: some View {
        VStack(alignment: .leading, spacing: 10 * k) {
            brandRow(size: 28 * k)
            optionalText(campaign.headline, size: 32 * k, weight: .bold, color: colors.text, design: .serif, lines: 1)
            optionalText(campaign.subheadline, size: 14 * k, color: colors.secondaryText)
            Rectangle().fill(colors.text.opacity(0.25)).frame(height: 1)
            if context.priceItems.isEmpty {
                Text("Add items in Catalogue to fill your price list.")
                    .font(.system(size: 14 * k))
                    .foregroundStyle(colors.secondaryText)
            }
            VStack(spacing: (format == .story ? 13 : 10) * k) {
                ForEach(context.priceItems.prefix(maxPriceRows)) { item in
                    PriceRow(item: item, currency: profile.currency, fontSize: 15 * k, colors: colors)
                }
            }
            Spacer(minLength: 6)
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    if hasOffer {
                        Text(campaign.offerText)
                            .font(.system(size: 14 * k, weight: .bold))
                            .foregroundStyle(colors.badgeText)
                            .padding(.horizontal, 10 * k)
                            .padding(.vertical, 5 * k)
                            .background(colors.badge, in: Capsule())
                    }
                    optionalText(campaign.details, size: 11 * k, color: colors.secondaryText)
                    contact(10.5 * k)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(24 * k)
    }

    // MARK: Wide formats (hoarding/banner, landscape)

    @ViewBuilder
    private var wideLayout: some View {
        switch campaign.style {
        case .spotlight: spotlightWide
        case .priceBoard: priceBoardWide
        default: genericWide
        }
    }

    private var genericWide: some View {
        let style = campaign.style
        let headlineSize: CGFloat = format == .banner ? 32 : 30
        return HStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                brandRow(size: 26)
                Spacer(minLength: 2)
                if style == .grandOpening, !campaign.headline.trimmed.isEmpty {
                    Text(campaign.headline.uppercased())
                        .font(.system(size: headlineSize * 0.8, weight: .black))
                        .foregroundStyle(colors.badgeText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.4)
                        .padding(.horizontal, 26)
                        .padding(.vertical, 6)
                        .background(RibbonShape().fill(colors.badge))
                    Text(campaign.startDate.formatted(.dateTime.weekday(.wide).day().month(.wide)))
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(colors.text)
                } else {
                    if style == .minimal {
                        Rectangle().fill(colors.badge).frame(width: 36, height: 4)
                    }
                    optionalText(campaign.headline, size: headlineSize, weight: style == .minimal ? .bold : .heavy,
                                 color: colors.text, design: style == .festive ? .serif : .default)
                }
                optionalText(campaign.subheadline, size: 15, weight: .medium, color: colors.secondaryText, lines: 1)
                if format == .landscape {
                    optionalText(campaign.details, size: 12, color: colors.secondaryText, lines: 2)
                }
                Spacer(minLength: 2)
                HStack(spacing: 10) {
                    cta(13)
                    contact(10.5)
                }
            }
            Spacer(minLength: 0)
            if hasOffer {
                if style == .festive || style == .grandOpening {
                    OfferSeal(text: campaign.offerText, diameter: format == .banner ? 128 : 124, colors: colors)
                } else {
                    VStack(spacing: 2) {
                        Text(campaign.offerText)
                            .font(.system(size: format == .banner ? 46 : 42, weight: .black))
                            .foregroundStyle(colors.badge)
                            .lineLimit(2)
                            .minimumScaleFactor(0.35)
                            .multilineTextAlignment(.center)
                        if format == .banner {
                            optionalText(campaign.details, size: 11, color: colors.secondaryText, lines: 2, alignment: .center)
                        }
                    }
                    .frame(maxWidth: size.width * 0.32)
                }
            }
        }
        .padding(20)
        // Keep the festive string of lights clear of the business name.
        .padding(.top, style == .festive ? 14 : 0)
    }

    private var spotlightWide: some View {
        HStack(spacing: 0) {
            SpotlightPhoto(photo: context.photo, category: profile.category, colors: colors)
                .frame(width: size.width * 0.4, height: size.height)
                .clipped()
            VStack(alignment: .leading, spacing: 6) {
                brandRow(size: 24)
                Spacer(minLength: 2)
                optionalText(campaign.headline, size: 26, weight: .bold, color: colors.text)
                optionalText(campaign.subheadline, size: 13, weight: .medium, color: colors.secondaryText, lines: 1)
                if hasOffer {
                    Text(campaign.offerText)
                        .font(.system(size: 18, weight: .black))
                        .foregroundStyle(colors.badgeText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 5)
                        .background(colors.badge, in: RoundedRectangle(cornerRadius: 8))
                }
                Spacer(minLength: 2)
                contact(10)
            }
            .padding(16)
            Spacer(minLength: 0)
        }
    }

    /// One column of prices: two columns truncate item names at hoarding proportions.
    private var priceBoardWide: some View {
        let items = Array(context.priceItems.prefix(maxPriceRows))
        return HStack(alignment: .top, spacing: 18) {
            VStack(alignment: .leading, spacing: 6) {
                brandRow(size: 24)
                Spacer(minLength: 2)
                optionalText(campaign.headline, size: 28, weight: .bold, color: colors.text, design: .serif, lines: 1)
                optionalText(campaign.subheadline, size: 12, color: colors.secondaryText)
                if hasOffer {
                    Text(campaign.offerText)
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(colors.badgeText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(colors.badge, in: Capsule())
                }
                Spacer(minLength: 2)
                contact(10)
            }
            .frame(width: size.width * 0.3, alignment: .leading)
            .frame(maxHeight: .infinity)
            VStack(spacing: format == .banner ? 6 : 8) {
                ForEach(items) { PriceRow(item: $0, currency: profile.currency, fontSize: 13, colors: colors) }
            }
            .frame(maxHeight: .infinity, alignment: .center)
        }
        .padding(20)
    }
}

// MARK: - Pieces

private struct DesignBackground: View {
    let style: DesignStyle
    let colors: DesignColors
    let size: CGSize
    let isWide: Bool

    var body: some View {
        ZStack {
            LinearGradient(colors: colors.background, startPoint: .topLeading, endPoint: .bottomTrailing)
            switch style {
            case .boldOffer:
                Circle()
                    .fill(colors.text.opacity(0.07))
                    .frame(width: max(size.width, size.height) * 0.9)
                    .position(x: size.width * 0.95, y: size.height * 0.1)
                Circle()
                    .fill(colors.text.opacity(0.05))
                    .frame(width: max(size.width, size.height) * 0.5)
                    .position(x: size.width * 0.05, y: size.height * 0.95)
            case .festive:
                ForEach(Array(Self.sparkles.enumerated()), id: \.offset) { _, spark in
                    Image(systemName: "sparkle")
                        .font(.system(size: spark.2 * (isWide ? 0.8 : 1)))
                        .foregroundStyle(colors.badge.opacity(0.55))
                        .position(x: size.width * spark.0, y: size.height * spark.1)
                }
                lights
            case .minimal:
                Rectangle()
                    .fill(colors.badge)
                    .frame(width: isWide ? size.width : 8, height: isWide ? 6 : size.height)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: isWide ? .top : .leading)
            case .spotlight, .priceBoard:
                EmptyView()
            case .grandOpening:
                ForEach(Array(Self.confetti.enumerated()), id: \.offset) { index, piece in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(index % 3 == 0 ? colors.badge : colors.text.opacity(index % 3 == 1 ? 0.5 : 0.25))
                        .frame(width: 5, height: 11)
                        .rotationEffect(.degrees(piece.2))
                        .position(x: size.width * piece.0, y: size.height * piece.1)
                }
            }
        }
    }

    /// A string of party lights along the top edge.
    private var lights: some View {
        let count = Int(size.width / 26)
        return ZStack {
            Path { path in
                path.move(to: CGPoint(x: 0, y: 10))
                path.addQuadCurve(to: CGPoint(x: size.width, y: 10), control: CGPoint(x: size.width / 2, y: 34))
            }
            .stroke(colors.text.opacity(0.35), lineWidth: 1)
            ForEach(0..<count, id: \.self) { index in
                let t = (CGFloat(index) + 0.5) / CGFloat(count)
                let y = 10 + 2 * t * (1 - t) * 24 + 4
                Circle()
                    .fill(index.isMultiple(of: 2) ? colors.badge : colors.text.opacity(0.85))
                    .frame(width: 7, height: 7)
                    .shadow(color: colors.badge.opacity(0.8), radius: 4)
                    .position(x: size.width * t, y: y)
            }
        }
    }

    static let sparkles: [(CGFloat, CGFloat, CGFloat)] = [
        (0.12, 0.2, 16), (0.88, 0.16, 22), (0.08, 0.62, 12), (0.92, 0.55, 14),
        (0.2, 0.86, 18), (0.8, 0.88, 12), (0.5, 0.12, 10), (0.66, 0.72, 9),
    ]

    static let confetti: [(CGFloat, CGFloat, Double)] = [
        (0.08, 0.08, 20), (0.22, 0.14, -30), (0.38, 0.05, 45), (0.62, 0.09, -15), (0.78, 0.16, 60),
        (0.93, 0.06, -45), (0.05, 0.4, 30), (0.95, 0.36, -20), (0.1, 0.78, 50), (0.9, 0.82, -60),
        (0.3, 0.93, 15), (0.7, 0.95, -35), (0.5, 0.18, 70), (0.86, 0.62, 10),
    ]
}

struct LogoMark: View {
    let profile: BusinessProfile
    let logo: UIImage?
    let size: CGFloat
    let fill: Color
    let textColor: Color

    var body: some View {
        ZStack {
            if let logo {
                Image(uiImage: logo).resizable().scaledToFill()
            } else {
                Circle().fill(fill)
                Text(profile.name.initials)
                    .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
                    .foregroundStyle(textColor)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(.white.opacity(logo == nil ? 0 : 0.8), lineWidth: 1.5))
    }
}

private struct OfferSeal: View {
    let text: String
    let diameter: CGFloat
    let colors: DesignColors

    var body: some View {
        ZStack {
            Circle().fill(colors.badge)
            Circle()
                .strokeBorder(colors.badgeText.opacity(0.45), style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                .padding(diameter * 0.05)
            Text(text)
                .font(.system(size: diameter * 0.24, weight: .black))
                .foregroundStyle(colors.badgeText)
                .multilineTextAlignment(.center)
                .lineLimit(3)
                .minimumScaleFactor(0.35)
                .padding(diameter * 0.16)
        }
        .frame(width: diameter, height: diameter)
        .rotationEffect(.degrees(-8))
    }
}

private struct SpotlightPhoto: View {
    let photo: UIImage?
    let category: BusinessCategory
    let colors: DesignColors

    var body: some View {
        if let photo {
            Image(uiImage: photo).resizable().scaledToFill()
        } else {
            ZStack {
                LinearGradient(colors: colors.background.reversed(), startPoint: .top, endPoint: .bottom)
                    .brightness(-0.08)
                Image(systemName: category.symbol)
                    .font(.system(size: 90, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.35))
            }
        }
    }
}

private struct PriceRow: View {
    let item: Product
    let currency: String
    let fontSize: CGFloat
    let colors: DesignColors

    var body: some View {
        HStack(alignment: .lastTextBaseline, spacing: 6) {
            VStack(alignment: .leading, spacing: 0) {
                Text(item.name)
                    .font(.system(size: fontSize, weight: .semibold))
                    .foregroundStyle(colors.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if let detail = item.detailText {
                    Text(detail)
                        .font(.system(size: fontSize * 0.72))
                        .foregroundStyle(colors.secondaryText)
                }
            }
            LeaderLine()
                .stroke(colors.text.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [2, 3]))
                .frame(height: 1)
                .frame(minWidth: 12)
            Text(item.price.money(currency))
                .font(.system(size: fontSize, weight: .bold))
                .foregroundStyle(colors.text)
                .monospacedDigit()
                .lineLimit(1)
                .fixedSize()
        }
    }
}

private struct LeaderLine: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return path
    }
}

struct RibbonShape: Shape {
    func path(in rect: CGRect) -> Path {
        let notch = rect.height * 0.35
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - notch, y: rect.midY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX + notch, y: rect.midY))
        path.closeSubpath()
        return path
    }
}

// MARK: - Scaled previews

/// Shows a design scaled to fit the available width (and an optional max height).
struct FittedDesign: View {
    let context: DesignContext
    var maxHeight: CGFloat = .infinity
    var cornerRadius: CGFloat = 12

    var body: some View {
        let size = context.campaign.format.canvasSize
        let ratio = size.width / size.height
        Color.clear
            .aspectRatio(ratio, contentMode: .fit)
            // Capping the width (not the height) keeps the frame exactly the design's shape.
            .frame(maxWidth: maxHeight.isFinite ? maxHeight * ratio : .infinity)
            .overlay(alignment: .topLeading) {
                GeometryReader { proxy in
                    DesignCanvas(context: context)
                        .scaleEffect(proxy.size.width / size.width, anchor: .topLeading)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 6, y: 3)
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(context.campaign.format.title) design preview: \(context.campaign.headline) \(context.campaign.offerText)")
    }
}

/// A fixed-height thumbnail for lists.
struct DesignThumbnail: View {
    let context: DesignContext
    let height: CGFloat

    var body: some View {
        let size = context.campaign.format.canvasSize
        let scale = height / size.height
        DesignCanvas(context: context)
            .scaleEffect(scale, anchor: .topLeading)
            .frame(width: size.width * scale, height: height, alignment: .topLeading)
            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.primary.opacity(0.08)))
            .accessibilityHidden(true)
    }
}

// MARK: - Export

@MainActor
enum DesignExporter {
    /// Renders at full print/social resolution (e.g. 1080 px wide posts, 3600×1200 hoardings).
    static func image(_ context: DesignContext) -> UIImage? {
        let renderer = ImageRenderer(content: DesignCanvas(context: context))
        renderer.scale = context.campaign.format.exportScale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    static func pngFile(_ context: DesignContext) -> URL? {
        guard let image = image(context), let data = image.pngData() else { return nil }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("exports", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let base = context.campaign.title.isEmpty ? context.campaign.format.title : context.campaign.title
        let safe = base.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let pixels = context.campaign.format.exportPixelSize
        let url = directory.appendingPathComponent("\(safe.isEmpty ? "design" : safe)-\(Int(pixels.width))x\(Int(pixels.height)).png")
        do {
            try data.write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }
}
