import XCTest
import SwiftUI
@testable import LocalPulseBusiness

#if DEBUG
/// Renders every style in every format through the real export path. Set the environment
/// variable `LP_RENDER_DIR` (as `TEST_RUNNER_LP_RENDER_DIR` for xcodebuild) to also write a
/// contact sheet PNG there for visual review.
@MainActor
final class DesignRenderTests: XCTestCase {
    private func context(style: DesignStyle, format: DesignFormat, palette: DesignPaletteID, sample: SampleData) -> DesignContext {
        var campaign = TemplateLibrary.commonIdeas[0].makeCampaign()
        campaign.style = style
        campaign.format = format
        campaign.palette = palette
        campaign.headline = style == .priceBoard ? "Our Menu" : (style == .grandOpening ? "Grand Opening" : "Weekend Special")
        campaign.subheadline = "Freshly brewed, every day"
        campaign.offerText = "20% OFF"
        campaign.details = "On all hot coffees"
        campaign.callToAction = "Visit us today"
        return DesignContext(campaign: campaign, profile: sample.profile, priceItems: sample.products,
                             logo: nil, photo: nil)
    }

    func testEveryStyleAndFormatExportsAtFullResolution() throws {
        let sample = SampleData.cafe()
        for style in DesignStyle.allCases {
            for format in DesignFormat.allCases {
                let image = try XCTUnwrap(DesignExporter.image(context(style: style, format: format, palette: .brand, sample: sample)),
                                          "\(style) \(format)")
                XCTAssertEqual(image.size.width * image.scale, format.exportPixelSize.width, accuracy: 1, "\(style) \(format)")
                XCTAssertEqual(image.size.height * image.scale, format.exportPixelSize.height, accuracy: 1, "\(style) \(format)")
            }
        }
    }

    func testContactSheet() throws {
        guard let directory = ProcessInfo.processInfo.environment["LP_RENDER_DIR"] else {
            throw XCTSkip("Set LP_RENDER_DIR to write the contact sheet")
        }
        let sample = SampleData.cafe()
        let palettes: [DesignStyle: DesignPaletteID] = [.boldOffer: .brand, .festive: .festive, .minimal: .ocean,
                                                         .spotlight: .sunset, .grandOpening: .midnight, .priceBoard: .forest]
        let sheet = VStack(alignment: .leading, spacing: 16) {
            ForEach(DesignStyle.allCases) { style in
                HStack(alignment: .top, spacing: 12) {
                    Text(style.title).font(.system(size: 14, weight: .bold)).frame(width: 90, alignment: .leading)
                    ForEach(DesignFormat.allCases) { format in
                        DesignThumbnail(context: self.context(style: style, format: format, palette: palettes[style] ?? .brand, sample: sample),
                                        height: format.isWide ? 110 : 220)
                    }
                }
            }
        }
        .padding(16)
        .background(Color.white)
        .environment(\.colorScheme, .light)

        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 2
        let data = try XCTUnwrap(renderer.uiImage?.pngData())
        try data.write(to: URL(fileURLWithPath: directory).appendingPathComponent("design-contact-sheet.png"))
    }
}
#endif
