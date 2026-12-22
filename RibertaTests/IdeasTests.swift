import XCTest
@testable import Riberta

/// Answers requests made through a `URLSession` that uses it, and records them.
final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var reply: (status: Int, body: Data)?
    nonisolated(unsafe) static var error: URLError?
    nonisolated(unsafe) static var requests: [URLRequest] = []

    static func session() -> URLSession {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [StubProtocol.self]
        return URLSession(configuration: configuration)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        var recorded = request
        if recorded.httpBody == nil, let stream = request.httpBodyStream {
            stream.open()
            var data = Data()
            var buffer = [UInt8](repeating: 0, count: 4096)
            while stream.hasBytesAvailable {
                let count = stream.read(&buffer, maxLength: buffer.count)
                if count <= 0 { break }
                data.append(buffer, count: count)
            }
            stream.close()
            recorded.httpBody = data
        }
        Self.requests.append(recorded)
        if let error = Self.error {
            client?.urlProtocol(self, didFailWithError: error)
            return
        }
        let (status, body) = Self.reply ?? (500, Data())
        let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: body)
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}
}

@MainActor
final class IdeasTests: XCTestCase {
    private let endpoint = URL(string: "https://ideas.example.dev/v1/suggest")!

    override func setUp() {
        StubProtocol.reply = nil
        StubProtocol.error = nil
        StubProtocol.requests = []
    }

    private var profile: BusinessProfile {
        BusinessProfile(name: "Shree Krishna Sweets", phone: "98220 12345", address: "FC Road, Pune", country: "IN", region: "MH")
    }

    private var design: Design {
        var design = TemplateLibrary.blank(format: .story, language: "mr")
        design.name = "Diwali offer"
        var headline = DesignLayer(kind: .text, x: 500, y: 300, width: 800, height: 120)
        headline.text = "  MEGA SALE  "
        var empty = DesignLayer(kind: .text, x: 500, y: 600, width: 800, height: 120)
        empty.text = "   "
        var photo = DesignLayer(kind: .image, x: 500, y: 900, width: 400, height: 400)
        photo.imageId = "photo-1"
        design.layers = [headline, empty, photo]
        return design
    }

    private func service(token: String? = "id-token") -> RemoteIdeas {
        RemoteIdeas(endpoint: endpoint, token: { token }, session: StubProtocol.session())
    }

    private func request(_ kind: IdeaKind = .text) -> IdeaRequest {
        IdeaRequest(kind: kind, language: "mr", request: "Diwali sale", profile: profile, design: design)
    }

    func testTheRequestSendsOnlyWhatTheIdeasNeed() throws {
        let request = IdeaRequest(kind: .caption, language: "hi", request: "  " + String(repeating: "क", count: 400),
                                  profile: profile, design: design)
        XCTAssertEqual(request.request.utf16.count, IdeaRequest.maxRequestLength)
        XCTAssertEqual(request.shop, .init(name: "Shree Krishna Sweets", place: "Maharashtra, India"))
        XCTAssertEqual(request.design, .init(name: "Diwali offer", format: "story", texts: ["MEGA SALE"]),
                       "Only text that's there; no photos")

        let json = String(decoding: try JSONEncoder().encode(request), as: UTF8.self)
        XCTAssertFalse(json.contains("98220"), "The phone number isn't sent")
        XCTAssertFalse(json.contains("FC Road"), "The address isn't sent")
        XCTAssertFalse(json.contains("photo-1"), "Photos aren't sent")
        XCTAssertTrue(json.contains("\"kind\":\"caption\""))
    }

    func testIdeasComeBackWithTheTokenAttached() async throws {
        StubProtocol.reply = (200, Data(#"{"suggestions":["  Diwali Dhamaka  ","", "Sweet deals"]}"#.utf8))
        let ideas = try await service().ideas(for: request())
        XCTAssertEqual(ideas, ["Diwali Dhamaka", "Sweet deals"])

        let sent = try XCTUnwrap(StubProtocol.requests.first)
        XCTAssertEqual(sent.url, endpoint)
        XCTAssertEqual(sent.httpMethod, "POST")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "Authorization"), "Bearer id-token")
        XCTAssertEqual(sent.value(forHTTPHeaderField: "Content-Type"), "application/json")
        let body = try XCTUnwrap(sent.httpBody)
        let decoded = try XCTUnwrap(JSONSerialization.jsonObject(with: body) as? [String: Any])
        XCTAssertEqual(decoded["language"] as? String, "mr")
        XCTAssertEqual(decoded["request"] as? String, "Diwali sale")
    }

    func testServerAnswersBecomeClearMessages() async {
        let cases: [(Int, String, IdeasError)] = [
            (200, #"{"suggestions":[]}"#, .nothingFound),
            (200, "not json", .unavailable),
            (401, "{}", .signedOut),
            (422, "{}", .refused),
            (429, "{}", .busy),
            (503, "{}", .busy),
            (502, "{}", .unavailable),
            (500, "{}", .unavailable),
        ]
        for (status, body, expected) in cases {
            StubProtocol.reply = (status, Data(body.utf8))
            do {
                _ = try await service().ideas(for: request())
                XCTFail("HTTP \(status) should fail")
            } catch {
                XCTAssertEqual(error as? IdeasError, expected, "HTTP \(status)")
            }
        }
    }

    func testNoAccountOrNoConnectionNeverGetsFar() async {
        do {
            _ = try await service(token: nil).ideas(for: request())
            XCTFail("Needs an account")
        } catch {
            XCTAssertEqual(error as? IdeasError, .signedOut)
        }
        XCTAssertTrue(StubProtocol.requests.isEmpty, "Nothing is sent without a token")

        StubProtocol.error = URLError(.notConnectedToInternet)
        do {
            _ = try await service().ideas(for: request())
            XCTFail("Offline")
        } catch {
            XCTAssertEqual(error as? IdeasError, .offline)
        }

        do {
            _ = try await RemoteIdeas(endpoint: nil, token: { "id-token" }).ideas(for: request())
            XCTFail("No endpoint")
        } catch {
            XCTAssertEqual(error as? IdeasError, .notConfigured)
        }
    }

    func testTheAppHasTheIdeasAddress() throws {
        let endpoint = try XCTUnwrap(Ideas.endpoint, "RBIdeasEndpoint is missing from Info.plist")
        XCTAssertEqual(endpoint.scheme, "https")
        XCTAssertEqual(endpoint.path, "/v1/suggest")
    }

    // MARK: - Putting ideas on the design

    private func editor(_ design: Design) -> EditorModel {
        EditorModel(design: design) { $0 }
    }

    func testAnIdeaReplacesTheSelectedTextAndSwitchesToAFontWithItsLetters() throws {
        var design = TemplateLibrary.blank(format: .square, language: "en")
        var layer = DesignLayer(kind: .text, x: 500, y: 500, width: 800, height: 120)
        layer.text = "MEGA SALE"
        layer.font = FontCatalog.font(.bold, for: .latin)
        design.layers = [layer]
        let model = editor(design)

        model.useIdea("  दिवाली धमाका सेल  ", in: layer.id)
        let changed = try XCTUnwrap(model.design.layer(layer.id))
        XCTAssertEqual(changed.text, "दिवाली धमाका सेल")
        XCTAssertEqual(FontCatalog.choice(changed.font)?.script, .devanagari, "A Devanagari font for Hindi text")
        XCTAssertEqual(model.selectedId, layer.id)
        XCTAssertEqual(model.design.layers.count, 1)

        model.undo()
        XCTAssertEqual(model.design.layer(layer.id)?.text, "MEGA SALE", "One undo brings the old text back")
        XCTAssertEqual(model.design.layer(layer.id)?.font, layer.font)
    }

    func testAnIdeaInTheSameScriptKeepsTheFont() throws {
        var design = TemplateLibrary.blank(format: .square, language: "en")
        var layer = DesignLayer(kind: .text, x: 500, y: 500, width: 800, height: 120)
        layer.text = "MEGA SALE"
        layer.font = FontCatalog.font(.elegant, for: .latin)
        design.layers = [layer]
        let model = editor(design)
        model.useIdea("Weekend special", in: layer.id)
        XCTAssertEqual(model.design.layer(layer.id)?.font, layer.font)
    }

    func testAnIdeaWithNothingSelectedIsAddedAsNewText() throws {
        let model = editor(TemplateLibrary.blank(format: .square, language: "ta"))
        model.useIdea("இனிய பொங்கல் நல்வாழ்த்துகள்", in: nil)
        let added = try XCTUnwrap(model.design.layers.last)
        XCTAssertEqual(added.kind, .text)
        XCTAssertEqual(added.text, "இனிய பொங்கல் நல்வாழ்த்துகள்")
        XCTAssertEqual(FontCatalog.choice(added.font)?.script, .tamil)
        XCTAssertEqual(model.selectedId, added.id)
        XCTAssertNil(model.editingTextId, "No keyboard: the text is ready")
        XCTAssertGreaterThan(added.height, 62 * 1.5, "A long idea gets room for two lines")

        model.useIdea("   ", in: nil)
        XCTAssertEqual(model.design.layers.count, 1, "Empty ideas are ignored")
    }

    #if DEBUG
    func testTheSampleShopHasIdeasWithoutAnAccount() async throws {
        let provider = Ideas.provider(isDemo: true)
        let text = try await provider.ideas(for: request(.text))
        let captions = try await provider.ideas(for: request(.caption))
        XCTAssertFalse(text.isEmpty)
        XCTAssertFalse(captions.isEmpty)
    }
    #endif
}
