#if DEBUG
import Foundation

/// A sweet shop in Pune with a few designs, for exploring the app without a backend.
/// Debug builds only.
enum SampleData {
    static func sweetShop(language: String? = nil) -> (profile: BusinessProfile, designs: [Design]) {
        let language = language ?? UserDefaults.standard.string(forKey: "RBLanguage") ?? "mr"
        // `-RBCountry US` moves the sample shop (for checking places other than India).
        let country = UserDefaults.standard.string(forKey: "RBCountry") ?? "IN"
        let profile = BusinessProfile(name: "Shree Krishna Sweets", phone: "98220 12345", address: "FC Road, Pune",
                                      handle: "@shreekrishnasweets", brandColor: "#C2410C", country: country,
                                      region: country == "IN" ? "MH" : nil, language: language)
        func make(_ template: DesignTemplate?, _ format: DesignFormat, minutesAgo: Double) -> Design? {
            guard let template else { return nil }
            var design = template.makeDesign(TemplateContext(format: format, language: language, brand: profile))
            design.updatedAt = Date.now.addingTimeInterval(-minutesAgo * 60)
            design.createdAt = design.updatedAt
            return design
        }
        let designs = [
            make(TemplateLibrary.template(id: "festival.newYear.offer"), .portrait, minutesAgo: 5),
            make(TemplateLibrary.template(id: "sale.mega"), .square, minutesAgo: 60),
            make(TemplateLibrary.template(id: "festival.makarSankranti.greeting"), .story, minutesAgo: 60 * 26),
            make(TemplateLibrary.template(id: "food.menu"), .poster, minutesAgo: 60 * 50),
            make(TemplateLibrary.template(id: "opening.grand"), .banner, minutesAgo: 60 * 80),
        ].compactMap { $0 }
        return (profile, designs)
    }
}
#endif
