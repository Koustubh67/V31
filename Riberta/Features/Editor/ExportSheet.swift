import SwiftUI

/// Share to WhatsApp or Instagram, save to Photos, or get a print-ready PDF.
struct ExportSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let design: Design

    @State private var shareItem: ShareItem?
    @State private var busy: String?
    @State private var errorMessage: String?
    @State private var showCaptions = false

    private var pixels: String {
        let size = design.format.exportPixelSize
        return "\(Int(size.width)) × \(Int(size.height)) px"
    }

    private var emptyPhotoFrames: Int {
        design.layers.filter { $0.kind == .image && !LocalMediaStore.exists($0.imageId) }.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 18) {
                    preview
                    if emptyPhotoFrames > 0 {
                        Label(emptyPhotoFrames == 1 ? "The empty photo frame is left out. Tap it in the editor to add a photo."
                                                    : "\(emptyPhotoFrames) empty photo frames are left out. Tap them in the editor to add photos.",
                              systemImage: "photo.badge.exclamationmark")
                            .font(.footnote)
                            .foregroundStyle(Theme.warning)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    VStack(spacing: 10) {
                        action("Share image", detail: "WhatsApp, Instagram, Facebook…", symbol: "square.and.arrow.up", key: "png") {
                            try share(.png)
                        }
                        .accessibilityIdentifier("export-share")
                        action("Save to Photos", detail: pixels, symbol: "photo.on.rectangle", key: "photos") {
                            try await DesignExporter.saveToPhotos(design)
                            session.showToast("Saved to Photos")
                            dismiss()
                        }
                        action("PDF for printing", detail: design.format == .poster ? "A4, sharp text" : "Sharp text at any size",
                               symbol: "printer", key: "pdf") {
                            try share(.pdf)
                        }
                        action("Smaller JPG", detail: "Quicker to send", symbol: "doc.zipper", key: "jpeg") {
                            try share(.jpeg)
                        }
                    }
                    captionIdeas
                }
                .padding(Theme.gutter)
            }
            .background(Theme.background)
            .navigationTitle("Share")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .sheet(item: $shareItem) { ActivityView(items: $0.items).ignoresSafeArea() }
            .sheet(isPresented: $showCaptions) {
                IdeasSheet(design: design, profile: session.profile, provider: Ideas.provider(isDemo: session.isDemo), kinds: [.caption])
            }
            .errorAlert(message: $errorMessage)
        }
        .tint(Theme.brand)
        .presentationDetents([.large])
    }

    private var preview: some View {
        let exportDesign = design
        return GeometryReader { proxy in
            let maxHeight: CGFloat = 340
            let width = min(proxy.size.width, maxHeight / CGFloat(design.format.aspect))
            DesignCanvasView(design: exportDesign, scale: width / design.canvasSize.width, mode: .export)
                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: .black.opacity(0.15), radius: 12, y: 6)
                .frame(maxWidth: .infinity)
        }
        .frame(height: min(340, (UIScreen.main.bounds.width - 32) * CGFloat(design.format.aspect)))
        .accessibilityLabel("Preview of \(design.name)")
    }

    /// AI writes a caption to copy and paste when posting.
    private var captionIdeas: some View {
        Button { showCaptions = true } label: {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(LinearGradient(colors: Theme.heroColors, startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Write a caption with AI").font(.body.weight(.semibold)).foregroundStyle(.primary)
                    Text("Copy it, then paste it when you post").font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Theme.brand.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.brand.opacity(0.18), lineWidth: 1) }
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityIdentifier("caption-ideas")
    }

    private func share(_ type: DesignExporter.FileType) throws {
        let url = try DesignExporter.file(design, type: type)
        shareItem = ShareItem(items: [url])
    }

    private func action(_ title: String, detail: String, symbol: String, key: String,
                        perform: @escaping () async throws -> Void) -> some View {
        Button {
            busy = key
            Task {
                // Let the spinner show before the (synchronous) render starts.
                try? await Task.sleep(for: .milliseconds(30))
                do {
                    try await perform()
                } catch {
                    errorMessage = error.userMessage
                }
                busy = nil
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(Theme.brand)
                    .frame(width: 32)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold)).foregroundStyle(.primary)
                    Text(detail).font(.caption).foregroundStyle(Theme.muted)
                }
                Spacer()
                if busy == key { ProgressView() }
            }
            .padding(16)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(busy != nil)
    }
}
