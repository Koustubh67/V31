import Foundation

/// Storefront links printed on QR codes / NFC tags.
///
/// - `localpulse://s/{businessId}[?tab=menu]` (custom scheme, works today)
/// - `https://<your-domain>/s/{businessId}` (universal link; needs Associated Domains,
///   planned with the App Clip in Phase 2)
enum DeepLink {
    static let scheme = "localpulse"

    static func businessId(from url: URL) -> String? {
        let parts: [String]
        switch url.scheme?.lowercased() {
        case scheme:
            parts = [url.host ?? ""] + url.pathComponents.filter { $0 != "/" }
        case "https":
            parts = url.pathComponents.filter { $0 != "/" }
        default:
            return nil
        }
        guard parts.count == 2, parts[0] == "s", isValidIdentifier(parts[1]) else { return nil }
        return parts[1]
    }

    /// Optional `?tab=menu|book|offers|rewards|info`, e.g. a table QR that opens straight to the menu.
    static func section(from url: URL) -> StorefrontSection? {
        let tab = URLComponents(url: url, resolvingAgainstBaseURL: false)?
            .queryItems?.first { $0.name == "tab" }?.value?.lowercased()
        switch tab {
        case "menu": return .menu
        case "book": return .book
        case "offers": return .offers
        case "rewards", "loyalty": return .loyalty
        case "info": return .info
        default: return nil
        }
    }

    static func url(forBusiness businessId: String) -> URL {
        URL(string: "\(scheme)://s/\(businessId)")!
    }

    /// Business IDs are short ASCII slugs. Anything else from a scanned code is ignored.
    static func isValidIdentifier(_ id: String) -> Bool {
        (1...64).contains(id.count) && id.allSatisfy { char in
            char.isASCII && (char.isLetter || char.isNumber || char == "_" || char == "-")
        }
    }
}
