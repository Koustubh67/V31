import SwiftUI
import UIKit

/// Turns a design into files to share, save or print.
@MainActor
enum DesignExporter {
    enum FileType: String, CaseIterable, Identifiable {
        case png, jpeg, pdf
        var id: String { rawValue }

        var title: String {
            switch self {
            case .png: "PNG · best quality"
            case .jpeg: "JPG · smaller file"
            case .pdf: "PDF · for printing"
            }
        }
    }

    /// The design at its full export size (e.g. 1080 × 1350 for a portrait post).
    static func image(_ design: Design) -> UIImage? {
        let renderer = ImageRenderer(content: DesignCanvasView(design: design, scale: 1, mode: .export))
        renderer.scale = design.format.exportScale
        renderer.isOpaque = true
        return renderer.uiImage
    }

    /// Writes the design to a temporary file named after it, ready for the share sheet.
    static func file(_ design: Design, type: FileType) throws -> URL {
        let directory = FileManager.default.temporaryDirectory.appending(path: "exports", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let pixels = design.format.exportPixelSize
        let base = design.name.fileSlug.isEmpty ? "design" : design.name.fileSlug
        let name = "\(base)-\(Int(pixels.width))x\(Int(pixels.height))"

        let data: Data?
        let url: URL
        switch type {
        case .png:
            url = directory.appending(path: "\(name).png")
            data = image(design)?.pngData()
        case .jpeg:
            url = directory.appending(path: "\(name).jpg")
            data = image(design)?.jpegData(compressionQuality: 0.92)
        case .pdf:
            url = directory.appending(path: "\(base).pdf")
            data = pdf(design)
        }
        guard let data else { throw MerchantError.unknown("This design couldn't be exported. Please try again.") }
        try data.write(to: url, options: .atomic)
        return url
    }

    /// A one-page PDF with the text kept sharp at any print size. A4 designs print on an A4 page;
    /// other sizes get a page of their own shape.
    static func pdf(_ design: Design) -> Data? {
        let canvas = design.canvasSize
        // A4 is 595 × 842 points. Other formats keep the same width in points.
        let pageWidth: CGFloat = 595.28
        let pageScale = pageWidth / canvas.width
        let page = CGRect(x: 0, y: 0, width: pageWidth, height: canvas.height * pageScale)
        let renderer = ImageRenderer(content: DesignCanvasView(design: design, scale: pageScale, mode: .export))
        let output = NSMutableData()
        guard let consumer = CGDataConsumer(data: output) else { return nil }
        var mediaBox = page
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, nil) else { return nil }
        renderer.render { _, draw in
            context.beginPDFPage(nil)
            draw(context)
            context.endPDFPage()
        }
        context.closePDF()
        return output as Data
    }

    /// Saves the image to the Photos library (asks for permission the first time).
    static func saveToPhotos(_ design: Design) async throws {
        guard let image = image(design) else {
            throw MerchantError.unknown("This design couldn't be exported. Please try again.")
        }
        try await PhotoLibrarySaver().save(image)
    }
}

/// Wraps `UIImageWriteToSavedPhotosAlbum`'s callback in async/await.
private final class PhotoLibrarySaver: NSObject {
    private var continuation: CheckedContinuation<Void, Error>?

    @MainActor
    func save(_ image: UIImage) async throws {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            self.continuation = continuation
            UIImageWriteToSavedPhotosAlbum(image, self, #selector(finished(_:didFinishSavingWithError:contextInfo:)), nil)
        }
    }

    @objc private func finished(_ image: UIImage, didFinishSavingWithError error: Error?, contextInfo: UnsafeRawPointer) {
        if error != nil {
            continuation?.resume(throwing: MerchantError.invalid(
                "Couldn't save to Photos. Allow Riberta to add photos in Settings → Privacy → Photos."))
        } else {
            continuation?.resume()
        }
        continuation = nil
    }
}
