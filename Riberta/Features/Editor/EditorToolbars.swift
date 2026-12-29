import SwiftUI

/// A tool button: an icon over a short label.
struct ToolButton: View {
    let title: String
    let symbol: String
    var isActive = false
    var tint: Color = .primary
    var minWidth: CGFloat = 62
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: symbol)
                    .font(.system(size: 19, weight: .medium))
                    .frame(height: 24)
                Text(title)
                    .font(.caption2.weight(.medium))
                    .lineLimit(1)
            }
            .foregroundStyle(isActive ? Theme.brand : tint)
            .frame(minWidth: minWidth)
            .padding(.vertical, 8)
            .background(isActive ? Theme.brand.opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(isActive ? .isSelected : [])
    }
}

/// With nothing selected: what can be added.
struct InsertToolbar: View {
    let model: EditorModel
    let pickPhoto: (EditorView.PhotoTarget) -> Void
    let addQRCode: () -> Void
    let askAI: () -> Void

    /// Narrower buttons, so most fit across the screen (the rest scroll).
    private let width: CGFloat = 50

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ToolButton(title: "Ask AI", symbol: "sparkles", tint: Theme.brand, minWidth: width, action: askAI)
                    .accessibilityIdentifier("ask-ai")
                ToolButton(title: "Text", symbol: "textformat", minWidth: width) { model.addText() }
                    .accessibilityIdentifier("add-text")
                ToolButton(title: "Photo", symbol: "photo.on.rectangle.angled", minWidth: width) { pickPhoto(.newLayer) }
                ToolButton(title: "QR code", symbol: "qrcode", minWidth: width, action: addQRCode)
                    .accessibilityIdentifier("add-qr")
                toggle("Elements", "square.on.circle", .elements)
                toggle("Background", "paintpalette", .background)
                toggle("Brand", "storefront", .brand)
                toggle("Layers", "square.3.layers.3d", .layers)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
    }

    private func toggle(_ title: String, _ symbol: String, _ tool: EditorModel.Tool) -> some View {
        ToolButton(title: title, symbol: symbol, isActive: model.tool == tool, minWidth: width) {
            model.tool = model.tool == tool ? nil : tool
        }
        .accessibilityIdentifier("tool-\(tool.rawValue)")
    }
}

/// With a layer selected: what can be changed about it.
struct LayerToolbar: View {
    let layer: DesignLayer
    let model: EditorModel
    let pickPhoto: (EditorView.PhotoTarget) -> Void
    let removeBackground: () -> Void
    let askAI: () -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 2) {
                ToolButton(title: "Done", symbol: "checkmark.circle.fill", tint: Theme.brand) { model.selectedId = nil }
                    .accessibilityIdentifier("deselect")
                Divider().frame(height: 34).padding(.horizontal, 2)
                if layer.isLocked {
                    ToolButton(title: "Unlock", symbol: "lock.open") { model.toggleLock() }
                } else {
                    kindTools
                    toggle("Opacity", "circle.lefthalf.filled", .opacity)
                    toggle("Arrange", "square.3.layers.3d.top.filled", .arrange)
                    ToolButton(title: "Duplicate", symbol: "plus.square.on.square") { model.duplicateSelected() }
                    ToolButton(title: "Delete", symbol: "trash", tint: Theme.danger) { model.deleteSelected() }
                        .accessibilityIdentifier("delete-layer")
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
        }
    }

    @ViewBuilder
    private var kindTools: some View {
        switch layer.kind {
        case .text:
            ToolButton(title: "Edit", symbol: "character.cursor.ibeam") { model.editingTextId = layer.id }
                .accessibilityIdentifier("edit-text")
            ToolButton(title: "Ask AI", symbol: "sparkles", tint: Theme.brand, action: askAI)
                .accessibilityIdentifier("ask-ai-layer")
            toggle("Font", "textformat.alt", .font)
            toggle("Colour", "paintbrush.pointed", .color)
            toggle("Size", "textformat.size", .size)
            toggle("Style", "wand.and.stars", .style)
        case .shape:
            toggle("Colour", "paintbrush.pointed", .color)
            toggle("Shape", "star.square.on.square", .shape)
            toggle("Border", "square.dashed", .border)
            if layer.shape == .rectangle { toggle("Corners", "square.on.square.squareshape.controlhandles", .corner) }
        // Always square and uncropped, so it still scans.
        case .image where layer.isQRCode:
            ToolButton(title: "Change", symbol: "qrcode") { pickPhoto(.layer(layer.id)) }
                .accessibilityIdentifier("change-qr")
            toggle("Size", "arrow.up.left.and.arrow.down.right", .size)
        case .image:
            ToolButton(title: layer.imageId == nil ? "Add photo" : "Replace", symbol: "photo.badge.plus") {
                pickPhoto(.layer(layer.id))
            }
            if layer.imageId != nil {
                ToolButton(title: "Cut out", symbol: "person.crop.rectangle.badge.plus") { removeBackground() }
            }
            toggle("Crop shape", "circle.square", .shape)
            toggle("Border", "square.dashed", .border)
            if layer.shape ?? .rectangle == .rectangle { toggle("Corners", "square.on.square.squareshape.controlhandles", .corner) }
        case .sticker:
            toggle("Size", "arrow.up.left.and.arrow.down.right", .size)
        }
    }

    private func toggle(_ title: String, _ symbol: String, _ tool: EditorModel.Tool) -> some View {
        ToolButton(title: title, symbol: symbol, isActive: model.tool == tool) {
            model.tool = model.tool == tool ? nil : tool
        }
        .accessibilityIdentifier("tool-\(tool.rawValue)")
    }
}
