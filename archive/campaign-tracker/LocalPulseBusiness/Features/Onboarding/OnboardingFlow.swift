import SwiftUI

/// First launch: one screen. Type the business name and tap Start. There's no sign-up: the app
/// signs in anonymously behind the scenes and remembers the session.
struct OnboardingFlow: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var isCreating = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private static let nameLimit = 120
    private var trimmedName: String { String(name.trimmed.prefix(Self.nameLimit)) }
    private var canStart: Bool { !trimmedName.isEmpty && !isCreating }

    private let points: [(String, String)] = [
        ("banknote.fill", "Enter what you invested in a campaign"),
        ("cart.fill.badge.plus", "Record each real sale in seconds"),
        ("chart.line.uptrend.xyaxis", "See revenue, average price and ROI, worked out for you"),
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 26) {
                    nameField
                    Label("No sign-up, no password. You stay signed in on this iPhone.", systemImage: "lock.shield.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
                .padding(.top, 28)
                .padding(.bottom, 24)
            }
        }
        .ignoresSafeArea(edges: .top)
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        .safeAreaInset(edge: .bottom) { bottomBar }
        .errorAlert("Couldn't create your business", message: $errorMessage)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 22) {
            Image(systemName: "chart.line.uptrend.xyaxis")
                .font(.system(size: 26, weight: .bold))
                .frame(width: 58, height: 58)
                .background(.white.opacity(0.16), in: RoundedRectangle(cornerRadius: 17, style: .continuous))
            VStack(alignment: .leading, spacing: 10) {
                Text("LocalPulse")
                    .font(.footnote.weight(.bold))
                    .textCase(.uppercase)
                    .kerning(1.2)
                    .foregroundStyle(.white.opacity(0.7))
                Text("Know what every campaign really earns.")
                    .font(.system(size: 34, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(alignment: .leading, spacing: 12) {
                ForEach(points, id: \.1) { point in
                    HStack(spacing: 12) {
                        Image(systemName: point.0)
                            .font(.footnote.weight(.semibold))
                            .frame(width: 30, height: 30)
                            .background(.white.opacity(0.14), in: Circle())
                        Text(point.1).font(.subheadline.weight(.medium))
                    }
                }
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, 86)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            ZStack {
                LinearGradient(colors: Theme.heroColors, startPoint: .topLeading, endPoint: .bottomTrailing)
                Circle().fill(Color(rgb: 0x8B5CF6).opacity(0.5)).frame(width: 300).blur(radius: 80).offset(x: 160, y: -60)
                Circle().fill(Color(rgb: 0x38BDF8).opacity(0.25)).frame(width: 240).blur(radius: 80).offset(x: -160, y: 140)
            }
            .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous))
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your business name")
                .font(.headline)
            TextField("e.g. Sharma Tea Stall", text: $name)
                .font(.title3.weight(.medium))
                .textContentType(.organizationName)
                .textInputAutocapitalization(.words)
                .submitLabel(.go)
                .focused($nameFocused)
                .onSubmit { if canStart { Task { await create() } } }
                .padding(.horizontal, 16)
                .padding(.vertical, 15)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(nameFocused ? Theme.brand : Theme.hairline, lineWidth: nameFocused ? 2 : 1)
                }
                .animation(.snappy, value: nameFocused)
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            PrimaryButton(title: "Start", symbol: "arrow.right", isLoading: isCreating, isEnabled: canStart) {
                Task { await create() }
            }
            #if DEBUG
            Button("Explore with sample data") { model.loadSampleBusiness() }
                .font(.footnote.weight(.medium))
                .foregroundStyle(.secondary)
                .disabled(isCreating)
            #endif
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .background(.bar)
    }

    private func create() async {
        guard canStart else { return }
        nameFocused = false
        isCreating = true
        defer { isCreating = false }
        do {
            try await model.createBusiness(profile: BusinessProfile(name: trimmedName))
        } catch {
            errorMessage = error.userMessage
        }
    }
}
