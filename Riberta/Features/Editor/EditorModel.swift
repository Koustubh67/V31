import SwiftUI
import UIKit

/// The design being edited, what's selected, and undo/redo. Every change goes through here, so
/// undo always works and the design is saved shortly after each change.
@MainActor
@Observable
final class EditorModel {
    enum Tool: String, Identifiable {
        // With nothing selected
        case elements, background, brand, layers
        // For the selected layer
        case font, color, size, style, opacity, arrange, border, shape, corner
        var id: String { rawValue }
    }

    private(set) var design: Design
    var selectedId: String? {
        didSet { if selectedId != oldValue { tool = nil } }
    }
    var tool: Tool?
    /// The text layer being typed into, if any.
    var editingTextId: String?
    /// Centre lines to draw while a layer snaps to them.
    private(set) var guides: Guides = []

    struct Guides: OptionSet {
        let rawValue: Int
        static let vertical = Guides(rawValue: 1)
        static let horizontal = Guides(rawValue: 2)
    }

    private var undoStack: [Design] = []
    private var redoStack: [Design] = []
    /// The design before the change in progress (a drag, a slider), so it's one undo step.
    private var changeStart: Design?

    private(set) var isDirty = false
    private(set) var saveError: String?
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private let save: (Design) async throws -> Design

    init(design: Design, save: @escaping (Design) async throws -> Design) {
        self.design = design
        self.save = save
    }

    var selected: DesignLayer? { design.layer(selectedId) }
    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }
    var canvasSize: CGSize { design.canvasSize }

    // MARK: - Changes

    /// Starts a change that may take many steps (dragging, a slider). Ends with `endChange`.
    func beginChange() {
        if changeStart == nil { changeStart = design }
    }

    func endChange() {
        guard let start = changeStart else { return }
        changeStart = nil
        guard start != design else { return }
        undoStack.append(start)
        if undoStack.count > 80 { undoStack.removeFirst() }
        redoStack.removeAll()
        markDirty()
    }

    /// One complete change: one undo step.
    func apply(_ change: (inout Design) -> Void) {
        beginChange()
        change(&design)
        endChange()
    }

    /// Changes a layer as part of the change in progress (call between begin and end).
    func live(_ id: String?, _ change: (inout DesignLayer) -> Void) {
        guard let id, let index = design.layers.firstIndex(where: { $0.id == id }) else { return }
        change(&design.layers[index])
    }

    /// One complete change to a layer.
    func update(_ id: String?, _ change: (inout DesignLayer) -> Void) {
        guard let id, design.layers.contains(where: { $0.id == id }) else { return }
        beginChange()
        live(id, change)
        endChange()
    }

    func updateSelected(_ change: (inout DesignLayer) -> Void) { update(selectedId, change) }

    func liveBackground(_ change: (inout DesignBackground) -> Void) { change(&design.background) }

    func rename(_ name: String) {
        let trimmed = name.trimmed.clipped(utf16: 120)
        guard !trimmed.isEmpty else { return }
        apply { $0.name = trimmed }
    }

    // MARK: - Undo

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(design)
        design = previous
        if design.layer(selectedId) == nil { selectedId = nil }
        markDirty()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(design)
        design = next
        if design.layer(selectedId) == nil { selectedId = nil }
        markDirty()
    }

    // MARK: - Adding

    private var center: CGPoint { CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2) }

    private func insert(_ layer: DesignLayer) {
        guard design.layers.count < Design.maxLayers else {
            saveError = "A design can have up to \(Design.maxLayers) items. Delete some to add more."
            return
        }
        apply { $0.layers.append(layer) }
        selectedId = layer.id
    }

    /// Adds a text box and opens it for typing.
    func addText(_ text: String = "", style: FontChoice.Style = .bold, size: Double = 90) {
        var layer = DesignLayer(kind: .text, x: center.x, y: center.y, width: 800, height: size * 1.6)
        layer.text = text
        layer.font = FontCatalog.font(style, for: TemplateLanguage.with(code: design.language).script)
        layer.fontSize = size
        layer.color = HexColor.contrasting(design.background.color)
        layer.align = .center
        insert(layer)
        editingTextId = layer.id
    }

    /// Adds ready-made text (the business name, phone…) without opening the keyboard.
    func addPresetText(_ text: String, style: FontChoice.Style, size: Double, width: Double = 820, lines: Int = 1) {
        var layer = DesignLayer(kind: .text, x: center.x, y: center.y, width: width, height: size * 1.5 * Double(max(lines, 1)))
        layer.text = text
        layer.font = FontCatalog.font(style, forText: text)
        layer.fontSize = size
        layer.color = HexColor.contrasting(design.background.color)
        layer.align = .center
        insert(layer)
    }

    /// Puts an AI idea on the design: into the text layer `id` if given, else as a new text box.
    /// The font changes to one of the same style when the idea is in another script.
    func useIdea(_ idea: String, in id: String?) {
        let text = idea.trimmed.clipped(utf16: Design.maxTextLength)
        guard !text.isEmpty else { return }
        if let id, design.layer(id)?.kind == .text {
            update(id) { layer in
                let current = FontCatalog.choice(layer.font)
                let script = Script.detect(text)
                if current?.script != script, current != nil || script != .latin {
                    layer.font = FontCatalog.font(current?.style ?? .bold, for: script)
                }
                layer.text = text
            }
            selectedId = id
        } else {
            // Short headlines go big on one line; longer ideas get two lines at a smaller size.
            let isLong = text.count > 24
            addPresetText(text, style: .bold, size: isLong ? 62 : 84, width: min(880, canvasSize.width * 0.88), lines: isLong ? 2 : 1)
        }
    }

    func addShape(_ kind: ShapeKind, fill: String) {
        let size = min(canvasSize.width, canvasSize.height) * 0.4
        let height = kind == .line ? 14 : (kind == .ribbon ? size * 0.3 : size)
        var layer = DesignLayer(kind: .shape, x: center.x, y: center.y, width: kind == .ribbon || kind == .line ? size * 1.6 : size,
                                height: height)
        layer.shape = kind
        layer.fill = fill
        insert(layer)
    }

    func addSticker(_ emoji: String) {
        let size = min(canvasSize.width, canvasSize.height) * 0.22
        var layer = DesignLayer(kind: .sticker, x: center.x, y: center.y, width: size, height: size)
        layer.emoji = emoji
        insert(layer)
    }

    /// Adds a photo, sized to its own shape.
    func addPhoto(id: String, aspect: Double, mask: ShapeKind = .rectangle) {
        let maxWidth = canvasSize.width * 0.62, maxHeight = canvasSize.height * 0.62
        var width = maxWidth, height = maxWidth * aspect
        if height > maxHeight { height = maxHeight; width = maxHeight / max(aspect, 0.01) }
        var layer = DesignLayer(kind: .image, x: center.x, y: center.y, width: width, height: height)
        layer.imageId = id
        layer.shape = mask
        insert(layer)
    }

    /// Adds a QR code: square, and big enough to scan.
    func addQRCode(id: String) {
        let size = min(canvasSize.width, canvasSize.height) * 0.36
        var layer = DesignLayer(kind: .image, x: center.x, y: center.y, width: size, height: size)
        layer.imageId = id
        layer.shape = .rectangle
        insert(layer)
    }

    // MARK: - Selected layer

    /// Text left empty is removed. If it was only just added, adding it is undone instead, so no
    /// empty step is left in the undo history.
    func discardEmptyText(_ id: String) {
        endChange()
        if let last = undoStack.last, last.layer(id) == nil {
            design = undoStack.removeLast()
            markDirty()
        } else {
            apply { $0.layers.removeAll { $0.id == id } }
        }
        selectedId = nil
    }

    func deleteSelected() {
        guard let id = selectedId else { return }
        apply { $0.layers.removeAll { $0.id == id } }
        selectedId = nil
    }

    func duplicateSelected() {
        guard let layer = selected else { return }
        var copy = layer
        copy.id = UUID().uuidString
        copy.x += 40
        copy.y += 40
        copy.locked = nil
        insert(copy)
    }

    enum Move { case forward, backward, front, back }

    func moveSelected(_ move: Move) {
        guard let id = selectedId, let index = design.layers.firstIndex(where: { $0.id == id }) else { return }
        apply { design in
            let layer = design.layers.remove(at: index)
            let target: Int
            switch move {
            case .forward: target = min(index + 1, design.layers.count)
            case .backward: target = max(index - 1, 0)
            case .front: target = design.layers.count
            case .back: target = 0
            }
            design.layers.insert(layer, at: target)
        }
    }

    func centerSelected(horizontally: Bool) {
        // Read the size first: the closure runs while the design is being changed in place.
        let size = canvasSize
        updateSelected { layer in
            if horizontally { layer.x = size.width / 2 } else { layer.y = size.height / 2 }
        }
    }

    func toggleLock() {
        updateSelected { $0.locked = $0.isLocked ? nil : true }
    }

    // MARK: - Gestures (canvas units)

    /// Moves a layer's centre, snapping to the canvas centre lines within `snap` units.
    func move(_ id: String, from start: CGPoint, by translation: CGSize, snap: Double) {
        var x = start.x + translation.width
        var y = start.y + translation.height
        var found: Guides = []
        if abs(x - canvasSize.width / 2) < snap { x = canvasSize.width / 2; found.insert(.vertical) }
        if abs(y - canvasSize.height / 2) < snap { y = canvasSize.height / 2; found.insert(.horizontal) }
        if found != guides {
            if !found.isEmpty { UIImpactFeedbackGenerator(style: .light).impactOccurred(intensity: 0.6) }
            guides = found
        }
        live(id) { layer in
            layer.x = x
            layer.y = y
        }
    }

    func clearGuides() { guides = [] }

    /// Scales and rotates a layer from its state when the gesture began (pinch and twist).
    func transform(_ id: String, from start: DesignLayer, scale: Double, rotation: Double) {
        let factor = max(0.05, scale)
        live(id) { layer in
            layer.width = max(12, start.width * factor)
            layer.height = max(12, start.height * factor)
            if let size = start.fontSize { layer.fontSize = max(6, size * factor) }
            if let radius = start.cornerRadius { layer.cornerRadius = radius * factor }
            layer.rotation = Self.snapAngle(start.rotation + rotation)
        }
    }

    enum Handle { case corner, right, bottom, rotate }

    /// Drags a selection handle to `point` (canvas units). Resizing keeps the opposite side in place.
    func drag(_ handle: Handle, of id: String, from start: DesignLayer, to point: CGPoint) {
        let angle = start.rotation * .pi / 180
        let ux = CGPoint(x: cos(angle), y: sin(angle))
        let uy = CGPoint(x: -sin(angle), y: cos(angle))
        func along(_ origin: CGPoint) -> (Double, Double) {
            let dx = point.x - origin.x, dy = point.y - origin.y
            return (dx * ux.x + dy * ux.y, dx * uy.x + dy * uy.y)
        }
        let c = CGPoint(x: start.x, y: start.y)
        let minimum = 24.0
        switch handle {
        case .corner:
            let anchor = CGPoint(x: c.x - start.width / 2 * ux.x - start.height / 2 * uy.x,
                                 y: c.y - start.width / 2 * ux.y - start.height / 2 * uy.y)
            let (dx, dy) = along(anchor)
            let diagonal = start.width * start.width + start.height * start.height
            let factor = max(minimum / min(start.width, start.height), (dx * start.width + dy * start.height) / max(diagonal, 1))
            let width = start.width * factor, height = start.height * factor
            live(id) { layer in
                layer.width = width
                layer.height = height
                layer.x = anchor.x + width / 2 * ux.x + height / 2 * uy.x
                layer.y = anchor.y + width / 2 * ux.y + height / 2 * uy.y
                if let size = start.fontSize { layer.fontSize = max(6, size * factor) }
                if let radius = start.cornerRadius { layer.cornerRadius = radius * factor }
            }
        case .right:
            let anchor = CGPoint(x: c.x - start.width / 2 * ux.x, y: c.y - start.width / 2 * ux.y)
            let width = max(minimum, along(anchor).0)
            live(id) { layer in
                layer.width = width
                layer.x = anchor.x + width / 2 * ux.x
                layer.y = anchor.y + width / 2 * ux.y
            }
        case .bottom:
            let anchor = CGPoint(x: c.x - start.height / 2 * uy.x, y: c.y - start.height / 2 * uy.y)
            let height = max(minimum, along(anchor).1)
            live(id) { layer in
                layer.height = height
                layer.x = anchor.x + height / 2 * uy.x
                layer.y = anchor.y + height / 2 * uy.y
            }
        case .rotate:
            // The handle sits below the layer, so "straight down" is 0°.
            let degrees = atan2(point.y - c.y, point.x - c.x) * 180 / .pi - 90
            live(id) { $0.rotation = Self.snapAngle(degrees) }
        }
    }

    /// Snaps to 0°, 45°, 90°… when within 4°.
    static func snapAngle(_ degrees: Double) -> Double {
        var value = degrees.truncatingRemainder(dividingBy: 360)
        if value > 180 { value -= 360 }
        if value < -180 { value += 360 }
        let nearest = (value / 45).rounded() * 45
        return abs(value - nearest) < 4 ? nearest : value
    }

    // MARK: - Saving

    private func markDirty() {
        isDirty = true
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(1.2))
            guard !Task.isCancelled else { return }
            await self?.saveNow()
        }
    }

    /// Saves the design even if nothing changed, e.g. a template shared just as it is.
    func keep() async {
        isDirty = true
        await saveNow()
    }

    /// Saves now if anything changed (also called when the editor closes).
    func saveNow() async {
        saveTask?.cancel()
        guard isDirty else { return }
        isDirty = false
        do {
            let stored = try await save(design)
            // Keep local edits made while saving; only adopt server-side clean-ups of the same version.
            if stored.layers.count == design.layers.count, changeStart == nil, !isDirty {
                design.updatedAt = stored.updatedAt
            }
        } catch {
            isDirty = true
            saveError = error.userMessage
        }
    }

    func clearSaveError() { saveError = nil }
}
