import XCTest
@testable import Riberta

/// Every template has to work in every size, every language and every script, filled in with
/// any business's details. (`TemplateContactSheets` renders them for a visual check.)
@MainActor
final class TemplateTests: XCTestCase {
    private func profile(language: String, phone: String? = "98220 12345", address: String? = "FC Road, Pune") -> BusinessProfile {
        BusinessProfile(name: "Shree Krishna Sweets", phone: phone, address: address, handle: "@shreekrishna",
                        brandColor: "#C2410C", country: "IN", region: "MH", language: language)
    }

    private var allTemplates: [DesignTemplate] {
        TemplateLibrary.generic + Festivals.all.flatMap { TemplateLibrary.templates(for: $0) }
    }

    func testEveryTemplateBuildsInEverySizeAndLanguage() {
        let fonts = Set(FontCatalog.available.map(\.id))
        for template in allTemplates {
            for format in DesignFormat.allCases {
                for language in TemplateLanguage.all {
                    let ctx = TemplateContext(format: format, language: language.code, brand: profile(language: language.code))
                    let design = template.makeDesign(ctx)
                    let label = "\(template.id) \(format.rawValue) \(language.code)"
                    XCTAssertEqual(design.format, format, label)
                    XCTAssertEqual(design.templateId, template.id, label)
                    XCTAssertEqual(design.language, language.code, label)
                    XCTAssertFalse(design.layers.isEmpty, label)
                    XCTAssertLessThanOrEqual(design.layers.count, Design.maxLayers, label)
                    XCTAssertEqual(Set(design.layers.map(\.id)).count, design.layers.count, "\(label): layer IDs repeat")
                    for layer in design.layers where layer.kind == .text {
                        XCTAssertFalse((layer.text ?? "").trimmed.isEmpty, "\(label): empty text")
                        XCTAssertTrue(fonts.contains(layer.font ?? ""), "\(label): font \(layer.font ?? "nil") isn't on this iPhone")
                        XCTAssertFalse((layer.text ?? "").contains("{"), "\(label): unfilled placeholder in \(layer.text ?? "")")
                        // Text boxes stay on the canvas, so nothing is cut off when exported.
                        if layer.rotation == 0 {
                            let frame = layer.frame, canvas = design.canvasSize
                            XCTAssertTrue(frame.minX >= -1 && frame.maxX <= canvas.width + 1 && frame.minY >= -1 && frame.maxY <= canvas.height + 1,
                                          "\(label): \"\(layer.text ?? "")\" sits off the canvas at \(frame)")
                        }
                    }
                }
            }
        }
    }

    /// Text boxes in a template shouldn't sit on top of one another.
    func testTextBoxesDontOverlap() {
        for template in allTemplates {
            for format in DesignFormat.allCases {
                let design = template.makeDesign(TemplateContext(format: format, language: "en", brand: profile(language: "en"), hasLogo: true))
                let texts = design.layers.filter { $0.kind == .text && $0.rotation == 0 }
                for (i, a) in texts.enumerated() {
                    for b in texts[(i + 1)...] {
                        let overlap = a.frame.intersection(b.frame)
                        guard !overlap.isNull else { continue }
                        let smaller = min(a.frame.width * a.frame.height, b.frame.width * b.frame.height)
                        XCTAssertLessThan(overlap.width * overlap.height / smaller, 0.2,
                                          "\(template.id) \(format.rawValue): \"\(a.text ?? "")\" overlaps \"\(b.text ?? "")\"")
                    }
                }
            }
        }
    }

    func testTheBusinessDetailsAreFilledIn() {
        let design = TemplateLibrary.megaSale.makeDesign(TemplateContext(format: .square, language: "hi", brand: profile(language: "hi")))
        let text = design.layers.compactMap(\.text).joined(separator: "\n")
        XCTAssertTrue(text.contains("Shree Krishna Sweets"))
        XCTAssertTrue(text.contains("98220 12345"))
        XCTAssertTrue(text.contains("FC Road, Pune"))
        XCTAssertTrue(text.contains("मेगा सेल"), "Written in Hindi")
    }

    func testABusinessWithOnlyANameStillGetsCompleteTemplates() {
        let bare = BusinessProfile(name: "Tea", country: "IN", language: "en")
        for template in allTemplates {
            let design = template.makeDesign(TemplateContext(format: .portrait, language: "en", brand: bare))
            for layer in design.layers where layer.kind == .text {
                XCTAssertFalse((layer.text ?? "").trimmed.isEmpty, "\(template.id): empty text without phone/address")
                XCTAssertFalse((layer.text ?? "").contains("📞 ·"), "\(template.id): a dangling separator")
            }
        }
    }

    func testTheLogoAppearsOnlyWhenThereIsOne() {
        let ctx = TemplateContext(format: .square, language: "en", brand: profile(language: "en"))
        let festival = try! XCTUnwrap(Festivals.festival("diwali"))
        let template = TemplateLibrary.templates(for: festival)[0]
        XCTAssertFalse(template.makeDesign(ctx).layers.contains { $0.imageId == LocalMediaStore.logoId })
        let withLogo = TemplateContext(format: .square, language: "en", brand: profile(language: "en"), hasLogo: true)
        XCTAssertTrue(template.makeDesign(withLogo).layers.contains { $0.imageId == LocalMediaStore.logoId })
    }

    func testTemplatesCanBeFoundByID() {
        let ids = allTemplates.map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count, "Template IDs are unique")
        for id in ids {
            XCTAssertEqual(TemplateLibrary.template(id: id)?.id, id)
        }
        XCTAssertNil(TemplateLibrary.template(id: "festival.nope.greeting"))
        XCTAssertNil(TemplateLibrary.template(id: "nope"))
    }

    func testEveryCategoryHasTemplates() {
        for category in TemplateCategory.allCases where category != .festival {
            XCTAssertFalse(TemplateLibrary.templates(in: category).isEmpty, "\(category)")
        }
    }

    func testEachTemplateMakesAFreshCopy() {
        let ctx = TemplateContext(format: .square, language: "en", brand: profile(language: "en"))
        let a = TemplateLibrary.megaSale.makeDesign(ctx), b = TemplateLibrary.megaSale.makeDesign(ctx)
        XCTAssertNotEqual(a.id, b.id)
        XCTAssertTrue(Set(a.layers.map(\.id)).isDisjoint(with: b.layers.map(\.id)))
    }

    // MARK: - Languages, phrases and fonts

    func testEveryPhraseIsTranslatedIntoEveryLanguage() {
        XCTAssertEqual(Set(Phrasebook.languages), Set(TemplateLanguage.all.map(\.code)))
        for key in Phrasebook.keys {
            let english = Phrasebook.text(key, "en")
            for language in TemplateLanguage.all {
                XCTAssertTrue(Phrasebook.has(key, language.code), "\(key) has no \(language.name)")
                let text = Phrasebook.text(key, language.code)
                XCTAssertFalse(text.trimmed.isEmpty, "\(key) is empty in \(language.name)")
                for placeholder in ["{n}", "{name}"] where english.contains(placeholder) {
                    XCTAssertTrue(text.contains(placeholder), "\(key) in \(language.name) lost \(placeholder)")
                }
                if language.code != "en", language.script != .latin {
                    XCTAssertEqual(Script.detect(text), language.script, "\(key) in \(language.name) isn't in its script: \(text)")
                }
            }
        }
    }

    func testEveryFestivalHasAGreeting() {
        for festival in Festivals.all {
            XCTAssertTrue(Phrasebook.has(festival.greetingKey, "en"), "\(festival.id) has no greeting")
        }
    }

    /// Every phrase key the template code asks for exists (a typo would show the key itself).
    func testEveryPhraseTheTemplatesUseExists() throws {
        let folder = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .appending(path: "Riberta/Templates")
        let keys = Set(Phrasebook.keys)
        let regex = try NSRegularExpression(pattern: #"\bt\("([A-Za-z.]+)""#)
        var used = 0
        for file in ["TemplateLibrary.swift", "FestivalTemplates.swift", "TemplateKit.swift"] {
            let source = try String(contentsOf: folder.appending(path: file), encoding: .utf8)
            for match in regex.matches(in: source, range: NSRange(source.startIndex..., in: source)) {
                let key = String(source[Range(match.range(at: 1), in: source)!])
                XCTAssertTrue(keys.contains(key), "\(file) uses \"\(key)\", which isn't in Phrasebook.json")
                used += 1
            }
        }
        XCTAssertGreaterThan(used, 40)
    }

    func testEveryCatalogFontIsOnThisIPhone() {
        XCTAssertEqual(FontCatalog.missing.map(\.id), [], "Fonts in the catalog that iOS doesn't have")
    }

    func testEveryScriptHasFontsInEveryStyleItNeeds() {
        for language in TemplateLanguage.all {
            let own = FontCatalog.available.filter { $0.script == language.script }
            XCTAssertFalse(own.isEmpty, "\(language.name) has no fonts")
            for style in [FontChoice.Style.display, .bold] {
                let id = FontCatalog.font(style, for: language.script)
                XCTAssertTrue(own.contains { $0.id == id } || language.script == .latin,
                              "\(language.name) \(style) falls back to \(id)")
            }
        }
    }

    func testScriptDetection() {
        XCTAssertEqual(Script.detect("Big sale"), .latin)
        XCTAssertEqual(Script.detect("मेगा सेल 50%"), .devanagari)
        XCTAssertEqual(Script.detect("மெகா சேல்"), .tamil)
        XCTAssertEqual(Script.detect("عيد مبارك"), .arabic)
        XCTAssertEqual(Script.detect("₹499"), .latin)
    }

    // MARK: - Places

    func testEveryPlaceOffersLanguagesTheAppHas() {
        let codes = Set(TemplateLanguage.all.map(\.code))
        for country in Regions.countries + [Regions.elsewhere] {
            XCTAssertTrue(country.code.range(of: #"^[A-Z]{2}$"#, options: .regularExpression) != nil, country.code)
            XCTAssertTrue(Set(country.languages).isSubset(of: codes), "\(country.name): \(country.languages)")
            for region in country.regions {
                XCTAssertTrue(region.code.range(of: #"^[A-Z0-9]{1,10}$"#, options: .regularExpression) != nil, region.code)
                XCTAssertFalse(region.languages.isEmpty, region.name)
                XCTAssertTrue(Set(region.languages).isSubset(of: codes), "\(region.name): \(region.languages)")
            }
        }
        XCTAssertEqual(Regions.india.regions.count, 36, "28 states and 8 union territories")
    }

    func testTheDefaultLanguageFollowsThePlace() {
        XCTAssertEqual(BusinessProfile(name: "A", country: "IN", region: "MH").language, "mr")
        XCTAssertEqual(BusinessProfile(name: "A", country: "IN", region: "TN").language, "ta")
        XCTAssertEqual(BusinessProfile(name: "A", country: "IN", region: "WB").language, "bn")
        XCTAssertEqual(BusinessProfile(name: "A", country: "NP").language, "ne")
        XCTAssertEqual(Regions.country("AE").languages(in: nil).prefix(2), ["en", "ar"], "UAE: English first, Arabic offered")
        XCTAssertEqual(BusinessProfile(name: "A", country: "US").language, "en")
    }

    func testANewBusinessStartsInTheUnitedStates() {
        let profile = BusinessProfile(name: "A")
        XCTAssertEqual(profile.country, "US")
        XCTAssertEqual(profile.language, "en")
    }
}
