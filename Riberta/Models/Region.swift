import Foundation

/// A language that templates can be written in.
struct TemplateLanguage: Identifiable, Hashable {
    let code: String
    /// English name, for the app's own screens.
    let name: String
    /// The name in its own script ("हिन्दी").
    let nativeName: String
    let script: Script

    var id: String { code }

    static let all: [TemplateLanguage] = [
        .init(code: "en", name: "English", nativeName: "English", script: .latin),
        .init(code: "hi", name: "Hindi", nativeName: "हिन्दी", script: .devanagari),
        .init(code: "mr", name: "Marathi", nativeName: "मराठी", script: .devanagari),
        .init(code: "gu", name: "Gujarati", nativeName: "ગુજરાતી", script: .gujarati),
        .init(code: "pa", name: "Punjabi", nativeName: "ਪੰਜਾਬੀ", script: .gurmukhi),
        .init(code: "bn", name: "Bengali", nativeName: "বাংলা", script: .bengali),
        .init(code: "or", name: "Odia", nativeName: "ଓଡ଼ିଆ", script: .odia),
        .init(code: "ta", name: "Tamil", nativeName: "தமிழ்", script: .tamil),
        .init(code: "te", name: "Telugu", nativeName: "తెలుగు", script: .telugu),
        .init(code: "kn", name: "Kannada", nativeName: "ಕನ್ನಡ", script: .kannada),
        .init(code: "ml", name: "Malayalam", nativeName: "മലയാളം", script: .malayalam),
        .init(code: "ur", name: "Urdu", nativeName: "اردو", script: .arabic),
        .init(code: "ne", name: "Nepali", nativeName: "नेपाली", script: .devanagari),
        .init(code: "ar", name: "Arabic", nativeName: "العربية", script: .arabic),
    ]

    static let english = all[0]

    static func with(code: String?) -> TemplateLanguage {
        all.first { $0.code == code } ?? english
    }

    /// Urdu and Arabic are written right to left.
    var isRightToLeft: Bool { code == "ur" || code == "ar" }
}

/// A part of a country with its own languages and festivals (Indian states and union territories).
struct CountryRegion: Identifiable, Hashable {
    /// ISO 3166-2 subdivision code without the country prefix ("MH" for Maharashtra).
    let code: String
    let name: String
    /// Most-used first. The first one is the default template language.
    let languages: [String]

    var id: String { code }
}

struct Country: Identifiable, Hashable {
    /// ISO 3166-1 alpha-2 ("IN").
    let code: String
    let name: String
    let languages: [String]
    let currencySymbol: String
    /// Empty when the whole country shares its languages and festivals.
    let regions: [CountryRegion]

    var id: String { code }

    func region(_ code: String?) -> CountryRegion? {
        guard let code else { return nil }
        return regions.first { $0.code == code }
    }

    /// The languages to offer first: the region's own, then the country's.
    func languages(in region: String?) -> [String] {
        var result = self.region(region)?.languages ?? []
        for code in languages where !result.contains(code) { result.append(code) }
        if !result.contains("en") { result.append("en") }
        return result
    }
}

/// Where the business is. Decides the default template language and which festivals come up.
enum Regions {
    static let india = Country(code: "IN", name: "India", languages: ["hi", "en"], currencySymbol: "₹", regions: [
        .init(code: "AN", name: "Andaman & Nicobar Islands", languages: ["hi", "bn", "en"]),
        .init(code: "AP", name: "Andhra Pradesh", languages: ["te", "en"]),
        .init(code: "AR", name: "Arunachal Pradesh", languages: ["en", "hi"]),
        .init(code: "AS", name: "Assam", languages: ["en", "bn", "hi"]),
        .init(code: "BR", name: "Bihar", languages: ["hi", "en"]),
        .init(code: "CH", name: "Chandigarh", languages: ["hi", "pa", "en"]),
        .init(code: "CT", name: "Chhattisgarh", languages: ["hi", "en"]),
        .init(code: "DH", name: "Dadra & Nagar Haveli and Daman & Diu", languages: ["gu", "hi", "en"]),
        .init(code: "DL", name: "Delhi", languages: ["hi", "en", "pa"]),
        .init(code: "GA", name: "Goa", languages: ["en", "mr", "hi"]),
        .init(code: "GJ", name: "Gujarat", languages: ["gu", "hi", "en"]),
        .init(code: "HR", name: "Haryana", languages: ["hi", "pa", "en"]),
        .init(code: "HP", name: "Himachal Pradesh", languages: ["hi", "en"]),
        .init(code: "JK", name: "Jammu & Kashmir", languages: ["ur", "hi", "en"]),
        .init(code: "JH", name: "Jharkhand", languages: ["hi", "en"]),
        .init(code: "KA", name: "Karnataka", languages: ["kn", "en"]),
        .init(code: "KL", name: "Kerala", languages: ["ml", "en"]),
        .init(code: "LA", name: "Ladakh", languages: ["hi", "en"]),
        .init(code: "LD", name: "Lakshadweep", languages: ["ml", "en"]),
        .init(code: "MP", name: "Madhya Pradesh", languages: ["hi", "en"]),
        .init(code: "MH", name: "Maharashtra", languages: ["mr", "hi", "en"]),
        .init(code: "MN", name: "Manipur", languages: ["en", "hi"]),
        .init(code: "ML", name: "Meghalaya", languages: ["en"]),
        .init(code: "MZ", name: "Mizoram", languages: ["en"]),
        .init(code: "NL", name: "Nagaland", languages: ["en"]),
        .init(code: "OR", name: "Odisha", languages: ["or", "hi", "en"]),
        .init(code: "PY", name: "Puducherry", languages: ["ta", "en"]),
        .init(code: "PB", name: "Punjab", languages: ["pa", "hi", "en"]),
        .init(code: "RJ", name: "Rajasthan", languages: ["hi", "en"]),
        .init(code: "SK", name: "Sikkim", languages: ["ne", "en", "hi"]),
        .init(code: "TN", name: "Tamil Nadu", languages: ["ta", "en"]),
        .init(code: "TG", name: "Telangana", languages: ["te", "ur", "en"]),
        .init(code: "TR", name: "Tripura", languages: ["bn", "en"]),
        .init(code: "UP", name: "Uttar Pradesh", languages: ["hi", "ur", "en"]),
        .init(code: "UT", name: "Uttarakhand", languages: ["hi", "en"]),
        .init(code: "WB", name: "West Bengal", languages: ["bn", "hi", "en"]),
    ])

    static let countries: [Country] = [
        india,
        Country(code: "NP", name: "Nepal", languages: ["ne", "en"], currencySymbol: "रू", regions: []),
        Country(code: "BD", name: "Bangladesh", languages: ["bn", "en"], currencySymbol: "৳", regions: []),
        Country(code: "PK", name: "Pakistan", languages: ["ur", "en"], currencySymbol: "Rs", regions: []),
        Country(code: "LK", name: "Sri Lanka", languages: ["en", "ta"], currencySymbol: "Rs", regions: []),
        Country(code: "AE", name: "United Arab Emirates", languages: ["en", "ar", "hi", "ml", "ur"], currencySymbol: "AED ", regions: []),
        Country(code: "SA", name: "Saudi Arabia", languages: ["ar", "en", "ur"], currencySymbol: "SAR ", regions: []),
        Country(code: "QA", name: "Qatar", languages: ["ar", "en"], currencySymbol: "QAR ", regions: []),
        Country(code: "KW", name: "Kuwait", languages: ["ar", "en"], currencySymbol: "KWD ", regions: []),
        Country(code: "OM", name: "Oman", languages: ["ar", "en"], currencySymbol: "OMR ", regions: []),
        Country(code: "BH", name: "Bahrain", languages: ["ar", "en"], currencySymbol: "BHD ", regions: []),
        Country(code: "SG", name: "Singapore", languages: ["en", "ta"], currencySymbol: "S$", regions: []),
        Country(code: "MY", name: "Malaysia", languages: ["en", "ta"], currencySymbol: "RM", regions: []),
        Country(code: "US", name: "United States", languages: ["en"], currencySymbol: "$", regions: []),
        Country(code: "GB", name: "United Kingdom", languages: ["en", "pa", "ur", "bn", "gu"], currencySymbol: "£", regions: []),
        Country(code: "CA", name: "Canada", languages: ["en", "pa"], currencySymbol: "$", regions: []),
        Country(code: "AU", name: "Australia", languages: ["en"], currencySymbol: "$", regions: []),
        Country(code: "NZ", name: "New Zealand", languages: ["en"], currencySymbol: "$", regions: []),
        Country(code: "ZA", name: "South Africa", languages: ["en"], currencySymbol: "R", regions: []),
        Country(code: "KE", name: "Kenya", languages: ["en"], currencySymbol: "KSh ", regions: []),
    ]

    /// Anywhere not listed: English templates and global festivals.
    static let elsewhere = Country(code: "ZZ", name: "Other country", languages: ["en"], currencySymbol: "$", regions: [])

    static func country(_ code: String?) -> Country {
        guard let code else { return elsewhere }
        return countries.first { $0.code == code } ?? elsewhere
    }

    /// Where a new business starts: the United States. The owner can pick their country (and,
    /// in India, their state) on the setup screen, which sets the template language and festivals.
    static let defaultCountryCode = "US"
}
