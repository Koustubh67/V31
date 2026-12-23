import SwiftUI
import PhotosUI

/// The Brand tab: the brand kit templates fill in (name, phone, address, colour, logo), where the
/// business is and its template language, the account, and deleting everything.
struct SettingsView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(AppModel.self) private var model
    @State private var showBrandKit = false
    /// The shop's place when the picker opened. The picker is built from this value (not from
    /// separate state set just before opening it, which SwiftUI could still see as the old value).
    @State private var editingPlace: PlaceChoice?
    @State private var showDelete = false
    /// Set by the delete sheet once everything is deleted; the shop closes when the sheet has gone.
    @State private var businessDeleted = false
    @State private var logoItem: PhotosPickerItem?
    @State private var errorMessage: String?
    @AppStorage(AppearanceMode.storageKey) private var appearance: AppearanceMode = .system

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        header
                    }

                    Section {
                        Button { showBrandKit = true } label: {
                            LabeledContent {
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                            } label: {
                                Label("Name, phone, address, colour", systemImage: "storefront")
                            }
                        }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("edit-brand-kit")
                        let logoTitle = session.hasLogo ? "Change logo" : "Add logo"
                        PhotosPicker(selection: $logoItem, matching: .images) {
                            Label(logoTitle, systemImage: "seal")
                        }
                        if session.hasLogo {
                            Button("Remove logo", role: .destructive) {
                                do { try session.setLogo(nil) } catch { errorMessage = error.userMessage }
                            }
                        }
                    } header: {
                        Text("Brand kit")
                    } footer: {
                        Text("Templates fill these in for you. Your logo stays on this iPhone and goes into the images you share.")
                    }

                    Section {
                        Button {
                            editingPlace = PlaceChoice(country: session.profile.country, region: session.profile.region,
                                                       language: session.profile.language)
                        } label: {
                            LabeledContent {
                                Text(session.profile.languageInfo.nativeName)
                            } label: {
                                Label(session.profile.placeTitle, systemImage: "mappin.and.ellipse")
                            }
                        }
                        .foregroundStyle(.primary)
                        .accessibilityIdentifier("brand-place")
                    } header: {
                        Text("Location & language")
                    } footer: {
                        Text("Sets the language of new templates and which festivals come up first.")
                    }

                    Section {
                        Picker("Appearance", selection: $appearance) {
                            ForEach(AppearanceMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .accessibilityIdentifier("appearance-picker")
                    } header: {
                        Text("Appearance")
                    } footer: {
                        Text("System follows your iPhone's light or dark setting.")
                    }

                    Section {
                        guestRow
                    } header: {
                        Text("Account")
                    }

                    Section {
                        if session.isDemo {
                            Button("Leave sample shop", role: .destructive) { model.leaveSampleData() }
                        } else {
                            Button("Delete business", role: .destructive) { showDelete = true }
                        }
                    } footer: {
                        if !session.isDemo {
                            Text("Erases your business and every design, from this iPhone and the cloud.")
                        }
                    }

                    Section {
                        LabeledContent("Version", value: AppConfig.appVersion)
                    }
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Brand")
            .tint(Theme.brand)
            .sheet(isPresented: $showBrandKit) { BrandKitEditor() }
            .sheet(item: $editingPlace) { start in
                PlacePicker(start: start) { savePlace($0) }
            }
            // The shop closes (back to the dark intro) only once the sheet has slid away, so the
            // sheet keeps the chosen look all the way down.
            .sheet(isPresented: $showDelete, onDismiss: {
                if businessDeleted { model.closeDeletedBusiness() }
            }) {
                DeleteBusinessSheet { businessDeleted = true }
            }
            .onChange(of: logoItem) { _, item in
                guard let item else { return }
                logoItem = nil
                Task { await loadLogo(item) }
            }
            .errorAlert(message: $errorMessage)
        }
    }

    /// No sign-up: the owner uses the app as a guest. Edit opens the business details.
    private var guestRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "person.fill")
                .font(.title3)
                .foregroundStyle(Theme.brand)
                .frame(width: 44, height: 44)
                .background(Theme.brand.opacity(0.14), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(session.isDemo ? "Sample shop" : "Guest").font(.headline)
                Text("No sign-up needed").font(.caption).foregroundStyle(Theme.muted)
            }
            Spacer()
            Button { showBrandKit = true } label: {
                Label("Edit", systemImage: "pencil")
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Theme.brand.opacity(0.14), in: Capsule())
            }
            .buttonStyle(.borderless)
            .foregroundStyle(Theme.brand)
            .accessibilityIdentifier("account-edit")
        }
        .padding(.vertical, 2)
    }

    private var header: some View {
        HStack(spacing: 14) {
            Group {
                if session.hasLogo, let logo = LocalMediaStore.load(LocalMediaStore.logoId) {
                    Image(uiImage: logo).resizable().scaledToFill()
                } else {
                    BusinessAvatar(name: session.profile.name, size: 56, color: Color(hex: session.profile.brandColor))
                }
            }
            .frame(width: 56, height: 56)
            .clipShape(Circle())
            .id(session.logoRevision)
            VStack(alignment: .leading, spacing: 3) {
                Text(session.profile.name).font(.headline)
                Text([session.profile.phone, session.profile.address].compactMap { $0 }.joined(separator: " · ").ifEmpty("Add your phone and address"))
                    .font(.caption)
                    .foregroundStyle(Theme.muted)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 4)
    }

    private func loadLogo(_ item: PhotosPickerItem) async {
        do {
            guard let data = try await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                throw MerchantError.invalid("This photo couldn't be opened. Try another one.")
            }
            try session.setLogo(image)
            session.showToast("Logo added")
        } catch {
            errorMessage = error.userMessage
        }
    }

    /// Called only by the picker's Save button (Cancel and swiping down change nothing).
    private func savePlace(_ choice: PlaceChoice) {
        var profile = session.profile
        guard profile.country != choice.country || profile.region != choice.region || profile.language != choice.language else { return }
        profile.country = choice.country
        profile.region = choice.region
        profile.language = choice.language
        Task {
            do { try await session.saveProfile(profile) } catch { errorMessage = error.userMessage }
        }
    }
}

private extension String {
    func ifEmpty(_ fallback: String) -> String { isEmpty ? fallback : self }
}

// MARK: - Brand kit

private struct BrandKitEditor: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var phone = ""
    @State private var address = ""
    @State private var handle = ""
    @State private var brandColor = BusinessProfile.defaultBrandColor
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section("Business name") {
                        TextField("Business name", text: $name)
                            .textInputAutocapitalization(.words)
                            .accessibilityIdentifier("brand-name")
                    }
                    Section {
                        TextField("Phone or WhatsApp number", text: $phone)
                            .keyboardType(.phonePad)
                            .textContentType(.telephoneNumber)
                            .accessibilityIdentifier("brand-phone")
                        TextField("Address or area, e.g. MG Road, Pune", text: $address)
                            .textContentType(.fullStreetAddress)
                        TextField("Website or Instagram, e.g. @myshop", text: $handle)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Contact")
                    } footer: {
                        Text("Optional. Shown at the bottom of templates.")
                    }
                    Section {
                        ColorRow(selected: brandColor, brandColor: brandColor) { hex in
                            if let hex { brandColor = String(hex.prefix(7)) }
                        }
                        .listRowInsets(EdgeInsets(top: 8, leading: 0, bottom: 8, trailing: 0))
                    } header: {
                        Text("Brand colour")
                    } footer: {
                        Text("Used for highlights in templates, and first in every colour list.")
                    }
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Brand kit")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(name.trimmed.isEmpty || isSaving)
                        .accessibilityIdentifier("brand-save")
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                let profile = session.profile
                name = profile.name
                phone = profile.phone ?? ""
                address = profile.address ?? ""
                handle = profile.handle ?? ""
                brandColor = profile.brandColor
            }
            .errorAlert(message: $errorMessage)
        }
        .tint(Theme.brand)
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        var profile = session.profile
        profile.name = name
        profile.phone = phone
        profile.address = address
        profile.handle = handle
        profile.brandColor = brandColor
        do {
            try await session.saveProfile(profile)
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - Delete

private struct DeleteBusinessSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    /// The business is gone; called just before the sheet dismisses itself.
    let onDeleted: () -> Void
    @State private var typedName = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    private var matches: Bool {
        typedName.trimmed.compare(session.profile.name.trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        Text("This permanently deletes \(session.profile.name) and every design. This can't be undone.")
                    }
                    Section {
                        TextField(session.profile.name, text: $typedName)
                            .autocorrectionDisabled()
                    } header: {
                        Text("Type the business name to confirm")
                    }
                }
                .themedRows()
            }
            .themedList()
            .navigationTitle("Delete business")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    // Not mid-delete: the shop only closes when this sheet goes after a delete.
                    Button("Cancel") { dismiss() }.disabled(isDeleting)
                }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Delete permanently", isLoading: isDeleting, isEnabled: matches, tint: Theme.danger) {
                    Task { await delete() }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .errorAlert("Couldn't delete", message: $errorMessage)
            .interactiveDismissDisabled(isDeleting)
        }
    }

    private func delete() async {
        isDeleting = true
        do {
            try await model.deleteBusiness()
            // Still "deleting" (spinner, no swiping away) while the sheet slides down; the shop
            // closes once it has gone (see `SettingsView`).
            onDeleted()
            dismiss()
        } catch {
            isDeleting = false
            errorMessage = error.userMessage
        }
    }
}
