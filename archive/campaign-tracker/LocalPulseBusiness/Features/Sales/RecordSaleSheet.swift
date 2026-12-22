import SwiftUI

/// Record a real sale (or fix one): pick the campaign and product, set quantity and price,
/// and save. The total is worked out as you go, and every number in the app updates at once.
struct RecordSaleSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let campaignId: String?
    var editing: Sale?

    @State private var selectedCampaignId: String?
    @State private var selection: Selection?
    @State private var quantity = 1
    @State private var unitPrice: Double?
    @State private var date = Date.now
    @State private var showNewProduct = false
    @State private var isSaving = false
    @State private var confirmDelete = false
    @State private var errorMessage: String?
    @State private var loaded = false
    @State private var savedCount = 0
    @State private var showsAllProducts = false

    /// A product from the list, or (when editing a sale whose product was deleted) its name.
    enum Selection: Hashable {
        case product(String)
        case named(String)
    }

    private var campaign: Campaign? { session.campaign(id: selectedCampaignId) }

    private var selectedProduct: Product? {
        if case .product(let id) = selection { return session.product(id: id) }
        return nil
    }

    private var productName: String? {
        switch selection {
        case .product: selectedProduct?.name
        case .named(let name): name
        case nil: nil
        }
    }

    private var total: Double { (unitPrice ?? 0) * Double(quantity) }
    private var canSave: Bool { campaign != nil && productName != nil && (unitPrice ?? 0) > 0 && !isSaving }

    /// The campaign's own products. If it has none, everything.
    private var promoted: [Product] {
        guard let campaign else { return session.products }
        let own = session.products(for: campaign)
        return own.isEmpty ? session.products : own
    }

    /// Everything else in the list, shown on request.
    private var others: [Product] {
        let shown = Set(promoted.map(\.id))
        return session.products.filter { !shown.contains($0.id) }
    }

    private var choices: [Product] {
        let extra = others
        // Keep a picked product visible even when the extra ones are folded away.
        if showsAllProducts { return promoted + extra }
        return promoted + extra.filter { selection == .product($0.id) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    campaignSection
                    productSection
                    detailsSection
                    totalSection
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(editing == nil ? "Record sale" : "Edit sale")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if editing != nil {
                    ToolbarItem(placement: .destructiveAction) {
                        Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                            .accessibilityLabel("Delete sale")
                            .tint(Theme.loss)
                    }
                }
            }
            .safeAreaInset(edge: .bottom) { saveBar }
            .sheet(isPresented: $showNewProduct) {
                ProductEditorSheet(product: nil) { product in
                    withAnimation(.snappy) { select(product) }
                }
            }
            .confirmationDialog("Delete this sale?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete sale", role: .destructive) { Task { await delete() } }
            }
            .errorAlert("Couldn't save the sale", message: $errorMessage)
            .sensoryFeedback(.success, trigger: savedCount)
            .onAppear(perform: load)
            .interactiveDismissDisabled(isSaving)
        }
        .tint(Theme.brand)
    }

    // MARK: - Campaign

    private var campaignSection: some View {
        FieldSection(title: "Campaign") {
            Menu {
                ForEach(session.sortedCampaigns) { option in
                    Button {
                        selectedCampaignId = option.id
                    } label: {
                        Label("\(option.name) · \(option.status().title)", systemImage: option.channel.symbol)
                    }
                }
            } label: {
                HStack(spacing: 12) {
                    if let campaign {
                        ChannelIcon(channel: campaign.channel, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(campaign.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).lineLimit(1)
                            Text("\(campaign.channel.title) · \(campaign.status().title)").font(.caption).foregroundStyle(Color.secondary)
                        }
                    } else {
                        Text("Choose a campaign").foregroundStyle(Color.secondary)
                    }
                    Spacer()
                    Image(systemName: "chevron.up.chevron.down")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Theme.brand)
                }
                .padding(14)
                .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .accessibilityLabel("Campaign: \(campaign?.name ?? "none")")
        }
    }

    // MARK: - Product

    private var productSection: some View {
        FieldSection(title: "What did you sell?") {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                if case .named(let name) = selection {
                    ProductTile(title: name, subtitle: "Recorded earlier", isSelected: true) {}
                }
                ForEach(choices) { product in
                    ProductTile(title: product.name, subtitle: product.price.money(session.currency),
                                isSelected: selection == .product(product.id)) {
                        withAnimation(.snappy) { select(product) }
                    }
                }
                NewProductTile(isOnly: choices.isEmpty) { showNewProduct = true }
            }
            .sensoryFeedback(.selection, trigger: selection)
            if !showsAllProducts, others.contains(where: { selection != .product($0.id) }) {
                Button {
                    withAnimation(.snappy) { showsAllProducts = true }
                } label: {
                    Label("More products (\(others.count))", systemImage: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                }
                .tint(Theme.brand)
                .padding(.top, 2)
            }
        }
    }

    // MARK: - Quantity, price, date

    private var detailsSection: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Quantity").font(.body.weight(.medium))
                Spacer()
                QuantityStepper(quantity: $quantity)
            }
            .padding(.vertical, 8)
            Divider()
            HStack {
                Text("Price each").font(.body.weight(.medium))
                Spacer(minLength: 20)
                AmountField(placeholder: "0", value: $unitPrice, currency: session.currency,
                            font: .system(size: 22, weight: .bold, design: .rounded), identifier: "sale-price-field")
                    .fixedSize()
                    .accessibilityLabel("Price each")
            }
            .padding(.vertical, 14)
            Divider()
            DatePicker("Date", selection: $date, in: ...Date.now, displayedComponents: .date)
                .font(.body.weight(.medium))
                .padding(.vertical, 10)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    // MARK: - Total

    private var totalSection: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Total").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
                if let unitPrice, unitPrice > 0 {
                    Text("\(quantity) × \(unitPrice.money(session.currency))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Spacer()
            Text(total.money(session.currency))
                .font(.system(size: 36, weight: .bold, design: .rounded))
                .monospacedDigit()
                .contentTransition(.numericText(value: total))
                .animation(.snappy, value: total)
                .accessibilityIdentifier("sale-total")
        }
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    private var saveBar: some View {
        PrimaryButton(title: saveTitle, symbol: "checkmark", isLoading: isSaving, isEnabled: canSave) {
            Task { await save() }
        }
        .padding(.horizontal, Theme.gutter)
        .padding(.vertical, 10)
        .background(.bar)
    }

    private var saveTitle: String {
        let action = editing == nil ? "Save sale" : "Save changes"
        return total > 0 ? "\(action) · \(total.money(session.currency))" : action
    }

    // MARK: - Actions

    private func select(_ product: Product) {
        selection = .product(product.id)
        unitPrice = product.price
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let editing {
            selectedCampaignId = editing.campaignId
            if let id = editing.productId, session.product(id: id) != nil {
                selection = .product(id)
            } else {
                selection = .named(editing.productName)
            }
            quantity = editing.quantity
            unitPrice = editing.unitPrice
            date = editing.date
        } else {
            selectedCampaignId = campaignId ?? session.suggestedCampaign?.id
            // One product promoted? Pick it, so recording is just quantity and Save.
            if let campaign, let only = session.products(for: campaign).first, campaign.productIds.count == 1 {
                select(only)
            }
        }
    }

    private func save() async {
        guard canSave, let campaign, let productName else { return }
        isSaving = true
        defer { isSaving = false }
        let product = selectedProduct
        // A deleted product keeps the cost the sale was recorded with.
        let sale = Sale(
            id: editing?.id ?? UUID().uuidString,
            campaignId: campaign.id,
            productId: product?.id,
            productName: productName,
            unitPrice: unitPrice ?? 0,
            quantity: quantity,
            unitCost: product?.cost ?? (product == nil ? editing?.unitCost : nil),
            date: date,
            createdAt: editing?.createdAt ?? .now
        )
        do {
            try await session.saveSale(sale)
            savedCount += 1
            session.showToast(editing == nil ? "Sale recorded · \(sale.total.money(session.currency))" : "Sale updated")
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }

    private func delete() async {
        guard let editing else { return }
        do {
            try await session.deleteSale(editing)
            session.showToast("Sale deleted", symbol: "trash.fill")
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

private struct ProductTile: View {
    let title: String
    let subtitle: String
    let isSelected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .top) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(isSelected ? .white : .primary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(isSelected ? Color.white : Color.secondary.opacity(0.5))
                }
                Spacer(minLength: 0)
                Text(subtitle)
                    .font(.system(.subheadline, design: .rounded).weight(.medium))
                    .foregroundStyle(isSelected ? Color.white.opacity(0.85) : Color.secondary)
                    .monospacedDigit()
            }
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
            .background(isSelected ? AnyShapeStyle(Theme.brandFill) : AnyShapeStyle(Theme.surface),
                        in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(isSelected ? .clear : Theme.hairline, lineWidth: 1)
            }
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel("\(title), \(subtitle)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

private struct NewProductTile: View {
    let isOnly: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Image(systemName: "plus.circle.fill")
                    .font(.title3)
                Spacer(minLength: 0)
                Text(isOnly ? "Add what you sold" : "New product")
                    .font(.subheadline.weight(.semibold))
            }
            .foregroundStyle(Theme.brand)
            .padding(14)
            .frame(maxWidth: .infinity, minHeight: 86, alignment: .topLeading)
            .background(Theme.brand.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(Theme.brand.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [5, 4]))
            }
        }
        .buttonStyle(PressableButtonStyle())
        .accessibilityLabel(isOnly ? "Add what you sold" : "New product")
    }
}
