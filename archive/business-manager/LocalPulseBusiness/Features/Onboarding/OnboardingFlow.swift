import SwiftUI

/// First launch: one screen. Type the business name, optionally tap what kind of business it
/// is, and tap Start. There's no sign-up: the app signs in anonymously behind the scenes and
/// remembers the session. Phone, address, hours and the rest are optional, in Settings.
struct OnboardingFlow: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var templateId: String?
    @State private var isCreating = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private static let nameLimit = 120
    private var trimmedName: String { String(name.trimmed.prefix(Self.nameLimit)) }
    private var canStart: Bool { !trimmedName.isEmpty && !isCreating }

    /// Every template except "Start from scratch", which is what you get when none is picked.
    private var templates: [BusinessTemplate] {
        TemplateLibrary.businessTemplates.filter { $0.id != "blank" }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    header
                    nameField
                    typePicker
                    Label("No sign-up, no password. Your business stays signed in on this iPhone.",
                          systemImage: "lock.shield")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 24)
                .padding(.top, 32)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color(.systemGroupedBackground))
            .safeAreaInset(edge: .bottom) { bottomBar }
            .toolbar(.hidden, for: .navigationBar)
            .errorAlert("Couldn't create your business", message: $errorMessage)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "waveform.path.ecg")
                .font(.system(size: 28, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 60, height: 60)
                .background(Color.accentColor.gradient, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text("Welcome to LocalPulse")
                .font(.largeTitle.weight(.bold))
            Text("Record sales, make posters and see what's working. Let's set up your business.")
                .font(.title3)
                .foregroundStyle(.secondary)
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Business name")
                .font(.headline)
            TextField("e.g. Sharma Tea Stall", text: $name)
                .font(.title3)
                .textContentType(.organizationName)
                .textInputAutocapitalization(.words)
                .submitLabel(.go)
                .focused($nameFocused)
                .onSubmit { if canStart { Task { await create() } } }
                .padding(.horizontal, 16)
                .padding(.vertical, 14)
                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
    }

    private var typePicker: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text("What do you run?").font(.headline)
                Text("Optional").font(.subheadline).foregroundStyle(.secondary)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(templates) { template in
                    TypeChip(template: template, isSelected: templateId == template.id) {
                        nameFocused = false
                        templateId = templateId == template.id ? nil : template.id
                    }
                }
            }
            Text(selectedTemplate.map { "Adds \($0.items.count) starter items with prices, opening hours and colours. You can change everything later." }
                 ?? "Pick one to get a ready-made price list, or skip it and add your own.")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var selectedTemplate: BusinessTemplate? {
        templateId.flatMap(TemplateLibrary.template(id:))
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            PrimaryButton(title: "Start", isLoading: isCreating, isEnabled: canStart) {
                Task { await create() }
            }
            #if DEBUG
            Button("Explore with sample data") { model.loadSampleBusiness() }
                .font(.footnote)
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
        let template = selectedTemplate ?? TemplateLibrary.template(id: "blank")!
        let now = Date.now
        let profile = BusinessProfile(
            name: trimmedName, category: template.category, tagline: template.tagline,
            phone: "", address: "", city: "", openingHours: template.openingHours,
            accentColor: template.accentColor, currency: "INR", templateId: template.id,
            createdAt: now, updatedAt: now
        )
        do {
            try await model.createBusiness(profile: profile, products: template.makeProducts(now: now))
        } catch {
            errorMessage = error.userMessage
        }
    }
}

private struct TypeChip: View {
    let template: BusinessTemplate
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        let accent = Color(hex: template.accentColor)
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: template.category.symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(isSelected ? .white : accent)
                    .frame(width: 44, height: 44)
                    .background(isSelected ? AnyShapeStyle(accent.gradient) : AnyShapeStyle(accent.opacity(0.14)), in: Circle())
                Text(template.category.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(isSelected ? accent : .clear, lineWidth: 2)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(template.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

enum Currencies {
    static let common = ["INR", "USD", "EUR", "GBP", "AED", "SGD", "AUD", "CAD", "NPR", "LKR", "BDT"]

    static func name(_ code: String) -> String {
        "\(code) · \(Locale.current.localizedString(forCurrencyCode: code) ?? code)"
    }
}
