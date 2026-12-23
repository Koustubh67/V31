import Foundation
import FirebaseAuth

/// AI ideas: text for a design, or a caption to post with it.
///
/// The app never holds an AI key. It calls the Riberta Cloudflare Worker (`cloudflare/`),
/// which checks the user's Firebase ID token, applies rate limits, and asks Google Gemini.
/// What's sent: the owner's request, the shop's name and place, the design's name and size, and
/// the words on it. Never photos, the logo, the phone number or the address.
enum IdeaKind: String, Codable, CaseIterable, Identifiable {
    case text, caption

    var id: String { rawValue }

    var title: String {
        switch self {
        case .text: "Text for the design"
        case .caption: "Caption to post"
        }
    }

    /// Quick requests to tap instead of typing.
    var quickAsks: [String] {
        switch self {
        case .text: ["Catchy headline", "Offer line", "Festival greeting", "Shorter and bolder"]
        case .caption: ["For WhatsApp status", "For Instagram, with hashtags", "Short and simple"]
        }
    }

    var placeholder: String {
        switch self {
        case .text: "e.g. Diwali sale, 20% off on all sweets"
        case .caption: "e.g. Weekend offer, open till 10 pm"
        }
    }
}

/// The body of `POST /v1/suggest`. The Worker trims every field again on its side.
struct IdeaRequest: Encodable, Equatable {
    struct Shop: Encodable, Equatable {
        var name: String
        var place: String
    }

    struct DesignInfo: Encodable, Equatable {
        var name: String
        var format: String
        var texts: [String]
    }

    static let maxRequestLength = 300

    var kind: IdeaKind
    var language: String
    var request: String
    var shop: Shop
    var design: DesignInfo

    init(kind: IdeaKind, language: String, request: String, profile: BusinessProfile, design: Design) {
        self.kind = kind
        self.language = language
        self.request = request.trimmed.clipped(utf16: Self.maxRequestLength)
        shop = Shop(name: profile.name.clipped(utf16: 120), place: profile.placeTitle.clipped(utf16: 120))
        let texts = design.layers
            .filter { $0.kind == .text }
            .compactMap { $0.text?.trimmed }
            .filter { !$0.isEmpty }
            .prefix(12)
            .map { $0.clipped(utf16: 200) }
        self.design = DesignInfo(name: design.name.clipped(utf16: 120), format: design.format.rawValue, texts: Array(texts))
    }
}

enum IdeasError: LocalizedError, Equatable {
    case notConfigured, signedOut, offline, busy, refused, nothingFound, unavailable

    var errorDescription: String? {
        switch self {
        case .notConfigured: "Ask AI isn't set up in this build."
        case .signedOut: "Couldn't check your account. Close the app, open it again and try once more."
        case .offline: "You're offline. Connect to the internet and try again."
        case .busy: "Lots of people are asking right now. Wait a minute and try again."
        case .refused: "AI couldn't help with that. Try asking in another way."
        case .nothingFound: "No ideas for that. Ask about a post, an offer or a festival for your shop."
        case .unavailable: "Ideas aren't available right now. Try again in a moment."
        }
    }
}

protocol IdeasProviding {
    func ideas(for request: IdeaRequest) async throws -> [String]
}

enum Ideas {
    /// The Worker's address, from Info.plist (`RBIdeasEndpoint`, set in project.yml).
    static var endpoint: URL? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "RBIdeasEndpoint") as? String, !raw.isEmpty else { return nil }
        return URL(string: raw)
    }

    /// The real service, or sample ideas for the in-memory sample shop (which has no account).
    @MainActor
    static func provider(isDemo: Bool) -> any IdeasProviding {
        #if DEBUG
        if isDemo { return SampleIdeas() }
        #endif
        return RemoteIdeas(endpoint: endpoint, token: { try await Account.idToken() })
    }
}

/// Asks the Riberta Worker.
struct RemoteIdeas: IdeasProviding {
    let endpoint: URL?
    let token: () async throws -> String?
    var session: URLSession = .shared

    private struct Reply: Decodable {
        let suggestions: [String]
    }

    func ideas(for request: IdeaRequest) async throws -> [String] {
        guard let endpoint else { throw IdeasError.notConfigured }
        let idToken: String?
        do {
            idToken = try await token()
        } catch {
            throw (error as? URLError) != nil || (error as NSError).code == AuthErrorCode.networkError.rawValue
                ? IdeasError.offline : IdeasError.signedOut
        }
        guard let idToken else { throw IdeasError.signedOut }

        var urlRequest = URLRequest(url: endpoint, timeoutInterval: 45)
        urlRequest.httpMethod = "POST"
        urlRequest.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlRequest.setValue("Bearer \(idToken)", forHTTPHeaderField: "Authorization")
        urlRequest.httpBody = try JSONEncoder().encode(request)

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: urlRequest)
        } catch let error as URLError where error.code != .cancelled {
            throw [.badURL, .unsupportedURL].contains(error.code) ? IdeasError.notConfigured : IdeasError.offline
        }

        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200:
            guard let reply = try? JSONDecoder().decode(Reply.self, from: data) else { throw IdeasError.unavailable }
            let ideas = reply.suggestions.map(\.trimmed).filter { !$0.isEmpty }
            if ideas.isEmpty { throw IdeasError.nothingFound }
            return ideas
        case 401: throw IdeasError.signedOut
        case 422: throw IdeasError.refused
        case 429, 503: throw IdeasError.busy
        default: throw IdeasError.unavailable
        }
    }
}

#if DEBUG
/// Ready-made ideas for the sample shop, which works offline without an account.
struct SampleIdeas: IdeasProviding {
    func ideas(for request: IdeaRequest) async throws -> [String] {
        try await Task.sleep(for: .milliseconds(700))
        let name = request.shop.name
        if SampleData.isShowcase { return Self.showcase(request.kind, name: name) }
        switch request.kind {
        case .text:
            return ["Diwali Dhamaka Sale", "Sweet deals, sweeter smiles", "Flat 20% off on all sweets",
                    "Fresh mithai every morning", "Celebrate with \(name)", "Order now for festive gifting"]
        case .caption:
            return [
                "✨ This Diwali, make every moment sweeter! Flat 20% off on all sweets at \(name). Visit us today or call to order. 🪔 #Diwali #Sweets #FestiveOffer",
                "Fresh mithai, made with pure ghee every morning. 🍬 Gift boxes ready for Diwali. Order now! #DiwaliGifts #ShopLocal",
                "Our festive sale is on! 🎉 Come in this weekend and pick your favourites. #Sale #Diwali",
            ]
        }
    }

    /// Ideas for the showcase bakery (`-RBShowcase YES`), in English.
    private static func showcase(_ kind: IdeaKind, name: String) -> [String] {
        switch kind {
        case .text:
            return ["New Year, fresh bakes", "20% off all cakes this week", "Baked fresh every morning",
                    "Treat yourself today", "Celebrate with \(name)", "Order your party cake now"]
        case .caption:
            return [
                "🎉 Start the new year sweet! 20% off all cakes at \(name) this week. Visit us or call to order. #NewYear #Bakery #ShopLocal",
                "Fresh bread and pastries, baked every morning. 🥐 Come early for the best pick! #FreshBakes #Bakery",
                "Our New Year sale is on! 🎊 Pick up your favourites this weekend. #Sale #NewYear",
            ]
        }
    }
}
#endif
