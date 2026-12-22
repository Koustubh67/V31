import SwiftUI

/// Add or edit one of the merchant's own products or services: name, selling price, and
/// (optionally) what one unit costs them, which is what makes profit visible.
struct ProductEditorSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let product: Product?
    var initialName = ""
    let onSave: (Product) -> Void

    @State private var name = ""
    @State private var kind: ProductKind = .product
    @State private var price: Double?
    @State private var cost: Double?
    @State private var isSaving = false
    @State private var errorMessage: String?
    @State private var loaded = false
    @FocusState private var nameFocused: Bool

    private var canSave: Bool { !name.trimmed.isEmpty && (price ?? 0) > 0 && !isSaving }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    Picker("Kind", selection: $kind) {
                        ForEach(ProductKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    FieldSection(title: "Name") {
                        TextField(kind == .product ? "e.g. Cold coffee" : "e.g. Hair spa", text: $name)
                            .font(.title3.weight(.medium))
                            .textInputAutocapitalization(.words)
                            .focused($nameFocused)
                            .padding(16)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    FieldSection(title: "Selling price", footer: "Your usual price for one. You can change it on any sale.") {
                        AmountField(placeholder: "0", value: $price, currency: session.currency,
                                    font: .system(size: 28, weight: .bold, design: .rounded), identifier: "price-field")
                            .accessibilityLabel("Selling price")
                            .padding(16)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    FieldSection(title: "Your cost per unit (optional)",
                                 footer: "What one costs you to make or buy. Add it to see real profit, not just revenue. Only you can see this.") {
                        AmountField(placeholder: "Optional", value: $cost, currency: session.currency,
                                    font: .system(size: 22, weight: .semibold, design: .rounded), identifier: "cost-field")
                            .accessibilityLabel("Cost per unit")
                            .padding(16)
                            .background(Theme.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }

                    if let price, let cost, price > 0 {
                        let margin = (price - cost) / price
                        Label("Margin \(margin.percentText) · \((price - cost).money(session.currency)) per unit",
                              systemImage: margin >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(margin >= 0 ? Theme.gain : Theme.loss)
                    }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle(product == nil ? "New \(kind.title.lowercased())" : "Edit \(kind.title.lowercased())")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
            }
            .safeAreaInset(edge: .bottom) {
                PrimaryButton(title: product == nil ? "Add \(kind.title.lowercased())" : "Save", isLoading: isSaving, isEnabled: canSave) {
                    Task { await save() }
                }
                .padding(.horizontal, Theme.gutter)
                .padding(.vertical, 10)
                .background(.bar)
            }
            .errorAlert("Couldn't save", message: $errorMessage)
            .onAppear(perform: load)
        }
        .tint(Theme.brand)
        .presentationDetents([.large])
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        if let product {
            name = product.name
            kind = product.kind
            price = product.price
            cost = product.cost
        } else {
            name = initialName
            nameFocused = true
        }
    }

    private func save() async {
        guard canSave else { return }
        isSaving = true
        defer { isSaving = false }
        var updated = product ?? Product(name: "", price: 0)
        updated.name = name
        updated.kind = kind
        updated.price = price ?? 0
        updated.cost = cost
        do {
            let saved = try await session.saveProduct(updated)
            onSave(saved)
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}

/// The merchant's own products and services (Settings → Products & services).
struct ProductsView: View {
    @Environment(MerchantSession.self) private var session
    @State private var editing: Product?
    @State private var showNew = false
    @State private var toDelete: Product?
    @State private var errorMessage: String?

    var body: some View {
        List {
            if session.products.isEmpty {
                ContentUnavailableView {
                    Label("No products yet", systemImage: "shippingbox")
                } description: {
                    Text("Add the products or services your campaigns promote. You can also add them while recording a sale.")
                } actions: {
                    Button("Add product") { showNew = true }
                        .buttonStyle(.borderedProminent)
                }
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(session.products) { product in
                        Button { editing = product } label: { row(product) }
                            .swipeActions {
                                Button(role: .destructive) { toDelete = product } label: { Label("Delete", systemImage: "trash") }
                            }
                    }
                } footer: {
                    Text("Deleting a product keeps the sales already recorded for it.")
                }
            }
        }
        .navigationTitle("Products & services")
        .toolbar {
            Button { showNew = true } label: { Image(systemName: "plus") }
                .accessibilityLabel("Add product")
        }
        .sheet(isPresented: $showNew) { ProductEditorSheet(product: nil) { _ in } }
        .sheet(item: $editing) { ProductEditorSheet(product: $0) { _ in } }
        .confirmationDialog("Delete \(toDelete?.name ?? "")?", isPresented: Binding(get: { toDelete != nil }, set: { if !$0 { toDelete = nil } }),
                            titleVisibility: .visible, presenting: toDelete) { product in
            Button("Delete", role: .destructive) {
                Task {
                    do { try await session.deleteProduct(product) } catch { errorMessage = error.userMessage }
                }
            }
        } message: { _ in
            Text("It's removed from your list and campaigns. Sales already recorded keep it.")
        }
        .errorAlert(message: $errorMessage)
        .tint(Theme.brand)
    }

    private func row(_ product: Product) -> some View {
        HStack(spacing: 12) {
            Image(systemName: product.kind.symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.brand)
                .frame(width: 36, height: 36)
                .background(Theme.brand.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(product.name).font(.body.weight(.medium)).foregroundStyle(.primary)
                Text(product.cost.map { "Costs you \($0.money(session.currency))" } ?? "No cost added")
                    .font(.caption)
                    .foregroundStyle(product.cost == nil ? ChartPalette.warning : .secondary)
            }
            Spacer()
            Text(product.price.money(session.currency))
                .font(.system(.body, design: .rounded).weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(.primary)
        }
    }
}
