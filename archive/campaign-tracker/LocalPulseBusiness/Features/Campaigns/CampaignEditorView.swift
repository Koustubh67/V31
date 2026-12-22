import SwiftUI

/// Create or edit a campaign: a name, where it runs, what was invested, when, and which of
/// the merchant's own products it promotes. Nothing is estimated; performance comes from the
/// sales recorded later.
struct CampaignEditorView: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let campaign: Campaign?

    @State private var name = ""
    @State private var channel: CampaignChannel = .poster
    @State private var investment: Double?
    @State private var startDate = Calendar.current.startOfDay(for: .now)
    @State private var hasEndDate = false
    @State private var endDate = Calendar.current.date(byAdding: .day, value: 14, to: .now) ?? .now
    @State private var productIds: [String] = []
    @State private var showNewProduct = false
    @State private var editingProduct: Product?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var loaded = false
    @FocusState private var nameFocused: Bool

    private var isNew: Bool { campaign == nil }
    private var canSave: Bool { !name.trimmed.isEmpty && investment != nil && !isSaving }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 28) {
                    nameSection
                    channelSection
                    investmentSection
                    datesSection
                    productsSection
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(isNew ? "New campaign" : "Edit campaign")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: isNew ? "Create campaign" : "Save changes", isLoading: isSaving, isEnabled: canSave) {
                    Task { await save() }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .sheet(isPresented: $showNewProduct) {
                ProductEditorSheet(product: nil) { product in
                    withAnimation(.snappy) { productIds.append(product.id) }
                }
            }
            .sheet(item: $editingProduct) { product in
                ProductEditorSheet(product: product) { _ in }
            }
            .errorAlert("Couldn't save the campaign", message: $errorMessage)
            .onAppear(perform: load)
            .interactiveDismissDisabled(isSaving)
        }
        .tint(Theme.brand)
    }

    // MARK: - Sections

    private var nameSection: some View {
        FieldSection(title: "Campaign name") {
            TextField("e.g. Diwali hoarding on MG Road", text: $name)
                .font(.title3.weight(.medium))
                .textInputAutocapitalization(.sentences)
                .focused($nameFocused)
                .submitLabel(.next)
                .padding(16)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var channelSection: some View {
        FieldSection(title: "Where is it running?") {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 3), spacing: 10) {
                ForEach(CampaignChannel.allCases) { option in
                    ChannelTile(channel: option, isSelected: channel == option) {
                        nameFocused = false
                        withAnimation(.snappy) { channel = option }
                    }
                }
            }
            .sensoryFeedback(.selection, trigger: channel)
        }
    }

    private var investmentSection: some View {
        FieldSection(title: "How much did you invest?",
                     footer: "Everything you paid to run it: printing, ad space, rent, boosting. You can change it later.") {
            AmountField(placeholder: "0", value: $investment, currency: session.currency, identifier: "investment-field")
                .accessibilityLabel("Investment")
                .padding(16)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var datesSection: some View {
        FieldSection(title: "When") {
            VStack(spacing: 0) {
                DatePicker("Starts", selection: $startDate, displayedComponents: .date)
                    .padding(.vertical, 10)
                Divider()
                Toggle("Has an end date", isOn: $hasEndDate.animation(.snappy))
                    .padding(.vertical, 10)
                if hasEndDate {
                    Divider()
                    DatePicker("Ends", selection: $endDate, in: startDate..., displayedComponents: .date)
                        .padding(.vertical, 10)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
    }

    private var productsSection: some View {
        FieldSection(title: "What are you promoting?",
                     footer: "Optional. Pick your own products or services, or add them later while recording a sale.") {
            FlowLayout(spacing: 8) {
                ForEach(session.products) { product in
                    ProductChip(product: product, currency: session.currency, isSelected: productIds.contains(product.id)) {
                        withAnimation(.snappy) {
                            if let index = productIds.firstIndex(of: product.id) {
                                productIds.remove(at: index)
                            } else {
                                productIds.append(product.id)
                            }
                        }
                    }
                    .contextMenu {
                        Button { editingProduct = product } label: { Label("Edit product", systemImage: "pencil") }
                    }
                }
                Button { showNewProduct = true } label: {
                    Label("Add product", systemImage: "plus")
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .foregroundStyle(Theme.brand)
                        .background(Theme.brand.opacity(0.1), in: Capsule())
                        .overlay { Capsule().strokeBorder(Theme.brand.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [4, 3])) }
                }
                .buttonStyle(.plain)
            }
            .sensoryFeedback(.selection, trigger: productIds)
        }
    }

    // MARK: - Load & save

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let campaign {
            name = campaign.name
            channel = campaign.channel
            investment = campaign.investment
            startDate = campaign.startDate
            hasEndDate = campaign.endDate != nil
            endDate = campaign.endDate ?? endDate
            productIds = campaign.productIds
        } else {
            nameFocused = true
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        let calendar = Calendar.current
        var updated = campaign ?? Campaign(name: "", investment: 0, startDate: startDate)
        updated.name = name
        updated.channel = channel
        updated.investment = investment ?? 0
        updated.startDate = calendar.startOfDay(for: startDate)
        updated.endDate = hasEndDate ? calendar.startOfDay(for: max(endDate, startDate)) : nil
        updated.productIds = productIds.filter { id in session.products.contains { $0.id == id } }
        do {
            try await session.saveCampaign(updated)
            session.showToast(isNew ? "Campaign created" : "Campaign saved")
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

/// A titled block in a custom form.
struct FieldSection<Content: View>: View {
    let title: String
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            content
            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct ChannelTile: View {
    let channel: CampaignChannel
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: channel.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(isSelected ? .white : Theme.brand)
                    .frame(width: 42, height: 42)
                    .background(isSelected ? AnyShapeStyle(Theme.brandFill) : AnyShapeStyle(Theme.brand.opacity(0.12)),
                                in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                Text(channel.title)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? Theme.brand : Theme.hairline, lineWidth: isSelected ? 2 : 1)
            }
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(channel.title)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct ProductChip: View {
    let product: Product
    let currency: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                Text(product.name).fontWeight(.semibold)
                Text(product.price.money(currency))
                    .foregroundStyle(isSelected ? Color.white.opacity(0.8) : Color.secondary)
                    .monospacedDigit()
            }
            .font(.subheadline)
            .lineLimit(1)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .foregroundStyle(isSelected ? Color.white : Color.primary)
            .background(isSelected ? AnyShapeStyle(Theme.brandFill) : AnyShapeStyle(Theme.surface), in: Capsule())
            .overlay { Capsule().strokeBorder(isSelected ? .clear : Theme.hairline, lineWidth: 1) }
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(product.name), \(product.price.money(currency))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
