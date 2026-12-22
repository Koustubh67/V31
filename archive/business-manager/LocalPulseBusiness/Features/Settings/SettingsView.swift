import SwiftUI
import PhotosUI

struct SettingsView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(AppModel.self) private var model
    @State private var exportKind: ExportKind?
    @State private var shareItem: ShareItem?
    @State private var showDelete = false
    @State private var errorMessage: String?

    enum ExportKind: String { case sales, expenses, customers }

    var body: some View {
        List {
            Section {
                NavigationLink { ProfileEditorView() } label: {
                    HStack(spacing: 12) {
                        BusinessAvatar(profile: session.profile, logo: session.logo, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.profile.name).font(.headline)
                            Text("Name, logo, colour, phone and address").font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                NavigationLink { CatalogueView() } label: {
                    LabeledContent {
                        Text("\(session.products.count)")
                    } label: {
                        Label("Catalogue", systemImage: "list.bullet.rectangle")
                    }
                }
            }

            Section {
                LabeledContent {
                    Text(session.isDemo ? "Sample data" : "Signed in")
                } label: {
                    Label("Account", systemImage: "person.crop.circle.badge.checkmark")
                }
                if let info = session.sessionInfo {
                    LabeledContent("Using since", value: info.signedInAt.formatted(date: .abbreviated, time: .omitted))
                    LabeledContent("This device", value: "\(info.device) · \(info.osVersion)")
                }
                NavigationLink { PrivacyInfoView() } label: {
                    Label("How your data is protected", systemImage: "lock.shield")
                }
            } header: {
                Text("Account")
            } footer: {
                Text("No email or password needed. You stay signed in on this iPhone, even after restarting the app.")
            }

            Section {
                exportButton("Sales (last 12 months)", kind: .sales, symbol: "tablecells")
                exportButton("Expenses (last 12 months)", kind: .expenses, symbol: "tablecells")
                exportButton("Customers", kind: .customers, symbol: "person.2")
            } header: {
                Text("Export to spreadsheet")
            } footer: {
                Text("CSV files open in Excel, Google Sheets and Numbers.")
            }

            Section {
                if session.isDemo {
                    Button("Leave sample data", role: .destructive) { model.leaveSampleData() }
                } else {
                    Button("Delete business", role: .destructive) { showDelete = true }
                }
            } footer: {
                if !session.isDemo {
                    Text("Erases your business and everything in it, from this iPhone and the cloud.")
                }
            }

            Section {
                LabeledContent("Version", value: AppConfig.appVersion)
            }
        }
        .navigationTitle("Settings")
        .sheet(item: $shareItem) { ActivityView(items: $0.items).ignoresSafeArea() }
        .sheet(isPresented: $showDelete) { DeleteBusinessSheet() }
        .errorAlert(message: $errorMessage)
    }

    private func exportButton(_ title: String, kind: ExportKind, symbol: String) -> some View {
        Button {
            Task { await export(kind) }
        } label: {
            HStack {
                Label(title, systemImage: symbol)
                Spacer()
                if exportKind == kind { ProgressView() }
            }
        }
        .disabled(exportKind != nil)
    }

    private func export(_ kind: ExportKind) async {
        exportKind = kind
        defer { exportKind = nil }
        let end = Date.now.addingTimeInterval(60)
        let start = Calendar.current.date(byAdding: .year, value: -1, to: end) ?? end
        let slug = session.profile.name.components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }.joined(separator: "-")
        let stamp = CSVExporter.day(.now)
        do {
            let csv: String
            switch kind {
            case .sales:
                let sales = try await session.store.sales(from: start, to: end)
                csv = CSVExporter.sales(sales, customers: session.customers, campaigns: session.campaigns, currency: session.currency)
            case .expenses:
                let expenses = try await session.store.expenses(from: start, to: end)
                csv = CSVExporter.expenses(expenses, currency: session.currency)
            case .customers:
                csv = CSVExporter.customers(session.customers, currency: session.currency)
            }
            let url = try CSVExporter.write(csv, name: "\(slug.isEmpty ? "business" : slug)-\(kind.rawValue)-\(stamp).csv")
            shareItem = ShareItem(items: [url])
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - Profile

struct ProfileEditorView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var profile: BusinessProfile?
    @State private var accent: Color = .accentColor
    @State private var logoItem: PhotosPickerItem?
    @State private var isSaving = false
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let profile {
                form(Binding(get: { profile }, set: { self.profile = $0 }))
            } else {
                ProgressView()
            }
        }
        .navigationTitle("Business details")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if profile == nil {
                profile = session.profile
                accent = Color(hex: session.profile.accentColor)
            }
        }
        .onChange(of: logoItem) { _, item in
            Task {
                guard let item, let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else { return }
                session.setLogo(image)
            }
        }
        .errorAlert(message: $errorMessage)
    }

    private func form(_ profile: Binding<BusinessProfile>) -> some View {
        Form {
            Section {
                HStack(spacing: 14) {
                    BusinessAvatar(profile: profile.wrappedValue, logo: session.logo, size: 64)
                    VStack(alignment: .leading, spacing: 8) {
                        let logoTitle = session.logo == nil ? "Add logo" : "Change logo"
                        PhotosPicker(selection: $logoItem, matching: .images) {
                            Text(logoTitle)
                        }
                        if session.logo != nil {
                            Button("Remove logo", role: .destructive) { session.setLogo(nil) }
                        }
                    }
                    .buttonStyle(.borderless)
                }
            } footer: {
                Text("Your logo stays on this iPhone and is used on your posters.")
            }

            Section("Business") {
                TextField("Business name", text: profile.name)
                Picker("Type", selection: profile.category) {
                    ForEach(BusinessCategory.allCases) { Label($0.title, systemImage: $0.symbol).tag($0) }
                }
                TextField("Tagline (optional)", text: profile.tagline)
            }

            Section {
                TextField("Phone", text: profile.phone)
                    .keyboardType(.phonePad)
                    .textContentType(.telephoneNumber)
                TextField("Address", text: profile.address, axis: .vertical)
                    .textContentType(.fullStreetAddress)
                TextField("City", text: profile.city)
                    .textContentType(.addressCity)
                TextField("Opening hours", text: profile.openingHours, axis: .vertical)
            } header: {
                Text("Contact (optional)")
            } footer: {
                Text("Fill in only what you want customers to see on your posters.")
            }

            Section("Look") {
                ColorPicker("Brand colour", selection: $accent, supportsOpacity: false)
                Picker("Currency", selection: profile.currency) {
                    ForEach(Currencies.common, id: \.self) { Text(Currencies.name($0)).tag($0) }
                }
            }
        }
        .toolbar {
            Button("Save") { Task { await save(profile.wrappedValue) } }
                .disabled(profile.wrappedValue.name.trimmed.isEmpty || isSaving)
        }
    }

    private func save(_ profile: BusinessProfile) async {
        isSaving = true
        defer { isSaving = false }
        var updated = profile
        updated.name = String(updated.name.trimmed.prefix(120))
        updated.tagline = updated.tagline.trimmed
        updated.phone = updated.phone.trimmed
        updated.address = updated.address.trimmed
        updated.city = updated.city.trimmed
        updated.openingHours = updated.openingHours.trimmed
        updated.accentColor = accent.hexString
        do {
            try await session.saveProfile(updated)
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - Privacy

private struct PrivacyInfoView: View {
    var body: some View {
        List {
            Section {
                InfoRow(symbol: "person.crop.circle.badge.questionmark", title: "No sign-up",
                        text: "There's no email, password or phone number. The app signs you in anonymously and remembers it on this iPhone.")
                InfoRow(symbol: "lock.shield", title: "Only you can see your data",
                        text: "Your business is stored under your private account. The server rules let only your signed-in app read or change it, so no other business can see it.")
                InfoRow(symbol: "iphone", title: "Session details",
                        text: "We keep a small record of when you started and last opened the app, and the app and iOS version, under your account.")
            }
            Section {
                InfoRow(symbol: "eye.slash", title: "Nothing is public",
                        text: "Your sales, expenses, customers and profits are only ever seen by you. Posters and hoardings are images you share yourself.")
                InfoRow(symbol: "photo", title: "Photos stay here",
                        text: "Your logo and poster photos are kept on this iPhone only.")
                InfoRow(symbol: "chart.bar.xaxis", title: "No tracking",
                        text: "No analytics, ads or tracking SDKs. Insights are calculated on your iPhone.")
            }
        }
        .navigationTitle("Your data")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct InfoRow: View {
    let symbol: String
    let title: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).foregroundStyle(.tint).frame(width: 26)
            VStack(alignment: .leading, spacing: 3) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(text).font(.subheadline).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Delete

private struct DeleteBusinessSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var typedName = ""
    @State private var isDeleting = false
    @State private var errorMessage: String?

    private var matches: Bool {
        typedName.trimmed.compare(session.profile.name.trimmed, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("This permanently deletes \(session.profile.name): catalogue, sales, expenses, customers and designs. This can't be undone.")
                }
                Section {
                    TextField(session.profile.name, text: $typedName)
                        .autocorrectionDisabled()
                } header: {
                    Text("Type the business name to confirm")
                }
            }
            .navigationTitle("Delete business")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: "Delete permanently", isLoading: isDeleting, isEnabled: matches, tint: .red) {
                    Task { await delete() }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .errorAlert("Couldn't delete", message: $errorMessage)
            .interactiveDismissDisabled(isDeleting)
        }
    }

    private func delete() async {
        isDeleting = true
        defer { isDeleting = false }
        do {
            try await model.deleteBusiness()
        } catch {
            errorMessage = error.userMessage
        }
    }
}
