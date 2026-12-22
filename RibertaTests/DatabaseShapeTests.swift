import XCTest
@testable import Riberta

/// `firebase/database.rules.json` whitelists every field (`"$other": false`) and checks every
/// value. If the app wrote something the rules don't allow, saves would fail on merchants'
/// phones ("Couldn't save"), so these tests check what the app writes against the rules file
/// itself. When a model changes, update the rules, then redeploy them (`npm run deploy`).
final class DatabaseShapeTests: XCTestCase {
    private var rules: RulesChecker!
    private let uid = "Ownr7mQ2xYc9LpT4vB1nK8sD3fGh"

    override func setUpWithError() throws {
        rules = try RulesChecker.load()
    }

    private func encoded<T: Encodable>(_ value: T) throws -> Any {
        try DatabaseCoding.encode(value)
    }

    private func assertAccepted<T: Encodable>(_ value: T, at path: String, _ message: String = "",
                                              file: StaticString = #filePath, line: UInt = #line) throws {
        let problems = rules.problems(writing: try encoded(value), at: path)
        XCTAssertTrue(problems.isEmpty, "\(message) The rules would refuse this:\n" + problems.prefix(12).joined(separator: "\n"),
                      file: file, line: line)
    }

    private func profile(language: String = "mr") -> BusinessProfile {
        BusinessProfile(name: "Shree Krishna Sweets", phone: "98220 12345", address: "FC Road, Pune", handle: "@shreekrishna",
                        brandColor: "#C2410C", country: "IN", region: "MH", language: language)
    }

    // MARK: - The rules file and the models agree

    func testEnumsInTheRulesMatchTheApp() throws {
        func values(_ path: String) -> Set<String> {
            RulesChecker.enumValues(in: rules.node(path)?[".validate"] as? String ?? "")
        }
        let design = "users/$uid/designs/$id"
        XCTAssertEqual(values("\(design)/format"), Set(DesignFormat.allCases.map(\.rawValue)))
        XCTAssertEqual(values("\(design)/background/kind"), Set(DesignBackground.Kind.allCases.map(\.rawValue)))
        XCTAssertEqual(values("\(design)/layers/$index/kind"), Set(DesignLayer.Kind.allCases.map(\.rawValue)))
        XCTAssertEqual(values("\(design)/layers/$index/align"), Set(TextAlign.allCases.map(\.rawValue)))
        XCTAssertEqual(values("\(design)/layers/$index/shape"), Set(ShapeKind.allCases.map(\.rawValue)))
    }

    func testEveryLayerFieldHasARule() throws {
        var layer = DesignLayer(kind: .text, x: 1, y: 1, width: 1, height: 1)
        layer.locked = true
        layer.text = "a"; layer.font = "f"; layer.fontSize = 1; layer.color = "#FFFFFF"; layer.align = .center
        layer.letterSpacing = 0; layer.lineSpacing = 0; layer.highlight = "#000000"; layer.shadow = true
        layer.shape = .star; layer.fill = "#000000"; layer.stroke = "#000000"; layer.strokeWidth = 1; layer.cornerRadius = 1
        layer.imageId = "x"; layer.emoji = "⭐️"
        let written = Set(try XCTUnwrap(encoded(layer) as? [String: Any]).keys)
        let ruled = Set(try XCTUnwrap(rules.node("users/$uid/designs/$id/layers/$index")).keys.filter { !$0.hasPrefix(".") && !$0.hasPrefix("$") })
        XCTAssertEqual(written, ruled, "Every layer field needs a rule, and every rule a field")
    }

    // MARK: - Profile and session

    func testProfileIsAccepted() throws {
        try assertAccepted(profile(), at: "users/\(uid)/profile")
        try assertAccepted(BusinessProfile(name: "Tea", country: "IN"), at: "users/\(uid)/profile", "A name is all a new business needs.")
        for country in Regions.countries + [Regions.elsewhere] {
            for region in [nil] + country.regions.map(\.code) {
                let profile = BusinessProfile(name: "Shop", country: country.code, region: region)
                try assertAccepted(profile, at: "users/\(uid)/profile", "\(country.code)/\(region ?? "-")")
            }
        }
    }

    func testSanitizedProfileIsAlwaysAccepted() throws {
        var messy = profile()
        messy.name = "  " + String(repeating: "श्री कृष्ण 🍬 ", count: 40)   // far too long, with emoji
        messy.phone = String(repeating: "9", count: 50)
        messy.address = "   "
        messy.handle = String(repeating: "@", count: 100)
        messy.brandColor = "orange"
        messy.country = "in"   // lower case isn't a country code
        messy.region = "Nowhere"
        messy.language = "xx"
        let clean = messy.sanitized()
        try assertAccepted(clean, at: "users/\(uid)/profile")
        XCTAssertNil(clean.address, "Blank details are left out, not stored empty")
        XCTAssertEqual(clean.brandColor, BusinessProfile.defaultBrandColor)
    }

    @MainActor
    func testSessionIsAccepted() throws {
        try assertAccepted(SessionInfo.current(signedInAt: .now.addingTimeInterval(-86_400)), at: "users/\(uid)/session")
    }

    // MARK: - Designs

    /// Every template, in every size, is accepted as it comes out of the template, before any
    /// clean-up, and the clean-up doesn't change it.
    @MainActor
    func testEveryTemplateInEverySizeIsAccepted() throws {
        let languages = TemplateLanguage.all.map(\.code)
        let templates = TemplateLibrary.generic + Festivals.all.flatMap { TemplateLibrary.templates(for: $0) }
        var checked = 0
        for (index, template) in templates.enumerated() {
            for format in DesignFormat.allCases {
                let language = languages[(index + checked) % languages.count]
                for hasLogo in [false, true] {
                    let ctx = TemplateContext(format: format, language: language, brand: profile(language: language), hasLogo: hasLogo)
                    let design = template.makeDesign(ctx)
                    let problems = rules.problems(writing: try encoded(design), at: "users/\(uid)/designs/\(design.id)")
                    XCTAssertTrue(problems.isEmpty, "\(template.id) \(format) \(language): \(problems.prefix(5))")
                    let clean = design.sanitized()
                    XCTAssertEqual(clean.layers, design.layers, "\(template.id) \(format): sanitizing changed the layers")
                    XCTAssertEqual(clean.background, design.background, "\(template.id) \(format): sanitizing changed the background")
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 1_000)
    }

    func testBlankDesignIsAccepted() throws {
        for format in DesignFormat.allCases {
            let blank = TemplateLibrary.blank(format: format, language: "hi")
            try assertAccepted(blank, at: "users/\(uid)/designs/\(blank.id)", format.rawValue)
        }
    }

    /// Whatever happens while editing (dragging off the canvas, NaN from a gesture, a pasted
    /// novel, a bad colour), a sanitized design is always accepted.
    func testSanitizedDesignIsAlwaysAccepted() throws {
        var layers: [DesignLayer] = []
        for index in 0..<150 {
            var layer = DesignLayer(id: index == 0 ? "bad id!" : "L\(index)", kind: .text,
                                    x: index.isMultiple(of: 2) ? .infinity : -99_999, y: .nan, width: 0, height: 1e9,
                                    rotation: 1_000, opacity: 7)
            layer.text = String(repeating: "👨‍👩‍👧‍👦 दिवाळी ", count: 300)
            layer.font = String(repeating: "F", count: 200)
            layer.fontSize = -4
            layer.color = "#12"
            layer.letterSpacing = 9_999
            layer.lineSpacing = -9_999
            layer.highlight = "transparent"
            layer.fill = "#ZZZZZZ"
            layer.stroke = "#FFFFFF80"
            layer.strokeWidth = .nan
            layer.cornerRadius = -1
            layer.imageId = "../../secret"
            layer.emoji = String(repeating: "🎉", count: 30)
            layers.append(layer)
        }
        var background = DesignBackground(kind: .gradient, color: "blue", color2: nil, angle: 9_000, imageId: "a/b", dim: 3)
        var design = Design(name: "   ", format: .story, background: background, layers: layers, templateId: String(repeating: "t", count: 200), language: "Marathi")
        var clean = design.sanitized()
        try assertAccepted(clean, at: "users/\(uid)/designs/\(clean.id)")
        XCTAssertEqual(clean.layers.count, Design.maxLayers)
        XCTAssertEqual(clean.background.kind, .solid, "A gradient without a second colour becomes solid")
        XCTAssertEqual(clean.name, DesignFormat.story.title, "An empty name gets a default")

        background = DesignBackground(kind: .image, color: "#000000", imageId: nil, dim: 0.5)
        design.background = background
        clean = design.sanitized()
        XCTAssertEqual(clean.background.kind, .solid, "A photo background without a photo becomes solid")
    }

    // MARK: - Coding details

    func testDatesAreStoredAsWholeMilliseconds() throws {
        let date = Date(timeIntervalSince1970: 1_773_558_000.123_456)
        let design = Design(name: "D", format: .square, background: .solid("#FFFFFF"), createdAt: date, updatedAt: date)
        let object = try XCTUnwrap(encoded(design) as? [String: Any])
        XCTAssertEqual((object["createdAt"] as? NSNumber)?.int64Value, 1_773_558_000_123)
    }

    func testOptionalFieldsAreLeftOutNotStoredEmpty() throws {
        let layer = DesignLayer(kind: .sticker, x: 1, y: 1, width: 1, height: 1)
        let object = try XCTUnwrap(encoded(layer) as? [String: Any])
        XCTAssertEqual(Set(object.keys), ["id", "kind", "x", "y", "width", "height", "rotation", "opacity"])
    }
}
