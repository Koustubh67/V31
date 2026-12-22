import Foundation

/// Four looks that work for any festival, each coloured and decorated for that festival:
/// a greeting card, a festive offer, a photo frame and a minimal wish.
enum FestivalTemplates {
    struct Style {
        let key: String
        let title: String
        let build: (TemplateContext, Festival) -> (background: DesignBackground, layers: [DesignLayer])

        func template(for festival: Festival) -> DesignTemplate {
            DesignTemplate(id: "festival.\(festival.id).\(key)", category: .festival, title: title, festivalId: festival.id) { ctx in
                build(ctx, festival)
            }
        }
    }

    static let styles: [Style] = [greeting, offer, photoFrame, minimal]

    private static func palette(_ festival: Festival) -> (first: String, second: String, accent: String) {
        let colors = festival.colors
        return (colors[0], colors.count > 1 ? colors[1] : colors[0], colors.count > 2 ? colors[2] : "#FFFFFF")
    }

    // MARK: Greeting card

    static let greeting = Style(key: "greeting", title: "Greeting") { ctx, festival in
        let (first, second, accent) = palette(festival)
        let backgrounds = [first, second]
        let headline = HexColor.readable(accent, on: backgrounds)
        let body = HexColor.readable("#FFFFFF", on: backgrounds, minimum: 4)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        let frameColor = HexColor.withAlpha(headline, 0.85)
        c.shape(.rectangle, Box(W / 2, H / 2, W - 60, H - 60), fill: nil, stroke: frameColor, strokeWidth: 5, radius: 26, locked: true)
        c.shape(.rectangle, Box(W / 2, H / 2, W - 96, H - 96), fill: nil, stroke: HexColor.withAlpha(headline, 0.4), strokeWidth: 2,
                radius: 18, locked: true)
        if ctx.isWide {
            c.sticker(festival.emoji, 170, H / 2, 190)
            c.text(ctx.t(festival.greetingKey), Box(600, 130, 640, 150), size: 96, color: headline, style: .elegant, shadow: true)
            c.text(ctx.t("wishesFrom", name: ctx.businessName), Box(600, 240, 640, 56), size: 34, color: body, style: .body)
            if let second = festival.stickers.dropFirst().first { c.sticker(second, 940, 70, 70, rotation: 12) }
        } else {
            let corners = Array(festival.stickers.prefix(2))
            if let first = corners.first { c.sticker(first, 130, H - 130, 96, rotation: 10) }
            if let last = corners.last { c.sticker(last, W - 130, H - 130, 96, rotation: -12) }
            var column = ColumnLayout()
            column.add(260, grow: 1)
            column.add(330, grow: 1.6)
            column.add(6)
            column.add(120, gapAfter: 0)
            let b = column.resolve(top: 170, bottom: H - 160, x: W / 2, width: 780, gap: 34)
            c.sticker(festival.emoji, W / 2, b[0].y, min(b[0].h, 300))
            c.text(ctx.t(festival.greetingKey), b[1], size: 150, color: headline, style: .elegant, shadow: true)
            c.shape(.rectangle, b[2].with(w: 200), fill: headline, locked: true)
            c.text(ctx.t("wishesFrom", name: ctx.businessName), b[3], size: 50, color: body, style: .body)
            c.logo(W / 2, H - 108, 84, ring: headline)
        }
        return (.gradient(first, second, angle: 170), c.layers)
    }

    // MARK: Festive offer

    static let offer = Style(key: "offer", title: "Festive offer") { ctx, festival in
        let (first, second, accent) = palette(festival)
        let headline = HexColor.readable("#FFFFFF", on: [first], minimum: 4)
        let small = HexColor.readable(accent, on: [first])
        let badgeText = HexColor.contrasting(accent)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        c.shape(.ellipse, Box(W * 0.95, H * 0.08, 560, 560), fill: HexColor.withAlpha(second, 0.55), locked: true)
        c.shape(.ellipse, Box(W * 0.02, H * 0.95, 480, 480), fill: HexColor.withAlpha(second, 0.45), locked: true)
        if ctx.isWide {
            c.text(ctx.t(festival.greetingKey), Box(330, 60, 560, 56), size: 38, color: small, style: .elegant)
            c.text(ctx.t("festiveSale"), Box(330, 150, 600, 120), size: 100, color: headline, style: .display, shadow: true)
            c.text(ctx.t("onAllItems"), Box(330, 225, 560, 40), size: 30, color: headline, style: .bold)
            if let contact = ctx.contactLine {
                c.text(contact, Box(330, 285, 600, 40), size: 24, color: headline, style: .body)
            } else {
                c.text(ctx.businessName, Box(330, 285, 600, 40), size: 28, color: headline, style: .bold)
            }
            c.discountBadge(30, Box(800, H / 2, 250, 250), fill: accent, color: badgeText)
            c.sticker(festival.emoji, 940, 60, 80, rotation: 10)
        } else {
            var column = ColumnLayout()
            column.add(90)
            column.add(250, grow: 1.3)
            column.add(320, grow: 1.2)
            column.add(64)
            column.add(120, gapAfter: 0)
            let b = column.resolve(top: 80, bottom: H - 60, x: W / 2, width: 860, gap: 28)
            c.text(ctx.t(festival.greetingKey), b[0], size: 68, color: small, style: .elegant)
            c.text(ctx.t("festiveSale"), b[1], size: 180, color: headline, style: .display, shadow: true)
            let size = min(b[2].h, 360)
            c.discountBadge(30, Box(W / 2, b[2].y, size, size), fill: accent, color: badgeText)
            c.sticker(festival.stickers.first ?? festival.emoji, W / 2 - size * 0.62, b[2].y + size * 0.2, 120, rotation: -12)
            c.sticker(festival.stickers.dropFirst().first ?? "✨", W / 2 + size * 0.62, b[2].y - size * 0.25, 100, rotation: 12)
            c.text(ctx.t("onAllItems"), b[3], size: 46, color: headline, style: .bold)
            c.footer(b[4], nameColor: headline, detailColor: headline, nameSize: 42)
        }
        return (.solid(first), c.layers)
    }

    // MARK: Photo frame

    static let photoFrame = Style(key: "frame", title: "Photo frame") { ctx, festival in
        let (first, _, accent) = palette(festival)
        let paper = HexColor.shade(accent, 0.86)
        let ink = HexColor.readable(first, on: [paper], minimum: 4.5)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.arch, Box(200, H / 2 + 6, 270, 300), fill: first, locked: true)
            c.photo(Box(200, H / 2 + 14, 230, 270), mask: .arch)
            c.sticker(festival.emoji, 330, 70, 80, rotation: 12)
            c.text(ctx.t(festival.greetingKey), Box(660, 120, 560, 140), size: 90, color: ink, style: .display)
            c.footer(Box(660, 250, 560, 90), nameColor: ink, detailColor: "#44403C", nameSize: 34)
        } else {
            var column = ColumnLayout()
            column.add(600, grow: 2)
            column.add(220, grow: 1)
            column.add(120, gapAfter: 0)
            let b = column.resolve(top: 80, bottom: H - 70, x: W / 2, width: 860, gap: 34)
            let archHeight = b[0].h
            let archWidth = min(660, archHeight * 0.85)
            c.shape(.arch, Box(W / 2, b[0].y, archWidth, archHeight), fill: first, shadow: true, locked: true)
            c.photo(Box(W / 2, b[0].y + 14, archWidth - 44, archHeight - 44), mask: .arch)
            let stickers = Array(festival.stickers.prefix(3))
            if stickers.count > 0 { c.sticker(stickers[0], W / 2 - archWidth / 2 - 10, b[0].bottom - 60, 120, rotation: -10) }
            if stickers.count > 1 { c.sticker(stickers[1], W / 2 + archWidth / 2 + 10, b[0].top + 90, 100, rotation: 12) }
            if stickers.count > 2 { c.sticker(stickers[2], W / 2 + archWidth / 2 - 10, b[0].bottom - 40, 90, rotation: 8) }
            c.text(ctx.t(festival.greetingKey), b[1], size: 140, color: ink, style: .display)
            c.footer(b[2], nameColor: ink, detailColor: "#44403C", nameSize: 46)
        }
        return (.solid(paper), c.layers)
    }

    // MARK: Minimal

    static let minimal = Style(key: "minimal", title: "Minimal wish") { ctx, festival in
        let (first, second, _) = palette(festival)
        let paper = "#FFFDF8"
        let ink = HexColor.readable(first, on: [paper], minimum: 4.5)
        let line = HexColor.readable(second, on: [paper], minimum: 2)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.sticker(festival.emoji, 170, H / 2, 210)
            c.text(ctx.t(festival.greetingKey), Box(620, 120, 620, 140), size: 96, color: ink, style: .elegant)
            c.shape(.rectangle, Box(620, 205, 140, 4), fill: line, locked: true)
            c.text(ctx.businessName, Box(620, 260, 620, 56), size: 38, color: ink, style: .bold, spacing: 2)
        } else {
            var column = ColumnLayout()
            column.add(380, grow: 1.2)
            column.add(300, grow: 1.4)
            column.add(5)
            column.add(90)
            column.add(60, gapAfter: 0)
            let b = column.resolve(top: 110, bottom: H - 100, x: W / 2, width: 820, gap: 36)
            c.sticker(festival.emoji, W / 2, b[0].y, min(b[0].h, 420))
            c.text(ctx.t(festival.greetingKey), b[1], size: 150, color: ink, style: .elegant)
            c.shape(.rectangle, b[2].with(w: 160), fill: line, locked: true)
            c.text(ctx.businessName, b[3], size: 52, color: ink, style: .bold, spacing: 2)
            if let contact = ctx.contactLine {
                c.text(contact, b[4], size: 30, color: "#57534E", style: .body)
            }
        }
        return (.solid(paper), c.layers)
    }
}
