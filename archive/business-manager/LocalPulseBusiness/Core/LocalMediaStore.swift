import UIKit

/// Logo and poster photos picked by the merchant. Stored only on this iPhone (in Application
/// Support, excluded from iCloud backup) and baked into exported images. Never uploaded.
enum LocalMediaStore {
    private static var directory: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var url = base.appendingPathComponent("media", isDirectory: true)
        if !FileManager.default.fileExists(atPath: url.path) {
            try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            try? url.setResourceValues(values)
        }
        return url
    }

    private static func fileURL(_ name: String) -> URL {
        let safe = name.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        return directory.appendingPathComponent("\(safe).jpg")
    }

    static func save(_ image: UIImage, name: String) {
        let resized = image.resized(maxDimension: 2000)
        guard let data = resized.jpegData(compressionQuality: 0.85) else { return }
        try? data.write(to: fileURL(name), options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    static func load(_ name: String) -> UIImage? {
        UIImage(contentsOfFile: fileURL(name).path)
    }

    static func delete(_ name: String) {
        try? FileManager.default.removeItem(at: fileURL(name))
    }

    static func deleteAll() {
        try? FileManager.default.removeItem(at: directory)
    }

    static let logoName = "logo"
    static func campaignPhotoName(_ campaignId: String) -> String { "campaign-\(campaignId)" }
}

extension UIImage {
    func resized(maxDimension: CGFloat) -> UIImage {
        let largest = max(size.width, size.height)
        guard largest > maxDimension else { return self }
        let scale = maxDimension / largest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat.default()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in
            draw(in: CGRect(origin: .zero, size: target))
        }
    }
}
