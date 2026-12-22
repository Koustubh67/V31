import SwiftUI
import UIKit

/// A writing system. Each needs fonts that have its letters.
enum Script: String, CaseIterable, Hashable {
    case latin, devanagari, bengali, gurmukhi, gujarati, odia, tamil, telugu, kannada, malayalam, arabic

    var title: String {
        switch self {
        case .latin: "Latin"
        case .devanagari: "Devanagari"
        case .bengali: "Bengali"
        case .gurmukhi: "Gurmukhi"
        case .gujarati: "Gujarati"
        case .odia: "Odia"
        case .tamil: "Tamil"
        case .telugu: "Telugu"
        case .kannada: "Kannada"
        case .malayalam: "Malayalam"
        case .arabic: "Arabic"
        }
    }

    /// The main script of `text`: whichever non-Latin script has the most letters, else Latin.
    static func detect(_ text: String) -> Script {
        var counts: [Script: Int] = [:]
        for scalar in text.unicodeScalars {
            if let script = script(of: scalar) { counts[script, default: 0] += 1 }
        }
        return counts.max { $0.value < $1.value }?.key ?? .latin
    }

    private static func script(of scalar: Unicode.Scalar) -> Script? {
        switch scalar.value {
        case 0x0900...0x097F, 0xA8E0...0xA8FF: .devanagari
        case 0x0980...0x09FF: .bengali
        case 0x0A00...0x0A7F: .gurmukhi
        case 0x0A80...0x0AFF: .gujarati
        case 0x0B00...0x0B7F: .odia
        case 0x0B80...0x0BFF: .tamil
        case 0x0C00...0x0C7F: .telugu
        case 0x0C80...0x0CFF: .kannada
        case 0x0D00...0x0D7F: .malayalam
        case 0x0600...0x06FF, 0x0750...0x077F, 0xFB50...0xFDFF, 0xFE70...0xFEFF: .arabic
        default: nil
        }
    }
}

/// A font a text layer can use. All of them ship with iOS, so nothing is downloaded and they work
/// offline; any the iPhone lacks are hidden.
struct FontChoice: Identifiable, Hashable {
    enum Style: String { case display, bold, elegant, handwritten, fun, body }

    /// Stored in the design. For iOS fonts it's the PostScript name; "system-…" IDs are the
    /// iPhone's own San Francisco font in a weight and design.
    let id: String
    let name: String
    let script: Script
    let style: Style

    var isSystem: Bool { id.hasPrefix("system-") }
}

enum FontCatalog {
    static let fallbackId = "system-bold"

    // A curated list per script, best first within each style.
    private static let catalog: [FontChoice] = [
        // Latin
        .init(id: "AvenirNextCondensed-Heavy", name: "Avenir Condensed", script: .latin, style: .display),
        .init(id: "Futura-Bold", name: "Futura", script: .latin, style: .display),
        .init(id: "HelveticaNeue-CondensedBlack", name: "Helvetica Black", script: .latin, style: .display),
        .init(id: "system-black", name: "SF Black", script: .latin, style: .display),
        .init(id: "Futura-CondensedExtraBold", name: "Futura Condensed", script: .latin, style: .display),
        .init(id: "Rockwell-Bold", name: "Rockwell", script: .latin, style: .bold),
        .init(id: "system-rounded-heavy", name: "SF Rounded", script: .latin, style: .bold),
        .init(id: "AvenirNext-Bold", name: "Avenir Next Bold", script: .latin, style: .bold),
        .init(id: "GillSans-Bold", name: "Gill Sans", script: .latin, style: .bold),
        .init(id: "Copperplate-Bold", name: "Copperplate", script: .latin, style: .bold),
        .init(id: "AmericanTypewriter-Bold", name: "Typewriter", script: .latin, style: .bold),
        .init(id: "Didot-Bold", name: "Didot", script: .latin, style: .elegant),
        .init(id: "BodoniSvtyTwoITCTT-Bold", name: "Bodoni", script: .latin, style: .elegant),
        .init(id: "Baskerville-SemiBoldItalic", name: "Baskerville Italic", script: .latin, style: .elegant),
        .init(id: "system-serif-bold", name: "New York", script: .latin, style: .elegant),
        .init(id: "Georgia-Bold", name: "Georgia", script: .latin, style: .elegant),
        .init(id: "SnellRoundhand-Bold", name: "Snell Roundhand", script: .latin, style: .handwritten),
        .init(id: "Noteworthy-Bold", name: "Noteworthy", script: .latin, style: .handwritten),
        .init(id: "BradleyHandITCTT-Bold", name: "Bradley Hand", script: .latin, style: .handwritten),
        .init(id: "MarkerFelt-Wide", name: "Marker Felt", script: .latin, style: .fun),
        .init(id: "ChalkboardSE-Bold", name: "Chalkboard", script: .latin, style: .fun),
        .init(id: "Chalkduster", name: "Chalkduster", script: .latin, style: .fun),
        .init(id: "system-bold", name: "SF Bold", script: .latin, style: .body),
        .init(id: "system-medium", name: "SF Medium", script: .latin, style: .body),
        .init(id: "AvenirNext-Medium", name: "Avenir Next", script: .latin, style: .body),
        .init(id: "AvenirNext-Regular", name: "Avenir Next Regular", script: .latin, style: .body),

        // Devanagari (Hindi, Marathi, Nepali)
        .init(id: "KohinoorDevanagari-Semibold", name: "Kohinoor", script: .devanagari, style: .display),
        .init(id: "DevanagariSangamMN-Bold", name: "Sangam", script: .devanagari, style: .bold),
        .init(id: "KohinoorDevanagari-Light", name: "Kohinoor Light", script: .devanagari, style: .elegant),
        .init(id: "KohinoorDevanagari-Regular", name: "Kohinoor Regular", script: .devanagari, style: .body),

        // Bengali
        .init(id: "KohinoorBangla-Semibold", name: "Kohinoor Bangla", script: .bengali, style: .display),
        .init(id: "BanglaSangamMN-Bold", name: "Bangla Sangam", script: .bengali, style: .elegant),
        .init(id: "KohinoorBangla-Regular", name: "Kohinoor Regular", script: .bengali, style: .body),

        // Gurmukhi (Punjabi)
        .init(id: "MuktaMahee-Bold", name: "Mukta Mahee", script: .gurmukhi, style: .display),
        .init(id: "MuktaMahee-Light", name: "Mukta Mahee Light", script: .gurmukhi, style: .elegant),
        .init(id: "MuktaMahee-Regular", name: "Mukta Mahee Regular", script: .gurmukhi, style: .body),

        // Gujarati
        .init(id: "KohinoorGujarati-Bold", name: "Kohinoor Gujarati", script: .gujarati, style: .display),
        .init(id: "KohinoorGujarati-Light", name: "Kohinoor Light", script: .gujarati, style: .elegant),
        .init(id: "KohinoorGujarati-Regular", name: "Kohinoor Regular", script: .gujarati, style: .body),

        // Odia
        .init(id: "NotoSansOriya-Bold", name: "Noto Sans Odia", script: .odia, style: .display),
        .init(id: "NotoSansOriya", name: "Noto Sans Odia Regular", script: .odia, style: .body),

        // Tamil
        .init(id: "TamilSangamMN-Bold", name: "Tamil Sangam", script: .tamil, style: .display),
        .init(id: "TamilSangamMN", name: "Tamil Regular", script: .tamil, style: .body),

        // Telugu
        .init(id: "KohinoorTelugu-Medium", name: "Kohinoor Telugu", script: .telugu, style: .display),
        .init(id: "TeluguSangamMN-Bold", name: "Telugu Sangam", script: .telugu, style: .elegant),
        .init(id: "KohinoorTelugu-Regular", name: "Kohinoor Regular", script: .telugu, style: .body),

        // Kannada
        .init(id: "NotoSansKannada-Bold", name: "Noto Sans Kannada", script: .kannada, style: .display),
        .init(id: "NotoSansKannada-Light", name: "Noto Sans Kannada Light", script: .kannada, style: .elegant),
        .init(id: "NotoSansKannada-Regular", name: "Noto Sans Kannada Regular", script: .kannada, style: .body),

        // Malayalam
        .init(id: "MalayalamSangamMN-Bold", name: "Malayalam Sangam", script: .malayalam, style: .display),
        .init(id: "MalayalamSangamMN", name: "Malayalam Regular", script: .malayalam, style: .body),

        // Arabic and Urdu
        .init(id: "NotoNastaliqUrdu-Bold", name: "Noto Nastaliq", script: .arabic, style: .elegant),
        .init(id: "GeezaPro-Bold", name: "Geeza Pro", script: .arabic, style: .display),
        .init(id: "DiwanMishafi", name: "Diwan Mishafi", script: .arabic, style: .handwritten),
        .init(id: "GeezaPro", name: "Geeza Regular", script: .arabic, style: .body),
    ]

    /// Every font this iPhone has.
    static let available: [FontChoice] = catalog.filter { $0.isSystem || UIFont(name: $0.id, size: 12) != nil }

    /// Fonts in the catalog this iPhone doesn't have (checked by the tests).
    static var missing: [FontChoice] { catalog.filter { !$0.isSystem && UIFont(name: $0.id, size: 12) == nil } }

    static func choice(_ id: String?) -> FontChoice? {
        guard let id else { return nil }
        return available.first { $0.id == id }
    }

    /// The fonts to offer for some text: its own script's fonts first, then the Latin ones
    /// (iOS fills in letters a font lacks from a matching system font).
    static func choices(for text: String) -> [FontChoice] {
        let script = Script.detect(text)
        let own = available.filter { $0.script == script }
        return script == .latin ? own : own + available.filter { $0.script == .latin }
    }

    /// The best font of a style for a script, falling back to the script's display font.
    static func font(_ style: FontChoice.Style, for script: Script) -> String {
        let own = available.filter { $0.script == script }
        if let match = own.first(where: { $0.style == style }) { return match.id }
        if script != .latin, let display = own.first(where: { $0.style == .display || $0.style == .bold }) {
            return display.id
        }
        return available.first { $0.script == .latin && $0.style == style }?.id ?? fallbackId
    }

    /// The font to use for `text` in a style: when the text isn't Latin, a font of its script.
    static func font(_ style: FontChoice.Style, forText text: String) -> String {
        font(style, for: Script.detect(text))
    }

    /// A SwiftUI font at an exact size (it doesn't follow Dynamic Type: designs are pictures).
    static func swiftUIFont(_ id: String?, size: CGFloat) -> Font {
        let id = id ?? fallbackId
        if id.hasPrefix("system-") {
            let parts = id.split(separator: "-").map(String.init)
            let design: Font.Design = parts.contains("rounded") ? .rounded : parts.contains("serif") ? .serif : .default
            let weight: Font.Weight = switch parts.last {
            case "black": .black
            case "heavy": .heavy
            case "bold": .bold
            case "semibold": .semibold
            case "medium": .medium
            case "light": .light
            default: .regular
            }
            return .system(size: size, weight: weight, design: design)
        }
        if UIFont(name: id, size: size) == nil { return .system(size: size, weight: .bold) }
        return .custom(id, fixedSize: size)
    }
}
