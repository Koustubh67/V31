import CoreImage
import XCTest
@testable import Riberta

@MainActor
final class QRCodeTests: XCTestCase {
    /// Reads the QR code in an image, as a customer's camera would.
    private func scan(_ image: UIImage) throws -> [String] {
        let ciImage = try XCTUnwrap(CIImage(image: image))
        let detector = try XCTUnwrap(CIDetector(ofType: CIDetectorTypeQRCode, context: nil,
                                                options: [CIDetectorAccuracy: CIDetectorAccuracyHigh]))
        return detector.features(in: ciImage).compactMap { ($0 as? CIQRCodeFeature)?.messageString }
    }

    func testLinks() {
        XCTAssertEqual(QRContent.link.payload(" yourshop.com/menu "), "https://yourshop.com/menu")
        XCTAssertEqual(QRContent.link.payload("http://yourshop.com"), "http://yourshop.com")
        XCTAssertEqual(QRContent.link.payload("https://wa.me/919822012345?text=Hi"), "https://wa.me/919822012345?text=Hi")
        for bad in ["", "   ", "yourshop", "@goldencrust", "your shop.com", "javascript://a.b", "https://", "shop."] {
            XCTAssertNil(QRContent.link.payload(bad), bad)
        }
    }

    func testPhoneNumbers() {
        XCTAssertEqual(QRContent.phone.payload("(415) 555-0142"), "tel:4155550142")
        XCTAssertEqual(QRContent.phone.payload("+91 98220 12345"), "tel:+919822012345")
        XCTAssertEqual(QRContent.phone.payload("٠١٢٣٤٥"), "tel:012345", "Digits from other scripts are converted")
        for bad in ["", "12", "call me", "1234567890123456"] { XCTAssertNil(QRContent.phone.payload(bad), bad) }
    }

    func testSuggestionsComeFromTheBrandKit() {
        var profile = BusinessProfile(name: "Shop", phone: "98220 12345", handle: "@shop")
        XCTAssertEqual(QRContent.phone.suggestion(for: profile), "98220 12345")
        XCTAssertEqual(QRContent.link.suggestion(for: profile), "", "A social handle isn't a link")
        profile.handle = "shop.example.com"
        XCTAssertEqual(QRContent.link.suggestion(for: profile), "shop.example.com")
    }

    func testCodesScan() throws {
        let longest = String(repeating: "दुकान ", count: 50)
        for text in ["https://yourshop.com/menu", "tel:+919822012345", try XCTUnwrap(QRContent.text.payload(longest))] {
            XCTAssertEqual(try scan(XCTUnwrap(QRCode.image(text))), [text])
        }
    }

    /// Added in the editor, saved and exported, it still scans, in every size.
    func testACodeOnAnExportedDesignScans() throws {
        let id = try LocalMediaStore.save(XCTUnwrap(QRCode.image("https://yourshop.com/menu")), id: QRCode.newId())
        defer { LocalMediaStore.delete(id) }
        for format in DesignFormat.allCases {
            var design = TemplateLibrary.blank(format: format, language: "en")
            design.background = .solid("#111827")
            let model = EditorModel(design: design) { $0 }
            model.addQRCode(id: id)
            let layer = try XCTUnwrap(model.selected)
            XCTAssertTrue(layer.isQRCode)
            XCTAssertEqual(layer.summary, "QR code")
            XCTAssertEqual(layer.width, layer.height)
            let stored = model.design.sanitized()
            XCTAssertEqual(stored.layers.first?.imageId, id, "The database rules accept its ID")
            XCTAssertEqual(try scan(XCTUnwrap(DesignExporter.image(stored))), ["https://yourshop.com/menu"], format.rawValue)
        }
    }
}
