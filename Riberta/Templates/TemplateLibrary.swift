import Foundation

/// Every ready-made design. Each template lays itself out for whichever size is picked (square,
/// portrait, story, A4 or banner), writes its text in the chosen language and fills in the
/// business's name, phone, address, colour and logo.
enum TemplateLibrary {
    static let generic: [DesignTemplate] = [
        megaSale, bigSaleStripe, clearance, buyOneGetOne,
        newArrivalsArch, justLaunched,
        grandOpening, nowOpen,
        todaysSpecial, menuBoard,
        bestSeller,
        freeDelivery,
        hiring,
        holidayNotice, comingSoon,
        thankYou,
    ]

    static func templates(in category: TemplateCategory) -> [DesignTemplate] {
        category == .festival ? [] : generic.filter { $0.category == category }
    }

    static func templates(for festival: Festival) -> [DesignTemplate] {
        FestivalTemplates.styles.map { $0.template(for: festival) }
    }

    static func template(id: String?) -> DesignTemplate? {
        guard let id else { return nil }
        if let match = generic.first(where: { $0.id == id }) { return match }
        // "festival.<festivalId>.<style>"
        let parts = id.split(separator: ".").map(String.init)
        guard parts.count == 3, parts[0] == "festival", let festival = Festivals.festival(parts[1]),
              let style = FestivalTemplates.styles.first(where: { $0.key == parts[2] }) else { return nil }
        return style.template(for: festival)
    }

    /// A blank canvas.
    static func blank(format: DesignFormat, language: String) -> Design {
        Design(name: "Untitled \(format.title.lowercased())", format: format, background: .solid("#FFFFFF"), language: language)
    }

    // MARK: - Sale

    static let megaSale = DesignTemplate(id: "sale.mega", category: .sale, title: "Mega sale", festivalId: nil) { ctx in
        let accent = ctx.accent
        let deep = HexColor.shade(accent, -0.5)
        let ink = HexColor.readable("#FFFFFF", on: [accent, deep])
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        c.shape(.ellipse, Box(W * 0.92, H * 0.06, 520, 520), fill: "#FFFFFF1F", locked: true)
        c.shape(.ellipse, Box(W * 0.04, H * 0.96, 440, 440), fill: "#FFFFFF14", locked: true)
        if ctx.isWide {
            c.text(ctx.businessName, Box(330, 50, 560, 46), size: 30, color: ink, style: .bold)
            c.text(ctx.t("megaSale"), Box(330, 135, 600, 120), size: 110, color: ink, style: .display, shadow: true)
            c.pill(ctx.t("limitedTime"), Box(330, 228, 360, 48), size: 26, fill: "#FACC15", color: "#111827")
            if let contact = ctx.contactLine {
                c.text(contact, Box(330, 290, 600, 36), size: 22, color: ink, style: .body)
            }
            c.discountBadge(50, Box(800, H / 2, 260, 260), fill: "#FACC15", color: "#111827")
        } else {
            var column = ColumnLayout()
            column.add(56)
            column.add(250, grow: 1)
            column.add(320, grow: 1.2)
            column.add(64)
            column.add(78)
            column.add(110, gapAfter: 0)
            let b = column.resolve(top: 70, bottom: H - 60, x: W / 2, width: 860, gap: 26)
            c.logo(W / 2, b[0].y - 4, 84, ring: ink)
            c.text(ctx.t("megaSale"), b[1], size: 190, color: ink, style: .display, shadow: true)
            let size = min(b[2].h, 470)
            c.discountBadge(50, Box(W / 2, b[2].y, size, size), fill: "#FACC15", color: "#111827")
            c.text(ctx.t("onAllItems"), b[3], size: 46, color: ink, style: .bold)
            c.pill(ctx.t("limitedTime"), b[4].with(w: 560), size: 36, fill: "#FFFFFF", color: deep)
            c.footer(b[5], nameColor: ink, detailColor: ink, nameSize: 44)
        }
        return (.gradient(accent, deep, angle: 160), c.layers)
    }

    static let bigSaleStripe = DesignTemplate(id: "sale.stripe", category: .sale, title: "Big sale", festivalId: nil) { ctx in
        let accent = ctx.accent
        let cream = "#FFF7ED", ink = "#111827"
        let onAccent = HexColor.contrasting(accent)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.rectangle, Box(200, H / 2, 470, H + 220), fill: accent, rotation: 8, locked: true)
            c.text(ctx.t("bigSale"), Box(215, H / 2, 380, 220), size: 120, color: onAccent, style: .display)
            c.pill(ctx.t("flatOff", n: 50), Box(730, 95, 400, 72), size: 40, fill: ink, color: "#FFFFFF")
            c.text(ctx.t("onSelectedItems"), Box(730, 160, 440, 44), size: 30, color: ink, style: .bold)
            c.footer(Box(730, 250, 460, 100), nameColor: ink, detailColor: "#4B5563", nameSize: 32)
        } else {
            let bandY = H * 0.33
            c.shape(.rectangle, Box(W / 2, bandY, 1500, max(260, H * 0.24)), fill: accent, rotation: -8, locked: true)
            c.shape(.rectangle, Box(W / 2, bandY + max(260, H * 0.24) * 0.58, 1500, 16), fill: ink, rotation: -8, locked: true)
            c.text(ctx.t("bigSale"), Box(W / 2, bandY, 860, max(220, H * 0.2)), size: 200, color: onAccent,
                   style: .display, rotation: -8)
            c.pill(ctx.t("flatOff", n: 50), Box(W / 2, H * 0.645, 620, 110), size: 60, fill: ink, color: "#FFFFFF")
            c.text(ctx.t("onSelectedItems"), Box(W / 2, H * 0.735, 820, 64), size: 42, color: ink, style: .bold)
            c.sticker("🛍️", 105, H * 0.645, 120, rotation: -12)
            c.footer(Box(W / 2, H * 0.87, 860, 130), nameColor: ink, detailColor: "#4B5563", nameSize: 40)
        }
        return (.solid(cream), c.layers)
    }

    static let clearance = DesignTemplate(id: "sale.clearance", category: .sale, title: "Clearance", festivalId: nil) { ctx in
        let yellow = "#FACC15"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.text(ctx.t("upToOff", n: 70), Box(300, H / 2, 540, 260), size: 120, color: yellow, style: .display)
            c.shape(.rectangle, Box(600, H / 2, 6, 230), fill: yellow, locked: true)
            c.text(ctx.t("clearanceSale"), Box(800, 90, 360, 70), size: 46, color: "#FFFFFF", style: .display, spacing: 3)
            c.text(ctx.t("thisWeekOnly"), Box(800, 150, 360, 40), size: 28, color: "#A1A1AA", style: .body)
            c.footer(Box(800, 245, 360, 100), nameColor: "#FFFFFF", detailColor: "#A1A1AA", nameSize: 30)
        } else {
            var column = ColumnLayout()
            column.add(420, grow: 2)
            column.add(8)
            column.add(100)
            column.add(56)
            column.add(120, gapAfter: 0)
            let b = column.resolve(top: 90, bottom: H - 70, x: W / 2, width: 860, gap: 30)
            c.text(ctx.t("upToOff", n: 70), b[0], size: 210, color: yellow, style: .display)
            c.shape(.rectangle, b[1].with(w: 220), fill: yellow, locked: true)
            c.text(ctx.t("clearanceSale"), b[2], size: 76, color: "#FFFFFF", style: .display, spacing: 6)
            c.text(ctx.t("thisWeekOnly"), b[3], size: 40, color: "#A1A1AA", style: .body)
            c.footer(b[4], nameColor: yellow, detailColor: "#E4E4E7", nameSize: 40)
        }
        return (.solid("#0A0A0A"), c.layers)
    }

    static let buyOneGetOne = DesignTemplate(id: "sale.bogo", category: .sale, title: "Buy 1 get 1", festivalId: nil) { ctx in
        let from = "#1D4ED8", to = "#7C3AED"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.ribbon, Box(240, 70, 400, 74), fill: "#FACC15", locked: true)
            c.text(ctx.t("specialOffer"), Box(240, 70, 330, 56), size: 34, color: "#111827", style: .bold)
            c.text(ctx.t("buyOneGetOne"), Box(330, 190, 600, 150), size: 84, color: "#FFFFFF", style: .display, shadow: true)
            c.sticker("🛍️", 760, 150, 170, rotation: -10)
            c.sticker("🏷️", 900, 120, 110, rotation: 18)
            c.footer(Box(830, 270, 300, 80), nameColor: "#FFFFFF", detailColor: "#E0E7FF", nameSize: 28)
        } else {
            var column = ColumnLayout()
            column.add(96)
            column.add(470, grow: 2)
            column.add(200, grow: 1)
            column.add(84)
            column.add(120, gapAfter: 0)
            let b = column.resolve(top: 80, bottom: H - 60, x: W / 2, width: 860, gap: 30)
            c.shape(.ribbon, b[0].with(w: 600), fill: "#FACC15", locked: true)
            c.text(ctx.t("specialOffer"), b[0].with(w: 480, h: b[0].h * 0.8), size: 46, color: "#111827", style: .bold)
            c.text(ctx.t("buyOneGetOne"), b[1], size: 170, color: "#FFFFFF", style: .display, shadow: true)
            c.sticker("🛍️", W * 0.38, b[2].y, min(b[2].h, 220), rotation: -10)
            c.sticker("🏷️", W * 0.64, b[2].y, min(b[2].h, 220) * 0.75, rotation: 16)
            c.pill(ctx.t("todayOnly"), b[3].with(w: 420), size: 40, fill: "#FFFFFF", color: from)
            c.footer(b[4], nameColor: "#FFFFFF", detailColor: "#E0E7FF", nameSize: 42)
        }
        return (.gradient(from, to, angle: 140), c.layers)
    }

    // MARK: - New arrivals

    static let newArrivalsArch = DesignTemplate(id: "new.arch", category: .newArrival, title: "New arrivals", festivalId: nil) { ctx in
        let beige = "#F5EFE6", brown = "#3F2E20", tan = "#B08968"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.arch, Box(205, H / 2 + 12, 250, 290), fill: "#E8D5C4", locked: true)
            c.photo(Box(190, H / 2, 250, 290), mask: .arch, stroke: tan, strokeWidth: 5)
            c.text(ctx.t("newArrivals"), Box(650, 88, 560, 90), size: 76, color: brown, style: .elegant)
            c.text(ctx.t("newCollection"), Box(650, 162, 560, 48), size: 40, color: tan, style: .handwritten)
            c.pill(ctx.t("visitToday"), Box(530, 240, 300, 52), size: 26, fill: brown, color: "#FFFFFF")
            c.text(ctx.businessName, Box(820, 240, 300, 60), size: 30, color: brown, style: .bold)
        } else {
            var column = ColumnLayout()
            column.add(560, grow: 2)
            column.add(130)
            column.add(70)
            column.add(80)
            column.add(110, gapAfter: 0)
            let b = column.resolve(top: 70, bottom: H - 60, x: W / 2, width: 860, gap: 26)
            let archHeight = b[0].h
            let archWidth = min(600, archHeight * 0.82)
            c.shape(.arch, Box(W / 2 + 22, b[0].y + 22, archWidth, archHeight), fill: "#E8D5C4", locked: true)
            c.photo(Box(W / 2, b[0].y, archWidth, archHeight), mask: .arch, stroke: tan, strokeWidth: 8)
            c.text(ctx.t("newArrivals"), b[1], size: 112, color: brown, style: .elegant)
            c.text(ctx.t("newCollection"), b[2], size: 56, color: tan, style: .handwritten)
            c.pill(ctx.t("visitToday"), b[3].with(w: 440), size: 38, fill: brown, color: "#FFFFFF")
            c.footer(b[4], nameColor: brown, detailColor: "#6B5B4E", nameSize: 40)
        }
        return (.solid(beige), c.layers)
    }

    static let justLaunched = DesignTemplate(id: "product.launch", category: .newArrival, title: "Just launched", festivalId: nil) { ctx in
        let accent = ctx.accent
        let ink = HexColor.contrasting(accent)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.photo(Box(250, H / 2, 500, H))
            c.text(ctx.t("justLaunched"), Box(750, 70, 440, 80), size: 60, color: ink, style: .display)
            c.text(ctx.t("startingAt"), Box(670, 140, 280, 40), size: 28, color: ink, style: .body, align: .leading)
            c.text(ctx.price(499), Box(870, 140, 200, 60), size: 54, color: "#FACC15", style: .display, align: .trailing)
            c.pill(ctx.t("orderNow"), Box(650, 230, 240, 54), size: 28, fill: "#FFFFFF", color: HexColor.shade(accent, -0.3))
            c.text(ctx.businessName, Box(870, 230, 220, 60), size: 26, color: ink, style: .bold)
        } else {
            let photoHeight = H * (H < 1100 ? 0.47 : 0.56)
            c.photo(Box(W / 2, photoHeight / 2, W, photoHeight))
            c.shape(.rectangle, Box(W / 2, photoHeight, W, 14), fill: "#FACC15", locked: true)
            var column = ColumnLayout()
            column.add(110)
            column.add(50)
            column.add(110)
            column.add(84)
            column.add(100, gapAfter: 0)
            let b = column.resolve(top: photoHeight + 50, bottom: H - 50, x: W / 2, width: 860, gap: 18)
            c.text(ctx.t("justLaunched"), b[0], size: 96, color: ink, style: .display)
            c.text(ctx.t("startingAt"), b[1], size: 38, color: ink, style: .body)
            c.text(ctx.price(499), b[2], size: 110, color: "#FACC15", style: .display, shadow: true)
            c.pill(ctx.t("orderNow"), b[3].with(w: 380), size: 40, fill: "#FFFFFF", color: HexColor.shade(accent, -0.3))
            c.footer(b[4], nameColor: ink, detailColor: ink, nameSize: 36)
        }
        return (.solid(accent), c.layers)
    }

    // MARK: - Opening

    static let grandOpening = DesignTemplate(id: "opening.grand", category: .opening, title: "Grand opening", festivalId: nil) { ctx in
        let gold = "#FCD34D"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.sticker("🎈", 60, 90, 100, rotation: -12)
            c.sticker("🎉", 955, 292, 70, rotation: 12)
            c.text(ctx.t("youAreInvited"), Box(330, 60, 520, 50), size: 38, color: gold, style: .handwritten)
            c.text(ctx.t("grandOpening"), Box(330, 160, 560, 150), size: 96, color: "#FFFFFF", style: .display)
            c.text(ctx.businessName, Box(330, 275, 560, 60), size: 42, color: gold, style: .elegant)
            c.pill(ctx.t("flatOff", n: 20), Box(790, 110, 300, 60), size: 32, fill: gold, color: "#1E1B4B")
            c.text(ctx.t("openingOffer"), Box(790, 50, 300, 40), size: 26, color: "#FFFFFF", style: .bold)
            if let contact = ctx.contactLine {
                c.text(contact, Box(790, 200, 330, 110), size: 26, color: "#E0E7FF", style: .body)
            }
        } else {
            c.sticker("🎈", 90, H - 90, 110, rotation: 10)
            c.sticker("🎉", W - 90, H - 90, 110, rotation: -12)
            var column = ColumnLayout()
            column.add(70)
            column.add(300, grow: 1.6)
            column.add(130, grow: 0.4)
            column.add(56)
            column.add(90)
            column.add(70, gapAfter: 0)
            let b = column.resolve(top: 150, bottom: H - 130, x: W / 2, width: 840, gap: 26)
            c.text(ctx.t("youAreInvited"), b[0], size: 56, color: gold, style: .handwritten)
            c.text(ctx.t("grandOpening"), b[1], size: 180, color: "#FFFFFF", style: .display, shadow: true)
            c.text(ctx.businessName, b[2], size: 84, color: gold, style: .elegant)
            c.text(ctx.t("openingOffer"), b[3], size: 40, color: "#FFFFFF", style: .bold)
            c.pill(ctx.t("flatOff", n: 20), b[4].with(w: 520), size: 48, fill: gold, color: "#1E1B4B")
            if let contact = ctx.contactLine {
                c.text(contact, b[5], size: 32, color: "#E0E7FF", style: .body)
            }
            c.logo(W / 2, b[0].top - 70, 100, ring: gold)
        }
        return (.gradient("#4C1D95", "#1E1B4B", angle: 180), c.layers)
    }

    static let nowOpen = DesignTemplate(id: "opening.now", category: .opening, title: "Now open", festivalId: nil) { ctx in
        let accent = ctx.accent
        let tint = HexColor.shade(accent, 0.88)
        let ink = "#111827"
        let onAccent = HexColor.contrasting(accent)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.ellipse, Box(190, H / 2, 280, 280), fill: accent, shadow: true)
            c.text(ctx.t("nowOpen"), Box(190, H / 2, 230, 150), size: 60, color: onAccent, style: .handwritten, rotation: -6)
            c.text(ctx.businessName, Box(640, 100, 560, 90), size: 66, color: ink, style: .display)
            if let contact = ctx.contactLine {
                c.text(contact, Box(640, 175, 560, 50), size: 28, color: "#4B5563", style: .body)
            }
            c.pill(ctx.t("visitToday"), Box(640, 260, 320, 60), size: 30, fill: accent, color: onAccent)
        } else {
            var column = ColumnLayout()
            column.add(560, grow: 1.5)
            column.add(160, grow: 0.5)
            column.add(70)
            column.add(90, gapAfter: 0)
            let b = column.resolve(top: 70, bottom: H - 80, x: W / 2, width: 860, gap: 30)
            let size = min(b[0].h, 620)
            c.shape(.ellipse, Box(W / 2, b[0].y, size, size), fill: accent, shadow: true)
            c.shape(.ellipse, Box(W / 2, b[0].y, size * 0.86, size * 0.86), fill: nil, stroke: "#FFFFFF80", strokeWidth: 4, locked: true)
            c.text(ctx.t("nowOpen"), Box(W / 2, b[0].y, size * 0.74, size * 0.5), size: 150, color: onAccent,
                   style: .handwritten, rotation: -6)
            c.text(ctx.businessName, b[1], size: 96, color: ink, style: .display)
            if let contact = ctx.contactLine {
                c.text(contact, b[2], size: 36, color: "#4B5563", style: .body)
            }
            c.pill(ctx.t("visitToday"), b[3].with(w: 460), size: 42, fill: accent, color: onAccent)
        }
        return (.solid(tint), c.layers)
    }

    // MARK: - Food

    static let todaysSpecial = DesignTemplate(id: "food.special", category: .food, title: "Today's special", festivalId: nil) { ctx in
        let amber = "#F59E0B"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.photo(Box(190, H / 2, 270, 270), mask: .ellipse, stroke: amber, strokeWidth: 8)
            c.text(ctx.businessName, Box(620, 36, 520, 34), size: 24, color: "#D6D3D1", style: .bold, spacing: 2)
            c.text(ctx.t("todaysSpecial"), Box(620, 90, 520, 70), size: 58, color: amber, style: .display)
            c.text(ctx.t("itemName"), Box(620, 152, 520, 50), size: 40, color: "#FFFFFF", style: .elegant)
            c.text(ctx.price(199), Box(620, 210, 300, 56), size: 50, color: "#FFFFFF", style: .display)
            c.pill(ctx.t("orderOnWhatsApp"), Box(620, 280, 400, 52), size: 28, fill: "#16A34A", color: "#FFFFFF")
        } else {
            var column = ColumnLayout()
            column.add(130)
            column.add(560, grow: 2)
            column.add(90)
            column.add(84)
            column.add(100, gapAfter: 0)
            let b = column.resolve(top: 80, bottom: H - 60, x: W / 2, width: 860, gap: 24)
            c.text(ctx.t("todaysSpecial"), b[0], size: 120, color: amber, style: .display)
            let size = min(b[1].h, 600)
            c.photo(Box(W / 2, b[1].y, size, size), mask: .ellipse, stroke: amber, strokeWidth: 12, shadow: true)
            let badge = size * 0.36
            c.shape(.burst, Box(W / 2 + size * 0.38, b[1].y + size * 0.32, badge, badge), fill: "#DC2626", rotation: 8, shadow: true)
            c.text(ctx.price(199), Box(W / 2 + size * 0.38, b[1].y + size * 0.32, badge * 0.72, badge * 0.4), size: badge * 0.3,
                   color: "#FFFFFF", style: .display, rotation: 8)
            c.text(ctx.t("itemName"), b[2], size: 70, color: "#FFFFFF", style: .elegant)
            c.pill(ctx.t("orderOnWhatsApp"), b[3].with(w: 560), size: 38, fill: "#16A34A", color: "#FFFFFF")
            c.footer(b[4], nameColor: "#D6D3D1", detailColor: "#D6D3D1", nameSize: 36)
        }
        return (.solid("#1C1917"), c.layers)
    }

    static let menuBoard = DesignTemplate(id: "food.menu", category: .food, title: "Menu board", festivalId: nil) { ctx in
        let chalk = "#F5F5F4", board = "#1F2E27", gold = "#FCD34D"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        let prices = [99, 149, 199, 249, 299, 349]
        if ctx.isWide {
            c.shape(.rectangle, Box(W / 2, H / 2, W - 40, H - 40), fill: nil, stroke: chalk, strokeWidth: 3, radius: 16, locked: true)
            c.text(ctx.t("menu"), Box(200, 120, 300, 110), size: 90, color: chalk, style: .fun, font: "Chalkduster")
            c.text(ctx.businessName, Box(200, 215, 300, 60), size: 32, color: gold, style: .bold)
            for row in 0..<4 {
                let y = 70 + Double(row) * 62
                c.text(ctx.t("itemName"), Box(560, y, 300, 50), size: 32, color: chalk, style: .body, align: .leading)
                c.text(ctx.price(prices[row]), Box(850, y, 160, 50), size: 32, color: gold, style: .bold, align: .trailing)
            }
        } else {
            c.shape(.rectangle, Box(W / 2, H / 2, W - 70, H - 70), fill: nil, stroke: chalk, strokeWidth: 4, radius: 22, locked: true)
            var column = ColumnLayout()
            column.add(150)
            column.add(64)
            column.add(480, grow: 2)
            column.add(60, gapAfter: 0)
            let b = column.resolve(top: 90, bottom: H - 90, x: W / 2, width: 800, gap: 30)
            c.text(ctx.t("menu"), b[0], size: 130, color: chalk, style: .fun, font: "Chalkduster")
            c.text(ctx.businessName, b[1], size: 44, color: gold, style: .bold)
            let rows = ctx.format == .square ? 5 : 6
            let rowHeight = b[2].h / Double(rows)
            for row in 0..<rows {
                let y = b[2].top + rowHeight * (Double(row) + 0.5)
                c.text(ctx.t("itemName"), Box(W / 2 - 110, y, 560, min(rowHeight * 0.8, 80)), size: 46, color: chalk,
                       style: .body, align: .leading)
                c.text(ctx.price(prices[row]), Box(W / 2 + 290, y, 200, min(rowHeight * 0.8, 80)), size: 46, color: gold,
                       style: .bold, align: .trailing)
            }
            if let contact = ctx.contactLine {
                c.text(contact, b[3], size: 30, color: chalk, style: .body)
            }
        }
        return (.solid(board), c.layers)
    }

    // MARK: - Product

    static let bestSeller = DesignTemplate(id: "product.bestseller", category: .product, title: "Best seller", festivalId: nil) { ctx in
        let accent = ctx.accent
        let onAccent = HexColor.contrasting(accent)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.ellipse, Box(220, H / 2, 300, 300), fill: HexColor.withAlpha(accent, 0.18), locked: true)
            c.photo(Box(220, H / 2, 260, 250), radius: 24, shadow: true)
            c.shape(.ribbon, Box(640, 70, 330, 64), fill: accent, locked: true)
            c.text(ctx.t("bestSeller"), Box(640, 70, 260, 48), size: 32, color: onAccent, style: .bold)
            c.text(ctx.t("startingAt"), Box(560, 150, 220, 40), size: 28, color: "#374151", style: .body)
            c.text(ctx.price(499), Box(760, 150, 200, 64), size: 56, color: "#111827", style: .display)
            c.pill(ctx.t("shopNow"), Box(560, 250, 240, 56), size: 28, fill: "#111827", color: "#FFFFFF")
            c.text(ctx.businessName, Box(820, 250, 260, 60), size: 26, color: "#111827", style: .bold)
        } else {
            var column = ColumnLayout()
            column.add(620, grow: 2)
            column.add(84)
            column.add(110, gapAfter: 0)
            let b = column.resolve(top: 90, bottom: H - 60, x: W / 2, width: 860, gap: 30)
            let size = min(b[0].h, 680)
            c.shape(.ellipse, Box(W / 2, b[0].y, size, size), fill: HexColor.withAlpha(accent, 0.18), locked: true)
            c.photo(Box(W / 2, b[0].y, size * 0.8, size * 0.8), radius: 40, shadow: true)
            c.shape(.ribbon, Box(W / 2 - size * 0.3, b[0].top + size * 0.12, 400, 86), fill: accent, rotation: -8)
            c.text(ctx.t("bestSeller"), Box(W / 2 - size * 0.3, b[0].top + size * 0.12, 320, 64), size: 44, color: onAccent,
                   style: .bold, rotation: -8)
            let badge = size * 0.32
            c.shape(.burst, Box(W / 2 + size * 0.36, b[0].bottom - size * 0.14, badge, badge), fill: "#FACC15", rotation: 10, shadow: true)
            c.text(ctx.price(499), Box(W / 2 + size * 0.36, b[0].bottom - size * 0.14, badge * 0.74, badge * 0.4),
                   size: badge * 0.3, color: "#111827", style: .display, rotation: 10)
            c.pill(ctx.t("shopNow"), b[1].with(w: 380), size: 40, fill: "#111827", color: "#FFFFFF")
            c.footer(b[2], nameColor: "#111827", detailColor: "#374151", nameSize: 38)
        }
        return (.gradient("#FDF2F8", "#EDE9FE", angle: 180), c.layers)
    }

    // MARK: - Services

    static let freeDelivery = DesignTemplate(id: "services.delivery", category: .services, title: "Free delivery", festivalId: nil) { ctx in
        let green = "#065F46", mint = "#ECFDF5"
        let call = ctx.brand.phone.map { "📞 \($0.trimmed)" } ?? ctx.t("callNow")
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.ellipse, Box(180, H / 2, 270, 270), fill: "#A7F3D0", locked: true)
            c.sticker("🛵", 180, H / 2, 200)
            c.text(ctx.t("freeDelivery"), Box(640, 90, 560, 120), size: 76, color: green, style: .display)
            c.pill(ctx.t("orderOnWhatsApp"), Box(540, 205, 360, 56), size: 28, fill: "#16A34A", color: "#FFFFFF")
            c.text(call, Box(640, 280, 560, 56), size: 40, color: "#111827", style: .bold)
            c.text(ctx.businessName, Box(860, 205, 200, 56), size: 24, color: green, style: .bold)
        } else {
            var column = ColumnLayout()
            column.add(330, grow: 1)
            column.add(260, grow: 1)
            column.add(88)
            column.add(90)
            column.add(50, gapAfter: 0)
            let b = column.resolve(top: 90, bottom: H - 70, x: W / 2, width: 860, gap: 30)
            let size = min(b[0].h, 380)
            c.shape(.ellipse, Box(W / 2, b[0].y, size, size), fill: "#A7F3D0", locked: true)
            c.sticker("🛵", W / 2, b[0].y, size * 0.72)
            c.text(ctx.t("freeDelivery"), b[1], size: 150, color: green, style: .display)
            c.pill(ctx.t("orderOnWhatsApp"), b[2].with(w: 600), size: 42, fill: "#16A34A", color: "#FFFFFF")
            c.text(call, b[3], size: 60, color: "#111827", style: .bold)
            c.text(ctx.businessName, b[4], size: 36, color: green, style: .bold)
        }
        return (.solid(mint), c.layers)
    }

    // MARK: - Hiring

    static let hiring = DesignTemplate(id: "hiring.bold", category: .hiring, title: "We're hiring", festivalId: nil) { ctx in
        let yellow = "#FACC15", ink = "#111827"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.sticker("📣", 170, H / 2, 230, rotation: -14)
            c.text(ctx.t("wereHiring"), Box(620, 100, 580, 130), size: 96, color: ink, style: .display)
            c.text(ctx.t("joinOurTeam"), Box(620, 185, 580, 50), size: 38, color: ink, style: .bold)
            c.pill(ctx.t("applyNow"), Box(500, 265, 280, 58), size: 30, fill: ink, color: yellow)
            c.text(ctx.brand.phone.map { "📞 \($0)" } ?? ctx.businessName, Box(790, 265, 300, 58), size: 30, color: ink, style: .bold)
        } else {
            var column = ColumnLayout()
            column.add(320, grow: 1)
            column.add(320, grow: 1.4)
            column.add(80)
            column.add(90)
            column.add(120, gapAfter: 0)
            let b = column.resolve(top: 80, bottom: H - 70, x: W / 2, width: 860, gap: 28)
            c.sticker("📣", W / 2, b[0].y, min(b[0].h, 340), rotation: -14)
            c.text(ctx.t("wereHiring"), b[1], size: 190, color: ink, style: .display)
            c.text(ctx.t("joinOurTeam"), b[2], size: 56, color: ink, style: .bold)
            c.pill(ctx.t("applyNow"), b[3].with(w: 420), size: 46, fill: ink, color: yellow)
            c.footer(b[4], nameColor: ink, detailColor: "#3F3F46", nameSize: 44)
        }
        return (.solid(yellow), c.layers)
    }

    // MARK: - Notices

    static let holidayNotice = DesignTemplate(id: "notice.holiday", category: .notice, title: "Holiday notice", festivalId: nil) { ctx in
        let accent = ctx.accent
        let onAccent = HexColor.contrasting(accent)
        let ink = "#0F172A"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.rectangle, Box(180, H / 2, 360, H), fill: accent, locked: true)
            c.sticker("📌", 60, 50, 70, rotation: -12)
            c.text(ctx.t("holidayNotice"), Box(185, H / 2, 300, 200), size: 60, color: onAccent, style: .display)
            c.text(ctx.t("closedOn"), Box(680, 80, 560, 70), size: 36, color: ink, style: .bold)
            c.text(ctx.sampleDate, Box(680, 165, 560, 90), size: 76, color: accent, style: .display)
            c.footer(Box(680, 270, 560, 80), nameColor: ink, detailColor: "#475569", nameSize: 28)
        } else {
            let band = max(220, H * 0.24)
            c.shape(.rectangle, Box(W / 2, band / 2, W, band), fill: accent, locked: true)
            c.text(ctx.t("holidayNotice"), Box(W / 2, band / 2 + 10, 820, band * 0.6), size: 120, color: onAccent, style: .display)
            var column = ColumnLayout()
            column.add(170, grow: 0.6)
            column.add(200, grow: 1)
            column.add(130, gapAfter: 0)
            let b = column.resolve(top: band + 80, bottom: H - 80, x: W / 2, width: 860, gap: 40)
            c.text(ctx.t("closedOn"), b[0], size: 64, color: ink, style: .bold)
            c.text(ctx.sampleDate, b[1], size: 150, color: accent, style: .display)
            c.footer(b[2], nameColor: ink, detailColor: "#475569", nameSize: 44)
        }
        return (.solid("#F8FAFC"), c.layers)
    }

    static let comingSoon = DesignTemplate(id: "notice.soon", category: .notice, title: "Coming soon", festivalId: nil) { ctx in
        let accent = HexColor.readable(HexColor.shade(ctx.accent, 0.35), on: ["#0F172A", "#312E81"], minimum: 3)
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.sticker("✨", 80, 70, 70)
            c.sticker("✨", 930, 260, 60)
            c.text(ctx.t("comingSoon"), Box(W / 2, 120, 860, 140), size: 110, color: "#FFFFFF", style: .display, spacing: 8)
            c.shape(.rectangle, Box(W / 2, 205, 160, 5), fill: accent, locked: true)
            c.text(ctx.businessName, Box(W / 2, 255, 700, 60), size: 44, color: accent, style: .elegant)
        } else {
            c.sticker("✨", W * 0.86, H * 0.92, 90)
            var column = ColumnLayout()
            column.add(400, grow: 2)
            column.add(8)
            column.add(130)
            column.add(90, gapAfter: 0)
            let b = column.resolve(top: H * 0.2, bottom: H * 0.82, x: W / 2, width: 840, gap: 36)
            c.text(ctx.t("comingSoon"), b[0], size: 200, color: "#FFFFFF", style: .display, spacing: 10)
            c.shape(.rectangle, b[1].with(w: 220), fill: accent, locked: true)
            c.text(ctx.businessName, b[2], size: 84, color: accent, style: .elegant)
            if let contact = ctx.contactLine {
                c.text(contact, b[3], size: 32, color: "#CBD5E1", style: .body)
            }
            c.logo(W / 2, H * 0.1, 110, ring: accent)
        }
        return (.gradient("#0F172A", "#312E81", angle: 180), c.layers)
    }

    // MARK: - Thanks

    static let thankYou = DesignTemplate(id: "thanks.card", category: .thanks, title: "Thank you", festivalId: nil) { ctx in
        let wine = "#881337", blush = "#FFF1F2"
        var c = TemplateCanvas(ctx)
        let W = ctx.W, H = ctx.H
        if ctx.isWide {
            c.shape(.heart, Box(170, H / 2, 240, 220), fill: "#FDA4AF", opacity: 0.6, locked: true)
            c.sticker("💖", 170, H / 2, 110)
            c.text(ctx.t("thankYou"), Box(620, 110, 600, 130), size: 100, color: wine, style: .elegant)
            c.text(ctx.t("thankYouCustomers"), Box(620, 200, 600, 50), size: 34, color: "#9F1239", style: .handwritten)
            c.text(ctx.businessName, Box(620, 275, 600, 50), size: 32, color: wine, style: .bold)
        } else {
            var column = ColumnLayout()
            column.add(300, grow: 1)
            column.add(260, grow: 1.4)
            column.add(130)
            column.add(120, gapAfter: 0)
            let b = column.resolve(top: 90, bottom: H - 80, x: W / 2, width: 860, gap: 30)
            let size = min(b[0].h, 360)
            c.shape(.heart, Box(W / 2, b[0].y, size * 1.1, size), fill: "#FDA4AF", opacity: 0.6, locked: true)
            c.sticker("💖", W / 2, b[0].y, size * 0.5)
            c.text(ctx.t("thankYou"), b[1], size: 170, color: wine, style: .elegant)
            c.text(ctx.t("thankYouCustomers"), b[2], size: 58, color: "#9F1239", style: .handwritten)
            c.footer(b[3], nameColor: wine, detailColor: "#9F1239", nameSize: 44)
        }
        return (.solid(blush), c.layers)
    }
}
