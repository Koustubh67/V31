import XCTest
import SwiftUI
@testable import Riberta

/// Renders every template, in every size and several languages, into contact sheets for a visual
/// check. Skipped unless `TEST_RUNNER_RB_SHOTS_DIR` is set (the PNGs are written there).
@MainActor
final class TemplateContactSheets: XCTestCase {
    private var directory: URL!

    override func setUp() async throws {
        guard let path = ProcessInfo.processInfo.environment["RB_SHOTS_DIR"] else {
            throw XCTSkip("Set TEST_RUNNER_RB_SHOTS_DIR to render the template contact sheets.")
        }
        directory = URL(fileURLWithPath: path).appending(path: "templates", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    private func profile(language: String, country: String = "IN", region: String? = "MH") -> BusinessProfile {
        BusinessProfile(name: "Shree Krishna Sweets", phone: "98220 12345", address: "FC Road, Pune", handle: "@shreekrishna",
                        brandColor: "#C2410C", country: country, region: region, language: language)
    }

    private func sheet(_ designs: [(String, Design)], columns: Int, cellWidth: CGFloat, name: String) throws {
        let view = VStack(alignment: .leading, spacing: 18) {
            ForEach(Array(stride(from: 0, to: designs.count, by: columns)), id: \.self) { start in
                HStack(alignment: .top, spacing: 18) {
                    ForEach(start..<min(start + columns, designs.count), id: \.self) { index in
                        VStack(alignment: .leading, spacing: 6) {
                            DesignCanvasView(design: designs[index].1, scale: cellWidth / 1000, mode: .thumbnail)
                            Text(designs[index].0).font(.system(size: 13, weight: .semibold)).foregroundStyle(.black)
                        }
                    }
                }
            }
        }
        .padding(18)
        .background(Color(white: 0.9))
        let renderer = ImageRenderer(content: view)
        renderer.scale = 2
        let data = try XCTUnwrap(renderer.uiImage?.pngData(), "Couldn't render \(name)")
        try data.write(to: directory.appending(path: "\(name).png"))
    }

    func testGenericTemplatesInEverySize() throws {
        for language in ["en", "hi", "ta"] {
            for format in DesignFormat.allCases {
                let ctx = TemplateContext(format: format, language: language, brand: profile(language: language))
                let designs = TemplateLibrary.generic.map { ($0.title, $0.makeDesign(ctx)) }
                let wide = format == .banner
                try sheet(designs, columns: wide ? 3 : 4, cellWidth: wide ? 360 : 240, name: "generic-\(language)-\(format.rawValue)")
            }
        }
    }

    func testFestivalTemplates() throws {
        let picks: [(String, String)] = [("diwali", "hi"), ("ganeshChaturthi", "mr"), ("pongal", "ta"), ("durgaPuja", "bn"),
                                         ("onam", "ml"), ("eidAlFitr", "ur"), ("christmas", "en"), ("baisakhi", "pa"),
                                         ("uaeNationalDay", "ar"), ("poilaBoishakh", "bn"), ("holi", "gu"), ("ugadi", "kn")]
        for format in [DesignFormat.square, .story, .banner] {
            var designs: [(String, Design)] = []
            for (id, language) in picks {
                let festival = try XCTUnwrap(Festivals.festival(id))
                let ctx = TemplateContext(format: format, language: language, brand: profile(language: language))
                for template in TemplateLibrary.templates(for: festival) {
                    designs.append(("\(festival.name) · \(template.title) · \(language)", template.makeDesign(ctx)))
                }
            }
            let wide = format == .banner
            try sheet(designs, columns: wide ? 4 : 8, cellWidth: wide ? 300 : 200, name: "festivals-\(format.rawValue)")
        }
    }

    func testEveryLanguageOnOneTemplate() throws {
        var designs: [(String, Design)] = []
        for language in TemplateLanguage.all {
            let ctx = TemplateContext(format: .square, language: language.code, brand: profile(language: language.code))
            designs.append((language.name, TemplateLibrary.megaSale.makeDesign(ctx)))
            designs.append((language.name, TemplateLibrary.holidayNotice.makeDesign(ctx)))
        }
        try sheet(designs, columns: 7, cellWidth: 220, name: "languages")
    }

    /// The exported image itself (empty photo frames left out).
    func testExportedImages() throws {
        let ctx = TemplateContext(format: .portrait, language: "hi", brand: profile(language: "hi"))
        for template in [TemplateLibrary.todaysSpecial, TemplateLibrary.megaSale] {
            let image = try XCTUnwrap(DesignExporter.image(template.makeDesign(ctx)))
            try XCTUnwrap(image.pngData()).write(to: directory.appending(path: "export-\(template.id).png"))
        }
    }
}
