import Foundation

/// Template text in every supported language, from `Phrasebook.json`. A phrase missing in a
/// language falls back to English. Native speakers can review and edit the JSON directly.
enum Phrasebook {
    private struct File: Decodable {
        let languages: [String]
        let phrases: [String: [String: String]]
    }

    private static let file: File = {
        guard let url = Bundle.main.url(forResource: "Phrasebook", withExtension: "json")
                ?? Bundle(for: BundleToken.self).url(forResource: "Phrasebook", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let file = try? JSONDecoder().decode(File.self, from: data) else {
            assertionFailure("Phrasebook.json is missing or unreadable")
            return File(languages: ["en"], phrases: [:])
        }
        return file
    }()

    static var languages: [String] { file.languages }
    static var keys: [String] { Array(file.phrases.keys) }

    /// The phrase in `language` (or English), with `{n}` and `{name}` filled in.
    static func text(_ key: String, _ language: String, n: Int? = nil, name: String? = nil) -> String {
        let entry = file.phrases[key]
        var text = entry?[language] ?? entry?["en"] ?? key
        if let n { text = text.replacingOccurrences(of: "{n}", with: String(n)) }
        if let name { text = text.replacingOccurrences(of: "{name}", with: name) }
        return text
    }

    static func has(_ key: String, _ language: String) -> Bool {
        file.phrases[key]?[language] != nil
    }
}

private final class BundleToken {}
