import SwiftUI
import UIKit

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1) {
        self.init(
            red: CGFloat((rgb >> 16) & 0xFF) / 255,
            green: CGFloat((rgb >> 8) & 0xFF) / 255,
            blue: CGFloat(rgb & 0xFF) / 255,
            alpha: alpha
        )
    }
}

extension Color {
    init(rgb: UInt32) { self.init(uiColor: UIColor(rgb: rgb)) }

    /// A colour with separate light- and dark-mode values.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light)
        })
    }
}

/// The app's colours. One brand hue (indigo), neutral surfaces, and status colours reserved
/// for profit and loss.
enum Theme {
    /// Text, icons and tints.
    static let brand = Color(light: 0x4F46E5, dark: 0x8B8CF8)
    /// Filled buttons and selected tiles, with white text on top (≥ 4.5:1 in both modes).
    static let brandFill = Color(light: 0x4F46E5, dark: 0x5145E0)
    static let background = Color(.systemGroupedBackground)
    static let surface = Color(.secondarySystemGroupedBackground)
    static let raised = Color(light: 0xF4F4F8, dark: 0x2A2A31)
    static let hairline = Color(light: 0xE6E6EC, dark: 0x34343C)

    /// The deep indigo used behind the headline numbers.
    static let heroColors: [Color] = [Color(rgb: 0x1C1A4A), Color(rgb: 0x2F2A8C), Color(rgb: 0x5B2BC9)]
    /// Text and marks on the hero.
    static let heroGain = Color(rgb: 0x6EE7A8)
    static let heroLoss = Color(rgb: 0xFDA4A4)

    static let gain = ChartPalette.up
    static let loss = ChartPalette.down

    static let cardRadius: CGFloat = 22
    static let gutter: CGFloat = 16
}

/// Chart colours from the validated reference palette, with separate light and dark steps.
enum ChartPalette {
    static let series1 = Color(light: 0x257DE0, dark: 0x338CED)
    static let grid = Color(light: 0xE7E7E7, dark: 0x303030)
    static let baseline = Color(light: 0xC2C2C2, dark: 0x474747)
    static let up = Color(light: 0x006C10, dark: 0x53C556)
    static let down = Color(light: 0xDC3C3D, dark: 0xEB6263)
    static let warning = Color(light: 0xB45309, dark: 0xFBB315)
}

// MARK: - Numbers

extension Double {
    /// "₹1,250" or "₹12.50".
    func money(_ currency: String) -> String {
        let digits = abs(self) >= 1_000 || rounded() == self ? 0 : 2
        return formatted(.currency(code: currency).precision(.fractionLength(digits)))
    }

    /// "₹12.4K", for chart axes and tight spaces.
    func compactMoney(_ currency: String) -> String {
        let symbol = Locale.current.currencySymbol(for: currency)
        let sign = self < 0 ? "−" : ""
        return sign + symbol + abs(self).formatted(.number.notation(.compactName).precision(.fractionLength(0...1)))
    }

    /// "+142%" / "−35%". Always signed, with a real minus sign.
    var signedPercent: String {
        let text = abs(self).formatted(.percent.precision(.fractionLength(0)))
        if abs(self) < 0.005 { return "0%" }
        return (self > 0 ? "+" : "−") + text
    }

    var percentText: String { formatted(.percent.precision(.fractionLength(0))) }

    /// "2.4×".
    var multipleText: String {
        formatted(.number.precision(.fractionLength(self >= 10 ? 0 : 1))) + "×"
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

extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Initials for an avatar: "Roast & Crumb" → "RC".
    var initials: String {
        let letters = split(separator: " ")
            .compactMap { $0.first(where: \.isLetter) }
            .prefix(2)
        return letters.isEmpty ? "•" : String(letters).uppercased()
    }
}

extension Date {
    /// "Today", "Yesterday" or "Mon, 12 Oct".
    var dayTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return "Today" }
        if calendar.isDateInYesterday(self) { return "Yesterday" }
        return formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}
