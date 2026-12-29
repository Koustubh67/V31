import CoreImage
import UIKit

/// What a QR code on a design does when a customer scans it.
enum QRContent: String, CaseIterable, Identifiable {
    case link, phone, text

    var id: String { rawValue }

    /// Longer codes get too dense to scan from a poster.
    static let maxLength = 300

    var title: String {
        switch self {
        case .link: "Link"
        case .phone: "Phone"
        case .text: "Text"
        }
    }

    var placeholder: String {
        switch self {
        case .link: "e.g. yourshop.com/menu"
        case .phone: "Phone number"
        case .text: "e.g. Show this for 10% off"
        }
    }

    var hint: String {
        switch self {
        case .link: "Opens your website, menu, map or social page."
        case .phone: "Starts a call to your shop. Include the country code if customers call from abroad."
        case .text: "Shows this text on the customer's phone."
        }
    }

    /// The text stored in the code, or nil while what's typed isn't usable yet.
    func payload(_ input: String) -> String? {
        let value = input.trimmed
        guard !value.isEmpty, value.utf16.count <= Self.maxLength else { return nil }
        switch self {
        case .link:
            guard !value.contains(where: \.isWhitespace) else { return nil }
            let full = value.contains("://") ? value : "https://\(value)"
            guard let url = URLComponents(string: full), let scheme = url.scheme?.lowercased(),
                  ["http", "https"].contains(scheme), url.user == nil,
                  let host = url.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".") else { return nil }
            // `url.string` rather than what was typed, so letters outside ASCII are encoded.
            return url.string
        case .phone:
            guard value.allSatisfy({ $0.isNumber || $0.isWhitespace || "+-().".contains($0) }) else { return nil }
            let digits = value.compactMap(\.wholeNumberValue).map(String.init).joined()
            guard (3...15).contains(digits.count) else { return nil }
            return "tel:" + (value.hasPrefix("+") ? "+" : "") + digits
        case .text:
            return value
        }
    }

    /// Starts the field with what the brand kit already has.
    func suggestion(for profile: BusinessProfile) -> String {
        switch self {
        case .link:
            guard let handle = profile.handle, !handle.contains("@"), payload(handle) != nil else { return "" }
            return handle
        case .phone: return profile.phone ?? ""
        case .text: return ""
        }
    }
}

/// Makes QR codes on the iPhone itself; nothing is sent anywhere.
enum QRCode {
    /// Marks a layer's image as a QR code (see `DesignLayer.isQRCode`).
    static let idPrefix = "qr-"

    static func newId() -> String { idPrefix + UUID().uuidString }

    /// Black on white with the standard margin of 4 modules, so it scans on any background.
    /// Every module is a whole number of pixels, which keeps the edges sharp in print.
    static func image(_ payload: String, side: CGFloat = 1400) -> UIImage? {
        guard let filter = CIFilter(name: "CIQRCodeGenerator") else { return nil }
        filter.setValue(Data(payload.utf8), forKey: "inputMessage")
        filter.setValue("M", forKey: "inputCorrectionLevel")
        guard let output = filter.outputImage,
              let code = CIContext().createCGImage(output, from: output.extent) else { return nil }
        // Core Image already leaves 1 module of margin around the code.
        let margin = 3
        let modules = code.width + margin * 2
        let pixels = max(1, Int(side) / modules)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        // Not opaque, so LocalMediaStore keeps it as PNG: JPEG would blur the edges.
        format.opaque = false
        format.preferredRange = .standard
        let size = CGSize(width: modules * pixels, height: modules * pixels)
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            UIColor.white.setFill()
            context.fill(CGRect(origin: .zero, size: size))
            context.cgContext.interpolationQuality = .none
            UIImage(cgImage: code).draw(in: CGRect(x: margin * pixels, y: margin * pixels,
                                                   width: code.width * pixels, height: code.width * pixels))
        }
    }
}
