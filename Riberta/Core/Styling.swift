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

    /// "#RRGGBB" or "#RRGGBBAA". Returns nil for anything else.
    convenience init?(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespaces)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6 || value.count == 8, let number = UInt64(value, radix: 16) else { return nil }
        if value.count == 6 {
            self.init(rgb: UInt32(number))
        } else {
            self.init(rgb: UInt32(number >> 8), alpha: CGFloat(number & 0xFF) / 255)
        }
    }

    /// "#RRGGBB", or "#RRGGBBAA" when not fully opaque.
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
        let converted = cgColor.converted(to: srgb, intent: .defaultIntent, options: nil).map { UIColor(cgColor: $0) } ?? self
        converted.getRed(&r, green: &g, blue: &b, alpha: &a)
        func byte(_ v: CGFloat) -> Int { Int((min(max(v, 0), 1) * 255).rounded()) }
        let rgb = String(format: "#%02X%02X%02X", byte(r), byte(g), byte(b))
        return byte(a) >= 255 ? rgb : rgb + String(format: "%02X", byte(a))
    }

    /// WCAG relative luminance (0 = black, 1 = white).
    var relativeLuminance: CGFloat {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        getRed(&r, green: &g, blue: &b, alpha: &a)
        func channel(_ c: CGFloat) -> CGFloat { c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4) }
        return 0.2126 * channel(r) + 0.7152 * channel(g) + 0.0722 * channel(b)
    }
}

extension Color {
    init(rgb: UInt32) { self.init(uiColor: UIColor(rgb: rgb)) }

    /// A colour from "#RRGGBB" / "#RRGGBBAA", or `fallback` if it can't be read.
    init(hex: String?, fallback: Color = .clear) {
        if let hex, let color = UIColor(hex: hex) {
            self.init(uiColor: color)
        } else {
            self = fallback
        }
    }

    /// A colour with separate light- and dark-mode values.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(rgb: dark) : UIColor(rgb: light)
        })
    }
}

enum HexColor {
    /// "#RRGGBB" or "#RRGGBBAA", which is what the database rules accept.
    static func isValid(_ hex: String) -> Bool {
        guard hex.first == "#" else { return false }
        let digits = hex.dropFirst()
        return (digits.count == 6 || digits.count == 8) && digits.allSatisfy { "0123456789abcdefABCDEF".contains($0) }
    }

    /// Black or white, whichever reads better on `hex`.
    static func contrasting(_ hex: String) -> String {
        guard let color = UIColor(hex: hex) else { return "#FFFFFF" }
        return color.relativeLuminance > 0.45 ? "#111827" : "#FFFFFF"
    }

    /// `hex` made lighter (amount > 0) or darker (amount < 0), keeping its hue.
    static func shade(_ hex: String, _ amount: CGFloat) -> String {
        guard let color = UIColor(hex: hex) else { return hex }
        var h: CGFloat = 0, s: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        color.getHue(&h, saturation: &s, brightness: &b, alpha: &a)
        if amount >= 0 {
            return UIColor(hue: h, saturation: s * (1 - amount), brightness: b + (1 - b) * amount, alpha: a).hexString
        }
        return UIColor(hue: h, saturation: s, brightness: b * (1 + amount), alpha: a).hexString
    }

    /// WCAG contrast ratio between two colours (1 … 21).
    static func contrast(_ a: String, _ b: String) -> CGFloat {
        guard let first = UIColor(hex: a), let second = UIColor(hex: b) else { return 21 }
        let la = first.relativeLuminance, lb = second.relativeLuminance
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }

    /// `preferred` if it stands out on every background, otherwise black or white.
    static func readable(_ preferred: String, on backgrounds: [String], minimum: CGFloat = 3) -> String {
        if backgrounds.allSatisfy({ contrast(preferred, $0) >= minimum }) { return preferred }
        let dark = "#111827", light = "#FFFFFF"
        let darkScore = backgrounds.map { contrast(dark, $0) }.min() ?? 0
        let lightScore = backgrounds.map { contrast(light, $0) }.min() ?? 0
        return darkScore >= lightScore ? dark : light
    }

    /// `hex` with its alpha replaced.
    static func withAlpha(_ hex: String, _ alpha: Double) -> String {
        guard let color = UIColor(hex: hex) else { return hex }
        return color.withAlphaComponent(alpha).hexString
    }
}

/// The app's own colours (designs have their own). One brand hue (indigo) and neutral surfaces.
enum Theme {
    /// Text, icons and tints.
    static let brand = Color(light: 0x4F46E5, dark: 0x1D5EFF)
    /// Filled buttons and selected tiles, with white text on top (≥ 4.5:1 in both modes).
    static let brandFill = Color(light: 0x4F46E5, dark: 0x1D5EFF)
    static let background = Color(light: 0xF2F2F7, dark: 0x081130)
    static let surface = Color(light: 0xFFFFFF, dark: 0x152447)
    static let raised = Color(light: 0xF1F1F6, dark: 0x070C1F)
    static let hairline = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor(rgb: 0x7E8AA6, alpha: 0.25) : UIColor(rgb: 0xE6E6EC)
    })
    /// Secondary text (dark: palette text-muted).
    static let muted = Color(light: 0x6B6B76, dark: 0x7E8AA6)
    static let success = Color(light: 0x13A54A, dark: 0x1ED760)
    static let danger = Color(light: 0xDC3C3D, dark: 0xEB6263)
    static let warning = Color(light: 0xB45309, dark: 0xD4AF37)
    /// Behind the canvas in the editor.
    static let editorBackdrop = Color(light: 0xE4E4EC, dark: 0x070C1F)
    /// The selection outline and handles on the canvas.
    static let selection = Color(rgb: 0x7C6CFF)

    /// The palette navy used on the splash, intro and setup screens.
    static let heroColors: [Color] = [Color(rgb: 0x070C1F), Color(rgb: 0x081130), Color(rgb: 0x152447)]

    static let cardRadius: CGFloat = 22
    static let gutter: CGFloat = 16
}

// MARK: - Lists and forms

extension View {
    /// Puts a `List` or `Form` on the app's own colours, like every other screen: the page
    /// background behind it, and the card colour behind its rows. Without it, iOS's defaults show
    /// through (black, with grey rows, in dark mode). Put it on the `List` or `Form`, around its
    /// sections: `List { Group { Section … } .themedRows() } .themedList()`.
    func themedList() -> some View {
        scrollContentBackground(.hidden)
            .background(Theme.background)
    }

    /// The card colour behind every row of the sections it's applied to (see `themedList()`).
    func themedRows() -> some View {
        listRowBackground(Theme.surface)
    }
}

// MARK: - Appearance

/// Light, Dark, or the iPhone's own setting (Brand → Appearance). Kept on this iPhone only.
enum AppearanceMode: String, CaseIterable, Identifiable {
    case system, light, dark

    /// The `UserDefaults` key. `-RBAppearance system|light|dark` sets it at launch (tests).
    static let storageKey = "RBAppearance"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "System"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var interfaceStyle: UIUserInterfaceStyle {
        switch self {
        case .system: .unspecified
        case .light: .light
        case .dark: .dark
        }
    }
}

/// The look of a screen that always has its own (the intro is dark; the company page matches its
/// site), put on the whole window while that screen shows (see `WindowAppearance`).
///
/// Used instead of `.preferredColorScheme`, which takes the window over and, when the screen goes,
/// can leave it on the wrong look rather than the one chosen in Brand → Appearance, e.g. dark
/// after deleting the business (which goes back through the intro).
struct ScreenColorSchemeKey: PreferenceKey {
    static var defaultValue: ColorScheme? { nil }

    static func reduce(value: inout ColorScheme?, nextValue: () -> ColorScheme?) {
        value = value ?? nextValue()
    }
}

extension View {
    /// This screen's own look, light or dark, whatever Brand → Appearance says (nil: follow it).
    func screenColorScheme(_ scheme: ColorScheme?) -> some View {
        preference(key: ScreenColorSchemeKey.self, value: scheme)
    }
}

/// Puts the chosen appearance on the whole window, so sheets, full-screen covers and alerts follow
/// it too. (`.preferredColorScheme(nil)` doesn't always go back to the iPhone's setting.) A screen
/// with its own look (`screenColorScheme`) wins while it shows. This is the only thing that sets
/// the window's look, and it puts it back if anything else changes it.
struct WindowAppearance: UIViewRepresentable {
    let mode: AppearanceMode
    /// The showing screen's own look, if it has one.
    var screen: ColorScheme?

    func makeUIView(context: Context) -> Probe {
        let probe = Probe()
        probe.isUserInteractionEnabled = false
        probe.isAccessibilityElement = false
        return probe
    }

    func updateUIView(_ probe: Probe, context: Context) {
        switch screen {
        case .dark?: probe.style = .dark
        case .light?: probe.style = .light
        default: probe.style = mode.interfaceStyle
        }
    }

    final class Probe: UIView {
        var style: UIUserInterfaceStyle = .unspecified {
            didSet { if style != oldValue { apply(animated: true) } }
        }

        override init(frame: CGRect) {
            super.init(frame: frame)
            // Something else changed the window's look (nothing should): put the chosen one back.
            registerForTraitChanges([UITraitUserInterfaceStyle.self]) { (probe: Probe, _: UITraitCollection) in
                probe.apply(animated: false)
            }
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            apply(animated: false)
        }

        private func apply(animated: Bool) {
            guard let window, window.overrideUserInterfaceStyle != style else { return }
            let style = style
            if animated {
                UIView.transition(with: window, duration: 0.25, options: .transitionCrossDissolve) {
                    window.overrideUserInterfaceStyle = style
                }
            } else {
                window.overrideUserInterfaceStyle = style
            }
        }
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

    /// Cut to at most `limit` UTF-16 code units, without splitting a letter. The database rules
    /// measure `.length` in UTF-16 units, and Indic letters and emoji often take several, so a
    /// limit in Swift `Character`s isn't enough.
    func clipped(utf16 limit: Int) -> String {
        guard utf16.count > limit else { return self }
        var result = ""
        var used = 0
        for character in self {
            let size = character.utf16.count
            if used + size > limit { break }
            result.append(character)
            used += size
        }
        return result
    }

    /// A file-name-safe slug: "Diwali Sale!" → "Diwali-Sale".
    var fileSlug: String {
        components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
    }
}

extension Date {
    /// "Today", "Tomorrow" or "Mon, 12 Oct".
    var dayTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return "Today" }
        if calendar.isDateInTomorrow(self) { return "Tomorrow" }
        if calendar.isDateInYesterday(self) { return "Yesterday" }
        return formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}
