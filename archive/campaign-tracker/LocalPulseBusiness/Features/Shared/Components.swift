import SwiftUI
import UIKit

// MARK: - Surfaces

struct CardModifier: ViewModifier {
    var padding: CGFloat = 18
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
            .overlay {
                if colorScheme == .dark {
                    RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous)
                        .strokeBorder(.white.opacity(0.06), lineWidth: 1)
                }
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0 : 0.05), radius: 14, y: 6)
    }
}

extension View {
    func card(padding: CGFloat = 18) -> some View { modifier(CardModifier(padding: padding)) }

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

/// The deep indigo gradient behind headline numbers, with a soft glow.
struct HeroBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: Theme.heroColors, startPoint: .topLeading, endPoint: .bottomTrailing)
            Circle()
                .fill(Color(rgb: 0x8B5CF6).opacity(0.45))
                .frame(width: 260, height: 260)
                .blur(radius: 70)
                .offset(x: 140, y: -110)
            Circle()
                .fill(Color(rgb: 0x38BDF8).opacity(0.22))
                .frame(width: 220, height: 220)
                .blur(radius: 70)
                .offset(x: -150, y: 120)
        }
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius + 4, style: .continuous))
    }
}

// MARK: - Headings

struct SectionHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.title3.weight(.bold))
            if let subtitle {
                Text(subtitle).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Numbers

/// One headline number with its name, e.g. "Units sold · 248".
struct MetricTile: View {
    let title: String
    let value: String
    var symbol: String
    var caption: String?
    var captionTone: Color = .secondary
    var valueTone: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Theme.brand)
                .frame(width: 30, height: 30)
                .background(Theme.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(value)
                    .font(.system(.title2, design: .rounded).weight(.bold))
                    .foregroundStyle(valueTone)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .contentTransition(.numericText())
                Text(title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            if let caption {
                Text(caption)
                    .font(.caption)
                    .foregroundStyle(captionTone)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .card(padding: 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title): \(value)\(caption.map { ". \($0)" } ?? "")")
    }
}

/// A single ratio against a limit, e.g. how much of the investment has been earned back.
/// The fill and track share one hue; past 100% the bar stays full.
struct MeterBar: View {
    let value: Double
    var tint: Color = Theme.brand
    var track: Color?
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(track ?? tint.opacity(0.16))
                Capsule()
                    .fill(tint)
                    .frame(width: max(value > 0 ? height : 0, proxy.size.width * min(max(value, 0), 1)))
            }
        }
        .frame(height: height)
        .animation(.spring(duration: 0.6), value: value)
        .accessibilityHidden(true)
    }
}

/// Profit or loss with an arrow, so the direction never relies on colour alone.
struct GainLabel: View {
    let value: Double
    let currency: String
    var onHero = false

    var body: some View {
        let isGain = value >= 0
        Label {
            Text(abs(value).money(currency))
        } icon: {
            Image(systemName: isGain ? "arrow.up.right" : "arrow.down.right")
        }
        .foregroundStyle(onHero ? (isGain ? Theme.heroGain : Theme.heroLoss) : (isGain ? Theme.gain : Theme.loss))
        .accessibilityLabel("\(isGain ? "Profit" : "Loss") \(abs(value).money(currency))")
    }
}

// MARK: - Campaign bits

struct ChannelIcon: View {
    let channel: CampaignChannel
    var size: CGFloat = 44
    var onHero = false

    var body: some View {
        Image(systemName: channel.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(onHero ? Color.white : Theme.brand)
            .frame(width: size, height: size)
            .background(onHero ? AnyShapeStyle(.white.opacity(0.14)) : AnyShapeStyle(Theme.brand.opacity(0.12)),
                        in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

struct StatusPill: View {
    let status: CampaignStatus
    var onHero = false

    private var tint: Color {
        switch status {
        case .live: onHero ? Theme.heroGain : Theme.gain
        case .scheduled: onHero ? .white : Theme.brand
        case .ended: onHero ? .white.opacity(0.75) : .secondary
        }
    }

    var body: some View {
        HStack(spacing: 5) {
            if status == .live {
                Circle().fill(tint).frame(width: 6, height: 6)
            } else {
                Image(systemName: status == .scheduled ? "calendar" : "checkmark")
                    .font(.system(size: 9, weight: .bold))
            }
            Text(status.title)
        }
        .font(.caption.weight(.semibold))
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(onHero ? AnyShapeStyle(.white.opacity(0.12)) : AnyShapeStyle(tint.opacity(0.12)), in: Capsule())
        .accessibilityLabel("Status: \(status.title)")
    }
}

struct BusinessAvatar: View {
    let name: String
    var size: CGFloat = 40

    var body: some View {
        Text(name.initials)
            .font(.system(size: size * 0.38, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: Theme.heroColors, startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
            .accessibilityHidden(true)
    }
}

// MARK: - Buttons

/// Full-width primary action.
struct PrimaryButton: View {
    let title: String
    var symbol: String?
    var isLoading = false
    var isEnabled = true
    var tint: Color = Theme.brandFill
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
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(tint.opacity(isEnabled ? 1 : 0.4), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!isEnabled || isLoading)
        .accessibilityLabel(title)
    }
}

/// Shrinks slightly while pressed.
struct PressableButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

/// The floating "Record sale" button.
struct RecordSaleButton: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label("Record sale", systemImage: "plus")
                .font(.headline)
                .foregroundStyle(.white)
                .padding(.horizontal, 22)
                .padding(.vertical, 15)
                .background(
                    LinearGradient(colors: [Color(rgb: 0x4F46E5), Color(rgb: 0x7C3AED)], startPoint: .leading, endPoint: .trailing),
                    in: Capsule()
                )
                .shadow(color: Color(rgb: 0x4F46E5).opacity(0.35), radius: 16, y: 8)
        }
        .buttonStyle(PressableButtonStyle())
        .padding(.trailing, 20)
        .padding(.bottom, 14)
    }
}

struct FilterChip: View {
    let title: String
    var symbol: String?
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? AnyShapeStyle(Theme.brandFill) : AnyShapeStyle(Theme.surface), in: Capsule())
            .overlay { Capsule().strokeBorder(isSelected ? .clear : Theme.hairline, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Toast

struct ToastView: View {
    let toast: Toast

    var body: some View {
        Label(toast.title, systemImage: toast.symbol)
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(Color(rgb: 0x1C1A4A).opacity(0.94), in: Capsule())
            .shadow(color: .black.opacity(0.2), radius: 12, y: 6)
            .accessibilityAddTraits(.isStaticText)
    }
}

// MARK: - Inputs

/// A large money input: "₹ 12,000".
struct AmountField: View {
    let placeholder: String
    @Binding var value: Double?
    let currency: String
    var font: Font = .system(size: 34, weight: .bold, design: .rounded)
    /// For UI tests.
    var identifier = ""
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(Locale.current.currencySymbol(for: currency))
                .font(font)
                .foregroundStyle(value == nil ? .tertiary : .secondary)
            TextField(placeholder, text: $text)
                .font(font)
                .keyboardType(.decimalPad)
                .monospacedDigit()
                .focused($focused)
                .accessibilityIdentifier(identifier)
        }
        .onAppear { text = DecimalField.format(value) }
        .onChange(of: text) { _, newValue in
            let normalized = newValue.replacingOccurrences(of: ",", with: ".").filter { $0.isNumber || $0 == "." }
            value = normalized.isEmpty ? nil : Double(normalized).map { max(0, $0) }
        }
        .onChange(of: value) { _, newValue in
            if !focused { text = DecimalField.format(newValue) }
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}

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

/// − 3 + with big touch targets.
struct QuantityStepper: View {
    @Binding var quantity: Int
    var range: ClosedRange<Int> = 1...100_000

    var body: some View {
        HStack(spacing: 0) {
            stepButton("minus", enabled: quantity > range.lowerBound) { quantity -= 1 }
                .accessibilityLabel("Fewer")
            Text("\(quantity)")
                .font(.system(size: 30, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(quantity)))
                .frame(minWidth: 64)
                .accessibilityLabel("Quantity \(quantity)")
            stepButton("plus", enabled: quantity < range.upperBound) { quantity += 1 }
                .accessibilityLabel("More")
        }
        .animation(.snappy, value: quantity)
        .sensoryFeedback(.selection, trigger: quantity)
    }

    private func stepButton(_ symbol: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.title3.weight(.bold))
                .foregroundStyle(enabled ? Theme.brand : Color.secondary.opacity(0.5))
                .frame(width: 52, height: 52)
                .background(Theme.brand.opacity(enabled ? 0.12 : 0.05), in: Circle())
        }
        .buttonStyle(PressableButtonStyle())
        .disabled(!enabled)
    }
}

// MARK: - Rows

/// One recorded sale: "2 × Cold coffee · ₹440".
struct SaleRow: View {
    let sale: Sale
    let currency: String
    var campaignName: String?
    /// Off where the rows are already grouped under a day heading.
    var showsDate = true

    var body: some View {
        HStack(spacing: 12) {
            Text("\(sale.quantity)×")
                .font(.system(.subheadline, design: .rounded).weight(.bold))
                .monospacedDigit()
                .foregroundStyle(Theme.brand)
                .frame(width: 44, height: 44)
                .background(Theme.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(sale.productName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            Text(sale.total.money(currency))
                .font(.system(.subheadline, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(sale.quantity) \(sale.productName) at \(sale.unitPrice.money(currency)) each, \(sale.total.money(currency)), \(sale.date.dayTitle)")
    }

    private var detail: String {
        var parts = ["\(sale.unitPrice.money(currency)) each"]
        if let campaignName { parts.append(campaignName) }
        if showsDate { parts.append(sale.date.dayTitle) }
        return parts.joined(separator: " · ")
    }
}

struct DemoBanner: View {
    var body: some View {
        Label("Sample data. Nothing here is saved.", systemImage: "testtube.2")
            .font(.footnote.weight(.medium))
            .foregroundStyle(ChartPalette.warning)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(ChartPalette.warning.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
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
