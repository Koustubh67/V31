import Foundation

/// `users/{uid}/profile`. The business and its brand kit: what templates fill in for you.
/// Only the name is required; everything else is optional and can be added later in Settings.
struct BusinessProfile: Codable, Hashable {
    var name: String
    var phone: String?
    /// Address or area, e.g. "MG Road, Pune".
    var address: String?
    /// Website or social handle, e.g. "@sharmasweets".
    var handle: String?
    /// "#RRGGBB". Templates use it for highlights.
    var brandColor: String
    /// ISO country code ("IN"), or "ZZ" for anywhere else.
    var country: String
    /// The state within the country ("MH"), when the country has regions.
    var region: String?
    /// The language templates are written in ("hi").
    var language: String
    var createdAt: Date
    var updatedAt: Date

    static let defaultBrandColor = "#E11D48"

    init(name: String, phone: String? = nil, address: String? = nil, handle: String? = nil,
         brandColor: String = BusinessProfile.defaultBrandColor, country: String = Regions.defaultCountryCode,
         region: String? = nil, language: String? = nil, createdAt: Date = .now, updatedAt: Date = .now) {
        self.name = name
        self.phone = phone
        self.address = address
        self.handle = handle
        self.brandColor = brandColor
        self.country = country
        self.region = region
        self.language = language ?? Regions.country(country).languages(in: region).first ?? "en"
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var countryInfo: Country { Regions.country(country) }
    var languageInfo: TemplateLanguage { TemplateLanguage.with(code: language) }

    /// "Maharashtra, India" or "Nepal".
    var placeTitle: String {
        let country = countryInfo
        if let region = country.region(region) { return "\(region.name), \(country.name)" }
        return country.name
    }

    /// Cleans every field to what the database rules accept.
    func sanitized(now: Date = .now) -> BusinessProfile {
        var copy = self
        copy.name = name.trimmed.clipped(utf16: 120)
        copy.phone = phone.map { $0.trimmed.clipped(utf16: 30) }.flatMap { $0.isEmpty ? nil : $0 }
        copy.address = address.map { $0.trimmed.clipped(utf16: 200) }.flatMap { $0.isEmpty ? nil : $0 }
        copy.handle = handle.map { $0.trimmed.clipped(utf16: 60) }.flatMap { $0.isEmpty ? nil : $0 }
        if !HexColor.isValid(brandColor) || brandColor.count != 7 { copy.brandColor = Self.defaultBrandColor }
        if copy.country.range(of: "^[A-Z]{2}$", options: .regularExpression) == nil { copy.country = Regions.elsewhere.code }
        if Regions.country(copy.country).region(copy.region) == nil { copy.region = nil }
        if !TemplateLanguage.all.contains(where: { $0.code == copy.language }) { copy.language = "en" }
        copy.updatedAt = now
        return copy
    }
}

extension BusinessProfile {
    // Profiles saved by earlier versions (currency, category, colours…) still open; extra fields are ignored.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        name = try c.decode(String.self, forKey: .name)
        phone = try c.decodeIfPresent(String.self, forKey: .phone)
        address = try c.decodeIfPresent(String.self, forKey: .address)
        handle = try c.decodeIfPresent(String.self, forKey: .handle)
        let color = try c.decodeIfPresent(String.self, forKey: .brandColor) ?? Self.defaultBrandColor
        brandColor = HexColor.isValid(color) && color.count == 7 ? color : Self.defaultBrandColor
        let country = try c.decodeIfPresent(String.self, forKey: .country) ?? Regions.defaultCountryCode
        self.country = country
        let region = try c.decodeIfPresent(String.self, forKey: .region)
        self.region = Regions.country(country).region(region) == nil ? nil : region
        let language = try c.decodeIfPresent(String.self, forKey: .language)
        self.language = language ?? Regions.country(country).languages(in: region).first ?? "en"
        createdAt = try c.decodeIfPresent(Date.self, forKey: .createdAt) ?? .now
        updatedAt = try c.decodeIfPresent(Date.self, forKey: .updatedAt) ?? .now
    }
}
