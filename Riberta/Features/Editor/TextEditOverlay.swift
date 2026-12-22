import SwiftUI

/// Typing into a text layer: the text is shown large over a dimmed canvas with the keyboard up.
/// The design updates as you type; Done finishes (empty text removes the layer).
struct TextEditOverlay: View {
    let model: EditorModel
    let layerId: String
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            Rectangle()
                .fill(.black.opacity(0.72))
                .ignoresSafeArea()
                .onTapGesture { finish() }
            VStack(spacing: 18) {
                HStack {
                    Text("Edit text")
                        .font(.headline)
                        .foregroundStyle(.white.opacity(0.8))
                    Spacer()
                    Button("Done") { finish() }
                        .font(.headline)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 8)
                        .background(Theme.brandFill, in: Capsule())
                        .accessibilityIdentifier("text-done")
                }
                TextField("Type something", text: $text, axis: .vertical)
                    .font(preview)
                    .multilineTextAlignment(alignment)
                    .foregroundStyle(.white)
                    .tint(.white)
                    .lineLimit(1...8)
                    .focused($focused)
                    .padding(.vertical, 8)
                    .accessibilityIdentifier("text-input")
                    .onChange(of: text) { _, value in
                        model.beginChange()
                        model.live(layerId) { $0.text = value.clipped(utf16: Design.maxTextLength) }
                    }
                Text("Tip: press return for a new line.")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.55))
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
        }
        .onAppear {
            text = model.design.layer(layerId)?.text ?? ""
            focused = true
        }
    }

    private var layer: DesignLayer? { model.design.layer(layerId) }

    private var preview: Font {
        FontCatalog.swiftUIFont(layer?.font, size: 34)
    }

    private var alignment: TextAlignment {
        switch layer?.align ?? .center {
        case .leading: .leading
        case .center: .center
        case .trailing: .trailing
        }
    }

    private func finish() {
        focused = false
        let trimmed = text.trimmed
        if trimmed.isEmpty {
            model.discardEmptyText(layerId)
        } else {
            model.endChange()
            model.selectedId = layerId
        }
        model.editingTextId = nil
    }
}
