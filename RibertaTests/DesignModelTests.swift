import XCTest
import UIKit
@testable import Riberta

final class DesignModelTests: XCTestCase {
    private let date = Date(timeIntervalSince1970: 1_781_000_000)

    private func sample() -> Design {
        var text = DesignLayer(id: "T1", kind: .text, x: 500, y: 200, width: 800, height: 150, rotation: -8, opacity: 0.9)
        text.text = "दिवाळी\nधमाका"; text.font = "KohinoorDevanagari-Semibold"; text.fontSize = 120; text.color = "#FFFFFF"
        text.align = .center; text.letterSpacing = 2; text.highlight = "#00000066"; text.shadow = true
        var shape = DesignLayer(id: "S1", kind: .shape, x: 500, y: 600, width: 300, height: 300)
        shape.shape = .burst; shape.fill = "#FACC15"; shape.locked = true
        var photo = DesignLayer(id: "P1", kind: .image, x: 500, y: 500, width: 400, height: 500)
        photo.shape = .arch; photo.imageId = "photo-1"
        var sticker = DesignLayer(id: "E1", kind: .sticker, x: 100, y: 100, width: 120, height: 120, rotation: 15)
        sticker.emoji = "🪔"
        return Design(id: "D1", name: "Diwali", format: .portrait, background: .gradient("#7C2D12", "#F59E0B", angle: 160),
                      layers: [shape, photo, text, sticker], templateId: "festival.diwali.offer", language: "mr",
                      createdAt: date, updatedAt: date)
    }

    func testRoundTripThroughTheDatabaseFormat() throws {
        let design = sample()
        let decoded = try DatabaseCoding.decode(Design.self, from: DatabaseCoding.encode(design))
        XCTAssertEqual(decoded, design)
    }

    /// The Realtime Database hands back a list as a map ("0", "1", … "10") when it has gaps.
    func testLayersStoredAsAMapKeepTheirOrder() throws {
        var object = try XCTUnwrap(DatabaseCoding.encode(sample()) as? [String: Any])
        let layers = try XCTUnwrap(object["layers"] as? [Any])
        var map: [String: Any] = [:]
        for (index, layer) in layers.enumerated() { map[String(index == 3 ? 10 : index)] = layer }
        object["layers"] = map
        let decoded = try DatabaseCoding.decode(Design.self, from: object)
        XCTAssertEqual(decoded.layers.map(\.id), ["S1", "P1", "T1", "E1"])
    }

    func testUnreadableLayersAreSkippedNotFatal() throws {
        var object = try XCTUnwrap(DatabaseCoding.encode(sample()) as? [String: Any])
        var layers = try XCTUnwrap(object["layers"] as? [Any])
        layers.insert(["id": "X", "kind": "hologram", "x": 1, "y": 1, "width": 1, "height": 1], at: 1)
        layers.append(["id": "Y"])
        object["layers"] = layers
        let decoded = try DatabaseCoding.decode(Design.self, from: object)
        XCTAssertEqual(decoded.layers.map(\.id), ["S1", "P1", "T1", "E1"])
    }

    func testMissingOptionalFieldsGetDefaults() throws {
        let object: [String: Any] = [
            "id": "D2", "format": "banner", "createdAt": 1_781_000_000_000,
            "layers": [["id": "A", "kind": "shape", "x": 1, "y": 2, "width": 3, "height": 4]],
        ]
        let design = try DatabaseCoding.decode(Design.self, from: object)
        XCTAssertEqual(design.name, "Design")
        XCTAssertEqual(design.background, .solid("#FFFFFF"))
        XCTAssertEqual(design.layers.first?.rotation, 0)
        XCTAssertEqual(design.layers.first?.opacity, 1)
        XCTAssertEqual(design.updatedAt, design.createdAt)
        let empty = try DatabaseCoding.decode(Design.self, from: ["id": "D3", "format": "square"])
        XCTAssertEqual(empty.layers, [], "An empty list isn't stored at all")
    }

    func testOlderProfilesStillOpen() throws {
        // The campaign-tracker version stored a currency and no brand kit.
        let profile = try DatabaseCoding.decode(BusinessProfile.self, from: [
            "name": "Roast & Crumb", "currency": "INR", "createdAt": 1_700_000_000_000, "updatedAt": 1_700_000_000_000,
        ])
        XCTAssertEqual(profile.name, "Roast & Crumb")
        XCTAssertEqual(profile.brandColor, BusinessProfile.defaultBrandColor)
        XCTAssertFalse(profile.language.isEmpty)
    }

    func testPhotosADesignUses() {
        var design = sample()
        design.background = DesignBackground(kind: .image, color: "#000000", imageId: "bg-1", dim: 0.3)
        XCTAssertEqual(design.imageIds, ["photo-1", "bg-1"])
    }

    func testFormats() {
        for format in DesignFormat.allCases {
            let pixels = format.exportPixelSize
            XCTAssertEqual(pixels.height / pixels.width, format.aspect, accuracy: 0.001, "\(format)")
            XCTAssertEqual(format.canvasSize.width, 1000)
        }
        XCTAssertEqual(DesignFormat.poster.exportPixelSize, CGSize(width: 2480, height: 3508), "A4 at 300 dpi")
        XCTAssertTrue(DesignFormat.banner.isWide)
        XCTAssertTrue(DesignFormat.story.isTall)
    }

    // MARK: - Text limits (the database counts UTF-16 units)

    func testClippingNeverSplitsALetterOrEmoji() {
        let family = "👨‍👩‍👧‍👦"   // one character, 11 UTF-16 units
        XCTAssertEqual(family.utf16.count, 11)
        XCTAssertEqual((family + family).clipped(utf16: 16), family)
        XCTAssertEqual(family.clipped(utf16: 10), "")
        let marathi = "श्री कृष्ण"
        XCTAssertLessThanOrEqual(marathi.clipped(utf16: 3).utf16.count, 3)
        XCTAssertTrue(marathi.hasPrefix(marathi.clipped(utf16: 3)))
        XCTAssertEqual("short".clipped(utf16: 100), "short")
    }

    func testHexColours() {
        XCTAssertTrue(HexColor.isValid("#C2410C"))
        XCTAssertTrue(HexColor.isValid("#C2410C80"))
        XCTAssertFalse(HexColor.isValid("C2410C"))
        XCTAssertFalse(HexColor.isValid("#C2410"))
        XCTAssertFalse(HexColor.isValid("#GGGGGG"))
        XCTAssertFalse(HexColor.isValid("#１２３４５６"), "Full-width digits aren't hex")
        XCTAssertEqual(HexColor.contrasting("#FFFFFF"), "#111827")
        XCTAssertEqual(HexColor.contrasting("#111827"), "#FFFFFF")
        let readable = HexColor.readable("#FDE68A", on: ["#FFFFFF"], minimum: 3)
        XCTAssertGreaterThanOrEqual(HexColor.contrast(readable, "#FFFFFF"), 3)
    }
}

// MARK: - The open business (with the in-memory store)

@MainActor
final class MerchantSessionTests: XCTestCase {
    private func makeSession() -> MerchantSession {
        let profile = BusinessProfile(name: "Shree Krishna Sweets", country: "IN", region: "MH")
        return MerchantSession(store: DemoMerchantStore(profile: profile), profile: profile, isDemo: true)
    }

    private func photo(_ color: UIColor) -> UIImage {
        UIGraphicsImageRenderer(size: CGSize(width: 40, height: 30)).image { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 40, height: 30))
        }
    }

    func testSavingKeepsTheNewestFirstAndTheOriginalCreationDate() async throws {
        let session = makeSession()
        let first = try await session.saveDesign(TemplateLibrary.blank(format: .square, language: "en"))
        let second = try await session.saveDesign(TemplateLibrary.blank(format: .story, language: "en"))
        XCTAssertEqual(session.designs.map(\.id), [second.id, first.id])
        var edited = first
        edited.name = "Edited"
        edited.createdAt = .now.addingTimeInterval(9_999)
        let stored = try await session.saveDesign(edited)
        XCTAssertEqual(session.designs.map(\.id), [first.id, second.id], "Editing moves it to the top")
        XCTAssertEqual(stored.createdAt, first.createdAt, "Created date doesn't change")
        let reloaded = try await session.store.designs()
        XCTAssertEqual(Set(reloaded.map(\.name)), ["Edited", second.name])
    }

    func testSavingCleansUpOutOfRangeValues() async throws {
        let session = makeSession()
        var design = TemplateLibrary.blank(format: .square, language: "en")
        design.layers = [DesignLayer(kind: .sticker, x: .nan, y: 99_999, width: -5, height: 10, rotation: 540, opacity: 3)]
        let stored = try await session.saveDesign(design)
        let layer = try XCTUnwrap(stored.layers.first)
        XCTAssertEqual(layer.rotation, 180)
        XCTAssertEqual(layer.opacity, 1)
        XCTAssertEqual(layer.width, 1)
        XCTAssertEqual(layer.y, 10_000)
    }

    func testDuplicateGetsNewIDs() async throws {
        let session = makeSession()
        let ctx = session.templateContext(format: .square)
        let original = try await session.saveDesign(TemplateLibrary.megaSale.makeDesign(ctx))
        let copy = try await session.duplicate(original)
        XCTAssertNotEqual(copy.id, original.id)
        XCTAssertEqual(copy.name, "\(original.name) copy")
        XCTAssertTrue(Set(copy.layers.map(\.id)).isDisjoint(with: original.layers.map(\.id)))
        XCTAssertEqual(copy.layers.map(\.text), original.layers.map(\.text))
        XCTAssertEqual(session.designs.count, 2)
    }

    func testDeletingADesignDeletesPhotosNoOtherDesignUses() async throws {
        let session = makeSession()
        let shared = try LocalMediaStore.save(photo(.red))
        let own = try LocalMediaStore.save(photo(.blue))
        defer { LocalMediaStore.delete(shared); LocalMediaStore.delete(own) }

        func design(_ photos: [String]) -> Design {
            var design = TemplateLibrary.blank(format: .square, language: "en")
            design.layers = photos.map { id in
                var layer = DesignLayer(kind: .image, x: 500, y: 500, width: 300, height: 300)
                layer.imageId = id
                return layer
            }
            return design
        }
        let a = try await session.saveDesign(design([shared, own]))
        _ = try await session.saveDesign(design([shared]))
        try await session.deleteDesign(a)
        XCTAssertTrue(LocalMediaStore.exists(shared), "Still used by the other design")
        XCTAssertFalse(LocalMediaStore.exists(own), "No longer used anywhere")
    }

    func testPhotosStayOnTheIPhone() throws {
        let opaque = try LocalMediaStore.save(photo(.green), maxDimension: 20)
        defer { LocalMediaStore.delete(opaque) }
        let image = try XCTUnwrap(LocalMediaStore.load(opaque))
        XCTAssertLessThanOrEqual(max(image.size.width * image.scale, image.size.height * image.scale), 20, "Large photos are scaled down")
        LocalMediaStore.delete(opaque)
        XCTAssertFalse(LocalMediaStore.exists(opaque))
        XCTAssertNil(LocalMediaStore.load(opaque))
    }

    func testTheLogo() throws {
        let session = makeSession()
        defer { try? session.setLogo(nil) }
        try session.setLogo(nil)
        XCTAssertFalse(session.templateContext(format: .square).hasLogo)
        try session.setLogo(photo(.orange))
        XCTAssertTrue(session.hasLogo)
        XCTAssertTrue(session.templateContext(format: .square).hasLogo)
        try session.setLogo(nil)
        XCTAssertFalse(session.hasLogo)
    }

    func testBrandKitChangesAreCleanedUp() async throws {
        let session = makeSession()
        var profile = session.profile
        profile.phone = "  98220 12345  "
        profile.address = "   "
        profile.brandColor = "#12345"
        try await session.saveProfile(profile)
        XCTAssertEqual(session.profile.phone, "98220 12345")
        XCTAssertNil(session.profile.address)
        XCTAssertEqual(session.profile.brandColor, BusinessProfile.defaultBrandColor)
        let stored = try await session.store.loadProfile()
        XCTAssertEqual(stored?.phone, "98220 12345")
    }
}
