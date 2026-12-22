import SwiftUI

enum LoadState: Equatable {
    case idle, loading, loaded
    case failed(String)
}

/// Round logo: remote image when available, otherwise the category symbol on the brand colour.
struct BusinessLogo: View {
    let name: String
    let category: BusinessCategory
    let accentHex: String
    var logoURL: URL?
    var size: CGFloat = 44

    init(business: Business, size: CGFloat = 44) {
        name = business.name
        category = business.category
        accentHex = business.accentColor
        logoURL = business.logoURL
        self.size = size
    }

    init(name: String, category: BusinessCategory, accentHex: String, size: CGFloat = 44) {
        self.name = name
        self.category = category
        self.accentHex = accentHex
        self.size = size
    }

    var body: some View {
        ZStack {
            Circle().fill(Color(hex: accentHex).gradient)
            if let logoURL {
                AsyncImage(url: logoURL) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    symbol
                }
                .clipShape(Circle())
            } else {
                symbol
            }
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(.background, lineWidth: size > 50 ? 3 : 2))
        .accessibilityHidden(true)
    }

    private var symbol: some View {
        Image(systemName: category.symbol)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(.white)
    }
}

/// Wide banner: remote image when available, otherwise a brand gradient with a watermark symbol.
struct BusinessBanner: View {
    let business: Business
    var height: CGFloat = 120

    var body: some View {
        let accent = Color(hex: business.accentColor)
        ZStack {
            LinearGradient(colors: [accent, accent.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: business.category.symbol)
                .font(.system(size: height * 0.9, weight: .bold))
                .foregroundStyle(.white.opacity(0.14))
                .rotationEffect(.degrees(-12))
                .offset(x: 90, y: 10)
            if let url = business.bannerURL {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.clear
                }
            }
        }
        .frame(height: height)
        .frame(maxWidth: .infinity)
        .clipped()
        .accessibilityHidden(true)
    }
}

struct StatusPill: View {
    let text: String
    let symbol: String
    var tint: Color = .accentColor

    var body: some View {
        Label(text, systemImage: symbol)
            .font(.caption.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .foregroundStyle(tint)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

struct FilterChip: View {
    let title: String
    var symbol: String?
    let isSelected: Bool
    var tint: Color = .accentColor
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let symbol { Image(systemName: symbol) }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? AnyShapeStyle(tint) : AnyShapeStyle(.fill.tertiary), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

/// Live countdown that re-renders once a second.
struct CountdownText: View {
    let deadline: Date
    var prefix: String = "Ends in"

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = deadline.timeIntervalSince(context.date)
            if remaining <= 0 {
                Text("Ended")
            } else {
                Text("\(prefix) \(Self.format(remaining))")
                    .monospacedDigit()
            }
        }
    }

    static func format(_ interval: TimeInterval) -> String {
        let total = Int(interval)
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        return hours > 0
            ? String(format: "%d:%02d:%02d", hours, minutes, seconds)
            : String(format: "%02d:%02d", minutes, seconds)
    }
}

struct SectionHeading: View {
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
    }
}

extension View {
    /// Shows an alert whenever `message` is non-nil and clears it on dismiss.
    func errorAlert(_ title: String, message: Binding<String?>) -> some View {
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

/// Full-width primary action button tinted with the storefront colour.
struct PrimaryButton: View {
    let title: String
    var isLoading = false
    var isEnabled = true
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Text(title).opacity(isLoading ? 0 : 1)
                if isLoading { ProgressView().tint(.white) }
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.roundedRectangle(radius: 14))
        .disabled(!isEnabled || isLoading)
    }
}
