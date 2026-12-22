import XCTest
import UIKit
import PDFKit
@testable import Riberta

/// Exports must come out at the platforms' sizes, and the print PDF must match the image.
@MainActor
final class ExportTests: XCTestCase {
    /// Red on top, white below, so orientation mistakes show.
    private func topHalfRed(_ format: DesignFormat) -> Design {
        let size = format.canvasSize
        var band = DesignLayer(kind: .shape, x: size.width / 2, y: size.height / 4, width: size.width, height: size.height / 2)
        band.shape = .rectangle
        band.fill = "#FF0000"
        return Design(name: "Diwali Sale!", format: format, background: .solid("#FFFFFF"), layers: [band])
    }

    private func pixel(_ image: UIImage, atFraction point: CGPoint) -> (r: CGFloat, g: CGFloat, b: CGFloat) {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let one = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 1), format: format).image { _ in
            image.draw(at: CGPoint(x: -image.size.width * point.x, y: -image.size.height * point.y))
        }
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard let cg = one.cgImage, let data = cg.dataProvider?.data, let bytes = CFDataGetBytePtr(data) else { return (0, 0, 0) }
        let info = cg.bitmapInfo, alphaFirst = [CGImageAlphaInfo.premultipliedFirst, .first, .noneSkipFirst].contains(cg.alphaInfo)
        let little = info.contains(.byteOrder32Little)
        let channels = (0..<4).map { CGFloat(bytes[$0]) / 255 }
        switch (alphaFirst, little) {
        case (true, true): (b, g, r, a) = (channels[0], channels[1], channels[2], channels[3])   // BGRA
        case (true, false): (a, r, g, b) = (channels[0], channels[1], channels[2], channels[3])  // ARGB
        default: (r, g, b, a) = (channels[0], channels[1], channels[2], channels[3])             // RGBA
        }
        _ = a
        return (r, g, b)
    }

    private func assertRed(_ image: UIImage, at point: CGPoint, _ expected: Bool, _ label: String,
                           file: StaticString = #filePath, line: UInt = #line) {
        let color = pixel(image, atFraction: point)
        let isRed = color.r > 0.8 && color.g < 0.2 && color.b < 0.2
        let isWhite = color.r > 0.9 && color.g > 0.9 && color.b > 0.9
        XCTAssertTrue(expected ? isRed : isWhite, "\(label) at \(point): \(color)", file: file, line: line)
    }

    func testImagesComeOutAtFullSize() throws {
        for format in DesignFormat.allCases {
            let image = try XCTUnwrap(DesignExporter.image(topHalfRed(format)), "\(format)")
            let pixels = CGSize(width: image.size.width * image.scale, height: image.size.height * image.scale)
            XCTAssertEqual(pixels.width, format.exportPixelSize.width, accuracy: 1, "\(format)")
            XCTAssertEqual(pixels.height, format.exportPixelSize.height, accuracy: 1, "\(format)")
            assertRed(image, at: CGPoint(x: 0.5, y: 0.2), true, "\(format) image")
            assertRed(image, at: CGPoint(x: 0.5, y: 0.8), false, "\(format) image")
        }
    }

    func testPrintPDFIsOnePageTheRightWayUp() throws {
        for format in [DesignFormat.poster, .banner, .square] {
            let data = try XCTUnwrap(DesignExporter.pdf(topHalfRed(format)))
            let document = try XCTUnwrap(PDFDocument(data: data))
            XCTAssertEqual(document.pageCount, 1)
            let page = try XCTUnwrap(document.page(at: 0))
            let bounds = page.bounds(for: .mediaBox)
            XCTAssertEqual(bounds.width, 595.28, accuracy: 0.5, "\(format)")
            XCTAssertEqual(bounds.height / bounds.width, format.aspect, accuracy: 0.01, "\(format)")
            if format == .poster { XCTAssertEqual(bounds.height, 841.89, accuracy: 1, "A4") }
            let thumbnail = page.thumbnail(of: CGSize(width: 200, height: 200 * format.aspect), for: .mediaBox)
            assertRed(thumbnail, at: CGPoint(x: 0.5, y: 0.2), true, "\(format) PDF")
            assertRed(thumbnail, at: CGPoint(x: 0.5, y: 0.8), false, "\(format) PDF")
        }
    }

    func testExportFilesAreNamedAfterTheDesign() throws {
        let design = topHalfRed(.square)
        let png = try DesignExporter.file(design, type: .png)
        let jpeg = try DesignExporter.file(design, type: .jpeg)
        let pdf = try DesignExporter.file(design, type: .pdf)
        XCTAssertEqual(png.lastPathComponent, "Diwali-Sale-1080x1080.png")
        XCTAssertEqual(jpeg.lastPathComponent, "Diwali-Sale-1080x1080.jpg")
        XCTAssertEqual(pdf.lastPathComponent, "Diwali-Sale.pdf")
        for url in [png, jpeg, pdf] {
            let size = try XCTUnwrap(try url.resourceValues(forKeys: [.fileSizeKey]).fileSize)
            XCTAssertGreaterThan(size, 1_000, url.lastPathComponent)
        }
        XCTAssertNotNil(UIImage(contentsOfFile: png.path(percentEncoded: false)))
    }

    /// An empty photo frame shows "Add photo" in the editor but is left out of the export.
    func testEmptyPhotoFramesAreLeftOutOfExports() throws {
        var design = Design(name: "Frame", format: .square, background: .solid("#FFFFFF"))
        var frame = DesignLayer(kind: .image, x: 500, y: 500, width: 900, height: 900)
        frame.shape = .rectangle
        design.layers = [frame]
        let image = try XCTUnwrap(DesignExporter.image(design))
        for point in [CGPoint(x: 0.5, y: 0.5), CGPoint(x: 0.3, y: 0.6), CGPoint(x: 0.7, y: 0.3)] {
            assertRed(image, at: point, false, "empty frame")
        }
    }
}
