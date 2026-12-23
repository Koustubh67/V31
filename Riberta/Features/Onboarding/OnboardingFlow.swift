import SwiftUI

/// Setting up a new shop: one screen. Type the business name, check where it is (that picks the
/// template language and festivals), and tap Start. There's no sign-up: the app signs in
/// anonymously behind the scenes and remembers the session. (The intro screens before it are
/// shown by RootView, once per install.)
struct OnboardingFlow: View {
    var body: some View {
        SetupView()
    }
}

/// The one setup screen: business name, place and language.
private struct SetupView: View {
    @Environment(AppModel.self) private var model
    @State private var name = ""
    @State private var country = Regions.defaultCountryCode
    @State private var region: String?
    @State private var language: String = Regions.country(Regions.defaultCountryCode).languages(in: nil).first ?? "en"
    @State private var showPlace = false
    @State private var isCreating = false
    @State private var errorMessage: String?
    @FocusState private var nameFocused: Bool

    private static let nameLimit = 120
    private var trimmedName: String { name.trimmed.clipped(utf16: Self.nameLimit) }
    private var canStart: Bool { !trimmedName.isEmpty && !isCreating }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                hero
                VStack(alignment: .leading, spacing: 22) {
                    nameField
                    placeRow
                    Label("No sign-up, no password. You stay signed in on this iPhone.", systemImage: "lock.shield.fill")
                        .font(.footnote)
                        .foregroundStyle(Theme.muted)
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
        .sheet(isPresented: $showPlace) {
            PlacePicker(country: $country, region: $region, language: $language, actionTitle: "Continue")
        }
        .errorAlert("Couldn't create your business", message: $errorMessage)
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: 22) {
            Image("SplashLogo")
                .resizable()
                .interpolation(.high)
                .frame(width: 58, height: 58)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 10) {
                Text("Riberta")
                    .font(.footnote.weight(.bold))
                    .textCase(.uppercase)
                    .kerning(1.2)
                    .foregroundStyle(.white.opacity(0.7))
                Text("Set up your shop")
                    .font(.system(size: 32, weight: .bold))
                    .fixedSize(horizontal: false, vertical: true)
                Text("Two quick things, and your templates are ready with your name on them.")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.white.opacity(0.8))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 24)
        .padding(.top, 86)
        .padding(.bottom, 30)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            HeroBackground()
                .clipShape(UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous))
        }
    }

    private var nameField: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Your business name")
                .font(.headline)
            TextField("e.g. Sharma Sweets", text: $name)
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

    private var placeTitle: String {
        let info = Regions.country(country)
        if let region = info.region(region) { return "\(region.name), \(info.name)" }
        return info.name
    }

    private var placeRow: some View {
        Button { showPlace = true } label: {
            HStack(spacing: 12) {
                Image(systemName: "mappin.and.ellipse")
                    .foregroundStyle(Theme.brand)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 2) {
                    Text(placeTitle).font(.subheadline.weight(.semibold)).foregroundStyle(.primary)
                    Text("Templates in \(TemplateLanguage.with(code: language).name) · festivals from your region")
                        .font(.caption)
                        .foregroundStyle(Theme.muted)
                }
                Spacer()
                Text("Change").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.brand)
            }
            .padding(14)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Theme.hairline, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("place-row")
    }

    private var bottomBar: some View {
        VStack(spacing: 8) {
            PrimaryButton(title: "Start", symbol: "arrow.right", isLoading: isCreating, isEnabled: canStart) {
                Task { await create() }
            }
            #if DEBUG
            if !SampleData.isShowcase {   // kept out of the promo video
                Button("Explore with a sample shop") { model.loadSampleBusiness() }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.muted)
                    .disabled(isCreating)
            }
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
            try await model.createBusiness(profile: BusinessProfile(name: trimmedName, country: country, region: region,
                                                                    language: language))
        } catch {
            errorMessage = error.userMessage
        }
    }
}

/// A country, state and template language, as chosen in `PlacePicker`.
struct PlaceChoice: Identifiable, Equatable {
    var country: String
    var region: String?
    var language: String
    var id: String { [country, region ?? "", language].joined(separator: "-") }
}

/// Country, state and template language. Changing the place suggests its main language.
/// Nothing changes until the button at the bottom is tapped; Cancel or swiping down keeps what was there.
///
/// The place's own languages are listed first. Every other language is under "Other languages",
/// so a shop abroad can still use, say, Gujarati, without a US shop seeing a list of Indian languages.
struct PlacePicker: View {
    @Environment(\.dismiss) private var dismiss
    /// The button's title: "Continue" during setup, "Save" in the Brand tab.
    let actionTitle: String
    private let save: (PlaceChoice) -> Void

    @State private var draftCountry: String
    @State private var draftRegion: String?
    @State private var draftLanguage: String
    @State private var showsOtherLanguages = false

    /// Starts from `start` and calls `save` only when the button is tapped.
    init(start: PlaceChoice, actionTitle: String = "Save", save: @escaping (PlaceChoice) -> Void) {
        self.actionTitle = actionTitle
        self.save = save
        _draftCountry = State(initialValue: start.country)
        _draftRegion = State(initialValue: start.region)
        _draftLanguage = State(initialValue: start.language)
    }

    /// For a screen that keeps the place in its own state and shows it (setup).
    init(country: Binding<String>, region: Binding<String?>, language: Binding<String>, actionTitle: String = "Save") {
        self.init(start: PlaceChoice(country: country.wrappedValue, region: region.wrappedValue, language: language.wrappedValue),
                  actionTitle: actionTitle) { choice in
            country.wrappedValue = choice.country
            region.wrappedValue = choice.region
            language.wrappedValue = choice.language
        }
    }

    private var info: Country { Regions.country(draftCountry) }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        Picker("Country", selection: $draftCountry) {
                            ForEach(Regions.countries) { Text($0.name).tag($0.code) }
                            Text(Regions.elsewhere.name).tag(Regions.elsewhere.code)
                        }
                        .accessibilityIdentifier("place-country")
                        if !info.regions.isEmpty {
                            Picker("State", selection: $draftRegion) {
                                Text("Not set").tag(String?.none)
                                ForEach(info.regions) { Text($0.name).tag(Optional($0.code)) }
                            }
                        }
                    } footer: {
                        Text("Decides which festivals show up first, like Thanksgiving in the US, Pongal in Tamil Nadu or Eid in the UAE.")
                    }

                    Section {
                        ForEach(placeLanguages, id: \.code) { languageRow($0) }
                        DisclosureGroup("Other languages", isExpanded: $showsOtherLanguages) {
                            ForEach(otherLanguages, id: \.code) { languageRow($0) }
                        }
                    } header: {
                        Text("Template language")
                    } footer: {
                        Text("Template text starts in this language. You can change any word on a design, and pick another language for each design.")
                    }
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Location & language")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) { saveBar }
            .onChange(of: draftCountry) { _, _ in
                draftRegion = nil
                draftLanguage = info.languages(in: nil).first ?? "en"
                showsOtherLanguages = false
            }
            .onChange(of: draftRegion) { _, newRegion in
                if let suggested = info.languages(in: newRegion).first { draftLanguage = suggested }
            }
        }
        .tint(Theme.brand)
    }

    private func languageRow(_ item: TemplateLanguage) -> some View {
        Button {
            draftLanguage = item.code
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.nativeName).font(.body.weight(.medium)).foregroundStyle(.primary)
                    if item.nativeName != item.name {
                        Text(item.name).font(.caption).foregroundStyle(Theme.muted)
                    }
                }
                Spacer()
                if item.code == draftLanguage {
                    Image(systemName: "checkmark").foregroundStyle(Theme.brand).fontWeight(.semibold)
                }
            }
        }
        .accessibilityIdentifier("language-\(item.code)")
        .accessibilityAddTraits(item.code == draftLanguage ? .isSelected : [])
    }

    private var summary: String {
        let place = info.region(draftRegion).map { "\($0.name), \(info.name)" } ?? info.name
        return "\(place) · \(TemplateLanguage.with(code: draftLanguage).nativeName)"
    }

    private var saveBar: some View {
        VStack(spacing: 8) {
            Text(summary)
                .font(.footnote)
                .foregroundStyle(Theme.muted)
                .lineLimit(1)
                .accessibilityIdentifier("place-summary")
            PrimaryButton(title: actionTitle, symbol: "checkmark") {
                save(PlaceChoice(country: draftCountry, region: draftRegion, language: draftLanguage))
                dismiss()
            }
            .accessibilityIdentifier("place-save")
        }
        .padding(.horizontal, 20)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(.bar)
    }

    /// This place's languages (the region's, then the country's), plus the chosen one if it's
    /// from elsewhere, so the tick is always in view.
    private var placeLanguages: [TemplateLanguage] {
        var codes = info.languages(in: draftRegion)
        if !codes.contains(draftLanguage) { codes.append(draftLanguage) }
        return codes.map { TemplateLanguage.with(code: $0) }
    }

    /// Every other language.
    private var otherLanguages: [TemplateLanguage] {
        let shown = Set(placeLanguages.map(\.code))
        return TemplateLanguage.all.filter { !shown.contains($0.code) }
    }
}
