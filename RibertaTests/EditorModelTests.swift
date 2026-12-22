import XCTest
@testable import Riberta

@MainActor
final class EditorModelTests: XCTestCase {
    private var saved: [Design] = []
    private var failSaves = false

    private func makeModel(_ design: Design = TemplateLibrary.blank(format: .square, language: "en")) -> EditorModel {
        saved = []
        return EditorModel(design: design) { [unowned self] design in
            if failSaves { throw MerchantError.offline }
            saved.append(design)
            return design
        }
    }

    private func addBox(_ model: EditorModel, x: Double = 500, y: Double = 500, width: Double = 200, height: Double = 100,
                        rotation: Double = 0) -> String {
        model.addShape(.rectangle, fill: "#FF0000")
        let id = model.selectedId!
        model.update(id) { layer in
            layer.x = x; layer.y = y; layer.width = width; layer.height = height; layer.rotation = rotation
        }
        return id
    }

    // MARK: - Undo

    func testAddingUndoAndRedo() {
        let model = makeModel()
        model.addShape(.star, fill: "#FACC15")
        XCTAssertEqual(model.design.layers.count, 1)
        XCTAssertEqual(model.selectedId, model.design.layers[0].id, "A new layer is selected")
        model.undo()
        XCTAssertTrue(model.design.layers.isEmpty)
        XCTAssertNil(model.selectedId, "The selection goes with the layer")
        XCTAssertTrue(model.canRedo)
        model.redo()
        XCTAssertEqual(model.design.layers.count, 1)
        XCTAssertFalse(model.canRedo)
    }

    func testADragIsOneUndoStep() {
        let model = makeModel()
        let id = addBox(model, x: 100, y: 100)
        let start = CGPoint(x: 100, y: 100)
        model.beginChange()
        for step in 1...20 {
            model.move(id, from: start, by: CGSize(width: Double(step) * 10, height: Double(step) * 5), snap: 0)
        }
        model.endChange()
        XCTAssertEqual(model.selected?.x, 300)
        XCTAssertEqual(model.selected?.y, 200)
        model.undo()
        XCTAssertEqual(model.selected?.x, 100, "One undo puts it back where the drag began")
        XCTAssertEqual(model.selected?.y, 100)
    }

    func testANewChangeClearsRedo() {
        let model = makeModel()
        model.addSticker("🎉")
        model.undo()
        XCTAssertTrue(model.canRedo)
        model.addSticker("🪔")
        XCTAssertFalse(model.canRedo)
    }

    func testAChangeThatChangesNothingIsNotAnUndoStep() {
        let model = makeModel()
        model.beginChange()
        model.endChange()
        XCTAssertFalse(model.canUndo)
    }

    // MARK: - Moving and snapping

    func testMovingSnapsToTheCentreLines() {
        let model = makeModel()
        let id = addBox(model, x: 100, y: 100)
        model.move(id, from: CGPoint(x: 100, y: 100), by: CGSize(width: 395, height: 100), snap: 8)
        XCTAssertEqual(model.selected?.x, 500, "Within 8 units of the centre: snapped")
        XCTAssertEqual(model.selected?.y, 200)
        XCTAssertEqual(model.guides, .vertical)
        model.move(id, from: CGPoint(x: 100, y: 100), by: CGSize(width: 380, height: 403), snap: 8)
        XCTAssertEqual(model.selected?.x, 480)
        XCTAssertEqual(model.selected?.y, 500)
        XCTAssertEqual(model.guides, .horizontal)
        model.clearGuides()
        XCTAssertEqual(model.guides, [])
    }

    func testCentring() {
        let model = makeModel(TemplateLibrary.blank(format: .story, language: "en"))
        _ = addBox(model, x: 100, y: 100)
        model.centerSelected(horizontally: true)
        model.centerSelected(horizontally: false)
        XCTAssertEqual(model.selected?.x, 500)
        XCTAssertEqual(model.selected?.y ?? 0, DesignFormat.story.canvasSize.height / 2, accuracy: 0.001)
    }

    // MARK: - Resizing and rotating

    func testCornerHandleScalesFromTheOppositeCorner() throws {
        let model = makeModel()
        let id = addBox(model, x: 500, y: 500, width: 200, height: 100)
        let start = try XCTUnwrap(model.selected)
        model.drag(.corner, of: id, from: start, to: CGPoint(x: 700, y: 600))
        let layer = try XCTUnwrap(model.selected)
        XCTAssertEqual(layer.width, 300, accuracy: 0.001)
        XCTAssertEqual(layer.height, 150, accuracy: 0.001, "Keeps its proportions")
        XCTAssertEqual(layer.frame.minX, 400, accuracy: 0.001, "The top-left corner stays put")
        XCTAssertEqual(layer.frame.minY, 450, accuracy: 0.001)
    }

    func testCornerHandleOnARotatedLayerKeepsTheAnchorInPlace() throws {
        let model = makeModel()
        let id = addBox(model, x: 500, y: 500, width: 200, height: 100, rotation: 30)
        let start = try XCTUnwrap(model.selected)
        func anchor(_ layer: DesignLayer) -> CGPoint {
            let a = layer.rotation * .pi / 180
            return CGPoint(x: layer.x - layer.width / 2 * cos(a) + layer.height / 2 * sin(a),
                           y: layer.y - layer.width / 2 * sin(a) - layer.height / 2 * cos(a))
        }
        let before = anchor(start)
        model.drag(.corner, of: id, from: start, to: CGPoint(x: 750, y: 700))
        let layer = try XCTUnwrap(model.selected)
        XCTAssertGreaterThan(layer.width, start.width)
        XCTAssertEqual(layer.width / layer.height, 2, accuracy: 0.0001)
        XCTAssertEqual(anchor(layer).x, before.x, accuracy: 0.001)
        XCTAssertEqual(anchor(layer).y, before.y, accuracy: 0.001)
    }

    func testCornerHandleScalesTextSize() throws {
        let model = makeModel()
        model.addPresetText("Sale", style: .display, size: 100)
        let start = try XCTUnwrap(model.selected)
        model.drag(.corner, of: start.id, from: start,
                   to: CGPoint(x: start.x + start.width * 1.5, y: start.y + start.height * 1.5))   // twice the size
        XCTAssertEqual(model.selected?.fontSize ?? 0, 200, accuracy: 0.5)
    }

    func testSideHandlesStretchOneWay() throws {
        let model = makeModel()
        let id = addBox(model, x: 500, y: 500, width: 200, height: 100)
        let start = try XCTUnwrap(model.selected)
        model.drag(.right, of: id, from: start, to: CGPoint(x: 800, y: 9_999))
        var layer = try XCTUnwrap(model.selected)
        XCTAssertEqual(layer.width, 400, accuracy: 0.001)
        XCTAssertEqual(layer.height, 100)
        XCTAssertEqual(layer.frame.minX, 400, accuracy: 0.001, "The left side stays put")
        model.drag(.bottom, of: id, from: layer, to: CGPoint(x: 0, y: 700))
        layer = try XCTUnwrap(model.selected)
        XCTAssertEqual(layer.height, 250, accuracy: 0.001)
        XCTAssertEqual(layer.frame.minY, 450, accuracy: 0.001, "The top stays put")
        model.drag(.right, of: id, from: layer, to: CGPoint(x: 0, y: 0))
        XCTAssertEqual(model.selected?.width, 24, "Never smaller than 24 units")
    }

    func testRotateHandleAndAngleSnapping() throws {
        let model = makeModel()
        let id = addBox(model)
        let start = try XCTUnwrap(model.selected)
        model.drag(.rotate, of: id, from: start, to: CGPoint(x: 500, y: 800))   // straight below: 0°
        XCTAssertEqual(model.selected?.rotation ?? 99, 0, accuracy: 0.0001)
        model.drag(.rotate, of: id, from: start, to: CGPoint(x: 200, y: 500))   // to the left: 90°
        XCTAssertEqual(model.selected?.rotation ?? 0, 90, accuracy: 0.0001)

        XCTAssertEqual(EditorModel.snapAngle(43), 45)
        XCTAssertEqual(EditorModel.snapAngle(40), 40)
        XCTAssertEqual(EditorModel.snapAngle(359), 0)
        XCTAssertEqual(EditorModel.snapAngle(-92), -90)
        XCTAssertEqual(EditorModel.snapAngle(200), -160)
        for degrees in stride(from: -1_000.0, through: 1_000, by: 7.3) {
            XCTAssertTrue((-180...180).contains(EditorModel.snapAngle(degrees)), "\(degrees)")
        }
    }

    func testPinchScalesAndRotates() throws {
        let model = makeModel()
        model.addPresetText("Hello", style: .bold, size: 80)
        let start = try XCTUnwrap(model.selected)
        model.transform(start.id, from: start, scale: 1.5, rotation: 12)
        let layer = try XCTUnwrap(model.selected)
        XCTAssertEqual(layer.width, start.width * 1.5, accuracy: 0.001)
        XCTAssertEqual(layer.fontSize ?? 0, 120, accuracy: 0.001)
        XCTAssertEqual(layer.rotation, 12, accuracy: 0.001)
        model.transform(start.id, from: start, scale: 0.0001, rotation: 0)
        XCTAssertGreaterThanOrEqual(model.selected?.width ?? 0, 12, "Never pinched to nothing")
    }

    // MARK: - Text

    func testTextLeftEmptyIsRemovedWithoutAnUndoStep() {
        let model = makeModel()
        model.addText()
        let id = model.selectedId!
        XCTAssertEqual(model.editingTextId, id, "Opens for typing")
        model.beginChange()
        model.live(id) { $0.text = "" }
        model.discardEmptyText(id)
        XCTAssertTrue(model.design.layers.isEmpty)
        XCTAssertFalse(model.canUndo, "Nothing left in the history")
        XCTAssertNil(model.selectedId)
    }

    func testClearingExistingTextRemovesItAndUndoBringsItBack() {
        let model = makeModel()
        model.addPresetText("Shree Krishna Sweets", style: .bold, size: 60)
        let id = model.selectedId!
        model.beginChange()
        model.live(id) { $0.text = "" }
        model.discardEmptyText(id)
        XCTAssertTrue(model.design.layers.isEmpty)
        model.undo()
        model.undo()
        XCTAssertEqual(model.design.layers.first?.text, "Shree Krishna Sweets")
    }

    func testTextUsesTheDesignsScriptAndAReadableColour() throws {
        var design = TemplateLibrary.blank(format: .square, language: "ta")
        design.background = .solid("#111827")
        let model = makeModel(design)
        model.addText()
        let layer = try XCTUnwrap(model.selected)
        XCTAssertEqual(FontCatalog.choice(layer.font)?.script, .tamil)
        XCTAssertEqual(layer.color, "#FFFFFF", "Light text on a dark background")
        model.addPresetText("ஸ்ரீ கிருஷ்ணா", style: .bold, size: 50)
        XCTAssertEqual(FontCatalog.choice(model.selected?.font)?.script, .tamil)
    }

    // MARK: - Arranging

    func testLayerOrder() {
        let model = makeModel()
        model.addSticker("1")
        model.addSticker("2")
        model.addSticker("3")
        let ids = model.design.layers.map(\.id)
        model.selectedId = ids[2]
        model.moveSelected(.back)
        XCTAssertEqual(model.design.layers.map(\.id), [ids[2], ids[0], ids[1]])
        model.moveSelected(.forward)
        XCTAssertEqual(model.design.layers.map(\.id), [ids[0], ids[2], ids[1]])
        model.moveSelected(.front)
        XCTAssertEqual(model.design.layers.map(\.id), [ids[0], ids[1], ids[2]])
        model.moveSelected(.front)
        XCTAssertEqual(model.design.layers.map(\.id), [ids[0], ids[1], ids[2]], "Already on top")
        model.moveSelected(.backward)
        XCTAssertEqual(model.design.layers.map(\.id), [ids[0], ids[2], ids[1]])
    }

    func testDuplicateDeleteAndLock() throws {
        let model = makeModel()
        let id = addBox(model)
        model.toggleLock()
        XCTAssertTrue(model.selected?.isLocked == true)
        model.duplicateSelected()
        let copy = try XCTUnwrap(model.selected)
        XCTAssertNotEqual(copy.id, id)
        XCTAssertEqual(copy.x, 540)
        XCTAssertFalse(copy.isLocked, "A copy starts unlocked")
        model.deleteSelected()
        XCTAssertEqual(model.design.layers.map(\.id), [id])
        XCTAssertNil(model.selectedId)
    }

    func testTheLayerLimit() {
        var design = TemplateLibrary.blank(format: .square, language: "en")
        design.layers = (0..<Design.maxLayers).map { DesignLayer(id: "L\($0)", kind: .sticker, x: 1, y: 1, width: 10, height: 10) }
        let model = makeModel(design)
        model.addSticker("🎉")
        XCTAssertEqual(model.design.layers.count, Design.maxLayers)
        XCTAssertNotNil(model.saveError)
    }

    func testRenaming() {
        let model = makeModel()
        model.rename("  Diwali offer  ")
        XCTAssertEqual(model.design.name, "Diwali offer")
        model.rename("   ")
        XCTAssertEqual(model.design.name, "Diwali offer", "A blank name is ignored")
    }

    // MARK: - Saving

    func testLookingAtATemplateSavesNothing() async {
        let model = makeModel()
        await model.saveNow()   // what closing the editor does
        XCTAssertTrue(saved.isEmpty, "A design that wasn't changed isn't kept")
        await model.keep()      // what sharing it as it is does
        XCTAssertEqual(saved.count, 1, "Sharing keeps it")
    }

    func testSavingAfterChanges() async {
        let model = makeModel()
        await model.saveNow()
        XCTAssertTrue(saved.isEmpty, "Nothing changed, nothing saved")
        model.addSticker("🪔")
        XCTAssertTrue(model.isDirty)
        await model.saveNow()
        XCTAssertEqual(saved.count, 1)
        XCTAssertEqual(saved.last?.layers.count, 1)
        XCTAssertFalse(model.isDirty)
    }

    func testAFailedSaveIsReportedAndRetried() async {
        let model = makeModel()
        failSaves = true
        model.addSticker("🪔")
        await model.saveNow()
        XCTAssertNotNil(model.saveError)
        XCTAssertTrue(model.isDirty, "Still unsaved, so it's tried again")
        failSaves = false
        model.clearSaveError()
        await model.saveNow()
        XCTAssertEqual(saved.count, 1)
        XCTAssertNil(model.saveError)
    }

    func testAutosaveAfterAPause() async throws {
        let model = makeModel()
        model.addSticker("🪔")
        try await Task.sleep(for: .seconds(1.6))
        XCTAssertEqual(saved.count, 1, "Saved on its own about a second after the change")
    }
}
