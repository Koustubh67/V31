import SwiftUI
import PhotosUI

/// The full-screen editor: the canvas in the middle, undo/redo and share at the top, and the
/// tools at the bottom (what to add when nothing is selected, or how to change the selected item).
struct EditorView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var model: EditorModel
    @State private var pinchStart: DesignLayer?

    // Photos
    @State private var photoTarget: PhotoTarget?
    @State private var showPhotoPicker = false
    @State private var photoItem: PhotosPickerItem?
    @State private var isWorking = false

    /// The QR code sheet is open: for a code on the design, or (nil layer) to add one.
    @State private var qrCode: QRTarget?
    @State private var showExport = false
    /// Ask AI is open: for the selected text layer, or (nil layer) to add new text.
    @State private var ideas: IdeasTarget?
    @State private var showRename = false
    @State private var newName = ""
    @State private var errorMessage: String?

    struct IdeasTarget: Identifiable {
        let layerId: String?
        var id: String { layerId ?? "new" }
    }

    struct QRTarget: Identifiable {
        let layerId: String?
        var id: String { layerId ?? "new" }
    }

    /// Where a picked photo goes.
    enum PhotoTarget: Equatable {
        case newLayer
        case layer(String)
        case background
    }

    init(design: Design, session: MerchantSession) {
        _model = State(initialValue: EditorModel(design: design) { design in try await session.saveDesign(design) })
    }

    var body: some View {
        VStack(spacing: 0) {
            topBar
            canvasArea
            bottomArea
        }
        .background(Theme.editorBackdrop.ignoresSafeArea())
        .overlay {
            if let id = model.editingTextId {
                TextEditOverlay(model: model, layerId: id)
                    .transition(.opacity)
            }
        }
        .overlay {
            if isWorking {
                ProgressView()
                    .controlSize(.large)
                    .padding(28)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .animation(.easeOut(duration: 0.18), value: model.editingTextId)
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem, matching: .images)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            photoItem = nil
            Task { await loadPhoto(item) }
        }
        .sheet(isPresented: $showExport) {
            ExportSheet(design: model.design)
                .environment(session)
        }
        .sheet(item: $ideas) { target in
            IdeasSheet(design: model.design, profile: session.profile, provider: Ideas.provider(isDemo: session.isDemo),
                       kinds: [.text, .caption], applyTitle: target.layerId == nil ? "Add" : "Use") { idea in
                model.useIdea(idea, in: target.layerId)
                session.showToast(target.layerId == nil ? "Text added" : "Text changed", symbol: "sparkles")
            }
        }
        .sheet(item: $qrCode) { target in
            QRCodeSheet(profile: session.profile, applyTitle: target.layerId == nil ? "Add" : "Change") { image in
                placeQRCode(image, in: target.layerId)
            }
        }
        .alert("Rename design", isPresented: $showRename) {
            TextField("Name", text: $newName)
            Button("Cancel", role: .cancel) {}
            Button("Save") { model.rename(newName) }
        }
        .errorAlert(message: $errorMessage)
        .errorAlert("Couldn't save", message: Binding(get: { model.saveError }, set: { if $0 == nil { model.clearSaveError() } }))
        .task {
            #if DEBUG
            DebugEditor.apply(model)
            #endif
        }
        .toastOverlay(session)
        .statusBarHidden(false)
    }

    // MARK: - Top bar

    private var topBar: some View {
        HStack(spacing: 6) {
            Button {
                Task {
                    model.selectedId = nil
                    await model.saveNow()
                    dismiss()
                }
            } label: {
                Image(systemName: "chevron.down")
                    .font(.body.weight(.semibold))
                    .frame(width: 40, height: 40)
            }
            .accessibilityLabel("Close")
            .accessibilityIdentifier("editor-close")

            Button { model.undo() } label: {
                Image(systemName: "arrow.uturn.backward").frame(width: 40, height: 40)
            }
            .disabled(!model.canUndo)
            .accessibilityLabel("Undo")
            Button { model.redo() } label: {
                Image(systemName: "arrow.uturn.forward").frame(width: 40, height: 40)
            }
            .disabled(!model.canRedo)
            .accessibilityLabel("Redo")

            Spacer(minLength: 4)
            Button {
                newName = model.design.name
                showRename = true
            } label: {
                VStack(spacing: 1) {
                    Text(model.design.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                    Text(model.design.format.title)
                        .font(.caption2)
                        .foregroundStyle(Theme.muted)
                }
                .foregroundStyle(.primary)
                .frame(maxWidth: 170)
            }
            .accessibilityHint("Rename")
            Spacer(minLength: 4)

            Button {
                model.selectedId = nil
                showExport = true
                // A design that's shared belongs in My designs, even if it wasn't changed.
                if session.design(id: model.design.id) == nil {
                    Task { await model.keep() }
                }
            } label: {
                Label("Share", systemImage: "square.and.arrow.up")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .foregroundStyle(.white)
                    .background(Theme.brandFill, in: Capsule())
            }
            .accessibilityIdentifier("editor-share")
        }
        .font(.body.weight(.medium))
        .tint(.primary)
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(.bar)
    }

    // MARK: - Canvas

    private var canvasArea: some View {
        GeometryReader { proxy in
            let canvas = model.canvasSize
            let available = CGSize(width: proxy.size.width - 32, height: proxy.size.height - 40)
            let scale = max(0.05, min(available.width / canvas.width, available.height / canvas.height))
            ZStack {
                Color.clear
                    .contentShape(Rectangle())
                    .onTapGesture { model.selectedId = nil }
                EditorCanvas(model: model, scale: scale) { id in
                    pickPhoto(.layer(id))
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .simultaneousGesture(EditorCanvas.pinchAndRotate(model: model, start: $pinchStart))
        }
        .clipped()
    }

    // MARK: - Bottom

    @ViewBuilder
    private var bottomArea: some View {
        VStack(spacing: 0) {
            if let tool = model.tool {
                ToolPanel(tool: tool, model: model, session: session, pickPhoto: pickPhoto, removeBackground: removeBackground)
                    .frame(maxWidth: .infinity)
                    .background(Theme.surface)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            Divider()
            if let selected = model.selected {
                LayerToolbar(layer: selected, model: model, pickPhoto: pickPhoto, removeBackground: removeBackground) {
                    model.tool = nil
                    ideas = IdeasTarget(layerId: selected.id)
                }
            } else {
                InsertToolbar(model: model, pickPhoto: pickPhoto, addQRCode: {
                    model.tool = nil
                    qrCode = QRTarget(layerId: nil)
                }) {
                    model.tool = nil
                    ideas = IdeasTarget(layerId: nil)
                }
            }
        }
        .background(.bar)
        .animation(.snappy(duration: 0.25), value: model.tool)
    }

    // MARK: - Photos

    private func pickPhoto(_ target: PhotoTarget) {
        // A QR code is changed by typing, not by picking a photo.
        if case .layer(let id) = target, model.design.layer(id)?.isQRCode == true {
            model.tool = nil
            qrCode = QRTarget(layerId: id)
            return
        }
        photoTarget = target
        showPhotoPicker = true
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        isWorking = true
        defer { isWorking = false }
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                throw MerchantError.invalid("This photo couldn't be opened. Try another one.")
            }
            let id = try LocalMediaStore.save(image)
            let aspect = image.size.height / max(image.size.width, 1)
            switch photoTarget ?? .newLayer {
            case .newLayer:
                model.addPhoto(id: id, aspect: aspect)
            case .layer(let layerId):
                model.update(layerId) { $0.imageId = id }
                model.selectedId = layerId
            case .background:
                model.apply { design in
                    design.background.kind = .image
                    design.background.imageId = id
                    if design.background.dim == nil { design.background.dim = 0.15 }
                }
            }
        } catch {
            errorMessage = error.userMessage
        }
        photoTarget = nil
    }

    /// Puts a QR code on the design: in place of the one in layer `layerId`, or as a new layer.
    private func placeQRCode(_ image: UIImage, in layerId: String?) {
        do {
            let id = try LocalMediaStore.save(image, id: QRCode.newId())
            if let layerId {
                model.update(layerId) { $0.imageId = id }
            } else {
                model.addQRCode(id: id)
            }
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func removeBackground() {
        guard let layer = model.selected, layer.kind == .image, let image = LocalMediaStore.load(layer.imageId) else { return }
        isWorking = true
        Task {
            defer { isWorking = false }
            do {
                let cutout = try await BackgroundRemover.cutOut(image)
                let id = try LocalMediaStore.save(cutout)
                let aspect = cutout.size.height / max(cutout.size.width, 1)
                model.update(layer.id) { layer in
                    layer.imageId = id
                    layer.height = layer.width * aspect
                    layer.shape = .rectangle
                    layer.cornerRadius = nil
                    layer.stroke = nil
                }
                session.showToast("Background removed", symbol: "wand.and.stars")
            } catch {
                errorMessage = error.userMessage
            }
        }
    }
}

#if DEBUG
/// Debug-only: `-RBScreen editor-text` selects the first text layer and opens the font panel, for screenshots.
enum DebugEditor {
    @MainActor
    static func apply(_ model: EditorModel) {
        switch DebugLaunch.screen {
        case "editor-text":
            model.selectedId = model.design.layers.last { $0.kind == .text }?.id
            model.tool = .font
        case "editor-elements":
            model.tool = .elements
        case "editor-background":
            model.tool = .background
        default:
            break
        }
    }
}
#endif
