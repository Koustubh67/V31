import SwiftUI
import UIKit

enum LoadState: Equatable {
    case idle, loading, loaded
    case failed(String)
}

// MARK: - Brand

/// The business's logo, or its initials on the brand colour.
struct BusinessAvatar: View {
    let profile: BusinessProfile
    var logo: UIImage?
    var size: CGFloat = 40

    var body: some View {
        ZStack {
            if let logo {
                Image(uiImage: logo).resizable().scaledToFill()
            } else {
                Circle().fill(Color(hex: profile.accentColor).gradient)
                Text(profile.name.initials)
                    .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityHidden(true)
    }
}

struct DemoBanner: View {
    var body: some View {
        Label {
            Text("Sample data. Nothing you do here is saved to the cloud.")
        } icon: {
            Image(systemName: "testtube.2")
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(.orange)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
    }
}

// MARK: - Pills, chips, buttons

extension Optional where Wrapped == Color {
    /// The given colour, or the inherited `.tint` (the business's brand colour). Unlike
    /// `Color.accentColor`, the tint is also inherited inside sheets.
    func shapeStyle(opacity: Double = 1) -> AnyShapeStyle {
        if let color = self { return AnyShapeStyle(color.opacity(opacity)) }
        return AnyShapeStyle(TintShapeStyle().opacity(opacity))
    }
}

extension View {
    @ViewBuilder
    func optionalTint(_ color: Color?) -> some View {
        if let color { tint(color) } else { self }
    }
}

extension CampaignStatus {
    var tint: Color {
        switch self {
        case .live: .green
        case .scheduled: .blue
        case .ended: .secondary
        }
    }

    var symbol: String {
        switch self {
        case .live: "dot.radiowaves.left.and.right"
        case .scheduled: "calendar"
        case .ended: "checkmark.circle"
        }
    }
}

struct FilterChip: View {
    let title: String
    var symbol: String?
    let isSelected: Bool
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .lineLimit(1)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? tint.shapeStyle() : AnyShapeStyle(.fill.tertiary), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Full-width primary action button.
struct PrimaryButton: View {
    let title: String
    var symbol: String?
    var isLoading = false
    var isEnabled = true
    var tint: Color?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Label {
                    Text(title)
                } icon: {
                    if let symbol { Image(systemName: symbol) }
                }
                .opacity(isLoading ? 0 : 1)
                if isLoading { ProgressView().tint(.white) }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .optionalTint(tint)
        .disabled(!isEnabled || isLoading)
    }
}

// MARK: - Cards and numbers

struct CardModifier: ViewModifier {
    var padding: CGFloat = 16

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View { modifier(CardModifier(padding: padding)) }

    /// Shows an alert whenever `message` is non-nil and clears it on dismiss.
    func errorAlert(_ title: String = "Something went wrong", message: Binding<String?>) -> some View {
        alert(
            title,
            isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }
}

/// "▲ 12%" / "▼ 8%" with colour *and* an arrow, so the direction never relies on colour alone.
struct ChangeBadge: View {
    let change: Double?
    /// For costs, going up is bad.
    var increaseIsGood = true
    var caption: String?

    var body: some View {
        if let change {
            let isFlat = abs(change) < 0.005
            let isUp = change >= 0
            let good = isUp == increaseIsGood
            HStack(spacing: 3) {
                Image(systemName: isFlat ? "arrow.right" : (isUp ? "arrow.up.right" : "arrow.down.right"))
                    .font(.caption2.weight(.bold))
                Text(isFlat ? "No change" : abs(change).percentText)
                if let caption {
                    // Explicit Color.secondary: the hierarchical style would inherit the red/green.
                    Text(caption).foregroundStyle(Color.secondary).fontWeight(.regular)
                }
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(isFlat ? Color.secondary : (good ? ChartPalette.up : ChartPalette.down))
            .accessibilityElement(children: .combine)
            .accessibilityLabel("\(isFlat ? "No change" : "\(isUp ? "Up" : "Down") \(abs(change).percentText)")\(caption.map { " \($0)" } ?? "")")
        } else if let caption {
            Text(caption).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    var symbol: String?
    var change: Double?
    var increaseIsGood = true
    var footnote: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol).foregroundStyle(.secondary) }
                Text(title)
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if change != nil {
                ChangeBadge(change: change, increaseIsGood: increaseIsGood)
            } else if let footnote {
                Text(footnote).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            } else {
                Text(" ").font(.caption)
            }
        }
        .frame(maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 14)
        .accessibilityElement(children: .combine)
    }
}

struct TipRow: View {
    let tip: InsightTip

    var tint: Color? {
        switch tip.tone {
        case .attention: ChartPalette.warning
        case .positive: ChartPalette.up
        case .idea: nil
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: tip.symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(tint.shapeStyle())
                .frame(width: 32, height: 32)
                .background(tint.shapeStyle(opacity: 0.14), in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 3) {
                Text(tip.title).font(.subheadline.weight(.semibold))
                Text(tip.message).font(.subheadline).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Inputs

/// A decimal text field bound to an optional number (empty = nil).
struct DecimalField: View {
    let title: String
    @Binding var value: Double?
    var prompt: String?
    @State private var text = ""
    @FocusState private var focused: Bool

    init(_ title: String, value: Binding<Double?>, prompt: String? = nil) {
        self.title = title
        _value = value
        self.prompt = prompt
    }

    var body: some View {
        TextField(title, text: $text, prompt: prompt.map { Text($0) })
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
            .focused($focused)
            .onAppear { text = Self.format(value) }
            .onChange(of: text) { _, newValue in
                let normalized = newValue.replacingOccurrences(of: ",", with: ".")
                value = normalized.isEmpty ? nil : Double(normalized).map { max(0, $0) }
            }
            .onChange(of: value) { _, newValue in
                if !focused { text = Self.format(newValue) }
            }
    }

    static func format(_ value: Double?) -> String {
        guard let value else { return "" }
        return value.rounded() == value ? String(Int(value)) : String(value)
    }
}

extension Binding where Value == Double {
    /// Treats 0 as "empty" for `DecimalField`.
    var optional: Binding<Double?> {
        Binding<Double?>(get: { wrappedValue == 0 ? nil : wrappedValue }, set: { wrappedValue = $0 ?? 0 })
    }
}

// MARK: - System sheets

/// The iOS share sheet, for exported files.
struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

struct ShareItem: Identifiable {
    let id = UUID()
    let items: [Any]
}

// MARK: - Clipboard

enum Clipboard {
    /// Copies text that stays on this device (no Universal Clipboard) and expires.
    static func copySensitive(_ text: String, expiresAfter seconds: TimeInterval = 120) {
        UIPasteboard.general.setItems(
            [[UIPasteboard.typeAutomatic: text]],
            options: [.localOnly: true, .expirationDate: Date().addingTimeInterval(seconds)]
        )
    }

    static func copy(_ text: String) {
        UIPasteboard.general.string = text
    }
}

// MARK: - Dates

extension Date {
    var dayTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return "Today" }
        if calendar.isDateInYesterday(self) { return "Yesterday" }
        return formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }
}
