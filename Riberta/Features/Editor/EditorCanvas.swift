import SwiftUI

/// The design on screen, with touch handling: tap to select, drag to move, pinch and twist to
/// resize and rotate, handles to resize one side or rotate, and centre-line snapping.
struct EditorCanvas: View {
    @Bindable var model: EditorModel
    /// Screen points per canvas unit.
    let scale: CGFloat
    /// Opens the photo picker for a photo frame, or the QR code sheet for a QR code.
    let pickPhoto: (String) -> Void

    @State private var dragStart: CGPoint?
    @State private var gestureStart: DesignLayer?
    @State private var handleStart: DesignLayer?

    private var size: CGSize {
        CGSize(width: model.canvasSize.width * scale, height: model.canvasSize.height * scale)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            DesignCanvasView(design: model.design, scale: scale, mode: .editor, hiddenLayerId: model.editingTextId)
                .contentShape(Rectangle())
                .onTapGesture {
                    model.selectedId = nil
                }
                .accessibilityIdentifier("canvas")

            ForEach(model.design.layers) { layer in
                hitArea(for: layer)
            }

            guides
            if let selected = model.selected, model.editingTextId == nil {
                SelectionOverlay(layer: selected, scale: scale, model: model, handleStart: $handleStart)
            }
        }
        .frame(width: size.width, height: size.height)
        .coordinateSpace(.named("canvas"))
        .shadow(color: .black.opacity(0.18), radius: 18, y: 8)
    }

    // MARK: Layers

    private func hitArea(for layer: DesignLayer) -> some View {
        Rectangle()
            .fill(Color.white.opacity(0.001))
            .frame(width: max(layer.width * scale, 28), height: max(layer.height * scale, 28))
            .rotationEffect(.degrees(layer.rotation))
            .position(x: layer.x * scale, y: layer.y * scale)
            .onTapGesture { tap(layer) }
            .gesture(moveGesture(layer))
            .accessibilityElement()
            .accessibilityLabel(layer.summary)
            .accessibilityAddTraits(.isButton)
            .accessibilityAddTraits(model.selectedId == layer.id ? .isSelected : [])
            .accessibilityIdentifier("layer-\(layer.kind.rawValue)")
    }

    private func tap(_ layer: DesignLayer) {
        if model.selectedId == layer.id {
            // A second tap edits: type into text, choose a photo for an empty frame.
            if layer.kind == .text, !layer.isLocked {
                model.editingTextId = layer.id
            } else if layer.kind == .image, !layer.isLocked {
                pickPhoto(layer.id)
            }
        } else {
            model.selectedId = layer.id
            if layer.kind == .image, layer.imageId == nil, !layer.isLocked { pickPhoto(layer.id) }
        }
    }

    private func moveGesture(_ layer: DesignLayer) -> some Gesture {
        DragGesture(minimumDistance: 4, coordinateSpace: .named("canvas"))
            .onChanged { value in
                if dragStart == nil {
                    model.selectedId = layer.id
                    guard !layer.isLocked else { return }
                    model.beginChange()
                    dragStart = CGPoint(x: layer.x, y: layer.y)
                }
                guard let start = dragStart else { return }
                let translation = CGSize(width: value.translation.width / scale, height: value.translation.height / scale)
                model.move(layer.id, from: start, by: translation, snap: 7 / scale)
            }
            .onEnded { _ in
                dragStart = nil
                model.clearGuides()
                model.endChange()
            }
    }

    /// Pinch to resize and twist to rotate the selected layer. Attached to the whole editor area,
    /// so it works even when fingers land outside a small layer.
    static func pinchAndRotate(model: EditorModel, start: Binding<DesignLayer?>) -> some Gesture {
        MagnifyGesture()
            .simultaneously(with: RotateGesture())
            .onChanged { value in
                guard let selected = model.selected, !selected.isLocked else { return }
                if start.wrappedValue == nil {
                    model.beginChange()
                    start.wrappedValue = selected
                }
                guard let initial = start.wrappedValue else { return }
                let magnification = value.first?.magnification ?? 1
                let rotation = value.second?.rotation.degrees ?? 0
                model.transform(initial.id, from: initial, scale: magnification, rotation: rotation)
            }
            .onEnded { _ in
                start.wrappedValue = nil
                model.endChange()
            }
    }

    // MARK: Guides

    @ViewBuilder
    private var guides: some View {
        if model.guides.contains(.vertical) {
            Rectangle()
                .fill(Color(rgb: 0xEC4899))
                .frame(width: 1.5, height: size.height)
                .position(x: size.width / 2, y: size.height / 2)
                .allowsHitTesting(false)
        }
        if model.guides.contains(.horizontal) {
            Rectangle()
                .fill(Color(rgb: 0xEC4899))
                .frame(width: size.width, height: 1.5)
                .position(x: size.width / 2, y: size.height / 2)
                .allowsHitTesting(false)
        }
    }
}

/// The outline and handles around the selected layer.
private struct SelectionOverlay: View {
    let layer: DesignLayer
    let scale: CGFloat
    let model: EditorModel
    @Binding var handleStart: DesignLayer?

    private var angle: Double { layer.rotation * .pi / 180 }

    /// A point in the layer's own (unrotated) frame, relative to its centre, on screen.
    private func screenPoint(_ localX: Double, _ localY: Double) -> CGPoint {
        let x = localX * cos(angle) - localY * sin(angle)
        let y = localX * sin(angle) + localY * cos(angle)
        return CGPoint(x: (layer.x + x) * scale, y: (layer.y + y) * scale)
    }

    var body: some View {
        let w = layer.width, h = layer.height
        ZStack(alignment: .topLeading) {
            Rectangle()
                .strokeBorder(Theme.selection, style: StrokeStyle(lineWidth: 1.5, dash: layer.isLocked ? [5, 4] : []))
                .frame(width: w * scale + 6, height: h * scale + 6)
                .rotationEffect(.degrees(layer.rotation))
                .position(x: layer.x * scale, y: layer.y * scale)
                .allowsHitTesting(false)

            if layer.isLocked {
                Image(systemName: "lock.fill")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white)
                    .padding(5)
                    .background(Theme.selection, in: Circle())
                    .position(screenPoint(w / 2, -h / 2))
                    .allowsHitTesting(false)
            } else {
                if layer.kind != .sticker, !layer.isQRCode {
                    handle(.right, at: screenPoint(w / 2 + 3 / scale, 0), shape: .bar(vertical: true))
                    handle(.bottom, at: screenPoint(0, h / 2 + 3 / scale), shape: .bar(vertical: false))
                }
                handle(.corner, at: screenPoint(w / 2 + 3 / scale, h / 2 + 3 / scale), shape: .dot)
                handle(.rotate, at: screenPoint(0, h / 2 + 34 / scale), shape: .rotate)
            }
        }
    }

    private enum HandleShape { case dot, bar(vertical: Bool), rotate }

    private func handle(_ kind: EditorModel.Handle, at point: CGPoint, shape: HandleShape) -> some View {
        Group {
            switch shape {
            case .dot:
                Circle().fill(.white).frame(width: 18, height: 18)
                    .overlay { Circle().strokeBorder(Theme.selection, lineWidth: 2) }
            case .bar(let vertical):
                Capsule().fill(.white)
                    .frame(width: vertical ? 8 : 22, height: vertical ? 22 : 8)
                    .overlay { Capsule().strokeBorder(Theme.selection, lineWidth: 2) }
                    .rotationEffect(.degrees(layer.rotation))
            case .rotate:
                Image(systemName: "arrow.triangle.2.circlepath")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(Theme.selection)
                    .frame(width: 26, height: 26)
                    .background(.white, in: Circle())
                    .overlay { Circle().strokeBorder(Theme.selection, lineWidth: 1.5) }
            }
        }
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .frame(width: 44, height: 44)
        .contentShape(Rectangle())
        .position(point)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .named("canvas"))
                .onChanged { value in
                    if handleStart == nil {
                        model.beginChange()
                        handleStart = layer
                    }
                    guard let start = handleStart else { return }
                    let point = CGPoint(x: value.location.x / scale, y: value.location.y / scale)
                    model.drag(kind, of: start.id, from: start, to: point)
                }
                .onEnded { _ in
                    handleStart = nil
                    model.endChange()
                }
        )
        .accessibilityHidden(true)
    }
}
