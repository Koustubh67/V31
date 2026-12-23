#if DEBUG
import Foundation

/// Sample shops with a few designs, for exploring the app without a backend. Debug builds only.
enum SampleData {
    /// `-RBShowcase YES`: the App Store screenshots and the promo video use a bakery in the US, in
    /// English, so they read the same in every country. It also hides the "sample" banner.
    static var isShowcase: Bool { UserDefaults.standard.bool(forKey: "RBShowcase") }

    /// The sample shop for this launch: the showcase bakery, or the sweet shop in Pune.
    static func shop() -> (profile: BusinessProfile, designs: [Design]) {
        isShowcase ? bakery() : sweetShop()
    }

    /// A sweet shop in Pune, with templates in Marathi unless `-RBLanguage` says otherwise.
    static func sweetShop(language: String? = nil) -> (profile: BusinessProfile, designs: [Design]) {
        let language = language ?? UserDefaults.standard.string(forKey: "RBLanguage") ?? "mr"
        // `-RBCountry US` moves the sample shop (for checking places other than India).
        let country = UserDefaults.standard.string(forKey: "RBCountry") ?? "IN"
        let profile = BusinessProfile(name: "Shree Krishna Sweets", phone: "98220 12345", address: "FC Road, Pune",
                                      handle: "@shreekrishnasweets", brandColor: "#C2410C", country: country,
                                      region: country == "IN" ? "MH" : nil, language: language)
        return (profile, designs(for: profile, [
            ("festival.newYear.offer", .portrait, 5),
            ("sale.mega", .square, 60),
            ("festival.makarSankranti.greeting", .story, 60 * 26),
            ("food.menu", .poster, 60 * 50),
            ("opening.grand", .banner, 60 * 80),
        ]))
    }

    /// The showcase shop: a bakery in San Francisco, in English. The phone number is in the
    /// 555-01xx range kept for fiction.
    static func bakery() -> (profile: BusinessProfile, designs: [Design]) {
        let profile = BusinessProfile(name: "Golden Crust Bakery", phone: "(415) 555-0142",
                                      address: "Market Street, San Francisco", handle: "@goldencrustbakery",
                                      brandColor: "#B45309", country: "US", region: nil, language: "en")
        return (profile, designs(for: profile, [
            ("festival.newYear.offer", .portrait, 5),
            ("sale.mega", .square, 60),
            ("festival.valentinesDay.greeting", .story, 60 * 26),
            ("food.menu", .poster, 60 * 50),
            ("opening.grand", .banner, 60 * 80),
        ]))
    }

    /// Designs made from template IDs, newest first, each last edited `minutesAgo`.
    private static func designs(for profile: BusinessProfile,
                                _ list: [(id: String, format: DesignFormat, minutesAgo: Int)]) -> [Design] {
        list.compactMap { item in
            guard let template = TemplateLibrary.template(id: item.id) else { return nil }
            var design = template.makeDesign(TemplateContext(format: item.format, language: profile.language, brand: profile))
            design.updatedAt = Date.now.addingTimeInterval(-Double(item.minutesAgo) * 60)
            design.createdAt = design.updatedAt
            return design
        }
    }
}
#endif
