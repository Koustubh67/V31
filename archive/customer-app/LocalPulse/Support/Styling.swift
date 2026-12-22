import SwiftUI
import UIKit
import CoreImage.CIFilterBuiltins

extension Color {
    /// `#RRGGBB` → Color. Falls back to the app accent for anything malformed.
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") { value.removeFirst() }
        guard value.count == 6, let rgb = UInt64(value, radix: 16) else {
            self = .accentColor
            return
        }
        self.init(
            red: Double((rgb >> 16) & 0xFF) / 255,
            green: Double((rgb >> 8) & 0xFF) / 255,
            blue: Double(rgb & 0xFF) / 255
        )
    }
}

extension Double {
    func currency(_ code: String) -> String {
        formatted(.currency(code: code).precision(.fractionLength(0...2)))
    }
}

enum QRCode {
    static func image(for payload: String) -> UIImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(payload.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 12, y: 12)),
              let cgImage = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return UIImage(cgImage: cgImage)
    }
}

/// Checkout details remembered on this device only (cleared by "Erase data on this iPhone").
enum CustomerProfileKey {
    static let name = "customer.name"
    static let phone = "customer.phone"
}

enum InputRules {
    static let maxNameLength = 40
    static let maxNoteLength = 200
    static let maxTableLength = 10

    static func cleanedName(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty, name.count <= maxNameLength else { return nil }
        return name
    }

    /// Accepts digits, spaces, "+", "-", "(", ")" — 6 to 20 characters.
    static func cleanedPhone(_ raw: String) -> String? {
        let phone = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let allowed = CharacterSet(charactersIn: "0123456789+-() ")
        guard (6...20).contains(phone.count),
              phone.unicodeScalars.allSatisfy(allowed.contains),
              phone.filter(\.isNumber).count >= 6 else { return nil }
        return phone
    }
}
