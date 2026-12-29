import SwiftUI
import UIKit

/// Draws a design. The same view is used on screen, for thumbnails and for exporting, so what
/// the merchant sees is exactly what gets shared or printed.
struct DesignCanvasView: View {
    enum Mode {
        /// Empty photo frames show an "Add photo" placeholder.
        case editor
        /// Gallery and list previews: placeholders are quieter.
        case thumbnail
        /// The finished image: empty photo frames are left out.
        case export
    }

    let design: Design
    /// Screen points per canvas unit.
    let scale: CGFloat
    var mode: Mode = .editor
    /// A layer to leave out (while its text is being typed over the canvas).
    var hiddenLayerId: String?

    var body: some View {
        let size = design.canvasSize
        ZStack(alignment: .topLeading) {
            DesignBackgroundView(background: design.background)
            ForEach(design.layers) { layer in
                if layer.id != hiddenLayerId, shouldDraw(layer) {
                    LayerContentView(layer: layer, scale: scale, mode: mode)
                        .frame(width: layer.width * scale, height: layer.height * scale)
                        .rotationEffect(.degrees(layer.rotation))
                        .opacity(layer.opacity)
                        .position(x: layer.x * scale, y: layer.y * scale)
                }
            }
        }
        .frame(width: size.width * scale, height: size.height * scale)
        .clipped()
        .environment(\.layoutDirection, .leftToRight)
    }

    private func shouldDraw(_ layer: DesignLayer) -> Bool {
        if mode == .export, layer.kind == .image, !LocalMediaStore.exists(layer.imageId) { return false }
        if layer.kind == .text, (layer.text ?? "").trimmed.isEmpty, mode == .export { return false }
        return true
    }
}

struct DesignBackgroundView: View {
    let background: DesignBackground

    var body: some View {
        let base = Color(hex: background.color, fallback: .white)
        switch background.kind {
        case .solid:
            base
        case .gradient:
            let (start, end) = Self.points(angle: background.angle ?? 160)
            LinearGradient(colors: [base, Color(hex: background.color2, fallback: base)], startPoint: start, endPoint: end)
        case .image:
            ZStack {
                base
                if let image = LocalMediaStore.load(background.imageId) {
                    GeometryReader { proxy in
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(width: proxy.size.width, height: proxy.size.height)
                            .clipped()
                    }
                }
                Color.black.opacity(background.dim ?? 0)
            }
        }
    }

    /// 0° runs top → bottom, 90° runs left → right.
    static func points(angle: Double) -> (UnitPoint, UnitPoint) {
        let radians = angle * .pi / 180
        let dx = sin(radians) / 2, dy = cos(radians) / 2
        return (UnitPoint(x: 0.5 - dx, y: 0.5 - dy), UnitPoint(x: 0.5 + dx, y: 0.5 + dy))
    }
}

/// One layer's content, drawn to fill its frame.
struct LayerContentView: View {
    let layer: DesignLayer
    let scale: CGFloat
    var mode: DesignCanvasView.Mode = .editor

    var body: some View {
        switch layer.kind {
        case .text: text
        case .shape: shape
        case .image: photo
        case .sticker: sticker
        }
    }

    // MARK: Text

    private var alignment: (TextAlignment, Alignment) {
        switch layer.align ?? .center {
        case .leading: (.leading, .leading)
        case .center: (.center, .center)
        case .trailing: (.trailing, .trailing)
        }
    }

    private var text: some View {
        let size = CGFloat(layer.fontSize ?? 60) * scale
        let highlight = layer.highlight.map { Color(hex: $0) }
        let inset = highlight == nil ? 0 : size * 0.28
        return Text(layer.text ?? "")
            .font(FontCatalog.swiftUIFont(layer.font, size: size))
            .kerning(CGFloat(layer.letterSpacing ?? 0) * scale)
            .lineSpacing(CGFloat(layer.lineSpacing ?? 0) * scale)
            .multilineTextAlignment(alignment.0)
            .foregroundStyle(Color(hex: layer.color, fallback: .black))
            .minimumScaleFactor(0.05)
            .padding(.horizontal, inset)
            .padding(.vertical, inset * 0.5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment.1)
            .background {
                if let highlight {
                    RoundedRectangle(cornerRadius: CGFloat(layer.cornerRadius ?? 0) * scale, style: .continuous)
                        .fill(highlight)
                }
            }
            .shadow(color: .black.opacity(layer.shadow == true ? 0.4 : 0), radius: 10 * scale, x: 0, y: 4 * scale)
    }

    // MARK: Shape

    private var shape: some View {
        let kind = layer.shape ?? .rectangle
        let radius = CGFloat(layer.cornerRadius ?? 0) * scale
        let lineWidth = CGFloat(layer.strokeWidth ?? 0) * scale
        return ZStack {
            if let fill = layer.fill {
                DesignShape(kind: kind, cornerRadius: radius).fill(Color(hex: fill))
            }
            if let stroke = layer.stroke, lineWidth > 0 {
                DesignShape(kind: kind, cornerRadius: max(0, radius - lineWidth / 2))
                    .stroke(Color(hex: stroke), lineWidth: lineWidth)
                    .padding(lineWidth / 2)
            }
        }
        .shadow(color: .black.opacity(layer.shadow == true ? 0.35 : 0), radius: 12 * scale, x: 0, y: 6 * scale)
    }

    // MARK: Photo

    @ViewBuilder
    private var photo: some View {
        let mask = DesignShape(kind: layer.shape ?? .rectangle, cornerRadius: CGFloat(layer.cornerRadius ?? 0) * scale)
        let lineWidth = CGFloat(layer.strokeWidth ?? 0) * scale
        if let image = LocalMediaStore.load(layer.imageId) {
            GeometryReader { proxy in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: proxy.size.width, height: proxy.size.height)
                    .clipped()
            }
            .clipShape(mask)
            .overlay {
                if let stroke = layer.stroke, lineWidth > 0 {
                    mask.stroke(Color(hex: stroke), lineWidth: lineWidth)
                }
            }
            .shadow(color: .black.opacity(layer.shadow == true ? 0.35 : 0), radius: 12 * scale, x: 0, y: 6 * scale)
        } else if mode != .export {
            mask
                .fill(Color(white: 0.5, opacity: mode == .thumbnail ? 0.18 : 0.22))
                .overlay {
                    mask.stroke(Color.white.opacity(0.7), style: StrokeStyle(lineWidth: max(1, 3 * scale), dash: [10 * scale, 8 * scale]))
                }
                .overlay {
                    VStack(spacing: 6 * scale) {
                        Image(systemName: layer.isQRCode ? "qrcode" : "photo.badge.plus")
                            .font(.system(size: 64 * scale, weight: .semibold))
                        if mode == .editor {
                            Text(layer.isQRCode ? "Add QR code" : "Add photo")
                                .font(.system(size: 30 * scale, weight: .semibold))
                                .minimumScaleFactor(0.3)
                        }
                    }
                    .foregroundStyle(.white.opacity(0.9))
                    .shadow(color: .black.opacity(0.25), radius: 4 * scale)
                    .padding(8 * scale)
                }
        }
    }

    // MARK: Sticker

    private var sticker: some View {
        Text(layer.emoji ?? "⭐️")
            .font(.system(size: CGFloat(min(layer.width, layer.height)) * scale * 0.82))
            .minimumScaleFactor(0.1)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .shadow(color: .black.opacity(layer.shadow == true ? 0.35 : 0), radius: 8 * scale, x: 0, y: 4 * scale)
    }
}

/// A design scaled to fit a width, with rounded corners and a hairline: for galleries and lists.
struct DesignThumbnail: View {
    let design: Design
    let width: CGFloat
    var cornerRadius: CGFloat = 10

    var body: some View {
        let scale = width / design.canvasSize.width
        DesignCanvasView(design: design, scale: scale, mode: .thumbnail)
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
            }
            .accessibilityElement()
            .accessibilityLabel(design.name)
    }
}

/// Lays out a design preview that fills the available width at the design's aspect ratio.
struct FittedDesignThumbnail: View {
    let design: Design
    var cornerRadius: CGFloat = 12

    var body: some View {
        Color.clear
            .aspectRatio(CGFloat(1 / design.format.aspect), contentMode: .fit)
            .overlay {
                GeometryReader { proxy in
                    DesignThumbnail(design: design, width: proxy.size.width, cornerRadius: cornerRadius)
                }
            }
    }
}
