import UIKit

/// Photos and the logo the merchant adds to designs. They're stored only on this iPhone (in
/// Application Support, excluded from iCloud backup) and baked into exported images. They're never
/// uploaded: the database only holds each design's layout, which refers to photos by ID.
enum LocalMediaStore {
    /// The brand logo's ID. Templates place it when one has been added.
    static let logoId = "brand-logo"

    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.countLimit = 60
        return cache
    }()

    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        let url = base.appending(path: "media", directoryHint: .isDirectory)
        if !FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutable = url
            try? mutable.setResourceValues(values)
        }
        return url
    }

    private static func fileURL(_ id: String) -> URL {
        let safe = id.filter { $0.isASCII && ($0.isLetter || $0.isNumber || $0 == "-" || $0 == "_") }
        return directory.appending(path: "\(safe).img")
    }

    /// Saves a photo and returns its ID. Photos with transparency (a cut-out) are kept as PNG.
    @discardableResult
    static func save(_ image: UIImage, id: String = UUID().uuidString, maxDimension: CGFloat = 2000) throws -> String {
        let resized = image.normalized().resized(maxDimension: maxDimension)
        let data = resized.hasAlpha ? resized.pngData() : resized.jpegData(compressionQuality: 0.88)
        guard let data else { throw MerchantError.invalid("This photo couldn't be read.") }
        try data.write(to: fileURL(id), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        cache.setObject(resized, forKey: id as NSString)
        return id
    }

    static func load(_ id: String?) -> UIImage? {
        guard let id else { return nil }
        if let cached = cache.object(forKey: id as NSString) { return cached }
        guard let image = UIImage(contentsOfFile: fileURL(id).path(percentEncoded: false)) else { return nil }
        cache.setObject(image, forKey: id as NSString)
        return image
    }

    static func exists(_ id: String?) -> Bool {
        guard let id else { return false }
        return load(id) != nil
    }

    static func delete(_ id: String) {
        cache.removeObject(forKey: id as NSString)
        try? FileManager.default.removeItem(at: fileURL(id))
    }

    static func deleteAll() {
        cache.removeAllObjects()
        try? FileManager.default.removeItem(at: directory)
    }
}

extension UIImage {
    func resized(maxDimension: CGFloat) -> UIImage {
        let largest = max(size.width, size.height)
        guard largest > maxDimension else { return self }
        let scale = maxDimension / largest
        let target = CGSize(width: (size.width * scale).rounded(), height: (size.height * scale).rounded())
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        format.opaque = !hasAlpha
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }

    /// Redraws the image upright, so its pixels match how it's displayed.
    func normalized() -> UIImage {
        guard imageOrientation != .up else { return self }
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = scale
        format.opaque = !hasAlpha
        return UIGraphicsImageRenderer(size: size, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }

    var hasAlpha: Bool {
        guard let alpha = cgImage?.alphaInfo else { return false }
        return alpha == .first || alpha == .last || alpha == .premultipliedFirst || alpha == .premultipliedLast
    }
}
