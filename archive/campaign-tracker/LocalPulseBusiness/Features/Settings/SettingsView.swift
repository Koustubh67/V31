import SwiftUI

struct SettingsView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(AppModel.self) private var model
    @State private var shareItem: ShareItem?
    @State private var showDelete = false
    @State private var showBusiness = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button { showBusiness = true } label: {
                        HStack(spacing: 14) {
                            BusinessAvatar(name: session.profile.name, size: 50)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(session.profile.name).font(.headline).foregroundStyle(.primary)
                                Text("Amounts in \(Currencies.name(session.currency))")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(.tertiary)
                        }
                    }
                    .accessibilityLabel("Business details, \(session.profile.name)")
                }

                Section {
                    NavigationLink { ProductsView() } label: {
                        LabeledContent {
                            Text("\(session.products.count)")
                        } label: {
                            Label("Products & services", systemImage: "shippingbox")
                        }
                    }
                } footer: {
                    Text("Add a cost to each one to see profit, not just revenue.")
                }

                Section {
                    Button { export(.sales) } label: {
                        Label("Export all sales", systemImage: "tablecells")
                    }
                    Button { export(.campaigns) } label: {
                        Label("Export campaign results", systemImage: "chart.bar.doc.horizontal")
                    }
                } header: {
                    Text("Spreadsheet")
                } footer: {
                    Text("CSV files open in Excel, Google Sheets and Numbers.")
                }
                .disabled(session.campaigns.isEmpty)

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
                    if session.isDemo {
                        Button("Leave sample data", role: .destructive) { model.leaveSampleData() }
                    } else {
                        Button("Delete business", role: .destructive) { showDelete = true }
                    }
                } footer: {
                    if !session.isDemo {
                        Text("Erases your business, campaigns, products and sales, from this iPhone and the cloud.")
                    }
                }

                Section {
                    LabeledContent("Version", value: AppConfig.appVersion)
                }
            }
            .navigationTitle("Settings")
            .tint(Theme.brand)
            .sheet(item: $shareItem) { ActivityView(items: $0.items).ignoresSafeArea() }
            .sheet(isPresented: $showDelete) { DeleteBusinessSheet() }
            .sheet(isPresented: $showBusiness) { BusinessEditorSheet() }
            .errorAlert(message: $errorMessage)
        }
    }

    private enum ExportKind: String { case sales, campaigns }

    private func export(_ kind: ExportKind) {
        let slug = session.profile.name.components(separatedBy: CharacterSet.alphanumerics.inverted)
            .filter { !$0.isEmpty }.joined(separator: "-")
        let csv: String
        switch kind {
        case .sales:
            csv = CSVExporter.sales(session.sales, campaigns: session.campaigns, currency: session.currency)
        case .campaigns:
            csv = CSVExporter.campaigns(session.campaigns, performance: session.performance(for:), currency: session.currency)
        }
        do {
            let url = try CSVExporter.write(csv, name: "\(slug.isEmpty ? "business" : slug)-\(kind.rawValue)-\(CSVExporter.day(.now)).csv")
            shareItem = ShareItem(items: [url])
        } catch {
            errorMessage = error.userMessage
        }
    }
}

// MARK: - Business

private struct BusinessEditorSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var currency = "INR"
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var loaded = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Business name") {
                    TextField("Business name", text: $name)
                        .textInputAutocapitalization(.words)
                }
                Section {
                    Picker("Currency", selection: $currency) {
                        ForEach(Currencies.common, id: \.self) { Text(Currencies.name($0)).tag($0) }
                    }
                } footer: {
                    Text("Changes how amounts are shown. Numbers you've already entered stay the same.")
                }
            }
            .navigationTitle("Business")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(name.trimmed.isEmpty || isSaving)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                name = session.profile.name
                currency = session.currency
            }
            .errorAlert(message: $errorMessage)
        }
        .tint(Theme.brand)
        .presentationDetents([.medium, .large])
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        var profile = session.profile
        profile.name = name
        profile.currency = currency
        do {
            try await session.saveProfile(profile)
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
                        text: "Your campaigns, products and sales are stored under your private account. The server rules let only your signed-in app read or change them.")
                InfoRow(symbol: "iphone", title: "Session details",
                        text: "We keep a small record of when you started and last opened the app, and the app and iOS version, under your account.")
            }
            Section {
                InfoRow(symbol: "eye.slash", title: "Nothing is public",
                        text: "There are no public pages or links. Your numbers are only ever seen by you.")
                InfoRow(symbol: "chart.bar.xaxis", title: "No tracking",
                        text: "No analytics, ads or tracking SDKs. Every calculation happens on your iPhone.")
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
            Image(systemName: symbol).foregroundStyle(Theme.brand).frame(width: 26)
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
                    Text("This permanently deletes \(session.profile.name): every campaign, product and sale. This can't be undone.")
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
                PrimaryButton(title: "Delete permanently", isLoading: isDeleting, isEnabled: matches, tint: Theme.loss) {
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
        defer { isDeleting = false }
        do {
            try await model.deleteBusiness()
        } catch {
            errorMessage = error.userMessage
        }
    }
}
