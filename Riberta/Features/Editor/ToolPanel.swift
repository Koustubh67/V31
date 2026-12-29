import SwiftUI
import UIKit

/// The panel above the toolbar for the chosen tool.
struct ToolPanel: View {
    let tool: EditorModel.Tool
    let model: EditorModel
    let session: MerchantSession
    let pickPhoto: (EditorView.PhotoTarget) -> Void
    let removeBackground: () -> Void

    var body: some View {
        Group {
            switch tool {
            case .elements: ElementsPanel(model: model, brandColor: session.profile.brandColor)
            case .background: BackgroundPanel(model: model, brandColor: session.profile.brandColor, pickPhoto: pickPhoto)
            case .brand: BrandPanel(model: model, session: session)
            case .layers: LayersPanel(model: model)
            case .font: FontPanel(model: model)
            case .color: colorPanel
            case .size: SizePanel(model: model)
            case .style: TextStylePanel(model: model, brandColor: session.profile.brandColor)
            case .opacity: OpacityPanel(model: model)
            case .arrange: ArrangePanel(model: model)
            case .border: BorderPanel(model: model, brandColor: session.profile.brandColor)
            case .shape: ShapePickerPanel(model: model)
            case .corner: CornerPanel(model: model)
            }
        }
        .padding(.vertical, 12)
    }

    private var colorPanel: some View {
        let layer = model.selected
        let isText = layer?.kind == .text
        let current = isText ? layer?.color : layer?.fill
        return ColorRow(selected: current, brandColor: session.profile.brandColor, designColors: designColors) { hex in
            model.updateSelected { layer in
                if layer.kind == .text { layer.color = hex } else { layer.fill = hex }
            }
        }
    }

    /// Colours already used in this design, so matching is one tap.
    private var designColors: [String] {
        var seen: [String] = []
        let design = model.design
        for hex in [design.background.color, design.background.color2].compactMap({ $0 })
            + design.layers.flatMap({ [$0.color, $0.fill, $0.highlight].compactMap { $0 } }) {
            let key = String(hex.prefix(7)).uppercased()
            if !seen.contains(key) { seen.append(key) }
        }
        return Array(seen.prefix(8))
    }
}

// MARK: - Colours

enum Palette {
    static let swatches = [
        "#FFFFFF", "#111827", "#6B7280", "#DC2626", "#EA580C", "#F59E0B", "#FACC15", "#16A34A", "#0D9488",
        "#0284C7", "#2563EB", "#4F46E5", "#7C3AED", "#DB2777", "#E11D48", "#92400E", "#FDE68A", "#FBCFE8",
        "#BBF7D0", "#BFDBFE", "#FFF7ED", "#0A0A0A",
    ]

    static let gradients: [(String, String)] = [
        ("#4F46E5", "#EC4899"), ("#F59E0B", "#DC2626"), ("#0EA5E9", "#22C55E"), ("#1E1B4B", "#7C3AED"),
        ("#7F1D1D", "#F59E0B"), ("#064E3B", "#0F766E"), ("#FDF2F8", "#EDE9FE"), ("#FEF3C7", "#FDBA74"),
        ("#0F172A", "#334155"), ("#BE185D", "#F97316"),
    ]
}

/// Swatches (brand colour first, then this design's colours, then a palette) and a custom picker.
struct ColorRow: View {
    let selected: String?
    let brandColor: String
    var designColors: [String] = []
    var allowsNone = false
    let pick: (String?) -> Void

    private var colors: [String] {
        var list = [brandColor]
        for hex in designColors + Palette.swatches where !list.contains(where: { $0.caseInsensitiveCompare(hex) == .orderedSame }) {
            list.append(hex)
        }
        return list
    }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ColorPicker("Custom colour", selection: Binding(
                    get: { Color(hex: selected, fallback: .white) },
                    set: { pick(UIColor($0).hexString) }
                ), supportsOpacity: false)
                .labelsHidden()
                .frame(width: 36, height: 36)
                if allowsNone {
                    Button { pick(nil) } label: {
                        Circle()
                            .strokeBorder(Color.secondary.opacity(0.5), lineWidth: 1.5)
                            .overlay { Image(systemName: "slash.circle").foregroundStyle(Theme.muted) }
                            .frame(width: 34, height: 34)
                    }
                    .accessibilityLabel("None")
                }
                ForEach(colors, id: \.self) { hex in
                    Button { pick(hex) } label: {
                        Circle()
                            .fill(Color(hex: hex))
                            .frame(width: 34, height: 34)
                            .overlay { Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 1) }
                            .overlay {
                                if let selected, selected.prefix(7).caseInsensitiveCompare(hex.prefix(7)) == .orderedSame {
                                    Circle().strokeBorder(Theme.brand, lineWidth: 3).padding(-4)
                                }
                            }
                            .overlay(alignment: .bottomTrailing) {
                                if hex == brandColor {
                                    Image(systemName: "storefront.fill")
                                        .font(.system(size: 8, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(3)
                                        .background(Theme.brandFill, in: Circle())
                                        .offset(x: 3, y: 3)
                                }
                            }
                    }
                    .accessibilityLabel(hex == brandColor ? "Brand colour" : "Colour \(hex)")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }
}

// MARK: - Sliders

/// A labelled slider that makes one undo step per drag.
struct EditSlider: View {
    let title: String
    let model: EditorModel
    let range: ClosedRange<Double>
    let value: Double
    var format: (Double) -> String = { String(Int($0.rounded())) }
    let set: (Double) -> Void

    var body: some View {
        HStack(spacing: 12) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .frame(width: 96, alignment: .leading)
            Slider(value: Binding(get: { min(max(value, range.lowerBound), range.upperBound) }, set: { newValue in
                model.beginChange()
                set(newValue)
            }), in: range) { editing in
                if editing { model.beginChange() } else { model.endChange() }
            }
            .accessibilityLabel(title)
            Text(format(value))
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(Theme.muted)
                .frame(width: 44, alignment: .trailing)
        }
        .padding(.horizontal, 16)
    }
}

struct SizePanel: View {
    let model: EditorModel

    var body: some View {
        if let layer = model.selected {
            if layer.kind == .text {
                EditSlider(title: "Text size", model: model, range: 8...400, value: layer.fontSize ?? 60) { size in
                    model.live(layer.id) { $0.fontSize = size }
                }
            } else {
                let side = max(layer.width, layer.height)
                EditSlider(title: "Size", model: model, range: 30...1600, value: side) { newSide in
                    let factor = newSide / max(side, 1)
                    model.live(layer.id) { item in
                        item.width = max(12, item.width * factor)
                        item.height = max(12, item.height * factor)
                    }
                }
            }
        }
    }
}

struct OpacityPanel: View {
    let model: EditorModel

    var body: some View {
        if let layer = model.selected {
            EditSlider(title: "Opacity", model: model, range: 0.05...1, value: layer.opacity,
                       format: { "\(Int(($0 * 100).rounded()))%" }) { value in
                model.live(layer.id) { $0.opacity = value }
            }
        }
    }
}

struct CornerPanel: View {
    let model: EditorModel

    var body: some View {
        if let layer = model.selected {
            EditSlider(title: "Corners", model: model, range: 0...max(1, min(layer.width, layer.height) / 2),
                       value: layer.cornerRadius ?? 0) { value in
                model.live(layer.id) { $0.cornerRadius = value < 0.5 ? nil : value }
            }
        }
    }
}

// MARK: - Text

struct FontPanel: View {
    let model: EditorModel

    var body: some View {
        if let layer = model.selected {
            let text = layer.text ?? ""
            let sample = Self.sample(text)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(FontCatalog.choices(for: text)) { font in
                        Button {
                            model.updateSelected { $0.font = font.id }
                        } label: {
                            VStack(spacing: 4) {
                                Text(sample)
                                    .font(FontCatalog.swiftUIFont(font.id, size: 22))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.5)
                                    .frame(height: 30)
                                Text(font.name)
                                    .font(.caption2)
                                    .foregroundStyle(Theme.muted)
                                    .lineLimit(1)
                            }
                            .foregroundStyle(.primary)
                            .frame(width: 104, height: 62)
                            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                if layer.font == font.id {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.brand, lineWidth: 2.5)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(font.name)
                        .accessibilityAddTraits(layer.font == font.id ? .isSelected : [])
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }

    /// A few characters of the text itself, so each font is previewed in the right script.
    static func sample(_ text: String) -> String {
        let words = text.replacingOccurrences(of: "\n", with: " ").trimmed
        guard !words.isEmpty else { return "Aa" }
        return Script.detect(words) == .latin ? "Aa" : String(words.prefix(6))
    }
}

struct TextStylePanel: View {
    let model: EditorModel
    let brandColor: String

    var body: some View {
        if let layer = model.selected {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    Picker("Align", selection: Binding(get: { layer.align ?? .center }, set: { value in
                        model.updateSelected { $0.align = value }
                    })) {
                        Image(systemName: "text.alignleft").tag(TextAlign.leading)
                        Image(systemName: "text.aligncenter").tag(TextAlign.center)
                        Image(systemName: "text.alignright").tag(TextAlign.trailing)
                    }
                    .pickerStyle(.segmented)
                    .frame(width: 160)
                    Toggle(isOn: Binding(get: { layer.shadow == true }, set: { on in
                        model.updateSelected { $0.shadow = on ? true : nil }
                    })) {
                        Text("Shadow").font(.subheadline.weight(.medium))
                    }
                    .tint(Theme.brand)
                }
                .padding(.horizontal, 16)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Highlight box").font(.caption.weight(.semibold)).foregroundStyle(Theme.muted).padding(.horizontal, 16)
                    ColorRow(selected: layer.highlight, brandColor: brandColor, allowsNone: true) { hex in
                        model.updateSelected { item in
                            item.highlight = hex
                            if hex != nil, item.cornerRadius == nil { item.cornerRadius = (item.fontSize ?? 60) * 0.3 }
                        }
                    }
                }
                EditSlider(title: "Letters", model: model, range: -10...60, value: layer.letterSpacing ?? 0) { value in
                    model.live(layer.id) { $0.letterSpacing = abs(value) < 0.5 ? nil : value }
                }
                EditSlider(title: "Lines", model: model, range: -30...80, value: layer.lineSpacing ?? 0) { value in
                    model.live(layer.id) { $0.lineSpacing = abs(value) < 0.5 ? nil : value }
                }
            }
        }
    }
}

// MARK: - Shapes

struct BorderPanel: View {
    let model: EditorModel
    let brandColor: String

    var body: some View {
        if let layer = model.selected {
            VStack(alignment: .leading, spacing: 10) {
                ColorRow(selected: layer.stroke, brandColor: brandColor, allowsNone: true) { hex in
                    model.updateSelected { item in
                        item.stroke = hex
                        if hex != nil, (item.strokeWidth ?? 0) == 0 { item.strokeWidth = 8 }
                    }
                }
                EditSlider(title: "Thickness", model: model, range: 0...60, value: layer.strokeWidth ?? 0) { value in
                    model.live(layer.id) { $0.strokeWidth = value < 0.5 ? nil : value }
                }
            }
        }
    }
}

struct ShapePickerPanel: View {
    let model: EditorModel

    var body: some View {
        if let layer = model.selected {
            let kinds = layer.kind == .image ? ShapeKind.photoMasks : ShapeKind.allCases
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(kinds) { kind in
                        Button {
                            model.updateSelected { $0.shape = kind }
                        } label: {
                            VStack(spacing: 4) {
                                DesignShape(kind: kind, cornerRadius: 4)
                                    .fill(Theme.brand.opacity(0.85))
                                    .frame(width: kind == .ribbon || kind == .line ? 44 : 32, height: kind == .line ? 6 : (kind == .ribbon ? 18 : 32))
                                    .frame(height: 34)
                                Text(kind.title).font(.caption2).foregroundStyle(Theme.muted).lineLimit(1)
                            }
                            .frame(width: 74, height: 64)
                            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            .overlay {
                                if (layer.shape ?? .rectangle) == kind {
                                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.brand, lineWidth: 2.5)
                                }
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(kind.title)
                    }
                }
                .padding(.horizontal, 16)
            }
        }
    }
}

// MARK: - Arrange

struct ArrangePanel: View {
    let model: EditorModel

    var body: some View {
        let columns = [GridItem(.adaptive(minimum: 96), spacing: 8)]
        LazyVGrid(columns: columns, spacing: 8) {
            item("Forward", "square.2.layers.3d.top.filled") { model.moveSelected(.forward) }
            item("Backward", "square.2.layers.3d.bottom.filled") { model.moveSelected(.backward) }
            item("To front", "square.3.layers.3d.top.filled") { model.moveSelected(.front) }
            item("To back", "square.3.layers.3d.bottom.filled") { model.moveSelected(.back) }
            item("Centre ↔", "align.horizontal.center") { model.centerSelected(horizontally: true) }
            item("Centre ↕", "align.vertical.center") { model.centerSelected(horizontally: false) }
            item(model.selected?.isLocked == true ? "Unlock" : "Lock", "lock") { model.toggleLock() }
        }
        .padding(.horizontal, 16)
    }

    private func item(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.caption.weight(.medium))
                .lineLimit(1)
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(Theme.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Adding

struct ElementsPanel: View {
    let model: EditorModel
    let brandColor: String
    @State private var section = 0

    static let stickers: [(String, [String])] = [
        ("Festive", ["🪔", "✨", "🎆", "🎇", "🪷", "🌺", "🌼", "🌸", "🏮", "🎉", "🎊", "🎈", "🎁", "🧧", "🪁", "🌙", "🕌", "🎄",
                     "⭐️", "🌟", "💫", "🔱", "🕉️", "🦚", "🥁", "🎀", "🪯", "🌾", "☀️"]),
        ("Shop", ["🛍️", "🏷️", "💰", "💸", "🪙", "💳", "🛒", "📦", "🚚", "🛵", "⚡️", "🔥", "💯", "🆕", "🆓", "✅", "📣", "📢",
                  "👑", "💎", "💍", "👗", "👟", "👜", "⌚️", "📱", "💄", "🧴"]),
        ("Food", ["☕️", "🍵", "🍰", "🧁", "🍩", "🍕", "🍔", "🍟", "🌮", "🍛", "🍲", "🍜", "🥗", "🍱", "🍦", "🥤", "🧃", "🍹",
                  "🍎", "🥭", "🍌", "🍇", "🥥", "🍫", "🍬", "🍪", "🥐", "🍞"]),
        ("Love", ["😍", "🥳", "😋", "🤩", "👍", "👏", "🙏", "💖", "❤️", "💝", "🌹", "💐", "🤝", "😊"]),
        ("Symbols", ["➡️", "⬅️", "⬆️", "⬇️", "↗️", "📍", "📞", "☎️", "⏰", "📅", "✔️", "❗️", "🔔", "🌐", "📷", "✉️", "💬"]),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Elements", selection: $section) {
                Text("Shapes").tag(0)
                ForEach(Array(Self.stickers.enumerated()), id: \.offset) { index, group in
                    Text(group.0).tag(index + 1)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 16)
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHGrid(rows: [GridItem(.fixed(52)), GridItem(.fixed(52))], spacing: 8) {
                    if section == 0 {
                        ForEach(ShapeKind.allCases) { kind in
                            Button { model.addShape(kind, fill: brandColor) } label: {
                                DesignShape(kind: kind, cornerRadius: 4)
                                    .fill(Color(hex: brandColor))
                                    .frame(width: kind == .ribbon || kind == .line ? 40 : 30, height: kind == .line ? 5 : (kind == .ribbon ? 16 : 30))
                                    .frame(width: 52, height: 52)
                                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel(kind.title)
                        }
                    } else {
                        ForEach(Self.stickers[section - 1].1, id: \.self) { emoji in
                            Button { model.addSticker(emoji) } label: {
                                Text(emoji)
                                    .font(.system(size: 30))
                                    .frame(width: 52, height: 52)
                                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, 16)
            }
            .frame(height: 112)
        }
    }
}

struct BackgroundPanel: View {
    let model: EditorModel
    let brandColor: String
    let pickPhoto: (EditorView.PhotoTarget) -> Void

    var body: some View {
        let background = model.design.background
        VStack(alignment: .leading, spacing: 12) {
            ColorRow(selected: background.kind == .solid ? background.color : nil, brandColor: brandColor) { hex in
                guard let hex else { return }
                model.apply { design in
                    design.background.kind = .solid
                    design.background.color = hex
                }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    Button { pickPhoto(.background) } label: {
                        Label("Photo", systemImage: "photo")
                            .font(.caption.weight(.semibold))
                            .frame(width: 84, height: 44)
                            .background(Theme.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    ForEach(Array(Palette.gradients.enumerated()), id: \.offset) { _, pair in
                        Button {
                            model.apply { $0.background = .gradient(pair.0, pair.1, angle: 160) }
                        } label: {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: pair.0), Color(hex: pair.1)], startPoint: .top, endPoint: .bottom))
                                .frame(width: 44, height: 44)
                                .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(Color.primary.opacity(0.12)) }
                        }
                        .accessibilityLabel("Gradient")
                    }
                }
                .padding(.horizontal, 16)
            }
            if background.kind == .gradient {
                EditSlider(title: "Direction", model: model, range: 0...360, value: background.angle ?? 160,
                           format: { "\(Int($0))°" }) { value in
                    model.liveBackground { $0.angle = value }
                }
            }
            if background.kind == .image {
                EditSlider(title: "Darken", model: model, range: 0...0.8, value: background.dim ?? 0,
                           format: { "\(Int(($0 * 100).rounded()))%" }) { value in
                    model.liveBackground { $0.dim = value }
                }
            }
        }
    }
}

struct BrandPanel: View {
    let model: EditorModel
    let session: MerchantSession

    var body: some View {
        let profile = session.profile
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip("Business name", "textformat") {
                    model.addPresetText(profile.name, style: .display, size: 90)
                }
                if let phone = profile.phone {
                    chip("Phone", "phone") { model.addPresetText("📞 \(phone)", style: .bold, size: 54) }
                }
                if let address = profile.address {
                    chip("Address", "mappin") { model.addPresetText("📍 \(address)", style: .body, size: 44) }
                }
                if let handle = profile.handle {
                    chip("Handle", "at") { model.addPresetText(handle, style: .bold, size: 44) }
                }
                if session.hasLogo {
                    chip("Logo", "seal") {
                        model.addPhoto(id: LocalMediaStore.logoId, aspect: 1, mask: .ellipse)
                    }
                }
                chip("Brand colour", "paintpalette") {
                    if model.selected == nil {
                        model.apply { $0.background = .solid(profile.brandColor) }
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .overlay(alignment: .bottom) {
            if profile.phone == nil || !session.hasLogo {
                Text("Add your phone, address and logo in the Brand tab.")
                    .font(.caption2)
                    .foregroundStyle(Theme.muted)
                    .offset(y: 22)
            }
        }
        .padding(.bottom, profile.phone == nil || !session.hasLogo ? 18 : 0)
    }

    private func chip(_ title: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(height: 44)
                .background(Theme.raised, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

struct LayersPanel: View {
    let model: EditorModel

    var body: some View {
        ScrollView {
            VStack(spacing: 4) {
                ForEach(model.design.layers.reversed()) { layer in
                    HStack(spacing: 10) {
                        Image(systemName: symbol(layer))
                            .frame(width: 24)
                            .foregroundStyle(Theme.muted)
                        Text(layer.summary)
                            .font(.subheadline)
                            .lineLimit(1)
                        Spacer()
                        Button {
                            model.update(layer.id) { $0.locked = $0.isLocked ? nil : true }
                        } label: {
                            Image(systemName: layer.isLocked ? "lock.fill" : "lock.open")
                                .foregroundStyle(layer.isLocked ? Theme.brand : .secondary)
                                .frame(width: 36, height: 32)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(layer.isLocked ? "Unlock" : "Lock")
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Theme.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(Rectangle())
                    .onTapGesture {
                        model.selectedId = layer.id
                    }
                }
            }
            .padding(.horizontal, 16)
        }
        .frame(maxHeight: 200)
    }

    private func symbol(_ layer: DesignLayer) -> String {
        switch layer.kind {
        case .text: "textformat"
        case .shape: "square.on.circle"
        case .image: layer.isQRCode ? "qrcode" : "photo"
        case .sticker: "face.smiling"
        }
    }
}
