import SwiftUI

struct CatalogueView: View {
    @Environment(MerchantSession.self) private var session
    @State private var editing: EditingProduct?
    @State private var errorMessage: String?

    struct EditingProduct: Identifiable {
        let product: Product?
        var id: String { product?.id ?? "new" }
    }

    private var groups: [(String, [Product])] {
        let grouped = Dictionary(grouping: session.products) { $0.category.isEmpty ? "Other" : $0.category }
        let order = session.products.map { $0.category.isEmpty ? "Other" : $0.category }
        var seen = Set<String>()
        return order.filter { seen.insert($0).inserted }.map { ($0, grouped[$0] ?? []) }
    }

    var body: some View {
        List {
            if session.products.isEmpty {
                ContentUnavailableView {
                    Label("No items yet", systemImage: "list.bullet.rectangle")
                } description: {
                    Text("Add what you sell so you can record sales in one tap and build price lists.")
                } actions: {
                    Button("Add an item") { editing = EditingProduct(product: nil) }.buttonStyle(.borderedProminent)
                }
            }
            ForEach(groups, id: \.0) { category, products in
                Section(category) {
                    ForEach(products) { product in
                        Button { editing = EditingProduct(product: product) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(product.name).foregroundStyle(product.isActive ? .primary : .secondary)
                                    HStack(spacing: 6) {
                                        if let detail = product.detailText { Text(detail) }
                                        if let cost = product.cost, product.price > 0 {
                                            Text("Margin \(((product.price - cost) / product.price).percentText)")
                                        }
                                        if !product.isActive { Text("Hidden") }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(product.price.money(session.currency))
                                    .monospacedDigit()
                                    .foregroundStyle(product.isActive ? .primary : .secondary)
                            }
                        }
                        .swipeActions {
                            Button(product.isActive ? "Hide" : "Show", systemImage: product.isActive ? "eye.slash" : "eye") {
                                var updated = product
                                updated.isActive.toggle()
                                Task { do { try await session.saveProduct(updated) } catch { errorMessage = error.userMessage } }
                            }
                            .tint(.gray)
                        }
                    }
                }
            }
        }
        .navigationTitle("Catalogue")
        .toolbar {
            Button { editing = EditingProduct(product: nil) } label: { Label("Add item", systemImage: "plus") }
        }
        .sheet(item: $editing) { ProductFormSheet(product: $0.product) }
        .errorAlert(message: $errorMessage)
    }
}

struct ProductFormSheet: View {
    @Environment(MerchantSession.self) private var session
    @Environment(\.dismiss) private var dismiss
    let existing: Product?
    @State private var product: Product
    @State private var isSaving = false
    @State private var confirmDelete = false
    @State private var errorMessage: String?

    init(product: Product?) {
        existing = product
        _product = State(initialValue: product ?? Product(
            id: UUID().uuidString, name: "", category: "", price: 0, cost: nil, kind: .product,
            durationMinutes: nil, isActive: true, sortOrder: 0, createdAt: .now))
    }

    private var categories: [String] {
        var seen = Set<String>()
        return session.products.map(\.category).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $product.name)
                    HStack {
                        TextField("Category, e.g. Coffee", text: $product.category)
                        if !categories.isEmpty {
                            Menu {
                                ForEach(categories, id: \.self) { name in
                                    Button(name) { product.category = name }
                                }
                            } label: {
                                Image(systemName: "chevron.down.circle")
                            }
                            .accessibilityLabel("Choose a category")
                        }
                    }
                    Picker("Type", selection: $product.kind) {
                        ForEach(ProductKind.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    HStack {
                        Text("Price")
                        Spacer()
                        DecimalField("0", value: $product.price.optional)
                    }
                    HStack {
                        Text("Your cost")
                        Spacer()
                        DecimalField("Optional", value: $product.cost)
                    }
                    if product.kind == .service {
                        Stepper(value: Binding(get: { product.durationMinutes ?? 0 }, set: { product.durationMinutes = $0 > 0 ? $0 : nil }),
                                in: 0...480, step: 5) {
                            LabeledContent("Duration", value: product.detailText ?? "Not set")
                        }
                    }
                } footer: {
                    Text("Your cost is private and only used to work out profit in Insights.")
                }

                Section {
                    Toggle("Available", isOn: $product.isActive)
                } footer: {
                    Text("Hidden items don't appear when recording sales, on price lists or on your page.")
                }

                if existing != nil {
                    Section {
                        Button("Delete item", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Past sales keep the item's name and price.")
                    }
                }
            }
            .navigationTitle(existing == nil ? "New item" : "Edit item")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(product.name.trimmed.isEmpty || isSaving)
                }
            }
            .confirmationDialog("Delete \(product.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        do { try await session.deleteProduct(product); dismiss() } catch { errorMessage = error.userMessage }
                    }
                }
            }
            .errorAlert(message: $errorMessage)
        }
    }

    private func save() async {
        isSaving = true
        defer { isSaving = false }
        if product.kind == .product { product.durationMinutes = nil }
        do {
            try await session.saveProduct(product)
            dismiss()
        } catch {
            errorMessage = error.userMessage
        }
    }
}
