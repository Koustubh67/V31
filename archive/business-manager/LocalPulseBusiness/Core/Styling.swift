import SwiftUI
import UIKit

extension UIColor {
    convenience init(rgb: UInt32) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: 1
        )
    }

    convenience init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = UInt32(value, radix: 16) else { return nil }
        self.init(rgb: rgb)
    }

    var hexString: String {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        let clamp = { (v: CGFloat) in Int((min(max(v, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", clamp(red), clamp(green), clamp(blue))
    }

    /// Scales brightness in HSB space (factor < 1 darkens).
    func scaledBrightness(_ factor: CGFloat) -> UIColor {
        var hue: CGFloat = 0, saturation: CGFloat = 0, brightness: CGFloat = 0, alpha: CGFloat = 0
        guard getHue(&hue, saturation: &saturation, brightness: &brightness, alpha: &alpha) else { return self }
        return UIColor(hue: hue, saturation: saturation, brightness: min(max(brightness * factor, 0), 1), alpha: alpha)
    }
}

extension Color {
    /// `#RRGGBB` → Color, falling back to the app accent.
    init(hex: String) {
        if let color = UIColor(hex: hex) {
            self.init(uiColor: color)
        } else {
            self = .accentColor
        }
    }

    /// A colour with separate light- and dark-mode values.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light)
        })
    }

    func darker(_ amount: Double) -> Color {
        Color(uiColor: UIColor(self).scaledBrightness(1 - amount))
    }

    var hexString: String { UIColor(self).hexString }
}

extension Double {
    func money(_ currency: String) -> String {
        formatted(.currency(code: currency).precision(.fractionLength(0...2)))
    }

    /// "₹12.4K" style for chart axes and tight tiles.
    func compactMoney(_ currency: String) -> String {
        let symbol = Locale.current.currencySymbol(for: currency)
        return symbol + formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
    }

    var percentText: String {
        formatted(.percent.precision(.fractionLength(0)))
    }
}

extension Locale {
    func currencySymbol(for code: String) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .currency
        formatter.currencyCode = code
        formatter.locale = self
        return formatter.currencySymbol ?? code
    }
}

/// Chart colours: the validated reference palette (see the data-viz notes in the README).
/// Brand accents are for the merchant's own designs; charts use these fixed,
/// colour-blind-checked values in both light and dark mode.
enum ChartPalette {
    static let series1 = Color(light: 0x257DE0, dark: 0x338CED)
    static let series2 = Color(light: 0xF47230, dark: 0xE76624)
    static let series3 = Color(light: 0x00B894, dark: 0x00A888)
    static let series4 = Color(light: 0xF2A600, dark: 0xD28E05)
    static let grid = Color(light: 0xE7E7E7, dark: 0x303030)
    static let baseline = Color(light: 0xC2C2C2, dark: 0x474747)
    static let up = Color(light: 0x006C10, dark: 0x53C556)
    static let down = Color(light: 0xDC3C3D, dark: 0xEB6263)
    static let warning = Color(light: 0xB45309, dark: 0xFBB315)

    /// Fixed slot order: colour follows the entity, never its rank.
    static func categorical(_ index: Int) -> Color {
        [series1, series2, series3, series4][index % 4]
    }
}

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Initials for a text logo: "Roast & Crumb" → "RC".
    var initials: String {
        let letters = split(separator: " ")
            .compactMap { $0.first(where: \.isLetter) }
            .prefix(2)
        return letters.isEmpty ? "•" : String(letters).uppercased()
    }

    /// Digits only (keeps a leading +), for tel: and WhatsApp links.
    var dialable: String {
        let digits = filter(\.isNumber)
        return hasPrefix("+") ? "+" + digits : digits
    }
}

enum Links {
    static func call(_ phone: String) -> URL? {
        let number = phone.dialable
        return number.isEmpty ? nil : URL(string: "tel:\(number)")
    }

    /// WhatsApp click-to-chat. Numbers without a country code are assumed to be Indian (+91).
    static func whatsApp(_ phone: String, message: String? = nil) -> URL? {
        var number = phone.dialable.replacingOccurrences(of: "+", with: "")
        if number.count == 10 { number = "91" + number }
        guard number.count >= 8 else { return nil }
        var components = URLComponents(string: "https://wa.me/\(number)")
        if let message, !message.isEmpty {
            components?.queryItems = [URLQueryItem(name: "text", value: message)]
        }
        return components?.url
    }
}
