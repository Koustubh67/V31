import Foundation
import CoreGraphics

/// The size a design is made for. Every canvas is 1000 units wide; its height follows the shape.
/// Layers are positioned in those units, so a design looks the same at any size on screen and is
/// exported at the platform's full resolution.
enum DesignFormat: String, Codable, CaseIterable, Identifiable {
    /// Instagram / Facebook post, 1:1.
    case square
    /// Instagram portrait post, 4:5.
    case portrait
    /// Instagram story, reel cover and WhatsApp status, 9:16.
    case story
    /// A4 poster or flyer for printing.
    case poster
    /// Wide shop banner or hoarding, 3:1.
    case banner

    var id: String { rawValue }

    static let canvasWidth: Double = 1000

    /// Height ÷ width.
    var aspect: Double {
        switch self {
        case .square: 1
        case .portrait: 1.25
        case .story: 16.0 / 9.0
        case .poster: 297.0 / 210.0
        case .banner: 1.0 / 3.0
        }
    }

    var canvasSize: CGSize { CGSize(width: Self.canvasWidth, height: Self.canvasWidth * aspect) }

    /// What the exported image measures, in pixels.
    var exportPixelSize: CGSize {
        switch self {
        case .square: CGSize(width: 1080, height: 1080)
        case .portrait: CGSize(width: 1080, height: 1350)
        case .story: CGSize(width: 1080, height: 1920)
        case .poster: CGSize(width: 2480, height: 3508)
        case .banner: CGSize(width: 3600, height: 1200)
        }
    }

    /// Pixels per canvas unit when exporting.
    var exportScale: Double { exportPixelSize.width / Self.canvasWidth }

    var title: String {
        switch self {
        case .square: "Instagram post"
        case .portrait: "Portrait post"
        case .story: "Story / Status"
        case .poster: "Poster / Flyer"
        case .banner: "Banner / Hoarding"
        }
    }

    var subtitle: String {
        switch self {
        case .square: "1:1 · 1080 × 1080"
        case .portrait: "4:5 · 1080 × 1350"
        case .story: "9:16 · WhatsApp status, reels"
        case .poster: "A4 · print quality"
        case .banner: "3:1 · shop board, hoarding"
        }
    }

    var symbol: String {
        switch self {
        case .square: "square"
        case .portrait: "rectangle.portrait"
        case .story: "iphone"
        case .poster: "doc.richtext"
        case .banner: "rectangle"
        }
    }

    var isWide: Bool { aspect < 0.8 }
    var isTall: Bool { aspect > 1.5 }
}

struct DesignBackground: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case solid, gradient, image
    }

    var kind: Kind
    /// The solid colour, the gradient's first colour, and what shows behind a photo.
    var color: String
    /// The gradient's second colour.
    var color2: String?
    /// Gradient direction in degrees: 0 runs top → bottom, 90 runs left → right.
    var angle: Double?
    /// A photo kept on this iPhone (see `LocalMediaStore`).
    var imageId: String?
    /// 0 … 0.8: how much a photo is darkened so text on it stays readable.
    var dim: Double?

    static func solid(_ color: String) -> DesignBackground {
        DesignBackground(kind: .solid, color: color)
    }

    static func gradient(_ from: String, _ to: String, angle: Double = 160) -> DesignBackground {
        DesignBackground(kind: .gradient, color: from, color2: to, angle: angle)
    }
}

enum TextAlign: String, Codable, CaseIterable {
    case leading, center, trailing
}

/// Shapes, also used to crop photos.
enum ShapeKind: String, Codable, CaseIterable, Identifiable {
    case rectangle, ellipse, triangle, diamond, star, burst, ribbon, heart, arch, line

    var id: String { rawValue }

    var title: String {
        switch self {
        case .rectangle: "Rectangle"
        case .ellipse: "Circle"
        case .triangle: "Triangle"
        case .diamond: "Diamond"
        case .star: "Star"
        case .burst: "Offer badge"
        case .ribbon: "Ribbon"
        case .heart: "Heart"
        case .arch: "Arch"
        case .line: "Line"
        }
    }

    /// Shapes that make sense as a photo crop.
    static let photoMasks: [ShapeKind] = [.rectangle, .ellipse, .arch, .heart, .star, .diamond]
}

/// One thing on the canvas. A flat record (rather than an enum with payloads) so it maps one to one
/// onto the database and its rules; only the fields for the layer's kind are set.
struct DesignLayer: Identifiable, Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case text, shape, image, sticker
    }

    var id: String
    var kind: Kind
    /// Centre, in canvas units.
    var x: Double
    var y: Double
    var width: Double
    var height: Double
    /// Degrees, clockwise.
    var rotation: Double = 0
    var opacity: Double = 1
    var locked: Bool?

    // Text
    var text: String?
    /// A `FontCatalog` font ID.
    var font: String?
    /// The largest size the text is drawn at; it shrinks to fit its box.
    var fontSize: Double?
    var color: String?
    var align: TextAlign?
    var letterSpacing: Double?
    var lineSpacing: Double?
    /// A coloured box behind the text.
    var highlight: String?
    var shadow: Bool?

    // Shape (and the crop of a photo)
    var shape: ShapeKind?
    var fill: String?
    var stroke: String?
    var strokeWidth: Double?
    var cornerRadius: Double?

    // Photo
    var imageId: String?

    // Sticker
    var emoji: String?

    init(id: String = UUID().uuidString, kind: Kind, x: Double, y: Double, width: Double, height: Double,
         rotation: Double = 0, opacity: Double = 1) {
        self.id = id
        self.kind = kind
        self.x = x
        self.y = y
        self.width = width
        self.height = height
        self.rotation = rotation
        self.opacity = opacity
    }

    var isLocked: Bool { locked == true }

    /// An image layer holding a QR code made in the app.
    var isQRCode: Bool { kind == .image && imageId?.hasPrefix(QRCode.idPrefix) == true }

    var frame: CGRect {
        CGRect(x: x - width / 2, y: y - height / 2, width: width, height: height)
    }

    /// A short name for the layers list.
    var summary: String {
        switch kind {
        case .text: return (text ?? "").replacingOccurrences(of: "\n", with: " ").trimmed.isEmpty ? "Text" : (text ?? "").replacingOccurrences(of: "\n", with: " ")
        case .shape: return shape?.title ?? "Shape"
        case .image: return isQRCode ? "QR code" : (imageId == nil ? "Photo placeholder" : "Photo")
        case .sticker: return "Sticker \(emoji ?? "")"
        }
    }
}

/// `users/{uid}/designs/{id}`. A poster, post, story or banner.
struct Design: Identifiable, Codable, Hashable {
    var id: String
    var name: String
    var format: DesignFormat
    var background: DesignBackground
    /// Bottom to top.
    var layers: [DesignLayer]
    /// The template it started from.
    var templateId: String?
    /// The language its template text was written in.
    var language: String?
    var createdAt: Date
    var updatedAt: Date

    static let maxLayers = 99
    static let maxTextLength = 1000

    init(id: String = UUID().uuidString, name: String, format: DesignFormat, background: DesignBackground,
         layers: [DesignLayer] = [], templateId: String? = nil, language: String? = nil,
         createdAt: Date = .now, updatedAt: Date = .now) {
        self.id = id
        self.name = name
        self.format = format
        self.background = background
        self.layers = layers
        self.templateId = templateId
        self.language = language
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var canvasSize: CGSize { format.canvasSize }

    func layer(_ id: String?) -> DesignLayer? {
        guard let id else { return nil }
        return layers.first { $0.id == id }
    }

    /// Every photo this design uses (background and layers).
    var imageIds: Set<String> {
        var ids = Set(layers.compactMap(\.imageId))
        if let background = background.imageId { ids.insert(background) }
        return ids
    }

    /// Clamps every value to what the database rules accept, so a save is never refused for
    /// a number that drifted out of range while editing.
    func sanitized(now: Date = .now) -> Design {
        var copy = self
        copy.name = name.trimmed.clipped(utf16: 120)
        if copy.name.isEmpty { copy.name = format.title }
        copy.background = background.sanitized()
        copy.layers = Array(layers.prefix(Self.maxLayers)).map { $0.sanitized() }
        copy.templateId = templateId.map { $0.clipped(utf16: 80) }
        copy.language = TemplateLanguage.all.contains { $0.code == language } ? language : nil
        copy.updatedAt = now
        return copy
    }
}

// MARK: - Sanitizing

private func clamp(_ value: Double, _ low: Double, _ high: Double) -> Double {
    guard value.isFinite else { return low }
    return min(max(value, low), high)
}

private func validHex(_ hex: String?) -> String? {
    guard let hex, HexColor.isValid(hex) else { return nil }
    return hex
}

private func validMediaId(_ id: String?) -> String? {
    guard let id, (1...64).contains(id.count),
          id.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }) else { return nil }
    return id
}

extension DesignBackground {
    func sanitized() -> DesignBackground {
        var copy = self
        copy.color = validHex(color) ?? "#FFFFFF"
        copy.color2 = validHex(color2)
        copy.angle = angle.map { clamp($0, -360, 360) }
        copy.imageId = validMediaId(imageId)
        copy.dim = dim.map { clamp($0, 0, 0.8) }
        if copy.kind == .gradient, copy.color2 == nil { copy.kind = .solid }
        if copy.kind == .image, copy.imageId == nil { copy.kind = .solid }
        return copy
    }
}

extension DesignLayer {
    func sanitized() -> DesignLayer {
        var copy = self
        copy.id = validMediaId(id) ?? UUID().uuidString
        copy.x = clamp(x, -5000, 10000)
        copy.y = clamp(y, -5000, 10000)
        copy.width = clamp(width, 1, 10000)
        copy.height = clamp(height, 1, 10000)
        var degrees = rotation.truncatingRemainder(dividingBy: 360)
        if degrees > 180 { degrees -= 360 }
        if degrees < -180 { degrees += 360 }
        copy.rotation = clamp(degrees, -180, 180)
        copy.opacity = clamp(opacity, 0, 1)
        copy.text = text.map { $0.clipped(utf16: Design.maxTextLength) }
        copy.font = font.map { $0.clipped(utf16: 60) }
        copy.fontSize = fontSize.map { clamp($0, 1, 2000) }
        copy.color = validHex(color)
        copy.letterSpacing = letterSpacing.map { clamp($0, -50, 200) }
        copy.lineSpacing = lineSpacing.map { clamp($0, -50, 200) }
        copy.highlight = validHex(highlight)
        copy.fill = validHex(fill)
        copy.stroke = validHex(stroke)
        copy.strokeWidth = strokeWidth.map { clamp($0, 0, 200) }
        copy.cornerRadius = cornerRadius.map { clamp($0, 0, 5000) }
        copy.imageId = validMediaId(imageId)
        copy.emoji = emoji.map { $0.clipped(utf16: 16) }
        return copy
    }
}

// MARK: - Decoding

extension Design {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? "Design"
        format = try c.decode(DesignFormat.self, forKey: .format)
        background = try c.decodeIfPresent(DesignBackground.self, forKey: .background) ?? .solid("#FFFFFF")
        // The Realtime Database returns a list as an array, or as a map keyed "0", "1", … when it
        // has gaps, and leaves it out entirely when it's empty. Layers it can't read are skipped.
        if let list = try? c.decodeIfPresent([LossyLayer].self, forKey: .layers) {
            layers = list.compactMap(\.layer)
        } else if let map = try? c.decodeIfPresent([String: LossyLayer].self, forKey: .layers) {
            layers = map.sorted { (Int($0.key) ?? 0) < (Int($1.key) ?? 0) }.compactMap(\.value.layer)
        } else {
            layers = []
        }
        templateId = try c.decodeIfPresent(String.self, forKey: .templateId)
        language = try c.decodeIfPresent(String.self, forKey: .language)
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? createdAt
    }
}

extension DesignLayer {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        kind = try c.decode(Kind.self, forKey: .kind)
        x = try c.decode(Double.self, forKey: .x)
        y = try c.decode(Double.self, forKey: .y)
        width = try c.decode(Double.self, forKey: .width)
        height = try c.decode(Double.self, forKey: .height)
        rotation = try c.decodeIfPresent(Double.self, forKey: .rotation) ?? 0
        opacity = try c.decodeIfPresent(Double.self, forKey: .opacity) ?? 1
        locked = try c.decodeIfPresent(Bool.self, forKey: .locked)
        text = try c.decodeIfPresent(String.self, forKey: .text)
        font = try c.decodeIfPresent(String.self, forKey: .font)
        fontSize = try c.decodeIfPresent(Double.self, forKey: .fontSize)
        color = try c.decodeIfPresent(String.self, forKey: .color)
        align = try c.decodeIfPresent(TextAlign.self, forKey: .align)
        letterSpacing = try c.decodeIfPresent(Double.self, forKey: .letterSpacing)
        lineSpacing = try c.decodeIfPresent(Double.self, forKey: .lineSpacing)
        highlight = try c.decodeIfPresent(String.self, forKey: .highlight)
        shadow = try c.decodeIfPresent(Bool.self, forKey: .shadow)
        shape = try c.decodeIfPresent(ShapeKind.self, forKey: .shape)
        fill = try c.decodeIfPresent(String.self, forKey: .fill)
        stroke = try c.decodeIfPresent(String.self, forKey: .stroke)
        strokeWidth = try c.decodeIfPresent(Double.self, forKey: .strokeWidth)
        cornerRadius = try c.decodeIfPresent(Double.self, forKey: .cornerRadius)
        imageId = try c.decodeIfPresent(String.self, forKey: .imageId)
        emoji = try c.decodeIfPresent(String.self, forKey: .emoji)
    }
}

/// Decodes a layer, or nil if it's from a newer version of the app this one can't read.
private struct LossyLayer: Decodable {
    let layer: DesignLayer?

    init(from decoder: Decoder) throws {
        layer = try? DesignLayer(from: decoder)
    }
}
