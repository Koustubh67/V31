import Foundation

/// What a template is being built for: the size, the language and the business's brand kit.
struct TemplateContext {
    let format: DesignFormat
    let language: String
    let brand: BusinessProfile
    let hasLogo: Bool
    var festival: Festival?

    init(format: DesignFormat, language: String, brand: BusinessProfile, hasLogo: Bool = false, festival: Festival? = nil) {
        self.format = format
        self.language = language
        self.brand = brand
        self.hasLogo = hasLogo
        self.festival = festival
    }

    var W: Double { DesignFormat.canvasWidth }
    var H: Double { format.canvasSize.height }
    var isWide: Bool { format.isWide }
    var currency: String { brand.countryInfo.currencySymbol }
    var accent: String { brand.brandColor }

    /// A template phrase in this design's language.
    func t(_ key: String, n: Int? = nil, name: String? = nil) -> String {
        Phrasebook.text(key, language, n: n, name: name)
    }

    var businessName: String { brand.name.trimmed.isEmpty ? "Your Business" : brand.name.trimmed }

    /// "📞 98765 43210  ·  📍 MG Road, Pune", or nil when neither is set.
    var contactLine: String? {
        var parts: [String] = []
        if let phone = brand.phone, !phone.trimmed.isEmpty { parts.append("📞 \(phone.trimmed)") }
        if let address = brand.address, !address.trimmed.isEmpty { parts.append("📍 \(address.trimmed)") }
        if parts.count < 2, let handle = brand.handle, !handle.trimmed.isEmpty { parts.append(handle.trimmed) }
        return parts.isEmpty ? nil : parts.joined(separator: "   ·   ")
    }

    /// A price in the local currency: "₹499".
    func price(_ amount: Int) -> String { "\(currency)\(amount)" }

    /// Tomorrow's date written in this language ("17 दिसंबर"), for notices.
    var sampleDate: String {
        let date = Calendar.current.date(byAdding: .day, value: 1, to: .now) ?? .now
        let locale = Locale(identifier: "\(language)_\(brand.country == "ZZ" ? "US" : brand.country)")
        return date.formatted(Date.FormatStyle(locale: locale).day().month(.wide))
    }
}

/// A rectangle by its centre, in canvas units.
struct Box {
    var x: Double
    var y: Double
    var w: Double
    var h: Double

    init(_ x: Double, _ y: Double, _ w: Double, _ h: Double) {
        self.x = x
        self.y = y
        self.w = w
        self.h = h
    }

    var top: Double { y - h / 2 }
    var bottom: Double { y + h / 2 }
    var left: Double { x - w / 2 }
    var right: Double { x + w / 2 }

    func inset(_ dx: Double, _ dy: Double) -> Box { Box(x, y, max(1, w - 2 * dx), max(1, h - 2 * dy)) }
    func offset(_ dx: Double, _ dy: Double) -> Box { Box(x + dx, y + dy, w, h) }
    func with(w: Double? = nil, h: Double? = nil) -> Box { Box(x, y, w ?? self.w, h ?? self.h) }
}

/// Stacks blocks down a column and shares out any spare height, so one template layout fits a
/// square post, a portrait post, an A4 poster and a tall story. Blocks that `grow` get taller; the
/// rest of the spare space goes between blocks. When space is short, every block shrinks (text
/// shrinks to fit its box anyway).
struct ColumnLayout {
    private var heights: [Double] = []
    private var grows: [Double] = []
    private var gapsAfter: [Double] = []

    /// Adds a block and returns its index.
    @discardableResult
    mutating func add(_ height: Double, grow: Double = 0, gapAfter: Double = 1) -> Int {
        heights.append(height)
        grows.append(grow)
        gapsAfter.append(gapAfter)
        return heights.count - 1
    }

    /// The blocks' boxes, `width` wide and centred on `x`, between `top` and `bottom`.
    func resolve(top: Double, bottom: Double, x: Double, width: Double, gap: Double) -> [Box] {
        guard !heights.isEmpty else { return [] }
        let available = max(1, bottom - top)
        let gapWeights = gapsAfter.dropLast()
        let baseGaps = gapWeights.reduce(0) { $0 + $1 * gap }
        let base = heights.reduce(0, +) + baseGaps
        var sizes = heights
        var gaps = gapWeights.map { $0 * gap }
        if base > available {
            let factor = max(0.2, (available - baseGaps) / max(1, heights.reduce(0, +)))
            sizes = heights.map { $0 * factor }
            if factor == 0.2 { gaps = gaps.map { $0 * 0.3 } }
        } else {
            var extra = available - base
            let growTotal = grows.reduce(0, +)
            if growTotal > 0 {
                let share = extra * 0.55
                for index in sizes.indices where grows[index] > 0 {
                    sizes[index] += share * grows[index] / growTotal
                }
                extra -= share
            }
            let weightTotal = gapWeights.reduce(0, +)
            if weightTotal > 0 {
                gaps = gaps.enumerated().map { index, value in value + extra * gapWeights[gapWeights.startIndex + index] / weightTotal }
            }
        }
        var boxes: [Box] = []
        var cursor = top
        for index in sizes.indices {
            boxes.append(Box(x, cursor + sizes[index] / 2, width, sizes[index]))
            cursor += sizes[index] + (index < gaps.count ? gaps[index] : 0)
        }
        return boxes
    }
}

/// Collects a template's layers, choosing fonts that suit each text's script.
struct TemplateCanvas {
    let ctx: TemplateContext
    private(set) var layers: [DesignLayer] = []
    private var counter = 0

    init(_ ctx: TemplateContext) {
        self.ctx = ctx
    }

    private mutating func nextId() -> String {
        counter += 1
        return "L\(counter)-\(UUID().uuidString.prefix(8))"
    }

    mutating func text(_ string: String, _ box: Box, size: Double, color: String, style: FontChoice.Style = .bold,
                       align: TextAlign = .center, spacing: Double = 0, lineSpacing: Double = 0,
                       highlight: String? = nil, radius: Double? = nil, shadow: Bool = false, rotation: Double = 0,
                       font: String? = nil) {
        var layer = DesignLayer(id: nextId(), kind: .text, x: box.x, y: box.y, width: box.w, height: box.h, rotation: rotation)
        layer.text = string
        layer.font = font.flatMap { Script.detect(string) == .latin ? $0 : nil } ?? FontCatalog.font(style, forText: string)
        layer.fontSize = size
        layer.color = color
        layer.align = align
        if spacing != 0, Script.detect(string) == .latin { layer.letterSpacing = spacing }
        if lineSpacing != 0 { layer.lineSpacing = lineSpacing }
        layer.highlight = highlight
        layer.cornerRadius = radius
        if shadow { layer.shadow = true }
        layers.append(layer)
    }

    /// Text on a rounded, filled pill.
    mutating func pill(_ string: String, _ box: Box, size: Double, fill: String, color: String, style: FontChoice.Style = .bold) {
        text(string, box, size: size, color: color, style: style, highlight: fill, radius: box.h / 2)
    }

    mutating func shape(_ kind: ShapeKind, _ box: Box, fill: String?, stroke: String? = nil, strokeWidth: Double? = nil,
                        radius: Double? = nil, opacity: Double = 1, rotation: Double = 0, shadow: Bool = false, locked: Bool = false) {
        var layer = DesignLayer(id: nextId(), kind: .shape, x: box.x, y: box.y, width: box.w, height: box.h,
                                rotation: rotation, opacity: opacity)
        layer.shape = kind
        layer.fill = fill
        layer.stroke = stroke
        layer.strokeWidth = strokeWidth
        layer.cornerRadius = radius
        if shadow { layer.shadow = true }
        if locked { layer.locked = true }
        layers.append(layer)
    }

    /// An empty photo frame for the merchant to fill.
    mutating func photo(_ box: Box, mask: ShapeKind = .rectangle, radius: Double? = nil, stroke: String? = nil,
                        strokeWidth: Double? = nil, rotation: Double = 0, shadow: Bool = false) {
        var layer = DesignLayer(id: nextId(), kind: .image, x: box.x, y: box.y, width: box.w, height: box.h, rotation: rotation)
        layer.shape = mask
        layer.cornerRadius = radius
        layer.stroke = stroke
        layer.strokeWidth = strokeWidth
        if shadow { layer.shadow = true }
        layers.append(layer)
    }

    mutating func sticker(_ emoji: String, _ x: Double, _ y: Double, _ size: Double, rotation: Double = 0, opacity: Double = 1) {
        var layer = DesignLayer(id: nextId(), kind: .sticker, x: x, y: y, width: size, height: size, rotation: rotation, opacity: opacity)
        layer.emoji = emoji
        layers.append(layer)
    }

    /// The business logo in a circle, when one has been added in the brand kit.
    mutating func logo(_ x: Double, _ y: Double, _ size: Double, ring: String? = nil) {
        guard ctx.hasLogo else { return }
        var layer = DesignLayer(id: nextId(), kind: .image, x: x, y: y, width: size, height: size)
        layer.imageId = LocalMediaStore.logoId
        layer.shape = .ellipse
        if let ring {
            layer.stroke = ring
            layer.strokeWidth = max(2, size * 0.04)
        }
        layers.append(layer)
    }

    /// A discount badge: a burst with "{n}%" over "OFF".
    mutating func discountBadge(_ n: Int, _ box: Box, fill: String, color: String, rotation: Double = -10) {
        shape(.burst, box, fill: fill, rotation: rotation, shadow: true)
        let size = min(box.w, box.h)
        text("\(n)%", Box(box.x, box.y - size * 0.08, size * 0.7, size * 0.36), size: size * 0.3, color: color,
             style: .display, rotation: rotation, font: "AvenirNextCondensed-Heavy")
        text(ctx.t("off"), Box(box.x, box.y + size * 0.2, size * 0.56, size * 0.17), size: size * 0.14, color: color,
             style: .display, rotation: rotation)
    }

    /// The business name and, under it, its phone and address.
    mutating func footer(_ box: Box, nameColor: String, detailColor: String, nameSize: Double = 46, align: TextAlign = .center) {
        let hasContact = ctx.contactLine != nil
        let nameBox = hasContact ? Box(box.x, box.top + box.h * 0.3, box.w, box.h * 0.56) : box
        text(ctx.businessName, nameBox, size: nameSize, color: nameColor, style: .bold, align: align)
        if let contact = ctx.contactLine {
            text(contact, Box(box.x, box.top + box.h * 0.79, box.w, box.h * 0.38), size: nameSize * 0.6,
                 color: detailColor, style: .body, align: align)
        }
    }

    /// Scatters stickers near the corners.
    mutating func cornerStickers(_ emojis: [String], size: Double, inset: Double = 70, opacity: Double = 1) {
        guard !emojis.isEmpty else { return }
        let W = ctx.W, H = ctx.H
        let spots: [(Double, Double, Double)] = [
            (inset, inset, -14), (W - inset, inset, 12), (inset, H - inset, 10), (W - inset, H - inset, -12),
        ]
        for (index, spot) in spots.enumerated() {
            sticker(emojis[index % emojis.count], spot.0, spot.1, size, rotation: spot.2, opacity: opacity)
        }
    }
}

/// A ready-made design the merchant starts from.
struct DesignTemplate: Identifiable {
    let id: String
    let category: TemplateCategory
    /// Shown in the gallery and used as the new design's name.
    let title: String
    let festivalId: String?
    let build: (TemplateContext) -> (background: DesignBackground, layers: [DesignLayer])

    /// A new design from this template.
    func makeDesign(_ ctx: TemplateContext) -> Design {
        var ctx = ctx
        if let festivalId { ctx.festival = Festivals.festival(festivalId) }
        let built = build(ctx)
        let name = ctx.festival.map { "\($0.name) · \(title)" } ?? title
        return Design(name: name, format: ctx.format, background: built.background, layers: built.layers,
                      templateId: id, language: ctx.language)
    }
}

enum TemplateCategory: String, CaseIterable, Identifiable {
    case sale, festival, newArrival, opening, food, product, services, hiring, notice, thanks

    var id: String { rawValue }

    var title: String {
        switch self {
        case .sale: "Sale & offers"
        case .festival: "Festivals"
        case .newArrival: "New arrivals"
        case .opening: "Grand opening"
        case .food: "Food & menu"
        case .product: "Product spotlight"
        case .services: "Delivery & services"
        case .hiring: "Hiring"
        case .notice: "Notices"
        case .thanks: "Thank you"
        }
    }

    var emoji: String {
        switch self {
        case .sale: "🏷️"
        case .festival: "🪔"
        case .newArrival: "🛍️"
        case .opening: "🎉"
        case .food: "🍽️"
        case .product: "⭐️"
        case .services: "🛵"
        case .hiring: "📣"
        case .notice: "📌"
        case .thanks: "💖"
        }
    }
}
